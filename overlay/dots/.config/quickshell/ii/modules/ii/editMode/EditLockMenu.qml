import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.contextMenu
import QtQuick
import QtQuick.Layouts

/**
 * The menu of a piece of the lock screen in Edit Mode: what it shows, whether the wallpaper's
 * subject stands in front of it, and where it is. Drawn by the chrome surface as EditBarMenu
 * is, its rows arranged by the user under "editLock" in ContextMenus.
 */
Rectangle {
    id: root

    // LockPieceEditController, which says what the menu is about.
    property var pieces: null
    signal dismissRequested()

    readonly property bool dense: ContextMenus.compact
    readonly property real padding: root.dense ? ContextMenus.compactPadding : 8
    // Kept from birth: closing empties it while the card is still leaving.
    property string piece: ""
    readonly property var info: root.pieces?.catalog[root.piece] ?? null
    readonly property var conf: Config.options.lock

    readonly property var liveEntries: [
        {
            "id": "behind",
            // The field is always in reach.
            "shown": root.conf.depth.enable && root.piece !== "field" && root.piece !== "sports",
            "symbol": "layers",
            "title": Translation.tr("Behind the subject"),
            "toggle": true,
            "checked": Config.lockPieceBehind(root.piece)
        },
        {
            "id": "time",
            "shown": root.piece === "clock",
            "symbol": "schedule",
            "title": Translation.tr("Time"),
            "toggle": true,
            "checked": root.conf.clock.show
        },
        {
            "id": "date",
            "shown": root.piece === "clock",
            "symbol": "calendar_today",
            "title": Translation.tr("Date"),
            "toggle": true,
            "checked": root.conf.clock.showDate
        },
        {
            "id": "notifications",
            "shown": root.piece === "cards",
            "symbol": "notifications",
            "title": Translation.tr("Notifications"),
            "toggle": true,
            "checked": root.conf.notifications.enable
        },
        {
            "id": "nowPlaying",
            "shown": root.piece === "cards",
            "symbol": "music_note",
            "title": Translation.tr("Now playing"),
            "toggle": true,
            "checked": root.conf.nowPlaying
        },
        {
            "id": "centerX",
            "symbol": "align_horizontal_center",
            "title": Translation.tr("Centre side to side")
        },
        {
            "id": "centerY",
            "symbol": "align_vertical_center",
            "title": Translation.tr("Centre top to bottom")
        },
        {
            "id": "ownPlace",
            "shown": root.pieces?.isPlaced(root.piece) ?? false,
            "symbol": "undo",
            "title": Translation.tr("Back to its own place")
        },
        {
            "id": "settings",
            "symbol": "settings",
            "title": Translation.tr("More settings")
        }
    ].filter(entry => entry.shown !== false)
    readonly property var arranged: ContextMenus.arrange("editLock", root.liveEntries)

    function activate(entry: var): void {
        const pieces = root.pieces;
        const piece = root.piece;
        const page = root.info?.page ?? "";
        root.dismissRequested();
        if (entry.custom) {
            ContextMenus.runCustom(entry, piece);
            return;
        }
        switch (entry.id) {
        case "behind":
            Config.setLockPieceBehind(piece, !Config.lockPieceBehind(piece));
            break;
        case "time":
            root.conf.clock.show = !root.conf.clock.show;
            break;
        case "date":
            root.conf.clock.showDate = !root.conf.clock.showDate;
            break;
        case "notifications":
            root.conf.notifications.enable = !root.conf.notifications.enable;
            break;
        case "nowPlaying":
            root.conf.nowPlaying = !root.conf.nowPlaying;
            break;
        case "centerX":
        case "centerY":
            pieces?.centre(piece, entry.id === "centerX");
            break;
        case "ownPlace":
            Config.setLockPlaces({ [piece]: null });
            break;
        case "settings":
            GlobalStates.openSettingsFromEditMode("lockScreen", page);
            break;
        }
    }

    implicitWidth: !root.dense ? 320
        : Math.max(ContextMenus.compactMinWidth, Math.min(ContextMenus.compactMaxWidth,
            Math.ceil(Math.max(list.implicitWidth, bar.implicitWidth) + root.padding * 2)))
    implicitHeight: column.implicitHeight + root.padding * 2
    radius: root.dense ? Appearance.rounding.windowRounding : Appearance.rounding.large
    color: Appearance.colors.colSurfaceContainer

    // The desktop menu's pop (DesktopMenuCard): out of the corner nearest
    // the click, judged against the card's midpoint so the host's edge clamp
    // cannot flip it. `pop` is a proxy: the card's own scale is the menu size.
    property point anchorPoint: Qt.point(root.x, root.y)
    readonly property bool leftAligned: root.anchorPoint.x <= root.x + root.width * root.zoom / 2
    readonly property bool topAligned: root.anchorPoint.y <= root.y + root.height * root.zoom / 2
    Item {
        id: pop
        visible: false
        width: 0
        height: 0
        opacity: 0
        scale: Appearance.animationCurves.arrowPopupScale
    }
    ArrowPopupMotion {
        id: motion
        target: pop
    }
    Component.onCompleted: {
        if (!Appearance.reducedMotion) {
            motion.open();
            return;
        }
        pop.scale = 1;
        pop.opacity = 1;
    }
    opacity: pop.opacity
    readonly property real zoom: ContextMenus.scale
    scale: root.zoom
    transformOrigin: Item.TopLeft
    transform: Scale {
        origin.x: root.leftAligned ? 0 : root.width
        origin.y: root.topAligned ? 0 : root.height
        xScale: pop.scale
        yScale: pop.scale
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    StyledRectangularShadow {
        target: root
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: root.padding
        spacing: root.dense ? 4 : 2

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: root.dense ? 6 : 8
            Layout.rightMargin: 8
            Layout.topMargin: 2
            Layout.bottomMargin: root.dense ? 2 : 4
            spacing: 8

            MaterialSymbol {
                text: root.info?.symbol ?? "lock"
                iconSize: root.dense ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnSurfaceVariant
            }
            StyledText {
                Layout.fillWidth: true
                text: root.info?.title ?? ""
                font.pixelSize: root.dense ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.small
                font.weight: Font.Medium
                color: Appearance.colors.colOnSurfaceVariant
                elide: Text.ElideRight
            }
        }

        ContextMenuIconBar {
            id: bar
            Layout.fillWidth: true
            entries: root.arranged.bar
            hostPadding: root.padding
            onActivated: (entry, button) => root.activate(entry)
        }

        ContextMenuList {
            id: list
            Layout.fillWidth: true
            rows: root.arranged.rows
            dense: root.dense
            popup: !root.dense
            separators: root.dense
            hostRadius: root.radius
            hostPadding: root.padding
            onActivated: (entry, row) => root.activate(entry)
        }
    }
}
