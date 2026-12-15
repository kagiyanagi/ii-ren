import QtQuick
import qs

/*
 * Keeps one widget listed where other code finds it: the shared size map that
 * lock centring and snapping measure neighbours by, and GlobalStates' lock drag
 * targets, through which LockSurface forwards its pointer to the widget.
 */
QtObject {
    id: root

    required property Item widget

    property string _registeredDragKey: ""

    function registerSize() {
        const w = root.widget;
        if (!w.widgetInstance)
            return;
        const id = w.widgetInstance.id;
        if (!id || w.width <= 0 || w.height <= 0)
            return;
        // Mutated in place: every widget holds the same map.
        w.widgetSizes[id] = {
            "width": w.width,
            "height": w.height,
            "scale": w.scale
        };
        // The map itself never changes identity, so readers bind to this counter.
        if (w.widgetStateManager)
            w.widgetStateManager.widgetSizesVersion++;
    }

    function syncDragTarget() {
        const key = root.widget.lockDragKey;
        if (root._registeredDragKey === key)
            return;
        if (root._registeredDragKey)
            GlobalStates.unregisterLockDragTarget(root._registeredDragKey);
        root._registeredDragKey = key;
        if (root._registeredDragKey)
            GlobalStates.registerLockDragTarget(root._registeredDragKey, root.widget);
    }

    Component.onDestruction: {
        if (root._registeredDragKey)
            GlobalStates.unregisterLockDragTarget(root._registeredDragKey);
    }
}
