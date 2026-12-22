pragma ComponentBehavior: Bound

import qs.modules.common
import qs.services
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

/**
 * The filmstrip: the recording's frames, the kept range between two handles
 * (Google Photos' trim bar), the rest dimmed, and the playhead. Press or drag
 * the strip to scrub; drag a handle to move that end.
 */
ColumnLayout {
    id: root

    required property var editor
    readonly property real duration: Math.max(1, root.editor.duration)
    readonly property real startX: strip.width * root.editor.startTime / root.duration
    readonly property real endX: strip.width * root.editor.effectiveEndTime / root.duration
    readonly property real handleWidth: 14
    readonly property bool dragging: scrub.pressed || startGrip.pressed || endGrip.pressed

    spacing: 6

    function timeAt(item: Item, x: real): real {
        const p = item.mapToItem(strip, x, 0).x;
        return Math.max(0, Math.min(1, p / Math.max(1, strip.width))) * root.duration;
    }

    Item {
        id: strip
        Layout.fillWidth: true
        implicitHeight: 64

        ClippingRectangle {
            anchors.fill: parent
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer2

            Row {
                anchors.fill: parent
                Repeater {
                    model: root.editor.thumbnailPaths
                    delegate: Image {
                        required property var modelData
                        width: strip.width / Math.max(1, root.editor.thumbnailPaths.length)
                        height: strip.height
                        source: modelData ? "file://" + encodeURI(modelData) : ""
                        sourceSize.height: strip.height * 2
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        clip: true
                    }
                }
            }

            // What the trim leaves out.
            Rectangle {
                width: root.startX
                height: parent.height
                color: Appearance.colors.colScrim
            }
            Rectangle {
                x: root.endX
                width: parent.width - root.endX
                height: parent.height
                color: Appearance.colors.colScrim
            }
        }

        MouseArea {
            id: scrub
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            onPressed: mouse => root.editor.seek(root.timeAt(scrub, mouse.x))
            onPositionChanged: mouse => {
                if (pressed)
                    root.editor.seek(root.timeAt(scrub, mouse.x));
            }
        }

        // The kept range: a frame with a grip at each end.
        Rectangle {
            x: root.startX
            width: Math.max(root.handleWidth * 2, root.endX - root.startX)
            height: parent.height
            radius: Appearance.rounding.small
            color: "transparent"
            border.width: 3
            border.color: Appearance.colors.colOnSurface
        }

        Rectangle {
            x: Math.max(0, Math.min(strip.width - width, strip.width * root.editor.position / root.duration - width / 2))
            width: 2
            height: parent.height
            color: Appearance.colors.colOnSurface
        }

        TrimGrip {
            id: startGrip
            x: root.startX
            leftSide: true
            onMovedTo: t => root.editor.setStart(t)
        }
        TrimGrip {
            id: endGrip
            x: root.startX + Math.max(root.handleWidth * 2, root.endX - root.startX) - width
            leftSide: false
            onMovedTo: t => root.editor.setEnd(t)
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        TimeLabel {
            text: root.editor.formatTime(root.editor.startTime)
        }
        TimeLabel {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            color: Appearance.colors.colOnSurface
            text: Translation.tr("%1 selected").arg(root.editor.formatTime(root.editor.effectiveEndTime - root.editor.startTime))
        }
        TimeLabel {
            text: root.editor.formatTime(root.editor.effectiveEndTime)
        }
    }

    // The closed hand holds for the whole drag, even off the strip (DESIGN 3.9).
    DragCursorArea {
        parent: root.Window.contentItem
        z: 9999
        active: root.dragging
    }

    component TimeLabel: StyledText {
        font.family: Appearance.font.family.numbers
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colOnSurfaceVariant
        elide: Text.ElideRight
    }

    component TrimGrip: MouseArea {
        id: grip
        required property bool leftSide
        signal movedTo(real t)

        // Where in the grip it was taken, so the trim edge does not jump to the pointer.
        property real pressOffset: 0

        width: root.handleWidth
        height: strip.height
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.SizeHorCursor
        preventStealing: true
        onPressed: mouse => {
            grip.pressOffset = mouse.x - (grip.leftSide ? 0 : grip.width);
            root.editor.pausePlayback();
        }
        onPositionChanged: mouse => {
            if (pressed)
                grip.movedTo(root.timeAt(grip, mouse.x - grip.pressOffset));
        }

        Rectangle {
            anchors.fill: parent
            topLeftRadius: grip.leftSide ? Appearance.rounding.small : 0
            bottomLeftRadius: grip.leftSide ? Appearance.rounding.small : 0
            topRightRadius: grip.leftSide ? 0 : Appearance.rounding.small
            bottomRightRadius: grip.leftSide ? 0 : Appearance.rounding.small
            color: Appearance.colors.colOnSurface

            Rectangle {
                anchors.centerIn: parent
                width: 4
                height: 20
                radius: Appearance.rounding.unsharpen
                color: Appearance.colors.colLayer0
            }
        }
    }
}
