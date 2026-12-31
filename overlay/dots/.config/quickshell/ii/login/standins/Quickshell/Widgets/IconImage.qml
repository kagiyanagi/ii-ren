import QtQuick

Image {
    property real implicitSize: 0
    sourceSize: Qt.size(implicitSize, implicitSize)
    asynchronous: true
}
