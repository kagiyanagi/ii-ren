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
 * Everything about one element. The hero *is* the tile that was pressed: it leaves the table,
 * grows into its place and lays itself out as the tile did, number and mass in the corners.
 * The rest follows in the order a student revises: configuration, the trends that come from
 * it, the single numbers, the oxidation states.
 *
 * The page keeps this built and calls present(), show() and dismiss().
 */
Item {
    id: root
    required property bool dark

    property var shown: null
    property bool open: false
    // The tile's place and look, in this item's coordinates.
    property rect origin: Qt.rect(0, 0, 0, 0)
    property color originColor: "transparent"
    property int originSymbolSize: Appearance.font.pixelSize.hugeass

    // Always the family's colour. The tile may be coloured by a trend; the hero turns from
    // one to the other on its way.
    property color accent: ETheme.familyColor(root.shown?.category ?? "", root.dark)
    readonly property color ink: ColorUtils.mostReadable(ETheme.familyColor(root.shown?.category ?? "", root.dark), ["#FFFFFF", "#000000"])
    Behavior on accent {
        enabled: root.morph === 1
        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
    }

    property real morph: 0        // the hero, tile to card
    property real heroFade: 0     // what the hero says beside the symbol
    property real cardsFade: 0    // the cards leaving; each comes in by itself
    property real progress: 1     // the pictures in the cards growing to their values

    visible: root.open || root.morph > 0
    enabled: root.open

    function place(origin, color, symbolSize) {
        root.origin = origin;
        root.originColor = color;
        root.originSymbolSize = symbolSize;
    }

    function present(element) {
        const fresh = root.morph === 0;
        leaving.stop();
        root.shown = element;
        root.open = true;
        root.cardsFade = 1;
        page.contentY = 0;
        if (Appearance.reducedMotion) {
            root.morph = root.heroFade = root.progress = 1;
            return;
        }
        // Called back while it was leaving, it turns round with its cards in place.
        if (fresh)
            cards.restart();
        entering.restart();
    }

    function show(element) {
        root.shown = element;
        if (Appearance.reducedMotion)
            return;
        swap.restart();
    }

    function dismiss() {
        root.open = false;
        entering.stop();
        cards.stop();
        swap.stop();
        symbolPop.scale = 1;
        leaving.restart();
    }

    function reset() {
        leaving.stop();
        entering.stop();
        cards.stop();
        root.open = false;
        root.morph = root.heroFade = root.cardsFade = 0;
    }

    ParallelAnimation {
        id: entering
        NumberAnimation {
            target: root
            property: "morph"
            to: 1
            duration: Appearance.animation.elementMove.duration
            easing.type: Easing.BezierSpline
            // It begins and ends on screen: a decelerating curve is halfway in one frame,
            // and nobody sees the tile leave its place.
            easing.bezierCurve: Appearance.animationCurves.emphasized
        }
        SequentialAnimation {
            PauseAnimation {
                duration: Appearance.animation.elementMove.duration / 4
            }
            NumberAnimation {
                target: root
                property: "heroFade"
                to: 1
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveEffects
            }
        }
    }

    ParallelAnimation {
        id: leaving
        NumberAnimation {
            target: root
            property: "morph"
            to: 0
            duration: Math.round(Appearance.animation.elementMove.duration / 2)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasized
        }
        NumberAnimation {
            target: root
            properties: "heroFade,cardsFade"
            to: 0
            duration: Appearance.animation.elementMoveExit.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
        }
    }

    ParallelAnimation {
        id: cards
        CardEnter { card: aboutTile; slot: 2 }
        CardEnter { card: configTile; slot: 1 }
        CardEnter { card: ionisationTile; slot: 2 }
        CardEnter { card: radiiTile; slot: 3 }
        CardEnter { card: electronegativityTile; slot: 3 }
        CardEnter { card: electronGainTile; slot: 4 }
        CardEnter { card: meltingTile; slot: 5 }
        CardEnter { card: boilingTile; slot: 6 }
        CardEnter { card: densityTile; slot: 4 }
        CardEnter { card: heatTile; slot: 5 }
        CardEnter { card: oxidationTile; slot: 6 }
        SequentialAnimation {
            PropertyAction { target: root; property: "progress"; value: 0 }
            PauseAnimation { duration: Appearance.animation.elementMoveExit.duration + 60 * Appearance.animMultiplier }
            Grow {}
        }
    }

    // One element to the next: the symbol pops, the electrons fan out again, and the bars
    // slide to their new values by themselves.
    ParallelAnimation {
        id: swap
        NumberAnimation {
            target: symbolPop
            property: "scale"
            from: 0.8
            to: 1
            duration: Appearance.animation.elementMoveSmall.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
        }
        Grow { target: shells; property: "progress"; from: 0 }
    }

    component Grow: NumberAnimation {
        target: root
        property: "progress"
        to: 1
        duration: Appearance.animation.elementMove.duration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
    }

    // One card's way in: once the table is gone, 30 ms after its neighbour, six steps at
    // most (DESIGN 2.8).
    component CardEnter: SequentialAnimation {
        id: enter
        required property Tile card
        required property int slot
        PropertyAction { target: enter.card; property: "opacity"; value: 0 }
        PropertyAction { target: enter.card.shift; property: "y"; value: 24 }
        PauseAnimation { duration: Appearance.animation.elementMoveExit.duration + 30 * enter.slot * Appearance.animMultiplier }
        ParallelAnimation {
            NumberAnimation {
                target: enter.card
                property: "opacity"
                to: 1
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveEffects
            }
            NumberAnimation {
                target: enter.card.shift
                property: "y"
                to: 0
                duration: Appearance.animation.elementMove.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
            }
        }
    }

    // The bars are drawn against the whole table, so two elements can be compared by eye.
    readonly property var radiusKeys: ["radiusEmpirical", "radiusCovalent", "radiusMetallic", "radiusVdw"]
    readonly property real radiusMax: PTable.elements.reduce((max, element) =>
        Math.max(max, ...root.radiusKeys.map(key => element[key] ?? 0)), 0)
    readonly property real electronegativityMax: PTable.elements.reduce((max, element) =>
        Math.max(max, element.electronegativity ?? 0), 0)

    // "119 (+1)": the radius, and the ion it was measured on. A "*" is a footnote of the source's.
    readonly property var ionic: {
        const match = /^([\d.]+)\s*\(([^*)]+)\*?\)$/.exec(root.shown?.ionRadius ?? "");
        return match ? { value: Number(match[1]), charge: match[2] } : null;
    }
    readonly property bool anyRadius: root.ionic !== null
        || root.radiusKeys.some(key => Format.present(root.shown?.[key]))

    function discovery(element) {
        if (!element)
            return "";
        const by = Format.present(element.discoveredBy) && element.discoveredBy !== "Ancient" ? element.discoveredBy : "";
        if (element.year === "Ancient")
            return by ? Translation.tr("Known since antiquity (%1)").arg(by) : Translation.tr("Known since antiquity");
        return by ? Translation.tr("Discovered in %1 by %2").arg(element.year).arg(by)
            : Translation.tr("Discovered in %1").arg(element.year);
    }

    // Everything fits at 1080p; on a smaller screen the page scrolls as one.
    StyledFlickable {
        id: page
        anchors.fill: parent
        contentWidth: width
        contentHeight: Math.max(height, layout.implicitHeight)
        interactive: contentHeight > height
        clip: interactive

        RowLayout {
            id: layout
            width: page.width
            height: page.contentHeight
            spacing: 12

            ColumnLayout {
                z: 1 // the hero crosses the cards on its way from the tile
                Layout.fillWidth: false
                Layout.preferredWidth: Math.round(Math.max(264, Math.min(380, page.width * 0.22)))
                Layout.fillHeight: true
                spacing: 12

                Item {
                    id: heroPlace
                    z: 1
                    Layout.fillWidth: true
                    implicitHeight: heroBody.implicitHeight + 40

                    Rectangle {
                        id: hero
                        readonly property point from: {
                            void root.origin; // mapToItem announces nothing by itself
                            void heroPlace.width;
                            return root.mapToItem(heroPlace, root.origin.x, root.origin.y);
                        }
                        function between(a, b) {
                            return a + (b - a) * root.morph;
                        }
                        x: hero.between(hero.from.x, 0)
                        y: hero.between(hero.from.y, 0)
                        width: hero.between(root.origin.width, heroPlace.width)
                        height: hero.between(root.origin.height, heroPlace.height)
                        radius: hero.between(Appearance.rounding.verysmall, Appearance.rounding.large)
                        color: root.morph === 1 ? root.accent : ColorUtils.mix(root.accent, root.originColor, root.morph)
                        clip: root.morph < 1

                        MaterialShape {
                            id: badge
                            anchors.centerIn: symbolPop
                            implicitSize: Math.min(196, heroPlace.width - 64)
                            shapeString: ETheme.familyShapes[root.shown?.category] ?? "Circle"
                            color: ColorUtils.mix(root.accent, root.ink, 0.86)
                            opacity: root.heroFade
                            scale: 0.5 + 0.5 * root.morph
                        }

                        Item { // the symbol: the one thing that travels with the tile
                            id: symbolPop
                            x: hero.width / 2
                            y: hero.between(root.origin.height / 2, 60 + badge.implicitSize / 2)
                            StyledText {
                                anchors.centerIn: parent
                                font.family: Appearance.font.family.title
                                // Five title sizes: two letters are the page's hero figure.
                                font.pixelSize: Appearance.font.pixelSize.hugeass * 4
                                font.variableAxes: Appearance.font.variableAxes.titleRounded
                                scale: hero.between(root.originSymbolSize / font.pixelSize, 1)
                                color: root.ink
                                text: root.shown?.symbol ?? ""
                            }
                        }

                        ColumnLayout {
                            id: heroBody
                            x: (hero.width - width) / 2
                            y: 20
                            width: heroPlace.width - 40
                            opacity: root.heroFade
                            visible: opacity > 0
                            spacing: 0

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                HeroText {
                                    Layout.fillWidth: true
                                    font.family: Appearance.font.family.numbers
                                    font.pixelSize: Appearance.font.pixelSize.huge
                                    font.variableAxes: Appearance.font.variableAxes.title
                                    text: root.shown?.number ?? ""
                                }
                                HeroText {
                                    font.family: Appearance.font.family.numbers
                                    font.pixelSize: Appearance.font.pixelSize.normal
                                    text: `${root.shown?.mass ?? "—"} u`
                                }
                            }
                            Item { // the badge and the symbol stand here
                                Layout.preferredHeight: badge.implicitSize + 24
                            }
                            HeroText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                font.family: Appearance.font.family.title
                                font.pixelSize: Appearance.font.pixelSize.hugeass
                                font.variableAxes: Appearance.font.variableAxes.title
                                text: root.shown?.name ?? ""
                            }
                            HeroText {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                horizontalAlignment: Text.AlignHCenter
                                font.pixelSize: Appearance.font.pixelSize.small
                                text: Translation.tr(Format.capitalised(root.shown?.category))
                            }
                            GridLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 20
                                columns: 3
                                rowSpacing: 12
                                columnSpacing: 12
                                uniformCellWidths: true

                                HeroFact { label: Translation.tr("Group"); value: Format.number(root.shown?.group) }
                                HeroFact { label: Translation.tr("Period"); value: Format.number(root.shown?.period) }
                                HeroFact { label: Translation.tr("Block"); value: root.shown?.block ?? "—" }
                                HeroFact { label: Translation.tr("At 25 °C"); value: root.shown?.phase ?? "—" }
                                HeroFact { Layout.columnSpan: 2; label: Translation.tr("Bonding"); value: Format.capitalised(root.shown?.bonding) || "—" }
                            }
                        }
                    }
                }

                ColumnLayout { // fades with the other cards; the card's own opacity is its entrance
                    opacity: root.cardsFade
                    Tile {
                        id: aboutTile
                        icon: "info"
                        title: Translation.tr("About")

                        StyledFlickable { // it takes what the hero leaves and scrolls its own text
                            id: aboutFlick
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            implicitHeight: Math.min(aboutText.implicitHeight, 96)
                            interactive: contentHeight > height
                            contentWidth: width
                            contentHeight: aboutText.implicitHeight
                            clip: true

                            ColumnLayout {
                                id: aboutText
                                width: aboutFlick.width
                                spacing: 8

                                StyledText {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.variableAxes: Appearance.font.variableAxes.title
                                    color: Appearance.colors.colOnLayer1
                                    text: Format.capitalised(root.shown?.appearance)
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    color: Appearance.colors.colOnLayer1
                                    text: root.shown?.summary ?? ""
                                }
                                Note {
                                    wrapMode: Text.WordWrap
                                    text: root.discovery(root.shown)
                                }
                            }
                        }
                    }
                }
            }

            GridLayout {
                id: grid
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 0 // what the hero leaves, not what the longest line wants
                // Too narrow for four temperatures side by side, the small cards pair up.
                columns: width >= 200 * 4 + columnSpacing * 3 ? 4 : 2
                rowSpacing: 12
                columnSpacing: 12
                uniformCellWidths: true
                opacity: root.cardsFade

                Tile {
                    id: configTile
                    Layout.columnSpan: grid.columns
                    icon: "orbit"
                    title: Translation.tr("Electronic configuration")
                        + (Format.isPredicted(root.shown) ? ` · ${Translation.tr("Predicted")}` : "")

                    ElementShells { // beside the heading too, as tall as the card
                        id: shells
                        parent: configTile
                        anchors {
                            right: parent.right
                            rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        size: 144
                        shells: root.shown?.shells ?? []
                        accent: root.accent
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        implicitHeight: configText.implicitHeight

                        ColumnLayout {
                            id: configText
                            anchors {
                                left: parent.left
                                right: parent.right
                                rightMargin: shells.size + 24
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: 4

                            Value {
                                text: Format.configuration(root.shown)
                            }
                            StyledText {
                                Layout.fillWidth: true
                                // A light element has no core to abbreviate.
                                visible: text !== Format.configuration(root.shown)
                                wrapMode: Text.WordWrap
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnSurfaceVariant
                                text: Format.superscript(root.shown?.config)
                            }
                            Flow { // electrons per shell, by the shell's letter
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                spacing: 8
                                Repeater {
                                    model: root.shown?.shells ?? []
                                    delegate: Rectangle {
                                        id: shellCount
                                        required property int index
                                        required property int modelData
                                        implicitWidth: shellRow.implicitWidth + 24
                                        implicitHeight: 28
                                        radius: Appearance.rounding.full
                                        color: Appearance.colors.colLayer2
                                        Row {
                                            id: shellRow
                                            anchors.centerIn: parent
                                            spacing: 6
                                            StyledText {
                                                font.pixelSize: Appearance.font.pixelSize.smallie
                                                color: Appearance.colors.colOnSurfaceVariant
                                                text: "KLMNOPQ".charAt(shellCount.index)
                                            }
                                            StyledText {
                                                font.family: Appearance.font.family.numbers
                                                font.pixelSize: Appearance.font.pixelSize.smallie
                                                font.variableAxes: Appearance.font.variableAxes.title
                                                color: Appearance.colors.colOnLayer2
                                                text: shellCount.modelData
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Tile {
                    id: ionisationTile
                    Layout.columnSpan: grid.columns / 2
                    icon: "bolt"
                    title: Translation.tr("Ionisation enthalpy")
                    trailing: "kJ/mol"

                    IonisationChart {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        values: root.shown?.ionisation ?? []
                        accent: root.accent
                        progress: root.progress
                    }
                }

                Tile {
                    id: radiiTile
                    Layout.columnSpan: grid.columns / 2
                    icon: "straighten"
                    title: Translation.tr("Atomic radii")
                    trailing: "pm"

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: root.anyRadius
                        spacing: 4

                        RadiusRow { label: Translation.tr("Empirical"); value: root.shown?.radiusEmpirical ?? null }
                        RadiusRow { label: Translation.tr("Covalent"); value: root.shown?.radiusCovalent ?? null }
                        RadiusRow { label: Translation.tr("Metallic"); value: root.shown?.radiusMetallic ?? null }
                        RadiusRow { label: Translation.tr("van der Waals"); value: root.shown?.radiusVdw ?? null }
                        RadiusRow {
                            label: root.ionic ? Translation.tr("Ionic (%1)").arg(root.ionic.charge) : Translation.tr("Ionic")
                            value: root.ionic?.value ?? null
                        }
                    }
                    Absent {
                        visible: !root.anyRadius
                        text: Translation.tr("Not measured")
                    }
                }

                StatTile {
                    id: electronegativityTile
                    icon: "join"
                    title: Translation.tr("Electronegativity")
                    known: Format.present(root.shown?.electronegativity)
                    value: known ? Number(root.shown.electronegativity).toFixed(2) : "—"
                    note: Translation.tr("Pauling scale")
                    gauge: known ? root.shown.electronegativity / root.electronegativityMax : -1
                }

                StatTile {
                    id: electronGainTile
                    icon: "add_circle"
                    title: Translation.tr("Electron gain enthalpy")
                    // The data is affinity, energy released: the enthalpy is its negative.
                    known: Format.present(root.shown?.electronAffinity)
                    value: known ? Format.signed(Math.round(-root.shown.electronAffinity * 10) / 10) : "—"
                    note: "kJ/mol"
                }

                StatTile {
                    id: meltingTile
                    icon: "water_drop"
                    title: Translation.tr("Melting point")
                    known: Format.present(root.shown?.melt)
                    value: Format.celsius(root.shown?.melt)
                    note: root.kelvinNote(root.shown?.melt)
                }

                StatTile {
                    id: boilingTile
                    icon: "local_fire_department"
                    title: Translation.tr("Boiling point")
                    known: Format.present(root.shown?.boil)
                    value: Format.celsius(root.shown?.boil)
                    note: root.kelvinNote(root.shown?.boil)
                }

                StatTile {
                    id: densityTile
                    icon: "weight"
                    title: Translation.tr("Density")
                    known: Format.present(root.shown?.density)
                    value: Format.number(root.shown?.density)
                    note: (root.shown?.densityUnit ?? "").replace("cm3", "cm³")
                }

                StatTile {
                    id: heatTile
                    icon: "heat"
                    title: Translation.tr("Molar heat capacity")
                    known: Format.present(root.shown?.molarHeat)
                    value: Format.number(root.shown?.molarHeat)
                    note: "J/(mol·K)"
                }

                Tile {
                    id: oxidationTile
                    Layout.columnSpan: 2
                    icon: "exposure"
                    title: Translation.tr("Oxidation states")

                    Item { Layout.fillHeight: true }

                    // -4 to +8, the whole range any element reaches, so the gaps show too.
                    Rectangle {
                        id: numberLine
                        readonly property var charges: root.shown?.oxidationStates ?? []
                        Layout.fillWidth: true
                        implicitHeight: 40
                        visible: numberLine.charges.length > 0
                        radius: Appearance.rounding.full
                        color: Appearance.colors.colLayer2

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 2

                            Repeater {
                                model: 13
                                delegate: Rectangle {
                                    id: slot
                                    required property int index
                                    readonly property int charge: slot.index - 4
                                    readonly property bool held: numberLine.charges.indexOf(slot.charge) >= 0
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Appearance.rounding.full
                                    color: ColorUtils.transparentize(root.accent, slot.held ? 0 : 1)
                                    Behavior on color {
                                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                                    }

                                    StyledText {
                                        anchors.centerIn: parent
                                        font.family: Appearance.font.family.numbers
                                        font.pixelSize: Appearance.font.pixelSize.smallie
                                        // Filled and heavier, so it reads without the colour.
                                        font.variableAxes: slot.held ? Appearance.font.variableAxes.title : Appearance.font.variableAxes.numbers
                                        color: slot.held ? root.ink : Appearance.colors.colOnLayer1Inactive
                                        text: slot.charge > 0 ? `+${slot.charge}` : Format.number(slot.charge)
                                    }
                                }
                            }
                        }
                    }

                    Absent {
                        visible: numberLine.charges.length === 0
                        text: Translation.tr("Not recorded")
                    }

                    Item { Layout.fillHeight: true }
                }
            }
        }
    }

    component Tile: Rectangle {
        id: tile
        property string icon
        property string title
        property string trailing: ""
        default property alias content: tileBody.data
        readonly property Translate shift: Translate {}
        Layout.fillWidth: true
        Layout.fillHeight: true
        implicitHeight: tileBody.implicitHeight + 32
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer1
        transform: tile.shift

        ColumnLayout {
            id: tileBody
            anchors.fill: parent
            anchors.margins: 16
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: Appearance.rounding.full
                    color: ColorUtils.transparentize(root.accent, 0.7)
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: tile.icon
                        iconSize: Appearance.font.pixelSize.normal
                        color: Appearance.colors.colOnLayer1
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    text: tile.title
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnSurfaceVariant
                }
                StyledText {
                    visible: text !== ""
                    text: tile.trailing
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }
        }
    }

    // Carbon and arsenic never melt at normal pressure: one temperature stands for both.
    function kelvinNote(kelvin) {
        return root.shown?.melt === root.shown?.boil ? Translation.tr("%1 K, sublimes").arg(kelvin) : `${kelvin} K`;
    }

    component StatTile: Tile {
        id: stat
        property bool known: true
        property string value
        property string note
        property real gauge: -1 // 0..1 draws a bar under the value
        Value {
            Layout.topMargin: 4
            color: stat.known ? Appearance.colors.colOnLayer1 : Appearance.colors.colOnSurfaceVariant
            text: stat.value
        }
        Note {
            Layout.topMargin: -4
            text: stat.known ? stat.note : Translation.tr("Not measured")
        }
        Item {
            Layout.fillHeight: true
            Layout.bottomMargin: -8 // no gap of its own when there is nothing to fill
        }
        Meter {
            Layout.fillWidth: true
            visible: stat.gauge >= 0
            fraction: stat.gauge
        }
    }

    component Value: StyledText {
        Layout.fillWidth: true
        elide: Text.ElideRight
        font.family: Appearance.font.family.numbers
        font.pixelSize: Math.round(Appearance.font.pixelSize.hugeass * 1.25)
        font.variableAxes: Appearance.font.variableAxes.title
        color: Appearance.colors.colOnLayer1
    }

    component Note: StyledText {
        Layout.fillWidth: true
        elide: wrapMode === Text.NoWrap ? Text.ElideRight : Text.ElideNone
        font.pixelSize: Appearance.font.pixelSize.smallie
        color: Appearance.colors.colOnSurfaceVariant
    }

    component Absent: StyledText {
        Layout.fillWidth: true
        Layout.fillHeight: true
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colOnSurfaceVariant
    }

    component HeroText: StyledText {
        color: root.ink
    }

    component HeroFact: ColumnLayout {
        id: heroFact
        required property string label
        required property string value
        Layout.fillWidth: true
        spacing: 0
        HeroText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smaller
            opacity: 0.85
            text: heroFact.label
        }
        HeroText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font.family: Appearance.font.family.title
            font.pixelSize: Appearance.font.pixelSize.normal
            font.variableAxes: Appearance.font.variableAxes.title
            text: heroFact.value
        }
    }

    // A reading on a scale, not progress: no stop dot, and an unknown one is an empty track.
    component Meter: Item {
        id: meter
        property real fraction: -1
        property real drawn: Math.max(0, Math.min(1, meter.fraction))
        Behavior on drawn {
            NumberAnimation {
                duration: Appearance.animation.elementMove.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }
        }
        implicitHeight: 8

        Rectangle {
            anchors.fill: parent
            radius: Appearance.rounding.full
            color: Appearance.colors.colLayer2
        }
        Rectangle {
            visible: meter.fraction >= 0
            height: parent.height
            width: Math.max(height, parent.width * meter.drawn * root.progress)
            radius: Appearance.rounding.full
            color: root.accent
        }
    }

    component RadiusRow: RowLayout {
        id: radiusRow
        required property string label
        required property var value
        readonly property bool known: Format.present(radiusRow.value)
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 12

        StyledText {
            Layout.preferredWidth: 96
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colOnSurfaceVariant
            text: radiusRow.label
        }
        Meter {
            Layout.fillWidth: true
            fraction: radiusRow.known ? radiusRow.value / root.radiusMax : -1
        }
        StyledText {
            Layout.preferredWidth: 32
            horizontalAlignment: Text.AlignRight
            font.family: Appearance.font.family.numbers
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: radiusRow.known ? Appearance.colors.colOnLayer1 : Appearance.colors.colOnSurfaceVariant
            text: Format.number(radiusRow.value)
        }
    }
}
