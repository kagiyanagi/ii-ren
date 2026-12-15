// Pure geometry behind desktop widget drag, snap, resize and lock-screen
// centring. No QML here, so WidgetDragMath.test.js runs it under node.

function clamp(value, minimum, maximum) {
    return Math.max(minimum, Math.min(value, maximum));
}

// ── Grid ─────────────────────────────────────────────────────────────────────

// The last grid line inside [minimum, maximum], counted from minimum.
function gridMaximum(minimum, maximum, step) {
    return minimum + Math.floor((maximum - minimum) / step) * step;
}

function snapToGrid(value, step, minimum, maximum) {
    return clamp(Math.round(value / step) * step, minimum, maximum);
}

// Anchor tracking: a new cell is committed only once the raw pointer has moved a
// whole step from where the last commit happened, so jitter at a cell boundary
// cannot flip between two cells.
function advanceGrid(rawValue, anchor, gridValue, step, minimum, maximum) {
    const delta = rawValue - anchor;
    let steps = 0;

    if (delta >= step) {
        steps = Math.floor(delta / step);
    } else if (delta <= -step) {
        steps = Math.ceil(delta / step);
    }

    if (steps === 0) {
        return {
            "anchor": anchor,
            "value": gridValue
        };
    }

    return {
        "anchor": anchor + steps * step,
        "value": clamp(gridValue + steps * step, minimum, maximum)
    };
}

// ── Snap ─────────────────────────────────────────────────────────────────────

function shouldHoldSnap(rawValue, snapTarget, releaseThreshold) {
    return Math.abs(rawValue - snapTarget) <= releaseThreshold;
}

// Another widget's size for snapping: its registered size where it has one, the
// dragged widget's own where it does not, and its model scale as a last resort.
function resolveOtherSize(entry, modelScale, globalScale, fallbackWidth, fallbackHeight) {
    let width = fallbackWidth;
    let height = fallbackHeight;
    let scale = 1.0;
    if (entry) {
        if (entry.width > 0)
            width = entry.width;
        if (entry.height > 0)
            height = entry.height;
        if (entry.scale > 0)
            scale = entry.scale;
        else if (modelScale !== undefined && modelScale > 0)
            scale = modelScale * globalScale;
    } else if (modelScale !== undefined && modelScale > 0) {
        scale = modelScale * globalScale;
    }
    return {
        "width": width,
        "height": height,
        "scale": scale
    };
}

// Snap targets on one axis, edge to edge on visual (scaled) edges against every
// other widget within orthogonalRange, then the screen's centre line. own: size
// plus visual edge offsets {left, right, top, bottom}; others: [{x, y, width, height, scale}].
function snapCandidates(horizontal, raw, rawOrtho, own, others, screenLength, orthogonalRange) {
    const leadOffset = horizontal ? own.left : own.top;
    const trailOffset = horizontal ? own.right : own.bottom;
    const length = horizontal ? "width" : "height";
    const orthoLength = horizontal ? "height" : "width";
    const start = horizontal ? "x" : "y";
    const orthoStart = horizontal ? "y" : "x";
    const candidates = [];
    const push = (target, guide) => candidates.push({
        "target": target,
        "guide": guide,
        "distance": Math.abs(raw - target)
    });

    const ownOrthoCentre = rawOrtho + own[orthoLength] / 2;
    for (let i = 0; i < others.length; i++) {
        const other = others[i];
        const otherOrthoCentre = other[orthoStart] + other[orthoLength] / 2;
        if (Math.abs(ownOrthoCentre - otherOrthoCentre) >= orthogonalRange)
            continue;
        const lead = other[start] + other[length] * (1 - other.scale) / 2;
        const trail = other[start] + other[length] * (1 + other.scale) / 2;
        push(lead - leadOffset, lead);
        push(trail - trailOffset, trail);
        push(trail - leadOffset, trail);
        push(lead - trailOffset, lead);
    }

    const centre = screenLength / 2;
    push(centre - own[length] / 2, centre);
    return candidates;
}

function nearestValidCandidate(candidates, minimum, maximum, enterThreshold) {
    let nearest = null;

    for (let i = 0; i < candidates.length; i++) {
        const candidate = candidates[i];
        if (!candidate || !Number.isFinite(candidate.target) || !Number.isFinite(candidate.distance))
            continue;
        if (candidate.target < minimum || candidate.target > maximum)
            continue;
        if (candidate.distance > enterThreshold)
            continue;
        if (nearest === null || candidate.distance < nearest.distance)
            nearest = candidate;
    }

    return nearest;
}

// ── Resize ───────────────────────────────────────────────────────────────────

// freeStep (Shift) rounds to 1%; otherwise 5% steps with a magnetic detent at 100%.
function quantiseScale(raw, minimum, maximum, freeStep, step, detent) {
    const value = clamp(raw, minimum, maximum);
    if (freeStep)
        return Math.round(value * 100) / 100;
    if (Math.abs(value - 1) <= detent)
        return 1;
    return clamp(Math.round(value / step) * step, minimum, maximum);
}

// Item.scale grows around the centre; moving the origin by half the growth keeps
// the visual top-left where it was.
function pinnedOrigin(start, length, scaleDelta) {
    return start + length * scaleDelta / 2;
}

// The largest factor that still fits the screen, from a widget currently drawn
// at `currentScale`, kept within [minimum, maximum].
function maxScaleOnScreen(screenWidth, screenHeight, width, height, currentScale, minimum, maximum) {
    const byWidth = (screenWidth / Math.max(1, width)) * currentScale;
    const byHeight = (screenHeight / Math.max(1, height)) * currentScale;
    return Math.max(minimum, Math.min(maximum, byWidth, byHeight));
}

// ── Lock-screen centring ─────────────────────────────────────────────────────

// A member's drawn length along one axis, from the shared size map entry.
function drawnLength(size, axis, fallback) {
    return (size && size[axis] > 0) ? (size[axis] * (size.scale || 1.0)) : fallback;
}

// Where member `index` of a centred row or column sits, relative to the spot it
// would take alone at the screen's centre.
function centeredGroupOffset(lengths, index, spacing, ownLength) {
    if (lengths.length <= 1)
        return 0;
    let total = 0;
    for (let i = 0; i < lengths.length; i++)
        total += lengths[i];
    total += (lengths.length - 1) * spacing;
    let position = 0;
    for (let i = 0; i < index; i++)
        position += lengths[i] + spacing;
    return position - (total - ownLength) / 2;
}

// The offset along one axis: zero unless the group is laid out along it
// (`alignment` is lock.centerAlignment; empty or absent means horizontal).
function centeredOffset(horizontal, alignment, members, sizes, index, spacing, ownLength) {
    if (members.length <= 1)
        return 0;
    const along = horizontal
        ? (alignment === "horizontal" || alignment === undefined || alignment === "")
        : alignment === "vertical";
    if (!along)
        return 0;
    const axis = horizontal ? "width" : "height";
    const lengths = [];
    for (let i = 0; i < members.length; i++) {
        const id = members[i].instanceId || members[i].id;
        lengths.push(drawnLength(sizes[id], axis, ownLength));
    }
    return centeredGroupOffset(lengths, index, spacing, ownLength);
}

if (typeof module !== "undefined") {
    module.exports = {
        advanceGrid,
        centeredGroupOffset,
        centeredOffset,
        clamp,
        drawnLength,
        gridMaximum,
        maxScaleOnScreen,
        nearestValidCandidate,
        pinnedOrigin,
        quantiseScale,
        resolveOtherSize,
        shouldHoldSnap,
        snapCandidates,
        snapToGrid
    };
}
