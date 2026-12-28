pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

/**
 * What the lock screen's own settings mean: a stored colour ("" for automatic, a palette
 * name, or "#rrggbb") as a colour, and the fonts added from a file, loaded.
 */
Singleton {
    id: root

    function fileUrl(path: string): string {
        return `file://${encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F")}`;
    }

    readonly property string fontFolder: FileUtils.trimFileProtocol(`${Directories.shellConfig}/fonts`)
    readonly property var fontFiles: Config.options.lock.clock.fontFiles

    // Names a colour setting may hold, in the order a picker shows them. The "fixed" tones do
    // not turn with dark mode: they sit on a wallpaper, not on a surface.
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

    // Loaded for as long as they are listed: a family from a file exists only while it is.
    Instantiator {
        model: ScriptModel {
            values: Array.from(root.fontFiles ?? []).map(file => file.path)
        }
        delegate: FontLoader {
            required property string modelData
            source: root.fileUrl(modelData)
        }
    }

    // Reading a new file's family name: it is listed once the name is known.
    signal fontAdded(string family)
    signal fontRefused(string path)
    Component {
        id: probe
        FontLoader {
            id: loader
            property string path
            onStatusChanged: {
                if (loader.status === FontLoader.Ready) {
                    const listed = Array.from(root.fontFiles ?? []).filter(file => file.path !== loader.path);
                    Config.options.lock.clock.fontFiles = listed.concat([{ "path": loader.path, "family": loader.name }]);
                    root.fontAdded(loader.name);
                } else if (loader.status === FontLoader.Error) {
                    root.fontRefused(loader.path);
                    Quickshell.execDetached(["rm", "-f", "--", loader.path]);
                } else {
                    return;
                }
                // Later: a small file is read before the object is done being made.
                Qt.callLater(() => loader.destroy());
            }
        }
    }
    function addFont(path: string): void {
        // A copy, so that tidying the downloads folder does not undress the clock.
        copier.target = `${root.fontFolder}/${path.split("/").pop()}`;
        copier.exec(["sh", "-c", 'mkdir -p "$1" && cp -- "$2" "$3"', "sh", root.fontFolder, path, copier.target]);
    }
    function removeFont(family: string): void {
        Config.options.lock.clock.fontFiles = Array.from(root.fontFiles ?? []).filter(file => file.family !== family);
    }
    Process {
        id: copier
        property string target: ""
        onExited: code => {
            if (code === 0)
                probe.createObject(root, { "path": copier.target, "source": root.fileUrl(copier.target) });
            else
                root.fontRefused(copier.target);
        }
    }
}
