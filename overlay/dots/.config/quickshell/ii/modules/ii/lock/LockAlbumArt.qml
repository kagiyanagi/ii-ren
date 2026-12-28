import QtQuick
import QtQuick.Effects
import qs.modules.common
import qs.services

/** The playing track's cover as the lock's wallpaper, over the real one. */
Item {
    id: root

    readonly property var conf: Config.options.lock.albumArt
    readonly property bool shown: MprisController.activePlayer !== null && art.status === Image.Ready && String(art.source) !== ""

    opacity: root.shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity {
        animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(this)
    }

    Image {
        id: art
        anchors.fill: parent
        visible: false
        source: MprisController.artUrl ?? ""
        // The next cover takes over once it is there, without the wallpaper in between.
        retainWhileLoading: true
        sourceSize.width: 1024
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: parent
        source: art
        autoPaddingEnabled: false
        blurEnabled: root.conf.blur > 0.001
        blurMax: 64
        blurMultiplier: 1
        blur: root.conf.blur
        saturation: root.conf.filter === "grayscale" ? -1 : 0
        brightness: root.conf.filter === "dark" ? -0.25 : 0
        colorization: root.conf.filter === "tint" ? 0.7 : 0
        colorizationColor: Appearance.colors.colPrimary
        // One picture until the cover changes, however often the lock redraws.
        layer.enabled: true
    }
}
