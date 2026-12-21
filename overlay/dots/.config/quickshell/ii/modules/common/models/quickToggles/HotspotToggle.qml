import QtQuick
import qs.services
import qs.modules.common

QuickToggleModel {
    id: root
    name: Translation.tr("Hotspot")
    // Android's tile: while on, who has joined; the name only when iw cannot say.
    readonly property int devices: Hotspot.stations.length
    statusText: Hotspot.busy ? (toggled ? Translation.tr("Turning off…") : Translation.tr("Turning on…"))
        : toggled ? (!Hotspot.iwAvailable ? (Hotspot.profile?.ssid || Translation.tr("On"))
            : root.devices === 0 ? Translation.tr("No devices")
            : root.devices === 1 ? Translation.tr("1 device")
            : Translation.tr("%1 devices").arg(root.devices))
        : Hotspot.lastError.length > 0 ? Translation.tr("Couldn't turn on")
        : Hotspot.probed && !Hotspot.dnsmasqAvailable ? Translation.tr("Needs dnsmasq")
        : Hotspot.probed && !Hotspot.firewallAvailable ? Translation.tr("Needs iptables")
        : !Hotspot.profile ? Translation.tr("Not set up")
        : Translation.tr("Off")
    tooltipText: Translation.tr("Wi-Fi hotspot | Right-click for its name and password")
    icon: toggled ? "wifi_tethering" : "wifi_tethering_off"

    // Something has to be set up before a tap can start it: the tile opens the dialog then.
    readonly property bool canStart: Hotspot.ready && Hotspot.profile !== null
    available: Hotspot.supported
    toggled: Hotspot.active
    mainAction: () => {
        if (Hotspot.busy)
            return;
        if (Hotspot.active)
            Hotspot.stop();
        else if (root.canStart)
            Hotspot.start(Hotspot.profile.uuid);
    }
    hasMenu: true
}
