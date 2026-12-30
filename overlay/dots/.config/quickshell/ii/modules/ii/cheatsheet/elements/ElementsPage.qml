pragma ComponentBehavior: Bound

import "periodic_table.js" as PTable
import "elements_format.js" as Format
import "elements_theme.js" as ETheme
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * The periodic table a chemistry student can revise from: coloured by family, block or a
 * trend, searched from the toolbar, with every element's own page behind its tile.
 *
 * One element is `current`, whether the pointer or the arrow keys put it there; the preview
 * shows it. One is `selected`, and the detail shows that.
 */
Item {
    id: root

    // Set by the cheat sheet: where Ctrl shortcuts go while the search has the keyboard.
    property Item keyNavTarget: null
    // Read by the cheat sheet: with a page open, a drag does not turn to the next tab.
    readonly property bool horizontalSwipeLocked: root.selected !== null

    readonly property bool dark: Appearance.m3colors.darkmode
    property string modeId: "family"
    readonly property var mode: ETheme.modeById(root.modeId)
    readonly property bool trend: root.mode.key !== null
    readonly property var domain: ETheme.trendDomain(PTable.elements, root.mode)
    readonly property bool logarithmic: root.modeId === "density"

    property string query: ""
    property string picked: "" // the family or block picked in the legend
    property var current: null
    property var previewed: null // the last current one: crossing a gap does not blank it
    property var selected: null
    // True while a mode is being set, for the colours to sweep; a new wallpaper's do not.
    property bool sweeping: false

    implicitWidth: 1100
    implicitHeight: 620

    onCurrentChanged: if (root.current) root.previewed = root.current
    onFocusChanged: focus => {
        if (focus && root.selected === null)
            search.forceActiveFocus();
    }
    // Kept between openings, it comes back as a table; only the colouring stays.
    onVisibleChanged: {
        if (root.visible)
            return;
        detailLoader.item?.reset();
        root.selected = null;
        search.clear();
        root.picked = "";
        root.current = null;
        root.previewed = null;
    }

    // --- looks --------------------------------------------------------------------

    function fillOf(element) {
        if (root.modeId === "family")
            return ETheme.familyColor(element.category, root.dark);
        if (root.modeId === "block")
            return ETheme.blockColor(element.block, root.dark);
        const value = ETheme.trendValue(element, root.mode);
        if (value === null)
            return Appearance.colors.colLayer2;
        return ETheme.trendColor(ETheme.rampStep(value, root.domain.min, root.domain.max, root.logarithmic), root.dark);
    }

    function inkOf(element, fill) {
        if (root.trend && ETheme.trendValue(element, root.mode) === null)
            return Appearance.colors.colOnSurfaceVariant;
        return ColorUtils.mostReadable(fill, ["#FFFFFF", "#000000"]);
    }

    function readingOf(element) {
        const value = ETheme.trendValue(element, root.mode);
        if (value === null)
            return "—";
        return root.mode.negate ? (value < 0 ? "+" : "") + Format.short(-value) : Format.short(value);
    }

    function setMode(id) {
        root.sweeping = true;
        root.picked = "";
        root.modeId = id;
        root.sweeping = false;
    }

    // --- search -------------------------------------------------------------------

    readonly property var hits: {
        const q = root.query.trim().toLowerCase();
        if (q === "")
            return null;
        return PTable.elements.filter(element => element.symbol.toLowerCase() === q
            || element.name.toLowerCase().startsWith(q) || String(element.number) === q);
    }
    // An exact symbol is what was meant: "c" is carbon before it is cadmium.
    readonly property var bestHit: root.hits === null ? null
        : root.hits.find(element => element.symbol.toLowerCase() === root.query.trim().toLowerCase()) ?? root.hits[0] ?? null
    onBestHitChanged: root.current = root.bestHit
    onHitsChanged: if (root.hits === null) root.previewed = null

    function standsOut(element) {
        if (root.hits !== null && root.hits.indexOf(element) < 0)
            return false;
        return root.picked === "" || element[root.modeId === "family" ? "category" : "block"] === root.picked;
    }

    // --- keyboard -----------------------------------------------------------------

    readonly property var elementAt: {
        const cells = {};
        for (const element of PTable.elements)
            cells[`${element.x},${element.y}`] = element;
        return cells;
    }

    // The next element that way, over the gaps in the table.
    function neighbour(from, dx, dy) {
        let x = from.x + dx;
        let y = from.y + dy;
        while (x >= 1 && x <= 18 && y >= 1 && y <= 10) {
            const found = root.elementAt[`${x},${y}`];
            if (found)
                return found;
            x += dx;
            y += dy;
        }
        return from;
    }

    function move(dx, dy) {
        if (root.hits !== null) { // among the matches, in order
            if (root.hits.length > 0)
                root.current = root.hits[(root.hits.indexOf(root.current) + dx + dy + root.hits.length) % root.hits.length];
            return;
        }
        root.current = root.current ? root.neighbour(root.current, dx, dy) : root.previewed ?? PTable.elements[0];
    }

    function step(by) {
        const next = PTable.elements[root.selected.number - 1 + by];
        if (!next)
            return;
        root.selected = next;
        detailLoader.item.show(next);
        root.settleOrigin();
    }

    // Ctrl takes the keyboard from the search, for the tab shortcuts; typing gives it back.
    function resumeSearch(event) {
        if (event.matches(StandardKey.SelectAll)) {
            search.forceActiveFocus();
            search.selectAll();
        } else if (event.matches(StandardKey.Paste)) {
            search.forceActiveFocus();
            search.paste();
        } else if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) {
            return false;
        } else if (event.key === Qt.Key_Backspace) {
            search.forceActiveFocus();
            search.remove(search.cursorPosition - 1, search.cursorPosition);
        } else if (event.text.trim() !== "" && event.text >= " " && event.key !== Qt.Key_Delete) {
            search.forceActiveFocus();
            search.insert(search.cursorPosition, event.text);
        } else {
            return false;
        }
        return true;
    }

    // Asked by the cheat sheet, and by the search field before it takes a key itself.
    function handleKey(event) {
        if (root.selected === null && !search.activeFocus && root.resumeSearch(event))
            return true;
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return false;
        const open = root.selected !== null;
        // While text is being edited, left and right belong to the caret.
        const caret = !open && search.activeFocus && root.query !== "";
        switch (event.key) {
        case Qt.Key_Left:
            if (caret)
                return false;
            open ? root.step(-1) : root.move(-1, 0);
            return true;
        case Qt.Key_Right:
            if (caret)
                return false;
            open ? root.step(1) : root.move(1, 0);
            return true;
        case Qt.Key_Up:
            open ? root.step(-1) : root.move(0, -1);
            return true;
        case Qt.Key_Down:
            open ? root.step(1) : root.move(0, 1);
            return true;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (!open && root.current)
                root.openElement(root.current);
            return true;
        }
        return false;
    }

    function handleEscape() {
        if (root.selected === null)
            return false;
        root.closeElement();
        return true;
    }

    // --- the detail -----------------------------------------------------------------

    function settleOrigin() {
        const element = root.selected;
        const lit = 1.08; // the tile waits lit, at the size ElementCell gives it
        const at = grid.mapToItem(root, grid.cellX(element.x), grid.cellY(element.y));
        const spareX = root.cellWidth * (lit - 1) / 2;
        const spareY = root.cellHeight * (lit - 1) / 2;
        detailLoader.item.place(Qt.rect(at.x - spareX, at.y - spareY, root.cellWidth * lit, root.cellHeight * lit),
            root.fillOf(element), grid.symbolSize * lit);
    }

    function openElement(element) {
        root.current = element;
        root.selected = element; // makes the detail at once if it was not made ahead
        root.settleOrigin();
        root.forceActiveFocus();
        detailLoader.item.present(element);
    }

    function closeElement() {
        const element = root.selected;
        root.settleOrigin();
        root.selected = null;
        root.current = element; // the hero lands on a lit tile, and shows where it came from
        detailLoader.item.dismiss();
        search.forceActiveFocus();
    }

    // --- the table ------------------------------------------------------------------

    readonly property int gap: 4
    readonly property int labelSize: 20
    readonly property int seriesGap: 12
    readonly property real cellWidth: Math.max(24, Math.floor((tableArea.width - root.labelSize - 17 * root.gap) / 18))
    readonly property real cellHeight: Math.max(24, Math.min(root.cellWidth * 1.1,
        Math.floor((tableArea.height - root.labelSize - root.seriesGap - 7 * root.gap) / 9)))

    Item {
        id: tableArea
        anchors {
            fill: parent
            bottomMargin: controls.height + 16
        }
        enabled: root.selected === null
        // The table makes way for the detail and is not drawn under it.
        property QtObject fade: Appearance.animation.elementMoveFast
        opacity: { // set here, or the Behavior starts on the last spec (DESIGN 2.9)
            tableArea.fade = root.selected === null ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
            return root.selected === null ? 1 : 0;
        }
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation {
                duration: tableArea.fade.duration
                easing.type: tableArea.fade.type
                easing.bezierCurve: tableArea.fade.bezierCurve
            }
        }

        Item {
            id: grid
            anchors.centerIn: parent
            width: root.labelSize + 18 * root.cellWidth + 17 * root.gap
            height: grid.cellY(10) + root.cellHeight

            // A tile's size decides its symbol's: the same steps as in ElementCell.
            readonly property int symbolSize: root.cellHeight >= 64 ? Appearance.font.pixelSize.hugeass
                : root.cellHeight >= 40 ? Appearance.font.pixelSize.large : Appearance.font.pixelSize.smallie

            function cellX(x) {
                return root.labelSize + (x - 1) * (root.cellWidth + root.gap);
            }
            // The f block is on rows 9 and 10 in the data: the seventh, then a gap.
            function cellY(y) {
                const row = y > 7 ? y - 2 : y - 1;
                return root.labelSize + row * (root.cellHeight + root.gap) + (y > 7 ? root.seriesGap - root.gap : 0);
            }
            function hit(px, py) {
                const x = Math.floor((px - root.labelSize) / (root.cellWidth + root.gap)) + 1;
                const pitch = root.cellHeight + root.gap;
                const y = py >= grid.cellY(9) ? 9 + Math.floor((py - grid.cellY(9)) / pitch)
                    : 1 + Math.floor((py - root.labelSize) / pitch);
                return root.elementAt[`${x},${y}`] ?? null;
            }

            Repeater { // period numbers
                model: 7
                delegate: Label {
                    required property int index
                    y: grid.cellY(index + 1)
                    width: root.labelSize - root.gap
                    height: root.cellHeight
                    text: index + 1
                }
            }

            Repeater { // what the two rows below are, and where they belong
                model: [
                    { y: 9, range: "57–71", name: Translation.tr("Lanthanides") },
                    { y: 10, range: "89–103", name: Translation.tr("Actinides") }
                ]
                delegate: Item {
                    id: series
                    required property var modelData
                    Label {
                        x: grid.cellX(1)
                        y: grid.cellY(series.modelData.y)
                        width: 2 * root.cellWidth
                        height: root.cellHeight
                        horizontalAlignment: Text.AlignRight
                        visible: root.cellWidth >= 48
                        text: series.modelData.name
                    }
                    Label {
                        x: grid.cellX(3)
                        y: grid.cellY(series.modelData.y - 3)
                        width: root.cellWidth
                        height: root.cellHeight
                        text: series.modelData.range
                    }
                }
            }

            // One item per group: it carries the group's entrance, so eighteen things move
            // when the table comes in, not a hundred and eighteen.
            Repeater {
                id: groups
                model: 18
                delegate: Item {
                    id: group
                    required property int index
                    // By number: a Repeater hands objects out as copies, and nothing equals a copy.
                    readonly property var members: PTable.elements.filter(element => element.x === group.index + 1).map(element => element.number)
                    readonly property int firstRow: group.members.reduce((row, number) => Math.min(row, PTable.elements[number - 1].y), 10)

                    x: grid.cellX(group.index + 1)
                    width: root.cellWidth
                    height: grid.height
                    z: root.current?.x === group.index + 1 ? 1 : 0 // a lit tile grows over its neighbours

                    // Read, not called: the groups are made after the page is complete.
                    readonly property bool arriving: root.arriving
                    onArrivingChanged: {
                        if (!group.arriving) {
                            entrance.start();
                            return;
                        }
                        group.opacity = 0.01; // not 0: drawn unseen, so its letters are ready
                        rise.y = 32;
                    }
                    transform: Translate {
                        id: rise
                    }
                    SequentialAnimation {
                        id: entrance
                        // Six steps of 30 ms across the table (DESIGN 2.8).
                        PauseAnimation { duration: 180 * group.index / 17 * Appearance.animMultiplier }
                        ParallelAnimation {
                            NumberAnimation {
                                target: group
                                property: "opacity"
                                to: 1
                                duration: Appearance.animation.elementMoveFast.duration
                                easing.type: Appearance.animation.elementMoveFast.type
                                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                            }
                            NumberAnimation {
                                target: rise
                                property: "y"
                                to: 0
                                duration: Appearance.animation.elementMove.duration
                                easing.type: Appearance.animation.elementMove.type
                                easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                            }
                        }
                    }

                    Label { // the group's number, on top of its first tile
                        y: grid.cellY(group.firstRow) - root.labelSize
                        width: parent.width
                        height: root.labelSize - root.gap
                        text: group.index + 1
                    }

                    Repeater {
                        model: group.members
                        delegate: ElementCell {
                            id: cell
                            required property int modelData
                            element: PTable.elements[cell.modelData - 1]
                            y: grid.cellY(cell.element.y)
                            width: root.cellWidth
                            height: root.cellHeight
                            fill: root.fillOf(cell.element)
                            ink: root.inkOf(cell.element, cell.fill)
                            caption: root.trend ? root.readingOf(cell.element) : cell.element.name
                            lit: root.current?.number === cell.modelData
                            pressed: cell.lit && pointer.pressed
                            dimmed: !root.standsOut(cell.element)
                            sweepDelay: root.sweeping ? 180 * group.index / 17 * Appearance.animMultiplier : 0
                        }
                    }
                }
            }

            MouseArea {
                id: pointer
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: pointer.over ? Qt.PointingHandCursor : Qt.ArrowCursor
                property var over: null
                property point last: Qt.point(-1, -1)
                // Only a pointer that moves takes over. One at rest is reported again when the
                // table comes back, and must not take the light from the element just closed.
                onPositionChanged: event => {
                    const moved = event.x !== pointer.last.x || event.y !== pointer.last.y;
                    pointer.last = Qt.point(event.x, event.y);
                    const element = grid.hit(event.x, event.y);
                    if (element === pointer.over && root.current === element)
                        return;
                    pointer.over = element;
                    if (moved)
                        root.current = element;
                }
                onPressed: event => {
                    pointer.over = grid.hit(event.x, event.y);
                    root.current = pointer.over;
                }
                onExited: {
                    pointer.over = null;
                    if (root.selected === null)
                        root.current = null;
                }
                onClicked: if (pointer.over) root.openElement(pointer.over)
            }

            // The space above groups 3 to 12, clear of their numbers.
            RowLayout {
                id: notch
                x: grid.cellX(3) + root.cellWidth * 0.12
                y: root.labelSize
                width: grid.cellX(12) + root.cellWidth * 0.88 - x
                height: grid.cellY(4) - root.labelSize - 12 - y
                spacing: 12
                visible: height >= 64

                ElementPreview {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    element: root.previewed
                    nothingFound: root.hits !== null && root.hits.length === 0
                    accent: root.previewed ? root.fillOf(root.previewed) : Appearance.colors.colLayer2
                    ink: root.previewed ? root.inkOf(root.previewed, accent) : Appearance.colors.colOnLayer2
                    readingLabel: root.trend ? Translation.tr(root.mode.name) : ""
                    reading: root.trend && root.previewed ? `${root.readingOf(root.previewed)} ${root.mode.unit}` : ""
                }
                ElementLegend {
                    // The same width in every mode, so nothing beside it moves.
                    Layout.preferredWidth: notch.width * 0.4
                    Layout.fillHeight: true
                    mode: root.mode
                    domain: root.domain
                    dark: root.dark
                    logarithmic: root.logarithmic
                    picked: root.picked
                    position: {
                        const value = root.previewed ? ETheme.trendValue(root.previewed, root.mode) : null;
                        return value === null ? -1 : ETheme.rampPosition(value, root.domain.min, root.domain.max, root.logarithmic);
                    }
                    onPick: key => root.picked = key
                }
            }
        }
    }

    component Label: StyledText {
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }

    // --- the detail, made at rest so that a click only shows it ------------------------

    Loader {
        id: detailLoader
        property bool ahead: false
        anchors {
            fill: parent
            bottomMargin: controls.height + 16
        }
        active: root.selected !== null || detailLoader.ahead
        asynchronous: root.selected === null
        sourceComponent: ElementDetail {
            dark: root.dark
        }
    }
    Timer {
        interval: 600
        running: root.visible && !detailLoader.ahead
        onTriggered: detailLoader.ahead = true
    }

    // --- the toolbars: one place, search and colours for the table, steps for the detail ---

    Item {
        id: controls
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: Appearance.sizes.toolbarHeight

        SwapRow {
            shown: root.selected === null

            Toolbar {
                enableShadow: false
                colBackground: Appearance.colors.colSecondaryContainer
                ToolbarTextField {
                    id: search
                    implicitWidth: 224
                    keyNavTarget: root.keyNavTarget
                    placeholderText: Translation.tr("Symbol, name or number")
                    onTextChanged: root.query = text
                    Keys.onPressed: event => event.accepted = event.accepted || root.handleKey(event)
                }
                IconToolbarButton {
                    text: "close"
                    enabled: root.query !== "" || root.picked !== ""
                    onClicked: {
                        search.clear();
                        root.picked = "";
                        search.forceActiveFocus();
                    }
                    StyledToolTip {
                        text: Translation.tr("Clear the search")
                    }
                }
            }
            Toolbar {
                enableShadow: false
                ToolbarTabBar {
                    tabButtonList: ETheme.modes.map(mode => ({ icon: mode.icon, name: Translation.tr(mode.name) }))
                    showShortcutNumbers: false
                    collapseInactiveLabels: root.width < 1480
                    requestOnly: true
                    currentIndex: ETheme.modes.findIndex(mode => mode.id === root.modeId)
                    onIndexSelected: index => root.setMode(ETheme.modes[index].id)
                }
            }
        }

        SwapRow {
            id: steps
            shown: root.selected !== null
            // Latched, so the names stay while the row leaves.
            property int number: 1
            Connections {
                target: root
                function onSelectedChanged() {
                    if (root.selected)
                        steps.number = root.selected.number;
                }
            }

            Toolbar {
                enableShadow: false
                StepButton {
                    by: -1
                }
                RippleButton {
                    Layout.fillHeight: true
                    implicitWidth: 144
                    buttonRadius: Appearance.rounding.full
                    colBackground: Appearance.colors.colSecondaryContainer
                    colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                    colRipple: Appearance.colors.colSecondaryContainerActive
                    onClicked: root.closeElement()
                    contentItem: Item {
                        Row {
                            anchors.centerIn: parent
                            spacing: 8
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                iconSize: Appearance.font.pixelSize.huge
                                color: Appearance.colors.colOnSecondaryContainer
                                text: "apps"
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                color: Appearance.colors.colOnSecondaryContainer
                                text: Translation.tr("Table")
                            }
                        }
                    }
                    StyledToolTip {
                        text: Translation.tr("Back to the table") + " (Esc)"
                    }
                }
                StepButton {
                    by: 1
                }
            }
        }
    }

    // Two rows trade places: one leaves downwards as the other comes up.
    component SwapRow: Row {
        id: row
        required property bool shown
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8
        enabled: row.shown
        opacity: row.shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        transform: Translate {
            y: row.shown ? 0 : 24
            Behavior on y {
                animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
            }
        }
    }

    // One width whatever the name, so pressing on through the table never misses it.
    component StepButton: RippleButton {
        id: stepButton
        required property int by
        readonly property var target: PTable.elements[steps.number - 1 + stepButton.by] ?? null
        Layout.fillHeight: true
        implicitWidth: 176
        buttonRadius: Appearance.rounding.full
        enabled: stepButton.target !== null
        onClicked: root.step(stepButton.by)
        contentItem: RowLayout {
            layoutDirection: stepButton.by < 0 ? Qt.LeftToRight : Qt.RightToLeft
            spacing: 8
            MaterialSymbol {
                Layout.leftMargin: stepButton.by < 0 ? 8 : 0
                Layout.rightMargin: stepButton.by < 0 ? 0 : 8
                iconSize: Appearance.font.pixelSize.huge
                color: Appearance.colors.colOnSurfaceVariant
                text: stepButton.by < 0 ? "chevron_left" : "chevron_right"
            }
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                horizontalAlignment: stepButton.by < 0 ? Text.AlignLeft : Text.AlignRight
                elide: Text.ElideRight
                color: Appearance.colors.colOnSurfaceVariant
                text: stepButton.target?.name ?? ""
            }
        }
    }

    // --- the entrance -----------------------------------------------------------------

    // Only for a tab switched to. The first page opens with the sheet, one motion already;
    // `swipeView` is the cheat sheet's, and not there in the tablet's window. (`visible` does
    // not tell: the sheet builds a page just before it shows it.)
    property bool arriving: false
    Component.onCompleted: {
        try {
            root.arriving = swipeView.hadRevealedPage && !Appearance.reducedMotion;
        } catch (e) {}
    }

    // Building the page and drawing it once takes longer than the whole entrance, which
    // would run out unseen: it starts from the first picture instead.
    FrameAnimation {
        id: firstPicture
        running: root.arriving
        onTriggered: if (firstPicture.currentFrame >= 2) root.arriving = false
    }
}
