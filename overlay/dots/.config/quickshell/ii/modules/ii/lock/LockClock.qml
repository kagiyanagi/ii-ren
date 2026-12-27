import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/**
 * The lock screen's own clock: the time, and one line under it with the date, the
 * weather and the next alarm. LockSurface shows it while no clock widget of the
 * user's is on the lock.
 */
Item {
    id: root

    property real clockSize: 208
    // Empty when the surface has none to show.
    property string weatherText: ""
    property string alarmText: ""

    readonly property color colContent: Appearance.m3colors.m3primaryFixed
    readonly property real dateSize: Math.round(root.clockSize * 24 / 208)
    readonly property bool padHours: !DateTime.use12HourClock || (Config.options.time.format ?? "").includes("hh")

    implicitWidth: Math.max(time.implicitWidth, dateRow.implicitWidth)
    implicitHeight: root.clockSize + 12 + dateRow.implicitHeight

    StyledText {
        id: time
        anchors.horizontalCenter: parent.horizontalCenter
        // The digits' own height: the line box adds air above and below them.
        height: root.clockSize
        text: `${root.padHours ? DateTime.hours : Number(DateTime.hours)}:${DateTime.minutes}`
        color: root.colContent
        // Distance-field glyphs turn polygonal at this size; curves stay smooth.
        renderType: Text.CurveRendering
        font {
            family: Appearance.font.family.title
            variableAxes: Appearance.font.variableAxes.titleRounded
            pixelSize: root.clockSize
            letterSpacing: -0.02 * root.clockSize
            features: ({ "tnum": 1 })
        }
    }

    Row {
        id: dateRow
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
        }
        spacing: 20

        DateText {
            text: Translation.tr("%1, %2 %3").arg(DateTime.dayNameLong).arg(DateTime.dayOfMonth).arg(DateTime.monthNameLong)
        }
        Row {
            visible: root.weatherText.length > 0
            spacing: 8
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: root.dateSize
                height: root.dateSize
                sourceSize: Qt.size(width, height)
                fillMode: Image.PreserveAspectFit
                source: root.weatherText.length > 0 ? WeatherIcons.getWeatherIcon(Weather.data?.wCode ?? 113, false) : ""
            }
            DateText {
                text: root.weatherText
            }
        }
        Row {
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

    component DateText: StyledText {
        color: root.colContent
        font.pixelSize: root.dateSize
        font.family: Appearance.font.family.main
        font.variableAxes: Appearance.font.variableAxes.title
    }
}
