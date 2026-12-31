pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.lock
import qs.services
import "LockLook.js" as LockLook
import "../../../ii/lock/ClockStyles.js" as ClockStyles

/**
 * The lock's clock, large, on its own wallpaper: a press on one of its parts chooses it, a
 * drag moves it, the arrow keys move the chosen one by a step (Shift: by five).
 */
RoundedClip {
    id: root

    readonly property real aspect: 16 / 9
    readonly property var lock: LockTarget.lock
    readonly property bool editable: root.lock.clock.show && !clock.usesWidget
    readonly property string styleId: root.lock.clock.style
    readonly property var parts: root.editable ? clock.face.parts : []
    readonly property var box: clock.face.style

    /// The chosen part's id, "" for none.
    property string selected: ""
    readonly property var selectedPart: root.parts.find(part => part.id === root.selected) ?? null
    onStyleIdChanged: root.selected = ""

    function editOf(id: string): var {
        return ClockStyles.editFor(clock.face.edits, root.styleId, id);
    }
    function change(id: string, change: var): void {
        root.lock.clock.edits = ClockStyles.withEdit(root.lock.clock.edits, root.styleId, id, change);
    }

    radius: Appearance.rounding.verylarge
    color: Appearance.colors.colLayer1

    LockEffectLayer {
        anchors.fill: parent
        screenScale: root.width / 1920
        blurRadius: LockLook.valueOf(root.lock, "blur")
        desaturation: LockLook.valueOf(root.lock, "desaturate")
        colorWash: LockLook.valueOf(root.lock, "colorWash")
        vignette: LockLook.valueOf(root.lock, "vignette")
    }
    Rectangle {
        anchors.fill: parent
        color: Appearance.m3colors.m3scrim
        opacity: root.lock.dim
    }
    // A press beside every part lets go of the chosen one.
    MouseArea {
        anchors.fill: parent
        onClicked: {
            root.selected = "";
            root.forceActiveFocus();
        }
    }

    LockClock {
        id: clock
        look: root.lock
        widgets: !LockTarget.login
        anchors.centerIn: parent
        // Closer than on the lock, so that a small part can be taken hold of.
        crisp: true
        clockSize: Math.round(208 * root.height / 620)
        maximumWidth: root.width * 0.92
        maximumHeight: root.height * 0.88
        showWeather: (root.lock.showWeather ?? true) && (Weather.data?.wDesc ?? "") !== ""
    }

    activeFocusOnTab: root.editable
    Keys.onPressed: event => {
        if (root.selected === "")
            return;
        const step = event.modifiers & Qt.ShiftModifier ? 20 : 4;
        const by = event.key === Qt.Key_Left ? [-step, 0] : event.key === Qt.Key_Right ? [step, 0]
            : event.key === Qt.Key_Up ? [0, -step] : event.key === Qt.Key_Down ? [0, step] : null;
        if (by) {
            const now = root.editOf(root.selected);
            root.change(root.selected, { "x": (now?.x ?? 0) + by[0], "y": (now?.y ?? 0) + by[1] });
        } else if (event.key === Qt.Key_Escape) {
            root.selected = "";
        } else {
            return;
        }
        event.accepted = true;
    }

    Repeater {
        // A count: a drag must not take its own handle away.
        model: root.parts.length

        MouseArea {
            id: handle
            required property int index
            readonly property Item part: clock.face.partAt(handle.index)
            readonly property string partId: handle.part?.partId ?? ""
            readonly property bool chosen: handle.partId !== "" && root.selected === handle.partId
            readonly property real pad: 4

            x: clock.x + clock.face.x + (handle.part?.x ?? 0) - handle.pad
            y: clock.y + clock.face.y + (handle.part ? handle.part.y + handle.part.inkMiddle - handle.part.inkHeight / 2 : 0) - handle.pad
            width: (handle.part?.width ?? 0) + 2 * handle.pad
            height: (handle.part?.inkHeight ?? 0) + 2 * handle.pad
            rotation: handle.part?.rotation ?? 0
            visible: handle.part?.visible ?? false
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor

            property point grab
            property bool dragging: false
            readonly property real reach: Application.styleHints.startDragDistance

            onPressed: mouse => {
                handle.grab = handle.mapToItem(root, mouse.x, mouse.y);
                root.selected = handle.partId;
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
                const from = root.editOf(handle.partId);
                // It holds on to the place the style gave it.
                const settle = value => Math.abs(value) < 6 ? 0 : Math.round(value);
                clock.face.live = {
                    "id": handle.partId,
                    "x": settle((from?.x ?? 0) + dx / clock.face.unit),
                    "y": settle((from?.y ?? 0) + dy / clock.face.unit)
                };
            }
            onReleased: {
                if (handle.dragging)
                    root.change(handle.partId, { "x": clock.face.live.x, "y": clock.face.live.y });
                handle.dragging = false;
                clock.face.live = null;
            }
            onCanceled: {
                handle.dragging = false;
                clock.face.live = null;
            }

            Rectangle {
                anchors.fill: parent
                radius: Appearance.rounding.verysmall
                color: ColorUtils.applyAlpha(Appearance.m3colors.m3primaryFixed, handle.dragging ? 0.16 : handle.containsMouse ? 0.08 : 0)
                border.width: handle.chosen ? 2 : 0
                border.color: Appearance.m3colors.m3primaryFixedDim
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
            DragCursorArea {
                parent: handle.Window.contentItem
                z: 9999
                active: handle.dragging
            }
        }
    }
}
