import QtQuick
import QtQuick.Shapes
import qs.modules.common

// Styles 1, 3 and 4: Circle (LineageOS / OxygenOS / AOSP), Filled Circle (Iconify)
// and Big Circle (EvoX). A track ring and a level arc from twelve o'clock; the
// three differ only in the numbers CustomBatteryMeter passes.
Item {
    id: gauge

    required property Item meter
    required property real size
    required property real arcRadius
    required property real strokeWidth
    required property int trackCap
    required property int levelCap
    // The shortest arc drawn, so an empty battery still shows where it starts.
    required property real minSweep
    required property real boltSize
    required property real textSize

    implicitWidth: gauge.size
    implicitHeight: gauge.size

    Shape {
        anchors.fill: parent
        layer.enabled: true
        layer.smooth: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: gauge.meter.trackColor
            strokeWidth: gauge.strokeWidth
            fillColor: "transparent"
            capStyle: gauge.trackCap
            PathAngleArc {
                centerX: gauge.size / 2
                centerY: gauge.size / 2
                radiusX: gauge.arcRadius
                radiusY: gauge.arcRadius
                startAngle: 0
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeColor: gauge.meter.highlightColor
            strokeWidth: gauge.strokeWidth
            fillColor: "transparent"
            capStyle: gauge.levelCap
            PathAngleArc {
                centerX: gauge.size / 2
                centerY: gauge.size / 2
                radiusX: gauge.arcRadius
                radiusY: gauge.arcRadius
                startAngle: -90
                sweepAngle: Math.max(gauge.minSweep, gauge.meter.animatedPercentage * 360)
            }
        }
    }

    CenterContent {
        anchors.fill: parent
        meter: gauge.meter
        boltSize: gauge.boltSize
        textSize: gauge.textSize
    }
}
