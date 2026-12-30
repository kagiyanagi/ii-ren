// An Obsidian-style Markdown checklist read as a to-do list. Only "- [ ]" lines are ours:
// headings, prose and extended boxes ("- [/]", "- [-]") go through a write untouched.
// A due date is the Obsidian Tasks plugin's: "- [ ] pay rent 📅 2026-12-31".

// In four pieces, so a rewrite keeps the original indent, bullet and spacing.
const TASK_LINE = /^(\s*(?:[-*+]|\d+[.)])\s+\[)([ xX])(\]\s*)(.*?)(\r?)$/;
const DUE = /\s*📅\uFE0F?\s*(\d{4}-\d{2}-\d{2})/;

function hash(text) {
    let h = 5381;
    for (let i = 0; i < text.length; i++)
        h = ((h * 33) ^ text.charCodeAt(i)) >>> 0;
    return h.toString(36);
}

// The file holds no ids, so a task's is its text, and its place among tasks of the same text.
function parse(text) {
    const tasks = [];
    const seen = {};
    text.split("\n").forEach((line, i) => {
        const match = line.match(TASK_LINE);
        if (!match)
            return;
        const due = match[4].match(DUE);
        const content = match[4].replace(DUE, "").trim();
        if (content === "")
            return;
        const key = hash(content);
        seen[key] = (seen[key] || 0) + 1;
        tasks.push({
            "id": "md-" + key + (seen[key] > 1 ? "-" + seen[key] : ""),
            "content": content,
            "done": match[2] !== " ",
            "due": due ? due[1] : "",
            "line": i
        });
    });
    return tasks;
}

function find(text, id) {
    return parse(text).find(task => task.id === id) || null;
}

function body(content, due) {
    return String(content).replace(/\s+/g, " ").trim() + (due ? ` 📅 ${due}` : "");
}

// changes: any of { content, done, due }; a due of "" takes the date away.
function update(text, line, changes) {
    const lines = text.split("\n");
    const match = lines[line].match(TASK_LINE);
    const old = parse(lines[line])[0];
    const box = changes.done === undefined ? match[2] : changes.done ? "x" : " ";
    const rewritten = changes.content !== undefined || changes.due !== undefined;
    const rest = rewritten ? body(changes.content !== undefined ? changes.content : old.content,
        changes.due !== undefined ? changes.due : old.due) : match[4];
    lines[line] = match[1] + box + match[3] + rest + match[5];
    return lines.join("\n");
}

function remove(text, line) {
    const lines = text.split("\n");
    lines.splice(line, 1);
    return lines.join("\n");
}

// Lands inside the checklist, not after whatever prose trails it. Returns the text and the line.
function append(text, content, due, done) {
    const eol = text.includes("\r\n") ? "\r" : "";
    const lines = text === "" ? [] : text.split("\n");
    const tasks = parse(text);
    const at = tasks.length > 0 ? tasks[tasks.length - 1].line + 1
        : lines.length > 0 && lines[lines.length - 1] === "" ? lines.length - 1 : lines.length;
    if (at === lines.length && at > 0)
        lines[at - 1] = lines[at - 1].replace(/\r?$/, eol);
    lines.splice(at, 0, `- [${done ? "x" : " "}] ${body(content, due)}${at < lines.length ? eol : ""}`);
    if (text === "")
        lines.push("");
    return { "text": lines.join("\n"), "line": at };
}

if (typeof module !== "undefined")
    module.exports = { parse, find, update, remove, append };
