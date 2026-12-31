pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.usage.limits

/**
 * One line of what the translator is doing, or the card that says why it is not and mends it.
 * Over the toolbar, so the toolbar never moves for it.
 */
Item {
    id: root

    required property ScreenTranslationSession session
    /** The services popover, with this one's setup open. */
    signal servicesWanted(string id)
    signal sourceWanted()

    readonly property var problem: root.session.problem
    readonly property var wanted: {
        if (ScreenTranslation.getting.length > 0 && root.problem !== null && root.getName.length > 0)
            return { symbol: "download", title: Translation.tr("Downloading"), detail: Translation.tr("It goes on when you close this"), getting: true, actions: [
                { symbol: "close", label: Translation.tr("Cancel"), run: () => ScreenTranslation.cancelGet() }] };
        if (root.problem !== null)
            return Object.assign({}, root.problem, root.failed ? { title: ScreenTranslation.getError, serious: true } : {}, { actions: root.actions(root.problem) });
        if (root.session.state === "reading")
            return { title: Translation.tr("Reading the screen with %1").arg(ScreenTranslation.reader.name), quiet: true, actions: [] };
        if (root.session.state === "translating")
            return { title: Translation.tr("Translating with %1").arg(ScreenTranslation.engine.id === "ai" ? ScreenTranslation.aiModelName : ScreenTranslation.engine.name), quiet: true, actions: [] };
        return null;
    }
    /** What the problem's download is called in ScreenTranslation.get. */
    readonly property string getName: root.problem === null ? "" : root.problem.fix === "manga" ? "manga:"
        : root.problem.fix === "language" ? `language:${root.sourceCode}`
        : root.problem.fix === "pair" ? `pair:${root.sourceCode}>${ScreenTranslation.target}` : ""
    readonly property string sourceCode: ScreenTranslation.source !== "auto" ? ScreenTranslation.source : root.problem?.from ?? ""
    readonly property bool failed: root.getName.length > 0 && ScreenTranslation.getFailed === root.getName

    function actions(problem: var): var {
        const other = { symbol: "tune", label: Translation.tr("Other services"), run: () => root.servicesWanted("") };
        const again = { symbol: "refresh", label: Translation.tr("Try again"), run: () => root.session.retry() };
        switch (problem.fix) {
        case "language":
        case "manga":
        case "pair":
            return [{ symbol: "download", label: root.failed ? Translation.tr("Try again") : Translation.tr("Download"), run: () => {
                const cut = root.getName.indexOf(":");
                ScreenTranslation.get(root.getName.slice(0, cut), root.getName.slice(cut + 1));
            } }, other];
        case "source":
            return [{ symbol: "translate", label: Translation.tr("Choose the language"), run: () => root.sourceWanted() }, other];
        case "languages":
            return [{ symbol: "add", label: Translation.tr("Add a language"), run: () => {
                GlobalStates.screenTranslatorOpen = false;
                GlobalStates.openSettingsPage("screenTranslator");
            } }, other];
        case "retry":
            return [again, other];
        case "services":
            const lacking = [ScreenTranslation.reader, ScreenTranslation.engine].find(entry => ScreenTranslation.lacks(entry).length > 0);
            const refused = problem.code === "key" ? (root.session.found.length > 0 ? ScreenTranslation.engine : ScreenTranslation.reader) : null;
            if (problem.code === "no-key" || problem.code === "key")
                return [{ symbol: "key", label: problem.code === "key" ? Translation.tr("Change the key") : Translation.tr("Add the key"), run: () => root.servicesWanted((refused ?? lacking)?.id ?? "") }, other];
            if (problem.code === "address")
                return [{ symbol: "dns", label: Translation.tr("Add the address"), run: () => root.servicesWanted("libre") }, other];
            return [other];
        }
        return [];
    }

    // The last one stays readable while it leaves.
    property var last: null
    onWantedChanged: if (root.wanted !== null) root.last = root.wanted
    readonly property bool quiet: root.last?.quiet ?? false
    readonly property color colContent: root.last?.serious ? ClockStyle.colOnErrorContainer : root.quiet ? ClockStyle.colOnSurface : ClockStyle.colOnSecondaryContainer

    implicitWidth: card.width
    implicitHeight: card.height
    visible: opacity > 0
    opacity: root.wanted !== null ? 1 : 0
    Behavior on opacity {
        animation: ClockStyle.motionFast.numberAnimation.createObject(this)
    }

    StyledRectangularShadow {
        target: card
    }
    Rectangle {
        id: card
        width: root.quiet ? line.implicitWidth + ClockStyle.gapLarge * 2 : 440
        height: root.quiet ? ClockStyle.chipHeight : column.implicitHeight + ClockStyle.gapLarge * 2
        radius: root.quiet ? height / 2 : ClockStyle.radiusCard
        color: root.last?.serious ? ClockStyle.colErrorContainer : root.quiet ? Appearance.m3colors.m3surfaceContainer : ClockStyle.colSecondaryContainer

        MouseArea { // Not the picture's drag
            anchors.fill: parent
        }

        StyledText {
            id: line
            anchors.centerIn: parent
            visible: root.quiet
            text: root.last?.title ?? ""
            font.pixelSize: ClockStyle.textNormal
            color: root.colContent
        }

        ColumnLayout {
            id: column
            visible: !root.quiet
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: ClockStyle.cardPadding
                rightMargin: ClockStyle.cardPadding
            }
            spacing: ClockStyle.gap

            RowLayout {
                Layout.fillWidth: true
                spacing: ClockStyle.gap
                MaterialSymbol {
                    Layout.alignment: Qt.AlignTop
                    text: root.last?.symbol ?? ""
                    iconSize: ClockStyle.iconNormal
                    fill: 1
                    color: root.colContent
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        text: root.last?.title ?? ""
                        font.pixelSize: ClockStyle.textNormal
                        font.weight: Font.DemiBold
                        color: root.colContent
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.last?.detail ?? ""
                        font.pixelSize: ClockStyle.textSmall
                        color: root.colContent
                        opacity: 0.8
                        wrapMode: Text.Wrap
                    }
                }
            }
            ScreenTranslatorProgress {
                Layout.fillWidth: true
                visible: root.last?.getting ?? false
                colContent: root.colContent
            }
            Flow {
                Layout.fillWidth: true
                visible: (root.last?.actions?.length ?? 0) > 0
                spacing: ClockStyle.gapSmall
                Repeater {
                    model: root.last?.actions ?? []
                    LimitsTintButton {
                        required property var modelData
                        height_: ClockStyle.chipHeight
                        symbol: modelData.symbol
                        label: modelData.label
                        colContent: root.colContent
                        onClicked: modelData.run()
                    }
                }
            }
        }
    }
}
