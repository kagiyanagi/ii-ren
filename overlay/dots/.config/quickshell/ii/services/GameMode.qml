pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import "gameMode.js" as Logic

/**
 * Game mode: what the quick toggle, its dialog, Modes and full game mode all switch.
 *
 * Hyprland gets one write per change (gameMode.js says what). `cleared` takes the shell's
 * overlay windows off a screen a fullscreen window fills: one left there keeps Hyprland
 * from handing the game's frames straight to the display. The CPU is the helper's,
 * scripts/gameMode/game_priority.py, which lives only while a game is open.
 */
Singleton {
    id: root

    readonly property var options: Config.options.gameMode
    readonly property var states: Persistent.states.gameMode
    readonly property bool ready: Config.ready && Persistent.ready
    readonly property bool on: root.ready && root.states.on

    // The `&&` keeps the detector unmade for whoever never uses any of this.
    readonly property bool watching: root.ready && (root.on || root.options.autoStart)
    readonly property bool playing: root.watching && GameDetector.gameRunning
    readonly property string gameName: {
        const match = root.on && root.playing ? GameDetector.primaryMatch : null;
        return match ? (HyprlandData.windowByAddress[match.address]?.title || match.cls) : "";
    }
    onWatchingChanged: GameDetector.windowsWanted = root.watching

    // ---------------------------------------------------------------- on and off

    function toggle(next = !root.on): void {
        root.change(next, false);
    }

    function change(next: bool, auto: bool): void {
        if (!root.ready)
            return;
        root.begin();
        root.states.auto = next && auto;
        root.states.on = next;
        root.flush(); // at once: full game mode waits for this write, then ends the shell
    }

    onPlayingChanged: {
        if (root.playing && !root.on && root.options.autoStart)
            root.change(true, true);
        else if (!root.playing && root.on && root.states.auto)
            root.change(false, false);
    }

    // On by itself for a game that ended while the shell was away: the detector never sees it go.
    Timer {
        id: staleCheck
        interval: 35000
        onTriggered: if (root.on && root.states.auto && !root.playing) root.change(false, false)
    }

    // ---------------------------------------------------------------- what it writes

    // What Hyprland was last told. At boot its file still says what the saved state says.
    property var last: Logic.hyprland(null)
    readonly property var wanted: Logic.hyprland(root.on ? {
        effectsOff: Array.from(root.options.effectsOff),
        directToScreen: root.options.directToScreen,
        tearing: root.options.tearing,
        keepAwake: root.options.keepAwake
    } : null)
    readonly property bool quiet: root.on && root.options.dnd
    readonly property int limit: root.on ? root.options.fpsLimit : 0
    onWantedChanged: settle.restart()
    onQuietChanged: settle.restart()
    onLimitChanged: settle.restart()

    // Hyprland reloads on each write, so a few quick taps in the dialog make one.
    Timer {
        id: settle
        interval: 200
        onTriggered: root.flush()
    }

    function flush(): void {
        if (!root.begun)
            return;
        settle.stop();
        const diff = Logic.change(root.last, root.wanted);
        root.last = root.wanted;
        if (diff)
            HyprlandConfig.setMany(diff.set, diff.extras);
        root.syncQuiet();
        root.syncLimit();
    }

    // Do not disturb that was on before the game stays on after it.
    function syncQuiet(): void {
        if (root.quiet && !root.states.dndHeld && !Notifications.silent) {
            root.states.dndHeld = true;
            Notifications.silent = true;
        } else if (!root.quiet && root.states.dndHeld) {
            root.states.dndHeld = false;
            Notifications.silent = false;
        }
    }

    // ---------------------------------------------------------------- frame limit

    // MangoHud reads its file again whenever it changes, in a running game too.
    property bool canLimit: false

    FileView {
        id: mangoHud
        path: `${FileUtils.trimFileProtocol(Directories.config)}/MangoHud/MangoHud.conf`
        preload: false
        blockAllReads: true
        blockWrites: true
        atomicWrites: false // it watches the file, not the name: a renamed one is lost to it
        printErrors: false
    }

    function readLimits(): var {
        mangoHud.reload();
        const text = mangoHud.text();
        root.canLimit = mangoHud.loaded;
        return mangoHud.loaded ? text : null;
    }

    // `fpsWas`: the file's own limit while ours is in it, "none" for no limit, "" for not ours.
    function syncLimit(): void {
        if (root.limit <= 0 && root.states.fpsWas === "")
            return;
        const text = root.readLimits();
        if (text === null) {
            root.states.fpsWas = "";
            return;
        }
        let next = root.limit > 0 ? String(root.limit) : root.states.fpsWas;
        if (next === "none")
            next = "";
        if (root.limit <= 0)
            root.states.fpsWas = "";
        else if (root.states.fpsWas === "")
            root.states.fpsWas = Logic.frameLimit(text) || "none";
        if (Logic.frameLimit(text) !== next)
            mangoHud.setText(Logic.withFrameLimit(text, next));
    }

    // ---------------------------------------------------------------- the screen

    readonly property string filled: !root.on || !root.options.directToScreen ? ""
        : Quickshell.screens.map(screen => screen.name).filter(name => HyprlandData.monitorHasFullscreenWindow(name)).join("\n")
    property var cleared: []
    onFilledChanged: clearing.restart()

    // A workspace swipe passes a fullscreen window in a few events; windows go once, after them.
    Timer {
        id: clearing
        interval: 50
        onTriggered: root.cleared = root.filled === "" ? [] : root.filled.split("\n")
    }

    function clears(screenName: string): bool {
        return root.cleared.indexOf(screenName) !== -1;
    }

    // ---------------------------------------------------------------- the processor

    property int heldApps: 0
    // "" | "unsupported" (no cgroup v2 to write) | "partly" | "failed"
    property string helperError: ""

    function matches(patterns, win): bool {
        const cls = String(win["class"] || win.initialClass || "").toLowerCase();
        return Array.from(patterns).some(one => one.toLowerCase() === cls);
    }

    function isLauncher(win): bool {
        return GameDetector.isClientWindow(win) && /launcher/i.test(win["class"] || win.initialClass || "");
    }

    // Windows by part: the game's, the apps', and among those the spared and the launchers.
    readonly property var cast: {
        const parts = { game: [], apps: [], keep: [], launcher: [] };
        if (!root.on || !(root.options.gameFirst || root.options.restLauncher))
            return parts;
        const add = (list, pid) => list.indexOf(pid) === -1 && list.push(pid);
        const others = [];
        for (const win of HyprlandData.windowList) {
            if (!(win.pid > 0))
                continue;
            if (GameDetector.matches.some(match => match.address === win.address))
                add(parts.game, win.pid);
            else
                others.push(win);
        }
        for (const win of others) {
            if (parts.game.indexOf(win.pid) !== -1)
                continue;
            add(parts.apps, win.pid);
            if (root.matches(root.options.keepApps, win))
                add(parts.keep, win.pid);
            if (root.options.restLauncher && root.isLauncher(win))
                add(parts.launcher, win.pid);
        }
        return parts;
    }
    readonly property bool gameOpen: root.cast.game.length > 0
    readonly property bool gameFocused: root.gameOpen && GameDetector.rawFocused

    // Let go the moment another window is used, held again once the game has been back a second.
    property bool holding: false
    onGameFocusedChanged: {
        if (!root.gameFocused)
            root.holding = false;
    }
    Timer {
        interval: 1000
        running: root.gameFocused && !root.holding
        onTriggered: root.holding = true
    }

    // A launcher still works while the game starts: its minute first.
    property bool started: false
    onGameOpenChanged: {
        if (!root.gameOpen)
            root.started = false;
    }
    Timer {
        interval: 60000
        running: root.gameOpen && !root.started
        onTriggered: root.started = true
    }

    readonly property string line: !root.gameOpen ? "" : JSON.stringify({
        hold: root.holding && root.options.gameFirst,
        game: root.cast.game,
        apps: root.cast.apps,
        keep: root.cast.keep,
        launcher: root.holding && root.started ? root.cast.launcher : []
    })
    onLineChanged: Qt.callLater(root.tellHelper)

    function tellHelper(): void {
        if (root.line === "") {
            helper.leaving = helper.running;
            helper.stdinEnabled = false; // it puts everything back, then ends
        } else if (!helper.running) {
            root.helperError = "";
            helper.stdinEnabled = true;
            helper.running = true;
        } else if (!helper.leaving) {
            helper.write(root.line + "\n");
        }
    }

    Process {
        id: helper
        property bool leaving: false
        command: ["python3", `${Directories.scriptPath}/gameMode/game_priority.py`]
        onStarted: helper.write(root.line + "\n")
        onExited: exitCode => {
            const again = helper.leaving && root.line !== "";
            if (!helper.leaving && exitCode !== 0)
                root.helperError = "failed";
            helper.leaving = false;
            root.heldApps = 0;
            if (again)
                Qt.callLater(root.tellHelper);
        }
        stdout: SplitParser {
            onRead: said => {
                try {
                    const answer = JSON.parse(said);
                    root.heldApps = answer.held ?? 0;
                    root.helperError = answer.error ?? "";
                } catch (e) {
                    console.warn("[GameMode] helper:", said);
                }
            }
        }
    }

    // ---------------------------------------------------------------- start

    // Later, not at once: `ready` turns before the bindings that read it do.
    property bool begun: false
    function begin(): void {
        if (!root.ready || root.begun)
            return;
        root.begun = true;
        root.last = root.wanted;
        if (root.quiet && root.states.dndHeld)
            Notifications.silent = true; // the shell forgets it over a restart
        if (root.on && root.states.auto)
            staleCheck.start();
    }
    onReadyChanged: Qt.callLater(root.begin)
    Component.onCompleted: Qt.callLater(root.begin)

    IpcHandler {
        target: "game"

        function toggle(): void { root.toggle(); }
        function on(): void { root.toggle(true); }
        function off(): void { root.toggle(false); }
        function status(): string {
            return JSON.stringify({ on: root.on, auto: root.states.auto, game: root.gameName,
                screens: root.cleared, holding: root.holding, held: root.heldApps, error: root.helperError });
        }
    }
}
