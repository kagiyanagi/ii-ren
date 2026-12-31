pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/**
 * What a tile under the lock's clock looks like: a pill with an icon and two lines ("large"),
 * or a round icon ("mini"). One with a level is filled up to it. LockWidgetTile knows what
 * to put on it.
 */
RippleButton {
    id: root

    property bool large: true
    property real zoom: 1
    // The settings the tiles share: `lock.widgets`, or the login screen's.
    property var conf: Config.options.lock.widgets
    // { icon, title, status, level (-1 = none), on }
    property var face: ({ "icon": "", "title": "", "status": "", "level": -1, "on": false })
    // Whether a press does something.
    property bool acts: false

    readonly property color colTile: root.face.on
        ? LockTheme.resolve(root.conf.colorOn, Appearance.colors.colSecondaryContainer)
        : LockTheme.resolve(root.conf.colorOff, Appearance.colors.colBackgroundSurfaceContainer)
    readonly property bool chosen: (root.face.on ? root.conf.colorOn : root.conf.colorOff) !== ""
    readonly property color colContent: root.chosen ? LockTheme.on(root.colTile)
        : root.face.on ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface

    implicitWidth: (root.large ? 172 : 64) * root.zoom
    implicitHeight: 64 * root.zoom
    // A percent of the pill's radius; the shell's own card corner when nobody chose.
    buttonRadius: root.conf.radius < 0 ? (root.large ? Appearance.rounding.large * root.zoom : height / 2)
        : height / 2 * root.conf.radius / 100
    colBackground: Qt.alpha(root.colTile, root.colTile.a * root.conf.opacity)
    colStateLayer: root.colContent
    padding: 0
    rippleEnabled: root.acts
    pointingHandCursor: root.acts
    hoverEnabled: root.acts
    // A press must not take the keyboard from the password: the next letter would be lost.
    focusPolicy: root.acts ? Qt.TabFocus : Qt.NoFocus

    contentItem: Item {
        // The level, as the tile filled up to it; cut straight, so a low one stays narrow.
        Item {
            visible: root.face.level >= 0 && root.large
            width: parent.width * Math.max(0, Math.min(1, root.face.level))
            height: parent.height
            clip: true
            Rectangle {
                width: root.width
                height: root.height
                radius: root.buttonRadius
                color: Qt.alpha(root.colContent, 0.12)
            }
        }
        CircularProgress {
            anchors.centerIn: parent
            visible: root.face.level >= 0 && !root.large
            implicitSize: Math.round(root.height - 8 * root.zoom)
            lineWidth: Math.max(2, Math.round(4 * root.zoom))
            value: Math.max(0, root.face.level)
            enableAnimation: false
            colPrimary: root.colContent
            colSecondary: Qt.alpha(root.colContent, 0.2)
        }
        Row {
            anchors {
                verticalCenter: parent.verticalCenter
                left: root.large ? parent.left : undefined
                leftMargin: 16 * root.zoom
                horizontalCenter: root.large ? undefined : parent.horizontalCenter
            }
            spacing: 12 * root.zoom

            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: root.face.icon
                fill: root.face.on ? 1 : 0
                iconSize: Math.round((root.large ? 24 : 26) * root.zoom)
                color: root.colContent
            }
            Column {
                visible: root.large
                anchors.verticalCenter: parent.verticalCenter
                width: root.width - (24 + 12 + 32) * root.zoom

                StyledText {
                    width: parent.width
                    text: root.face.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Math.round(Appearance.font.pixelSize.small * root.zoom)
                    font.variableAxes: Appearance.font.variableAxes.title
                    color: root.colContent
                }
                StyledText {
                    width: parent.width
                    text: root.face.status
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Math.round(Appearance.font.pixelSize.smaller * root.zoom)
                    color: root.colContent
                    opacity: 0.8
                }
            }
        }
    }
}
