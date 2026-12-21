pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

/**
 * Makes or edits one of the user's own tiles: the face (an icon beside the name),
 * an icon picker, and the commands. The status line says what a tap will do, which
 * the off command decides. Fixed height, as the other sidebar dialogs: the icon grid
 * takes what the fields leave.
 */
WindowDialog {
    id: root
    backgroundWidth: 380
    backgroundHeight: 600

    property string toggleId: ""
    readonly property bool isEditing: root.toggleId.length > 0
    property string icon: "terminal"
    // Shown first while editing, so a pick from the shelf never moves the grid.
    property string initialIcon: ""
    property bool confirmingDelete: false
    readonly property bool switches: stopField.text.trim().length > 0
    readonly property bool canSave: nameField.text.trim().length > 0 && startField.text.trim().length > 0

    // What a command tile is usually for, before anything is searched.
    readonly property list<string> shelf: ["terminal", "code", "deployed_code", "rocket_launch", "power_settings_new", "restart_alt", "play_arrow", "sync", "backup", "cloud", "dns", "storage", "database", "lan", "vpn_key", "shield", "lock", "key", "bolt", "speed", "memory", "build", "bug_report", "science", "coffee", "dark_mode", "light_mode", "bedtime", "timer", "notifications", "visibility", "headphones", "music_note", "mic", "videocam", "screen_share", "cast", "monitor", "keyboard", "wallpaper", "print", "sports_esports", "tune", "home", "public", "favorite", "star"]

    // p3's symbol catalogue (names and tags), read on the first search only.
    property var catalogue: []
    property bool wantCatalogue: false
    FileView {
        id: catalogueFile
        path: root.wantCatalogue ? `${Directories.assetsPath}/data/material_symbols.json` : ""
        onLoaded: {
            try {
                const data = JSON.parse(catalogueFile.text());
                // Tags joined once, so a keystroke tests one string per symbol, not thirty.
                root.catalogue = (Array.isArray(data) ? data : []).map(symbol => ({
                    n: symbol.n,
                    t: "\n" + (symbol.t ?? []).join("\n").toLowerCase()
                }));
            } catch (e) {
                console.warn(`[CustomToggleDialog] could not parse the symbol catalogue: ${e}`);
            }
        }
    }

    // The catalogue holds names newer than the font Qt picks, which draw as their
    // literal text; a ligature is one glyph, about an em wide.
    FontMetrics {
        id: glyphMetrics
        font.family: Appearance.font.family.iconMaterial
        font.pixelSize: Appearance.font.pixelSize.hugeass
    }
    // Remembered: shaping a name is the dearest part of a keystroke.
    readonly property var glyphCache: ({})
    function drawable(name: string): bool {
        if (root.glyphCache[name] === undefined)
            root.glyphCache[name] = glyphMetrics.advanceWidth(name) < glyphMetrics.font.pixelSize * 1.5;
        return root.glyphCache[name];
    }

    readonly property string query: searchField.text.trim().toLowerCase()
    // Names that start with the query first ("lock" leads with lock, not clock), then
    // names holding it, then tags.
    readonly property list<string> shownIcons: {
        if (root.query.length === 0) {
            const lead = root.initialIcon && !root.shelf.includes(root.initialIcon) ? [root.initialIcon] : [];
            return lead.concat(root.shelf).filter(name => root.drawable(name));
        }
        const name = root.query.replace(/[\s-]+/g, "_");
        if (root.catalogue.length === 0)
            return root.shelf.filter(n => n.includes(name));
        const starts = [], contains = [], tagged = [];
        for (const symbol of root.catalogue) {
            if (starts.length + contains.length + tagged.length >= 240)
                break;
            const bucket = symbol.n.startsWith(name) ? starts
                : symbol.n.includes(name) ? contains
                : symbol.t.includes("\n" + root.query) ? tagged
                : null;
            // Measured only once it matches: shaping every name costs a keystroke.
            if (bucket && root.drawable(symbol.n))
                bucket.push(symbol.n);
        }
        return starts.concat(contains, tagged);
    }

    function load(): void {
        const data = root.isEditing ? CustomToggles.get(root.toggleId) : null;
        nameField.text = data?.name ?? "";
        root.icon = data?.icon || "terminal";
        root.initialIcon = root.icon;
        startField.text = data?.commandStart ?? "";
        stopField.text = data?.commandStop ?? "";
        // Long commands read from their start.
        startField.cursorPosition = 0;
        stopField.cursorPosition = 0;
        searchField.text = "";
        root.confirmingDelete = false;
        iconGrid.positionViewAtBeginning();
        nameField.forceActiveFocus();
    }

    onShowChanged: {
        if (root.show)
            root.load();
    }

    function save(): void {
        if (!root.canSave)
            return;
        if (root.isEditing)
            CustomToggles.update(root.toggleId, nameField.text, root.icon, startField.text, stopField.text);
        else
            CustomToggles.add(nameField.text, root.icon, startField.text, stopField.text);
        root.dismiss();
    }

    // No undo, so it takes a second press.
    function deleteToggle(): void {
        if (!root.confirmingDelete) {
            root.confirmingDelete = true;
            return;
        }
        CustomToggles.remove(root.toggleId);
        root.dismiss();
    }

    function pickFirst(): void {
        if (root.shownIcons.length > 0)
            root.icon = root.shownIcons[0];
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        spacing: 8

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            StyledText {
                Layout.fillWidth: true
                text: root.isEditing ? Translation.tr("Edit custom toggle") : Translation.tr("New custom toggle")
                font.pixelSize: Appearance.font.pixelSize.larger
                font.weight: Font.Bold
                color: Appearance.colors.colOnLayer1
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.confirmingDelete ? Appearance.colors.colError : Appearance.colors.colSubtext
                elide: Text.ElideRight
                text: root.confirmingDelete ? Translation.tr("Press delete again to remove this tile")
                    : root.switches ? Translation.tr("A tap switches it on and off")
                    : Translation.tr("A tap runs the command")
            }
        }

        RippleButton {
            id: deleteButton
            visible: root.isEditing
            implicitWidth: 40
            implicitHeight: 40
            buttonRadius: Appearance.rounding.full
            toggled: root.confirmingDelete
            colBackground: ColorUtils.transparentize(Appearance.colors.colLayer3)
            colBackgroundHover: Appearance.colors.colLayer3Hover
            colRipple: Appearance.colors.colLayer3Active
            colBackgroundToggled: Appearance.colors.colErrorContainer
            colBackgroundToggledHover: Appearance.colors.colErrorContainerHover
            colRippleToggled: Appearance.colors.colErrorContainerActive
            colStateLayer: root.confirmingDelete ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnLayer3
            onClicked: root.deleteToggle()
            contentItem: MaterialSymbol {
                horizontalAlignment: Text.AlignHCenter
                text: "delete"
                iconSize: Appearance.font.pixelSize.larger
                fill: root.confirmingDelete ? 1 : 0
                color: root.confirmingDelete ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnSurfaceVariant
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
            StyledToolTip {
                text: Translation.tr("Delete")
            }
        }
    }

    // The tile's face: the chosen icon beside the name it will show.
    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        // As tall as the field's outline, which starts below its floating label.
        Rectangle {
            Layout.alignment: Qt.AlignBottom
            implicitWidth: nameField.height - nameField.topInset
            implicitHeight: implicitWidth
            radius: Appearance.rounding.full
            color: Appearance.colors.colSecondaryContainer

            MaterialSymbol {
                anchors.centerIn: parent
                text: root.icon
                iconSize: Appearance.font.pixelSize.hugeass
                fill: 1
                color: Appearance.colors.colOnSecondaryContainer
            }
        }

        MaterialTextField {
            id: nameField
            Layout.fillWidth: true
            placeholderText: Translation.tr("Name")
            wrapMode: TextInput.NoWrap
            KeyNavigation.tab: searchField
            onAccepted: root.save()
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 8

        MaterialTextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: Translation.tr("Search icons")
            wrapMode: TextInput.NoWrap
            KeyNavigation.tab: iconGrid
            onTextChanged: {
                if (text.length > 0)
                    root.wantCatalogue = true;
            }
            // Enter takes the best match; Down walks into the grid.
            onAccepted: root.pickFirst()
            Keys.onDownPressed: {
                iconGrid.currentIndex = Math.max(0, root.shownIcons.indexOf(root.icon));
                iconGrid.forceActiveFocus();
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Appearance.rounding.large
            color: Appearance.colors.colSurfaceContainerHighest

            GridView {
                id: iconGrid
                anchors.fill: parent
                anchors.margins: 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.shownIcons
                // M3's 40dp icon button, as many to a row as fit.
                readonly property int columns: Math.max(1, Math.floor(width / 40))
                cellWidth: Math.floor(width / columns)
                cellHeight: cellWidth
                KeyNavigation.tab: startField
                Keys.onReturnPressed: root.icon = root.shownIcons[currentIndex]
                Keys.onSpacePressed: root.icon = root.shownIcons[currentIndex]
                Keys.onUpPressed: event => {
                    if (currentIndex < columns)
                        searchField.forceActiveFocus();
                    else
                        event.accepted = false;
                }

                delegate: Item {
                    id: cell
                    required property string modelData
                    required property int index
                    readonly property bool selected: cell.modelData === root.icon
                    readonly property bool focused: iconGrid.activeFocus && iconGrid.currentIndex === cell.index
                    width: iconGrid.cellWidth
                    height: iconGrid.cellHeight

                    // Selection is three cues: the tonal fill, the squarer shape, the filled glyph.
                    RippleButton {
                        anchors.centerIn: parent
                        implicitWidth: 40
                        implicitHeight: 40
                        focusPolicy: Qt.NoFocus
                        toggled: cell.selected
                        buttonRadius: cell.selected ? Appearance.rounding.small : Appearance.rounding.full
                        colBackground: cell.focused ? Appearance.colors.colSurfaceContainerHighestActive
                            : ColorUtils.transparentize(Appearance.colors.colSurfaceContainerHighest)
                        colBackgroundHover: Appearance.colors.colSurfaceContainerHighestHover
                        colRipple: Appearance.colors.colSurfaceContainerHighestActive
                        colBackgroundToggled: Appearance.colors.colSecondaryContainer
                        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                        colRippleToggled: Appearance.colors.colSecondaryContainerActive
                        colStateLayer: cell.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
                        onClicked: {
                            root.icon = cell.modelData;
                            iconGrid.currentIndex = cell.index;
                        }
                        contentItem: MaterialSymbol {
                            horizontalAlignment: Text.AlignHCenter
                            text: cell.modelData
                            iconSize: Appearance.font.pixelSize.hugeass
                            fill: cell.selected ? 1 : 0
                            color: cell.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant
                        }
                        StyledToolTip {
                            text: cell.modelData
                        }
                    }
                }

                StyledText {
                    anchors.centerIn: parent
                    width: parent.width
                    visible: iconGrid.count === 0
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: Translation.tr("No icons match \"%1\"").arg(searchField.text.trim())
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }

                TouchpadScrollHandler {
                    flickable: iconGrid
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        MaterialTextField {
            id: startField
            Layout.fillWidth: true
            font.family: Appearance.font.family.monospace
            placeholderText: Translation.tr("Command to run")
            // One line, scrolled: a long command must not shrink the grid above.
            wrapMode: TextInput.NoWrap
            KeyNavigation.tab: stopField
            onAccepted: root.save()
        }

        MaterialTextField {
            id: stopField
            Layout.fillWidth: true
            font.family: Appearance.font.family.monospace
            placeholderText: Translation.tr("Command to turn off (optional)")
            wrapMode: TextInput.NoWrap
            KeyNavigation.tab: nameField
            onAccepted: root.save()
        }
    }

    WindowDialogButtonRow {
        Item {
            Layout.fillWidth: true
        }

        DialogButton {
            buttonText: Translation.tr("Cancel")
            onClicked: root.dismiss()
        }

        DialogButton {
            buttonText: root.isEditing ? Translation.tr("Save") : Translation.tr("Add")
            enabled: root.canSave
            colBackground: Appearance.colors.colPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
            colRipple: Appearance.colors.colPrimaryActive
            colStateLayer: Appearance.colors.colOnPrimary
            colEnabled: Appearance.colors.colOnPrimary
            colDisabled: Appearance.colors.colOnPrimary
            onClicked: root.save()
        }
    }
}
