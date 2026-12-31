pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions

/**
 * Cut-outs of the user's own: a see-through picture laid on a wallpaper as its subject, in
 * front of the widgets, wherever and however big they put it (SubjectPlacement).
 *
 * Kept with the wallpaper it belongs to, in the Depth effect's per-picture list, and needs no
 * model. `lockKey` names the lock screen's own, which lies on any picture. While one is being
 * placed (Edit Mode's EditSubjectOverlay) the surfaces draw the live values; the release is
 * the one write and the one step of the mode's history.
 */
Singleton {
    id: root

    readonly property string lockKey: "@lock"
    readonly property string patterns: "*.png *.webp *.svg *.avif *.jxl"
    readonly property var entries: Config.ready ? Array.from(Config.options.background.depthEffect.wallpapers ?? []) : []
    readonly property bool any: root.entries.some(e => (e?.own?.image ?? "") !== "")

    function clean(path) {
        return FileUtils.trimFileProtocol(String(path ?? ""));
    }
    // { image, x, y, zoom, angle, flip }, or null.
    function savedFor(key) {
        const own = key === root.lockKey ? Config.options.lock.depth
            : root.entries.find(e => e?.path === root.clean(key))?.own;
        return (own?.image ?? "") === "" ? null
            : Object.assign({ "image": root.clean(own.image) }, SubjectPlacement.normalize(own));
    }
    // As it is drawn now.
    function shownFor(key) {
        if (key === "" || !Config.ready)
            return null;
        if (key !== root.lockKey && !Config.options.background.depthEffect.enable)
            return null;
        const saved = root.savedFor(key);
        return saved !== null && root.placing === (key === root.lockKey ? key : root.clean(key))
            ? Object.assign({ "image": saved.image }, root.live) : saved;
    }

    // Pictures that would not load, for the pages to say so.
    property var broken: ({})
    // Width over height of the ones that did: what a hand moving one has to know.
    property var aspects: ({})
    function report(image, failed, aspect) {
        if (!failed && aspect > 0 && root.aspects[image] !== aspect)
            root.aspects = Object.assign({}, root.aspects, { [image]: aspect });
        if ((root.broken[image] === true) === failed)
            return;
        const next = Object.assign({}, root.broken);
        next[image] = failed;
        root.broken = next;
    }

    // ── Writes ───────────────────────────────────────────────────────────────
    function write(key, own) {
        if (key === root.lockKey) {
            const depth = Config.options.lock.depth;
            const p = SubjectPlacement.normalize(own);
            depth.image = own?.image ?? "";
            depth.x = p.x;
            depth.y = p.y;
            depth.zoom = p.zoom;
            depth.angle = p.angle;
            depth.flip = p.flip;
            return;
        }
        DepthEffect.editEntry(key, { "own": own ?? undefined });
    }
    function set(key, own) {
        const path = key === root.lockKey ? key : root.clean(key);
        const before = root.savedFor(path);
        if (path === "" || JSON.stringify(before) === JSON.stringify(own))
            return;
        root.write(path, own);
        GlobalStates.editHistoryPush({
            "undo": () => root.write(path, before),
            "redo": () => root.write(path, own)
        });
    }
    // A new picture keeps the place the last one had.
    function choose(key, image) {
        const effect = key === root.lockKey ? Config.options.lock.depth : Config.options.background.depthEffect;
        GlobalStates.editHistoryBeginBatch();
        root.set(key, Object.assign({ "image": root.clean(image) }, SubjectPlacement.normalize(root.savedFor(key))));
        if (!effect.enable) {
            effect.enable = true;
            GlobalStates.editHistoryPush({
                "undo": () => effect.enable = false,
                "redo": () => effect.enable = true
            });
        }
        GlobalStates.editHistoryEndBatch();
    }
    function remove(key) {
        root.set(key, null);
    }
    function place(key, changes) {
        root.flush();
        const saved = root.savedFor(key);
        if (saved !== null)
            root.set(key, Object.assign({}, saved, SubjectPlacement.normalize(Object.assign({}, saved, changes))));
    }

    // ── Choosing one ─────────────────────────────────────────────────────────
    // The file window is a window, so Edit Mode steps out of its way and comes back with the
    // new cut-out ready to be put in its place.
    property string pickingFor: ""
    property string pickMonitor: ""
    property string pickedImage: ""
    property bool noPicker: false
    function pick(key) {
        if (picker.running || returnTimer.running)
            return;
        root.pickingFor = key === root.lockKey ? key : root.clean(key);
        root.pickMonitor = GlobalStates.editMode ? GlobalStates.editModeMonitor : "";
        root.stopPlacing();
        if (GlobalStates.editMode)
            GlobalStates.closeEditMode();
        picker.running = true;
    }
    Process {
        id: picker
        command: ["sh", "-c", 'if command -v kdialog >/dev/null 2>&1; then exec kdialog --getopenfilename "$HOME" "$1"; '
            + 'elif command -v zenity >/dev/null 2>&1; then exec zenity --file-selection --file-filter="$1"; fi; exit 127', "sh", root.patterns]
        stdout: StdioCollector {
            id: answer
        }
        onExited: code => {
            root.noPicker = code === 127;
            root.pickedImage = code === 0 ? answer.text.trim() : "";
            if (root.pickMonitor !== "")
                returnTimer.restart();
            else if (root.pickedImage !== "")
                root.choose(root.pickingFor, root.pickedImage);
        }
    }
    // The mode refuses to open while it is still leaving.
    Timer {
        id: returnTimer
        interval: Appearance.animation.elementMove.duration + 80
        onTriggered: {
            root.openEditor(root.pickingFor, root.pickMonitor);
            if (root.pickedImage === "")
                return;
            root.choose(root.pickingFor, root.pickedImage);
            root.startPlacing(root.pickingFor);
        }
    }
    // Edit Mode, on the tab and the page this one is on.
    function openEditor(key, monitor) {
        const onLock = key === root.lockKey;
        GlobalStates.openEditCatalogue(onLock ? "widgets" : "wallpaper", monitor);
        if (!GlobalStates.editMode)
            return;
        GlobalStates.editTab = onLock ? EditModeLogic.lockscreenTab : EditModeLogic.desktopTab;
        if (onLock)
            GlobalStates.openEditCatalogue("lock", monitor);
    }
    // From Settings.
    function openPlacing(key, monitor) {
        root.openEditor(key, monitor);
        root.startPlacing(key);
    }

    // ── Placing by hand ──────────────────────────────────────────────────────
    // What Edit Mode asked to place, and what is being placed: only while the catalogue it
    // was asked from is open on the tab that shows it.
    property string wanted: ""
    readonly property string placing: {
        const onLock = root.wanted === root.lockKey;
        if (root.wanted === "" || !GlobalStates.editMode || !GlobalStates.editDrawerOpen
                || GlobalStates.editDrawerSection !== (onLock ? "lock" : "wallpaper") || root.savedFor(root.wanted) === null)
            return "";
        if (onLock)
            return GlobalStates.editLockPreview ? root.wanted : "";
        return !GlobalStates.editLockLayout && WallpaperLayout.sourcePathFor(GlobalStates.editModeMonitor) === root.wanted
            ? root.wanted : "";
    }
    onPlacingChanged: {
        if (root.placing === "")
            root.wanted = "";
        else
            root.setLive(root.savedFor(root.placing));
    }
    function startPlacing(key) {
        root.wanted = key === root.lockKey ? key : root.clean(key);
    }
    function stopPlacing() {
        root.flush();
        root.wanted = "";
    }

    property real liveX: 0.5
    property real liveY: 0.5
    property real liveZoom: 1
    property real liveAngle: 0
    property bool liveFlip: false
    readonly property var live: ({
        "x": root.liveX,
        "y": root.liveY,
        "zoom": root.liveZoom,
        "angle": root.liveAngle,
        "flip": root.liveFlip
    })
    property bool interacting: false

    function setLive(p) {
        const to = SubjectPlacement.normalize(p);
        landing.stop();
        root.liveX = to.x;
        root.liveY = to.y;
        root.liveZoom = to.zoom;
        root.liveAngle = to.angle;
        root.liveFlip = to.flip;
    }
    function begin() {
        const at = root.target();
        commitTimer.stop();
        root.setLive(at);
        root.interacting = true;
    }
    function update(p) {
        if (root.placing !== "")
            root.setLive(p);
    }
    function end() {
        commitTimer.stop();
        root.interacting = false;
        if (root.placing !== "")
            root.set(root.placing, Object.assign({ "image": root.savedFor(root.placing).image }, root.target()));
    }
    // A wheel or button step: lands softly, and a run of them is written once, at its end.
    function step(p, atOnce) {
        if (root.placing === "")
            return;
        root.interacting = true;
        if (atOnce)
            root.setLive(p);
        else
            root.landOn(p);
        commitTimer.restart();
    }
    function flush() {
        if (commitTimer.running)
            root.end();
    }
    // Where a landing is heading, for the next step to build on.
    function target() {
        return SubjectPlacement.normalize(landing.running ? {
            "x": xLanding.to,
            "y": yLanding.to,
            "zoom": zoomLanding.to,
            "angle": angleLanding.to,
            "flip": root.liveFlip
        } : root.live);
    }
    function landOn(p) {
        const to = SubjectPlacement.normalize(p);
        landing.stop();
        root.liveFlip = to.flip;
        if (Appearance.reducedMotion) {
            root.setLive(to);
            return;
        }
        xLanding.to = to.x;
        yLanding.to = to.y;
        zoomLanding.to = to.zoom;
        angleLanding.to = root.liveAngle + SubjectPlacement.turn(to.angle - root.liveAngle);
        landing.start();
    }

    Timer {
        id: commitTimer
        interval: 450
        onTriggered: root.end()
    }
    // An undo takes back the steps still waiting, not what is under them; then the picture
    // goes where the stored one is.
    Connections {
        target: GlobalStates
        function onEditHistoryWillReplay() {
            root.flush();
        }
        function onEditModeChanged() {
            if (!GlobalStates.editMode)
                root.stopPlacing();
        }
    }
    onEntriesChanged: root.follow()
    Connections {
        target: Config.ready ? Config.options.lock.depth : null
        function onXChanged() { root.follow(); }
        function onYChanged() { root.follow(); }
        function onZoomChanged() { root.follow(); }
        function onAngleChanged() { root.follow(); }
        function onFlipChanged() { root.follow(); }
    }
    function follow() {
        if (root.placing !== "" && !root.interacting)
            root.landOn(root.savedFor(root.placing));
    }

    component Landing: NumberAnimation {
        target: root
        duration: Appearance.animation.elementMoveFast.duration
        easing.type: Appearance.animation.elementMoveFast.type
        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
    }
    ParallelAnimation {
        id: landing
        Landing { id: xLanding; property: "liveX" }
        Landing { id: yLanding; property: "liveY" }
        Landing { id: zoomLanding; property: "liveZoom" }
        Landing { id: angleLanding; property: "liveAngle" }
        onFinished: root.liveAngle = SubjectPlacement.turn(root.liveAngle)
    }
}
