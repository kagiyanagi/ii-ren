import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/** A setting of the chat under the message box: its icon, its value, and the popover it opens. */
RippleButton {
    id: root

    property string symbol: ""
    property string label: ""
    property string tip: ""
    /** Its popover is open: the chip says where the card came from. */
    property bool open: false
    property bool critical: false
    default property alias leading: leadingSlot.data

    readonly property color colContent: root.critical ? ClockStyle.colOnErrorContainer
        : root.open ? ClockStyle.colOnSecondaryContainer : ClockStyle.colOnSurfaceVariant

    padding: 0
    implicitHeight: 32
    implicitWidth: root.label.length > 0 ? row.implicitWidth + ClockStyle.gapSmall * 2 + ClockStyle.gapTiny : 32
    buttonRadius: ClockStyle.pill(32)
    buttonRadiusPressed: ClockStyle.radiusSmall
    colBackground: root.critical ? ClockStyle.colErrorContainer : root.open ? ClockStyle.colSecondaryContainer : "transparent"
    colBackgroundHover: root.critical ? ClockStyle.colErrorContainerHover : root.open ? ClockStyle.colSecondaryContainerHover : ClockStyle.colSurfaceHover
    colRipple: ClockStyle.colSurfaceActive
    colStateLayer: root.colContent

    contentItem: Item {
        RowLayout {
            id: row
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: ClockStyle.gapSmall
                rightMargin: ClockStyle.gapSmall
            }
            spacing: ClockStyle.gapTiny + 2

            Item {
                id: leadingSlot
                visible: children.length > 0
                implicitWidth: childrenRect.width
                implicitHeight: childrenRect.height
            }
            MaterialSymbol {
                Layout.fillWidth: root.label.length === 0
                horizontalAlignment: Text.AlignHCenter
                visible: root.symbol.length > 0
                text: root.symbol
                iconSize: ClockStyle.iconSmall + 2
                fill: root.open || root.critical ? 1 : 0
                color: root.colContent
            }
            StyledText {
                id: name
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: text.length > 0
                text: root.label
                font.pixelSize: ClockStyle.textSmall
                font.weight: Font.Medium
                color: root.colContent
                elide: Text.ElideRight
            }
        }
    }

    StyledToolTip {
        text: root.tip
        extraVisibleCondition: !root.open && root.tip.length > 0
    }
}
