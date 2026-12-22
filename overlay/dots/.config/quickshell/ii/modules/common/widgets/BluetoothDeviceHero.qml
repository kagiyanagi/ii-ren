import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

/**
 * A Bluetooth device's picture on a primary-container cookie: the heading of
 * the Fast Pair and connected cards. Uses the image set for the device in
 * bluetoothDeviceImages or a bundled one matched by name, else its symbol.
 * The slot keeps its size while an image loads (TASTE 4.1).
 */
Item {
    id: root

    property var device: null
    property int size: 128

    implicitWidth: root.size
    implicitHeight: root.size

    function imageSource(device): string {
        if (!device)
            return "";
        const custom = (Config.options?.bluetoothDeviceImages ?? []).find(d => d.mac === device.address);
        if (custom && custom.image)
            return "file://" + Directories.shellConfig + "/bluetooth_images/" + custom.image;

        const mac = (device.address || "").replace(/:/g, "_").toUpperCase();
        const name = (device.name || device.alias || "").toLowerCase();
        const basePath = Directories.assetsPath ? ("file://" + Directories.assetsPath + "/images/devices/") : "";
        if (mac === "E8_EE_CC_96_31_3A" || name.includes("soundcore") || name.includes("q30"))
            return basePath + "anker_q30_.png";
        if (mac === "68_7D_6B_94_0B_C2" || name.includes("buds 3 pro") || name.includes("buds3 pro"))
            return basePath + "galaxy_buds_3_pro.png";
        if (name.includes("buds 3") || name.includes("buds3"))
            return basePath + "galaxy_buds_3.png";
        if (mac === "64_1B_2F_9B_95_CE" || name.includes("s23"))
            return basePath + "samsung_s23.png";
        if (name.includes("s24"))
            return basePath + "samsung_s24_ultra.png";
        if (name.includes("buds"))
            return basePath + "pixel_buds.png";
        if (name.includes("xbox") || name.includes("elite"))
            return basePath + "xbox_elite_series_2.png";
        return "";
    }

    readonly property string source: root.imageSource(root.device)

    MaterialCookie {
        anchors.fill: parent
        implicitSize: root.size
        color: Appearance.colors.colPrimaryContainer
    }

    Image {
        id: image
        anchors.centerIn: parent
        visible: root.source !== "" && status === Image.Ready
        width: root.size * 0.75
        height: width
        sourceSize.width: width * 2
        sourceSize.height: height * 2
        source: root.source
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
        mipmap: true
    }

    MaterialSymbol {
        anchors.centerIn: parent
        visible: root.source === "" || image.status === Image.Error
        text: Icons.getBluetoothDeviceMaterialSymbol(root.device?.icon ?? "")
        iconSize: root.size * 0.4375
        color: Appearance.colors.colOnPrimaryContainer
    }
}
