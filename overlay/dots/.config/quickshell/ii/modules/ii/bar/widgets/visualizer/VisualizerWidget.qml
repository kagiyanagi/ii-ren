import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/** The music as a row of small bars. Out of the bar while nothing plays, unless told to stay. */
Item {
    id: root

    property bool vertical: false

    readonly property var conf: Config.options.bar.visualizer
    readonly property bool playing: MprisController.activePlayer?.isPlaying ?? false
    readonly property bool shown: root.playing || !root.conf.hideWhenIdle
    readonly property real thickness: 3
    readonly property real span: root.conf.bars * root.thickness * 2 - root.thickness
    readonly property real maxLength: (root.vertical ? Appearance.sizes.verticalBarWidth : Appearance.sizes.baseBarHeight) * 0.5

    visible: root.shown
    implicitWidth: !root.shown ? 0 : root.vertical ? Appearance.sizes.verticalBarWidth : root.span
    implicitHeight: !root.shown ? 0 : root.vertical ? root.span : Appearance.sizes.baseBarHeight

    AudioTap {
        wanted: root.visible
    }

    Grid {
        anchors.centerIn: parent
        rows: root.vertical ? root.conf.bars : 1
        columns: root.vertical ? 1 : root.conf.bars
        spacing: root.thickness

        Repeater {
            model: root.conf.bars

            // A cell of fixed size, so the music moves paint and never the bar's layout.
            Item {
                id: cell
                required property int index
                // Set straight from the sample: 30 a second is the animation already.
                readonly property real length: root.thickness
                    + Math.round(AudioBands.level(cell.index, root.conf.bars) * (root.maxLength - root.thickness))
                width: root.vertical ? root.maxLength : root.thickness
                height: root.vertical ? root.thickness : root.maxLength

                Rectangle {
                    anchors.centerIn: parent
                    width: root.vertical ? cell.length : root.thickness
                    height: root.vertical ? root.thickness : cell.length
                    radius: root.thickness / 2
                    color: root.playing ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }
                }
            }
        }
    }
}
