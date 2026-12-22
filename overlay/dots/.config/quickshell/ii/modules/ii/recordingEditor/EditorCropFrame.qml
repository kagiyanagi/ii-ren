pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick

/**
 * The crop over the video's own frame: what is cut dims, and in the Crop tab
 * the box drags and its corners resize. Lives inside the rotated VideoOutput,
 * so the pointer arrives in the video's own coordinates.
 */
Item {
    id: root

    required property var editor
    property bool editing: false
    readonly property real boxX: root.editor.cropNX * root.width
    readonly property real boxY: root.editor.cropNY * root.height
    readonly property real boxW: root.editor.cropNW * root.width
    readonly property real boxH: root.editor.cropNH * root.height

    visible: root.editor.cropped

    // What the crop cuts.
    Rectangle {
        width: parent.width
        height: root.boxY
        color: Appearance.colors.colScrim
    }
    Rectangle {
        y: root.boxY + root.boxH
        width: parent.width
        height: parent.height - y
        color: Appearance.colors.colScrim
    }
    Rectangle {
        y: root.boxY
        width: root.boxX
        height: root.boxH
        color: Appearance.colors.colScrim
    }
    Rectangle {
        x: root.boxX + root.boxW
        y: root.boxY
        width: parent.width - x
        height: root.boxH
        color: Appearance.colors.colScrim
    }

    Rectangle {
        id: box
        x: root.boxX
        y: root.boxY
        width: root.boxW
        height: root.boxH
        color: "transparent"
        border.width: 2
        border.color: Appearance.colors.colOnSurface

        MouseArea {
            id: mover
            property point grabOffset
            anchors.fill: parent
            enabled: root.editing
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: mouse => mover.grabOffset = Qt.point(mouse.x / root.width, mouse.y / root.height)
            onPositionChanged: mouse => {
                if (!pressed)
                    return;
                const p = mover.mapToItem(root, mouse.x, mouse.y);
                root.editor.moveCrop(p.x / root.width - mover.grabOffset.x, p.y / root.height - mover.grabOffset.y);
            }
        }
    }

    Repeater {
        model: ["tl", "tr", "bl", "br"]
        delegate: Item {
            id: corner
            required property string modelData
            readonly property bool atLeft: modelData.endsWith("l")
            readonly property bool atTop: modelData.startsWith("t")
            readonly property real arm: 24
            readonly property real thickness: 4

            visible: root.editing
            width: 32
            height: 32
            x: (corner.atLeft ? root.boxX : root.boxX + root.boxW) - width / 2
            y: (corner.atTop ? root.boxY : root.boxY + root.boxH) - height / 2

            // An L inside the corner, thicker than the border, so a box at the
            // frame's edge (which clips anything outside) still shows it.
            Rectangle {
                x: corner.atLeft ? corner.width / 2 : corner.width / 2 - corner.arm
                y: corner.atTop ? corner.height / 2 : corner.height / 2 - corner.thickness
                width: corner.arm
                height: corner.thickness
                radius: Appearance.rounding.unsharpen
                color: Appearance.colors.colOnSurface
            }
            Rectangle {
                x: corner.atLeft ? corner.width / 2 : corner.width / 2 - corner.thickness
                y: corner.atTop ? corner.height / 2 : corner.height / 2 - corner.arm
                width: corner.thickness
                height: corner.arm
                radius: Appearance.rounding.unsharpen
                color: Appearance.colors.colOnSurface
            }

            MouseArea {
                anchors.fill: parent
                preventStealing: true
                cursorShape: corner.atLeft === corner.atTop ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                onPositionChanged: mouse => {
                    if (!pressed)
                        return;
                    const p = mapToItem(root, mouse.x, mouse.y);
                    root.editor.resizeCrop(corner.modelData, Math.max(0, Math.min(1, p.x / root.width)), Math.max(0, Math.min(1, p.y / root.height)));
                }
            }
        }
    }
}
