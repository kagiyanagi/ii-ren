import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * A quiet control beside the microphone button: an icon in a pill over its name, as a
 * navigation bar's item: the pill alone answers the pointer. The name is the current
 * choice, so nothing else has to show it.
 */
RippleButton {
    id: root

    property string symbol: ""
    property string label: ""
    property string tip: ""
    property color colContent: ClockStyle.colOnSurface

    padding: 0
    implicitWidth: Math.max(pill.implicitWidth, name.implicitWidth) + ClockStyle.gapSmall * 2
    implicitHeight: column.implicitHeight + ClockStyle.gapSmall * 2
    rippleEnabled: false
    colBackground: "transparent"
    colBackgroundHover: "transparent"
    colStateLayer: "transparent"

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
                id: pill
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: ClockStyle.buttonHeight + ClockStyle.gap
                implicitHeight: ClockStyle.chipHeight
                radius: root.down ? ClockStyle.radiusSmall : ClockStyle.pill(implicitHeight)
                // The resting tint with the state's film on it: hover 0.08, focus and press 0.10.
                color: ColorUtils.applyAlpha(root.colContent, 0.1 + (root.down || root.visualFocus ? 0.1 : root.hovered ? 0.08 : 0))
                Behavior on color {
                    animation: ClockStyle.motionFast.colorAnimation.createObject(this)
                }
                Behavior on radius {
                    enabled: !ClockStyle.reducedMotion
                    animation: ClockStyle.motionSpatial.numberAnimation.createObject(this)
                }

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
