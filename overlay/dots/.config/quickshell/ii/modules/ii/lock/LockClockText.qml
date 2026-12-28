import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import "ClockStyles.js" as ClockStyles

/** The letters of one clock part: the part's own look, under the clock's settings, under the part's. */
StyledText {
    id: root

    required property var face
    required property var part
    property var edit: null
    property bool crisp: false

    readonly property var plain: ({ font: "", weight: 0, width: 0, roundness: -1, spacing: 0 })
    readonly property var conf: root.face.pristine ? root.plain : root.face.conf
    readonly property string role: ClockStyles.get(root.part, "font")
    readonly property string chosen: root.edit?.font || root.conf.font
    readonly property int fontPixels: Math.max(1, Math.round((root.edit?.size || (root.part.s ?? 40)) * root.face.unit))
    readonly property int letterWeight: root.edit?.weight || root.conf.weight || ClockStyles.get(root.part, "w")

    textFormat: Text.PlainText
    // Distance-field glyphs turn polygonal at this size. Curves stay smooth, but for an edge
    // that comes out of another stroke, as the 9's leg; bitmaps are smooth, but only unscaled.
    renderType: root.crisp ? Text.NativeRendering : Text.CurveRendering
    // The digits' middle, from the top: parts are placed by it, whatever air a font adds.
    readonly property real middle: root.baselineOffset + digit.tightBoundingRect.y + digit.tightBoundingRect.height / 2
    readonly property real inkHeight: digit.tightBoundingRect.height * 1.2
    TextMetrics {
        id: digit
        font: root.font
        text: "0"
    }
    font {
        family: root.chosen !== "" ? root.chosen : root.role === "mono" ? Appearance.font.family.monospace
            : root.role === "expressive" ? Appearance.font.family.expressive : Appearance.font.family.title
        pixelSize: root.fontPixels
        letterSpacing: (ClockStyles.get(root.part, "sp") + root.conf.spacing) * root.fontPixels
        features: ({ "tnum": 1 })
        // One or the other: a font without axes only knows its weights.
        weight: root.chosen !== "" && root.chosen !== Appearance.font.family.title ? root.letterWeight : Font.Normal
        variableAxes: ({
            "wght": root.letterWeight,
            "wdth": root.conf.width || ClockStyles.get(root.part, "wd"),
            "ROND": root.conf.roundness >= 0 ? root.conf.roundness : ClockStyles.get(root.part, "r")
        })
    }
}
