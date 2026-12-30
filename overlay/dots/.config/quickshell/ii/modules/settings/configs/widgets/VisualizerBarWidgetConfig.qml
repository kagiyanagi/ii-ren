import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

ContentPage {
    id: root

    property bool showBackButton: true
    signal goBack()
    forceWidth: false

    ConfigSubPageHeader {
        visible: root.showBackButton
        title: Translation.tr("Visualizer")
        onBack: root.goBack()
    }

    ContentSection {
        icon: "graphic_eq"
        title: Translation.tr("Visualizer")

        ConfigSpinBox {
            icon: "equalizer"
            text: Translation.tr("Number of bars")
            value: Config.options.bar.visualizer.bars
            from: 4
            to: 32
            stepSize: 2
            onValueChanged: Config.options.bar.visualizer.bars = value
        }

        ConfigSwitch {
            buttonIcon: "visibility_off"
            text: Translation.tr("Hide when nothing plays")
            checked: Config.options.bar.visualizer.hideWhenIdle
            onCheckedChanged: Config.options.bar.visualizer.hideWhenIdle = checked
            StyledToolTip {
                text: Translation.tr("Off, the bars stay in the bar as a row of dots")
            }
        }
    }
}
