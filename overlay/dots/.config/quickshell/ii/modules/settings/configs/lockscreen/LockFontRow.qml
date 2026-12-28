pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/**
 * One font setting: the chosen family in its own letters, and behind it every family of
 * the system to search through, each in its own, or one from a file.
 */
ColumnLayout {
    id: root

    property string value: ""
    property string automatic: Translation.tr("The style's own")
    signal picked(family: string)

    property bool opened: false
    property string refused: ""

    Layout.fillWidth: true
    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        StyledText {
            Layout.fillWidth: true
            text: root.value === "" ? root.automatic : root.value
            textFormat: Text.PlainText
            font.family: root.value === "" ? Appearance.font.family.main : root.value
            font.pixelSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnLayer2
            elide: Text.ElideRight
        }
        AppRowButton {
            visible: root.value !== ""
            symbol: "restart_alt"
            label: Translation.tr("Reset")
            onClicked: root.picked("")
        }
        AppRowButton {
            symbol: root.opened ? "expand_less" : "font_download"
            label: root.opened ? Translation.tr("Close") : Translation.tr("Choose")
            onClicked: root.opened = !root.opened
        }
    }

    Revealer {
        id: fold
        Layout.fillWidth: true
        vertical: true
        reveal: root.opened

        Loader {
            width: fold.width
            // Asking for every family takes a moment: not before somebody wants to see them.
            active: root.opened || fold.implicitHeight > 0
            sourceComponent: ColumnLayout {
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    MaterialTextField {
                        id: search
                        Layout.fillWidth: true
                        placeholderText: Translation.tr("Search fonts")
                        Component.onCompleted: search.forceActiveFocus()
                    }
                    AppRowButton {
                        symbol: "upload_file"
                        label: Translation.tr("From a file")
                        tooltip: Translation.tr("A .ttf or .otf file; the shell keeps a copy")
                        onClicked: file.open()
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: root.refused !== ""
                    text: Translation.tr("%1 is not a font this can read").arg(root.refused)
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colError
                }
                StyledListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.preferredHeight: 264
                    clip: true
                    spacing: 4
                    animateAppearance: false
                    popin: false
                    cacheBuffer: 0

                    readonly property var families: {
                        const seen = {};
                        const own = Array.from(LockTheme.fontFiles ?? []).map(entry => entry.family);
                        return own.concat(Qt.fontFamilies()).filter(family => {
                            // Icon and dot-prefixed system faces have no digits to show.
                            if (seen[family] || family.startsWith(".") || /symbols|icons|emoji/i.test(family))
                                return false;
                            return seen[family] = true;
                        });
                    }
                    model: ScriptModel {
                        values: list.families.filter(family => family.toLowerCase().includes(search.text.trim().toLowerCase()))
                    }
                    delegate: RippleButton {
                        id: row
                        required property string modelData
                        readonly property bool chosen: root.value === row.modelData
                        readonly property bool own: Array.from(LockTheme.fontFiles ?? []).some(entry => entry.family === row.modelData)
                        width: ListView.view.width
                        implicitHeight: 48
                        buttonRadius: Appearance.rounding.small
                        colBackground: row.chosen ? Appearance.colors.colSecondaryContainer : Appearance.colors.colLayer3
                        colBackgroundHover: row.chosen ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colLayer3Hover
                        colRipple: row.chosen ? Appearance.colors.colSecondaryContainerActive : Appearance.colors.colLayer3Active
                        onClicked: root.picked(row.modelData)

                        contentItem: RowLayout {
                            spacing: 12
                            StyledText {
                                Layout.leftMargin: 8
                                Layout.preferredWidth: 72
                                text: "12:34"
                                font.family: row.modelData
                                font.pixelSize: Appearance.font.pixelSize.huge
                                color: row.chosen ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer3
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: row.modelData
                                textFormat: Text.PlainText
                                color: row.chosen ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer3
                                elide: Text.ElideRight
                            }
                            MaterialSymbol {
                                visible: row.chosen
                                text: "check"
                                iconSize: 20
                                color: Appearance.colors.colOnSecondaryContainer
                            }
                            RippleButton {
                                visible: row.own
                                implicitWidth: 32
                                implicitHeight: 32
                                padding: 0
                                buttonRadius: Appearance.rounding.full
                                onClicked: {
                                    if (row.chosen)
                                        root.picked("");
                                    LockTheme.removeFont(row.modelData);
                                }
                                contentItem: MaterialSymbol {
                                    horizontalAlignment: Text.AlignHCenter
                                    text: "delete"
                                    iconSize: 20
                                    color: Appearance.colors.colOnLayer3
                                }
                                StyledToolTip {
                                    text: Translation.tr("Take this font off the list")
                                }
                            }
                        }
                    }
                    StyledText {
                        anchors.centerIn: parent
                        visible: list.count === 0
                        text: Translation.tr("No fonts found")
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
    }

    LockFilePicker {
        id: file
        patterns: "*.ttf *.otf *.TTF *.OTF"
        onPicked: path => {
            root.refused = "";
            adding.enabled = true;
            LockTheme.addFont(path);
        }
    }
    Connections {
        id: adding
        target: LockTheme
        enabled: false
        function onFontAdded(family: string): void {
            adding.enabled = false;
            root.picked(family);
        }
        function onFontRefused(path: string): void {
            adding.enabled = false;
            root.refused = path.split("/").pop();
        }
    }
}
