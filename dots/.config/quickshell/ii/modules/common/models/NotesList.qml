import QtQuick
import qs.modules.common
import qs.services
import "notesTabs.js" as NotesTabs

/**
 * notes.json as a list of notes, for a widget that shows and edits them: each note is
 * one of the notes editor's tabs, `{ title, icon, content }`, and its index is its id.
 * NotesService stays the only writer; a delete shows at once instead of after its
 * write lands.
 */
NestableObject {
    id: root

    property var tabs: NotesService.tabsData.tabs

    function deleteNote(index: int): void {
        const next = NotesTabs.withoutTab(root.tabs, index, Translation.tr("Tab 1"));
        if (next === null)
            return;
        NotesService.replaceTabs({ tabs: next });
        root.tabs = next;
        NotesService.reload();
    }

    function addNote(content: string): void {
        NotesService.create(NotesTabs.nextTabTitle(root.tabs), content);
    }

    function updateNote(index: int, content: string): void {
        NotesService.updateTab(index, content);
    }

    function previewLines(content): var {
        return NotesTabs.previewLines(content);
    }

    // The optimistic delete above replaced the binding; every publish restores the truth.
    Connections {
        target: NotesService
        function onDataChanged() {
            root.tabs = NotesService.tabsData.tabs;
        }
    }
}
