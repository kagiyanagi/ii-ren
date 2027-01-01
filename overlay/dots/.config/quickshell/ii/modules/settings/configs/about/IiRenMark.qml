import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/** ii-ren's mark, the flower in a cookie of the README's banner, in the theme's colours. */
Item {
    id: root
    implicitWidth: 112
    implicitHeight: implicitWidth
    readonly property real size: Math.min(width, height)

    MaterialCookie {
        anchors.centerIn: parent
        sides: 12
        implicitSize: root.size
        color: Appearance.colors.colPrimary
    }

    Rectangle {
        anchors.centerIn: parent
        width: root.size * 0.56
        height: width
        radius: width / 2
        color: Appearance.colors.colOnPrimary
    }

    SineCookie {
        anchors.centerIn: parent
        sides: 5
        implicitSize: root.size * 0.42
        amplitude: implicitSize * 0.11
        color: Appearance.colors.colPrimary
    }

    Rectangle {
        anchors.centerIn: parent
        width: root.size * 0.1
        height: width
        radius: width / 2
        color: Appearance.colors.colOnPrimary
    }
}
