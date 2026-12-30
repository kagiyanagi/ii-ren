pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * Every limit of the plan: how much of it is spent, a mark where an even spend would be by now,
 * and when it starts over. Opened from the ring under the message box.
 */
AgentPopover {
    id: root

    required property AgentUsage usage

    opensUp: true
    padding: ClockStyle.gapLarge
    onOpened: root.usage.refresh()

    component Bar: ColumnLayout {
        id: bar
        required property var modelData
        readonly property real gone: root.usage.elapsed(bar.modelData)
        readonly property color colAlarm: root.usage.high(bar.modelData.used) ? ClockStyle.colError : ClockStyle.colPrimary

        Layout.fillWidth: true
        spacing: ClockStyle.gapTiny

        RowLayout {
            Layout.fillWidth: true
            spacing: ClockStyle.gapSmall

            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: bar.modelData.label
                font.pixelSize: ClockStyle.textNormal
                color: ClockStyle.colOnSurface
            }
            StyledText {
                text: Translation.tr("%1% used").arg(bar.modelData.used)
                font.family: ClockStyle.fontNumbers
                font.pixelSize: ClockStyle.textSmall
                color: root.usage.high(bar.modelData.used) ? ClockStyle.colError : ClockStyle.colSubtext
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: 12

            StyledProgressBar {
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                valueBarHeight: 6
                value: bar.modelData.used / 100
                highlightColor: bar.colAlarm
                trackColor: ClockStyle.colSecondaryContainer
            }
            Rectangle { // Where an even spend would have reached by now
                visible: bar.gone >= 0
                width: 2
                height: parent.height
                radius: ClockStyle.radiusFull
                x: Math.max(0, Math.min(parent.width - width, parent.width * bar.gone - width / 2))
                color: ClockStyle.colOnSurfaceVariant
            }
        }

        RowLayout {
            Layout.fillWidth: true
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: root.usage.resetText(bar.modelData)
                font.pixelSize: ClockStyle.textSmall
                color: ClockStyle.colSubtext
            }
            StyledText {
                text: root.usage.paceText(bar.modelData)
                font.pixelSize: ClockStyle.textSmall
                color: ClockStyle.colSubtext
            }
        }
    }

    body: ColumnLayout {
        spacing: ClockStyle.gapLarge

        RowLayout {
            Layout.fillWidth: true
            spacing: ClockStyle.gapSmall

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: AgentService.usageLimits?.plan || Translation.tr("Your plan")
                    font.family: ClockStyle.fontTitle
                    font.variableAxes: ClockStyle.axesTitle
                    font.pixelSize: ClockStyle.textLarge
                    color: ClockStyle.colOnSurface
                }
                StyledText { // How old the numbers are, so a stale card says so
                    readonly property real checked: (AgentService.usageLimits?.checked_at ?? 0) * 1000
                    visible: checked > 0
                    font.pixelSize: ClockStyle.textSmall
                    color: ClockStyle.colSubtext
                    text: root.usage.now - checked < 60000 ? Translation.tr("Updated just now")
                        : Translation.tr("Updated %1 ago").arg(root.usage.duration(root.usage.now - checked))
                }
            }
            MaterialLoadingIndicator { // Opening the card asked again
                opacity: AgentService.limitsLoading ? 1 : 0
                implicitSize: 24
                loading: AgentService.limitsLoading && root.shown
            }
        }

        Repeater {
            model: root.usage.groups

            ColumnLayout {
                id: group
                required property var modelData
                Layout.fillWidth: true
                spacing: ClockStyle.gap

                StyledText {
                    visible: text.length > 0
                    text: group.modelData.name
                    font.pixelSize: ClockStyle.textSmall
                    font.weight: Font.DemiBold
                    color: ClockStyle.colSubtext
                }
                Repeater {
                    model: group.modelData.windows
                    Bar {}
                }
            }
        }

        Repeater { // What the bars cannot say: free resets, extra credit
            model: AgentService.usageLimits?.notes ?? []

            StyledText {
                required property string modelData
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: modelData
                font.pixelSize: ClockStyle.textSmall
                color: ClockStyle.colSubtext
            }
        }
    }
}
