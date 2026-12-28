pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.configs.colors
import qs.services
import "../../../ii/lock/ClockStyles.js" as ClockStyles

/** What the chosen part of the clock says and looks like. The stage above holds the choice. */
ColumnLayout {
    id: root

    required property var stage

    readonly property var clock: Config.options.lock.clock
    readonly property bool custom: root.stage?.styleId === "custom"
    readonly property var parts: root.stage?.parts ?? []
    readonly property var part: root.stage?.selectedPart ?? null
    readonly property var edit: root.part ? root.stage.editOf(root.part.id) : null
    readonly property bool textual: ClockStyles.isText(root.part)
    readonly property string says: root.edit?.v ?? root.part?.v ?? ""
    readonly property bool changed: root.parts.some(part => root.stage.editOf(part.id) !== null)

    readonly property var kindNames: ({
        "rect": Translation.tr("Block"), "shape": Translation.tr("Shape"), "ring": Translation.tr("Ring"),
        "bar": Translation.tr("Bar"), "dial": Translation.tr("Dial"), "week": Translation.tr("Week"),
        "text": Translation.tr("Text"), "date": Translation.tr("Date"), "time": Translation.tr("Time")
    })
    readonly property var saysNames: ({
        "H": Translation.tr("Hours"), "M": Translation.tr("Minutes"), "S": Translation.tr("Seconds"), "AP": Translation.tr("AM/PM"),
        "dddd": Translation.tr("Day"), "MMMM": Translation.tr("Month"), "MMM": Translation.tr("Month"),
        "h1": Translation.tr("Digit"), "h2": Translation.tr("Digit"), "m1": Translation.tr("Digit"), "m2": Translation.tr("Digit"),
        "hour": Translation.tr("Hour hand"), "minute": Translation.tr("Minute hand")
    })
    function baseName(part): string {
        const says = root.stage.editOf(part.id)?.v ?? part.v ?? "";
        return (part.kind === "hand" || part.kind === "time" || part.kind === "date" ? root.saysNames[says] : undefined)
            ?? root.kindNames[part.kind] ?? part.kind;
    }
    // Two of a kind are told apart by their number.
    readonly property var names: {
        const names = root.parts.map(part => root.baseName(part));
        return names.map((name, index) => names.filter(other => other === name).length < 2 ? name
            : `${name} ${names.slice(0, index + 1).filter(other => other === name).length}`);
    }

    function set(change): void {
        root.stage.change(root.part.id, change);
    }
    function makeMine(): void {
        const mine = ClockStyles.toCustom(root.stage.styleId, root.clock.elements, root.clock.edits);
        root.clock.elements = mine.elements;
        root.clock.edits = mine.edits;
        root.clock.style = "custom";
    }
    function add(kind: string): void {
        const list = ClockStyles.customParts(root.clock.elements).slice();
        let number = 1;
        while (list.some(part => part.id === `e${number}`))
            number++;
        const middle = (root.stage.box.top ?? 0) + root.stage.box.h / 2;
        const made = Object.assign({ "id": `e${number}`, "x": 0, "y": Math.round(middle) }, ClockStyles.NEW_PARTS[kind]);
        // A plate goes behind what is there, everything else in front.
        if (kind === "rect" || kind === "shape")
            list.unshift(made);
        else
            list.push(made);
        root.clock.elements = list;
        root.stage.selected = `e${number}`;
    }
    function restack(front: bool): void {
        const list = ClockStyles.customParts(root.clock.elements).filter(part => part.id !== root.part.id);
        const part = ClockStyles.customParts(root.clock.elements).find(part => part.id === root.part.id);
        root.clock.elements = front ? list.concat([part]) : [part].concat(list);
    }
    function remove(): void {
        const id = root.part.id;
        root.stage.selected = "";
        root.clock.edits = ClockStyles.withEdit(root.clock.edits, "custom", id, null);
        root.clock.elements = ClockStyles.customParts(root.clock.elements).filter(part => part.id !== id);
    }

    Layout.fillWidth: true
    spacing: 2

    ContentSubsection {
        title: root.part ? Translation.tr("Part") : Translation.tr("Choose a part here or on the clock. Drag it to move it.")
        icon: "touch_app"
        Layout.fillWidth: true

        Flow {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: root.parts.length
                ColorsChip {
                    id: chip
                    required property int index
                    readonly property string partId: root.parts[chip.index]?.id ?? ""
                    label: root.names[chip.index] ?? ""
                    symbol: root.stage.editOf(chip.partId)?.hide ? "visibility_off" : ""
                    chosen: root.stage.selected === chip.partId
                    onClicked: root.stage.selected = chip.chosen ? "" : chip.partId
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 8
            AppRowButton {
                visible: !root.custom
                symbol: "content_copy"
                label: Translation.tr("Make it my own")
                tooltip: Translation.tr("Copies this style into \"Your own\", where parts can be added and removed")
                onClicked: root.makeMine()
            }
            AppRowButton {
                visible: root.changed
                symbol: "restart_alt"
                label: Translation.tr("Undo all changes")
                onClicked: root.clock.edits = ClockStyles.toArray(root.clock.edits).filter(edit => edit.style !== root.stage.styleId)
            }
        }
    }

    ContentSubsection {
        visible: root.custom
        title: Translation.tr("Add")
        icon: "add"
        Layout.fillWidth: true

        Flow {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: [
                    { "kind": "time", "symbol": "schedule", "name": Translation.tr("Time") },
                    { "kind": "date", "symbol": "today", "name": Translation.tr("Date") },
                    { "kind": "text", "symbol": "title", "name": Translation.tr("Text") },
                    { "kind": "week", "symbol": "view_week", "name": Translation.tr("Week") },
                    { "kind": "rect", "symbol": "rectangle", "name": Translation.tr("Block") },
                    { "kind": "shape", "symbol": "category", "name": Translation.tr("Shape") },
                    { "kind": "ring", "symbol": "progress_activity", "name": Translation.tr("Ring") },
                    { "kind": "bar", "symbol": "horizontal_rule", "name": Translation.tr("Bar") },
                    { "kind": "dial", "symbol": "nest_clock_farsight_analog", "name": Translation.tr("Dial") },
                    { "kind": "hand", "symbol": "straight", "name": Translation.tr("Hand") }
                ]
                AppRowButton {
                    required property var modelData
                    symbol: modelData.symbol
                    label: modelData.name
                    onClicked: root.add(modelData.kind)
                }
            }
        }
    }

    // One part's settings; the binding goes quiet, not wrong, once no part is chosen.
    ContentSubsection {
        id: shows
        visible: shows.options.length > 0
        title: Translation.tr("Shows")
        icon: "edit_note"
        Layout.fillWidth: true
        readonly property var options: {
            const now = new Date();
            const kind = root.part?.kind ?? "";
            if (kind === "time")
                return ClockStyles.TIME_FORMATS.map(v => ({ "displayName": root.saysNames[v] ?? (v === "HM" ? Translation.tr("Time") : Qt.locale().toString(now, v)), "value": v }));
            if (kind === "date")
                return ClockStyles.DATE_FORMATS.map(v => ({ "displayName": Qt.locale().toString(now, v), "value": v }));
            if (kind === "ring" || kind === "bar")
                return [["minute", Translation.tr("Minutes")], ["hour", Translation.tr("Hours")], ["day", Translation.tr("Day")], ["battery", Translation.tr("Battery")]]
                    .map(entry => ({ "displayName": entry[1], "value": entry[0] }));
            if (kind === "hand")
                return [["minute", Translation.tr("Minutes")], ["hour", Translation.tr("Hours")]].map(entry => ({ "displayName": entry[1], "value": entry[0] }));
            if (kind === "shape")
                return ["Circle", "Square", "Pill", "Cookie4Sided", "Cookie6Sided", "Cookie9Sided", "Cookie12Sided", "Clover4Leaf", "Clover8Leaf", "Sunny", "SoftBurst", "Flower", "Heart", "Gem"]
                    .map(shape => ({ "displayName": "", "shape": shape, "value": shape }));
            return [];
        }

        ConfigSelectionArray {
            currentValue: root.says
            options: shows.options
            onSelected: value => root.set({ "v": value })
        }
    }
    ConfigTextField {
        visible: root.part?.kind === "text"
        text: Translation.tr("Text")
        icon: "title"
        placeholderText: ClockStyles.TEXT_TOKENS.join(" ")
        inputText: root.part?.kind === "text" ? root.says : ""
        textField.onTextEdited: root.set({ "v": textField.text })
    }
    // Two sliders, as one whose range changes with the part clamps the new value to the old range.
    ConfigSlider {
        visible: root.textual
        buttonIcon: "format_size"
        text: Translation.tr("Size")
        from: 12
        to: 480
        stepSize: 4
        value: root.textual ? root.edit?.size ?? root.part.s ?? 40 : 40
        tooltipContent: `${Math.round(value)}`
        badgeText: tooltipContent
        onMoved: root.set({ "size": value })
    }
    ConfigSlider {
        visible: root.part !== null && !root.textual
        buttonIcon: "format_size"
        text: Translation.tr("Size")
        from: 0.2
        to: 3
        stepSize: 0.05
        value: root.textual ? 1 : root.edit?.size ?? 1
        tooltipContent: `${Math.round(value * 100)}%`
        badgeText: tooltipContent
        onMoved: root.set({ "size": value })
    }
    ConfigSlider {
        visible: root.textual
        buttonIcon: "format_bold"
        text: Translation.tr("Weight")
        from: 50
        to: 1000
        stepSize: 50
        value: root.edit?.weight ?? ClockStyles.get(root.part, "w")
        tooltipContent: `${Math.round(value)}`
        badgeText: tooltipContent
        onMoved: root.set({ "weight": value })
    }
    ConfigSlider {
        visible: root.part !== null && root.part.kind !== "hand"
        buttonIcon: "rotate_right"
        text: Translation.tr("Rotation")
        from: -180
        to: 180
        stepSize: 5
        value: root.edit?.rot ?? 0
        tooltipContent: `${Math.round(value)}°`
        badgeText: tooltipContent
        onMoved: root.set({ "rot": value })
    }
    ContentSubsection {
        visible: root.part !== null
        title: Translation.tr("Color")
        icon: "palette"
        Layout.fillWidth: true
        LockColorRow {
            value: root.edit?.color ?? ""
            onPicked: value => root.set({ "color": value })
        }
    }
    ContentSubsection {
        visible: root.textual
        title: Translation.tr("Font")
        icon: "font_download"
        Layout.fillWidth: true
        LockFontRow {
            value: root.edit?.font ?? ""
            automatic: Translation.tr("The clock's")
            onPicked: family => root.set({ "font": family })
        }
    }
    ConfigRow {
        visible: root.part !== null
        uniform: true
        ConfigSwitch {
            buttonIcon: "visibility"
            text: Translation.tr("Show this part")
            checked: !(root.edit?.hide ?? false)
            // The press overwrote the binding, and the next part needs it.
            onClicked: {
                root.set({ "hide": !checked });
                checked = Qt.binding(() => !(root.edit?.hide ?? false));
            }
        }
    }
    Flow {
        visible: root.part !== null
        Layout.fillWidth: true
        Layout.topMargin: 8
        spacing: 8
        AppRowButton {
            enabled: root.edit !== null
            symbol: "restart_alt"
            label: Translation.tr("Undo this part's changes")
            onClicked: root.clock.edits = ClockStyles.withEdit(root.clock.edits, root.stage.styleId, root.part.id, null)
        }
        AppRowButton {
            visible: root.custom && root.parts.length > 1
            enabled: root.parts[root.parts.length - 1]?.id !== root.part?.id
            symbol: "flip_to_front"
            label: Translation.tr("In front")
            onClicked: root.restack(true)
        }
        AppRowButton {
            visible: root.custom && root.parts.length > 1
            enabled: root.parts[0]?.id !== root.part?.id
            symbol: "flip_to_back"
            label: Translation.tr("Behind")
            onClicked: root.restack(false)
        }
        AppRowButton {
            visible: root.custom && root.parts.length > 1
            danger: true
            symbol: "delete"
            label: Translation.tr("Remove")
            onClicked: root.remove()
        }
    }
}
