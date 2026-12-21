import QtQuick
import qs.services
import qs.modules.common

QuickToggleModel {
    name: Translation.tr("Comfort View")
    // The tile's line is short; the dialog says which filter pauses it
    statusText: ComfortView.paused ? Translation.tr("Paused") : ComfortView.statusText
    tooltipText: ComfortView.paused ? Translation.tr("Comfort View: %1 | Right-click to configure").arg(ComfortView.statusText) : Translation.tr("Comfort View | Right-click to configure")
    icon: ComfortView.automatic ? "auto_mode" : "visibility"

    toggled: ComfortView.active
    heroValue: toggled ? String(ComfortView.intensity) : ""
    heroUnit: toggled ? "%" : ""
    heroLevel: ComfortView.intensity / 100
    mainAction: () => ComfortView.toggle()
    hasMenu: true
}
