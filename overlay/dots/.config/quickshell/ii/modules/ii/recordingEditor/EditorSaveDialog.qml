import qs.modules.common
import qs.services
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * Saving, over the edit instead of in place of it: determinate progress with
 * the time left, then where the file went, or why it failed with the edits
 * kept. While it runs only Cancel stops it; a stray press does not.
 */
WindowDialog {
    id: root

    required property var editor
    readonly property string saveState: root.editor.renderState
    readonly property bool running: root.saveState === "rendering"

    backgroundWidth: 380
    show: root.editor.renderPageOpen
    onDismiss: {
        if (!root.running)
            root.editor.closeSaveDialog();
    }

    function secondsLeft(): real {
        const p = root.editor.renderProgress;
        if (p < 0.05 || root.editor.renderElapsed <= 0)
            return -1;
        return root.editor.renderElapsed / p * (1 - p);
    }

    WindowDialogTitle {
        Layout.fillWidth: true
        text: root.running ? (root.editor.renderReplace ? Translation.tr("Replacing original") : Translation.tr("Saving copy"))
            : root.saveState === "done" ? Translation.tr("Saved") : Translation.tr("Couldn't save")
    }

    // Running
    ColumnLayout {
        visible: root.running
        Layout.fillWidth: true
        spacing: 12

        StyledText {
            Layout.fillWidth: true
            text: `${root.editor.renderFormat.toUpperCase()} · ${root.editor.formatTime((root.editor.effectiveEndTime - root.editor.startTime) / root.editor.playbackRate)}`
            font.family: Appearance.font.family.numbers
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnSurfaceVariant
        }
        StyledProgressBar {
            Layout.fillWidth: true
            value: root.editor.renderProgress
        }
        StyledText {
            Layout.fillWidth: true
            text: {
                const pct = `${Math.round(root.editor.renderProgress * 100)}%`;
                const left = root.secondsLeft();
                return left < 0 ? pct : Translation.tr("%1 · about %2 s left").arg(pct).arg(Math.max(1, Math.round(left)));
            }
            font.family: Appearance.font.family.numbers
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnSurfaceVariant
        }
    }

    // Done
    RowLayout {
        visible: root.saveState === "done"
        Layout.fillWidth: true
        spacing: 8

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            StyledText {
                Layout.fillWidth: true
                text: root.editor.renderOutputPath.split("/").pop()
                elide: Text.ElideMiddle
                color: Appearance.colors.colOnSurface
            }
            StyledText {
                Layout.fillWidth: true
                text: {
                    const size = root.editor.renderOutputSize;
                    const before = root.editor.currentFileSize;
                    const sizeText = root.editor.formatBytes(size);
                    if (size > 0 && before > 0 && size < before)
                        return Translation.tr("%1 · %2% smaller").arg(sizeText).arg(Math.round((1 - size / before) * 100));
                    return sizeText;
                }
                font.family: Appearance.font.family.numbers
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
        RippleButton {
            implicitWidth: 40
            implicitHeight: 40
            buttonRadius: Appearance.rounding.full
            colBackgroundHover: Appearance.colors.colLayer3Hover
            colRipple: Appearance.colors.colLayer3Active
            onClicked: {
                Quickshell.clipboardText = root.editor.renderOutputPath;
                copiedTip.text = Translation.tr("Copied");
            }
            onHoveredChanged: if (!hovered) copiedTip.text = Translation.tr("Copy path")
            StyledToolTip {
                id: copiedTip
                text: Translation.tr("Copy path")
            }
            contentItem: MaterialSymbol {
                horizontalAlignment: Text.AlignHCenter
                text: "content_copy"
                iconSize: 20
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
    }

    // Failed
    ColumnLayout {
        visible: root.saveState === "error"
        Layout.fillWidth: true
        spacing: 8
        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: root.editor.renderErrorMessage || Translation.tr("Saving stopped with an error.")
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colError
        }
        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: Translation.tr("Your edits are still here.")
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnSurfaceVariant
        }
    }

    WindowDialogButtonRow {
        Item {
            Layout.fillWidth: true
        }
        DialogButton {
            visible: root.running
            buttonText: Translation.tr("Cancel")
            onClicked: root.editor.cancelExport()
        }
        DialogButton {
            visible: root.saveState === "done"
            buttonText: Translation.tr("Show in folder")
            onClicked: root.editor.showInFolder(root.editor.renderOutputPath)
        }
        DialogButton {
            visible: root.saveState === "done"
            buttonText: Translation.tr("Open")
            onClicked: Qt.openUrlExternally("file://" + root.editor.renderOutputPath)
        }
        DialogButton {
            visible: root.saveState === "error"
            buttonText: Translation.tr("Back")
            onClicked: root.editor.closeSaveDialog()
        }
        DialogButton {
            visible: root.saveState === "error"
            buttonText: Translation.tr("Try again")
            onClicked: root.editor.save(root.editor.renderReplace)
        }
    }
}
