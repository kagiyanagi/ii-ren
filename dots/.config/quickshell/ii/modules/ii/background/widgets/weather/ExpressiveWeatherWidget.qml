import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.background.widgets
import Qt5Compat.GraphicalEffects

AbstractBackgroundWidget {
    id: root

    configEntryName: "weather"

    readonly property string tempText: Weather.data?.temp ?? "20°C"
    readonly property color expressiveTempRect: WidgetColorScheme.innerShapeColor

    readonly property color solidSurfaceHighest: {
        const c = Qt.color(Appearance.m3colors.m3surfaceContainerHighest);
        return Qt.rgba(c.r, c.g, c.b, 1.0);
    }

    implicitWidth: 200
    implicitHeight: 240

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 4

        Item {
            Layout.preferredWidth: 200
            Layout.preferredHeight: 200
            Layout.alignment: Qt.AlignHCenter

            StyledDropShadow {
                id: weatherShadow
                target: weatherIconShape
                visible: Config.options.background.widgets.enableShadows ?? true
            }

            MaterialShape {
                id: weatherIconShape
                anchors.fill: parent
                shapeString: Config.options.background.widgets.weather.backgroundShape
                color: "transparent"

                // Background shape matching main shape to serve as source for InnerShadow
                MaterialShape {
                    id: bgShape
                    anchors.fill: parent
                    shapeString: parent.shapeString
                    color: root.expressive ? Appearance.colors.colPrimaryContainer : Appearance.m3colors.m3surfaceContainerHigh
                    visible: !(Config.options.background.widgets.enableInnerShadow ?? true)
                }

                InnerShadow {
                    id: innerShadow
                    anchors.fill: parent
                    radius: 24 // design-ok: blur extent of the inner shadow, not a corner radius
                    samples: 49
                    color: Qt.rgba(0, 0, 0, 0.35) // deep soft shadow
                    source: bgShape
                    visible: Config.options.background.widgets.enableInnerShadow ?? true
                }

                Image {
                    anchors.centerIn: parent
                    source: WeatherIcons.getWeatherIcon(Weather.data?.wCode ?? 113, false)
                    sourceSize: Qt.size(120, 120)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            Layout.alignment: Qt.AlignHCenter
            color: root.expressive ? root.expressiveTempRect : root.solidSurfaceHighest
            radius: Appearance.rounding.small

            StyledText {
                anchors.centerIn: parent
                text: root.tempText
                color: root.expressive ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSurfaceVariant
                font.pixelSize: 42 // design-ok: temperature filling its 48px pill; no type token near 42 (display 36, displayLarge 57)
                font.weight: Font.Bold
            }
        }
    }
}
