pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * The Bohr picture: one ring per shell with its electrons spaced around it, faster to read
 * than "2, 8, 18, 1". Plain rectangles: no canvas to repaint, no layer.
 */
Item {
    id: root
    required property var shells
    required property color accent
    property int size: 168
    // 0 -> 1: the electrons start together at the top of their ring and fan out. Never past
    // 1, where one would land on its neighbour.
    property real progress: 1

    readonly property real nucleusSize: 16
    readonly property real dotSize: 6
    readonly property real ringGap: (root.size / 2 - root.nucleusSize - root.dotSize) / Math.max(1, root.shells.length)

    implicitWidth: root.size
    implicitHeight: root.size

    Rectangle { // nucleus
        anchors.centerIn: parent
        implicitWidth: root.nucleusSize
        implicitHeight: root.nucleusSize
        radius: Appearance.rounding.full
        color: root.accent
    }

    Repeater {
        model: root.shells
        delegate: Item {
            id: shell
            required property int index
            required property int modelData
            readonly property real ringRadius: root.nucleusSize + root.ringGap * (shell.index + 1)
            // A full shell of 32 is a ring of beads. Only where neighbours would touch does
            // the count take over.
            readonly property bool drawDots: 2 * Math.PI * shell.ringRadius / Math.max(1, shell.modelData) >= root.dotSize * 4 / 3

            anchors.centerIn: parent
            width: shell.ringRadius * 2
            height: shell.ringRadius * 2

            Rectangle {
                anchors.fill: parent
                radius: Appearance.rounding.full
                color: "transparent"
                border.width: 1
                border.color: Appearance.colors.colOutlineVariant
            }

            Repeater {
                model: shell.drawDots ? shell.modelData : 0
                delegate: Rectangle {
                    id: dot
                    required property int index
                    readonly property real angle: (dot.index / shell.modelData) * 2 * Math.PI * root.progress - Math.PI / 2
                    implicitWidth: root.dotSize
                    implicitHeight: root.dotSize
                    radius: Appearance.rounding.full
                    color: root.accent
                    x: shell.ringRadius + Math.cos(dot.angle) * shell.ringRadius - dot.width / 2
                    y: shell.ringRadius + Math.sin(dot.angle) * shell.ringRadius - dot.height / 2
                }
            }

            StyledText { // the occupancy, on the ring's right-hand side
                x: shell.ringRadius * 2 - implicitWidth / 2
                y: shell.ringRadius - implicitHeight / 2
                font.pixelSize: Appearance.font.pixelSize.smallest
                font.family: Appearance.font.family.numbers
                color: Appearance.colors.colOnSurfaceVariant
                text: shell.modelData
                visible: !shell.drawDots
            }
        }
    }
}
