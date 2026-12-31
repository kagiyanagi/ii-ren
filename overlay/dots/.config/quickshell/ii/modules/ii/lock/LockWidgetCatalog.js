.pragma library

// What can stand under the lock's clock. `toggle` names the quick toggle behind a button
// (modules/common/models/quickToggles); without one the tile only shows, or opens nothing.
// Left out on purpose: anything that opens a window, which the lock would hide, and the
// VPNs and DNS, which a passer-by must not be able to switch off.
// `login`: the login screen has it too (modules/ii/login), where no session runs yet.
var ALL = [
    { id: "battery", icon: "battery_full", login: true },
    { id: "weather", icon: "partly_cloudy_day", login: true },
    { id: "media", icon: "music_note", buttons: true },
    { id: "timer", icon: "timer", buttons: true },
    { id: "alarm", icon: "alarm" },
    { id: "cpu", icon: "memory" },
    { id: "memory", icon: "memory_alt" },
    { id: "uptime", icon: "schedule", login: true },
    { id: "device", icon: "computer", login: true },
    { id: "network", icon: "wifi", toggle: "NetworkToggle" },
    { id: "bluetooth", icon: "bluetooth", toggle: "BluetoothToggle" },
    { id: "hotspot", icon: "wifi_tethering", toggle: "HotspotToggle" },
    { id: "audio", icon: "volume_up", toggle: "AudioToggle" },
    { id: "mic", icon: "mic", toggle: "MicToggle" },
    { id: "notifications", icon: "notifications", toggle: "NotificationToggle" },
    { id: "nightLight", icon: "nightlight", toggle: "NightLightToggle" },
    { id: "darkMode", icon: "dark_mode", toggle: "DarkModeToggle" },
    { id: "idleInhibitor", icon: "coffee", toggle: "IdleInhibitorToggle" },
    { id: "keyboardBacklight", icon: "backlight_high", toggle: "KeyboardBacklightToggle" },
    { id: "powerProfile", icon: "speed", toggle: "PowerProfilesToggle" }
];

function byId(id) {
    for (var i = 0; i < ALL.length; i++)
        if (ALL[i].id === id)
            return ALL[i];
    return null;
}
