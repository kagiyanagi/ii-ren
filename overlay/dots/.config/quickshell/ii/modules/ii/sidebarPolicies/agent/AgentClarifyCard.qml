pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.transcribe
import qs.modules.ii.usage.limits

/**
 * The agent's own question. One choice answers as it is pressed; several are ticked and sent.
 * A typed answer goes beside them unless the question refuses one, as Antigravity's do. A batch
 * is walked one question at a time.
 */
AgentRequestCard {
    id: root

    readonly property var questions: root.latched?.questions ?? []
    readonly property bool isBatch: root.questions.length > 0
    property int questionIndex: 0
    readonly property var current: root.isBatch ? (root.questions[root.questionIndex] ?? null) : root.latched

    readonly property var choices: root.current?.choices ?? []
    readonly property bool multiSelect: root.current?.multi_select ?? false
    readonly property bool typedAnswer: (root.current?.allow_custom ?? true) || root.choices.length === 0
    readonly property string questionId: root.isBatch ? (root.current?.qid ?? "") : ""
    property var selected: []

    symbol: "help"
    title: root.current?.question ?? ""

    // A replaced batch starts at its first question, not where the last one was left.
    onLatchedChanged: {
        root.questionIndex = 0;
        root.selected = [];
        answerField.text = "";
    }

    function answer(text: string): void {
        if (text.length === 0)
            return;
        AgentService.respondToClarify(text, root.questionId);
        if (root.isBatch && root.questionIndex < root.questions.length - 1) {
            root.questionIndex++;
            root.selected = [];
            answerField.text = "";
        }
    }
    function send(): void {
        root.answer(root.multiSelect ? root.selected.join(", ") : answerField.text.trim());
    }
    function toggleChoice(choice: string): void {
        root.selected = root.selected.includes(choice) ? root.selected.filter(item => item !== choice) : [...root.selected, choice];
    }

    // With nothing to pick, the caret goes where the answer is typed; focus cannot land
    // on a card that has not started to open.
    function focusIfTyped(): void {
        if (root.visible && root.shown && root.choices.length === 0)
            answerField.forceActiveFocus();
    }
    onCurrentChanged: root.focusIfTyped()
    onVisibleChanged: root.focusIfTyped()

    StyledText {
        visible: root.isBatch && root.questions.length > 1
        text: Translation.tr("Question %1 of %2").arg(root.questionIndex + 1).arg(root.questions.length)
        font.pixelSize: ClockStyle.textSmall
        color: ClockStyle.colOnSecondaryContainer
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.choices.length > 0
        spacing: 2

        Repeater {
            model: root.choices

            SpeechChoiceRow {
                required property string modelData
                required property int index
                title: modelData
                // A choice on its own is an answer, not a state: only ticks are kept.
                symbol: root.multiSelect ? "check_box_outline_blank" : "arrow_forward"
                chosen: root.multiSelect && root.selected.includes(modelData)
                first: index === 0
                last: index === root.choices.length - 1
                colContent: ClockStyle.colOnSecondaryContainer
                colBackground: ColorUtils.applyAlpha(ClockStyle.colOnSecondaryContainer, chosen ? 0.18 : 0.08)
                colBackgroundHover: ColorUtils.applyAlpha(ClockStyle.colOnSecondaryContainer, chosen ? 0.24 : 0.14)
                colRipple: ColorUtils.applyAlpha(ClockStyle.colOnSecondaryContainer, 0.2)
                onClicked: root.multiSelect ? root.toggleChoice(modelData) : root.answer(modelData)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.multiSelect || root.typedAnswer
        spacing: ClockStyle.gapSmall

        ToolbarTextField {
            id: answerField
            Layout.fillWidth: true
            Layout.fillHeight: false
            visible: !root.multiSelect
            implicitHeight: ClockStyle.buttonHeight
            leftPadding: ClockStyle.gapLarge
            rightPadding: ClockStyle.gapLarge
            colBackground: ColorUtils.applyAlpha(ClockStyle.colOnSecondaryContainer, 0.08)
            color: ClockStyle.colOnSecondaryContainer
            placeholderTextColor: ColorUtils.applyAlpha(ClockStyle.colOnSecondaryContainer, 0.7)
            placeholderText: root.choices.length > 0 ? Translation.tr("Or type an answer") : Translation.tr("Type an answer")
            onAccepted: root.send()
        }
        Item {
            Layout.fillWidth: true
            visible: root.multiSelect
        }
        LimitsTintButton {
            enabled: root.multiSelect ? root.selected.length > 0 : answerField.text.trim().length > 0
            label: Translation.tr("Answer")
            solid: true
            colContent: ClockStyle.colPrimary
            colSolidContent: ClockStyle.colOnPrimary
            onClicked: root.send()
        }
    }
}
