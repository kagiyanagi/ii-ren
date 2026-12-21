pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common

/**
 * Quick-settings tiles the user makes: a name, an icon, a command for on and,
 * optionally, one for off. Without an off command a tile only runs; with one it
 * switches, and on or off is what the last tap said, kept in Persistent so a
 * reload does not flip it. Nothing asks the system.
 */
Singleton {
    id: root

    readonly property list<var> list: (Config.options?.sidebar?.quickToggles?.customToggles ?? []).filter(item => item?.id)

    function get(id: string): var {
        return root.list.find(item => item.id === id) ?? null;
    }

    function switches(id: string): bool {
        return (root.get(id)?.commandStop ?? "") !== "";
    }

    function isToggled(id: string): bool {
        return root.switches(id) && Persistent.states.sidebar.activeCustomToggles.includes(id);
    }

    function setToggled(id: string, toggled: bool): void {
        const others = Persistent.states.sidebar.activeCustomToggles.filter(other => other !== id);
        Persistent.states.sidebar.activeCustomToggles = toggled ? [...others, id] : others;
    }

    // The command is the user's own script, run as written; nothing is spliced into it.
    function run(command: string): void {
        if (command)
            Quickshell.execDetached(["bash", "-c", command]);
    }

    function toggle(id: string): void {
        const item = root.get(id);
        if (!item)
            return;
        if (!root.switches(id)) {
            root.run(item.commandStart);
            return;
        }
        const next = !root.isToggled(id);
        root.run(next ? item.commandStart : item.commandStop);
        root.setToggled(id, next);
    }

    function entry(id: string, name: string, icon: string, commandStart: string, commandStop: string): var {
        return {
            id: id,
            name: name.trim(),
            icon: icon.trim() || "terminal",
            commandStart: commandStart.trim(),
            commandStop: commandStop.trim()
        };
    }

    function add(name: string, icon: string, commandStart: string, commandStop: string): string {
        const id = "custom_" + Date.now();
        Config.options.sidebar.quickToggles.customToggles = [...root.list, root.entry(id, name, icon, commandStart, commandStop)];
        return id;
    }

    function update(id: string, name: string, icon: string, commandStart: string, commandStop: string): void {
        Config.options.sidebar.quickToggles.customToggles = root.list.map(item => item.id === id ? root.entry(id, name, icon, commandStart, commandStop) : item);
        if (commandStop.trim() === "")
            root.setToggled(id, false);
    }

    // Also off every page that holds it, or the grid keeps a tile with nothing behind it.
    function remove(id: string): void {
        Config.options.sidebar.quickToggles.customToggles = root.list.filter(item => item.id !== id);
        root.setToggled(id, false);
        const toggles = Config.options.sidebar.quickToggles;
        for (const layout of [toggles.android, toggles.androidTablet]) {
            const pages = Array.from(layout.pages ?? []);
            if (pages.some(page => Array.from(page ?? []).some(item => item?.id === id)))
                layout.pages = pages.map(page => Array.from(page ?? []).filter(item => item?.id !== id));
        }
    }
}
