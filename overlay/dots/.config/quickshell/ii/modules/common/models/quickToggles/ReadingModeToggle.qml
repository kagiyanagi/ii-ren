import QtQuick
import qs.services
import qs.modules.common

// The grayscale screen filter in one tap. It is ScreenShader's own state, so the
// tile and the Screen filter dialog always agree; picking another filter turns it off.
QuickToggleModel {
    id: root

    readonly property string shaderName: "grayscale"

    name: Translation.tr("Reading mode")
    statusText: root.toggled ? Translation.tr("On") : Translation.tr("Off")
    tooltipText: Translation.tr("Reading mode | Right-click for screen filters")
    icon: "menu_book"

    available: ScreenShader.findShader(root.shaderName) !== null
    toggled: ScreenShader.activeName === root.shaderName
    mainAction: () => root.toggled ? ScreenShader.clear() : ScreenShader.apply(root.shaderName)
    hasMenu: true
}
