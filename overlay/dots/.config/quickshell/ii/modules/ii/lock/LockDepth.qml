pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.modules.common
import qs.modules.common.functions
import qs.modules.ii.background.depth
import qs.services

/**
 * The wallpaper's subject again, in front of the clock: the Depth effect's cut-out of the
 * lock's picture, or a cut-out of the user's own, laid exactly over the wallpaper by the
 * same chain the desktop's one uses. It wears the lock's dim and desaturation, never its
 * blur, so the subject stands out of a blurred picture.
 */
Item {
    id: root

    property string screenName: ""
    property real dim: 0
    // A preview draws the wallpaper cover-fit at its own size: no plane to follow.
    property bool preview: false

    readonly property var conf: Config.options.lock.depth
    readonly property var background: Config.options.background
    readonly property string picture: root.background.useSeparateLockscreenWallpaper && root.background.lockscreenWallpaperPath
        ? root.background.lockscreenWallpaperPath : root.background.wallpaperPath
    readonly property bool own: root.conf.image !== ""
    readonly property var cutout: {
        if (root.own)
            return null;
        const found = DepthEffect.cutoutFor(DepthEffect.cleanPath(root.picture));
        return found && !found.empty && found.png ? found : null;
    }
    readonly property var plane: root.preview ? null : (DepthEffect.planes[root.screenName] ?? null)

    // Its own name on the list, beside the screen's desktop picture.
    readonly property string wantName: `lock:${root.screenName}`
    function ask(): void {
        DepthEffect.want(root.wantName, root.own ? "" : root.picture);
    }
    onPictureChanged: root.ask()
    onOwnChanged: root.ask()
    Component.onCompleted: root.ask()
    Component.onDestruction: DepthEffect.want(root.wantName, "")

    Loader {
        id: chain
        anchors.fill: parent
        sourceComponent: root.plane ? followed : still
        layer.enabled: true
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            saturation: Config.options.lock.desaturate.enable ? -Config.options.lock.desaturate.amount : 0
            colorization: root.dim
            colorizationColor: "black"
        }
    }
    opacity: root.conf.opacity

    Component {
        id: followed
        DepthPlaneChain {
            plane: root.plane
            overviewController: null
            containerEditMatrix: Qt.matrix4x4()
            containerScale: 1
            Subject {
                frameWidth: parent.width
                frameHeight: parent.height
            }
        }
    }
    Component {
        id: still
        Item {
            Subject {
                frameWidth: root.width
                frameHeight: root.height
            }
        }
    }

    component Subject: Image {
        id: subject
        property real frameWidth: 1
        property real frameHeight: 1
        readonly property var info: root.cutout
        // The cut-out's place in its file, through the picture's own cover fit.
        readonly property real cover: subject.info ? Math.max(subject.frameWidth / subject.info.sourceWidth, subject.frameHeight / subject.info.sourceHeight) : 1
        x: subject.info ? (subject.frameWidth - subject.info.sourceWidth * subject.cover) / 2 + subject.info.x * subject.cover : 0
        y: subject.info ? (subject.frameHeight - subject.info.sourceHeight * subject.cover) / 2 + subject.info.y * subject.cover : 0
        width: subject.info ? subject.info.width * subject.cover : subject.frameWidth
        height: subject.info ? subject.info.height * subject.cover : subject.frameHeight
        source: root.own ? LockTheme.fileUrl(FileUtils.trimFileProtocol(root.conf.image)) : subject.info ? LockTheme.fileUrl(subject.info.png) : ""
        fillMode: subject.info ? Image.Stretch : Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        mipmap: true
    }
}
