// How the periodic table writes its numbers, shared by the tiles, the preview and the detail.
.pragma library

function present(value) {
    return value !== null && value !== undefined && value !== "";
}

// A typographic minus: "-48" sets its hyphen short and high next to digits.
function number(value) {
    return present(value) ? String(value).replace("-", "\u2212") : "—";
}

// A quantity whose sign is the point, such as an enthalpy, says "+" too.
function signed(value) {
    return `${value > 0 ? "+" : ""}${number(value)}`;
}

// Three figures at most, for a value that has to fit a tile.
function short(value) {
    if (!present(value))
        return "—";
    const size = Math.abs(value);
    if (size >= 100 || size === 0)
        return number(Math.round(value));
    return number(Number(value.toPrecision(size < 0.01 ? 2 : 3)));
}

function celsius(kelvin) {
    return present(kelvin) ? `${number(Math.round((kelvin - 273.15) * 10) / 10)} °C` : "—";
}

function capitalised(text) {
    return present(text) ? text.charAt(0).toUpperCase() + text.slice(1) : "";
}

// "4f14" is "4f¹⁴" in every textbook: the count after a subshell letter is an exponent.
function superscript(config) {
    const digits = "⁰¹²³⁴⁵⁶⁷⁸⁹";
    return (config ?? "").replace(/([spdfg])(\d+)/g,
        (match, letter, count) => letter + count.split("").map(d => digits[Number(d)]).join(""));
}

// The source marks a configuration nobody has measured with a leading "*".
function isPredicted(element) {
    return (element?.configShort ?? "").startsWith("*");
}

function configuration(element) {
    return superscript((element?.configShort ?? "").replace(/^\*/, ""));
}
