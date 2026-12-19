import qs.modules.common
import QtQuick

/**
 * M3 state layer: a film of the content colour over a control (DESIGN.md 3.1). One film at
 * a time, the strongest state winning: drag 0.16, press 0.10, focus 0.10, hover 0.08.
 * A single rectangle that only paints while a state is on, so it is cheap to put on
 * every input.
 */
Rectangle {
    id: root

    property bool hover: false
    // Not "focus": that is Item's own keyboard focus property.
    property bool focused: false
    property bool press: false
    property bool drag: false
    property color contentColor: Appearance.colors.colOnLayer1
    // A whole card under the pointer reads brighter than a control does at 0.08.
    property real hoverOpacity: 0.08

    color: contentColor
    opacity: drag ? 0.16 : (press || focused) ? 0.10 : hover ? hoverOpacity : 0
    visible: opacity > 0
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
}
