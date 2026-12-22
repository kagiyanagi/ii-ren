pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io

/**
 * The video editor, after Google Photos': the video, its transport and the
 * filmstrip, with one pane of tools (Trim, Crop, Export) beside them from 1000px
 * and under them below that, and Save copy the one filled control. Saving runs
 * in a dialog over the edit. Processing is p3's compress_video.py, unchanged.
 */
Item {
    id: root

    // The window is mapped: the player may load and play.
    property bool shown: false

    readonly property bool wide: root.width >= 1000
    readonly property bool compact: root.width < 600
    property int tab: 0

    readonly property string path: GlobalStates.videoEditorPath
    readonly property bool hasVideo: root.path !== ""
    readonly property real duration: player.duration
    readonly property real position: player.position
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property real fps: Number((root.videoMetadata.video || {}).fps || 30)
    readonly property real frameMs: Math.max(16, Math.round(1000 / root.fps))
    readonly property real videoAspect: {
        const v = root.videoMetadata.video || {};
        if (Number(v.width) > 0 && Number(v.height) > 0)
            return v.width / v.height;
        const r = videoOutput.contentRect;
        return r.width > 0 && r.height > 0 ? r.width / r.height : 16 / 9;
    }

    // Trim, in ms. endTime -1 is "to the end".
    property real startTime: 0
    property real endTime: -1
    readonly property real effectiveEndTime: root.endTime < 0 ? root.duration : root.endTime

    // Crop, as fractions of the frame, so a resized window keeps it.
    property bool cropped: false
    property real cropRatio: -1
    property real cropNX: 0
    property real cropNY: 0
    property real cropNW: 1
    property real cropNH: 1
    property int rotation: 0
    property bool flipHorizontal: false
    property bool flipVertical: false

    // Export.
    property string exportFormat: "mp4"
    property real compressionPercent: 100
    property string outputResolution: "original"
    property bool muteAudio: false
    property real playbackRate: 1.0
    property real gifScale: 0.5
    property int gifFps: 15
    property string gifDither: "bayer"
    property int gifColors: 256
    readonly property bool canReplace: root.exportFormat === "mp4" && root.path.toLowerCase().endsWith(".mp4")

    // Preview only.
    property bool previewMuted: false
    property bool infoOpen: false
    property string snapshotPath: ""

    // What the file is, and what saving costs.
    property var videoMetadata: ({})
    property list<var> thumbnailPaths: []
    property bool metadataLoading: false
    property real currentFileSize: 0
    property real estimatedOutputSize: 0
    property bool estimateFailed: false
    readonly property string estimateText: {
        if (root.estimateFailed)
            return Translation.tr("Size unknown");
        if (root.estimatedOutputSize <= 0)
            return Translation.tr("Working out the size…");
        return Translation.tr("About %1 · from %2").arg(root.formatBytes(root.estimatedOutputSize)).arg(root.formatBytes(root.currentFileSize));
    }

    // Saving.
    property bool renderPageOpen: false
    property bool renderReplace: false
    property string renderState: "rendering"
    property real renderProgress: 0
    property real renderElapsed: 0
    property real renderDuration: 0
    property string renderFormat: "mp4"
    property string renderOutputPath: ""
    property int renderOutputSize: 0
    property string renderErrorMessage: ""

    // ── Helpers ──

    function formatTime(ms: real): string {
        const total = Math.max(0, Math.round(ms / 10));
        const cs = total % 100;
        const s = Math.floor(total / 100) % 60;
        const m = Math.floor(total / 6000) % 60;
        const h = Math.floor(total / 360000);
        const pad = v => ("0" + v).slice(-2);
        return h > 0 ? `${h}:${pad(m)}:${pad(s)}.${pad(cs)}` : `${m}:${pad(s)}.${pad(cs)}`;
    }

    // "1:02.5", "62.5" or "0:01:02.50" in ms; -1 when it is not a time.
    function parseTime(text: string): real {
        const parts = String(text).trim().split(":");
        if (parts.length === 0 || parts.length > 3)
            return -1;
        let seconds = 0;
        for (const part of parts) {
            if (!/^\d+(\.\d+)?$/.test(part))
                return -1;
            seconds = seconds * 60 + Number(part);
        }
        return seconds * 1000;
    }

    function formatBytes(bytes: real): string {
        const size = Number(bytes || 0);
        if (size <= 0)
            return "—";
        const units = ["B", "KB", "MB", "GB"];
        const i = Math.min(units.length - 1, Math.floor(Math.log(size) / Math.log(1000)));
        return `${(size / Math.pow(1000, i)).toFixed(i === 0 ? 0 : 1)} ${units[i]}`;
    }

    function gifWidth(): int {
        return Math.max(2, Math.round(Number((root.videoMetadata.video || {}).width || 1920) * root.gifScale / 2) * 2);
    }
    function gifHeight(): int {
        return Math.max(2, Math.round(Number((root.videoMetadata.video || {}).height || 1080) * root.gifScale / 2) * 2);
    }

    function metaLine(): string {
        const v = root.videoMetadata.video || {};
        const parts = [];
        if (root.duration > 0)
            parts.push(root.formatTime(root.duration).replace(/\.\d\d$/, ""));
        if (Number(v.width) > 0)
            parts.push(`${v.width} × ${v.height}`);
        if (Number(v.fps) > 0)
            parts.push(`${Math.round(v.fps)} fps`);
        if (root.currentFileSize > 0)
            parts.push(root.formatBytes(root.currentFileSize));
        return parts.join(" · ");
    }

    function showInFolder(file: string): void {
        if (!file)
            return;
        Quickshell.execDetached(["bash", "-c",
            'gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 '
            + '--method org.freedesktop.FileManager1.ShowItems "[\'file://$1\']" "" >/dev/null 2>&1 || xdg-open "$(dirname "$1")"',
            "_", file]);
    }

    // ── Playback ──

    function togglePlay(): void {
        if (root.playing)
            player.pause();
        else
            player.play();
    }
    function pausePlayback(): void {
        player.pause();
    }
    function seek(ms: real): void {
        player.position = Math.max(0, Math.min(root.duration, ms));
    }
    function stepFrame(direction: int): void {
        player.pause();
        root.seek(player.position + direction * root.frameMs);
    }
    function cyclePlaybackRate(): void {
        const rates = [0.5, 1, 1.5, 2];
        const i = rates.findIndex(r => Math.abs(r - root.playbackRate) < 0.01);
        root.playbackRate = rates[(i + 1) % rates.length];
    }

    // ── Edits ──

    function setStart(ms: real): void {
        root.startTime = Math.max(0, Math.min(root.effectiveEndTime - root.frameMs * 2, ms));
        root.seek(root.startTime);
    }
    function setEnd(ms: real): void {
        root.endTime = Math.min(root.duration, Math.max(root.startTime + root.frameMs * 2, ms));
        root.seek(root.endTime);
    }

    function applyCropRatio(ratio: real): void {
        if (ratio === 0) {
            root.cropped = false;
            root.cropRatio = -1;
            return;
        }
        root.cropRatio = ratio;
        if (ratio < 0) {
            if (!root.cropped) {
                root.cropNX = 0;
                root.cropNY = 0;
                root.cropNW = 1;
                root.cropNH = 1;
            }
            root.cropped = true;
            return;
        }
        // The largest box of that shape, centred.
        const k = root.cropK(ratio);
        root.cropNW = k <= 1 ? 1 : 1 / k;
        root.cropNH = k <= 1 ? k : 1;
        root.cropNX = (1 - root.cropNW) / 2;
        root.cropNY = (1 - root.cropNH) / 2;
        root.cropped = true;
    }

    // Height over width of a box of that shape, in fractions of the source frame.
    // Turned a quarter, the saved video's width is the frame's height.
    function cropK(ratio: real): real {
        return root.videoAspect / (root.rotation % 180 !== 0 ? 1 / ratio : ratio);
    }
    // The frame's real size arrives after a ratio may have been picked, and a turn swaps it.
    onVideoAspectChanged: if (root.cropped && root.cropRatio > 0) root.applyCropRatio(root.cropRatio)
    onRotationChanged: if (root.cropped && root.cropRatio > 0) root.applyCropRatio(root.cropRatio)

    // Drag one corner; the opposite one stays put, and a chosen shape holds.
    function resizeCrop(corner: string, nx: real, ny: real): void {
        const left = corner.endsWith("l");
        const top = corner.startsWith("t");
        const ax = left ? root.cropNX + root.cropNW : root.cropNX;
        const ay = top ? root.cropNY + root.cropNH : root.cropNY;
        const maxW = left ? ax : 1 - ax;
        const maxH = top ? ay : 1 - ay;
        const minSize = 0.05;
        let w = Math.min(maxW, Math.max(minSize, left ? ax - nx : nx - ax));
        let h = Math.min(maxH, Math.max(minSize, top ? ay - ny : ny - ay));
        if (root.cropRatio > 0) {
            const k = root.cropK(root.cropRatio);
            h = w * k;
            if (h > maxH) {
                h = maxH;
                w = h / k;
            }
        }
        root.cropNW = w;
        root.cropNH = h;
        root.cropNX = left ? ax - w : ax;
        root.cropNY = top ? ay - h : ay;
    }

    function moveCrop(nx: real, ny: real): void {
        root.cropNX = Math.max(0, Math.min(1 - root.cropNW, nx));
        root.cropNY = Math.max(0, Math.min(1 - root.cropNH, ny));
    }

    function resetFrame(): void {
        root.cropped = false;
        root.cropRatio = -1;
        root.rotation = 0;
        root.flipHorizontal = false;
        root.flipVertical = false;
    }

    function resetEdits(): void {
        root.resetFrame();
        root.startTime = 0;
        root.endTime = -1;
        root.compressionPercent = 100;
        root.outputResolution = "original";
        root.muteAudio = false;
        root.playbackRate = 1;
        root.infoOpen = false;
        root.renderPageOpen = false;
    }

    // ── Loading ──

    function loadNewVideo(newPath: string): void {
        const clean = String(newPath || "").trim();
        if (clean.length === 0)
            return;
        root.cancelExport();
        root.resetEdits();
        GlobalStates.videoEditorPath = clean;
    }

    function loadMetadata(): void {
        probeProcess.running = false;
        thumbnailProcess.running = false;
        root.videoMetadata = ({});
        root.thumbnailPaths = [];
        root.estimatedOutputSize = 0;
        root.estimateFailed = false;
        if (!root.hasVideo) {
            root.metadataLoading = false;
            root.currentFileSize = 0;
            return;
        }
        root.metadataLoading = true;
        probeProcess.command = ["python3", Directories.processVideoScriptPath, "probe", root.path];
        probeProcess.running = true;
    }

    function scheduleEstimate(): void {
        if (root.tab !== 2 || root.metadataLoading || root.videoMetadata.duration === undefined)
            return;
        root.estimatedOutputSize = 0;
        root.estimateFailed = false;
        estimateTimer.restart();
    }

    // ── Saving ──

    function exportSpec(replace: bool): var {
        const v = root.videoMetadata.video || {};
        const w = Number(v.width) > 0 ? Number(v.width) : Math.max(1, videoOutput.contentRect.width);
        const h = Number(v.height) > 0 ? Number(v.height) : Math.max(1, videoOutput.contentRect.height);
        return {
            input: root.path,
            format: root.exportFormat,
            startSeconds: root.startTime / 1000,
            endSeconds: root.effectiveEndTime / 1000,
            crop: {
                x: root.cropped ? root.cropNX * w : 0,
                y: root.cropped ? root.cropNY * h : 0,
                w: root.cropped ? root.cropNW * w : w,
                h: root.cropped ? root.cropNH * h : h,
                uiW: w,
                uiH: h
            },
            crf: Math.round(18 + (100 - Math.max(10, Math.min(100, root.compressionPercent))) * 0.35),
            preset: "fast",
            rotation: root.rotation,
            flipHorizontal: root.flipHorizontal,
            flipVertical: root.flipVertical,
            mute: root.muteAudio,
            replaceOriginal: replace,
            outputPath: "",
            playbackRate: root.playbackRate,
            outputResolution: root.outputResolution,
            gifFps: root.gifFps,
            gifScale: root.gifScale,
            gifWidth: 0,
            gifDither: root.gifDither,
            gifBayerScale: 3,
            gifStatsMode: "diff",
            gifColors: root.gifColors,
            gifDiffMode: "rectangle"
        };
    }

    function save(replace: bool): void {
        if (!root.hasVideo)
            return;
        player.pause();
        root.renderReplace = replace;
        root.renderState = "rendering";
        root.renderProgress = 0;
        root.renderElapsed = 0;
        root.renderDuration = Math.max(0.1, (root.effectiveEndTime - root.startTime) / 1000);
        root.renderFormat = root.exportFormat;
        root.renderOutputPath = "";
        root.renderOutputSize = 0;
        root.renderErrorMessage = "";
        root.renderPageOpen = true;
        exportProcess.running = false;
        exportProcess.command = ["python3", Directories.processVideoScriptPath, "export", JSON.stringify(root.exportSpec(replace))];
        exportProcess.running = true;
    }

    function cancelExport(): void {
        exportProcess.running = false;
        root.renderPageOpen = false;
    }

    function closeSaveDialog(): void {
        root.renderPageOpen = false;
        content.forceActiveFocus();
    }

    function handleExportLine(line: string): void {
        const text = String(line || "").trim();
        if (!text)
            return;
        try {
            const data = JSON.parse(text);
            if (data.event === "started") {
                root.renderState = "rendering";
                root.renderOutputPath = String(data.outputPath || "");
            } else if (data.event === "progress") {
                root.renderProgress = Math.max(root.renderProgress, Math.min(1, Number(data.value || 0)));
                root.renderElapsed = Number(data.elapsed || 0);
            } else if (data.event === "finished") {
                root.renderProgress = 1;
                root.renderState = "done";
                root.renderOutputPath = String(data.outputPath || root.renderOutputPath);
                root.renderOutputSize = Number(data.size || 0);
            } else if (data.event === "error") {
                root.renderState = "error";
                root.renderErrorMessage = String(data.message || "");
            }
        } catch (e) {
            console.warn("[RecordingEditor] Invalid export line:", text);
        }
    }

    function takeSnapshot(): void {
        if (!root.hasVideo)
            return;
        snapshotProcess.command = ["python3", Directories.processVideoScriptPath, "snapshot", JSON.stringify({
            input: root.path,
            positionSeconds: player.position / 1000
        })];
        snapshotProcess.running = true;
    }

    // ── Wiring ──

    onTabChanged: root.scheduleEstimate()
    onExportFormatChanged: root.scheduleEstimate()
    onCompressionPercentChanged: root.scheduleEstimate()
    onOutputResolutionChanged: root.scheduleEstimate()
    onMuteAudioChanged: root.scheduleEstimate()
    onPlaybackRateChanged: root.scheduleEstimate()
    onGifScaleChanged: root.scheduleEstimate()
    onGifFpsChanged: root.scheduleEstimate()
    onGifDitherChanged: root.scheduleEstimate()
    onGifColorsChanged: root.scheduleEstimate()
    onStartTimeChanged: root.scheduleEstimate()
    onEndTimeChanged: root.scheduleEstimate()
    onCroppedChanged: root.scheduleEstimate()
    onCropNWChanged: root.scheduleEstimate()
    onCropNHChanged: root.scheduleEstimate()

    onPathChanged: {
        if (root.shown)
            root.loadMetadata();
    }

    onShownChanged: {
        if (root.shown) {
            root.resetEdits();
            root.loadMetadata();
            // A mock render from IPC (GlobalStates.videoEditorRender) shows the dialog.
            if (GlobalStates.videoEditorRenderPageOpen) {
                root.renderState = GlobalStates.videoEditorRenderState;
                root.renderProgress = GlobalStates.videoEditorRenderProgress;
                root.renderFormat = GlobalStates.videoEditorRenderFormat;
                root.renderErrorMessage = GlobalStates.videoEditorRenderError;
                root.renderOutputPath = root.path;
                root.renderPageOpen = true;
            }
            content.forceActiveFocus();
        } else {
            player.stop();
            probeProcess.running = false;
            thumbnailProcess.running = false;
            estimateProcess.running = false;
            exportProcess.running = false;
        }
    }

    Connections {
        target: GlobalStates
        function onVideoEditorMockRender(state, progress, format, errorMsg) {
            player.pause();
            root.renderState = state || "rendering";
            root.renderProgress = Number(progress >= 0 ? progress : 0);
            root.renderFormat = format || "mp4";
            root.renderErrorMessage = errorMsg || "";
            root.renderOutputPath = root.path;
            root.renderPageOpen = true;
        }
        function onVideoEditorBackRequested() {
            if (root.renderState === "rendering")
                root.cancelExport();
            root.closeSaveDialog();
        }
    }

    MediaPlayer {
        id: player
        autoPlay: true
        // Only once the window shows: set from record.sh while the card is up, the
        // source would otherwise play its sound with no window to stop it.
        source: root.shown && root.hasVideo ? "file://" + encodeURI(root.path) : ""
        videoOutput: videoOutput
        audioOutput: AudioOutput {
            volume: root.previewMuted || root.muteAudio ? 0 : 1
        }
        playbackRate: root.playbackRate
        loops: MediaPlayer.Infinite
        // Playing loops the kept range; a paused seek may go anywhere.
        onPositionChanged: {
            if (!root.playing || root.duration <= 0)
                return;
            if (player.position >= root.effectiveEndTime - root.frameMs || player.position < root.startTime)
                player.position = root.startTime;
        }
        onErrorOccurred: (error, errorString) => console.warn("[RecordingEditor] MediaPlayer:", errorString)
    }

    Process {
        id: probeProcess
        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(String(line).trim());
                    if (!data.ok)
                        return;
                    root.videoMetadata = data;
                    root.currentFileSize = Number(data.size || 0);
                    root.metadataLoading = false;
                    thumbnailProcess.command = ["python3", Directories.processVideoScriptPath, "thumbnails", root.path, "8", Directories.tempImages];
                    thumbnailProcess.running = true;
                    root.scheduleEstimate();
                } catch (e) {
                    console.warn("[RecordingEditor] Invalid probe line:", line);
                }
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                root.metadataLoading = false;
        }
    }

    Process {
        id: thumbnailProcess
        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(String(line).trim());
                    if (data.event !== "thumbnail")
                        return;
                    const paths = root.thumbnailPaths.slice();
                    paths[data.index] = data.path;
                    root.thumbnailPaths = paths;
                } catch (e) {}
            }
        }
    }

    Timer {
        id: estimateTimer
        interval: Appearance.animation.elementMoveFast.duration
        onTriggered: {
            if (!root.hasVideo)
                return;
            estimateProcess.running = false;
            estimateProcess.command = ["python3", Directories.processVideoScriptPath, "estimate", JSON.stringify(root.exportSpec(false))];
            estimateProcess.running = true;
        }
    }

    Process {
        id: estimateProcess
        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(String(line).trim());
                    if (data.ok)
                        root.estimatedOutputSize = Number(data.estimatedSize || 0);
                    else
                        root.estimateFailed = true;
                } catch (e) {
                    root.estimateFailed = true;
                }
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0 && root.estimatedOutputSize <= 0)
                root.estimateFailed = true;
        }
    }

    Process {
        id: exportProcess
        stdout: SplitParser {
            onRead: line => root.handleExportLine(line)
        }
        onExited: exitCode => {
            if (exitCode !== 0 && root.renderState === "rendering" && root.renderPageOpen) {
                root.renderState = "error";
                if (!root.renderErrorMessage)
                    root.renderErrorMessage = Translation.tr("Saving stopped with an error.");
            }
        }
    }

    Process {
        id: snapshotProcess
        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(String(line).trim());
                    if (data.ok && data.event === "snapshot_done") {
                        root.snapshotPath = data.path || "";
                        snapshotToast.show();
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: filePicker
        command: ["bash", "-c", 'if command -v kdialog >/dev/null; then kdialog --getopenfilename "$HOME" "*.mp4 *.mkv *.webm *.avi *.mov" 2>/dev/null; elif command -v zenity >/dev/null; then zenity --file-selection --file-filter="Videos | *.mp4 *.mkv *.webm *.avi *.mov" 2>/dev/null; fi']
        stdout: StdioCollector {
            onStreamFinished: {
                const picked = this.text.trim();
                if (picked.length > 0)
                    root.loadNewVideo(picked);
            }
        }
    }

    // ── Layout ──

    Item {
        id: content
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (root.infoOpen)
                    root.infoOpen = false;
                else if (root.renderPageOpen)
                    saveDialog.dismiss();
                else
                    GlobalStates.videoEditorOpen = false;
                event.accepted = true;
                return;
            }
            if (!root.hasVideo || root.renderPageOpen)
                return;
            const actions = {
                [Qt.Key_Space]: () => root.togglePlay(),
                [Qt.Key_Left]: () => root.stepFrame(-1),
                [Qt.Key_Right]: () => root.stepFrame(1),
                [Qt.Key_I]: () => root.setStart(player.position),
                [Qt.Key_O]: () => root.setEnd(player.position),
                [Qt.Key_Home]: () => root.seek(root.startTime),
                [Qt.Key_End]: () => root.seek(root.effectiveEndTime),
                [Qt.Key_S]: () => root.cyclePlaybackRate(),
                [Qt.Key_P]: () => root.takeSnapshot()
            };
            const action = actions[event.key];
            if (action) {
                action();
                event.accepted = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Top bar: close, what this is, then the one filled control.
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                Layout.leftMargin: 12
                Layout.rightMargin: 16
                spacing: 4

                IconButton {
                    symbol: "close"
                    tip: Translation.tr("Close")
                    onClicked: GlobalStates.videoEditorOpen = false
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        text: root.hasVideo ? root.path.split("/").pop() : Translation.tr("Video editor")
                        elide: Text.ElideMiddle
                        font.pixelSize: Appearance.font.pixelSize.large
                        font.family: Appearance.font.family.title
                        font.variableAxes: Appearance.font.variableAxes.title
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: root.hasVideo && text.length > 0
                        text: root.metaLine()
                        elide: Text.ElideRight
                        font.family: Appearance.font.family.numbers
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnSurfaceVariant
                    }
                }
                IconButton {
                    visible: root.hasVideo
                    symbol: "photo_camera"
                    tip: Translation.tr("Save this frame (P)")
                    onClicked: root.takeSnapshot()
                }
                IconButton {
                    id: infoButton
                    visible: root.hasVideo
                    symbol: "info"
                    toggled: root.infoOpen
                    tip: Translation.tr("Details")
                    onClicked: root.infoOpen = !root.infoOpen
                }
                Item {
                    implicitWidth: 4
                }
                MaterialSplitButton {
                    visible: root.hasVideo && root.canReplace
                    buttonHeight: 40
                    iconSize: 20
                    arrowIconSize: 20
                    icon: "save"
                    text: Translation.tr("Save copy")
                    popupDirection: "down"
                    model: [{
                        id: "replace",
                        label: Translation.tr("Replace original"),
                        icon: "swap_horiz",
                        description: Translation.tr("Overwrites the recording")
                    }]
                    onClicked: root.save(false)
                    onActionSelected: actionId => root.save(actionId === "replace")
                }
                RippleButton {
                    visible: root.hasVideo && !root.canReplace
                    implicitHeight: 40
                    implicitWidth: saveRow.implicitWidth + 32
                    buttonRadius: Appearance.rounding.full
                    colBackground: Appearance.colors.colPrimary
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    colRipple: Appearance.colors.colPrimaryActive
                    onClicked: root.save(false)
                    contentItem: Item {
                        Row {
                            id: saveRow
                            anchors.centerIn: parent
                            spacing: 8
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "save"
                                iconSize: 20
                                color: Appearance.colors.colOnPrimary
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Translation.tr("Save copy")
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.variableAxes: Appearance.font.variableAxes.title
                                color: Appearance.colors.colOnPrimary
                            }
                        }
                    }
                }
            }

            // Body: one column under 1000px, the pane beside it above.
            GridLayout {
                visible: root.hasVideo
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 16
                columns: root.wide ? 2 : 1
                columnSpacing: 16
                rowSpacing: 16

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    Rectangle {
                        id: previewBox
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 160
                        radius: Appearance.rounding.normal
                        color: Appearance.m3colors.m3surfaceContainerLowest
                        clip: true

                        TapHandler {
                            enabled: root.tab !== 1
                            onTapped: {
                                content.forceActiveFocus();
                                root.togglePlay();
                            }
                        }

                        VideoOutput {
                            id: videoOutput
                            anchors.fill: parent
                            fillMode: VideoOutput.PreserveAspectFit
                            // Turned a quarter, the frame is fitted again rather than cut off.
                            readonly property bool quarter: root.rotation % 180 !== 0
                            readonly property real fit: quarter && contentRect.width > 0
                                ? Math.min(1, previewBox.width / contentRect.height, previewBox.height / contentRect.width) : 1
                            transform: [
                                Rotation {
                                    angle: root.rotation
                                    origin.x: videoOutput.width / 2
                                    origin.y: videoOutput.height / 2
                                },
                                Scale {
                                    xScale: (root.flipHorizontal ? -1 : 1) * videoOutput.fit
                                    yScale: (root.flipVertical ? -1 : 1) * videoOutput.fit
                                    origin.x: videoOutput.width / 2
                                    origin.y: videoOutput.height / 2
                                }
                            ]

                            EditorCropFrame {
                                x: videoOutput.contentRect.x
                                y: videoOutput.contentRect.y
                                width: videoOutput.contentRect.width
                                height: videoOutput.contentRect.height
                                editor: root
                                editing: root.tab === 1
                            }
                        }

                        // Snapshot saved: a toast in the inverse surface (DESIGN 6.1).
                        Rectangle {
                            id: snapshotToast
                            function show(): void {
                                snapshotToast.shown = true;
                                toastTimer.restart();
                            }
                            property bool shown: false
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 16
                            implicitWidth: toastRow.implicitWidth + 32
                            implicitHeight: 48
                            radius: Appearance.rounding.full
                            color: Appearance.colors.colTooltip
                            opacity: shown ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity {
                                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                            }
                            Timer {
                                id: toastTimer
                                interval: 4000
                                onTriggered: snapshotToast.shown = false
                            }
                            RowLayout {
                                id: toastRow
                                anchors.centerIn: parent
                                spacing: 8
                                StyledText {
                                    text: Translation.tr("Frame saved")
                                    color: Appearance.colors.colOnTooltip
                                }
                                RippleButton {
                                    implicitHeight: 32
                                    implicitWidth: showText.implicitWidth + 24
                                    buttonRadius: Appearance.rounding.full
                                    colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnTooltip, 0.92)
                                    colRipple: ColorUtils.transparentize(Appearance.colors.colOnTooltip, 0.9)
                                    onClicked: root.showInFolder(root.snapshotPath)
                                    contentItem: StyledText {
                                        id: showText
                                        horizontalAlignment: Text.AlignHCenter
                                        text: Translation.tr("Show")
                                        font.variableAxes: Appearance.font.variableAxes.title
                                        color: Appearance.colors.colPrimaryContainer
                                    }
                                }
                            }
                        }
                    }

                    // Transport
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 64
                        spacing: 4

                        RippleButton {
                            implicitWidth: 48
                            implicitHeight: 48
                            Layout.rightMargin: 8
                            buttonRadius: Appearance.rounding.full
                            colBackground: Appearance.colors.colSecondaryContainer
                            colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                            colRipple: Appearance.colors.colSecondaryContainerActive
                            onClicked: root.togglePlay()
                            StyledToolTip {
                                text: root.playing ? Translation.tr("Pause (Space)") : Translation.tr("Play (Space)")
                            }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                text: root.playing ? "pause" : "play_arrow"
                                fill: 1
                                iconSize: 28
                                color: Appearance.colors.colOnSecondaryContainer
                            }
                        }
                        StyledText {
                            Layout.rightMargin: 8
                            textFormat: Text.StyledText
                            text: `${root.formatTime(root.position)} <font color="${Appearance.colors.colOnSurfaceVariant}">/ ${root.formatTime(root.duration)}</font>`
                            font.family: Appearance.font.family.numbers
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnSurface
                        }
                        IconButton {
                            visible: !root.compact
                            symbol: "skip_previous"
                            tip: Translation.tr("Go to start (Home)")
                            onClicked: root.seek(root.startTime)
                        }
                        IconButton {
                            symbol: "chevron_left"
                            tip: Translation.tr("Previous frame (←)")
                            onClicked: root.stepFrame(-1)
                        }
                        IconButton {
                            symbol: "chevron_right"
                            tip: Translation.tr("Next frame (→)")
                            onClicked: root.stepFrame(1)
                        }
                        IconButton {
                            visible: !root.compact
                            symbol: "skip_next"
                            tip: Translation.tr("Go to end (End)")
                            onClicked: root.seek(root.effectiveEndTime)
                        }
                        Item {
                            Layout.fillWidth: true
                        }
                        RippleButton {
                            implicitHeight: 32
                            implicitWidth: Math.max(48, rateText.implicitWidth + 24)
                            buttonRadius: Appearance.rounding.full
                            colBackground: Appearance.colors.colLayer2
                            colBackgroundHover: Appearance.colors.colLayer2Hover
                            colRipple: Appearance.colors.colLayer2Active
                            onClicked: root.cyclePlaybackRate()
                            StyledToolTip {
                                text: Translation.tr("Speed (S)")
                            }
                            contentItem: StyledText {
                                id: rateText
                                horizontalAlignment: Text.AlignHCenter
                                text: `${root.playbackRate}×`
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.variableAxes: Appearance.font.variableAxes.title
                                color: Appearance.colors.colOnLayer2
                            }
                        }
                        IconButton {
                            symbol: root.previewMuted || root.muteAudio ? "volume_off" : "volume_up"
                            enabled: !root.muteAudio
                            toggled: root.previewMuted
                            tip: root.previewMuted ? Translation.tr("Unmute preview") : Translation.tr("Mute preview")
                            onClicked: root.previewMuted = !root.previewMuted
                        }
                    }

                    EditorTrimStrip {
                        Layout.fillWidth: true
                        editor: root
                    }
                }

                EditorToolPane {
                    editor: root
                    compact: root.compact
                    Layout.fillWidth: !root.wide
                    Layout.fillHeight: root.wide
                    Layout.preferredWidth: root.wide ? 360 : -1
                    Layout.preferredHeight: root.wide ? -1 : Math.max(220, Math.round(root.height * 0.32))
                }
            }

            // Nothing open yet.
            Item {
                visible: !root.hasVideo
                Layout.fillWidth: true
                Layout.fillHeight: true

                PagePlaceholder {
                    id: emptyState
                    anchors.fill: parent
                    anchors.bottomMargin: 96
                    icon: "movie"
                    title: Translation.tr("No video open")
                    description: Translation.tr("Drop a video here, or choose one.")
                    descriptionHorizontalAlignment: Text.AlignHCenter
                }
                RippleButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: emptyState.bottom
                        implicitHeight: 40
                        implicitWidth: chooseRow.implicitWidth + 32
                        buttonRadius: Appearance.rounding.full
                        colBackground: Appearance.colors.colSecondaryContainer
                        colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                        colRipple: Appearance.colors.colSecondaryContainerActive
                        onClicked: filePicker.running = true
                        contentItem: Item {
                            Row {
                                id: chooseRow
                                anchors.centerIn: parent
                                spacing: 8
                                MaterialSymbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "folder_open"
                                    iconSize: 20
                                    color: Appearance.colors.colOnSecondaryContainer
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Translation.tr("Choose video")
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    font.variableAxes: Appearance.font.variableAxes.title
                                    color: Appearance.colors.colOnSecondaryContainer
                                }
                            }
                        }
                }
            }
        }

        // Details: opens under its button, closes on any press outside it.
        MouseArea {
            anchors.fill: parent
            visible: root.infoOpen
            onPressed: root.infoOpen = false
        }
        Rectangle {
            id: infoCard
            readonly property point anchorPoint: infoButton.mapToItem(content, infoButton.width, infoButton.height)
            x: Math.min(content.width - width - 16, anchorPoint.x - width + 8)
            y: anchorPoint.y + 8
            width: 280
            height: infoColumn.implicitHeight + 32
            radius: Appearance.rounding.large
            color: Appearance.colors.colSurfaceContainerHigh
            transformOrigin: Item.TopRight
            opacity: root.infoOpen ? 1 : 0
            scale: root.infoOpen ? 1 : 0.9
            visible: opacity > 0
            Behavior on opacity {
                NumberAnimation {
                    duration: root.infoOpen ? Appearance.animation.elementMoveFast.duration : Appearance.animation.elementMoveExit.duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.animationCurves.expressiveEffects
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: root.infoOpen ? Appearance.animation.elementMoveEnter.duration : Appearance.animation.elementMoveExit.duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.infoOpen ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.emphasizedAccel
                }
            }

            StyledRectangularShadow {
                target: infoCard
            }

            ColumnLayout {
                id: infoColumn
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8
                Repeater {
                    model: {
                        const v = root.videoMetadata.video || {};
                        const f = root.videoMetadata.format || {};
                        const bitrate = Number(f.bitrate || v.bitrate || 0);
                        return [
                            { k: Translation.tr("Length"), v: root.duration > 0 ? root.formatTime(root.duration) : "—" },
                            { k: Translation.tr("Resolution"), v: Number(v.width) > 0 ? `${v.width} × ${v.height}` : "—" },
                            { k: Translation.tr("Frame rate"), v: Number(v.fps) > 0 ? `${Number(v.fps).toFixed(v.fps % 1 === 0 ? 0 : 2)} fps` : "—" },
                            { k: Translation.tr("Bitrate"), v: bitrate > 0 ? (bitrate >= 1e6 ? `${(bitrate / 1e6).toFixed(1)} Mbps` : `${Math.round(bitrate / 1000)} kbps`) : "—" },
                            { k: Translation.tr("Size"), v: root.formatBytes(root.currentFileSize) }
                        ];
                    }
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        StyledText {
                            Layout.fillWidth: true
                            text: modelData.k
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                        StyledText {
                            text: modelData.v
                            font.family: Appearance.font.family.numbers
                            color: Appearance.colors.colOnSurface
                        }
                    }
                }
            }
        }

        // Drop a file anywhere on the window to open it.
        DropArea {
            id: dropArea
            anchors.fill: parent
            onDropped: drop => {
                if (!drop.hasUrls || drop.urls.length === 0)
                    return;
                const url = drop.urls[0].toString();
                root.loadNewVideo(decodeURIComponent(url.replace(/^file:\/\//, "")));
            }
        }
        Rectangle {
            anchors.fill: parent
            color: Appearance.colors.colScrim
            opacity: dropArea.containsDrag ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            StyledText {
                anchors.centerIn: parent
                text: Translation.tr("Drop to open")
                font.pixelSize: Appearance.font.pixelSize.huge
                font.family: Appearance.font.family.title
                color: Appearance.colors.colOnSurface
            }
        }

        EditorSaveDialog {
            id: saveDialog
            anchors.fill: parent
            editor: root
        }
    }

    component IconButton: RippleButton {
        id: iconBtn
        property string symbol
        property string tip

        implicitWidth: 40
        implicitHeight: 40
        buttonRadius: Appearance.rounding.full
        colBackgroundHover: Appearance.colors.colLayer0Hover
        colRipple: Appearance.colors.colLayer0Active
        colBackgroundToggled: Appearance.colors.colSecondaryContainer
        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
        colRippleToggled: Appearance.colors.colSecondaryContainerActive
        StyledToolTip {
            text: iconBtn.tip
        }
        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            text: iconBtn.symbol
            iconSize: 24
            fill: iconBtn.toggled ? 1 : 0
            color: iconBtn.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant
        }
    }
}
