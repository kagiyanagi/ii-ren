pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.shortcuts

/**
 * A picture dropped on the bare desktop becomes the wallpaper. Only while the desktop
 * icons are hidden: with them shown, a drop there is a file put on the desktop
 * (DesktopShortcutDropArea).
 */
Item {
    id: root
    required property string screenName

    // Known only once the drag says so: Dolphin's files come through a portal.
    property string path: ""
    property bool undecided: false
    readonly property bool over: area.containsDrag && (root.path !== "" || root.undecided)
    readonly property bool ownWallpaper: WallpaperLayout.hasOwn(root.screenName)

    // The one local picture among `urls`, else "". A screen with its own wallpaper shows no video.
    function pictureIn(urls: var): string {
        const list = Array.from(urls ?? []).map(url => String(url));
        if (list.length !== 1 || !list[0].startsWith("file://"))
            return "";
        let path = list[0].slice(7);
        try {
            path = decodeURIComponent(path);
        } catch (e) {} // a bare % in the name
        const name = path.toLowerCase();
        if (!Wallpapers.extensions.some(ext => name.endsWith("." + ext)))
            return "";
        return root.ownWallpaper && Wallpapers.isVideoFile(name) ? "" : path;
    }

    function look(drag: var): bool {
        root.undecided = Array.from(drag.urls ?? []).length === 0;
        root.path = root.pictureIn(drag.urls);
        return root.path !== "" || root.undecided;
    }

    DropArea {
        id: area
        anchors.fill: parent
        keys: ["text/uri-list"]
        enabled: Config.options.background.dropToSetWallpaper && DesktopShortcuts.hidden
            && PanelFamily.isIi && !GlobalStates.screenLocked
            && !GlobalStates.isMediaModeActiveForScreen(root.screenName)

        onEntered: drag => {
            if (!root.look(drag))
                drag.accepted = false;
        }
        onPositionChanged: drag => {
            if (root.undecided)
                root.look(drag);
        }
        onDropped: drop => {
            const path = root.pictureIn(drop.urls);
            if (path === "")
                return;
            drop.accept(Qt.CopyAction);
            if (root.ownWallpaper)
                WallpaperLayout.setOwnWallpaper(root.screenName, path);
            else
                Wallpapers.select(path);
        }
    }

    // Made for a drag, kept until its fade is over.
    property bool kept: false
    onOverChanged: if (root.over) root.kept = true

    Loader {
        anchors.fill: parent
        active: root.kept
        sourceComponent: Item {
            id: hint
            property bool up: false
            Component.onCompleted: hint.up = Qt.binding(() => root.over)

            property QtObject fadeSpec: Appearance.animation.elementMoveFast
            opacity: {
                hint.fadeSpec = hint.up ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
                return hint.up ? 1 : 0;
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: hint.fadeSpec.duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: hint.fadeSpec.bezierCurve
                }
            }
            onOpacityChanged: if (hint.opacity === 0 && !root.over) Qt.callLater(() => root.kept = root.over)

            Rectangle {
                anchors.fill: parent
                color: Appearance.colors.colScrim
            }

            Rectangle {
                id: card
                anchors.centerIn: parent
                readonly property real padding: 12
                implicitWidth: content.implicitWidth + card.padding * 2
                implicitHeight: content.implicitHeight + card.padding * 2
                radius: Appearance.rounding.large
                color: Appearance.m3colors.m3surfaceContainerHigh

                // The drag can be anywhere, so the card has no corner to grow out of.
                property QtObject scaleSpec: Appearance.animation.elementMoveEnter
                scale: {
                    card.scaleSpec = hint.up ? Appearance.animation.elementMoveEnter : Appearance.animation.elementMoveExit;
                    return hint.up ? 1 : 0.9;
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: card.scaleSpec.duration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: card.scaleSpec.bezierCurve
                    }
                }

                ColumnLayout {
                    id: content
                    anchors.centerIn: parent
                    spacing: 12

                    // The picture as this screen would show it.
                    ClippingRectangle {
                        implicitWidth: 320
                        implicitHeight: Math.round(implicitWidth * root.height / Math.max(1, root.width))
                        radius: card.radius - card.padding
                        color: Appearance.colors.colLayer2

                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: picture.status !== Image.Ready
                            text: Wallpapers.isVideoFile(root.path) ? "movie" : "image"
                            iconSize: Appearance.font.pixelSize.hugeass
                            color: Appearance.colors.colSubtext
                        }
                        StyledImage {
                            id: picture
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            source: root.path === "" || Wallpapers.isVideoFile(root.path) ? ""
                                : "file://" + root.path.split("/").map(encodeURIComponent).join("/")
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 320
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        Layout.bottomMargin: 4
                        spacing: 12

                        MaterialSymbol {
                            text: "wallpaper"
                            iconSize: Appearance.font.pixelSize.huge
                            color: Appearance.colors.colPrimary
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: Translation.tr("Drop to set as wallpaper")
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnSurface
                            }
                            StyledText {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: root.path.split("/").pop()
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }
            }
        }
    }
}
