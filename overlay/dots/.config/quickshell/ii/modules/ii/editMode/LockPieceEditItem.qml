pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/**
 * One piece of the lock screen on Edit Mode's Lock screen tab: it is dragged from anywhere on
 * it, sized from its corner, and has its menu on a right click and on the button at its top.
 * A toolbar's own buttons keep their reordering (LockIslandEditItem), so there the area lies
 * under them.
 */
Item {
    id: root

    required property var pieces
    required property string piece
    readonly property var info: root.pieces.catalog[root.piece]
    readonly property Item target: root.pieces.item(root.piece)
    readonly property bool isToolbar: root.info.pressed === true
    readonly property bool selected: root.pieces.selectedPiece === root.piece
    readonly property bool moving: root.pieces.movingPiece === root.piece
    readonly property bool shown: root.target.visible && root.width > 1 && root.height > 1

    x: root.target.x
    y: root.target.y
    width: root.target.width
    height: root.target.height
    visible: root.shown

    component Grab: MouseArea {
        id: grab
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        preventStealing: true
        cursorShape: root.moving ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onWheel: wheel => wheel.accepted = true
        function scene(mouse: var): point {
            return grab.mapToItem(null, mouse.x, mouse.y);
        }
        onPressed: mouse => {
            if (mouse.button === Qt.LeftButton)
                root.pieces.press(root.piece, grab.scene(mouse));
        }
        onPositionChanged: mouse => {
            if (grab.pressedButtons & Qt.LeftButton)
                root.pieces.move(grab.scene(mouse), Boolean(mouse.modifiers & Qt.ControlModifier));
        }
        onReleased: mouse => {
            if (mouse.button === Qt.LeftButton)
                root.pieces.drop();
        }
        onCanceled: root.pieces.cancel()
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.pieces.openMenu(root.piece, grab.scene(mouse));
        }
    }

    Grab {
        id: area
        parent: root.isToolbar ? root.target : root
        z: root.isToolbar ? -1 : 0
    }
    // The password's own box is most of its toolbar and takes no order.
    Loader {
        active: root.piece === "field"
        parent: root.piece === "field" ? root.pieces.surface.islandItems.main.password : root
        anchors.fill: parent
        z: 100
        sourceComponent: Grab {}
    }
    DragCursorArea {
        parent: root.Window.contentItem
        z: 9999
        active: root.moving
    }

    Rectangle {
        id: halo
        anchors.fill: parent
        anchors.margins: -8
        visible: opacity > 0.001
        opacity: root.selected || root.moving ? 1 : area.containsMouse ? 0.5 : 0
        radius: root.isToolbar ? height / 2 : Appearance.rounding.large
        color: Qt.alpha(Appearance.colors.colPrimary, 0.08)
        border.color: Appearance.colors.colPrimary
        border.width: 2
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(halo)
        }
    }

    // ── Size ─────────────────────────────────────────────────────────────────
    readonly property var size: root.info.size ?? null
    readonly property var section: root.size ? Config.options.lock[root.size.section] : null
    property var sizing: null

    function setSize(value: real): void {
        const size = root.size;
        const stepped = Math.round(value / size.step) * size.step;
        root.section[size.key] = Math.round(Math.max(size.from, Math.min(size.to, stepped)) * 100) / 100;
    }
    function endSizing(): void {
        if (!root.sizing)
            return;
        Config.recordLockSize(root.size.section, root.size.key, root.sizing.before, root.section[root.size.key]);
        root.sizing = null;
        // A turn later, so what the last step moved lands without travelling.
        Qt.callLater(() => root.pieces.surface.resizingPiece = false);
    }

    Loader {
        anchors.fill: parent
        active: root.size !== null
        sourceComponent: Item {
            ResizeGrip {
                id: grip
                shown: !root.moving
                sideways: root.piece === "field"
                // From the piece's middle as it was: the piece moves under the pointer as it grows.
                function reach(mouse: var): real {
                    const at = root.pieces.toSurface(grip.mapToItem(null, mouse.x, mouse.y));
                    return Math.max(1, Math.hypot(at.x - root.sizing.x, root.piece === "field" ? 0 : at.y - root.sizing.y));
                }
                onPressed: mouse => {
                    root.pieces.flushNudge();
                    root.pieces.select(root.piece);
                    root.pieces.surface.resizingPiece = true;
                    root.sizing = { "x": root.x + root.width / 2, "y": root.y + root.height / 2,
                        "before": root.section[root.size.key] };
                    root.sizing.reach = grip.reach(mouse);
                }
                onPositionChanged: mouse => {
                    if (root.sizing)
                        root.setSize(root.sizing.before * grip.reach(mouse) / root.sizing.reach);
                }
                onReleased: root.endSizing()
                onCanceled: root.endSizing()
                onDoubleClicked: {
                    const before = root.section[root.size.key];
                    root.sizing = null;
                    root.setSize(root.size.key === "fieldWidth" ? 360 : root.size.key === "zoomPercent" ? 100 : 1);
                    Config.recordLockSize(root.size.section, root.size.key, before, root.section[root.size.key]);
                }
            }

            Rectangle {
                visible: root.sizing !== null
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.top
                anchors.bottomMargin: 10
                implicitWidth: readout.implicitWidth + 18
                implicitHeight: readout.implicitHeight + 8
                radius: Appearance.rounding.full
                color: Appearance.colors.colPrimary
                StyledText {
                    id: readout
                    anchors.centerIn: parent
                    readonly property real value: root.section[root.size.key]
                    text: root.size.key === "fieldWidth" ? `${Math.round(readout.value)} px`
                        : `${Math.round(readout.value * (root.size.key === "zoomPercent" ? 1 : 100))}%`
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnPrimary
                }
            }
        }
    }

    // ── Menu ─────────────────────────────────────────────────────────────────
    // On a toolbar it hangs at the left: at the right are the last button's badge and the grip.
    Item {
        id: menuHandle
        readonly property bool atLeft: root.isToolbar
        visible: opacity > 0.001
        opacity: root.moving || root.sizing !== null ? 0 : 1
        scale: opacity > 0.5 ? 1 : 0.7
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(menuHandle)
        }
        Behavior on scale {
            animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(menuHandle)
        }
        x: menuHandle.atLeft ? -12 : root.width - width + 6
        y: menuHandle.atLeft ? -12 : -6
        width: menuHandle.atLeft ? 28 : 40
        height: menuHandle.atLeft ? 28 : 40

        Rectangle {
            id: menuGrip
            anchors.centerIn: parent
            width: 22
            height: 22
            radius: Appearance.rounding.verysmall
            color: menuArea.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(menuGrip)
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: "more_horiz"
                iconSize: 15
                color: menuArea.containsMouse ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
            }
        }
        MouseArea {
            id: menuArea
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.pieces.openMenu(root.piece,
                menuGrip.mapToItem(null, menuGrip.width / 2, menuGrip.height))
        }
    }
}
