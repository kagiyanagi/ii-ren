pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.screenTranslator
import qs.modules.ii.sidebarPolicies.transcribe

/**
 * Screen translator: what reads the screen, what translates it, and what is on this computer
 * for either. The services are the overlay's own lists; the languages are managed only here.
 */
ContentPage {
    id: page
    forceWidth: false

    readonly property var options: Config.options.screenTranslator
    readonly property var offlineLanguages: TranslatorService.languages.filter(entry => ScreenTranslation.argosLanguages.includes(ScreenTranslation.argosCode(entry.code)))

    Component.onCompleted: ScreenTranslation.refresh()

    ContentSection {
        icon: "g_translate"
        title: Translation.tr("Screen translator")

        KeyboardShortcutBox {
            Layout.fillWidth: true
            text: Translation.tr("Translate the screen")
            keys: ["Super", "Shift", "T"]
        }
    }

    ContentSection {
        icon: "document_scanner"
        title: Translation.tr("Read the screen with")

        ScreenTranslatorServices {
            Layout.fillWidth: true
            inSettings: true
            entries: ScreenTranslation.readers
            chosen: ScreenTranslation.reader.id
            onPicked: id => page.options.reader = id
        }
    }

    ContentSection {
        icon: "translate"
        title: Translation.tr("Translate with")

        ScreenTranslatorServices {
            Layout.fillWidth: true
            entries: ScreenTranslation.engines
            chosen: ScreenTranslation.engine.id
            onPicked: id => page.options.engine = id
        }
    }

    // One thing that is on this computer or can be: a language to read, a pair to translate.
    component Stored: SpeechChoiceRow {
        id: stored
        required property string what
        required property string name
        /** What `remove` calls it, where that differs. */
        property string removeName: stored.name
        property bool here: false
        property bool fixed: false
        readonly property bool getting: ScreenTranslation.getting === `${stored.what}:${stored.name}`

        readonly property bool obtainable: !stored.here && ScreenTranslation.getting.length === 0
        pointingHandCursor: stored.obtainable
        rippleEnabled: stored.obtainable
        colBackgroundHover: stored.obtainable ? Appearance.colors.colLayer2Hover : stored.colBackground
        onClicked: if (stored.obtainable) ScreenTranslation.get(stored.what, stored.name)
        symbol: stored.here ? "check_circle" : "download"
        summary: ScreenTranslation.getFailed === `${stored.what}:${stored.name}` ? ScreenTranslation.getError : ""

        ClockCardAction {
            visible: !stored.fixed
            enabled: stored.getting || ScreenTranslation.getting.length === 0
            property bool sure: false
            onHoveredChanged: if (!hovered) sure = false
            danger: sure && stored.here
            symbol: stored.getting ? "close" : stored.here ? (sure ? "delete_forever" : "delete") : "download"
            tip: stored.getting ? Translation.tr("Cancel the download")
                : stored.here && sure ? Translation.tr("Press again to remove")
                : stored.here ? Translation.tr("Remove from this computer") : Translation.tr("Download")
            colContent: stored.colContent
            onClicked: {
                if (stored.getting)
                    ScreenTranslation.cancelGet();
                else if (!stored.here)
                    ScreenTranslation.get(stored.what, stored.name);
                else if (sure)
                    ScreenTranslation.remove(stored.what, stored.removeName);
                else
                    sure = true;
            }
        }
        below: ScreenTranslatorProgress {
            Layout.fillWidth: true
            visible: stored.getting
            colContent: stored.colContent
        }
    }

    ContentSection {
        icon: "abc"
        title: Translation.tr("Languages Tesseract reads")
        visible: ScreenTranslation.hasTesseract

        ColumnLayout {
            Layout.fillWidth: true
            id: reading
            spacing: ClockStyle.gapTiny / 2

            // Those here first; the rest wait behind one row, or the page is all languages.
            property bool all: false
            readonly property var rows: {
                const here = ScreenTranslation.readableHere;
                const rest = ScreenTranslation.readable.filter(entry => !entry.here);
                const coming = rest.filter(entry => ScreenTranslation.getting === `language:${entry.code}`);
                return here.concat(reading.all ? rest : coming);
            }

            Repeater {
                id: readingRows
                model: reading.rows
                Stored {
                    required property var modelData
                    required property int index
                    first: index === 0
                    what: "language"
                    name: modelData.code
                    here: modelData.here
                    fixed: modelData.system
                    title: TranslatorService.displayName(modelData.code)
                    note: modelData.system ? Translation.tr("Installed with the system") : Translation.tr("%1 MB").arg(modelData.size)
                }
            }
            SpeechChoiceRow {
                first: reading.rows.length === 0
                last: true
                symbol: reading.all ? "expand_less" : "add"
                title: reading.all ? Translation.tr("Show only what is here") : Translation.tr("Add a language")
                onClicked: reading.all = !reading.all
            }
        }
    }

    ContentSection {
        icon: "cloud_off"
        title: Translation.tr("Languages Argos translates offline")

        ColumnLayout {
            id: offline
            Layout.fillWidth: true
            spacing: ClockStyle.gapTiny / 2
            property string from: ScreenTranslation.source !== "auto" ? ScreenTranslation.source : "ja"
            property string to: ScreenTranslation.target
            readonly property string wanted: `${offline.from}>${offline.to}`

            component LanguageBox: StyledComboBox {
                id: box
                property string language: ""
                signal chosen(string code)
                Layout.fillWidth: true
                Layout.preferredHeight: ClockStyle.buttonHeight
                textRole: "endonym"
                model: page.offlineLanguages
                currentIndex: page.offlineLanguages.findIndex(entry => entry.code === box.language)
                onActivated: index => box.chosen(page.offlineLanguages[index].code)
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: ClockStyle.gapSmall
                spacing: ClockStyle.gap

                LanguageBox {
                    language: offline.from
                    onChosen: code => offline.from = code
                }
                MaterialSymbol {
                    text: "arrow_forward"
                    iconSize: ClockStyle.iconNormal
                    color: ClockStyle.colOnSurfaceVariant
                }
                LanguageBox {
                    language: offline.to
                    onChosen: code => offline.to = code
                }
            }
            Stored {
                visible: offline.from !== offline.to && !ScreenTranslation.hasPair(offline.from, offline.to)
                first: true
                last: true
                what: "pair"
                name: offline.wanted
                title: Translation.tr("%1 to %2").arg(TranslatorService.displayName(offline.from)).arg(TranslatorService.displayName(offline.to))
                note: Translation.tr("100 to 400 MB")
            }
            Repeater {
                id: pairRows
                model: ScreenTranslation.pairs
                Stored {
                    required property string modelData
                    required property int index
                    readonly property var ends: modelData.split("-")
                    Layout.topMargin: index === 0 ? ClockStyle.gapSmall : 0
                    first: index === 0
                    last: index === pairRows.count - 1
                    what: "pair"
                    name: modelData
                    here: true
                    title: Translation.tr("%1 to %2").arg(TranslatorService.displayName(ScreenTranslation.fromArgos(ends[0]))).arg(TranslatorService.displayName(ScreenTranslation.fromArgos(ends[1])))
                }
            }
        }
    }
}
