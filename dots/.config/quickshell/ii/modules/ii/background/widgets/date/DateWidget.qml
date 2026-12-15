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

    configEntryName: "date"

    implicitWidth: 240
    implicitHeight: 240

    readonly property color expressiveMonthRect: WidgetColorScheme.innerShapeColor
    readonly property color expressiveDayNumber: WidgetColorScheme.accentColor

    StyledRectangularShadow {
        id: bgShadow
        target: bgRect
        visible: Config.options.background.widgets.enableShadows ?? true
    }

    Rectangle {
        id: bgRect
        anchors.fill: parent
        color: WidgetColorScheme.cardBgColor
        radius: Appearance.rounding.windowRounding

        clip: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 0

            Rectangle {
                id: monthRect
                Layout.fillWidth: true
                Layout.preferredHeight: 70
                color: root.expressive ? root.expressiveMonthRect : WidgetColorScheme.innerShapeColor
                radius: Appearance.rounding.normal

                StyledText {
                    anchors.centerIn: parent
                    text: {
                        let monthStr = Qt.locale().toString(DateTime.clock.date, "MMM");
                        monthStr = monthStr.replace(".", "");
                        return monthStr.substring(0, 3).toUpperCase();
                    }
                    font {
                        pixelSize: 42 // design-ok: month label sized to its 70px band; no type token near 42 (display 36, displayLarge 57)
                        bold: true
                        family: Appearance.font.family.main
                    }
                    color: root.expressive ? WidgetColorScheme.onAccentColor : WidgetColorScheme.subtextColorOnBg
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                StyledText {
                    anchors.centerIn: parent
                    text: DateTime.clock.date.getDate().toString()
                    font {
                        pixelSize: 98 // design-ok: hero day number; no type token near 98 (largest is displayLarge 57)
                        weight: Font.Black
                        bold: true
                        family: "Google Sans Flex"
                        variableAxes: ({ "ROND": 100, "wght": 800 })
                    }
                    color: root.expressive ? root.expressiveDayNumber : WidgetColorScheme.textColorOnBg
                }
            }
        }

        // A frame with the card cut out of it, so its shadow falls inward
        Canvas {
            id: shadowMaskCanvas
            x: -80
            y: -80
            width: bgRect.width + 160
            height: bgRect.height + 160
            visible: false

            onPaint: {
                var ctx = getContext("2d");
                ctx.reset();
                ctx.fillStyle = "black";
                ctx.beginPath();
                ctx.rect(0, 0, width, height);
                
                var rx = 80;
                var ry = 80;
                var rw = bgRect.width;
                var rh = bgRect.height;
                // A smaller cut-out radius, so the shadow does not pile up in the corners
                var r = Math.max(0, bgRect.radius - 8);
                
                ctx.moveTo(rx + r, ry);
                ctx.arcTo(rx, ry, rx, ry + r, r);
                ctx.lineTo(rx, ry + rh - r);
                ctx.arcTo(rx, ry + rh, rx + r, ry + rh, r);
                ctx.lineTo(rx + rw - r, ry + rh);
                ctx.arcTo(rx + rw, ry + rh, rx + rw, ry + rh - r, r);
                ctx.lineTo(rx + rw, ry + r);
                ctx.arcTo(rx + rw, ry, rx + rw - r, ry, r);
                ctx.lineTo(rx + r, ry);
                
                ctx.closePath();
                ctx.fill("evenodd");
            }

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
        }

        DropShadow {
            id: innerShadow
            x: -80
            y: -80
            width: shadowMaskCanvas.width
            height: shadowMaskCanvas.height
            source: shadowMaskCanvas
            radius: 24 // design-ok: blur extent of the inner shadow, not a corner radius
            samples: 49
            color: Qt.rgba(0, 0, 0, 0.35)
            horizontalOffset: 0
            verticalOffset: 0
            visible: Config.options.background.widgets.enableInnerShadow ?? true
        }
    }
}
