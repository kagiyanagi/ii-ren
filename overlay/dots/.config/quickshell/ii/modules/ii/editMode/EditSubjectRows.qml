import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * What the wallpaper page says about a picture's subject beside the Depth effect's own rows:
 * how far a video's is, and the cut-out of the user's own that takes its place, for the
 * desktop's picture or the lock screen's.
 */
ColumnLayout {
    id: root

    // The picture on the page, and whose cut-out this is about.
    property string path: ""
    property string ownKey: root.path
    readonly property bool onLock: root.ownKey === OwnCutout.lockKey

    readonly property string state: OwnCutout.shownFor(root.path) !== null ? "" : DepthEffect.stateFor(root.path)
    readonly property bool video: Wallpapers.isVideoFile(root.path)
    readonly property var own: {
        root.saved; // read again on each write
        return OwnCutout.savedFor(root.ownKey);
    }
    readonly property var saved: [Config.options.background.depthEffect.wallpapers, Config.options.lock.depth.image,
        Config.options.lock.depth.zoom, Config.options.lock.depth.angle, Config.options.lock.depth.flip,
        Config.options.lock.depth.x, Config.options.lock.depth.y]
    readonly property bool broken: root.own !== null && OwnCutout.broken[root.own.image] === true
    readonly property bool placeable: root.own !== null && !root.broken
    readonly property bool placing: OwnCutout.placing !== "" && OwnCutout.placing === (root.onLock ? root.ownKey : OwnCutout.clean(root.ownKey))

    spacing: 3

    // ── A video's subject ────────────────────────────────────────────────────
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.video && root.state === "working"
        first: true
        last: false
        symbol: "movie"
        title: Translation.tr("%1% done").arg(DepthEffect.bakePercent) + (DepthEffect.bakeLeft !== "" ? ", " + DepthEffect.bakeLeft : "")
        subtitle: Translation.tr("Once for each video. It goes on while you do other things")
        subtitleWrap: true
        trailingKind: "none"
    }
    StyledProgressBar {
        Layout.fillWidth: true
        Layout.margins: 8
        visible: root.video && root.state === "working"
        value: DepthEffect.bakeProgress
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.video && root.state === "working"
        first: false
        last: true
        symbol: "close"
        title: Translation.tr("Stop, and leave this video as it is")
        trailingKind: "none"
        onActivated: DepthEffect.setChoice(root.path, "off")
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.state === "power"
        symbol: "bolt"
        title: Translation.tr("Cut it out on battery")
        subtitle: Translation.tr("A video takes minutes, so it waits for the charger")
        subtitleWrap: true
        trailingKind: "none"
        onActivated: DepthEffect.onBatteryToo = true
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.state === "failed"
        symbol: "refresh"
        title: Translation.tr("Try again")
        trailingKind: "none"
        onActivated: DepthEffect.retry(root.path)
    }

    // ── One's own ────────────────────────────────────────────────────────────
    EditPanelRow {
        Layout.fillWidth: true
        Layout.topMargin: 8
        first: true
        last: root.own === null
        symbol: "add_photo_alternate"
        title: root.own ? Translation.tr("Change your cutout") : Translation.tr("Use your own cutout")
        subtitle: root.own ? root.own.image.split("/").pop()
            : Translation.tr("A picture with a see-through background, such as a PNG. Needs no model")
        subtitleWrap: root.own === null
        trailingKind: "chevron"
        onActivated: OwnCutout.pick(root.ownKey)
    }
    EditPanelNotice {
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        visible: OwnCutout.noPicker || root.broken
        symbol: "error"
        text: OwnCutout.noPicker ? Translation.tr("Install kdialog or zenity to choose a file.")
            : Translation.tr("This picture would not open. It may have been moved or deleted.")
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.placeable
        first: false
        last: false
        selected: root.placing
        symbol: "open_with"
        title: root.placing ? Translation.tr("Done moving it") : Translation.tr("Move, resize and turn")
        subtitle: root.placing ? "" : Translation.tr("By hand, on the picture beside this panel")
        subtitleWrap: true
        trailingKind: "none"
        onActivated: {
            if (root.placing)
                OwnCutout.stopPlacing();
            else
                OwnCutout.startPlacing(root.ownKey);
        }
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.placeable
        first: false
        last: false
        symbol: "aspect_ratio"
        title: Translation.tr("Size")
        trailingKind: "stepper"
        valueText: "%1%".arg(Math.round((root.own?.zoom ?? 1) * 100))
        stepDownEnabled: (root.own?.zoom ?? 1) > SubjectPlacement.zoomMin + 0.0001
        stepUpEnabled: (root.own?.zoom ?? 1) < SubjectPlacement.zoomMax - 0.0001
        // Onto the next tenth, whatever a hand left behind.
        onStepDown: OwnCutout.place(root.ownKey, { "zoom": Math.max(SubjectPlacement.zoomMin, Math.ceil(root.own.zoom * 10 - 1.0001) / 10) })
        onStepUp: OwnCutout.place(root.ownKey, { "zoom": Math.floor(root.own.zoom * 10 + 1.0001) / 10 })
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.placeable
        first: false
        last: false
        symbol: "flip"
        title: Translation.tr("Mirror")
        trailingKind: "switch"
        switchChecked: root.own?.flip ?? false
        onActivated: OwnCutout.place(root.ownKey, { "flip": !root.own.flip })
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.placeable
        rowEnabled: root.own !== null && !SubjectPlacement.isDefault(root.own)
        first: false
        last: false
        symbol: "restart_alt"
        title: Translation.tr("Reset size, place and turn")
        trailingKind: "none"
        onActivated: OwnCutout.place(root.ownKey, SubjectPlacement.normalize(null))
    }
    EditPanelRow {
        Layout.fillWidth: true
        visible: root.own !== null
        first: false
        last: true
        destructive: true
        symbol: "delete"
        title: Translation.tr("Remove your cutout")
        subtitle: Translation.tr("The file itself stays")
        trailingKind: "none"
        onActivated: OwnCutout.remove(root.ownKey)
    }
}
