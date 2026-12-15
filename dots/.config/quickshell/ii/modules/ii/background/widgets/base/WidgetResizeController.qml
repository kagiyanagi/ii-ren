import QtQuick
import qs.modules.common
import "../WidgetDragMath.js" as WidgetDragMath

/*
 * The corner-grip resize of one AbstractBackgroundWidget. The widget follows
 * the grip live, but nothing is persisted until release: the Item.scale path
 * rides `liveScaleOverride`, and only commit() ever writes the config.
 * Uniform by design: widgets are drawn for one aspect ratio, so the grip
 * carries a single factor and never stretches one axis on its own.
 */
QtObject {
    id: root

    required property Item widget

    // Path selection is consumer-based, not declaration-based: sections like
    // clock_nothing declare `widgetSize` while their layout ignores it. Only
    // widgets whose contentScale derives from the key follow the slider path.
    readonly property var _widgetSizeConsumers: ({
        "at_a_glance": true,
        "circle_pointer_clock": true, "circular_media": true,
        "clock_expressive_card": true, "clock_flex": true,
        "clock_hori": true, "compact_media": true, "concentric_clock": true,
        "media_cd": true, "month_clock": true,
        "photo_1x1": true, "resource_cpu_pill": true, "resource_disk_pill": true,
        "resource_fill_cards": true, "resource_nothing_cpu": true,
        "resource_nothing_disk": true, "resource_nothing_ram": true,
        "resource_ram_pill": true, "scallop_dot_clock": true,
        "scallop_number_clock": true,
        "triple_ring_clock": true, "wearos_arc_clock": true
    })
    readonly property var scaleSection: Config.options.background.widgets[root.widget.configEntryName] ?? null
    readonly property bool usesWidgetSizeKey: root.scaleSection !== null && root.scaleSection.widgetSize !== undefined
        && root._widgetSizeConsumers[root.widget.configEntryName] === true
    // `widgetSize` lives on the widget type's config section, so it cannot hold
    // one value per surface. On the lock screen those widgets resize through the
    // per-instance factor instead, layered over the desktop size.
    readonly property bool widgetSizeKeyActive: root.usesWidgetSizeKey && !root.widget.usingLockScale

    // >0 only while a gesture runs on the Item.scale path; never touches config.
    property real liveScaleOverride: 0
    // >0 only while a gesture runs. Drives the readout.
    property real previewScale: 0
    readonly property bool previewActive: root.previewScale > 0
    readonly property int previewPercent: Math.round(root.previewScale * 100)

    property bool active: false
    property real _startScale: 1 // factor, not percent
    property real _startDist: 1
    property point _anchor: Qt.point(0, 0) // frame-space widget top-left at press
    property real _minScale: 0.5
    property real _maxScale: 2
    property real _startX: 0
    property real _startY: 0
    property real _startW: 0
    property real _startH: 0
    property bool _moved: false
    property bool _freeStep: false // Shift: skip the 5% quantisation

    readonly property real _step: 0.05
    readonly property real _detent: 0.03 // magnetic pull back to 100%

    function currentScaleFactor() {
        if (root.widgetSizeKeyActive)
            return (root.scaleSection !== null ? (root.scaleSection.widgetSize ?? 100) : 100) / 100;
        return root.widget._persistedInstanceScale;
    }

    function _pinPosition(scaleDelta) {
        const w = root.widget;
        w.x = WidgetDragMath.clamp(WidgetDragMath.pinnedOrigin(root._startX, root._startW, scaleDelta), w.dragMinimumX(), w.dragMaximumX());
        w.y = WidgetDragMath.clamp(WidgetDragMath.pinnedOrigin(root._startY, root._startH, scaleDelta), w.dragMinimumY(), w.dragMaximumY());
    }

    function _pinPositionUnscaled() {
        const w = root.widget;
        w.x = WidgetDragMath.clamp(root._startX, w.dragMinimumX(), w.dragMaximumX());
        w.y = WidgetDragMath.clamp(root._startY, w.dragMinimumY(), w.dragMaximumY());
    }

    function _rememberStart() {
        const w = root.widget;
        root._startX = w.x;
        root._startY = w.y;
        root._startW = w.width;
        root._startH = w.height;
    }

    // Anchored at the widget's top-left in frame space, so dragging the
    // bottom-right corner grows it down and right without moving the top-left.
    function begin(sceneX, sceneY, shift) {
        const w = root.widget;
        const canvas = w.findCanvas(w.parent);
        const frame = canvas ?? w;
        const p = frame.mapFromItem(null, sceneX, sceneY);
        const anchor = frame === w ? Qt.point(0, 0) : w.mapToItem(frame, 0, 0);
        root._anchor = anchor;
        root._startDist = Math.max(1, Math.hypot(p.x - anchor.x, p.y - anchor.y));
        root._startScale = root.currentScaleFactor();
        root._minScale = 0.5;
        // Never let a widgetSize widget outgrow its monitor.
        root._maxScale = root.widgetSizeKeyActive
            ? WidgetDragMath.maxScaleOnScreen(w.scaledScreenWidth, w.scaledScreenHeight, w.width, w.height, root._startScale, 0.5, 2)
            : 2;
        root._rememberStart();
        root.active = true;
        root._moved = false;
        root._freeStep = Boolean(shift);
        root.previewScale = root._startScale;
        w.isDraggingOrSettling = true;
        w._holdPlacement();
    }

    function update(sceneX, sceneY, shift) {
        if (!root.active)
            return;
        const w = root.widget;
        root._moved = true;
        root._freeStep = Boolean(shift);
        const canvas = w.findCanvas(w.parent);
        const frame = canvas ?? w;
        const p = frame.mapFromItem(null, sceneX, sceneY);
        const dist = Math.max(1, Math.hypot(p.x - root._anchor.x, p.y - root._anchor.y));
        root.previewScale = WidgetDragMath.quantiseScale(root._startScale * (dist / root._startDist),
            root._minScale, root._maxScale, root._freeStep, root._step, root._detent);
        root.applyLive();
    }

    // Live, but visual only.
    function applyLive() {
        if (root.widgetSizeKeyActive) {
            if (root.scaleSection === null || root.scaleSection.widgetSize === undefined)
                return;
            root.scaleSection.widgetSize = Math.round(root.previewScale * 100);
            root._pinPositionUnscaled();
        } else {
            root.liveScaleOverride = root.previewScale;
            root._pinPosition(root.previewScale - root._startScale);
        }
    }

    // Single commit point for both the grip release and the double-click reset.
    function commit(factor) {
        const w = root.widget;
        const target = WidgetDragMath.clamp(factor, 0.5, 2);
        if (root.widgetSizeKeyActive) {
            if (root.scaleSection === null || root.scaleSection.widgetSize === undefined)
                return;
            root.scaleSection.widgetSize = Math.round(target * 100);
            root._pinPositionUnscaled();
        } else {
            if (w.isPreview || w.widgetInstance === null)
                return;
            const rounded = Math.round(target * 100) / 100;
            Config.updateWidgetScale(w.widgetInstance.id, rounded, w.usingLockScale);
            // Write the role directly too, so the scale binding re-evaluates even
            // if the config resync hiccups - into the surface being resized.
            if (w.usingLockScale) {
                if ((w.widgetInstance.lockScale ?? -1) !== rounded)
                    w.widgetInstance.lockScale = rounded;
            } else if ((w.widgetInstance.scale ?? -1) !== rounded) {
                w.widgetInstance.scale = rounded;
            }
            root._pinPosition(rounded - root._startScale);
        }
        w._commitPosition(w.x, w.y);
    }

    function reset() {
        root.active = false;
        root.previewScale = 0;
        root._rememberStart();
        root._startScale = root.currentScaleFactor();
        root.commit(1.0);
        // Cleared only after the commit, so the scale binding never falls back
        // to the stale pre-resize value for a frame.
        root.liveScaleOverride = 0;
        root.widget.isDraggingOrSettling = false;
    }

    function end() {
        if (!root.active)
            return;
        root.active = false;
        // A click without travel never entered update(): committing the untouched
        // preview would rewrite the same value and fight the double-click reset.
        if (root._moved && root.previewScale > 0)
            root.commit(root.previewScale);
        root.previewScale = 0;
        root.liveScaleOverride = 0;
        root.widget._settlePlacement();
    }
}
