pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

/** services/LockTheme.qml without its font files, which Main loads from the data folder. */
Singleton {
    id: root

    function fileUrl(path: string): string {
        return `file://${encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F")}`;
    }
    readonly property var palette: ({
        "primary": Appearance.m3colors.m3primaryFixed,
        "primaryDim": Appearance.m3colors.m3primaryFixedDim,
        "secondary": Appearance.m3colors.m3secondaryFixed,
        "secondaryDim": Appearance.m3colors.m3secondaryFixedDim,
        "tertiary": Appearance.m3colors.m3tertiaryFixed,
        "tertiaryDim": Appearance.m3colors.m3tertiaryFixedDim,
        "white": "#ffffff",
        "black": "#000000"
    })
    function resolve(value: string, automatic: color): color {
        if (value === "")
            return automatic;
        if (root.palette[value] !== undefined)
            return root.palette[value];
        return /^#[0-9a-f]{6}$/i.test(value) ? value : automatic;
    }
    function on(color: color): color {
        const luminance = 0.299 * color.r + 0.587 * color.g + 0.114 * color.b;
        return luminance > 0.5 ? Appearance.m3colors.m3onPrimaryFixed : Appearance.m3colors.m3primaryFixed;
    }
}
