import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * Android's Location page, cut down to what GeoClue can say: the switch, whether
 * anything uses it now (never who), and the one thing in this shell that asks
 * for it, the weather. Fits its content: nothing in it opens or closes.
 */
WindowDialog {
    id: root
    backgroundWidth: 380

    readonly property bool on: LocationService.enabled
    readonly property var weather: Config.options.bar.weather

    Component.onCompleted: LocationService.refresh()

    // GeoClue has no signal for InUse that reaches here; asked while this is open only.
    Timer {
        interval: 3000
        repeat: true
        running: root.show
        onTriggered: LocationService.refresh()
    }

    // Wi-Fi's and keep awake's header: the service owns the state, so the switch
    // never toggles itself and a cancelled password prompt leaves it where it was.
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 8

        StyledText {
            Layout.fillWidth: true
            text: Translation.tr("Location")
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.Bold
            color: Appearance.colors.colOnLayer1
            elide: Text.ElideRight
        }

        StyledSwitch {
            checkable: false
            checked: root.on
            enabled: !LocationService.busy
            onClicked: LocationService.toggle()
        }
    }

    // Keep awake's status row: what the switch means right now.
    Rectangle {
        id: statusRow
        Layout.fillWidth: true
        implicitHeight: 56
        radius: Math.min(Appearance.rounding.full, height / 2)
        color: root.on ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
        readonly property color contentColor: root.on ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            MaterialSymbol {
                text: !root.on ? "location_off" : LocationService.inUse ? "my_location" : "location_on"
                iconSize: Appearance.font.pixelSize.hugeass
                fill: root.on ? 1 : 0
                color: statusRow.contentColor
            }

            StyledText {
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.large
                elide: Text.ElideRight
                color: statusRow.contentColor
                // A failure, a cancelled password prompt too, says so in place: a line
                // of its own would resize the card under the pointer.
                text: LocationService.busy ? (LocationService.target ? Translation.tr("Turning on…") : Translation.tr("Turning off…"))
                    : LocationService.failed ? (LocationService.target ? Translation.tr("Couldn't turn location on") : Translation.tr("Couldn't turn location off"))
                    : !root.on ? Translation.tr("Apps can't use your location")
                    : LocationService.inUse ? Translation.tr("In use now")
                    : Translation.tr("Not in use right now")
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 8

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: Translation.tr("Used by")
            font.pixelSize: Appearance.font.pixelSize.normal
            font.bold: true
            color: Appearance.colors.colSubtext
        }

        // The weather's GPS as Android's per-app permission. The row owns the state.
        RippleButton {
            id: weatherRow
            Layout.fillWidth: true
            implicitHeight: 56
            buttonRadius: Appearance.rounding.full
            colBackground: Appearance.colors.colSurfaceContainerHighest
            colBackgroundHover: Appearance.colors.colSurfaceContainerHighestHover
            colRipple: Appearance.colors.colSurfaceContainerHighestActive
            colStateLayer: Appearance.colors.colOnSurface
            onClicked: root.weather.enableGPS = !root.weather.enableGPS

            contentItem: RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 12
                spacing: 10

                MaterialSymbol {
                    text: "partly_cloudy_day"
                    iconSize: 22
                    color: Appearance.colors.colOnSurface
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: Translation.tr("Weather")
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.bold: true
                        color: Appearance.colors.colOnSurface
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: root.weather.enableGPS ? (root.on ? Translation.tr("Uses your location") : Translation.tr("Location off: uses your IP address"))
                            : root.weather.city !== "" ? Translation.tr("Set to %1").arg(root.weather.city)
                            : Translation.tr("Goes by your IP address")
                    }
                }

                StyledSwitch {
                    checkable: false
                    checked: root.weather.enableGPS
                    // Off, the default track is the pill's own colour and vanishes into it
                    inactiveColor: Appearance.colors.colSurfaceContainerLow
                    down: weatherRow.down
                    focusPolicy: Qt.NoFocus
                    onClicked: weatherRow.clicked()
                }
            }

            StyledToolTip {
                text: root.weather.enableGPS ? Translation.tr("Stop the weather using your location") : Translation.tr("Let the weather use your location")
            }
        }
    }

    WindowDialogParagraph {
        Layout.fillWidth: true
        text: Translation.tr("GeoClue estimates where this computer is from nearby Wi-Fi networks and your IP address. Turning it on or off asks for your password.")
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 12

        Item {
            Layout.fillWidth: true
        }

        RippleButton {
            id: doneButton
            buttonRadius: Appearance.rounding.full
            colBackground: Appearance.colors.colPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
            colRipple: Appearance.colors.colPrimaryActive
            implicitHeight: 36
            implicitWidth: doneText.implicitWidth + 48
            onClicked: root.dismiss()

            contentItem: StyledText {
                id: doneText
                text: Translation.tr("Done")
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: Appearance.font.pixelSize.small
                font.variableAxes: ({
                        "wght": 700
                    })
                color: Appearance.colors.colOnPrimary
            }
        }
    }
}
