import qs.modules.common
import qs.modules.common.widgets
import QtQuick

Item {
    id: root

    property color color: WidgetColorScheme.textColorOnBg
    property string style: Config.options.background.widgets.clock_cookie.dialNumberStyle // "dots", "numbers", "full", "hide"
    property string dateStyle : Config.options.background.widgets.clock_cookie.dateStyle

    // Dots, lines and shapes rest 12px inside their loader and start 34px
    // further in, so they grow outward as they fade in.

    // 12 Dots
    FadeLoader {
        id: dotsLoader
        anchors {
            fill: parent
            margins: 10
        }
        shown: root.style === "dots"
        sourceComponent: Dots {
            color: root.color
            margins: 12 + 34 * (1 - dotsLoader.opacity)
        }
    }

    // 3-6-9-12 hour numbers (pls don't realize you can have more than 4 numbers)
    FadeLoader {
        id: bigHourNumbersLoader
        anchors.fill: parent
        shown: root.style === "numbers"
        sourceComponent: BigHourNumbers {
            numberSize: 80
            color: root.color
            margins: 20 - 10 * bigHourNumbersLoader.opacity
        }
    }

    // Lines
    FadeLoader {
        id: linesLoader
        anchors {
            fill: parent
            margins: 10
        }
        shown: root.style === "full"
        sourceComponent: Lines {
            color: root.color
            margins: 12 + 34 * (1 - linesLoader.opacity)
        }
    }

    // Material Shapes
    FadeLoader {
        id: shapesLoader
        anchors {
            fill: parent
            margins: 10
        }
        shown: root.style === "shapes"
        sourceComponent: Shapes {
            color: root.color
            margins: 12 + 34 * (1 - shapesLoader.opacity)
        }
    }
    
}
