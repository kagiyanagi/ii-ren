pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets
import qs.services

/**
 * The lock screen's own clock: the chosen face, and under it one line with the date, the
 * weather and the next alarm. LockSurface shows it while no clock widget of the user's is
 * on the lock.
 *
 * A style "widget:<id>" is one of the desktop's clock widgets, built as its own preview.
 */
Item {
    id: root

    // The height of the default face's digits; every other style is measured against it.
    property real clockSize: 208
    property real maximumWidth: 1200
    property real maximumHeight: 800
    property bool showWeather: false
    // Empty when the surface has none to show.
    property string alarmText: ""
    property bool still: false
    property bool crisp: false
    readonly property alias face: face
    // Something of this clock's size in front of the wallpaper's subject, for the words: the
    // digits may go behind it, a date cut in half reads as nothing.
    property Item linesHost: null

    // The lock's settings, or the login screen's of the same form.
    property var look: Config.options.lock
    readonly property var conf: root.look.clock
    // False where the desktop's widgets are not: such a style is then the default face.
    property bool widgets: true
    readonly property bool usesWidget: root.widgets && root.conf.style.startsWith("widget:")
    readonly property var widgetMeta: root.usesWidget
        ? WidgetsRegistry.allWidgets.find(widget => widget.widgetId === root.conf.style.slice(7)) ?? null : null
    readonly property color colContent: LockTheme.resolve(root.conf.colorMain, Appearance.m3colors.m3primaryFixed)
    readonly property real base: root.clockSize / 208
    readonly property real dateSize: Math.round(root.base * 24)
    readonly property var style: face.style
    readonly property bool dateShown: root.conf.showDate && !(root.conf.show && !root.usesWidget && root.style.date === true)
    readonly property bool weatherBeside: root.look.weather.placement === "date"

    // The size asked for, or the largest there is room for.
    readonly property real unit: root.base * Math.min(root.conf.size,
        root.maximumWidth / (root.style.w * root.base),
        Math.max(0.2, (root.maximumHeight - lines.height - 28) / (root.style.h * root.conf.lineHeight * root.base)))
    readonly property real faceHeight: !root.conf.show ? 0 : root.usesWidget ? widgetFace.shownHeight : face.implicitHeight

    readonly property real gap: root.faceHeight <= 0 ? 0 : !root.usesWidget && root.style.gap ? root.style.gap * root.unit : 28 * root.base

    implicitWidth: Math.max(root.conf.show ? (root.usesWidget ? widgetFace.shownWidth : face.implicitWidth) : 0, lines.width)
    implicitHeight: root.faceHeight + (lines.height > 0 ? root.gap + lines.height : 0)

    LockClockFace {
        id: face
        look: root.look
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.conf.show && !root.usesWidget
        styleId: root.conf.style.startsWith("widget:") ? "line" : root.conf.style
        unit: root.unit
        still: root.still
        crisp: root.crisp
    }

    Item {
        id: widgetFace
        readonly property real naturalWidth: widgetLoader.item ? (widgetLoader.item.implicitWidth || widgetLoader.item.width) : 0
        readonly property real naturalHeight: widgetLoader.item ? (widgetLoader.item.implicitHeight || widgetLoader.item.height) : 0
        // A desktop cell is 240 high; on the lock it stands as tall as a stacked clock.
        readonly property real fit: widgetFace.naturalHeight > 0 && widgetFace.naturalWidth > 0
            ? Math.min(root.conf.size * root.base * 340 / 240, root.maximumWidth / widgetFace.naturalWidth,
                Math.max(0.2, (root.maximumHeight - lines.height - 28) / widgetFace.naturalHeight)) : 1
        readonly property real shownWidth: widgetFace.naturalWidth * widgetFace.fit
        readonly property real shownHeight: widgetFace.naturalHeight * widgetFace.fit
        x: (root.width - widgetFace.shownWidth) / 2
        visible: root.conf.show && root.usesWidget
        scale: widgetFace.fit
        transformOrigin: Item.TopLeft
        // A picture of the widget: a press here belongs to the lock.
        enabled: false

        Loader {
            id: widgetLoader
            // Given at birth: a widget that is told later has already gone to its place on the
            // desktop. And one that stays off the lock by itself is asked onto it here.
            readonly property string path: root.conf.show ? String(root.widgetMeta?.qmlPath ?? "") : ""
            onPathChanged: widgetLoader.setSource(widgetLoader.path, { "isPreview": true, "visibleWhenLocked": true })
            Component.onCompleted: if (widgetLoader.path !== "" && !widgetLoader.item)
                widgetLoader.setSource(widgetLoader.path, { "isPreview": true, "visibleWhenLocked": true })
        }
    }

    Column {
        id: lines
        parent: root.linesHost ?? root
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: root.faceHeight + root.gap
        }
        spacing: 12

        Row {
            id: dateRow
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 20
            visible: root.dateShown || root.alarmText.length > 0 || (root.showWeather && root.weatherBeside)

            DateText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.dateShown
                text: root.conf.dateFormat !== "" ? face.format(root.conf.dateFormat)
                    : Translation.tr("%1, %2 %3").arg(DateTime.dayNameLong).arg(DateTime.dayOfMonth).arg(DateTime.monthNameLong)
            }
            LockWeather {
                look: root.look
                anchors.verticalCenter: parent.verticalCenter
                visible: root.showWeather && root.weatherBeside
                baseSize: root.dateSize
                colAutomatic: root.colContent
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.alarmText.length > 0
                spacing: 8
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "alarm"
                    fill: 1
                    iconSize: root.dateSize
                    color: root.colContent
                }
                DateText {
                    text: root.alarmText
                }
            }
        }
        LockWeather {
            look: root.look
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.showWeather && !root.weatherBeside
            baseSize: root.dateSize
            colAutomatic: root.colContent
        }
    }

    component DateText: StyledText {
        color: root.colContent
        font.pixelSize: root.dateSize
        font.family: root.conf.font !== "" ? root.conf.font : Appearance.font.family.main
        font.variableAxes: Appearance.font.variableAxes.title
    }
}
