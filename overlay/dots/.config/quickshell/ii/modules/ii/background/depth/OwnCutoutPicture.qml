import QtQuick
import qs.services
import qs.modules.common.functions

/**
 * A cut-out of the user's own in its place on the wallpaper (services/OwnCutout.qml). Fills
 * the box the wallpaper covers; every window that draws one draws it with this.
 */
Item {
    id: root

    property var own: null
    property real fileWidth: 1
    property real fileHeight: 1
    readonly property alias picture: picture
    readonly property bool ready: picture.status === Image.Ready
    readonly property real aspect: picture.implicitHeight > 0 ? picture.implicitWidth / picture.implicitHeight : 1
    readonly property var place: SubjectPlacement.normalize(root.own)
    readonly property var wallpaper: SubjectPlacement.picture(root.width, root.height, root.fileWidth, root.fileHeight)
    readonly property var box: SubjectPlacement.box(root.place, root.wallpaper, root.aspect)

    Image {
        id: picture
        x: root.box.x
        y: root.box.y
        width: root.box.width
        height: root.box.height
        rotation: root.place.angle
        mirror: root.place.flip
        source: root.own ? "file://" + root.own.image.split("/").map(encodeURIComponent).join("/") : ""
        // One decode whatever the size it is drawn at, so a resize never loads it again.
        sourceSize.height: 2160
        fillMode: Image.Stretch
        asynchronous: true
        smooth: true
        mipmap: true
        antialiasing: true
        onStatusChanged: if (root.own && (picture.status === Image.Ready || picture.status === Image.Error))
            OwnCutout.report(root.own.image, picture.status === Image.Error, root.aspect)
    }
}
