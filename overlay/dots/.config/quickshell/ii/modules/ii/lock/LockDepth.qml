pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.modules.common
import qs.modules.ii.background.depth
import qs.services

/**
 * The wallpaper's subject again, in front of the clock: the Depth effect's cut-out of the
 * lock's picture, still or playing, or one of the user's own, laid exactly over the wallpaper
 * by the same chain the desktop's one uses. It wears the lock's dim and desaturation, never
 * its blur, so the subject stands out of a blurred picture. Desktop widgets kept on the lock
 * in front of the subject show through it (LockFrontMask).
 */
Item {
    id: root

    property string screenName: ""
    property real dim: 0
    // A preview draws the wallpaper cover-fit at its own size: no plane to follow. Edit
    // Mode's is drawn over the real one, inside the window it hands over.
    property bool preview: false
    property var host: null

    readonly property var conf: Config.options.lock.depth
    readonly property string screen: root.host ? root.host.editScreenName : root.screenName
    readonly property var plane: root.preview && !root.host ? null : (DepthEffect.planes[root.screen] ?? null)
    readonly property bool safe: !(root.plane?.wallpaperSafetyTriggered ?? false) && !Config.options.background.useWallpaperEngine

    // The lock's own cut-out lies on any picture; the picture's own comes next, then the model's.
    readonly property var own: OwnCutout.shownFor(OwnCutout.lockKey) ?? OwnCutout.shownFor(picture.path)
    readonly property string ownImage: root.own?.image ?? ""
    readonly property var cutout: {
        const found = root.ownImage !== "" ? null : DepthEffect.cutoutFor(picture.path);
        return found && !found.empty && (found.png || found.matte) ? found : null;
    }
    readonly property bool isVideo: (root.cutout?.matte ?? "") !== ""
    readonly property bool placing: OwnCutout.placing === OwnCutout.lockKey

    LockPicture {
        id: picture
        screenName: root.screen
        plane: root.plane
        measured: root.ownImage !== ""
    }

    // Its own name on the list, beside the screen's desktop picture.
    readonly property string wantName: `lock:${root.screen}${root.host ? ":edit" : ""}`
    readonly property string wanted: root.ownImage !== "" || !root.safe ? "" : picture.path
    property string askedAs: ""
    function ask(): void {
        // The lock learns its screen after it is made.
        if (root.askedAs !== root.wantName)
            DepthEffect.want(root.askedAs, "");
        root.askedAs = root.wantName;
        DepthEffect.want(root.wantName, root.wanted);
    }
    onWantedChanged: root.ask()
    onWantNameChanged: root.ask()
    Component.onCompleted: root.ask()
    Component.onDestruction: DepthEffect.want(root.askedAs, "")

    opacity: root.placing ? 1 : root.conf.opacity
    visible: root.safe

    readonly property var fronts: DepthEffect.fronts[root.screen] ?? null
    LockFrontMask {
        id: frontMask
        anchors.fill: parent
        fronts: root.plane ? root.fronts : null
        visible: false
        layer.enabled: frontMask.fronts !== null
    }

    Item {
        id: chain
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            saturation: Config.options.lock.desaturate.enable ? -Config.options.lock.desaturate.amount : 0
            colorization: root.dim
            colorizationColor: "black"
            maskEnabled: frontMask.fronts !== null
            maskInverted: true
            maskSource: frontMask
        }

        Loader {
            anchors.fill: parent
            sourceComponent: root.plane ? followed : still
        }
    }

    Component {
        id: followed
        DepthPlaneChain {
            id: follow
            plane: root.plane
            bare: picture.separate
            overviewController: root.host?.overviewController ?? null
            containerEditMatrix: root.host?.editMatrix ?? Qt.matrix4x4()
            containerScale: root.host?.surfaceScale ?? 1
            Subject {
                anchors.fill: parent
            }
        }
    }
    Component {
        id: still
        Subject {}
    }

    component Subject: Item {
        id: subject

        readonly property var info: root.cutout
        // The cut-out's place in its file, through the picture's own cover fit.
        readonly property real fileWidth: subject.info?.sourceWidth ?? 1
        readonly property real fileHeight: subject.info?.sourceHeight ?? 1
        readonly property real cover: Math.max(subject.width / subject.fileWidth, subject.height / subject.fileHeight)
        readonly property real shiftX: (subject.width - subject.fileWidth * subject.cover) / 2
        readonly property real shiftY: (subject.height - subject.fileHeight * subject.cover) / 2

        Loader {
            anchors.fill: parent
            active: root.ownImage !== ""
            sourceComponent: OwnCutoutPicture {
                own: root.own
                fileWidth: picture.size.width
                fileHeight: picture.size.height
            }
        }
        Image {
            visible: subject.info !== null && !root.isVideo
            x: subject.shiftX + (subject.info?.x ?? 0) * subject.cover
            y: subject.shiftY + (subject.info?.y ?? 0) * subject.cover
            width: (subject.info?.width ?? 0) * subject.cover
            height: (subject.info?.height ?? 0) * subject.cover
            source: subject.info?.png ? LockTheme.fileUrl(subject.info.png) : ""
            fillMode: Image.Stretch
            asynchronous: true
            smooth: true
            mipmap: true
        }
        Loader {
            x: subject.shiftX
            y: subject.shiftY
            width: subject.fileWidth * subject.cover
            height: subject.fileHeight * subject.cover
            active: root.isVideo
            sourceComponent: playing
        }
    }

    // The video once more and its matte, both in step with the one under the lock.
    Component {
        id: playing
        Item {
            id: video
            readonly property real standAt: Wallpapers.videoFrameTime(picture.path) * 1000
            opacity: film.ready && matte.ready ? 1 : 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

            DepthVideoFollower {
                id: film
                anchors.fill: parent
                source: picture.playedPath
                leader: picture.player
                position: video.standAt
                following: root.visible
            }
            DepthVideoFollower {
                id: matte
                anchors.fill: parent
                source: root.cutout?.matte ?? ""
                leader: picture.player
                position: video.standAt
                following: root.visible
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
