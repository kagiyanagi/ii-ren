pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The transcript, for the tab and for the Assist overlay. It stays on the end as a reply comes
 * in. The reader takes that away by scrolling back and gets it again at the end: decided from
 * what the reader did, never from where the view is, as a view that measures its rows moves
 * itself and `atYEnd` with it.
 */
StyledListView {
    id: root

    property bool followingEnd: true
    property string searchQuery: ""
    /** The row the search has stepped to, or -1. */
    property int searchRow: -1
    property bool canRun: true
    property bool canEdit: true

    // The rows the list shows. A search counts in these, not in AgentService.messageIDs.
    readonly property var visibleIds: AgentService.messageIDs.filter(id => AgentService.messageByID[id]?.visibleToUser ?? true)

    /** Exact only while the last row is built: the rest count at the average height. */
    readonly property real endY: root.maxY

    spacing: ClockStyle.gapLarge
    // A turn plays its own arrival, and the rows below one that grows must not chase it.
    animateAppearance: false
    clip: true
    footer: Item { // Clear of the edge's fade, at the end
        implicitHeight: ClockStyle.gap
    }
    model: ScriptModel {
        values: root.visibleIds
    }
    delegate: AgentMessage {
        required property var modelData
        required property int index
        messageData: AgentService.messageByID[modelData] ?? null
        messageId: modelData
        searchQuery: root.searchQuery
        searchCurrent: root.searchQuery.length > 0 && index === root.searchRow
        canRun: root.canRun
        canEdit: root.canEdit
    }

    /*
     * Every turn built, so the scroll bar is measured and not guessed: a view sizes the rows it
     * has not built at the average of those it has, and with one reply of 12000px among turns
     * of 100 the handle ran backwards. A page a frame, never at once; again for each chat.
     */
    cacheBuffer: 0
    onCountChanged: if (root.count === 0) {
        root.cacheBuffer = 0;
        root.followingEnd = true;
    }
    FrameAnimation {
        running: root.visible && root.count > 0 && root.cacheBuffer < root.contentHeight + root.height
        onTriggered: root.cacheBuffer += Math.max(1, root.height)
    }

    /**
     * The end at the bottom of the view, at once. By item, and only once the last row is built:
     * positionViewAtEnd() on one that is not throws every row away and rebuilds them around a
     * guess. An end that is not built is walked to, a page a frame.
     */
    function jumpToEnd(): void {
        root.followingEnd = true;
        root._wheelScrolling = false;
        if (root.count === 0)
            return;
        if (root.itemAtIndex(root.count - 1)) {
            endWalk.running = false;
            root.positionViewAtEnd();
        } else if (!endWalk.running) {
            if (root.endY - root.contentY > root.height * 2)
                root.contentY = root.endY - root.height * 2;
            endWalk.running = true;
        }
    }

    /** The reader's own page up or down. */
    function scrollPage(direction: int): void {
        root._wheelScrolling = false;
        const y = root.contentY + direction * root.height / 2;
        root.contentY = Math.max(root.minY, Math.min(root.endY, y));
        root.followingEnd = y >= root.endY;
    }

    function showRow(row: int): void {
        root.followingEnd = false;
        root._wheelScrolling = false;
        root.positionViewAtIndex(row, ListView.Contain);
    }

    FrameAnimation {
        id: endWalk
        onTriggered: {
            if (!root.followingEnd || root.count === 0) {
                running = false;
                return;
            }
            if (root.itemAtIndex(root.count - 1)) {
                running = false;
                root.jumpToEnd();
                return;
            }
            const y = Math.min(root.contentY + root.height, root.endY);
            // Parked on the estimate: the next growth pins and walks again.
            if (Math.abs(y - root.contentY) < 1) {
                running = false;
                return;
            }
            root.contentY = y;
        }
    }

    // Not gated on `atYEnd`: this comes before Flickable updates it.
    onContentHeightChanged: if (root.followingEnd) Qt.callLater(root.settle)
    // The strips under the list take from its height, and the end goes with it.
    onHeightChanged: if (root.followingEnd) Qt.callLater(root.settle)
    function settle(): void {
        if (root.followingEnd)
            root.jumpToEnd();
    }

    // A drag or a flick is the reader's hand; a wheel says where it is going itself.
    onMovementStarted: root.followingEnd = false
    onMovementEnded: if (root.atYEnd) root.followingEnd = true
    onUserScrolled: (targetY, maxY) => root.followingEnd = targetY >= maxY - 1

    readonly property bool barHeld: root.ScrollBar.vertical?.pressed ?? false
    onBarHeldChanged: root.followingEnd = root.barHeld ? root.followingEnd && root.atYEnd : root.atYEnd
}
