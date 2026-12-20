import qs.modules.common
import QtQuick

/**
 * A row's level (volume, battery), filled from its leading icon to the value. It never
 * shrinks below the icon zone, so its left corners always fit the row's and no row needs
 * a mask; near the end its right corners shrink with the row's, staying inside its curve.
 * Give it the row's left radii; put content in it (clip: true) to recolour what it covers.
 */
Rectangle {
    required property real rowWidth
    required property real zone
    required property real level
    required property real rowTopRight
    required property real rowBottomRight
    readonly property real seam: Appearance.rounding.verysmall

    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: zone + Math.max(0, rowWidth - zone) * Math.max(0, Math.min(1, level))
    topRightRadius: Math.max(seam, rowTopRight - (rowWidth - width))
    bottomRightRadius: Math.max(seam, rowBottomRight - (rowWidth - width))
}
