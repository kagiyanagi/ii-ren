import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services

/** The lock's battery: Android 16's icon, the percentage, and how long the charge will take. */
Item {
    id: root

    property bool showNote: true
    readonly property bool charging: Battery.isCharging || Battery.isPluggedIn
    readonly property bool done: Battery.chargeLimitReached || (Battery.isFull && root.charging)
    readonly property bool low: !root.charging && Battery.percentage <= Config.options.battery.low / 100
    readonly property color colContent: root.low ? Appearance.m3colors.m3error : Appearance.colors.colOnSurface

    Layout.fillHeight: true
    implicitWidth: row.implicitWidth + 24
    Behavior on implicitWidth {
        enabled: root.width > 0
        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 29
            height: 14

            ClippedProgressBar {
                id: level
                width: 26
                height: 14
                radius: Appearance.rounding.unsharpenmore * 0.75
                value: Battery.percentage
                text: ""
                highlightColor: root.colContent
                trackColor: ColorUtils.transparentize(root.colContent, 0.7)
                textMask: Item {
                    width: 26
                    height: 14
                }
            }
            Rectangle {
                anchors {
                    left: level.right
                    leftMargin: 1
                    verticalCenter: parent.verticalCenter
                }
                width: 2
                height: 6
                radius: 1
                color: Battery.percentage >= 0.98 ? level.highlightColor : level.trackColor
            }
            // The bolt, cut out of the battery by a larger one in the island's colour.
            Repeater {
                model: root.charging ? [{ "size": 17, "color": Appearance.m3colors.m3surfaceContainer }, { "size": 16, "color": root.colContent }] : []
                MaterialSymbol {
                    required property var modelData
                    anchors {
                        verticalCenter: parent.verticalCenter
                        horizontalCenter: parent.right
                        horizontalCenterOffset: -1
                    }
                    text: root.done ? "check" : "bolt"
                    fill: 1
                    iconSize: modelData.size
                    color: modelData.color
                }
            }
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            readonly property string note: root.showNote ? Battery.chargeNote : ""
            text: `${Battery.percent}%` + (note !== "" ? ` • ${note}` : "")
            color: root.colContent
        }
    }
}
