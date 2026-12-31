import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.functions

/**
 * The picture a screen's lock shows: its own or the desktop's, and how big, which is what a
 * subject is laid over it by. Without a plane (Settings' preview) it is read from the file.
 */
Item {
    id: root

    property string screenName: ""
    // The screen's WallpaperImage, or null.
    property var plane: null

    readonly property var background: Config.options.background
    readonly property string ownPath: FileUtils.trimFileProtocol(String(root.background.lockscreenWallpaperPath ?? ""))
    // The lock's own fills the plane; the desktop's keeps its framing.
    readonly property bool separate: root.plane ? root.plane.lockShowsOwnPicture
        : root.background.useSeparateLockscreenWallpaper && root.ownPath !== "" && root.ownPath !== root.desktopPath
    readonly property string desktopPath: root.plane && root.plane.committedFramingKey !== "" ? root.plane.committedFramingKey
        : WallpaperLayout.sourcePathFor(root.screenName)
    readonly property string path: root.separate ? root.ownPath : root.desktopPath
    readonly property bool isVideo: Wallpapers.isVideoFile(root.path)
    readonly property var player: !root.plane ? null : root.separate ? root.plane.lockscreenVideoPlayer : root.plane.videoPlayer
    // What is played for it: the desktop's may have a screen-sized copy.
    readonly property string playedPath: !root.separate && root.background.videoPlaybackSource === root.path && (root.background.videoPlaybackPath ?? "") !== ""
        ? root.background.videoPlaybackPath : root.path

    // Asked for only by a cut-out of the user's own; the others bring their picture's size.
    property bool measured: false
    readonly property size size: {
        if (root.plane && !root.separate)
            return Qt.size(root.plane.fileWidth, root.plane.fileHeight);
        if (root.isVideo) {
            const rect = root.plane?.lockscreenVideoRect;
            return rect && rect.width > 0 ? Qt.size(rect.width, rect.height) : Qt.size(16, 9);
        }
        return probe.implicitHeight > 0 ? Qt.size(probe.implicitWidth, probe.implicitHeight) : Qt.size(16, 9);
    }

    // Only its proportions are wanted: a small decode has them.
    Image {
        id: probe
        visible: false
        asynchronous: true
        sourceSize.height: 512
        source: root.measured && root.path !== "" && !root.isVideo && (root.separate || !root.plane) ? LockTheme.fileUrl(root.path) : ""
    }
}
