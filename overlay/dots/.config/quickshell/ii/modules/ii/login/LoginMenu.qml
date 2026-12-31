pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

/**
 * One choice of several, grown out of the button that asked for it: who logs in, into which
 * session, on which keyboard layout. It has the keyboard while it is open (arrows, Enter,
 * Esc) and hands it back when it goes.
 */
Item {
    id: root

    // [{ title, note, symbol, picture (a Component), chosen }]
    property var entries: []
    // The button it belongs to, and the surface it must stay on.
    property Item opener: null
    property real margin: 16
    readonly property bool shown: root.wanted
    property bool wanted: false
    property int cursor: -1

    signal picked(index: int)
    signal done

    readonly property point at: root.opener && root.wanted ? root.opener.mapToItem(root.parent, root.opener.width / 2, 0) : root.lastAt
    property point lastAt
    property bool below: false

    readonly property real rowHeight: 48
    readonly property real inset: 8
    implicitWidth: Math.max(200, Math.min(360, rows.implicitWidth)) + 2 * root.inset
    implicitHeight: Math.min(rows.implicitHeight, 6.5 * root.rowHeight) + 2 * root.inset
    width: implicitWidth
    height: implicitHeight
    x: Math.max(root.margin, Math.min((root.parent?.width ?? 0) - width - root.margin, root.at.x - width / 2))
    y: root.below ? root.at.y + (root.opener?.height ?? 0) + 16 : root.at.y - height - 16
    transformOrigin: root.at.x < root.x + width * 0.3 ? (root.below ? Item.TopLeft : Item.BottomLeft)
        : root.at.x > root.x + width * 0.7 ? (root.below ? Item.TopRight : Item.BottomRight) : root.below ? Item.Top : Item.Bottom
    scale: Appearance.animationCurves.arrowPopupScale
    opacity: 0
    visible: root.wanted || motion.closeAnim.running

    function open(opener: Item): void {
        root.opener = opener;
        const top = opener.mapToItem(root.parent, opener.width / 2, 0);
        root.below = root.parent.height - top.y - opener.height > top.y;
        root.lastAt = top;
        root.cursor = -1;
        root.wanted = true;
        root.forceActiveFocus();
        motion.open();
        const chosen = root.entries.findIndex(entry => entry.chosen);
        list.contentY = Math.max(0, Math.min(rows.implicitHeight - list.height, (chosen - 2) * root.rowHeight));
    }
    function close(): void {
        if (!root.wanted)
            return;
        root.wanted = false;
        motion.close();
        root.done();
    }
    function toggle(opener: Item): void {
        if (root.wanted)
            root.close();
        else
            root.open(opener);
    }
    function pick(index: int): void {
        root.close();
        root.picked(index);
    }
    function step(by: int): void {
        const from = root.cursor >= 0 ? root.cursor : Math.max(by > 0 ? -1 : 0, root.entries.findIndex(entry => entry.chosen));
        const count = root.entries.length;
        root.cursor = ((from + by) % count + count) % count;
        const y = root.cursor * root.rowHeight;
        list.contentY = Math.max(y + root.rowHeight - list.height, Math.min(list.contentY, y));
    }
    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Down:
        case Qt.Key_Tab:
            root.step(1);
            break;
        case Qt.Key_Up:
        case Qt.Key_Backtab:
            root.step(-1);
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (root.cursor >= 0)
                root.pick(root.cursor);
            else
                root.close();
            break;
        case Qt.Key_Escape:
            root.close();
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    ArrowPopupMotion {
        id: motion
        target: root
    }

    StyledRectangularShadow {
        target: card
    }
    Rectangle {
        id: card
        anchors.fill: parent
        radius: Appearance.rounding.large
        color: Appearance.m3colors.m3surfaceContainer
    }
    // What is between the rows is the menu's too.
    MouseArea {
        anchors.fill: parent
    }

    StyledFlickable {
        id: list
        anchors {
            fill: parent
            margins: root.inset
        }
        clip: contentHeight > height
        interactive: contentHeight > height
        contentHeight: rows.implicitHeight

        ColumnLayout {
            id: rows
            width: list.width
            spacing: 0

            Repeater {
                model: root.entries
                RippleButton {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property color colContent: row.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface

                    Layout.fillWidth: true
                    implicitHeight: root.rowHeight
                    implicitWidth: line.implicitWidth + 24
                    focusPolicy: Qt.NoFocus
                    buttonRadius: Appearance.rounding.normal
                    toggled: row.modelData.chosen === true
                    colBackgroundToggled: Appearance.colors.colSecondaryContainer
                    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                    colRippleToggled: Appearance.colors.colSecondaryContainerActive
                    colStateLayer: row.colContent
                    onClicked: root.pick(row.index)

                    contentItem: Item {
                        implicitWidth: line.implicitWidth
                        StateOverlay {
                            anchors {
                                fill: parent
                                margins: -row.padding
                            }
                            radius: row.buttonRadius
                            contentColor: row.colContent
                            focused: root.cursor === row.index
                        }
                        RowLayout {
                            id: line
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                                leftMargin: 4
                                rightMargin: 4
                            }
                            spacing: 12

                            Loader {
                                visible: active
                                active: row.modelData.picture !== undefined
                                sourceComponent: row.modelData.picture ?? null
                                onLoaded: item.person = row.modelData.person
                            }
                            MaterialSymbol {
                                visible: (row.modelData.symbol ?? "") !== ""
                                text: row.modelData.symbol ?? ""
                                iconSize: Appearance.font.pixelSize.huge
                                fill: row.toggled ? 1 : 0
                                color: row.colContent
                            }
                            StyledText {
                                Layout.fillWidth: true
                                Layout.maximumWidth: 260
                                text: row.modelData.title
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: row.colContent
                            }
                            StyledText {
                                visible: text !== ""
                                text: row.modelData.note ?? ""
                                textFormat: Text.PlainText
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                            }
                            MaterialSymbol {
                                visible: row.toggled
                                text: "check"
                                iconSize: Appearance.font.pixelSize.larger
                                color: row.colContent
                            }
                        }
                    }
                }
            }
        }
    }
}
