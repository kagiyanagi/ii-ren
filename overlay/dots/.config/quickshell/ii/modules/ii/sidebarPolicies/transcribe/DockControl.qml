import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * A quiet control beside the microphone button: an icon in a pill over its name, as a
 * navigation bar's item. The name is the current choice, so nothing else has to show it.
 */
RippleButton {
    id: root

    property string symbol: ""
    property string label: ""
    property string tip: ""
    property color colContent: ClockStyle.colOnSurface

    padding: 0
    implicitHeight: column.implicitHeight + ClockStyle.gapSmall * 2
    buttonRadius: ClockStyle.radiusNormal
    buttonRadiusPressed: ClockStyle.radiusSmall
    colBackground: ColorUtils.applyAlpha(root.colContent, 0)
    colBackgroundHover: ColorUtils.applyAlpha(root.colContent, 0.08)
    colRipple: ColorUtils.applyAlpha(root.colContent, 0.1)
    colStateLayer: root.colContent

    contentItem: Item {
        ColumnLayout {
            id: column
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: ClockStyle.gapSmall
                rightMargin: ClockStyle.gapSmall
            }
            spacing: ClockStyle.gapTiny

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: ClockStyle.buttonHeight + ClockStyle.gap
                implicitHeight: ClockStyle.chipHeight
                radius: ClockStyle.pill(implicitHeight)
                color: ColorUtils.applyAlpha(root.colContent, 0.1)

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.symbol
                    iconSize: ClockStyle.iconNormal
                    color: root.colContent
                }
            }
            StyledText {
                id: name
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.label
                font.pixelSize: ClockStyle.textSmall
                font.weight: Font.Medium
                color: root.colContent
                elide: Text.ElideRight
            }
        }
    }

    StyledToolTip {
        text: name.truncated ? `${root.label}\n${root.tip}` : root.tip
    }
}
