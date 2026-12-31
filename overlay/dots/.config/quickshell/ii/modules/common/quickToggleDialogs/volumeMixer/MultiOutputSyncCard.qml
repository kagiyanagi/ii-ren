import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * Under the devices that play together: one tap measures how far apart they sound and
 * holds the early ones back. The sliders are for headphones no microphone can hear.
 */
Rectangle {
    id: root
    // The dialog's list, held still while a slider is dragged
    required property Flickable list
    required property bool looking
    property bool byHand: false
    // Built at the first opening and kept, so the fold closes over its content
    property bool opened: false
    onByHandChanged: if (byHand) opened = true

    onLookingChanged: if (looking) MultiOutputSync.refresh()
    Component.onCompleted: if (looking) MultiOutputSync.refresh()
    Connections {
        target: MultiOutputSync
        function onGroupChanged() { if (root.looking) MultiOutputSync.refresh(); }
        function onErrorChanged() { if (MultiOutputSync.error !== "") root.byHand = true; }
    }

    function deviceName(name) {
        return Audio.friendlyDeviceName(Audio.sinkNodeByName(name));
    }

    readonly property string status: {
        const names = MultiOutputSync.errorNames.map(name => root.deviceName(name)).join(", ");
        if (MultiOutputSync.measuring)
            return Translation.tr("Playing test sounds. Keep them close to the microphone…");
        switch (MultiOutputSync.error) {
        case "": break;
        case "not-heard": return Translation.tr("Couldn’t hear %1. Hold it to the microphone and try again, or set the delay by ear").arg(names);
        case "no-microphone": return Translation.tr("No microphone to listen with. Set the delay by ear");
        case "microphone-muted": return Translation.tr("The microphone is muted. Unmute it, or set the delay by ear");
        case "gone": return Translation.tr("A device is not connected");
        default: return Translation.tr("Couldn’t measure. Try again, or set the delay by ear");
        }
        if (MultiOutputSync.measured)
            return Translation.tr("In sync. Each device remembers its delay");
        if (root.byHand)
            return Translation.tr("Play something and delay the device you hear first, until the echo is gone");
        return Translation.tr("Take headphones off and hold them all to the microphone, then tap Sync");
    }

    implicitHeight: column.implicitHeight + 24
    radius: Appearance.rounding.large
    color: Appearance.colors.colSurfaceContainerHighest

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                font.bold: true
                color: Appearance.colors.colOnSurface
                text: Translation.tr("One plays late?")
            }

            SelectionGroupButton {
                leftmost: true
                rightmost: true
                horizontalPadding: verticalPadding
                buttonIcon: "tune"
                toggled: root.byHand
                onClicked: root.byHand = !root.byHand

                StyledToolTip {
                    text: Translation.tr("Set the delay by ear")
                }
            }

            SelectionGroupButton {
                leftmost: true
                rightmost: true
                buttonIcon: MultiOutputSync.measuring ? "close" : "graphic_eq"
                buttonText: MultiOutputSync.measuring ? Translation.tr("Stop") : Translation.tr("Sync")
                onClicked: MultiOutputSync.measuring ? MultiOutputSync.stopMeasuring() : MultiOutputSync.measure()
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.topMargin: 4
            wrapMode: Text.WordWrap
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnSurfaceVariant
            text: root.status
        }

        Unfold {
            Layout.fillWidth: true
            shown: root.byHand

            ColumnLayout {
                spacing: 8

                Item { Layout.preferredHeight: 4 }

                Repeater {
                    model: ScriptModel {
                        values: root.opened ? MultiOutputSync.members : []
                    }

                    ColumnLayout {
                        id: member
                        required property string modelData
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            Layout.rightMargin: 4
                            spacing: 8

                            StyledText {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnSurface
                                text: root.deviceName(member.modelData)
                            }
                            StyledText {
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnSurfaceVariant
                                text: Translation.tr("%1 ms").arg(Math.round(slider.value))
                            }
                        }

                        StyledSlider {
                            id: slider
                            readonly property real wait: MultiOutputSync.waits[member.modelData] ?? 0
                            Layout.fillWidth: true
                            from: 0
                            to: Math.max(400, wait)
                            stepSize: 1
                            value: wait
                            usePercentTooltip: false
                            stopIndicatorValues: []
                            Accessible.name: root.deviceName(member.modelData)
                            onMoved: MultiOutputSync.setWait(member.modelData, Math.round(value))
                            onPressedChanged: root.list.interactive = !pressed
                        }
                    }
                }
            }
        }
    }
}
