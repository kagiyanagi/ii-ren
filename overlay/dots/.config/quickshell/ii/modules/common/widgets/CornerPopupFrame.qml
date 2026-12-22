import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * Hosts a corner popup's content in a full-output PanelWindow: places it
 * with a CornerSlot and lets it be swiped away either way (SwipeToDismiss).
 * `inset` is the content's own margin around its card (shadow room), so
 * the card, not the margin, lines up with the edges and the stack. Mask the
 * window with `maskItem`: it holds the card's geometry, untransformed.
 *
 *     mask: Region { item: frame.maskItem }
 *     CornerPopupFrame { id: frame; key: "x"; ...; SomeContent {} }
 */
Item {
    id: root
    anchors.fill: parent

    required property string key
    property string corner: "top_right"
    property string screenName: ""
    property bool active: true
    property real inset: 0
    property real cardWidth: 0
    property real cardHeight: 0
    // Off while the content has a drag of its own under way.
    property bool swipeEnabled: true

    readonly property Item maskItem: maskProxy
    readonly property int origin: slot.origin
    readonly property bool atRight: slot.atRight
    readonly property bool atTop: slot.atTop
    readonly property CornerSlot slot: slot
    default property alias content: holder.data
    signal dismissed()

    function reset(): void {
        swipe.reset();
        holder.opacity = 1;
    }

    CornerSlot {
        id: slot
        key: root.key
        corner: root.corner
        screenName: root.screenName
        active: root.active
        cardWidth: root.cardWidth
        cardHeight: root.cardHeight
    }

    Item {
        id: maskProxy
        x: slot.cardX
        y: slot.cardY
        width: root.cardWidth
        height: root.cardHeight
    }

    Item {
        id: holder
        x: slot.cardX - root.inset
        y: slot.cardY - root.inset
        width: root.cardWidth + root.inset * 2
        height: root.cardHeight + root.inset * 2
        transform: Translate {
            x: swipe.offset
        }

        // Under the content: a DragHandler laid over it takes the press from
        // every MouseArea beneath, so its buttons never click. Underneath, it
        // still swipes from anywhere on the card, buttons included.
        SwipeToDismiss {
            id: swipe
            z: -1
            enabled: root.swipeEnabled
            onDismissed: root.dismissed()
        }
    }
}
