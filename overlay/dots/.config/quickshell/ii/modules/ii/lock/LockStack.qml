pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/**
 * The lock screen's cards: what is playing, then the notifications, each the shell's
 * own popup card (NotificationGroup) in its `locked` form. `lock.notifications` says
 * which ones come through and how much they tell.
 *
 * The stack is centred, but holds its top still while a card is open or the pointer is
 * on it: a card grows down, and past the room there is the list scrolls.
 */
FocusScope {
    id: root

    // Example notifications for a preview; null = the real ones.
    property var sampleList: null
    // Edit Mode: with no card of its own yet, two examples show where the cards will be.
    property bool showExamples: false
    property bool alignLeft: false
    // The room it may take, and where its middle goes while nothing holds it.
    property real availableTop: 0
    property real availableBottom: 0
    property bool centered: true
    // Put somewhere by hand: its top there, kept inside the room.
    property bool placed: false
    property real placedY: 0
    // In the hand of Edit Mode: it goes where the pointer does, at the size it was picked up.
    property bool carried: false
    property real carriedY: 0
    property real carriedListHeight: 0
    function pickUp(): void {
        root.carriedListHeight = list.height;
    }

    readonly property var conf: Config.options.lock.notifications
    readonly property real zoom: root.conf.zoomPercent / 100
    readonly property bool mediaShown: (Config.options.lock.nowPlaying ?? true) && MprisController.activePlayer !== null
    readonly property bool populated: root.mediaShown || root.filtered.length > 0

    // ── Which notifications ─────────────────────────────────────────────────
    property double lockTime: 0
    Component.onCompleted: root.lockTime = Date.now()

    readonly property string criticalUrgency: NotificationUrgency.Critical.toString()
    readonly property string lowUrgency: NotificationUrgency.Low.toString()
    // A preview's samples pass the same rules, minus "only since lock", which they would always fail.
    readonly property var filtered: {
        if (!root.conf.enable)
            return [];
        const cards = root.passing(root.sampleList ?? Notifications.list ?? [], root.sampleList === null);
        return cards.length > 0 || !root.showExamples || root.mediaShown ? cards : root.examples;
    }
    readonly property var examples: !root.showExamples ? [] : [
        root.example(1, Translation.tr("Messages"), Translation.tr("A notification"), Translation.tr("This is where they will be")),
        root.example(2, Translation.tr("Calendar"), Translation.tr("Another one"), Translation.tr("Drag them anywhere"))
    ]
    function example(index: int, appName: string, summary: string, body: string): var {
        return { "notificationId": -index, "appName": appName, "appIcon": "", "image": "", "summary": summary, "body": body,
            "time": Date.now() - index * 60000, "urgency": "normal", "isTransient": false };
    }
    function passing(list: var, real: bool): var {
        return Array.from(list).filter(notif => {
            if (!notif || (real && root.conf.onlySinceLock && notif.time < root.lockTime))
                return false;
            if (root.conf.filters.skipTransient && notif.isTransient)
                return false;
            if (root.conf.filters.skipLowUrgency && notif.urgency === root.lowUrgency)
                return false;
            const appName = notif.appName.toLowerCase();
            if (root.conf.neverShowApps.some(app => app.toLowerCase() === appName))
                return false;
            return root.conf.defaultPolicy !== "hide" || root.conf.alwaysShowApps.some(app => app.toLowerCase() === appName);
        });
    }
    function tellsAll(notif): bool {
        return root.conf.privacy === "full"
            || (root.conf.filters.criticalOverride === "full" && notif.urgency === root.criticalUrgency);
    }
    readonly property var concealed: root.filtered.filter(notif => !root.tellsAll(notif))

    readonly property var groups: {
        const groups = Notifications.groupsForList(root.filtered.filter(notif => root.tellsAll(notif)), true);
        if (root.conf.privacy !== "redacted")
            return groups;
        // One card per app that says how many wait, never what they say.
        const hidden = Notifications.groupsForList(root.concealed.map(notif => ({
            "notificationId": notif.notificationId,
            "appName": notif.appName,
            "appIcon": notif.appIcon,
            "summary": "-",
            "time": notif.time
        })), true);
        for (const app of Object.keys(hidden)) {
            const waiting = hidden[app].notifications;
            const newest = waiting[waiting.length - 1];
            groups[`${app} · concealed`] = Object.assign({}, hidden[app], {
                "ids": waiting.map(notif => notif.notificationId),
                "notifications": [Object.assign({}, newest, {
                    "summary": waiting.length === 1 ? Translation.tr("1 new notification")
                        : Translation.tr("%1 new notifications").arg(waiting.length)
                })]
            });
        }
        return groups;
    }
    readonly property var allNames: Notifications.appNameListForGroups(root.groups)
    readonly property var names: root.allNames.slice(0, root.conf.maxShown)
    readonly property int overflow: root.allNames.length - root.names.length
    readonly property int countOnly: root.conf.privacy === "countOnly" ? root.concealed.length : 0

    // ── Where it stands ─────────────────────────────────────────────────────
    readonly property real gap: 8
    readonly property real listTop: root.mediaShown ? media.implicitHeight + root.gap : 0
    readonly property real footerHeight: footer.visible ? footer.implicitHeight + root.gap : 0
    readonly property real naturalHeight: root.listTop + list.contentHeight + root.footerHeight
    readonly property real room: Math.max(0, root.availableBottom - root.availableTop)

    property int openCards: 0
    readonly property bool held: hover.hovered || root.openCards > 0
    property real settledHeight: 0
    // Until the first cards are laid out it follows them; after that it moves once they rest.
    property bool settled: false
    onPopulatedChanged: if (!root.populated) root.settled = false
    onNaturalHeightChanged: {
        if (!root.settled)
            root.settledHeight = root.naturalHeight;
        settleTimer.restart();
    }
    onHeldChanged: settleTimer.restart()
    Timer {
        id: settleTimer
        interval: Appearance.animation.elementMoveFast.duration
        onTriggered: {
            if (root.held)
                return;
            root.settledHeight = root.naturalHeight;
            root.settled = true;
        }
    }

    width: Appearance.sizes.notificationPopupWidth * root.zoom
    height: root.listTop + list.height + root.footerHeight
    y: root.carried ? root.carriedY
        : root.placed ? Math.max(root.availableTop, Math.min(root.placedY, root.availableBottom - root.settledHeight))
        : root.availableTop + (root.centered ? Math.max(0, (root.room - root.settledHeight) / 2) : 0)
    Behavior on y {
        enabled: root.settled && !root.carried
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }

    HoverHandler {
        id: hover
    }

    LockMediaCard {
        id: media
        width: parent.width
        zoom: root.zoom
        // Set in the binding: a Behavior reads its spec when the write happens.
        property QtObject fadeSpec: Appearance.animation.elementMoveFast
        opacity: {
            media.fadeSpec = root.mediaShown ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
            return root.mediaShown ? 1 : 0;
        }
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation {
                duration: media.fadeSpec.duration
                easing.type: media.fadeSpec.type
                easing.bezierCurve: media.fadeSpec.bezierCurve
            }
        }
    }

    StyledListView {
        id: list
        y: root.listTop
        width: parent.width
        height: root.carried ? root.carriedListHeight : Math.min(contentHeight, Math.max(0, root.availableBottom - root.y - root.listTop - root.footerHeight))
        Behavior on y {
            enabled: root.settled
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }
        readonly property bool overflowing: contentHeight > height + 1
        interactive: overflowing
        clip: overflowing
        spacing: root.gap
        // As in the sidebar: a card brings its own entrance, and a list that moved the others
        // while its height settles would leave them painted over each other.
        popin: false
        animateAppearance: false
        reuseItems: false
        removeDisplaced: Transition {
            NumberAnimation {
                property: "y"
                duration: Appearance.animation.elementMove.duration
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
            }
        }

        model: ScriptModel {
            values: root.names
        }
        delegate: NotificationGroup {
            id: card
            required property int index
            required property var modelData
            popup: true
            locked: true
            zoom: root.zoom
            width: ListView.view.width
            notificationGroup: root.groups[card.modelData]
            globalIndex: card.index
            readonly property bool open: card.expanded
            onOpenChanged: root.openCards += card.open ? 1 : -1
            Component.onDestruction: if (card.open) root.openCards -= 1
        }
    }

    // "+3 more", or all there is to say in the count-only privacy.
    Rectangle {
        id: footer
        visible: root.overflow > 0 || root.countOnly > 0
        y: list.y + list.height + (list.height > 0 ? root.gap : 0)
        x: root.alignLeft ? 0 : parent.width - width
        implicitWidth: footerRow.implicitWidth + 32 * root.zoom
        implicitHeight: footerRow.implicitHeight + 16 * root.zoom
        radius: height / 2
        color: Appearance.colors.colBackgroundSurfaceContainer

        Row {
            id: footerRow
            anchors.centerIn: parent
            spacing: 8 * root.zoom

            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.countOnly > 0
                text: "notifications"
                fill: 1
                iconSize: Appearance.font.pixelSize.larger * root.zoom
                color: Appearance.colors.colOnSurfaceVariant
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.countOnly > 0 ? String(root.countOnly) : Translation.tr("+%1 more").arg(root.overflow)
                font.pixelSize: Appearance.font.pixelSize.small * root.zoom
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
    }
}
