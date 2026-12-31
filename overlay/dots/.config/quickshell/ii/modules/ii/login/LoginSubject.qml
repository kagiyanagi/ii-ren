import QtQuick
import QtQuick.Effects
import qs.modules.common
import qs.modules.ii.background.depth
import qs.services

/**
 * The wallpaper's subject again, in front of the clock, as LockDepth draws it: a cut-out of
 * one's own in its place, the Depth effect's still one, or a playing video through its matte.
 * It wears the dim and the desaturation, never the blur.
 */
Item {
    id: root

    // { image, own, matte, x, y, width, height, sourceWidth, sourceHeight }
    required property var subject
    required property LoginPicture picture
    property real dim: 0
    property real desaturation: 0

    readonly property real sourceWidth: root.subject.sourceWidth ?? root.picture.size.width
    readonly property real sourceHeight: root.subject.sourceHeight ?? root.picture.size.height
    // The cut-out's place in its file, through the picture's own cover fit.
    readonly property real cover: Math.max(root.width / root.sourceWidth, root.height / root.sourceHeight)
    readonly property real shiftX: (root.width - root.sourceWidth * root.cover) / 2
    readonly property real shiftY: (root.height - root.sourceHeight * root.cover) / 2

    layer.enabled: true
    layer.effect: MultiEffect {
        autoPaddingEnabled: false
        saturation: -root.desaturation
        colorization: root.dim
        colorizationColor: "black"
    }

    Loader {
        anchors.fill: parent
        active: root.subject.own !== undefined && root.subject.own !== null
        sourceComponent: OwnCutoutPicture {
            own: Object.assign({}, root.subject.own, { "image": root.subject.image })
            fileWidth: root.sourceWidth
            fileHeight: root.sourceHeight
        }
    }
    Image {
        visible: !root.subject.own && !root.subject.matte
        x: root.shiftX + (root.subject.x ?? 0) * root.cover
        y: root.shiftY + (root.subject.y ?? 0) * root.cover
        width: (root.subject.width ?? 0) * root.cover
        height: (root.subject.height ?? 0) * root.cover
        source: visible && root.subject.image ? LockTheme.fileUrl(root.subject.image) : ""
        asynchronous: true
        smooth: true
        mipmap: true
    }
    Loader {
        x: root.shiftX
        y: root.shiftY
        width: root.sourceWidth * root.cover
        height: root.sourceHeight * root.cover
        active: (root.subject.matte ?? "") !== ""
        sourceComponent: Item {
            opacity: film.ready && matte.ready ? 1 : 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            DepthVideoFollower {
                id: film
                anchors.fill: parent
                source: root.picture.picture.path
                leader: root.picture.player
            }
            DepthVideoFollower {
                id: matte
                anchors.fill: parent
                source: root.subject.matte
                leader: root.picture.player
            }
            ShaderEffectSource {
                id: filmTexture
                anchors.fill: parent
                sourceItem: film
                hideSource: true
                visible: false
            }
            ShaderEffectSource {
                id: matteTexture
                anchors.fill: parent
                sourceItem: matte
                hideSource: true
                visible: false
            }
            ShaderEffect {
                anchors.fill: parent
                property var picture: filmTexture
                property var matte: matteTexture
                fragmentShader: Qt.resolvedUrl("../background/shaders/depthVideoCutout.frag.qsb")
            }
        }
    }
}
