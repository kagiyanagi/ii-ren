import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The one loud control of the tab: a circle that records, a rounded square that stops, and
 * the loading shape while the text is being made. Its size never changes.
 */
RippleButton {
    id: root

    readonly property bool recording: SpeechToText.state === "recording" || SpeechToText.state === "starting"
    readonly property bool working: SpeechToText.state === "transcribing"

    implicitWidth: ClockStyle.fabSizeLarge
    implicitHeight: ClockStyle.fabSizeLarge
    enabled: root.working || root.recording || SpeechToText.problem.length === 0
    // Busy is not disabled: it keeps its colour and only stops answering.
    pointingHandCursor: !root.working
    rippleEnabled: !root.working
    buttonRadius: root.recording ? ClockStyle.radiusLarge : root.height / 2
    buttonRadiusPressed: root.working ? root.buttonRadius : ClockStyle.radiusLarge
    colBackground: root.working ? ClockStyle.colSecondaryContainer : ClockStyle.colPrimary
    colBackgroundHover: root.working ? root.colBackground : ClockStyle.colPrimaryHover
    colRipple: ClockStyle.colPrimaryActive
    colStateLayer: ClockStyle.colOnPrimary
    onClicked: SpeechToText.toggle()

    Keys.onReturnPressed: root.click()
    Keys.onEnterPressed: root.click()

    contentItem: Item {
        MaterialSymbol {
            anchors.centerIn: parent
            visible: !root.working
            text: root.recording ? "stop" : "mic"
            iconSize: ClockStyle.iconLarge + ClockStyle.gapSmall
            fill: 1
            color: ClockStyle.colOnPrimary
        }
        Loader {
            anchors.centerIn: parent
            active: root.working
            sourceComponent: MaterialLoadingIndicator {
                implicitSize: ClockStyle.fabSize
                color: "transparent"
                shapeColor: ClockStyle.colPrimary
                // Kept loaded, a closed sidebar still calls its items visible.
                loading: root.shown
            }
        }
    }

    /** Somebody can see it. */
    property bool shown: true

    StyledToolTip {
        text: root.working ? Translation.tr("Turning speech into text")
            : root.recording ? Translation.tr("Stop and transcribe (Space)") : Translation.tr("Record (Space)")
    }
}
