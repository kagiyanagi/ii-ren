import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

/**
 * What went wrong with the password, in a chip by the field. It grows out of the field
 * and keeps its words while it leaves.
 */
Rectangle {
    id: root

    property string message: ""
    property real maximumWidth: 480
    readonly property bool shown: root.message.length > 0
    // Set in the binding below: a Behavior reads its spec when the write happens.
    property QtObject fadeSpec: Appearance.animation.elementMoveFast
    property QtObject moveSpec: Appearance.animation.elementMoveEnter

    onMessageChanged: if (root.message.length > 0) label.text = root.message
    Component.onCompleted: if (root.message.length > 0) label.text = root.message

    implicitWidth: row.implicitWidth + 32
    implicitHeight: row.implicitHeight + 16
    // A card once it wraps: a pill's arc would cut into the outer lines.
    radius: label.lineCount > 1 ? Appearance.rounding.normal : height / 2
    color: Appearance.colors.colErrorContainer

    opacity: {
        root.fadeSpec = root.shown ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
        return root.shown ? 1 : 0;
    }
    scale: {
        root.moveSpec = root.shown ? Appearance.animation.elementMoveEnter : Appearance.animation.elementMoveExit;
        return root.shown ? 1 : 0.9;
    }
    visible: opacity > 0
    Behavior on opacity {
        NumberAnimation {
            duration: root.fadeSpec.duration
            easing.type: root.fadeSpec.type
            easing.bezierCurve: root.fadeSpec.bezierCurve
        }
    }
    Behavior on scale {
        NumberAnimation {
            duration: root.moveSpec.duration
            easing.type: root.moveSpec.type
            easing.bezierCurve: root.moveSpec.bezierCurve
        }
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 8

        MaterialSymbol {
            id: icon
            text: "error"
            fill: 1
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnErrorContainer
        }
        StyledText {
            id: label
            // Wrapped, not elided: pam_faillock's two sentences both matter.
            Layout.maximumWidth: root.maximumWidth - 32 - icon.implicitWidth - row.spacing
            text: ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Appearance.colors.colOnErrorContainer
        }
    }
}
