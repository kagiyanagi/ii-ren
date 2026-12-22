import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/**
 * A menu drawn inside its host surface rather than in a popup window (the
 * lock screen, a pane, an image tile), in the desktop menu's look: Launcher3
 * popup rows in runs on a large-cornered card, popping on ArrowPopupMotion.
 * The host sets `open`, places the card and points `transformOrigin` at what
 * opened it; `visible` follows the motion so the exit plays. Rows are
 * ContextMenuList entries (`visible: false` drops one). Past `maxHeight` the
 * rows scroll.
 */
Item {
    id: root

    property var rows: []
    property bool open: false
    property string title: ""
    property real menuWidth: 320
    property real maxHeight: Infinity
    readonly property real menuPadding: 8
    signal activated(var entry)
    signal closed()

    readonly property real titleBlock: root.title.length > 0 ? titleText.implicitHeight + 8 : 0
    implicitWidth: root.menuWidth
    implicitHeight: Math.min(root.maxHeight, root.titleBlock + list.implicitHeight + root.menuPadding * 2)
    width: implicitWidth
    height: implicitHeight

    // Resting values per ArrowPopupMotion; it drives both.
    visible: opacity > 0.001
    opacity: 0
    scale: Appearance.animationCurves.arrowPopupScale

    ArrowPopupMotion {
        id: motion
        target: root
        onClosed: root.closed()
    }
    function _play(): void {
        if (!Appearance.reducedMotion) {
            if (root.open)
                motion.open();
            else
                motion.close();
            return;
        }
        root.scale = 1;
        root.opacity = root.open ? 1 : 0;
        if (!root.open)
            root.closed();
    }
    onOpenChanged: root._play()
    Component.onCompleted: {
        if (root.open)
            root._play();
    }

    StyledRectangularShadow {
        target: card
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Appearance.rounding.large
        color: Appearance.m3colors.m3surfaceContainer

        // The card takes every click, so none reaches what is under it.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            preventStealing: true
            onClicked: mouse => mouse.accepted = true
        }

        StyledText {
            id: titleText
            x: root.menuPadding + 16
            y: root.menuPadding + 4
            text: root.title
            visible: root.title.length > 0
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colSubtext
        }

        StyledFlickable {
            id: flick
            x: root.menuPadding
            y: root.menuPadding + root.titleBlock
            width: parent.width - root.menuPadding * 2
            height: parent.height - y - root.menuPadding
            contentWidth: width
            contentHeight: list.implicitHeight
            interactive: contentHeight > height
            clip: interactive

            ContextMenuList {
                id: list
                width: flick.width
                rows: (root.rows ?? []).filter(row => row && row.visible !== false)
                dense: false
                popup: true
                hostRadius: card.radius
                hostPadding: root.menuPadding
                enabled: root.open
                onActivated: (entry, row) => root.activated(entry)
            }
        }
    }
}
