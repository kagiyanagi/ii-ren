import QtQuick
import qs.modules.common
import "../WidgetDragMath.js" as WidgetDragMath

/*
 * The drag gesture of one AbstractBackgroundWidget: threshold, grid, snap
 * guides, Ctrl bypass and the release commit. Driven by scene coordinates, so
 * the lock screen's proxy can push its own pointer through the same gesture.
 * Pointer and rendered coordinates stay separate: MouseArea.drag never writes
 * the widget's x/y, because grid and snap write them too.
 */
QtObject {
    id: root

    required property Item widget

    // True once the pointer has travelled past the drag threshold.
    property bool movementActive: false
    // Ctrl held during a drag bypasses grid and snap for precise placement.
    // Tracked per pointer event because modifiers may change mid-gesture.
    property bool ctrlHeld: false

    property bool _pointerGestureReady: false
    property real _pressCanvasX: 0
    property real _pressCanvasY: 0
    property real _originX: 0
    property real _originY: 0
    property real _rawX: 0
    property real _rawY: 0

    // A Schmitt trigger: acquire close to a guide, release farther away.
    readonly property int snapEnter: 18
    readonly property int snapExit: 32
    readonly property int snapOrthogonalRange: 600
    readonly property int gridStep: {
        const canvas = root.widget.findCanvas(root.widget.parent);
        return Math.max(1, canvas ? canvas.alignmentGridStep : 10);
    }

    // One axis of grid and snap state. The grid anchor is the raw pointer
    // position at the last cell commit; see WidgetDragMath.advanceGrid.
    component Axis: QtObject {
        property bool snapLocked: false
        property real snapTarget: 0
        property real snapGuide: -1
        property real gridAnchor: 0
        property real gridValue: 0
    }
    readonly property Axis _axisX: Axis {}
    readonly property Axis _axisY: Axis {}

    function _minimum(horizontal) {
        return horizontal ? root.widget.dragMinimumX() : root.widget.dragMinimumY();
    }

    function _maximum(horizontal) {
        return horizontal ? root.widget.dragMaximumX() : root.widget.dragMaximumY();
    }

    function _gridMaximum(horizontal) {
        return WidgetDragMath.gridMaximum(root._minimum(horizontal), root._maximum(horizontal), root.gridStep);
    }

    function _anchorGrid(axis, raw, horizontal) {
        axis.gridAnchor = raw;
        axis.gridValue = WidgetDragMath.snapToGrid(raw, root.gridStep, root._minimum(horizontal), root._gridMaximum(horizontal));
    }

    function _releaseSnap(axis) {
        axis.snapLocked = false;
        axis.snapGuide = -1;
    }

    function setCtrlBypass(ctrlNow) {
        if (ctrlNow === root.ctrlHeld)
            return;
        root.ctrlHeld = ctrlNow;
        if (ctrlNow) {
            // Entering free placement: drop any active snap locks and guides.
            root._releaseSnap(root._axisX);
            root._releaseSnap(root._axisY);
        } else {
            // Re-anchor at the current raw position so resuming the grid does
            // not fling the widget across several cells.
            root._anchorGrid(root._axisX, root._rawX, true);
            root._anchorGrid(root._axisY, root._rawY, false);
        }
    }

    function _snapCandidate(raw, rawOrtho, horizontal) {
        const w = root.widget;
        const others = [];
        const model = w.widgetListModel;
        if (model) {
            const globalScale = Config.options.background.widgets.widgetsScale ?? 1.0;
            for (let i = 0; i < model.count; i++) {
                const other = model.get(i);
                if (w.widgetInstance && other.instanceId === w.widgetInstance.id)
                    continue;
                const entry = w.widgetSizes ? w.widgetSizes[other.instanceId || other.id] : undefined;
                const size = WidgetDragMath.resolveOtherSize(entry, other.scale, globalScale, w.width, w.height);
                others.push({
                    "x": other.widgetX,
                    "y": other.widgetY,
                    "width": size.width,
                    "height": size.height,
                    "scale": size.scale
                });
            }
        }
        const own = {
            "width": w.width,
            "height": w.height,
            "left": w.visualLeftOffset,
            "right": w.visualRightOffset,
            "top": w.visualTopOffset,
            "bottom": w.visualBottomOffset
        };
        const screenLength = horizontal ? w.scaledScreenWidth : w.scaledScreenHeight;
        const candidates = WidgetDragMath.snapCandidates(horizontal, raw, rawOrtho, own, others, screenLength, root.snapOrthogonalRange);
        return WidgetDragMath.nearestValidCandidate(candidates, root._minimum(horizontal), root._maximum(horizontal), root.snapEnter);
    }

    function _applyGridAndSnap(axis, raw, rawOrtho, horizontal) {
        const canvas = root.widget.findCanvas(root.widget.parent);
        const guideLine = horizontal ? "snapLineX" : "snapLineY";
        if (root.ctrlHeld) {
            // Precise placement: raw position only, no grid, no snap guides.
            if (canvas)
                canvas[guideLine] = -1;
            return raw;
        }
        let value = raw;
        if (Config.options.background.widgets.enableGrid ?? false) {
            const state = WidgetDragMath.advanceGrid(raw, axis.gridAnchor, axis.gridValue, root.gridStep, root._minimum(horizontal), root._gridMaximum(horizontal));
            axis.gridAnchor = state.anchor;
            axis.gridValue = state.value;
            value = axis.gridValue;
        }
        let snapped = false;

        if (Config.options.background.widgets.enableSnap ?? false) {
            if (axis.snapLocked && WidgetDragMath.shouldHoldSnap(raw, axis.snapTarget, root.snapExit)) {
                value = axis.snapTarget;
                snapped = true;
            } else {
                axis.snapLocked = false;
                const candidate = root._snapCandidate(raw, rawOrtho, horizontal);
                if (candidate) {
                    axis.snapLocked = true;
                    axis.snapTarget = candidate.target;
                    axis.snapGuide = candidate.guide;
                    value = candidate.target;
                    snapped = true;
                }
            }
        } else {
            axis.snapLocked = false;
        }

        if (canvas)
            canvas[guideLine] = snapped && root.widget.isDragging ? axis.snapGuide : -1;
        return value;
    }

    function begin(sceneX, sceneY, ctrl) {
        const w = root.widget;
        if (!w.draggable)
            return;
        const canvas = w.findCanvas(w.parent);
        if (!canvas)
            return;

        w._holdPlacement();

        const pointer = canvas.mapFromItem(null, sceneX, sceneY);
        root._pointerGestureReady = true;
        root.setCtrlBypass(Boolean(ctrl));
        root.movementActive = false;
        w.isDraggingOrSettling = true;
        root._pressCanvasX = pointer.x;
        root._pressCanvasY = pointer.y;
        root._originX = w.x;
        root._originY = w.y;
        root._rawX = w.x;
        root._rawY = w.y;

        root._releaseSnap(root._axisX);
        root._releaseSnap(root._axisY);
        root._anchorGrid(root._axisX, w.x, true);
        root._anchorGrid(root._axisY, w.y, false);
    }

    function move(sceneX, sceneY, ctrl) {
        const w = root.widget;
        if (!root._pointerGestureReady || !w.draggable)
            return;
        const canvas = w.findCanvas(w.parent);
        if (!canvas)
            return;

        const pointer = canvas.mapFromItem(null, sceneX, sceneY);
        const deltaX = pointer.x - root._pressCanvasX;
        const deltaY = pointer.y - root._pressCanvasY;

        if (!root.movementActive) {
            const distance = Math.sqrt(deltaX * deltaX + deltaY * deltaY);
            if (distance < w.drag.threshold)
                return;
            root.movementActive = true;
        }

        root._rawX = WidgetDragMath.clamp(root._originX + deltaX, w.dragMinimumX(), w.dragMaximumX());
        root._rawY = WidgetDragMath.clamp(root._originY + deltaY, w.dragMinimumY(), w.dragMaximumY());
        root.setCtrlBypass(Boolean(ctrl));
        w.x = root._applyGridAndSnap(root._axisX, root._rawX, root._rawY, true);
        w.y = root._applyGridAndSnap(root._axisY, root._rawY, root._rawX, false);
    }

    function end(ctrl) {
        const w = root.widget;
        root.setCtrlBypass(Boolean(ctrl));
        if (!root._pointerGestureReady) {
            w.isDraggingOrSettling = false;
            return;
        }
        if (w.isPreview || !root.movementActive) {
            root._pointerGestureReady = false;
            root.movementActive = false;
            w.isDraggingOrSettling = false;
            return;
        }

        const finalX = root._applyGridAndSnap(root._axisX, root._rawX, root._rawY, true);
        const finalY = root._applyGridAndSnap(root._axisY, root._rawY, root._rawX, false);
        w.x = finalX;
        w.y = finalY;

        const canvas = w.findCanvas(w.parent);
        if (canvas) {
            canvas.snapLineX = -1;
            canvas.snapLineY = -1;
        }
        w._commitPosition(finalX, finalY);

        root._pointerGestureReady = false;
        root.movementActive = false;
        w._settlePlacement();
    }

    function cancel() {
        const w = root.widget;
        if (root._pointerGestureReady && root.movementActive) {
            w.x = root._originX;
            w.y = root._originY;
        }
        root._pointerGestureReady = false;
        root.movementActive = false;
        w.isDraggingOrSettling = false;
    }
}
