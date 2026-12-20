import QtQuick
import qs.services
import qs.modules.common

QuickToggleModel {
    id: root
    name: Translation.tr("Location")
    statusText: LocationService.busy ? (LocationService.target ? Translation.tr("Turning on…") : Translation.tr("Turning off…"))
        : !toggled ? Translation.tr("Off")
        : LocationService.inUse ? Translation.tr("In use")
        : Translation.tr("On")
    tooltipText: Translation.tr("GeoClue location service | Right-click for details")
    icon: toggled ? "location_on" : "location_off"

    available: LocationService.available
    toggled: LocationService.enabled
    mainAction: () => LocationService.toggle()
    hasMenu: true
}
