import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/** A video wallpaper's subject on its way: how far it is, or what it waits for. */
ColumnLayout {
    id: root

    readonly property var paths: Object.values(DepthEffect.wanted)
    readonly property bool working: DepthEffect.bakingVideo && !DepthEffect.peeking
    readonly property string held: root.paths.find(p => DepthEffect.stateFor(p) === "power") ?? ""
    readonly property string failed: root.paths.find(p => DepthEffect.stateFor(p) === "failed") ?? ""

    visible: root.working || root.held !== "" || root.failed !== ""
    Layout.fillWidth: true
    spacing: 8

    StyledText {
        Layout.fillWidth: true
        text: root.working ? DepthEffect.bakeText
            : root.failed !== "" ? Translation.tr("The subject of %1 could not be cut out.").arg(root.failed.split("/").pop())
            : Translation.tr("%1 is a video: cutting it takes minutes, so it waits for the charger.").arg(root.held.split("/").pop())
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
    StyledProgressBar {
        Layout.fillWidth: true
        visible: root.working
        value: DepthEffect.bakeProgress
    }
    AppRowButton {
        symbol: root.working ? "close" : root.failed !== "" ? "refresh" : "bolt"
        label: root.working ? Translation.tr("Stop") : root.failed !== "" ? Translation.tr("Try again") : Translation.tr("Do it on battery")
        onClicked: {
            if (root.working)
                DepthEffect.setChoice(DepthEffect.workingKey.split("\n")[1], "off");
            else if (root.failed !== "")
                DepthEffect.retry(root.failed);
            else
                DepthEffect.onBatteryToo = true;
        }
    }
}
