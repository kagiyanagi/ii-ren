pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * Every model the agent offers, in one list with a search field, from the agent's own inventory.
 * Applies to this chat and the next; what the program uses in a terminal is left alone.
 */
AgentPopover {
    id: root

    opensUp: true
    cardWidth: 340

    // concat, not flatMap: the list arrives as a QML sequence, which has no flatMap.
    readonly property var models: [].concat(...(AgentService.providers ?? []).map(provider => (provider.models ?? []).map(model => ({
        key: `${provider.slug}/${model}`,
        name: model,
        slug: provider.slug,
        providerName: provider.name ?? provider.slug,
        reasoning: provider.capabilities?.[model]?.reasoning ?? false
    }))))
    readonly property bool severalProviders: (AgentService.providers ?? []).length > 1

    function pick(row: var): void {
        if (!row)
            return;
        AgentService.setModel(row.name, row.slug);
        root.close();
    }

    onOpened: root.bodyItem?.begin()

    body: ColumnLayout {
        id: page
        spacing: ClockStyle.gapSmall

        readonly property string query: field.text.trim().toLowerCase()
        readonly property var rows: page.query.length === 0 ? root.models
            : root.models.filter(row => `${row.name} ${row.providerName}`.toLowerCase().includes(page.query))

        // Opens on the model in use, not at the top of a long list.
        function begin(): void {
            field.text = "";
            field.forceActiveFocus();
            list.currentIndex = Math.max(0, page.rows.findIndex(row => row.name === AgentService.currentModel));
            list.positionViewAtIndex(list.currentIndex, ListView.Center);
        }

        ToolbarTextField {
            id: field
            Layout.fillWidth: true
            Layout.fillHeight: false
            implicitHeight: ClockStyle.buttonHeight
            leftPadding: ClockStyle.gapLarge * 2 + ClockStyle.iconNormal - ClockStyle.gapSmall
            colBackground: ClockStyle.colField
            placeholderText: Translation.tr("Search models")
            onTextEdited: list.currentIndex = 0
            Keys.onDownPressed: list.incrementCurrentIndex()
            Keys.onUpPressed: list.decrementCurrentIndex()
            Keys.onReturnPressed: root.pick(page.rows[list.currentIndex])
            Keys.onEnterPressed: root.pick(page.rows[list.currentIndex])
            // Esc clears a filter before it closes the card.
            Keys.onEscapePressed: {
                if (field.text.length > 0)
                    field.text = "";
                else
                    root.close();
            }

            MaterialSymbol {
                anchors {
                    left: parent.left
                    leftMargin: ClockStyle.gapLarge
                    verticalCenter: parent.verticalCenter
                }
                text: "search"
                iconSize: ClockStyle.iconNormal
                color: ClockStyle.colSubtext
            }
        }

        StyledListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 320)
            visible: page.rows.length > 0
            clip: true
            spacing: 2
            animateAppearance: false
            // The card opens on the current row at once instead of scrolling to it.
            highlightMoveDuration: 0
            model: page.rows

            delegate: AgentChoiceRow {
                required property var modelData
                required property int index
                width: list.width
                symbol: modelData.reasoning ? "neurology" : "bolt"
                title: modelData.name
                summary: root.severalProviders ? modelData.providerName : ""
                chosen: modelData.name === AgentService.currentModel && [modelData.slug, modelData.providerName].includes(AgentService.currentProvider)
                current: ListView.isCurrentItem && field.text.length > 0
                first: index === 0
                last: index === list.count - 1
                onClicked: root.pick(modelData)
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.margins: ClockStyle.gap
            visible: page.rows.length === 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            font.pixelSize: ClockStyle.textNormal
            color: ClockStyle.colSubtext
            // Loading is said as loading, not as an agent with no models.
            text: root.models.length > 0 ? Translation.tr("No model matches “%1”").arg(field.text.trim())
                : AgentService.providersLoading ? Translation.tr("Loading models…") : Translation.tr("No models to choose from")
        }
    }
}
