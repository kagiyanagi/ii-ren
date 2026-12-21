import QtQuick

/**
 * The cursor of a drag in progress, laid over what is being dragged. Qt picks the
 * cursor by position alone, so without it a child's pointing hand shows through
 * mid-drag. It exists only while `active` and takes no button, hover or wheel:
 * the drag underneath is untouched.
 */
MouseArea {
    property bool active: false

    anchors.fill: parent
    z: 1
    visible: active
    acceptedButtons: Qt.NoButton
    cursorShape: Qt.ClosedHandCursor
}
