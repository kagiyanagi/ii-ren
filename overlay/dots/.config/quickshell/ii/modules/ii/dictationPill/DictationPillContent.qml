pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.transcribe
import qs.modules.ii.usage.limits

/**
 * What the pill holds, one stage at a time: the recording with its controls, the modes to choose
 * from, what stands in the way, or what was written. The controls are the Transcribe tab's own.
 */
Rectangle {
    id: root

    property bool shown: false
    property bool choosing: false

    readonly property bool working: DictationService.transcribing || DictationService.inserting
    readonly property string stage: DictationService.recording && root.choosing ? "modes"
        : DictationService.busy || DictationService.inserting ? "session"
        : (DictationService.blocked || DictationService.failed) && issue.notice ? "issue"
        : DictationService.written.length > 0 ? "written" : ""
    property string shownStage: ""

    // The last of each stays readable while the pill leaves.
    property var notice: null
    property string written: ""

    readonly property Item face: root.shownStage === "session" ? sessionLoader
        : root.shownStage === "modes" ? modesLoader : root.shownStage === "issue" ? issueLoader : writtenLoader

    /** As it was before it was opened. */
    function putBack(): void {
        swap.stop();
        faces.opacity = 1;
        root.choosing = false;
        root.shownStage = "";
    }

    onStageChanged: root.followStage()
    Component.onCompleted: root.followStage()

    function followStage(): void {
        if (root.stage === "" || root.stage === root.shownStage && !swap.running)
            return;
        if (root.shownStage === "")
            root.shownStage = root.stage;
        else
            swap.restart();
    }

    SequentialAnimation {
        id: swap
        NumberAnimation {
            target: faces
            property: "opacity"
            to: 0
            duration: ClockStyle.motionExit.duration
            easing.type: ClockStyle.motionExit.type
            easing.bezierCurve: ClockStyle.motionExit.bezierCurve
        }
        ScriptAction {
            script: if (root.stage !== "") root.shownStage = root.stage
        }
        NumberAnimation {
            target: faces
            property: "opacity"
            to: 1
            duration: ClockStyle.motionFast.duration
            easing.type: ClockStyle.motionFast.type
            easing.bezierCurve: ClockStyle.motionFast.bezierCurve
        }
    }

    SpeechIssue {
        id: issue
        onNoticeChanged: if (issue.notice) root.notice = issue.notice
        Component.onCompleted: root.notice = issue.notice
    }

    Connections {
        target: DictationService
        function onWrittenChanged(): void {
            if (DictationService.written.length > 0)
                root.written = DictationService.written.replace(/\s+/g, " ");
        }
        function onRecordingChanged(): void {
            root.choosing = false;
        }
    }

    implicitHeight: Appearance.sizes.toolbarHeight + ClockStyle.gapTiny * 2
    implicitWidth: root.face.implicitWidth + ClockStyle.gapTiny * 2
    Behavior on implicitWidth {
        enabled: root.shown && !ClockStyle.reducedMotion
        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
    }
    radius: ClockStyle.pill(root.implicitHeight)
    color: Appearance.m3colors.m3surfaceContainer

    StyledRectangularShadow {
        target: root
        radius: root.radius
        z: -1
    }

    // The result leaves by itself, but not from under the pointer.
    HoverHandler {
        id: hover
    }
    Timer {
        interval: 4000
        running: root.stage === "written" && !hover.hovered
        onTriggered: DictationService.dismiss()
    }

    component PillButton: LimitsTintButton {
        id: pillButton
        property string tip: ""
        height_: ClockStyle.iconButton
        StyledToolTip {
            text: pillButton.tip
        }
    }

    component Lines: ColumnLayout {
        id: lines
        property string title: ""
        property string detail: ""
        spacing: 0

        StyledText {
            Layout.maximumWidth: 320
            text: lines.title
            font.pixelSize: ClockStyle.textNormal
            font.weight: Font.DemiBold
            color: ClockStyle.colOnSurface
            elide: Text.ElideRight
        }
        StyledText {
            Layout.maximumWidth: 320
            visible: text.length > 0
            text: lines.detail
            font.pixelSize: ClockStyle.textSmall
            color: ClockStyle.colOnSurfaceVariant
            elide: Text.ElideRight
        }
    }

    Item {
        id: faces
        anchors.fill: parent

        // ── The recording ─────────────────────────────────────────────────
        // Made anew after use, while the pill is closed: a button hidden under the pointer stays lit.
        Loader {
            id: sessionLoader
            anchors.centerIn: parent
            active: root.shownStage !== "issue" && root.shownStage !== "written"
            visible: root.shownStage === "session"
            sourceComponent: RowLayout {
                spacing: ClockStyle.gapSmall

                PillButton {
                    Layout.leftMargin: ClockStyle.gapTiny
                    symbol: "delete"
                    tip: Translation.tr("Discard")
                    enabled: !DictationService.inserting
                    onClicked: DictationService.discard()
                }

                LevelTape {
                    id: tape
                    readonly property bool still: root.working || SpeechToText.state === "paused"

                    Layout.preferredWidth: 176
                    Layout.preferredHeight: ClockStyle.iconButton - ClockStyle.gapSmall
                    live: root.shown && root.shownStage === "session" && SpeechToText.state === "recording"
                    color: ClockStyle.colOnSurface
                    colBehind: root.color
                    inset: time.width + ClockStyle.gapSmall
                    covered: tape.still

                    StyledText {
                        id: time
                        anchors.verticalCenter: parent.verticalCenter
                        text: `${Math.floor(SpeechToText.seconds / 60)}:${String(SpeechToText.seconds % 60).padStart(2, "0")}`
                        font.family: ClockStyle.fontNumbers
                        font.variableAxes: ClockStyle.axesDigits
                        font.pixelSize: ClockStyle.textLarge
                        color: ClockStyle.colOnSurface
                    }
                    StyledText {
                        anchors {
                            left: time.right
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: ClockStyle.gap
                        }
                        visible: tape.still
                        text: root.working ? Translation.tr("Writing it down…") : Translation.tr("Paused")
                        font.pixelSize: ClockStyle.textNormal
                        color: ClockStyle.colOnSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                PillButton {
                    readonly property bool paused: SpeechToText.state === "paused"
                    symbol: paused ? "mic" : "pause"
                    tip: paused ? Translation.tr("Go on recording") : Translation.tr("Turn the microphone off for now")
                    enabled: !root.working
                    onClicked: SpeechToText.togglePause()
                }

                PillButton {
                    symbol: SpeechToText.current.online ? "cloud" : "computer"
                    label: SpeechToText.current.name
                    tip: Translation.tr("Choose how it is transcribed")
                    enabled: !root.working
                    onClicked: root.choosing = true
                }

                MicButton {
                    size: Appearance.sizes.toolbarHeight
                    working: root.working
                    shown: root.shown
                    stopTip: DictationService.options.outputMode === "clipboard" ? Translation.tr("Stop and copy (Super+Shift+D)")
                        : Translation.tr("Stop and insert (Super+Shift+D)")
                }
            }
        }

        // ── The modes that would work now; the recording goes on meanwhile ─
        Loader {
            id: modesLoader
            anchors.centerIn: parent
            active: root.shownStage === "modes"
            sourceComponent: RowLayout {
                spacing: ClockStyle.gapSmall

                PillButton {
                    Layout.leftMargin: ClockStyle.gapTiny
                    symbol: "arrow_back"
                    tip: Translation.tr("Back")
                    onClicked: root.choosing = false
                }
                ToolbarTabBar {
                    id: modes
                    readonly property var usable: SpeechToText.modes.filter(entry => SpeechToText.modeReady(entry))
                    requestOnly: true
                    showShortcutNumbers: false
                    tabButtonList: modes.usable.map(entry => ({ name: entry.name, icon: entry.online ? "cloud" : "computer" }))
                    currentIndex: modes.usable.findIndex(entry => entry.id === SpeechToText.mode)
                    onIndexSelected: index => {
                        SpeechToText.options.mode = modes.usable[index].id;
                        root.choosing = false;
                    }
                }
                PillButton {
                    Layout.rightMargin: ClockStyle.gapTiny
                    symbol: "settings"
                    tip: Translation.tr("Speech to text settings")
                    onClicked: {
                        root.choosing = false;
                        GlobalStates.openSettingsPage("speechToText");
                    }
                }
            }
        }

        // ── What stands in the way ────────────────────────────────────────
        Loader {
            id: issueLoader
            anchors.centerIn: parent
            active: root.shownStage === "issue"
            sourceComponent: RowLayout {
                spacing: ClockStyle.gapSmall

                MaterialSymbol {
                    Layout.leftMargin: ClockStyle.gap
                    text: root.notice?.symbol ?? ""
                    iconSize: ClockStyle.iconNormal
                    fill: 1
                    color: root.notice?.serious ? ClockStyle.colError : ClockStyle.colOnSurface
                }
                Lines {
                    Layout.rightMargin: ClockStyle.gapSmall
                    title: root.notice?.title ?? ""
                    detail: issue.downloading ? Translation.tr("%1%").arg(Math.floor(SpeechToText.downloadProgress * 100)) : root.notice?.detail ?? ""
                }
                Repeater {
                    model: root.notice?.actions ?? []
                    PillButton {
                        required property var modelData
                        symbol: modelData.symbol
                        label: modelData.label
                        onClicked: {
                            modelData.run();
                            if (DictationService.blocked && GlobalStates.settingsOpen)
                                DictationService.dismiss();
                        }
                    }
                }
                PillButton {
                    Layout.rightMargin: ClockStyle.gapTiny
                    symbol: "close"
                    tip: SpeechToText.recordingKept ? Translation.tr("Close and discard the recording") : Translation.tr("Close")
                    onClicked: DictationService.dismiss()
                }
            }
        }

        // ── What was written ──────────────────────────────────────────────
        Loader {
            id: writtenLoader
            anchors.centerIn: parent
            active: root.shownStage === "written"
            sourceComponent: RowLayout {
                spacing: ClockStyle.gapSmall

                MaterialSymbol {
                    Layout.leftMargin: ClockStyle.gap
                    text: DictationService.writtenHow === "clipboard" ? "content_copy" : "check"
                    iconSize: ClockStyle.iconNormal
                    color: ClockStyle.colOnSurface
                }
                Lines {
                    Layout.rightMargin: ClockStyle.gapSmall
                    title: root.written
                    detail: DictationService.writtenHow === "clipboard" ? Translation.tr("On the clipboard, ready to paste") : Translation.tr("Inserted where your cursor is")
                }
                PillButton {
                    visible: DictationService.writtenHow !== "clipboard"
                    symbol: "content_copy"
                    label: Translation.tr("Copy")
                    onClicked: DictationService.copyWritten()
                }
                PillButton {
                    Layout.rightMargin: ClockStyle.gapTiny
                    symbol: "close"
                    tip: Translation.tr("Close")
                    onClicked: DictationService.dismiss()
                }
            }
        }
    }
}
