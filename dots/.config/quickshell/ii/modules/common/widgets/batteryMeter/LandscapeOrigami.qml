import QtQuick
import QtQuick.Shapes
import qs.modules.common

// Style 12: Landscape Origami (EvoX Origami Faceted Geometric).
Item {
    id: origami

    required property Item meter
    readonly property real fillLength: Math.max(0, 20 * origami.meter.animatedPercentage)

    implicitWidth: 25
    implicitHeight: 14

    Shape {
        anchors.fill: parent
        layer.enabled: true
        layer.smooth: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: "transparent"
            fillColor: origami.meter.trackColor
            startX: 2; startY: 1
            PathLine { x: 20; y: 1 }
            PathLine { x: 24; y: 5 }
            PathLine { x: 24; y: 9 }
            PathLine { x: 20; y: 13 }
            PathLine { x: 2; y: 13 }
            PathLine { x: 0; y: 11 }
            PathLine { x: 0; y: 3 }
            PathLine { x: 2; y: 1 }
        }

        ShapePath {
            strokeColor: "transparent"
            fillColor: origami.meter.highlightColor
            startX: 2; startY: 2.5
            PathLine { x: 2 + origami.fillLength; y: 2.5 }
            PathLine { x: 2 + origami.fillLength; y: 11.5 }
            PathLine { x: 2; y: 11.5 }
            PathLine { x: 1; y: 10 }
            PathLine { x: 1; y: 4 }
            PathLine { x: 2; y: 2.5 }
        }
    }

    FillAwareContent {
        anchors.fill: parent
        meter: origami.meter
        fillRect: Qt.rect(1, 2.5, 1 + origami.fillLength, 9)
    }
}
