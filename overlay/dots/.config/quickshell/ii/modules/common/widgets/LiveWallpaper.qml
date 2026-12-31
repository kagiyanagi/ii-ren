import QtQuick
import qs
import qs.services
import qs.modules.common

/**
 * A video wallpaper playing in a preview, cropped to fill. Lies over the still picture the
 * preview shows anyway and fades in once there is a frame; nothing for any other file.
 * Plays only while it can be seen.
 */
Item {
    id: root

    property string path: ""
    property bool playing: true

    // Scrolled out of its page is out of sight too.
    readonly property Item page: {
        let item = root.parent;
        while (item && item.contentY === undefined)
            item = item.parent;
        return item;
    }
    readonly property bool inView: {
        const page = root.page;
        // Read for the binding: mapToItem alone does not follow a scroll.
        if (!page || isNaN(page.contentY + page.contentHeight))
            return true;
        const top = root.mapToItem(page, 0, 0).y;
        return top < page.height && top + root.height > 0;
    }
    readonly property bool wanted: root.playing && root.visible && root.inView && (root.Window.window?.visible ?? false)
        && !GlobalStates.screenLocked && Wallpapers.isVideoFile(root.path)
    readonly property bool shows: root.player?.hasVideo ?? false

    property Item player: null
    function sync(): void {
        const held = root.player;
        root.player = root.wanted ? WallpaperPreviews.take(root, root.path) : null;
        WallpaperPreviews.leave(held);
    }
    onWantedChanged: root.sync()
    onPathChanged: if (root.player) root.sync()
    Component.onDestruction: WallpaperPreviews.leave(root.player)

    clip: true
    ShaderEffect {
        readonly property Item picture: root.player?.picture ?? null
        readonly property real cover: picture ? Math.max(root.width / picture.width, root.height / picture.height) : 1
        anchors.centerIn: parent
        width: (picture?.width ?? 0) * cover
        height: (picture?.height ?? 0) * cover
        visible: picture !== null && opacity > 0
        property var source: picture
        opacity: root.shows ? 1 : 0
        Behavior on opacity {
            enabled: !Appearance.reducedMotion
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }
}
