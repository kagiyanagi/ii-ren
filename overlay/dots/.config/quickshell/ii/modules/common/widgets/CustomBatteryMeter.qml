import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.modules.common.widgets.batteryMeter as Meter

Item {
    id: root

    // Legacy's Evolution X / Iconify set, chosen with battery.style "custom".
    property string style: Config.options.bar.battery.custom.style ?? "filled"
    property int showPercentage: Config.options.bar.battery.custom.percentage ?? 1 // 0: hidden, 1: inside, 2: outside
    property bool showChargingIndicator: Config.options.bar.battery.custom.chargingIndicator ?? true
    property bool showPercentSign: Config.options.bar.battery.custom.percentSign ?? true

    property real percentage: Battery.percentage ?? 1.0
    property bool isCharging: Battery.isCharging ?? false
    property bool isPluggedIn: Battery.isPluggedIn ?? false
    property bool isLow: percentage <= (Config.options.battery.low / 100)
    property bool isCritical: percentage <= (Config.options.battery.critical / 100)
    property bool vertical: false
    // Off when the host shows the outside percentage itself (the bar's
    // Material pill puts it in its label); displayOutsideText still says when.
    property bool drawOutsideText: true

    property color highlightColor: (isLow && !isCharging) ? Appearance.colors.colError : Appearance.colors.colOnSecondaryContainer
    // `isCritical` was wired end to end and read by nothing, so critical and merely low
    // rendered identically. The error *container* is the one token that separates them
    // without inventing a recipe DESIGN.md does not carry: the track itself goes red,
    // the content keeps colError from `isLow`.
    property color trackColor: (isCritical && !isCharging) ? Appearance.colors.colErrorContainer : Appearance.colors.colSecondaryContainer
    property color contentColor: (isLow && !isCharging) ? Appearance.colors.colError : Appearance.colors.colOnSecondaryContainer

    readonly property int percentageInt: Math.round(percentage * 100)
    readonly property string percentageText: percentageInt.toString() + (showPercentSign ? "%" : "")
    readonly property string rawPercentageText: percentageInt.toString()

    // Does this style support rendering text inside the icon?
    readonly property bool supportsInsideText: {
        return style !== "landscape_line" && style !== "landscape_signal" && style !== "text";
    }

    // Should outside percentage text be displayed?
    readonly property bool displayOutsideText: {
        if (root.style === "text") return false; // Handled internally by text component
        if (root.showPercentage === 2) return true;
        if (root.showPercentage === 1 && !root.supportsInsideText) return true; // Fallback for line/signal
        return false;
    }

    // Should inside text be displayed?
    readonly property bool displayInsideText: {
        return root.showPercentage === 1 && root.supportsInsideText && (!root.isCharging || !root.showChargingIndicator);
    }

    implicitWidth: mainLayout.implicitWidth
    implicitHeight: mainLayout.implicitHeight

    // Spatial animation for smooth battery level fill transitions
    property real animatedPercentage: percentage
    Behavior on animatedPercentage {
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }

    // Charging animation pulse timer for dotted/circle effects
    property real chargingPulse: 0
    Timer {
        id: chargingTimer
        interval: 100
        running: root.isCharging && (root.style === "dotted" || root.style === "circle" || root.style === "big_dotted_circle" || root.style === "landscape_signal")
        repeat: true
        onTriggered: {
            root.chargingPulse = (root.chargingPulse + 1) % 16;
        }
    }

    // Layout containing the battery icon and optional outside percentage text
    RowLayout {
        id: mainLayout
        anchors.centerIn: parent
        spacing: 6

        // Main Battery Graphic
        Item {
            id: iconContainer
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: iconLoader.implicitWidth
            implicitHeight: iconLoader.implicitHeight

            Loader {
                id: iconLoader
                anchors.centerIn: parent
                sourceComponent: {
                    switch (root.style) {
                    case "circle": return circleComponent;
                    case "dotted": return dottedComponent;
                    case "filled_circle": return filledCircleComponent;
                    case "big_circle": return bigCircleComponent;
                    case "big_dotted_circle": return bigDottedComponent;
                    case "portrait": return portraitComponent;
                    case "landscape": return landscapeRightComponent;
                    case "landscape_left": return landscapeLeftComponent;
                    case "landscape_ios": return landscapeIosComponent;
                    case "landscape_line": return landscapeLineComponent;
                    case "landscape_musku": return landscapeMuskuComponent;
                    case "landscape_origami": return landscapeOrigamiComponent;
                    case "landscape_signal": return landscapeSignalComponent;
                    case "filled": case "landscape_pill": return filledComponent;
                    case "text": return textOnlyComponent;
                    default: return filledComponent;
                    }
                }
            }
        }

        // Outside Percentage Text (Shown only when showPercentage == 2 or fallback)
        StyledText {
            id: outsideText
            Layout.alignment: Qt.AlignVCenter
            visible: root.displayOutsideText && root.drawOutsideText
            text: root.percentageText
            color: root.contentColor
            font {
                pixelSize: Appearance.font.pixelSize.smaller
                weight: Font.DemiBold
            }
        }
    }

    // Each style is drawn in batteryMeter/; the round ones share a file and
    // differ only in the geometry passed here.
    Component {
        id: circleComponent
        Meter.ArcGauge {
            meter: root
            size: 20
            arcRadius: 7.5 // design-ok: ring geometry, not a corner radius
            strokeWidth: 2.5
            trackCap: ShapePath.RoundCap
            levelCap: ShapePath.RoundCap
            minSweep: 1
            boltSize: Appearance.font.pixelSize.smaller - 2
            textSize: Appearance.font.pixelSize.smaller - 3
        }
    }

    Component {
        id: dottedComponent
        Meter.DotRing {
            meter: root
            count: 12
            size: 20
            ringRadius: 7.5 // design-ok: ring geometry, not a corner radius
            dotSize: 2.4
            boltSize: Appearance.font.pixelSize.smaller - 2
            textSize: Appearance.font.pixelSize.smaller - 3
        }
    }

    Component {
        id: filledCircleComponent
        // A real ring, not a disc with a hole painted in the bar's colour: the hole
        // shows whatever the meter sits on. A 4px stroke at 7 spans the old 5-to-9 donut.
        Meter.ArcGauge {
            meter: root
            size: 20
            arcRadius: 7 // design-ok: ring geometry, not a corner radius
            strokeWidth: 4
            trackCap: ShapePath.SquareCap
            levelCap: ShapePath.FlatCap
            minSweep: 2
            boltSize: Appearance.font.pixelSize.smaller - 3
            textSize: Appearance.font.pixelSize.smaller - 4
        }
    }

    Component {
        id: bigCircleComponent
        Meter.ArcGauge {
            meter: root
            size: 24
            arcRadius: 9.5 // design-ok: ring geometry, not a corner radius
            strokeWidth: 3.2
            trackCap: ShapePath.RoundCap
            levelCap: ShapePath.RoundCap
            minSweep: 1
            boltSize: Appearance.font.pixelSize.smaller
            textSize: Appearance.font.pixelSize.smaller - 2
        }
    }

    Component {
        id: bigDottedComponent
        Meter.DotRing {
            meter: root
            count: 16
            size: 24
            ringRadius: 9.5 // design-ok: ring geometry, not a corner radius
            dotSize: 2.8
            boltSize: Appearance.font.pixelSize.smaller
            textSize: Appearance.font.pixelSize.smaller - 2
        }
    }

    Component {
        id: portraitComponent
        Meter.Portrait { meter: root }
    }

    Component {
        id: landscapeRightComponent
        Meter.Landscape { meter: root }
    }

    Component {
        id: landscapeLeftComponent
        Meter.Landscape { meter: root; nubOnLeft: true }
    }

    Component {
        id: landscapeIosComponent
        Meter.LandscapeIos { meter: root }
    }

    Component {
        id: landscapeLineComponent
        Meter.LandscapeLine { meter: root }
    }

    Component {
        id: landscapeMuskuComponent
        Meter.LandscapeMusku { meter: root }
    }

    Component {
        id: landscapeOrigamiComponent
        Meter.LandscapeOrigami { meter: root }
    }

    Component {
        id: landscapeSignalComponent
        Meter.LandscapeSignal { meter: root }
    }

    Component {
        id: filledComponent
        Meter.FilledPill { meter: root }
    }

    Component {
        id: textOnlyComponent
        Meter.TextOnly { meter: root }
    }
}
