// Edits to the notes list behind NotesList.qml, which the desktop notes widgets
// share. Tabs are NotesService's { title, icon, content }; every function returns
// a new array and leaves the one it was given alone. notesTabs.test.js checks it.

// Without the tab at `index`; deleting the last one leaves one empty tab, since the
// notes editor always shows one. null when `index` names no tab.
function withoutTab(tabs, index, fallbackTitle) {
    if (!Array.isArray(tabs) || index < 0 || index >= tabs.length)
        return null;
    const next = tabs.slice();
    next.splice(index, 1);
    return next.length > 0 ? next : [{ title: fallbackTitle, icon: "article", content: "" }];
}

// What the notes editor names the tab it adds next.
function nextTabTitle(tabs) {
    return "Tab " + ((Array.isArray(tabs) ? tabs.length : 0) + 1);
}

// The lines a card previews: blank ones dropped, "- " lines as unticked check items.
function previewLines(content) {
    return String(content || "").split("\n")
        .filter(line => line.trim().length > 0)
        .map(line => {
            const check = line.trim().startsWith("- ");
            return { check: check, text: check ? line.trim().substring(2) : line };
        });
}

if (typeof module !== "undefined")
    module.exports = { withoutTab, nextTabTitle, previewLines };
