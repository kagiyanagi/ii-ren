pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/** Settings → Notifications → History: what NotificationHistory kept, by app, newest first. */
ContentPage {
    id: page
    forceWidth: false
    property bool showBackButton: false
    signal goBack()

    property string query: ""
    property string expandedApp: ""
    readonly property bool recording: Config.options.notifications.history.enable
    readonly property bool hasEntries: NotificationHistory.entries.length > 0
    readonly property var groups: NotificationHistory.entries && NotificationHistory.groups(page.query)

    function plainBody(entry) {
        return NotificationUtils.processNotificationBody(entry.body, entry.appName).replace(/<[^>]*>/g, "").trim();
    }

    ConfigSubPageHeader {
        visible: page.showBackButton
        title: Translation.tr("Notification history")
        onBack: page.goBack()
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 8
            spacing: 8
            visible: page.hasEntries

            MaterialTextField {
                Layout.fillWidth: true
                placeholderText: Translation.tr("Search notifications")
                onTextChanged: page.query = text
            }

            RippleButtonWithIcon {
                id: clearButton
                // Asks once more in place: there is no way back.
                property bool armed: false
                materialIcon: "delete_sweep"
                mainText: clearButton.armed ? Translation.tr("Tap again to clear") : Translation.tr("Clear all")
                onClicked: {
                    if (clearButton.armed)
                        NotificationHistory.clear();
                    clearButton.armed = !clearButton.armed;
                }

                Timer {
                    interval: 4000
                    running: clearButton.armed
                    onTriggered: clearButton.armed = false
                }
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: 320
            visible: page.groups.length === 0

            PagePlaceholder {
                shape: MaterialShape.Shape.Circle
                icon: page.hasEntries ? "search_off" : page.recording ? "notifications" : "history_toggle_off"
                title: page.hasEntries ? Translation.tr("No matches")
                    : page.recording ? Translation.tr("No notifications yet") : Translation.tr("Notification history is off")
                description: page.hasEntries ? Translation.tr("No saved notification contains this text.")
                    : page.recording ? Translation.tr("Notifications you receive from now on show up here.")
                    : Translation.tr("Turn it on under Notifications to keep what you receive.")
            }
        }

        Repeater {
            // Keyed, so a notification that comes in meanwhile folds nothing shut.
            model: ScriptModel {
                objectProp: "appName"
                values: page.groups
            }

            delegate: Rectangle {
                id: card
                required property var modelData
                readonly property var latest: card.modelData.items[0]
                readonly property bool expanded: page.expandedApp === card.modelData.appName
                // Rows are made at the first opening, a page of them at a time.
                property int shownRows: 0
                onExpandedChanged: if (card.expanded && card.shownRows === 0) card.shownRows = 30
                Component.onCompleted: if (card.expanded) card.shownRows = 30

                Layout.fillWidth: true
                implicitHeight: cardColumn.implicitHeight + 8
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1

                ColumnLayout {
                    id: cardColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 4
                    }
                    spacing: 0

                    RippleButton {
                        Layout.fillWidth: true
                        implicitHeight: headerRow.implicitHeight + 20
                        buttonRadius: Appearance.rounding.small
                        colBackground: "transparent"
                        colBackgroundHover: Appearance.colors.colLayer1Hover
                        colRipple: Appearance.colors.colLayer1Active
                        onClicked: page.expandedApp = card.expanded ? "" : card.modelData.appName

                        contentItem: Item {
                            RowLayout {
                                id: headerRow
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                    leftMargin: 12
                                    rightMargin: 12
                                }
                                spacing: 12

                                NotificationAppIcon {
                                    appIcon: card.modelData.appIcon
                                    summary: card.latest.summary
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: card.modelData.appName || Translation.tr("Unknown app")
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.weight: Font.DemiBold
                                        color: Appearance.colors.colOnLayer1
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: card.expanded
                                            ? (card.modelData.items.length === 1 ? Translation.tr("1 notification")
                                                : Translation.tr("%1 notifications").arg(card.modelData.items.length))
                                            : [card.latest.summary, page.plainBody(card.latest)].filter(s => s).join(" · ")
                                        textFormat: Text.PlainText
                                        maximumLineCount: 1
                                        elide: Text.ElideRight
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtext
                                    }
                                }

                                StyledText {
                                    text: NotificationUtils.getFriendlyNotifTimeString(card.latest.time)
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }

                                MaterialSymbol {
                                    text: "expand_more"
                                    iconSize: Appearance.font.pixelSize.larger
                                    color: Appearance.colors.colSubtext
                                    rotation: card.expanded ? 180 : 0
                                    Behavior on rotation {
                                        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
                                    }
                                }
                            }
                        }
                    }

                    Revealer {
                        Layout.fillWidth: true
                        vertical: true
                        reveal: card.expanded

                        ColumnLayout {
                            width: parent.width
                            spacing: 12

                            Repeater {
                                model: card.modelData.items.slice(0, card.shownRows)

                                delegate: ColumnLayout {
                                    id: entry
                                    required property var modelData
                                    required property int index

                                    Layout.fillWidth: true
                                    Layout.leftMargin: 12
                                    Layout.rightMargin: 12
                                    Layout.topMargin: entry.index === 0 ? 8 : 0
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: entry.modelData.summary
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            font.weight: Font.DemiBold
                                            color: Appearance.colors.colOnLayer1
                                        }

                                        StyledText {
                                            text: Qt.locale().toString(new Date(entry.modelData.time),
                                                "d MMM, " + Config.options.time.format)
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colSubtext
                                        }
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        visible: text !== ""
                                        text: page.plainBody(entry.modelData)
                                        textFormat: Text.PlainText
                                        wrapMode: Text.Wrap
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colOnLayer1
                                    }
                                }
                            }

                            DialogButton {
                                Layout.leftMargin: 4
                                visible: card.modelData.items.length > card.shownRows
                                buttonText: Translation.tr("Show more")
                                onClicked: card.shownRows += 30
                            }

                            Item { implicitHeight: 1 }
                        }
                    }
                }
            }
        }
    }
}
