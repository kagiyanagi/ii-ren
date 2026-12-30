import QtQuick
import QtQuick.Shapes
import qs.modules.common
import qs.services

/**
 * The music as a soft wave rising from the bottom of a rounded card. The outline follows the
 * card's corners itself, so it needs no mask or layer; with nothing to draw it draws nothing.
 */
Item {
    id: root

    property bool live: true
    property real radius: 0
    property color color: Appearance.colors.colPrimary
    // The tallest the wave gets, as a share of the card.
    property real reach: 0.8
    readonly property int samples: 48

    AudioTap {
        id: tap
        wanted: root.live && root.visible
    }

    // How far the card's corner has cut in at `x`.
    function cornerInset(x: real): real {
        const r = Math.min(root.radius, root.height / 2, root.width / 2);
        const d = Math.min(x, root.width - x);
        return d >= r ? 0 : r - Math.sqrt(Math.max(0, r * r - (r - d) * (r - d)));
    }
    // Between two bands on a cosine, so that 32 of them read as one curve.
    function levelAt(t: real): real {
        const bands = AudioBands.bands;
        const at = t * (bands.length - 1);
        const i = Math.floor(at);
        const mix = (1 - Math.cos((at - i) * Math.PI)) / 2;
        const next = Math.min(bands.length - 1, i + 1);
        return bands[i] * (1 - mix) + bands[next] * mix;
    }

    readonly property var outline: {
        const w = root.width;
        const h = root.height;
        if (!tap.active || w <= 0 || h <= 0 || AudioBands.bands.length < 2)
            return [];
        const top = [];
        const bottom = [];
        for (let i = 0; i <= root.samples; i++) {
            const t = i / root.samples;
            const inset = root.cornerInset(t * w);
            const floor = h - inset;
            const rise = root.levelAt(t) * Math.sin(t * Math.PI) * h * root.reach;
            top.push(Qt.point(t * w, Math.max(inset, floor - rise)));
            bottom.unshift(Qt.point(t * w, floor));
        }
        return top.concat(bottom);
    }

    opacity: root.outline.length > 0 ? 1 : 0
    Behavior on opacity {
        enabled: !Appearance.reducedMotion
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: root.color
            PathPolyline {
                path: root.outline
            }
        }
    }
}
