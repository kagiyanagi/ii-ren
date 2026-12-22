pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

/**
 * Android's Fast Pair card, as legacy ii-ren's: a nearby device in pairing
 * mode, Connect as the one filled pill and the chevron unfolding snooze,
 * mute and ignore. While pairing the cookie morphs; once the link holds,
 * the connected card takes over.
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

    readonly property var presets: [
        { label: Translation.tr("10m"), ms: 600000 },
        { label: Translation.tr("30m"), ms: 1800000 },
        { label: Translation.tr("1h"), ms: 3600000 },
        { label: Translation.tr("6h"), ms: 21600000 }
    ]

    // A full-round row: a glyph and a label from the left.
    component PillRow: RippleButton {
        id: pill
        property string symbol
        property string label
        property color colContent: Appearance.colors.colOnSurface

        Layout.fillWidth: true
        implicitHeight: 44
        buttonRadius: Appearance.rounding.full
        // High has no hover token: the 0.08 film mixed in, as Highest's are.
        colBackground: Appearance.colors.colSurfaceContainerHigh
        colBackgroundHover: ColorUtils.mix(Appearance.colors.colSurfaceContainerHigh, Appearance.colors.colOnSurface, 0.92)
        colRipple: ColorUtils.mix(Appearance.colors.colSurfaceContainerHigh, Appearance.colors.colOnSurface, 0.85)
        colStateLayer: pill.colContent

        contentItem: RowLayout {
            spacing: 12

            MaterialSymbol {
                Layout.leftMargin: 16
                text: pill.symbol
                iconSize: Appearance.font.pixelSize.larger
                color: pill.colContent
            }
            StyledText {
                Layout.fillWidth: true
                text: pill.label
                font.pixelSize: Appearance.font.pixelSize.normal
                color: pill.colContent
            }
        }
    }

    // A label over four duration chips, on a round tile.
    component DurationTile: Rectangle {
        id: tile
        property string label
        signal picked(real ms)

        Layout.fillWidth: true
        implicitHeight: tileColumn.implicitHeight + 28
        radius: card.tileRadius
        color: Appearance.colors.colSurfaceContainerHigh

        ColumnLayout {
            id: tileColumn
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 16
                rightMargin: 12
            }
            spacing: 8

            StyledText {
                text: tile.label
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnSurfaceVariant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: root.presets

                    DialogButton {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 32
                        padding: 8
                        colBackground: Appearance.colors.colSurfaceContainerHighest
                        colBackgroundHover: Appearance.colors.colSurfaceContainerHighestHover
                        colBackgroundActive: Appearance.colors.colSurfaceContainerHighestActive
                        colRipple: Appearance.colors.colSurfaceContainerHighestActive
                        colStateLayer: Appearance.colors.colOnSurface
                        colEnabled: Appearance.colors.colOnSurface
                        buttonText: modelData.label
                        onClicked: tile.picked(modelData.ms)
                    }
                }
            }
        }
    }

    BluetoothCornerCard {
        id: card

        property bool optionsOpen: false

        layerNamespace: "quickshell:fastPairPopup"
        shown: FastPair.popupShown
        corner: Config.options.bluetooth.fastPair.popupCorner
        device: FastPair.candidate
        busy: FastPair.busy
        title: FastPair.candidate?.name || Translation.tr("Bluetooth device")
        statusIsError: FastPair.failed || (FastPair.agentUnavailable && !FastPair.busy)
        status: {
            if (FastPair.agentUnavailable && !FastPair.busy)
                return Translation.tr("The pairing helper isn't running");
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

        // Legacy's place for the options: above the row, which stays put. The
        // column's 8px gap moves inside so a closed Revealer adds nothing.
        Revealer {
            Layout.fillWidth: true
            Layout.bottomMargin: -8
            vertical: true
            reveal: card.optionsOpen
            visible: true

            ColumnLayout {
                // Explicit: taken from the Revealer it would depend on itself.
                width: card.contentWidth
                spacing: 8

                DurationTile {
                    label: Translation.tr("Snooze this device")
                    onPicked: ms => FastPair.dismiss(ms)
                }

                DurationTile {
                    label: Translation.tr("Mute all pairing cards")
                    onPicked: ms => FastPair.muteAll(ms)
                }

                PillRow {
                    symbol: "block"
                    label: Translation.tr("Never show this device")
                    colContent: Appearance.colors.colError
                    onClicked: FastPair.ignoreCandidate()
                }

                Item {}
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            RippleButton {
                implicitWidth: 44
                implicitHeight: 44
                buttonRadius: Appearance.rounding.full
                colBackground: Appearance.colors.colSurfaceContainerHighest
                colBackgroundHover: Appearance.colors.colSurfaceContainerHighestHover
                colRipple: Appearance.colors.colSurfaceContainerHighestActive
                colStateLayer: Appearance.colors.colOnSurface
                onClicked: card.optionsOpen = !card.optionsOpen

                contentItem: MaterialSymbol {
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: "expand_more"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colOnSurface
                    rotation: card.optionsOpen ? 180 : 0

                    Behavior on rotation {
                        animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
                    }
                }

                StyledToolTip {
                    text: card.optionsOpen ? Translation.tr("Fewer options") : Translation.tr("More options")
                }
            }

            // The one filled control (TASTE 2.1).
            RippleButtonWithIcon {
                Layout.fillWidth: true
                implicitHeight: 44
                buttonRadius: Appearance.rounding.full
                centerContent: true
                materialIcon: "bluetooth"
                materialIconFill: false
                mainText: FastPair.busy ? Translation.tr("Connecting") : Translation.tr("Connect")
                textPixelSize: Appearance.font.pixelSize.normal
                mainTextWeight: Font.Medium
                enabled: !FastPair.busy && !FastPair.agentUnavailable
                colBackground: Appearance.colors.colPrimary
                colBackgroundHover: Appearance.colors.colPrimaryHover
                colRipple: Appearance.colors.colPrimaryActive
                colStateLayer: Appearance.colors.colOnPrimary
                colText: Appearance.colors.colOnPrimary
                onClicked: FastPair.connectCandidate()
            }
        }
    }
}
