pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

/**
 * Android's Fast Pair card, as legacy ii-ren's: a nearby device in pairing
 * mode is offered in a corner with one filled Connect, and the chevron opens
 * snooze, ignore and mute. Once the link holds, the connected card takes over.
 */
Scope {
    id: root

    // Opens the card with no candidate, to see it without a pair of earbuds.
    IpcHandler {
        target: "fastPair"

        function toggle(): void {
            FastPair.popupShown = !FastPair.popupShown;
        }
    }

    readonly property var snoozePresets: [
        { label: Translation.tr("10m"), ms: 600000 },
        { label: Translation.tr("30m"), ms: 1800000 },
        { label: Translation.tr("1h"), ms: 3600000 },
        { label: Translation.tr("6h"), ms: 21600000 }
    ]

    component Chip: DialogButton {
        padding: 8
        implicitHeight: 32
        colBackground: Appearance.colors.colSurfaceContainerHighest
        colBackgroundHover: Appearance.colors.colSurfaceContainerHighestHover
        colBackgroundActive: Appearance.colors.colSurfaceContainerHighestActive
        colRipple: Appearance.colors.colSurfaceContainerHighestActive
        colEnabled: Appearance.colors.colOnSurface
        colStateLayer: Appearance.colors.colOnSurface
    }

    component SectionLabel: StyledText {
        Layout.topMargin: 4
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colOnSurfaceVariant
    }

    BluetoothCornerCard {
        id: card

        property bool optionsOpen: false

        layerNamespace: "quickshell:fastPairPopup"
        shown: FastPair.popupShown
        corner: Config.options.bluetooth.fastPair.popupCorner
        device: FastPair.candidate
        title: FastPair.candidate?.name || Translation.tr("Bluetooth device")
        statusIsError: FastPair.failed || (FastPair.agentUnavailable && !FastPair.busy)
        status: {
            if (FastPair.agentUnavailable && !FastPair.busy)
                return Translation.tr("Can't pair: the pairing helper isn't running");
            if (FastPair.failed)
                return Translation.tr("Couldn't connect, try again");
            if (!FastPair.busy)
                return Translation.tr("Nearby and ready to pair");
            if (FastPair.candidate?.connected)
                return Translation.tr("Connected");
            if (FastPair.candidate?.paired)
                return Translation.tr("Connecting…");
            return Translation.tr("Pairing…");
        }

        onShownChanged: {
            if (card.shown)
                card.optionsOpen = false;
        }
        onDismissed: FastPair.dismiss(FastPair.options.snoozeSeconds * 1000)

        Binding {
            target: FastPair
            property: "interacting"
            value: card.hovered || card.optionsOpen
        }

        // Reserved, so the card does not jump when a connect starts (TASTE 4.1).
        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: progress.implicitWidth
            implicitHeight: progress.implicitHeight

            StyledIndeterminateProgressBar {
                id: progress
                anchors.fill: parent
                opacity: FastPair.busy ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
        }

        // Held visible at zero height so the column's spacing does not pop.
        Revealer {
            Layout.fillWidth: true
            vertical: true
            reveal: card.optionsOpen
            visible: true

            ColumnLayout {
                // Explicit: taken from the Revealer it would depend on itself.
                width: card.contentWidth
                spacing: 8

                SectionLabel {
                    text: Translation.tr("Snooze this device")
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: root.snoozePresets

                        Chip {
                            required property var modelData
                            Layout.fillWidth: true
                            buttonText: modelData.label
                            onClicked: FastPair.dismiss(modelData.ms)
                        }
                    }
                }

                Chip {
                    Layout.fillWidth: true
                    colEnabled: Appearance.colors.colError
                    buttonText: Translation.tr("Never show this device")
                    onClicked: FastPair.ignoreCandidate()
                }

                SectionLabel {
                    text: Translation.tr("Mute all pairing cards")
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: root.snoozePresets

                        Chip {
                            required property var modelData
                            Layout.fillWidth: true
                            buttonText: modelData.label
                            onClicked: FastPair.muteAll(modelData.ms)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            IconToolbarButton {
                Layout.fillHeight: false
                implicitHeight: 40
                text: "expand_more"
                rotation: card.optionsOpen ? 180 : 0
                onClicked: card.optionsOpen = !card.optionsOpen

                Behavior on rotation {
                    animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
                }

                StyledToolTip {
                    text: card.optionsOpen ? Translation.tr("Fewer options") : Translation.tr("More options")
                }
            }

            // The one filled control (TASTE 2.1). Disabled is the whole
            // control at 0.4.
            DialogButton {
                Layout.fillWidth: true
                implicitHeight: 40
                enabled: !FastPair.busy && !FastPair.agentUnavailable
                opacity: enabled ? 1 : 0.4
                colBackground: Appearance.colors.colPrimary
                colBackgroundHover: Appearance.colors.colPrimaryHover
                colBackgroundActive: Appearance.colors.colPrimaryActive
                colRipple: Appearance.colors.colPrimaryActive
                colStateLayer: Appearance.colors.colOnPrimary
                colEnabled: Appearance.colors.colOnPrimary
                colDisabled: Appearance.colors.colOnPrimary
                buttonText: Translation.tr("Connect")
                onClicked: FastPair.connectCandidate()

                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
        }
    }
}
