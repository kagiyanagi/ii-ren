pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.transcribe

/**
 * The readers or the engines as one connected list, shared by the overlay and the settings
 * page. A row that works is a choice; one that needs something first opens to it, and is
 * chosen once it has it.
 */
ColumnLayout {
    id: root

    required property var entries
    property string chosen: ""
    /** The row whose setup is open. */
    property string opened: ""
    /** On the settings page, where the languages have their own list. */
    property bool inSettings: false

    signal picked(string id)

    function show(id: string): void {
        root.opened = id;
    }

    spacing: ClockStyle.gapTiny / 2

    Repeater {
        id: rows
        model: root.entries

        SpeechChoiceRow {
            id: row
            required property var modelData
            required property int index
            readonly property string lack: ScreenTranslation.lacks(row.modelData)
            readonly property bool keyed: row.modelData.key.length > 0 || row.modelData.id === "libre"
            readonly property bool removable: row.modelData.id === "manga" && ScreenTranslation.hasManga

            first: row.index === 0
            last: row.index === rows.count - 1
            symbol: row.modelData.online ? "cloud" : "computer"
            title: row.modelData.name
            summary: row.modelData.id === "ai" && row.lack.length === 0
                ? Translation.tr("%1. It sees all the text at once, with its context").arg(ScreenTranslation.aiModelName)
                : row.modelData.id === "tesseract" && ScreenTranslation.readableNames.length > 0
                ? Translation.tr("Quick and private. Reads %1").arg(ScreenTranslation.readableNames) : row.modelData.summary
            note: ({
                "no-key": Translation.tr("Needs a key"),
                "keyring": Translation.tr("Keyring locked"),
                "address": Translation.tr("Needs a server"),
                "no-manga": Translation.tr("2 GB"),
                "no-tesseract": Translation.tr("Not installed"),
                "no-language": Translation.tr("Needs a language"),
                "no-pair": Translation.tr("Needs a language"),
                "unreadable": Translation.tr("Not this language"),
                "ai-off": Translation.tr("Off"),
                "no-model": Translation.tr("No model")
            })[row.lack] ?? ""
            chosen: root.chosen === row.modelData.id
            onClicked: {
                if (row.lack.length > 0) {
                    root.opened = root.opened === row.modelData.id ? "" : row.modelData.id;
                    return;
                }
                root.opened = "";
                root.picked(row.modelData.id);
            }

            ClockCardAction {
                visible: row.keyed && row.lack.length === 0
                symbol: root.opened === row.modelData.id ? "expand_less" : "key"
                tip: row.modelData.id === "libre" ? Translation.tr("Change the server or its key") : Translation.tr("Change or remove the key")
                colContent: row.colContent
                onClicked: root.opened = root.opened === row.modelData.id ? "" : row.modelData.id
            }
            ClockCardAction {
                visible: !root.inSettings && row.modelData.id === "tesseract" && ScreenTranslation.hasTesseract
                symbol: "add"
                tip: Translation.tr("Add a language to read")
                colContent: row.colContent
                onClicked: {
                    GlobalStates.screenTranslatorOpen = false;
                    GlobalStates.openSettingsPage("screenTranslator");
                }
            }
            ClockCardAction {
                visible: row.removable
                // Removing asks for a second press; leaving the button takes the question back.
                property bool sure: false
                onHoveredChanged: if (!hovered) sure = false
                danger: sure
                symbol: sure ? "delete_forever" : "delete"
                tip: sure ? Translation.tr("Press again to remove") : Translation.tr("Remove from this computer")
                colContent: row.colContent
                onClicked: {
                    if (sure)
                        ScreenTranslation.remove("manga", "");
                    sure = !sure;
                }
            }

            below: ScreenTranslatorSetup {
                entry: row.modelData
                open: root.opened === row.modelData.id
                colContent: row.colContent
                onReady: {
                    root.opened = "";
                    root.picked(row.modelData.id);
                }
            }
        }
    }
}
