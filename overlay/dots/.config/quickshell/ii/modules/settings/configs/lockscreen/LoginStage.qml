pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Hyprland
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.login
import qs.services

/**
 * The login screen as SDDM will draw it, by the very files it draws it with, built at the
 * monitor's size and shrunk. With `arranging` each piece can be dragged to its place, or
 * chosen (Space: the next) and moved with the arrow keys (Shift: further).
 */
RoundedClip {
    id: root

    property bool arranging: false
    /// A look being tried on: one of LockLook.js's presets, or null.
    property var trying: null
    /// Dark, as after a while without a touch, where that is on.
    property bool resting: false
    signal placed(id: string, x: real, y: real)

    readonly property var screen: Quickshell.screens.find(screen => screen.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0] ?? null
    readonly property real screenWidth: root.screen?.width || 1920
    readonly property real screenHeight: root.screen?.height || 1080
    readonly property real aspect: root.screenWidth / root.screenHeight
    readonly property real factor: root.width / root.screenWidth
    readonly property var surface: scene.item?.surface ?? null

    radius: Appearance.rounding.verylarge
    color: Appearance.colors.colLayer1

    Component.onCompleted: {
        LoginScreen.viewers++;
        if (LoginScreen.status === null)
            LoginScreen.refresh();
    }
    Component.onDestruction: LoginScreen.viewers--

    // Its blur's hidden sources must not outlive the window (LockPreview.qml says why).
    Loader {
        id: scene
        active: root.Window.window !== null && root.visible && root.width > 0
        asynchronous: true
        width: root.screenWidth
        height: root.screenHeight
        scale: root.factor
        transformOrigin: Item.TopLeft
        opacity: scene.status === Loader.Ready ? 1 : 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        sourceComponent: LoginScene {
            look: LoginScreen.look
            aod: LoginScreen.aod
            resting: root.resting && LoginScreen.aod.enable
            density: root.factor * Screen.devicePixelRatio
            trying: root.trying
            interactive: false
            playing: GlobalStates.settingsOpen && !GlobalStates.screenLocked
            picture: LoginScreen.pictures[root.screen?.name ?? ""] ?? LoginScreen.pictures[""]
            context: LoginContext {
                backend: LoginPreviewBackend {}
            }
        }
        onLoaded: Qt.callLater(() => {
            if (scene.item)
                scene.item.surface.glide = true;
        })
    }

    // ── Arranging ───────────────────────────────────────────────────────────
    property string selected: ""
    onArrangingChanged: root.selected = ""
    readonly property var ids: ["clock", "tiles", "field", "left", "right"]
    // Returned, not bound, for the search not to take them for settings.
    function nameOf(id: string): string {
        if (id === "clock")
            return Translation.tr("Clock");
        if (id === "tiles")
            return Translation.tr("Widgets");
        if (id === "field")
            return Translation.tr("Password field");
        return id === "left" ? Translation.tr("Status") : Translation.tr("Power buttons");
    }
    // Within this many of the screen's pixels a piece takes to a line.
    readonly property real grip: 16
    property real guideX: -1
    property real guideY: -1

    function snapped(at: real, size: real, whole: real): var {
        const margin = root.surface.edgeMargin;
        const free = whole - size;
        for (const [line, guide] of [[free / 2, whole / 2], [margin, -1], [free - margin, -1]])
            if (Math.abs(at - line) < root.grip)
                return { "at": line, "guide": guide };
        return { "at": Math.max(0, Math.min(at, free)), "guide": -1 };
    }
    function hold(id: string, x: real, y: real): void {
        const piece = root.surface.pieces[id];
        const across = root.snapped(x, piece.width, root.screenWidth);
        const down = root.snapped(y, piece.height, root.screenHeight);
        root.surface.heldX = across.at;
        root.surface.heldY = down.at;
        root.surface.heldPiece = id;
        root.guideX = across.guide;
        root.guideY = down.guide;
    }
    function put(id: string, x: real, y: real): void {
        const piece = root.surface.pieces[id];
        const share = (at, free) => free > 0 ? Math.round(Math.max(0, Math.min(1, at / free)) * 10000) / 10000 : 0;
        root.placed(id, share(x, root.screenWidth - piece.width), share(y, root.screenHeight - piece.height));
    }
    function letGo(): void {
        root.surface.heldPiece = "";
        root.guideX = -1;
        root.guideY = -1;
    }

    function choose(step: int): void {
        const shown = root.ids.filter(id => root.surface?.pieces[id].visible && root.surface.pieces[id].width > 1);
        root.selected = shown[(shown.indexOf(root.selected) + step + shown.length) % shown.length] ?? "";
    }

    activeFocusOnTab: root.arranging
    // The arrow keys only reach a piece while the picture has the keys.
    onActiveFocusChanged: {
        if (!root.activeFocus)
            root.selected = "";
        else if (root.selected === "")
            root.choose(1);
    }
    Keys.onPressed: event => {
        if (root.arranging && event.key === Qt.Key_Space) {
            root.choose(1);
            event.accepted = true;
            return;
        }
        const piece = root.surface?.pieces[root.selected];
        if (!piece)
            return;
        const step = event.modifiers & Qt.ShiftModifier ? 40 : 8;
        const by = event.key === Qt.Key_Left ? [-step, 0] : event.key === Qt.Key_Right ? [step, 0]
            : event.key === Qt.Key_Up ? [0, -step] : event.key === Qt.Key_Down ? [0, step] : null;
        if (by) {
            // From where it goes, not from where a glide has it.
            const place = Array.from(LoginScreen.look.layout.places).find(entry => entry.id === root.selected);
            const x = place ? place.x * (root.screenWidth - piece.width) : piece.x;
            const y = place ? place.y * (root.screenHeight - piece.height) : piece.y;
            root.put(root.selected, x + by[0], y + by[1]);
        } else if (event.key === Qt.Key_Escape)
            root.selected = "";
        else
            return;
        event.accepted = true;
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.arranging
        onClicked: root.selected = ""
    }

    component Guide: Rectangle {
        property real at
        visible: opacity > 0
        opacity: at >= 0 ? 1 : 0
        color: Appearance.m3colors.m3primaryFixedDim
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }
    Guide {
        at: root.guideX
        x: Math.round(root.width / 2)
        width: 1
        height: root.height
    }
    Guide {
        at: root.guideY
        y: Math.round(root.height / 2)
        width: root.width
        height: 1
    }

    Repeater {
        model: root.arranging && root.surface ? root.ids : []
        MouseArea {
            id: handle
            required property string modelData
            readonly property Item piece: root.surface.pieces[handle.modelData]
            readonly property bool chosen: root.selected === handle.modelData
            readonly property real reach: Application.styleHints.startDragDistance
            readonly property real pad: 4
            property point grab
            property point from
            property bool dragging: false

            x: handle.piece.x * root.factor - handle.pad
            y: handle.piece.y * root.factor - handle.pad
            width: handle.piece.width * root.factor + 2 * handle.pad
            height: handle.piece.height * root.factor + 2 * handle.pad
            visible: handle.piece.visible && handle.piece.width > 1 && handle.piece.height > 1
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.OpenHandCursor

            onPressed: mouse => {
                handle.grab = handle.mapToItem(root, mouse.x, mouse.y);
                handle.from = Qt.point(handle.piece.x, handle.piece.y);
                root.selected = handle.modelData;
                root.forceActiveFocus();
            }
            onPositionChanged: mouse => {
                if (!handle.pressed)
                    return;
                const at = handle.mapToItem(root, mouse.x, mouse.y);
                const dx = at.x - handle.grab.x;
                const dy = at.y - handle.grab.y;
                if (!handle.dragging && Math.hypot(dx, dy) < handle.reach)
                    return;
                handle.dragging = true;
                root.hold(handle.modelData, handle.from.x + dx / root.factor, handle.from.y + dy / root.factor);
            }
            onReleased: {
                if (handle.dragging)
                    root.put(handle.modelData, root.surface.heldX, root.surface.heldY);
                handle.dragging = false;
                root.letGo();
            }
            onCanceled: {
                handle.dragging = false;
                root.letGo();
            }

            Rectangle {
                anchors.fill: parent
                radius: Math.min(height / 2, Appearance.rounding.normal)
                color: ColorUtils.applyAlpha(Appearance.m3colors.m3primaryFixed, handle.dragging ? 0.16 : handle.containsMouse ? 0.08 : 0)
                border.width: handle.chosen ? 2 : 1
                border.color: ColorUtils.applyAlpha(Appearance.m3colors.m3primaryFixedDim, handle.chosen ? 1 : 0.4)
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
            StyledToolTip {
                extraVisibleCondition: handle.containsMouse && !handle.pressed
                text: root.nameOf(handle.modelData)
            }
            DragCursorArea {
                parent: handle.Window.contentItem
                z: 9999
                active: handle.dragging
            }
        }
    }
}
