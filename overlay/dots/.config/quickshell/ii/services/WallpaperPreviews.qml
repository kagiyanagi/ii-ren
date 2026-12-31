pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

/**
 * One player per window and video, however many previews of it that window shows
 * (LiveWallpaper.qml). It stays a moment after the last one lets go: the next page
 * often shows the same wallpaper.
 */
Singleton {
    id: root

    property var players: []

    function windowOf(item: Item): Item {
        let top = item;
        while (top?.parent)
            top = top.parent;
        return top;
    }

    function take(item: Item, path: string): Item {
        const top = root.windowOf(item);
        let player = root.players.find(p => p.parent === top && p.path === path);
        if (!player) {
            player = playerComponent.createObject(top, { "path": path });
            root.players.push(player);
        }
        player.users++;
        return player;
    }

    function leave(player: Item): void {
        if (player)
            player.users--;
    }

    Component {
        id: playerComponent
        WallpaperPreviewPlayer {
            id: player
            onForgotten: root.players = root.players.filter(p => p !== player)
        }
    }
}
