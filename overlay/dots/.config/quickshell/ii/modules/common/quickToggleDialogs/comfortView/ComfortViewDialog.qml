import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * Comfort View's page: the switch, what it is doing now, how strong it is and whether
 * it keeps Night Light's hours. Its own dialog, not a section of Eye protection: that
 * one already holds three (TASTE 2.7). Fits its content: nothing in it opens or closes.
 */
WindowDialog {
    id: root

    readonly property bool on: ComfortView.active && !ComfortView.paused

    // Location's header: the service owns the state, so the switch never toggles itself.
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 8

        StyledText {
            Layout.fillWidth: true
            text: Translation.tr("Comfort View")
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.Bold
            color: Appearance.colors.colOnLayer1
            elide: Text.ElideRight
        }

        StyledSwitch {
            checkable: false
            checked: ComfortView.active
            onClicked: ComfortView.toggle()
        }
    }

    // Location's status row: on, until when, or which screen filter has paused it.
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
                text: ComfortView.paused ? "pause_circle" : "visibility"
                iconSize: Appearance.font.pixelSize.hugeass
                fill: root.on ? 1 : 0
                color: statusRow.contentColor
            }

            StyledText {
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.large
                elide: Text.ElideRight
                color: statusRow.contentColor
                text: ComfortView.statusText
            }
        }
    }

    // One run, as Night Light's section in Eye protection: its switch, its slider.
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 4

        ConfigSlider {
            text: Translation.tr("Intensity")
            from: 0
            to: 100
            value: ComfortView.intensity
            onMoved: ComfortView.setIntensity(value)
        }

        ConfigSwitch {
            iconSize: Appearance.font.pixelSize.larger
            buttonIcon: "night_sight_auto"
            text: Translation.tr("Automatic")
            description: Translation.tr("With Night Light, %1 to %2").arg(Hyprsunset.from).arg(Hyprsunset.to)
            checked: ComfortView.automatic
            onCheckedChanged: {
                if (checked !== ComfortView.automatic)
                    ComfortView.setAutomatic(checked);
            }
        }
    }

    WindowDialogParagraph {
        Layout.fillWidth: true
        text: Translation.tr("Softens colour, warms it and dims the brightest whites, for long sessions. Works with Night Light; a screen filter pauses it.")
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
