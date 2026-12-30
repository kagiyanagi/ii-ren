pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import "markdownTodo.js" as Md

/**
 * To-do tasks kept as the checkboxes of a Markdown note, say one in an Obsidian vault.
 *
 * The file is the only copy: each write reads it again first, so what another editor saved a
 * moment ago is kept. It is watched, and only while Markdown is the chosen provider.
 * Todo.qml is the only caller.
 */
Singleton {
    id: root

    readonly property string path: {
        const todo = Config.ready ? Config.options.todo : null;
        if (todo?.provider !== "markdown")
            return "";
        return FileUtils.trimFileProtocol(String(todo.filePath).trim())
            .replace(/^~(?=\/)/, FileUtils.trimFileProtocol(Directories.home));
    }
    readonly property bool available: root.path !== "" && !root.unreadable
    property bool unreadable: false
    property bool missing: false
    property list<var> tasks: []

    onPathChanged: {
        root.tasks = [];
        root.unreadable = false;
        root.missing = false;
    }

    function adopt(text: string): void {
        root.tasks = Md.parse(text).map(task => ({
            id: task.id,
            provider: "markdown",
            content: task.content,
            done: task.done,
            hasDate: task.due !== "",
            date: task.due === "" ? null : new Date(task.due + "T00:00:00"),
            notes: "",
            priority: 0,
            tags: []
        }));
    }

    /// The note as it is on disk now, "" where there is none yet, or null if it cannot be read:
    /// writing then would replace a note nobody has seen.
    function current(): var {
        if (root.path === "")
            return null;
        file.reload();
        file.waitForJob();
        return root.unreadable ? null : root.missing ? "" : file.text();
    }

    function write(text: string): void {
        file.setText(text);
        root.adopt(text);
    }

    function day(date: var): string {
        return date ? Qt.formatDate(date, "yyyy-MM-dd") : "";
    }

    /// The new task's id, or "" if the note could not be written.
    function add(content: string, date: var, done: bool): string {
        const text = root.current();
        if (text === null || content.trim() === "")
            return "";
        const added = Md.append(text, content, root.day(date), done);
        root.write(added.text);
        return Md.parse(added.text).find(task => task.line === added.line)?.id ?? "";
    }

    /// changes: any of { content, done, date }; a date of null takes it away.
    function update(id: string, changes: var): bool {
        const text = root.current();
        const task = text === null ? null : Md.find(text, id);
        if (!task)
            return false;
        root.write(Md.update(text, task.line, {
            content: changes.content,
            done: changes.done,
            due: changes.date === undefined ? undefined : root.day(changes.date)
        }));
        return true;
    }

    function remove(id: string): bool {
        const text = root.current();
        const task = text === null ? null : Md.find(text, id);
        if (!task)
            return false;
        root.write(Md.remove(text, task.line));
        return true;
    }

    function refresh(): void {
        file.reload();
    }

    FileView {
        id: file
        path: root.path
        watchChanges: true
        atomicWrites: true
        blockWrites: true
        printErrors: false
        onFileChanged: file.reload()
        onLoaded: {
            root.unreadable = false;
            root.missing = false;
            root.adopt(file.text());
        }
        onLoadFailed: error => {
            root.missing = error === FileViewError.FileNotFound;
            root.unreadable = !root.missing;
            root.tasks = [];
            if (root.unreadable && root.path !== "")
                console.warn("[Markdown To-Do] Cannot read the note:", FileViewError.toString(error));
        }
        onSaveFailed: error => console.warn("[Markdown To-Do] Cannot write the note:", FileViewError.toString(error))
    }
}
