import qs.modules.common
import qs.services
import QtQuick

/**
 * A corner card's place in a full-output window: fills the window and
 * gives `cardX`/`cardY`, the top left of a `cardWidth` x `cardHeight` card
 * in `corner`, past the edges and below anything newer in that corner
 * (CornerStack). The stack offset glides; the sidebar inset is followed
 * frame by frame, so the card moves with the sidebar rather than after it.
 * `bump()` takes the corner back, for new content in a card already shown.
 */
Item {
    id: root
    anchors.fill: parent

    required property string key
    property string corner: "top_right"
    property string screenName: ""
    property bool active: false
    property real cardWidth: 0
    property real cardHeight: 0

    readonly property bool atTop: root.corner.startsWith("top")
    readonly property bool atRight: root.corner.endsWith("right")
    readonly property real cardX: root.atRight
        ? root.width - CornerStack.edgeMargin(root.screenName, "right") - root.cardWidth
        : CornerStack.edgeMargin(root.screenName, "left")
    readonly property real cardY: root.atTop
        ? CornerStack.edgeMargin(root.screenName, "top") + root.stackOffset
        : root.height - CornerStack.edgeMargin(root.screenName, "bottom") - root.cardHeight - root.stackOffset
    // The corner the card grows out of.
    readonly property int origin: root.atTop ? (root.atRight ? Item.TopRight : Item.TopLeft) : (root.atRight ? Item.BottomRight : Item.BottomLeft)

    property int seq: 0
    property bool settled: false
    property real stackOffset: CornerStack.offsetFor(root.key)

    // Not on the way in: a card arriving takes its place, then gives way.
    Behavior on stackOffset {
        enabled: root.settled
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }

    function bump(): void {
        root.seq = CornerStack.nextSeq();
        root.push();
    }

    function push(): void {
        CornerStack.report(root.key, root.screenName, root.corner, root.active ? root.cardHeight : 0, root.seq);
    }

    onActiveChanged: {
        if (root.active) {
            root.settled = false;
            root.bump();
            Qt.callLater(() => root.settled = root.active);
        } else {
            root.push();
        }
    }
    onCardHeightChanged: root.push()
    onCornerChanged: root.push()
    onScreenNameChanged: root.push()
    Component.onCompleted: {
        if (root.active) {
            root.bump();
            Qt.callLater(() => root.settled = root.active);
        }
    }
    Component.onDestruction: CornerStack.withdraw(root.key)
}
