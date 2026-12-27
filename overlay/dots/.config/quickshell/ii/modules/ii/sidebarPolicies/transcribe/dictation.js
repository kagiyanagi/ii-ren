.pragma library

// (No \p{L} here: QML's JavaScript takes it, and it matches nothing.)
// Written without spaces between words.
const unspaced = /[\u3000-\u30ff\u3400-\u9fff\uff00-\uffef]/;

/**
 * What was heard, word for word, with the spaces it needs between the text before and after
 * it. `length` leaves out the space behind it, for the cursor.
 */
function fit(heard, before, after) {
    if (heard.length === 0)
        return { text: "", length: 0 };
    const last = before.slice(-1);
    const next = after.slice(0, 1);
    let text = heard;
    if (last.length > 0 && !/[\s(\["'\u201c\u2018]/.test(last) && !unspaced.test(last) && !unspaced.test(text[0]))
        text = " " + text;
    const length = text.length;
    if (/[^\s.,;:!?)\]}"'\u201d\u2019\u2026]/.test(next) && !unspaced.test(next) && !unspaced.test(text.slice(-1)))
        text += " ";
    return { text: text, length: length };
}

/** The smallest replacement that turns `old` into `now`. */
function change(old, now) {
    let start = 0;
    const most = Math.min(old.length, now.length);
    while (start < most && old[start] === now[start])
        start++;
    let tail = 0;
    while (tail < most - start && old[old.length - 1 - tail] === now[now.length - 1 - tail])
        tail++;
    return { start: start, end: old.length - tail, text: now.slice(start, now.length - tail) };
}
