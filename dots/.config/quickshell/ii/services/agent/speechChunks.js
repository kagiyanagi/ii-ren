// Read-aloud's parts: a reply cut where a reader would pause, so speaking starts
// before all of it is synthesized (cost scales with length). Never inside a code
// block, inline code or a formula, each read as one thing (scripts/agent/tts_text.py).
// The local voice is cut finer: Kokoro makes a part in about the time the one
// before takes to say, so a part much longer than the last is silence while it
// renders.
//
// node services/agent/speechChunks.test.js

// The opening part may be short so speaking starts sooner; later ones are long,
// since by then the player is busy and only the total matters.
const minFirstChunk = 60;
const minChunk = 140;
const minLocalChunk = 40;
const maxLocalChunk = 120;

/**
 * `text` as slices of itself, whitespace kept: joined back with spaces, a list
 * item's `- ` stopped being at the start of a line. `inline` is a /g RegExp for
 * what is read as one thing within a line (SpeechMatch.formulaPattern()).
 */
function split(text, local, inline) {
    const trimmed = (text ?? "").trim();
    const firstFloor = local ? minLocalChunk : minFirstChunk;
    if (trimmed.length <= firstFloor)
        return [trimmed];
    const units = [];
    const whole = /```[\s\S]*?(?:```|$)|<think>[\s\S]*?(?:<\/think>|$)/g;
    for (let m; (m = whole.exec(trimmed)) !== null;)
        units.push([m.index, whole.lastIndex]);
    for (let m; (m = inline.exec(trimmed)) !== null;)
        units.push([m.index, inline.lastIndex]);
    const inUnit = at => units.some(([from, to]) => from < at && at < to);
    // After the punctuation, keeping it with its sentence; a line where a new
    // block starts (a list item, a heading) is a pause too.
    const spans = [];
    const ends = /[.!?]\s+|\n(?=[ \t]*(?:\n|[-*+][ \t]|\d{1,9}[.)][ \t]|[#>|]))\s*/g;
    let start = 0;
    let match;
    const add = end => {
        const floor = local ? minLocalChunk : spans.length === 1 ? minFirstChunk : minChunk;
        const last = spans[spans.length - 1];
        if (last && last.end - last.start < floor)
            last.end = end;
        else
            spans.push({ start: start, end: end });
    };
    while ((match = ends.exec(trimmed)) !== null) {
        if (inUnit(match.index + 1))
            continue;
        add(match.index + 1);
        start = ends.lastIndex;
    }
    add(trimmed.length);
    // No cap on how many: the reading asks for them a couple ahead.
    if (local)
        return cutClauses(trimmed, spans, inUnit).map(span => trimmed.slice(span.start, span.end));
    return spans.map(span => trimmed.slice(span.start, span.end));
}

/**
 * Each span longer than `maxLocalChunk` cut at commas, colons and semicolons: at
 * the last one that keeps the piece within it, else the first past it, never
 * leaving a piece under 30 characters, which said alone loses its sentence.
 */
function cutClauses(text, spans, inUnit) {
    const out = [];
    for (const span of spans) {
        let from = span.start;
        while (span.end - from > maxLocalChunk) {
            const pauses = [];
            const clause = /[,;:]\s+/g;
            clause.lastIndex = from;
            for (let m; (m = clause.exec(text)) !== null && m.index < span.end;) {
                const cut = m.index + 1;
                if (cut - from >= 30 && span.end - clause.lastIndex >= 30 && !inUnit(cut))
                    pauses.push([cut, clause.lastIndex]);
            }
            if (pauses.length === 0)
                break;
            const within = pauses.filter(([cut]) => cut - from <= maxLocalChunk);
            const [cut, next] = within.length > 0 ? within[within.length - 1] : pauses[0];
            out.push({ start: from, end: cut });
            from = next;
        }
        out.push({ start: from, end: span.end });
    }
    return out;
}

if (typeof module !== "undefined")
    module.exports = { split, cutClauses, minFirstChunk, minChunk, minLocalChunk, maxLocalChunk };
