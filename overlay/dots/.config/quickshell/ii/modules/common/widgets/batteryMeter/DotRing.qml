import QtQuick
import qs.modules.common

// Styles 2 and 5: Dotted Circle (CyanogenMod / Resurrection Remix) and Big Dotted
// Circle (EvoX). Dots on a ring lit from twelve o'clock; while charging, one more
// dot runs round on the meter's pulse.
Item {
    id: ring

    required property Item meter
    required property int count
    required property real size
    required property real ringRadius
    required property real dotSize
    required property real boltSize
    required property real textSize

    implicitWidth: ring.size
    implicitHeight: ring.size

    Repeater {
        model: ring.count

        delegate: Rectangle {
            id: dot
            required property int index
            readonly property real angleRad: (dot.index * 360 / ring.count - 90) * (Math.PI / 180)
            readonly property bool isActive: {
                const level = ring.meter.animatedPercentage;
                if (ring.meter.isCharging && ring.meter.showChargingIndicator)
                    return dot.index <= level * ring.count || Math.floor(ring.meter.chargingPulse % ring.count) === dot.index;
                return (dot.index + 0.5) / ring.count <= level || (level > 0 && dot.index === 0);
            }

            x: ring.size / 2 + ring.ringRadius * Math.cos(dot.angleRad) - width / 2
            y: ring.size / 2 + ring.ringRadius * Math.sin(dot.angleRad) - height / 2
            width: ring.dotSize
            height: ring.dotSize
            radius: Appearance.rounding.full
            color: dot.isActive ? ring.meter.highlightColor : ring.meter.trackColor

            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }
        }
    }

    CenterContent {
        anchors.fill: parent
        meter: ring.meter
        boltSize: ring.boltSize
        textSize: ring.textSize
    }
}
