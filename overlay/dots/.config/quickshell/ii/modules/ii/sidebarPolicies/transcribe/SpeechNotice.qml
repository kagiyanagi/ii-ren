pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.usage.limits

/** The tab's card for a SpeechIssue: what stands between the user and their text, and the fix. */
Rectangle {
    id: root

    SpeechIssue {
        id: issue
    }

    readonly property var notice: issue.notice
    readonly property bool wanted: root.notice !== null
    readonly property color colContent: root.shownNotice?.serious ? ClockStyle.colOnErrorContainer : ClockStyle.colOnSecondaryContainer

    // The last notice stays readable while the card leaves.
    property var shownNotice: null
    onNoticeChanged: if (root.notice) root.shownNotice = root.notice

    visible: opacity > 0
    opacity: root.wanted ? 1 : 0
    Behavior on opacity {
        enabled: !ClockStyle.reducedMotion
        animation: ClockStyle.motionFast.numberAnimation.createObject(this)
    }

    implicitHeight: column.implicitHeight + ClockStyle.gapLarge * 2
    radius: ClockStyle.radiusCard
    color: root.shownNotice?.serious ? ClockStyle.colErrorContainer : ClockStyle.colSecondaryContainer

    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: ClockStyle.cardPadding
            rightMargin: ClockStyle.cardPadding
        }
        spacing: ClockStyle.gap

        RowLayout {
            Layout.fillWidth: true
            spacing: ClockStyle.gap

            MaterialSymbol {
                Layout.alignment: Qt.AlignTop
                text: root.shownNotice?.symbol ?? ""
                iconSize: ClockStyle.iconNormal
                fill: 1
                color: root.colContent
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.shownNotice?.title ?? ""
                    font.pixelSize: ClockStyle.textNormal
                    font.weight: Font.DemiBold
                    color: root.colContent
                    wrapMode: Text.Wrap
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.shownNotice?.detail ?? ""
                    font.pixelSize: ClockStyle.textSmall
                    color: root.colContent
                    opacity: 0.8
                    wrapMode: Text.Wrap
                }
            }
        }

        StyledProgressBar {
            Layout.fillWidth: true
            visible: issue.downloading
            value: SpeechToText.downloadProgress
            trackColor: Qt.alpha(root.colContent, 0.16)
        }

        Flow {
            Layout.fillWidth: true
            visible: (root.shownNotice?.actions.length ?? 0) > 0
            spacing: ClockStyle.gapSmall

            Repeater {
                model: root.shownNotice?.actions ?? []

                LimitsTintButton {
                    required property var modelData
                    height_: ClockStyle.chipHeight
                    symbol: modelData.symbol
                    label: modelData.label
                    colContent: root.colContent
                    onClicked: modelData.run()
                }
            }
        }
    }
}
