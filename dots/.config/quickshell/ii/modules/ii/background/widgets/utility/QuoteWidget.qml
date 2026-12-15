import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets

AbstractBackgroundWidget {
    id: root

    configEntryName: "quote"

    implicitWidth: 240
    implicitHeight: 240

    readonly property color cardBgColor: WidgetColorScheme.cardBgColor
    readonly property color textColorOnBg: WidgetColorScheme.textColorOnBg
    readonly property color iconColor: WidgetColorScheme.subtextColorOnBg

    StyledRectangularShadow {
        id: bgShadow
        target: bgRect
        visible: Config.options.background.widgets.enableShadows ?? false
    }

    Rectangle {
        id: bgRect
        anchors.fill: parent
        color: root.cardBgColor
        radius: Appearance.rounding.windowRounding

        layer.enabled: Config.options.background.widgets.enableInnerShadow ?? false
        layer.effect: InnerShadow {
            color: Qt.rgba(0, 0, 0, 0.15)
            radius: 8.0 // design-ok: blur extent of the inner shadow, not a corner radius
            samples: 16
            horizontalOffset: 0
            verticalOffset: 1
            spread: 0.0
        }

        // Top-left: opening quote (mirrored + upside-down)
        Item {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 12
            width: 56
            height: 56
            scale: -1

            MaterialSymbol {
                anchors.fill: parent
                text: "format_quote"
                iconSize: 56
                fill: 1
                color: root.iconColor
            }
        }

        // Top-right: refresh button when random online quotes are enabled
        RippleButton {
            id: refreshButton
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 12
            implicitWidth: 32
            implicitHeight: 32
            visible: Config.options?.background?.widgets?.quote?.fetchRandom ?? false
            topLeftRadius: Appearance.rounding.full
            topRightRadius: Appearance.rounding.full
            bottomLeftRadius: Appearance.rounding.full
            bottomRightRadius: Appearance.rounding.full
            colBackground: "transparent"
            colBackgroundHover: Appearance.colors.colLayer1Hover
            colRipple: Appearance.colors.colLayer1Active

            MaterialSymbol {
                anchors.centerIn: parent
                text: "refresh"
                iconSize: 18
                color: root.iconColor
                RotationAnimation on rotation {
                    running: QuoteService.loading
                    from: 0
                    to: 360
                    loops: Animation.Infinite
                    duration: Appearance.animation.elementMove.duration * 4
                }
            }

            onClicked: QuoteService.fetchRandomQuote()
        }

        // Center: quote and author container
        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - 64
            spacing: 8

            StyledText {
                id: quoteText
                Layout.fillWidth: true
                text: {
                    if (Config.options?.background?.widgets?.quote?.fetchRandom) {
                        if (QuoteService.currentQuote && QuoteService.currentQuote.length > 0)
                            return `"${QuoteService.currentQuote}"`;
                        if (QuoteService.loading)
                            return Translation.tr("Fetching quote…");
                    }
                    return Config.options.background.widgets.quote.quoteText || Translation.tr("Add your favorite quote in settings.");
                }
                font.pixelSize: Config.options.background.widgets.quote.fontSize || Appearance.font.pixelSize.normal
                font.italic: true
                font.variableAxes: ({ "wght": 500, "wdth": 125 })
                color: root.textColorOnBg
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                maximumLineCount: 6
                lineHeight: 1.3
            }

            StyledText {
                id: authorText
                Layout.fillWidth: true
                visible: (Config.options?.background?.widgets?.quote?.fetchRandom ?? false) && QuoteService.currentAuthor.length > 0
                text: "— " + QuoteService.currentAuthor
                font.pixelSize: Math.max(10, (Config.options.background.widgets.quote.fontSize || Appearance.font.pixelSize.normal) - 3)
                font.weight: Font.Medium
                color: root.iconColor
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }

        // Bottom-right: closing quote (normal orientation)
        MaterialSymbol {
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.margins: 12
            iconSize: 56
            text: "format_quote"
            fill: 1
            color: root.iconColor
        }
    }
}
