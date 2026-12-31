import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/**
 * One translated text, over the original: opaque in the colour under it, which is what erases
 * it, and written in the original's colour and size as far as it fits.
 */
Rectangle {
    id: root

    required property var block
    /** Every text read, translated or not: none may be covered. */
    required property var others
    required property size area

    /** The page under it sees the pointer, as a drag from here moves the zoomed picture. */
    property bool hovered: false
    property bool pressed: false

    readonly property real pad: 3
    /** Columns of Japanese or Chinese, whose box is far too narrow for words. */
    readonly property bool columns: root.block.h > root.block.w * 1.6 && root.block.size * root.block.lines < root.block.h * 0.7
    readonly property bool single: root.block.lines === 1 && !root.columns
    readonly property int letters: Math.max(8, Math.round(root.block.size))

    /** How far right it may grow before it meets another text or the screen's edge. */
    readonly property real roomRight: {
        let edge = root.area.width;
        const right = root.block.x + root.block.w;
        for (const other of root.others)
            if (other.x >= right - 4 && other.y < root.block.y + root.block.h && other.y + other.h > root.block.y)
                edge = Math.min(edge, other.x - 6);
        return Math.max(0, edge - right);
    }
    readonly property real wanted: root.single ? Math.min(natural.advanceWidth + 2 * root.pad + 2, root.block.w + Math.min(root.roomRight, Math.max(root.block.w, root.block.h * 6)))
        : root.columns ? Math.min(root.block.h * 0.8, Math.max(root.block.w * 1.2, root.letters * 3)) : root.block.w

    TextMetrics {
        id: natural
        text: root.single ? root.block.translated : ""
        font.family: label.font.family
        font.pixelSize: root.letters
    }

    // Columns stand in the middle of a speech bubble, so they widen both ways.
    x: root.columns ? root.block.x + (root.block.w - root.width) / 2 : root.block.x - root.pad
    y: root.block.y - root.pad
    width: Math.max(root.block.w, root.wanted) + 2 * root.pad
    height: root.block.h + 2 * root.pad
    radius: Appearance.rounding.unsharpenmore
    color: root.block.under

    StyledText {
        id: label
        anchors {
            fill: parent
            margins: root.pad
        }
        text: root.block.translated
        color: root.block.written
        renderType: Text.QtRendering // stays sharp under the zoom
        wrapMode: root.single ? Text.NoWrap : Text.WordWrap
        elide: Text.ElideRight
        horizontalAlignment: root.columns ? Text.AlignHCenter : undefined
        verticalAlignment: Text.AlignVCenter
        fontSizeMode: root.single ? Text.HorizontalFit : Text.Fit // ink is less tall than a line of Text
        minimumPixelSize: 7
        font.pixelSize: root.letters
        lineHeight: 1
    }

    // Hover and press in the text's own colour, as the box has the picture's.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: root.block.written
        opacity: root.pressed ? 0.10 : root.hovered ? 0.08 : 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }
}
