import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.ii.background.wallpaper

/**
 * A wallpaper video at preview size, drawn once into a texture that every preview in its
 * window samples (WallpaperPreviews.qml). It stands outside the window's edge rather than
 * hidden: a hidden item's new frame does not make its window draw.
 */
Item {
    id: root

    required property string path
    property int users: 0
    signal forgotten

    readonly property bool hasVideo: surface.hasVideo
    readonly property alias picture: picture
    readonly property real lines: 540

    // The screen-sized copy, where the wallpaper itself plays one.
    readonly property var background: Config.options.background
    readonly property string file: FileUtils.trimFileProtocol(root.background.videoPlaybackSource === root.path && root.background.videoPlaybackPath
        ? root.background.videoPlaybackPath : root.path)

    Item {
        id: picture
        readonly property rect frame: surface.pictureRect
        x: -width
        y: -height
        height: root.lines
        width: Math.round(root.lines * (frame.height > 0 ? frame.width / frame.height : 16 / 9))
        layer.enabled: true
        layer.smooth: true
        layer.mipmap: true

        QtVideoSurface {
            id: surface
            anchors.fill: parent
            videoSource: root.file.split("/").map(encodeURIComponent).join("/")
            playing: root.users > 0
        }
    }

    // In step with the wallpaper itself when it is the same one, also after the pause
    // between two pages that show it.
    readonly property bool plays: root.users > 0 && root.hasVideo
    onPlaysChanged: {
        const leader = Object.values(DepthEffect.planes).find(plane => plane?.playedVideoPath === root.path)?.videoPlayer;
        if (root.plays && leader)
            surface.player.position = leader.position;
    }

    Timer {
        running: root.users <= 0
        interval: 2000
        onTriggered: root.destroy()
    }
    Component.onDestruction: root.forgotten()
}
