pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.modules.common
import qs.modules.ii.clock.components

/**
 * The last seconds of the microphone as a tape of bars that runs to the left; at rest, the
 * same bars as a line of dots.
 *
 * The bars are made once and used in a ring: a new one only moves the oldest bar to the
 * front, and one Translate carries them all.
 */
Item {
    id: root

    /** Bars arrive and the tape runs. */
    property bool live: false
    property color color: ClockStyle.colOnSecondaryContainer
    /** Kept clear at the left end, for the time. */
    property int inset: 0
    /** What the left end fades into. */
    property color colBehind: ClockStyle.colSecondaryContainer
    /** Text stands where the bars are. */
    property bool covered: false

    readonly property int pitch: 8
    readonly property int count: Math.ceil(root.width / root.pitch) + 2
    /** The helper sends 20 levels a second; two make a bar, or the tape rushes by. */
    readonly property int barTime: 100

    property int head: 0
    property real pending: -1

    function push(value: real): void {
        if (root.pending < 0) {
            root.pending = value;
            return;
        }
        const bar = bars.itemAt(root.head % root.count);
        bar.level = Math.max(root.pending, value);
        bar.place = root.head;
        root.pending = -1;
        root.head += 1;
        if (ClockStyle.reducedMotion) {
            slide.x = -root.head * root.pitch;
        } else {
            run.to = -root.head * root.pitch;
            run.restart();
        }
    }

    /** Back to the line of dots. */
    function rest(): void {
        run.stop();
        root.pending = -1;
        root.head = root.count;
        slide.x = -root.count * root.pitch;
        for (let i = 0; i < bars.count; i++) {
            bars.itemAt(i).level = 0;
            bars.itemAt(i).place = i;
        }
    }

    onCountChanged: Qt.callLater(root.rest)

    implicitHeight: 56
    clip: true

    Connections {
        target: SpeechToText
        enabled: root.live
        function onLevel(value: real): void {
            root.push(value);
        }
    }

    Item {
        visible: !root.covered
        x: root.width
        height: root.height
        transform: Translate {
            id: slide
        }

        // As long as the sound it shows, so the tape never waits for the next bar.
        NumberAnimation {
            id: run
            target: slide
            property: "x"
            duration: root.barTime
        }

        Repeater {
            id: bars
            model: root.count

            Rectangle {
                id: bar
                required property int index
                property int place: bar.index
                property real level: 0
                x: bar.place * root.pitch
                anchors.verticalCenter: parent?.verticalCenter
                width: root.pitch / 2
                height: Math.max(bar.width, Math.round(bar.level * root.height))
                radius: bar.width / 2
                color: root.color
                opacity: bar.level > 0 ? 1 : 0.4
            }
        }
    }

    Rectangle {
        visible: !root.covered
        width: root.inset + ClockStyle.gapHuge * 2
        height: root.height
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: root.colBehind }
            GradientStop { position: root.inset / (root.inset + ClockStyle.gapHuge * 2); color: root.colBehind }
            GradientStop { position: 1; color: Qt.alpha(root.colBehind, 0) }
        }
    }
}
