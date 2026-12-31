import QtQuick
import qs.modules.common
import qs.modules.ii.background.wallpaper
import qs.services

/**
 * The wallpaper itself, cover-fit: a picture, or a video over the one frame of it that stands
 * while it loads and stays where it cannot play.
 */
Item {
    id: root

    // { path, video, frame }
    property var picture: null
    property bool playing: true
    readonly property bool isVideo: root.picture?.video === true
    readonly property var player: film.item?.player ?? null
    readonly property bool ready: still.status === Image.Ready || (film.item?.hasVideo ?? false)

    // Its proportions, which a cut-out of one's own is laid by.
    readonly property size size: film.item?.hasVideo ? Qt.size(film.item.pictureRect.width, film.item.pictureRect.height)
        : still.implicitHeight > 0 ? Qt.size(still.implicitWidth, still.implicitHeight) : Qt.size(16, 9)

    Image {
        id: still
        anchors.fill: parent
        readonly property string path: (root.isVideo ? root.picture?.frame : root.picture?.path) ?? ""
        source: still.path !== "" ? LockTheme.fileUrl(still.path) : ""
        // An 8K picture is no sharper on a smaller screen, only 130 MB.
        sourceSize: Qt.size(root.width * Screen.devicePixelRatio, root.height * Screen.devicePixelRatio)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        retainWhileLoading: true
    }
    Loader {
        id: film
        anchors.fill: parent
        active: root.isVideo && (root.picture?.path ?? "") !== ""
        sourceComponent: QtVideoSurface {
            videoSource: root.picture.path.split("/").map(encodeURIComponent).join("/")
            playing: root.playing
            visible: hasVideo
        }
    }
}
