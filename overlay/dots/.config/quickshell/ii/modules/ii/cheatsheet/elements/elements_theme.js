// Colour scales for the periodic table, and the trends it can be coloured by.
//
// The one place on this page that does not read Appearance.colors: here the colour is
// the data, and a hue that follows the wallpaper stops meaning "halogen". Every set was
// validated for colour-blind separation, dark and light apart, and is muted on purpose
// (the owner's call). tools/check-periodic-table.py guards the values.

.pragma library

const familyOrder = [
    "alkali metal",
    "alkaline earth metal",
    "transition metal",
    "post-transition metal",
    "metalloid",
    "nonmetal",
    "halogen",
    "noble gas",
    "lanthanide",
    "actinide",
];

const familyDark = [
    "#8c4e49", "#bb875f", "#736033", "#7aa06d", "#3a725e",
    "#59a2ac", "#38658f", "#908bc5", "#765281", "#bc7e9b",
];
const familyLight = [
    "#8a4c48", "#d7a178", "#725f32", "#94bb87", "#3a715d",
    "#6bbec8", "#36648e", "#aba6e1", "#745180", "#d898b5",
];

const blockOrder = ["s", "p", "d", "f"];
const blockDark = ["#af6f3f", "#60b687", "#5084d8", "#c867a1"];
const blockLight = ["#8d5530", "#6bc598", "#3661aa", "#ce77aa"];

const trendDark = ["#385672", "#446889", "#517aa1", "#5f8dba", "#6da1d3", "#7bb5e8", "#89c8ec"];
const trendLight = ["#b3d5f1", "#98bfe4", "#7ea9d2", "#6593c1", "#4c7faf", "#346a9d", "#29568c"];

// One Material shape per family, for the preview and the detail's hero: the restless
// families are spiky, the noble gases a plain circle. Names from MaterialShape.Shape.
const familyShapes = {
    "alkali metal": "Burst",
    "alkaline earth metal": "SoftBurst",
    "transition metal": "Cookie9Sided",
    "post-transition metal": "Cookie6Sided",
    "metalloid": "Gem",
    "nonmetal": "Clover4Leaf",
    "halogen": "Sunny",
    "noble gas": "Circle",
    "lanthanide": "Flower",
    "actinide": "VerySunny",
};

// The ways the table can be coloured. `key` is null for the two categorical
// modes; the rest read one number off an element and are drawn on the ramp.
const modes = [
    { id: "family", icon: "category", name: "Family", key: null },
    { id: "block", icon: "grid_view", name: "Block", key: null },
    { id: "radiusEmpirical", icon: "straighten", name: "Atomic radius", key: "radiusEmpirical", unit: "pm" },
    { id: "electronegativity", icon: "join", name: "Electronegativity", key: "electronegativity", unit: "" },
    { id: "ionisation", icon: "bolt", name: "Ionisation enthalpy", key: "ionisation1", unit: "kJ/mol" },
    // The data is electron affinity, energy *released*, so chlorine is +349. The
    // syllabus quantity is electron gain enthalpy, the same number with its sign
    // turned round. `negate` flips what is printed; the colours stay.
    { id: "electronAffinity", icon: "add_circle", name: "Electron gain", key: "electronAffinity", unit: "kJ/mol", negate: true },
    { id: "melt", icon: "water_drop", name: "Melting point", key: "melt", unit: "K" },
    { id: "density", icon: "weight", name: "Density", key: "density", unit: "g/cm³" },
];

function modeById(id) {
    for (let i = 0; i < modes.length; i++)
        if (modes[i].id === id)
            return modes[i];
    return modes[0];
}

/** The number a trend mode reads, or null where the element has no value. */
function trendValue(element, mode) {
    if (!mode || !mode.key)
        return null;
    if (mode.key === "ionisation1")
        return (element.ionisation && element.ionisation.length) ? element.ionisation[0] : null;
    // Gases are quoted in g/L; on one ramp radon would come out denser than iron.
    if (mode.key === "density" && element.densityUnit === "g/L")
        return element.density / 1000;
    const value = element[mode.key];
    return (value === undefined || value === null) ? null : value;
}

function familyColor(family, dark) {
    const index = familyOrder.indexOf(family);
    const palette = dark ? familyDark : familyLight;
    return index < 0 ? palette[palette.length - 1] : palette[index];
}

function blockColor(block, dark) {
    const index = blockOrder.indexOf(block);
    const palette = dark ? blockDark : blockLight;
    return index < 0 ? palette[0] : palette[index];
}

/**
 * Where a value sits between the ends, 0..1. Density spans five orders of magnitude,
 * so it is logarithmic; linear, all but the heavy metals would share one step.
 */
function rampPosition(value, min, max, logarithmic) {
    if (value === null || max === min)
        return 0;
    const t = logarithmic && min > 0
        ? (Math.log(value) - Math.log(min)) / (Math.log(max) - Math.log(min))
        : (value - min) / (max - min);
    return Math.max(0, Math.min(1, t));
}

function rampStep(value, min, max, logarithmic) {
    return Math.round(rampPosition(value, min, max, logarithmic) * (trendDark.length - 1));
}

function trendColor(step, dark) {
    const ramp = dark ? trendDark : trendLight;
    return ramp[Math.max(0, Math.min(ramp.length - 1, step))];
}

/** Both ends of a trend, and the element at each. */
function trendDomain(elements, mode) {
    let low = null;
    let high = null;
    for (let i = 0; i < elements.length; i++) {
        const value = trendValue(elements[i], mode);
        if (value === null)
            continue;
        if (low === null || value < low.value)
            low = { value: value, symbol: elements[i].symbol };
        if (high === null || value > high.value)
            high = { value: value, symbol: elements[i].symbol };
    }
    return { min: low ? low.value : null, max: high ? high.value : null,
        lowest: low ? low.symbol : "", highest: high ? high.symbol : "" };
}
