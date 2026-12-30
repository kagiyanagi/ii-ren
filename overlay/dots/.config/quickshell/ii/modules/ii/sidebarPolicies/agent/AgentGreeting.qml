pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.transcribe
import Quickshell
import QtQuick
import QtQuick.Layouts
import "greeting.js" as Greeting

/**
 * The tab before the first message: a greeting for the hour, with your name on a line of its
 * own, and ways to start that need no blank page: the window you were in, what you copied, a
 * shell command, the command list. Each open plays the lines in, one after another.
 */
Item {
    id: root

    property bool shown: true
    // "appId — title" of the window `@window` will name, or empty.
    property string windowName: ""
    property string commandPrefix: "/"

    // A starter lands in the composer rather than being sent: each one opens a
    // question that only the user can finish.
    signal compose(string text)
    signal quote(string text)

    // Read once per open, so a chip never changes under the pointer.
    property string clip: ""
    readonly property string windowTitle: {
        const cut = root.windowName.indexOf(" — ");
        const title = cut >= 0 ? root.windowName.slice(cut + 3).trim() : "";
        return title.length > 0 ? title : (cut >= 0 ? root.windowName.slice(0, cut) : root.windowName);
    }

    readonly property date now: DateTime.clock.date
    readonly property var parts: Greeting.parts(root.now, Greeting.displayName(SystemInfo.username))

    // Two weights and no swell between them: every value of an axis is a font face of its own.
    readonly property var axesLead: Appearance.font.variableAxes.main
    readonly property var axesName: Appearance.font.variableAxes.title
    // Display small, which a page has once at most (DESIGN.md 7).
    readonly property int displaySize: 36

    function replay(): void {
        if (!root.shown)
            return;
        root.clip = (Quickshell.clipboardText ?? "").trim();
        if (!ClockStyle.reducedMotion)
            entrance.restart();
    }

    readonly property bool panelOpen: GlobalStates.sidebarLeftOpen
    onPanelOpenChanged: {
        if (root.panelOpen)
            root.replay();
    }
    onShownChanged: root.replay()
    Component.onCompleted: if (root.panelOpen) root.replay()

    property QtObject opacitySpec: Appearance.animation.elementMoveFast
    opacity: {
        root.opacitySpec = root.shown ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
        return root.shown ? 1 : 0;
    }
    visible: opacity > 0
    Behavior on opacity {
        NumberAnimation {
            duration: root.opacitySpec.duration
            easing.type: root.opacitySpec.type
            easing.bezierCurve: root.opacitySpec.bezierCurve
        }
    }

    // One line's way in: held for its place in the queue, then risen on the
    // spatial spec while it fades up on the effects one (2.3).
    component Rise: SequentialAnimation {
        id: rise
        required property Item line
        required property Translate shift
        property int order: 0

        PauseAnimation {
            duration: rise.order * ClockStyle.staggerStep
        }
        ParallelAnimation {
            NumberAnimation {
                target: rise.shift
                property: "y"
                to: 0
                duration: Appearance.animation.elementMoveEnter.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
            }
            NumberAnimation {
                target: rise.line
                property: "opacity"
                to: 1
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveEffects
            }
        }
    }

    SequentialAnimation {
        id: entrance
        ScriptAction {
            script: {
                for (const line of [mark, leadLine, nameLine, promptLine, starters])
                    line.opacity = 0;
                for (const shift of [markShift, leadShift, nameShift, promptShift, startersShift])
                    shift.y = ClockStyle.gapLarge;
                mark.rotation = -70;
            }
        }
        ParallelAnimation {
            Rise { line: mark; shift: markShift; order: 0 }
            NumberAnimation { // The turn the empty page's mark always made: a transform, so spatial
                target: mark
                property: "rotation"
                to: 0
                duration: Appearance.animation.elementMoveEnter.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
            }
            Rise { line: leadLine; shift: leadShift; order: 1 }
            Rise { line: nameLine; shift: nameShift; order: 2 }
            Rise { line: promptLine; shift: promptShift; order: 3 }
            Rise { line: starters; shift: startersShift; order: 4 }
        }
    }

    /** A way to start, as a row that says what it will put in the message box. */
    component Starter: SpeechChoiceRow {
        id: starter
        signal picked()
        onClicked: starter.picked()
    }

    ColumnLayout {
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: ClockStyle.gap
            rightMargin: ClockStyle.gap
        }
        spacing: 0

        MaterialShapeWrappedMaterialSymbol {
            id: mark
            transform: Translate { id: markShift }
            text: "robot_2"
            shape: MaterialShape.Shape.Cookie9Sided
            color: ClockStyle.colSecondaryContainer
            colSymbol: ClockStyle.colOnSecondaryContainer
            padding: ClockStyle.gapLarge
            iconSize: ClockStyle.gapHuge + ClockStyle.gapSmall
            fill: 1
        }

        StyledText {
            id: leadLine
            Layout.fillWidth: true
            Layout.topMargin: ClockStyle.gapLarge
            transform: Translate { id: leadShift }
            wrapMode: Text.Wrap
            text: root.parts.lead
            color: ClockStyle.colOnSurface
            font.family: ClockStyle.fontTitle
            font.pixelSize: root.displaySize
            font.variableAxes: root.axesLead
        }
        StyledText {
            id: nameLine
            Layout.fillWidth: true
            visible: root.parts.name.length > 0
            transform: Translate { id: nameShift }
            elide: Text.ElideRight
            text: root.parts.name
            color: ClockStyle.colPrimary
            font.family: ClockStyle.fontTitle
            font.pixelSize: root.displaySize
            font.variableAxes: root.axesName
        }
        StyledText {
            id: promptLine
            Layout.fillWidth: true
            Layout.topMargin: ClockStyle.gapSmall
            transform: Translate { id: promptShift }
            wrapMode: Text.Wrap
            text: Greeting.subtitle(root.now)
            color: ClockStyle.colSubtext
            font.pixelSize: ClockStyle.textLarge
        }

        ColumnLayout {
            id: starters
            Layout.fillWidth: true
            Layout.topMargin: ClockStyle.gapHuge
            transform: Translate { id: startersShift }
            spacing: 2

            Starter {
                visible: root.windowTitle.length > 0
                symbol: "select_window"
                title: Translation.tr("Ask about this window")
                summary: root.windowTitle
                first: true
                onPicked: root.compose("@window ")
            }
            Starter {
                visible: root.clip.length > 0
                symbol: "content_paste"
                title: Translation.tr("Ask about what you copied")
                summary: Translation.tr("It goes in as a quote, for you to write under")
                first: root.windowTitle.length === 0
                onPicked: root.quote(root.clip)
            }
            Starter {
                symbol: "terminal"
                title: Translation.tr("Run a command")
                summary: Translation.tr("Start with ! and it runs here, not with the agent")
                first: root.windowTitle.length === 0 && root.clip.length === 0
                onPicked: root.compose("!")
            }
            Starter {
                symbol: "bolt"
                title: Translation.tr("Commands and skills")
                summary: Translation.tr("Start with /")
                last: true
                onPicked: root.compose(root.commandPrefix)
            }
        }
    }
}
