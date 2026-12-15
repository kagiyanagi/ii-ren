import QtQuick
import qs.modules.common
import "../WidgetDragMath.js" as WidgetDragMath

/*
 * Where one widget sits in the lock screen's centred group: every widget whose
 * lockBehavior is "center" shares one row (or column, lock.centerAlignment)
 * about the screen's centre, in model order, measured by the shared size map.
 */
QtObject {
    id: root

    required property Item widget

    readonly property var members: {
        const manager = root.widget.widgetStateManager;
        // ListModel rows change in place; the sync counter is the only edge.
        if (manager)
            manager.syncVersion;
        const model = root.widget.widgetListModel;
        const result = [];
        if (!model)
            return result;
        for (let i = 0; i < model.count; i++) {
            const entry = model.get(i);
            if ((entry.lockBehavior || "hide") === "center")
                result.push(entry);
        }
        return result;
    }
    readonly property int index: {
        const instance = root.widget.widgetInstance;
        if (!instance)
            return 0;
        for (let i = 0; i < root.members.length; i++) {
            if (root.members[i].instanceId === instance.id)
                return i;
        }
        return 0;
    }
    // widgetSizesVersion: the size map is mutated in place, so bump-driven.
    readonly property real offsetX: {
        root.widget.widgetSizesVersion;
        return WidgetDragMath.centeredOffset(true, Config.options.lock.centerAlignment, root.members,
            root.widget.widgetSizes || {}, root.index, Config.options.lock.centerSpacing, root.widget.visualWidth);
    }
    readonly property real offsetY: {
        root.widget.widgetSizesVersion;
        return WidgetDragMath.centeredOffset(false, Config.options.lock.centerAlignment, root.members,
            root.widget.widgetSizes || {}, root.index, Config.options.lock.centerSpacing, root.widget.visualHeight);
    }
}
