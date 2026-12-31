pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import qs.services
import "../login/options.js" as Options

/**
 * SDDM's login screen in the shell's look: puts the theme in place (scripts/login/login_theme.py,
 * the one step that asks for a password) and from then on hands it the look, pictures and
 * colours whenever they change. SDDM cannot read a home, so they are copied into a folder of
 * its own, /var/lib/ii-ren-login. Without the theme installed nothing here runs.
 */
Singleton {
    id: root

    readonly property var conf: Config.options.login
    // The lock's settings, or the login screen's own of the same form.
    readonly property var look: root.conf.follow ? Config.options.lock : root.conf.look
    readonly property var aod: root.conf.follow ? Config.options.oledSaver : root.conf.aod

    readonly property string script: `${Directories.scriptPath}/login/login_theme.py`
    readonly property string packedDir: FileUtils.trimFileProtocol(`${Directories.cache}/login-theme`)
    readonly property string dataDir: "/var/lib/ii-ren-login"

    // ── What there is ────────────────────────────────────────────────────────
    // Installed by this user, who alone may change its look.
    property bool mine: false
    FileView {
        path: `${root.dataDir}/theme.conf`
        printErrors: false
        onLoaded: root.mine = true
    }

    // As login_theme.py status tells it; null until a page asked.
    property var status: null
    readonly property bool available: root.status?.sddm ?? false
    readonly property bool installed: root.status?.installed ?? false
    readonly property bool updateAvailable: root.installed && root.status.packed !== "" && root.status.packed !== root.status.build
    // Another file has the last word on SDDM's theme.
    readonly property string overruledBy: root.installed && !root.status.shown ? root.status.chosenBy : ""
    readonly property bool othersOwn: root.installed && !root.status.mine

    // "", "pack", "install" or "remove"
    property string job: ""
    property string error: ""
    property var notes: []

    function refresh(): void {
        if (root.job !== "")
            return;
        root.job = "pack";
        packer.running = true;
    }
    Process {
        id: packer
        command: ["sh", "-c", 'python3 "$1" build "$2"; python3 "$1" status "$2"', "sh", root.script, root.packedDir]
        stdout: StdioCollector {
            id: packed
        }
        stderr: StdioCollector {
            id: packTrouble
        }
        onExited: {
            root.job = "";
            try {
                root.status = JSON.parse(packed.text);
            } catch (e) {
                root.status = null;
            }
            // The theme that is in place keeps working; only a new one could not be made.
            if (packTrouble.text.trim() !== "")
                console.warn("[LoginScreen]", packTrouble.text.trim());
            const mine = root.status?.mine ?? false;
            const fresh = mine && !root.mine;
            root.mine = mine;
            if (fresh)
                root.syncNow();
        }
    }

    // Installs, and puts a newer one in place.
    function install(): void {
        root.asRoot("install", ["install", root.packedDir]);
    }
    function remove(): void {
        root.asRoot("remove", ["remove"]);
    }
    function asRoot(job: string, words: var): void {
        if (root.job !== "")
            return;
        root.job = job;
        root.error = "";
        rooted.command = ["pkexec", "/usr/bin/python3", root.script].concat(words);
        rooted.running = true;
    }
    Process {
        id: rooted
        stderr: StdioCollector {
            id: rootTrouble
        }
        onExited: code => {
            root.job = "";
            // 126: the question was closed. That is an answer, not a failure.
            if (code === 127)
                root.error = Translation.tr("No permission to change the login screen.");
            else if (code !== 0 && code !== 126)
                root.error = rootTrouble.text.trim().split("\n").pop() || Translation.tr("It stopped with an error (%1).").arg(code);
            root.refresh();
        }
    }

    // ── What it wears ────────────────────────────────────────────────────────
    readonly property string username: SystemInfo.username
    readonly property string avatar: {
        const profile = Config.options.userProfile;
        return profile.imageStyle === "custom" ? FileUtils.trimFileProtocol(profile.imagePath).split("?")[0]
            : profile.imageStyle === "initial" ? Directories.userAvatarPathAccountsService : "";
    }

    // Read by the preview too, so it is what SDDM will show. Keyed by screen, "" for any other.
    readonly property var pictures: {
        const background = Config.options.background;
        const choice = root.conf.wallpaper;
        const lockPath = FileUtils.trimFileProtocol(String(background.lockscreenWallpaperPath ?? ""));
        if (choice === "lock" && background.useSeparateLockscreenWallpaper && lockPath !== "")
            return { "": root.picture(lockPath, true) };
        if (choice !== "lock" && choice !== "desktop")
            return { "": root.picture(choice, false) };
        const pictures = { "": root.picture(WallpaperLayout.sourcePathFor(""), choice === "lock") };
        for (const screen of Quickshell.screens)
            if (WallpaperLayout.hasOwn(screen.name))
                pictures[screen.name] = root.picture(WallpaperLayout.sourcePathFor(screen.name), choice === "lock");
        return pictures;
    }
    function picture(path: string, lock: bool): var {
        return {
            "path": path,
            "video": Wallpapers.isVideoFile(path),
            "frameAt": Wallpapers.videoFrameTime(path),
            "subject": root.look.depth.enable ? root.subject(path, lock) : null
        };
    }
    // As LockDepth chooses it: a cut-out of one's own, then the Depth effect's.
    function subject(path: string, lock: bool): var {
        const own = (lock ? OwnCutout.shownFor(OwnCutout.lockKey) : null) ?? OwnCutout.shownFor(path);
        if (own)
            return { "image": own.image, "own": own };
        const cutout = DepthEffect.cutoutFor(path);
        if (!cutout || cutout.empty || !(cutout.png || cutout.matte))
            return null;
        return {
            "image": cutout.png ?? "", "matte": cutout.matte ?? "",
            "x": cutout.x, "y": cutout.y, "width": cutout.width, "height": cutout.height,
            "sourceWidth": cutout.sourceWidth, "sourceHeight": cutout.sourceHeight
        };
    }

    // Pages that show the login screen. They need its subject cut out, installed or not.
    property int viewers: 0
    readonly property var cutPaths: (root.mine || root.viewers > 0) && root.look.depth.enable && DepthEffect.enabled
        ? Object.keys(root.pictures).filter(screen => !root.pictures[screen].subject?.own).map(screen => root.pictures[screen].path) : []
    property int asked: 0
    onCutPathsChanged: {
        for (let i = 0; i < Math.max(root.asked, root.cutPaths.length); i++)
            DepthEffect.want(`login:${i}`, root.cutPaths[i] ?? "");
        root.asked = root.cutPaths.length;
    }

    readonly property var families: {
        const fonts = Object.values(Options.plain(Config.options.appearance.fonts)).filter(font => typeof font === "string");
        const clock = root.look.clock;
        const parts = Array.from(clock.edits).concat(Array.from(clock.elements)).map(part => part.font ?? "");
        const found = fonts.concat([Appearance.font.family.iconMaterial, clock.font, root.look.weather.font], parts);
        return Array.from(new Set(found.filter(font => font)));
    }
    readonly property bool showsWeather: root.look.showWeather || Array.from(root.look.widgets.items).some(item => item.id === "weather")

    readonly property string payload: !root.mine || !Config.ready ? "" : JSON.stringify({
        "look": Options.over(root.look, Options.plain(root.conf.look)),
        "options": Object.assign(Options.over(Config.options), { "oledSaver": Options.over(root.aod, Options.DEFAULTS.oledSaver) }),
        "paletteFile": Directories.generatedMaterialThemePath,
        // Read by nobody: a change of the file's colours has to change this text.
        "paletteOf": ["m3primary", "m3secondary", "m3tertiary", "m3background", "m3surfaceContainer", "m3error", "m3primaryFixed"]
            .map(name => String(Appearance.m3colors[name])),
        "pictures": root.pictures,
        "person": { "name": root.username, "image": root.avatar },
        "language": Translation.languageCode,
        "families": root.families,
        "fonts": Array.from(Config.options.lock.clock.fontFiles).map(file => file.path),
        "weather": root.showsWeather && (Weather.location.lat || Weather.location.lon)
            ? { "lat": Weather.location.lat, "lon": Weather.location.lon, "city": Weather.location.city || Weather.city, "imperial": Config.options.bar.weather.useUSCS } : null
    })
    property string synced: ""
    onPayloadChanged: settle.restart()
    // A slider moves many times before it stands still.
    Timer {
        id: settle
        interval: 2000
        onTriggered: root.syncNow()
    }
    function syncNow(): void {
        if (root.payload === "" || root.payload === root.synced || syncer.running)
            return;
        syncer.sent = root.payload;
        syncer.stdinEnabled = true;
        syncer.running = true;
    }
    Process {
        id: syncer
        property string sent: ""
        command: ["nice", "-n", "10", "python3", root.script, "sync"]
        onStarted: {
            syncer.write(syncer.sent);
            syncer.stdinEnabled = false;
        }
        stdout: StdioCollector {
            id: told
        }
        stderr: StdioCollector {
            id: syncTrouble
        }
        onExited: code => {
            root.synced = syncer.sent;
            if (code === 0) {
                try {
                    root.notes = JSON.parse(told.text).notes ?? [];
                } catch (e) {}
            } else {
                console.warn("[LoginScreen] sync:", syncTrouble.text.trim());
                // 3: removed or taken over behind our back.
                if (code === 3)
                    root.mine = false;
            }
            if (root.payload !== root.synced)
                settle.restart();
        }
    }

    // ── A look of its own ────────────────────────────────────────────────────
    function setFollow(follow: bool): void {
        if (!follow && !root.conf.started)
            root.copyLock();
        else if (!follow && !root.conf.aod.started)
            root.copyAod();
        root.conf.follow = follow;
    }
    function copyLock(): void {
        const look = Options.over(Config.options.lock, Options.plain(root.conf.look));
        // A desktop widget is no clock where there is no desktop yet.
        if (look.clock.style.startsWith("widget:"))
            look.clock.style = "line";
        Options.apply(root.conf.look, look);
        root.conf.started = true;
        root.copyAod();
    }
    function copyAod(): void {
        Options.apply(root.conf.aod, Options.over(Config.options.oledSaver, Options.DEFAULTS.oledSaver));
        root.conf.aod.started = true;
    }
}
