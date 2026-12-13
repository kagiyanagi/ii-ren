pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import qs.modules.common.utils

/**
 * XDG sound theme event player (freedesktop sound theme & naming specs, simplified).
 *
 * Discovers themes from /usr/share/sounds, ~/.local/share/sounds and the ones the
 * shell ships (assets/sounds), resolves event names against the configured theme
 * with fallback to inherited themes and freedesktop. Event sounds play in
 * scripts/sounds/player.py, on streams that stay linked; previews and the alarm
 * loop play in-process through Qt Multimedia.
 *
 * Playback entry points:
 *  - playEvent(category, events): gated by Config.options.sounds.enable and
 *    Config.options.sounds[category], rate-limited per category, honors
 *    per-event custom file overrides (Config.options.sounds.custom). Only the
 *    shell plays these: load() is called from shell.qml alone, so the settings
 *    app, which also instantiates the services that call this, stays quiet.
 *  - the volume tick: the helper plays it itself, when the output reports a new
 *    level (see _tickFile).
 *  - preview(key, url): the settings page's play buttons. Ungated.
 *  - startLoop/stopLoop: continuous ring (alarms); ignores the master switch,
 *    the caller checks its own category toggle. Supports gentle fade-in.
 */
Singleton {
    id: root

    // [{id, dir, name, comment, inherits, example}]
    property list<var> themes: []
    property bool indexReady: false
    property bool themesFailed: false
    property bool live: false
    property var _soundFiles: ({})
    property var _lastPlayed: ({})
    readonly property real _initTime: Date.now()
    // The volume tick has none: the helper never cuts one short, and of the changes made
    // while one plays it sounds only the last, once it ends.
    readonly property var _minIntervalMs: ({
        notifications: 500,
        screenshot: 300,
        authFailed: 500,
        devices: 1000
    })
    // Suppress categories that misfire while services settle on startup:
    // UPower flips isPluggedIn once real values arrive, Bluetooth/KDE Connect
    // report already-connected devices as "new", and lock-on-startup engages late.
    readonly property var _startupGraceMs: ({
        battery: 5000,
        charging: 5000,
        devices: 10000,
        lock: 10000,
        recording: 5000
    })

    // What each category plays, first choice first; each one is a switch on the
    // Sounds page and a key in Config.options.sounds (tools/check-sounds.py).
    // Callers with a second event (unlock, unplug, removed) pass their own list.
    readonly property var events: ({
        notifications: ["message-new-instant", "message"],
        alarm: ["alarm-clock-elapsed"],
        pomodoro: ["alarm-clock-elapsed"],
        session: ["desktop-login", "service-login"],
        lock: ["screen-locked", "service-logout"],
        volumeChange: ["audio-volume-change"],
        screenshot: ["screen-capture", "camera-shutter"],
        // No freedesktop name for these; a theme that has none plays a bell and a done chime.
        recording: ["screen-recording-start", "bell"],
        authFailed: ["dialog-error"],
        charging: ["power-plug"],
        battery: ["battery-low", "dialog-warning"],
        devices: ["device-added"]
    })

    readonly property real volume: (Config.options.sounds.volume ?? 100) / 100
    readonly property list<string> _extensions: ["oga", "ogg", "wav"]
    readonly property string _bundledDir: FileUtils.trimFileProtocol(Quickshell.shellPath("assets/sounds"))

    // Called by shell.qml, never by the settings app.
    function load() {
        root.live = true;
        root._maybePlayLoginSound();
    }

    function rescan() {
        root.indexReady = false;
        themeScanProc.running = true;
        fileScanProc.running = true;
    }

    Component.onCompleted: rescan()

    /**
     * Resolve event names to a playable file url.
     * `events` is a name or a list of names ordered by preference: each name is
     * tried across the whole theme chain (selected theme, its Inherits,
     * freedesktop) before the next, so the event's meaning wins over the theme.
     * An absolute path is taken as is: notifications may name their own file.
     *
     * Lists that cross the QML boundary (Repeater models, list properties)
     * arrive as QVariantList sequences where Array.isArray is false, so
     * normalize by shape instead.
     */
    function resolve(events, themeId) {
        const names = typeof events === "string" ? [events] : Array.from(events);
        const chain = root._themeChain(themeId ?? Config.options.sounds.theme);
        for (const name of names) {
            if (name.startsWith("/")) return "file://" + name;
            for (const dir of chain) {
                const url = root._fileUrl(dir, name);
                if (url !== "") return url;
            }
        }
        return "";
    }

    // What a category plays right now: the user's own file, else the theme's.
    function urlFor(category, themeId) {
        return root._customUrl(category) || root.resolve(root.events[category], themeId);
    }

    // The theme a url was found in, for the settings page to say where a sound comes from.
    function themeOf(url) {
        return root.themes.find(t => url.startsWith(`file://${t.dir}/`)) ?? null;
    }

    function _fileUrl(dir, name) {
        for (const ext of root._extensions) {
            const path = `${dir}/stereo/${name}.${ext}`;
            if (root._soundFiles[path]) return "file://" + path;
        }
        return "";
    }

    function _themeChain(themeId) {
        const dirs = [];
        const visited = {};
        const queue = [themeId];
        while (queue.length > 0) {
            const id = queue.shift();
            if (!id || visited[id]) continue;
            visited[id] = true;
            const theme = root.themes.find(t => t.id === id);
            dirs.push(theme?.dir ?? `/usr/share/sounds/${id}`);
            if (theme?.inherits) queue.push(...theme.inherits.split(",").map(s => s.trim()));
        }
        if (!visited["freedesktop"]) dirs.push("/usr/share/sounds/freedesktop");
        return dirs;
    }

    function _customUrl(category) {
        const custom = Config.options.sounds.custom[category] ?? "";
        if (custom === "") return "";
        return custom.startsWith("file://") ? custom : "file://" + custom;
    }

    function playEvent(category, events = root.events[category]) {
        if (!root.live) return;
        if (!Config.options.sounds.enable) return;
        if (!Config.options.sounds[category]) return;
        if (root._sleeping) return;

        const now = Date.now();
        if (now - root._initTime < (root._startupGraceMs[category] ?? 0)) return;
        const minInterval = root._minIntervalMs[category] ?? 0;
        if (minInterval > 0 && now - (root._lastPlayed[category] ?? 0) < minInterval) return;

        const url = root._customUrl(category) || root.resolve(events);
        if (url === "") return;
        root._lastPlayed[category] = now;
        const voice = category === "volumeChange" ? "blip" : "event";
        if (eventPlayer.running)
            root._send(["play", voice, FileUtils.trimFileProtocol(url)]);
        else // the helper is starting, or cannot run here
            root._playUrl(url, voice === "blip" ? "blip" : "");
    }

    // ── Event playback ────────────────────────────────────────────────────
    // A MediaPlayer opens a new stream for every play, and WirePlumber routes and
    // links each one first: ~50ms of its CPU and ~35ms more delay per volume tick.
    // The helper keeps three streams linked and corked, with every sound decoded
    // once, so a play is a write and an uncork. It sets no media.role: PipeWire
    // files "event" under the Notification role, and WirePlumber's saved mute for
    // that role silenced Qt's SoundEffect, and every app's event sounds, with no
    // error anywhere (tools/check-sounds.py).
    readonly property string _playerScript: FileUtils.trimFileProtocol(Quickshell.shellPath("scripts/sounds/player.py"))
    readonly property string _soundCache: FileUtils.trimFileProtocol(`${Directories.cache}/sounds`)
    // The other half of a pair, decoded with its category; the callers own these lists.
    readonly property var _secondEvents: ({
        lock: ["screen-unlocked", "service-login"],
        recording: ["screen-recording-stop", "complete"],
        charging: ["power-unplug"],
        devices: ["device-removed"]
    })
    // Every file an enabled category can play right now; the alarm loops on MediaPlayer.
    readonly property list<string> _wanted: {
        if (!root.live || !root.indexReady || !(root.themes.length > 0 || root.themesFailed)) return [];
        if (!Config.ready || !Config.options.sounds.enable) return [];
        const cats = Object.keys(root.events).filter(c => c !== "alarm" && Config.options.sounds[c]);
        const urls = cats.map(c => root.urlFor(c)).concat(cats.map(c => root._secondEvents[c]).filter(Boolean).map(e => root.resolve(e)));
        return [...new Set(urls)].filter(u => u !== "").map(u => FileUtils.trimFileProtocol(u));
    }
    on_WantedChanged: root._send(["want", ...root._wanted])
    onVolumeChanged: root._send(["volume", root.volume])

    // The volume tick, which the helper plays when the output it plays on reports a new
    // level: by then the device has it. Quickshell reports a level the moment the shell
    // sets it, and Bluetooth earbuds apply it ~30ms later, so a tick played on that word
    // could sound at the level before. "" while the shell should not tick.
    readonly property string _tickFile: {
        if (root._sleeping || !Config.options.sounds.volumeChange) return "";
        const file = FileUtils.trimFileProtocol(root.urlFor("volumeChange"));
        return root._wanted.includes(file) ? file : ""; // _wanted waits for the config and the themes
    }
    on_TickFileChanged: root._send(["tick", root._tickFile])

    function _send(command) {
        if (eventPlayer.running) eventPlayer.write(JSON.stringify(command) + "\n");
    }

    KeepAliveProcess {
        id: eventPlayer
        wanted: root.live && Config.ready && Config.options.sounds.enable
        // The shell's pid, so Audio.isOwnStream keeps these streams out of the mixer.
        args: ["python3", root._playerScript, String(Quickshell.processId), root._soundCache]
        stdinEnabled: true
        onStarted: {
            root._send(["volume", root.volume]);
            root._send(["want", ...root._wanted]);
            root._send(["tick", root._tickFile]);
        }
    }

    property int _poolIndex: 0
    // A repeat on the blip player restarts it: rapid volume ticks cut the last one short.
    function _playUrl(url, dedicatedPlayerName) {
        const players = root._ensurePlayers();
        let player = dedicatedPlayerName === "blip" ? players.blipPlayer : null;
        if (!player) {
            player = players.pool[root._poolIndex];
            root._poolIndex = (root._poolIndex + 1) % players.pool.length;
        }
        player.stop();
        player.source = url;
        player.play();
    }

    // The settings page's play buttons share the blip player, so a second press
    // cuts the first sound off rather than playing over it. `previewing` names
    // what is playing and `previewProgress` how far along it is.
    property string previewing: ""
    property string previewFailed: ""
    readonly property real previewProgress: root.previewing !== "" && playersLoader.item
        ? playersLoader.item.blipPlayer.position / Math.max(1, playersLoader.item.blipPlayer.duration) : 0

    function preview(key, url) {
        const player = root._ensurePlayers().blipPlayer;
        player.stop();
        root.previewing = "";
        if (!url) return;
        player.source = url;
        player.play();
        root.previewing = key;
        root.previewFailed = "";
    }

    function stopPreview() {
        root.preview("", "");
    }

    // Continuous ring for alarms; bypasses the master switch on purpose:
    // disabling UI blips shouldn't silence a wake-up alarm.
    // fadeSeconds > 0 ramps the volume from silent for a gentle wake.
    function startLoop(category, events, fadeSeconds) {
        const url = root._customUrl(category) || root.resolve(events);
        if (url === "") return;
        const players = root._ensurePlayers();
        players.loopFadeAnim.stop();
        players.loopPlayer.stop();
        players.loopPlayer.volumeScale = 1;
        if (fadeSeconds > 0) {
            players.loopPlayer.volumeScale = 0;
            players.loopFadeAnim.duration = fadeSeconds * 1000;
            players.loopFadeAnim.start();
        }
        players.loopPlayer.source = url;
        players.loopPlayer.play();
    }

    function stopLoop() {
        // Nothing can be looping if the pool was never built.
        if (!playersLoader.item) return;
        playersLoader.item.loopFadeAnim.stop();
        playersLoader.item.loopPlayer.stop();
    }

    // Instantiating MediaPlayer/MediaDevices links QtMultimedia's backend — ffmpeg, VA-API and
    // libpulse — and starts an audio thread, none of which is needed while every sound is off.
    // The pool is therefore built when the first preview, alarm or fallback plays, then kept.
    component EventPlayer: MediaPlayer {
        id: eventPlayer

        property real volumeScale: 1
        required property var outputDevice

        audioOutput: AudioOutput {
            // Explicitly follow the system default so event sounds move with
            // output switches instead of sticking to the device at creation.
            device: eventPlayer.outputDevice
            volume: root.volume * eventPlayer.volumeScale
        }
    }

    component SoundPlayers: Item {
        readonly property list<MediaPlayer> pool: [player0, player1, player2]
        readonly property MediaPlayer blipPlayer: blip
        readonly property MediaPlayer loopPlayer: loop
        readonly property NumberAnimation loopFadeAnim: loopFade

        MediaDevices {
            id: mediaDevices
        }

        EventPlayer { id: player0; outputDevice: mediaDevices.defaultAudioOutput }
        EventPlayer { id: player1; outputDevice: mediaDevices.defaultAudioOutput }
        EventPlayer { id: player2; outputDevice: mediaDevices.defaultAudioOutput }

        EventPlayer {
            id: blip
            outputDevice: mediaDevices.defaultAudioOutput
            onPlaybackStateChanged: if (playbackState === MediaPlayer.StoppedState) root.previewing = ""
            onErrorOccurred: {
                root.previewFailed = root.previewing;
                root.previewing = "";
            }
        }

        EventPlayer {
            id: loop
            outputDevice: mediaDevices.defaultAudioOutput
            loops: MediaPlayer.Infinite
        }

        NumberAnimation {
            id: loopFade
            target: loop
            property: "volumeScale"
            from: 0
            to: 1
            easing.type: Easing.InQuad
        }
    }

    Loader {
        id: playersLoader
        active: false
        sourceComponent: SoundPlayers {}
    }

    function _ensurePlayers() {
        playersLoader.active = true;
        return playersLoader.item;
    }

    // Screen lock/unlock. No mainstream theme ships screen-locked/unlocked
    // sounds, so the service login/logout pair acts as the audible fallback.
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            root.playEvent("lock", GlobalStates.screenLocked
                ? ["screen-locked", "service-logout"]
                : ["screen-unlocked", "service-login"]);
        }
    }

    // Going to sleep, hypridle locks the session, so the lock sound would start
    // just as PipeWire is frozen; the card then loops its buffer until power goes
    // (all of a hibernate's image write). logind says so before the lock lands.
    property bool _sleeping: false
    KeepAliveProcess {
        wanted: root.live && Config.options.sounds.enable
        args: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "/org/freedesktop/login1"]
        stdout: SplitParser {
            onRead: line => {
                const sleeping = line.match(/\.PrepareForSleep \((true|false),\)/)?.[1];
                if (sleeping) root._sleeping = sleeping === "true";
            }
        }
    }

    // A wrong password on the lock screen. Polkit's prompts are PolkitService's
    // to report: reaching it from here would start a polkit agent in the settings app.
    Connections {
        target: GlobalStates
        function onScreenUnlockFailedChanged() {
            if (GlobalStates.screenUnlockFailed) root.playEvent("authFailed");
        }
    }

    // Recording start and stop: record.sh writes this state, whoever started it.
    // The grace covers the state file arriving with a recording already running.
    Connections {
        target: Persistent.states?.screenRecord ?? null
        function onActiveChanged() {
            root.playEvent("recording", Persistent.states.screenRecord.active
                ? root.events.recording
                : ["screen-recording-stop", "complete"]);
        }
    }

    // USB plug and unplug. udev sends one usb_device event per device, a hub's
    // ports included; the devices rate limit folds that burst into one sound.
    // ponytail: internal devices that re-enumerate on resume chime too; filter on
    // sysfs `removable` if that turns out to happen on real hardware.
    KeepAliveProcess {
        wanted: root.live && Config.options.sounds.enable && Config.options.sounds.devices
        args: ["udevadm", "monitor", "--udev", "--subsystem-match=usb/usb_device"]
        stdout: SplitParser {
            onRead: line => {
                const action = line.match(/^UDEV\s+\[[\d.]+\]\s+(add|remove)\s/)?.[1];
                if (action) root.playEvent("devices", action === "add" ? "device-added" : "device-removed");
            }
        }
    }

    // Login sound, once per Hyprland session: the marker lives in the session's
    // runtime dir, so a shell restart or a live reload finds it and stays quiet.
    property bool _loginChecked: false
    function _maybePlayLoginSound() {
        if (!root.live || root._loginChecked || !root.indexReady || !Config.ready) return;
        root._loginChecked = true;
        loginMarker.running = true;
    }

    Process {
        id: loginMarker
        // noclobber: creating it fails if it exists, so only the first shell gets 0.
        command: ["sh", "-c", 'exec 2>/dev/null; set -C; : > "${XDG_RUNTIME_DIR:-/tmp}/ii-login-sound-$HYPRLAND_INSTANCE_SIGNATURE"']
        onExited: exitCode => {
            if (exitCode === 0) root.playEvent("session");
        }
    }

    Connections {
        target: Config
        function onReadyChanged() {
            root._maybePlayLoginSound();
        }
    }

    IpcHandler {
        target: "sounds"

        // For what the shell does not see happen: the Print key's grim runs in Hyprland.
        function play(category: string): void {
            root.playEvent(category);
        }
    }

    // ── Theme discovery ───────────────────────────────────────────────────
    Process {
        id: themeScanProc
        command: ["bash", "-c", `
            for dir in /usr/share/sounds/* "$HOME/.local/share/sounds"/* "$0"/*; do
                [ -f "$dir/index.theme" ] || continue
                grep -q '^Hidden=true' "$dir/index.theme" && continue
                jq -n --arg id "$(basename "$dir")" --arg dir "$dir" \
                    --arg name "$(sed -n 's/^Name=//p' "$dir/index.theme" | head -1)" \
                    --arg comment "$(sed -n 's/^Comment=//p' "$dir/index.theme" | head -1)" \
                    --arg inherits "$(sed -n 's/^Inherits=//p' "$dir/index.theme" | head -1)" \
                    --arg example "$(sed -n 's/^Example=//p' "$dir/index.theme" | head -1)" \
                    '{id: $id, dir: $dir, name: (if $name == "" then $id else $name end), comment: $comment, inherits: $inherits, example: $example}'
            done | jq -s 'sort_by(.name)'
        `, root._bundledDir]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    // The freedesktop index.theme just says "Name=Default"; label
                    // it like KDE does so users recognize it as the fallback theme.
                    root.themesFailed = false;
                    root.themes = JSON.parse(text).map(t => t.id === "freedesktop" ? Object.assign({}, t, {
                        name: "FreeDesktop",
                        comment: Translation.tr("Fallback sound theme from freedesktop.org")
                    }) : t);
                } catch (e) {
                    console.warn("[SoundService] Failed to parse theme list:", e);
                    root.themesFailed = true;
                }
            }
        }
    }

    Process {
        id: fileScanProc
        command: ["bash", "-c", `find -L /usr/share/sounds "$HOME/.local/share/sounds" "$0" -maxdepth 3 -type f \\( -name '*.oga' -o -name '*.ogg' -o -name '*.wav' \\) 2>/dev/null`, root._bundledDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const files = {};
                for (const line of text.split("\n")) {
                    if (line !== "") files[line] = true;
                }
                root._soundFiles = files;
                root.indexReady = true;
                root._maybePlayLoginSound();
            }
        }
    }
}
