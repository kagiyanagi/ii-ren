pragma Singleton
import Quickshell

/**
 * Where a cut-out of the user's own sits on a wallpaper, as arithmetic.
 *
 * A placement is { x, y, zoom, angle, flip }: the cut-out's centre as a share of the
 * wallpaper's own width and height, its size where 1 just fits inside the wallpaper, its
 * turn in degrees clockwise, and mirrored or not. All of it is relative to the picture, so
 * it holds on every screen and through the wallpaper's own zoom and turn. The defaults lay a
 * cut-out made from the same wallpaper exactly over it.
 */
Singleton {
    id: root

    readonly property real zoomMin: 0.05
    readonly property real zoomMax: 5

    function finite(value, fallback) {
        const n = Number(value);
        return value !== null && value !== "" && isFinite(n) ? n : fallback;
    }
    function clamp(value, low, high) {
        return Math.max(low, Math.min(high, value));
    }
    // -180..180, a whole turn being none.
    function turn(angle) {
        const a = root.finite(angle, 0) % 360;
        return a > 180 ? a - 360 : a <= -180 ? a + 360 : a;
    }
    function normalize(p) {
        return {
            "x": root.clamp(root.finite(p?.x, 0.5), 0, 1),
            "y": root.clamp(root.finite(p?.y, 0.5), 0, 1),
            "zoom": root.clamp(root.finite(p?.zoom, 1), root.zoomMin, root.zoomMax),
            "angle": root.turn(p?.angle),
            "flip": p?.flip === true
        };
    }
    function equal(a, b) {
        const p = root.normalize(a);
        const q = root.normalize(b);
        return Math.abs(p.x - q.x) < 0.0005 && Math.abs(p.y - q.y) < 0.0005 && Math.abs(p.zoom - q.zoom) < 0.0005
            && Math.abs(root.turn(p.angle - q.angle)) < 0.05 && p.flip === q.flip;
    }
    function isDefault(p) {
        return root.equal(p, null);
    }

    // The whole wallpaper in the frame it covers: some of it hangs over the edges.
    function picture(frameWidth, frameHeight, fileWidth, fileHeight) {
        const cover = Math.max(frameWidth / Math.max(1, fileWidth), frameHeight / Math.max(1, fileHeight));
        const width = fileWidth * cover;
        const height = fileHeight * cover;
        return {
            "x": (frameWidth - width) / 2,
            "y": (frameHeight - height) / 2,
            "width": width,
            "height": height
        };
    }
    // The cut-out's box before its turn; `aspect` is its width over its height.
    function box(p, pic, aspect) {
        const height = Math.min(pic.height, pic.width / Math.max(0.01, aspect)) * p.zoom;
        const width = height * aspect;
        return {
            "x": pic.x + pic.width * p.x - width / 2,
            "y": pic.y + pic.height * p.y - height / 2,
            "width": width,
            "height": height
        };
    }
    // Resized about a point of the frame, which keeps what it is on.
    function zoomAt(p, pic, zoom, px, py) {
        const from = root.normalize(p);
        const to = root.clamp(zoom, root.zoomMin, root.zoomMax);
        const ratio = to / from.zoom;
        const ax = (px - pic.x) / Math.max(1, pic.width);
        const ay = (py - pic.y) / Math.max(1, pic.height);
        return root.normalize(Object.assign({}, from, {
            "zoom": to,
            "x": ax + (from.x - ax) * ratio,
            "y": ay + (from.y - ay) * ratio
        }));
    }
}
