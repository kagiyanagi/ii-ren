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
        title: Translation.tr("Spacer")
        onBack: root.goBack()
    }

    ContentSection {
        icon: "space_bar"
        title: Translation.tr("Spacer")

        ConfigSpinBox {
            icon: "width"
            text: Translation.tr("Size of every spacer (px)")
            value: Config.options.bar.spacer.size
            from: 4
            to: 200
            stepSize: 4
            onValueChanged: Config.options.bar.spacer.size = value
        }
    }
}
