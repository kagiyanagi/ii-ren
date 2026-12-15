pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.functions

Singleton {
    id: root
    property QtObject darkColors
    property QtObject lightColors
    property QtObject colors
    property QtObject radius
    property QtObject font
    property QtObject transition
    property QtObject duration
    property string iconsPath: `${Directories.assetsPath}/icons/fluent`
    property bool dark: Appearance.m3colors.darkmode

    readonly property bool transparencyEnabled: Config.options.appearance.transparency.enable
    property real backgroundTransparency: transparencyEnabled ? 0.16 : 0
    property real panelBackgroundTransparency: transparencyEnabled ? 0.14 : 0
    property real panelLayerTransparency: transparencyEnabled ? (root.dark ? 0.9 : 0.7) : 0
    property real contentTransparency: transparencyEnabled ? (root.dark ? 0.87 : 0.5) : 0
    function applyBackgroundTransparency(col) {
        return ColorUtils.applyAlpha(col, 1 - root.backgroundTransparency)
    }
    function applyContentTransparency(col) {
        return ColorUtils.applyAlpha(col, 1 - root.contentTransparency)
    }
    // Waffle's token source: the Windows 11 Fluent palette, which Appearance
    // cannot express. Tagged per line because the design check reads one line.
    lightColors: QtObject {
        id: lightColors
        property color bgPanelBody: "#F2F2F2" // design-ok: Fluent palette
        property color bgPanelSeparator: "#E0E0E0" // design-ok: Fluent palette
        property color bg0: "#EEEEEE" // design-ok: Fluent palette
        property color bg0Border: '#BEBEBE' // design-ok: Fluent palette
        property color bg1Base: "#F7F7F7" // design-ok: Fluent palette
        property color bg1: "#F7F7F7" // design-ok: Fluent palette
        property color bg1Hover: "#F7F7F7" // design-ok: Fluent palette
        property color bg1Active: '#EFEFEF' // design-ok: Fluent palette
        property color bg1Border: '#E9E9E9' // design-ok: Fluent palette
        property color bg2: "#FBFBFB" // design-ok: Fluent palette
        property color bg2Base: "#FBFBFB" // design-ok: Fluent palette
        property color bg2Hover: '#ffffff' // design-ok: Fluent palette
        property color bg2Active: '#eeeeee' // design-ok: Fluent palette
        property color bg2Border: '#E0E0E0' // design-ok: Fluent palette
        property color subfg: "#9E000000" // design-ok: WinUI TextFillColorSecondary
        property color fg: "#E4000000" // design-ok: WinUI TextFillColorPrimary
        property color fg1: "#626262" // design-ok: Fluent palette
        property color inactiveIcon: "#C4C4C4" // design-ok: Fluent palette
        property color controlBgInactive: '#555458' // design-ok: Fluent palette
        property color controlBg: '#807F85' // design-ok: Fluent palette
        property color controlBgHover: '#57575B' // design-ok: Fluent palette
        property color controlFg: "#FFFFFF" // design-ok: Fluent palette
        property color accentUnfocused: "#848484" // design-ok: Fluent palette
        property color link: "#235CCF" // design-ok: Fluent palette
        property color critical: "#C42B1C" // design-ok: WinUI SystemFillColorCritical
        property color caution: "#9D5D00" // design-ok: WinUI SystemFillColorCaution
        property color inputBg: ColorUtils.transparentize(bg0, 0.4)
    }
    darkColors: QtObject {
        id: darkColors
        property color bgPanelBody: '#242424' // design-ok: Fluent palette
        property color bgPanelSeparator: "#191919" // design-ok: Fluent palette
        property color bg0: "#1C1C1C" // design-ok: Fluent palette
        property color bg0Border: "#404040" // design-ok: Fluent palette
        property color bg1Base: '#2C2C2C' // design-ok: Fluent palette
        property color bg1: '#2C2C2C' // design-ok: Fluent palette
        property color bg1Hover: "#292929" // design-ok: Fluent palette
        property color bg1Active: '#252525' // design-ok: Fluent palette
        property color bg1Border: '#bebebe' // design-ok: Fluent palette
        property color bg2Base: "#313131" // design-ok: Fluent palette
        property color bg2: '#313131' // design-ok: Fluent palette
        property color bg2Hover: '#363636' // design-ok: Fluent palette
        property color bg2Active: '#2B2B2B' // design-ok: Fluent palette
        property color bg2Border: '#404040' // design-ok: Fluent palette
        property color subfg: "#C5FFFFFF" // design-ok: WinUI TextFillColorSecondary
        property color fg: "#FFFFFF" // design-ok: WinUI TextFillColorPrimary
        property color fg1: "#D1D1D1" // design-ok: Fluent palette
        property color inactiveIcon: "#494949" // design-ok: Fluent palette
        property color controlBgInactive: "#CDCECF" // design-ok: Fluent palette
        property color controlBg: "#9B9B9B" // design-ok: Fluent palette
        property color controlBgHover: "#CFCED1" // design-ok: Fluent palette
        property color controlFg: "#454545" // design-ok: Fluent palette
        property color accentUnfocused: "#989898" // design-ok: Fluent palette
        property color link: "#A7C9FC" // design-ok: Fluent palette
        property color critical: "#FF99A4" // design-ok: WinUI SystemFillColorCritical
        property color caution: "#FCE100" // design-ok: WinUI SystemFillColorCaution
        property color inputBg: ColorUtils.transparentize(darkColors.bg0, 0.5)
    }
    colors: QtObject {
        id: colors
        // Special - design-ok: Windows 11 Fluent design token
        property color shadow: ColorUtils.transparentize('#161616', 0.62)
        property color ambientShadow: ColorUtils.transparentize("#000000", 0.75)
        property color bgPanelFooterBase: root.dark ? root.darkColors.bg0 : root.lightColors.bg0
        property color bgPanelFooterBackground: ColorUtils.transparentize(root.dark ? root.darkColors.bg0 : root.lightColors.bg0, root.panelBackgroundTransparency)
        property color bgPanelFooter: ColorUtils.transparentize(bgPanelFooterBackground, root.panelLayerTransparency)
        property color bgPanelBodyBase: root.dark ? root.darkColors.bgPanelBody : root.lightColors.bgPanelBody
        property color bgPanelBody: ColorUtils.solveOverlayColor(bgPanelFooterBackground,bgPanelBodyBase, 1 - root.panelLayerTransparency)
        property color bgPanelSeparator: ColorUtils.solveOverlayColor(bgPanelBodyBase, root.dark ? root.darkColors.bgPanelSeparator : root.lightColors.bgPanelSeparator, 1 - root.panelBackgroundTransparency)
        // Layer 0
        property color bg0Base: root.dark ? root.darkColors.bg0 : root.lightColors.bg0
        property color bg0: ColorUtils.transparentize(bg0Base, root.backgroundTransparency)
        property color bg0Border: ColorUtils.transparentize(root.dark ? root.darkColors.bg0Border : root.lightColors.bg0Border, root.backgroundTransparency)
        // Layer 1
        property color bg1Base: root.dark ? root.darkColors.bg1 : root.lightColors.bg1
        property color bg1: ColorUtils.solveOverlayColor(bg0Base, bg1Base, 1 - root.contentTransparency)
        property color bg1Hover: ColorUtils.solveOverlayColor(bg0Base, root.dark ? root.darkColors.bg1Hover : root.lightColors.bg1Hover, 1 - root.contentTransparency)
        property color bg1Active: ColorUtils.solveOverlayColor(bg0Base, root.dark ? root.darkColors.bg1Active : root.lightColors.bg1Active, 1 - root.contentTransparency)
        property color bg1Border: ColorUtils.solveOverlayColor(bg0Base, root.dark ? root.darkColors.bg1Border : root.lightColors.bg1Border, 1 - root.contentTransparency)
        // Layer 2
        property color bg2Base: root.dark ? root.darkColors.bg2 : root.lightColors.bg2
        property color bg2: ColorUtils.solveOverlayColor(bgPanelBodyBase, bg2Base, 1 - root.contentTransparency)
        property color bg2Hover: ColorUtils.solveOverlayColor(bgPanelBodyBase, root.dark ? root.darkColors.bg2Hover : root.lightColors.bg2Hover, 1 - root.contentTransparency)
        property color bg2Active: ColorUtils.solveOverlayColor(bgPanelBodyBase, root.dark ? root.darkColors.bg2Active : root.lightColors.bg2Active, 1 - root.contentTransparency)
        property color bg2Border: ColorUtils.solveOverlayColor(bgPanelBodyBase, root.dark ? root.darkColors.bg2Border : root.lightColors.bg2Border, 1 - root.contentTransparency)
        // Foreground / Text
        property color subfg: root.dark ? root.darkColors.subfg : root.lightColors.subfg
        property color fg: root.dark ? root.darkColors.fg : root.lightColors.fg
        property color fg1: root.dark ? root.darkColors.fg1 : root.lightColors.fg1
        property color inactiveIcon: root.dark ? root.darkColors.inactiveIcon : root.lightColors.inactiveIcon
        property color link: root.dark ? root.darkColors.link : root.lightColors.link
        // Controls
        property color controlBgInactive: root.dark ? root.darkColors.controlBgInactive : root.lightColors.controlBgInactive
        property color controlBg: root.dark ? root.darkColors.controlBg : root.lightColors.controlBg
        property color controlBgHover: root.dark ? root.darkColors.controlBgHover : root.lightColors.controlBgHover
        property color controlFg: root.dark ? root.darkColors.controlFg : root.lightColors.controlFg
        property color inputBg: root.dark ? root.darkColors.inputBg : root.lightColors.inputBg
        // Title bar close button, the same red in both themes
        property color danger: "#C42B1C" // design-ok: Windows 11 caption close button
        property color dangerActive: "#B62D1F" // design-ok: Windows 11 caption close button
        property color critical: root.dark ? root.darkColors.critical : root.lightColors.critical
        property color warning: root.dark ? root.darkColors.caution : root.lightColors.caution
        // Accent
        property color accent: Appearance.colors.colPrimary
        property color accentHover: Appearance.colors.colPrimaryHover
        property color accentActive: Appearance.colors.colPrimaryActive
        property color accentUnfocused: root.dark ? root.darkColors.accentUnfocused : root.lightColors.accentUnfocused
        property color accentFg: ColorUtils.isDark(accent) ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onPrimaryFixed
        property color selection: Appearance.colors.colPrimaryContainer
        property color selectionFg: Appearance.colors.colOnPrimaryContainer
    }

    radius: QtObject {
        id: radius
        property int none: 0
        property int small: 2
        property int medium: 4
        property int large: 8
        property int xLarge: 12
    }

    font: QtObject {
        id: font
        property QtObject family: QtObject {
            property string ui: "Noto Sans"
        }
        property QtObject weight: QtObject { // Noto is not Segoe, so we might use slightly different weights
            property int thin: Font.Normal
            property int regular: Font.Medium
            property int strong: Font.DemiBold
            property int stronger: (Font.DemiBold + 2*Font.Bold) / 3
            property int strongest: Font.Bold
        }
        property QtObject pixelSize: QtObject {
            property real normal: 11
            property real large: 13
            property real larger: 15
            property real xlarger: 17
        }
        property QtObject variableAxes: QtObject {
            property var ui: ({
                "wdth": 25
            })
        }
    }

    // WinUI ControlFaster/Fast/NormalAnimationDuration (microsoft-ui-xaml,
    // CommonStyles/Common_themeresources_any.xaml): 0.083s, 0.167s, 0.250s
    duration: QtObject {
        id: duration
        property int faster: 83 // design-ok: WinUI ControlFasterAnimationDuration
        property int fast: 167 // design-ok: WinUI ControlFastAnimationDuration
        property int normal: 250 // design-ok: WinUI ControlNormalAnimationDuration
    }

    transition: QtObject {
        id: transition

        property int velocity: 850

        property QtObject easing: QtObject {
            property QtObject bezierCurve: QtObject {
                // Named for what they do on entry/exit, not CSS: easeIn decelerates.
                // WinUI ControlFastOutSlowInKeySpline 0,0,0,1 = Fluent 2 curveDecelerateMid
                readonly property list<real> easeIn: [0,0,0,1,1,1] // design-ok: WinUI/Fluent 2 token
                // Fluent 2 curveAccelerateMid
                readonly property list<real> easeOut: [1,0,1,1,1,1] // design-ok: Fluent 2 token
                // Fluent 2 curveEasyEase
                readonly property list<real> easeInOut: [0.33,0,0.67,1,1,1] // design-ok: Fluent 2 token
            }
        }

        property Component color: Component {
            ColorAnimation {
                duration: root.duration.faster
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeIn
            }
        }

        property Component opacity: Component {
            NumberAnimation {
                duration: root.duration.fast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeIn
            }
        }

        property Component resize: Component {
            NumberAnimation {
                duration: root.duration.fast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeIn
            }
        }

        property Component enter: Component {
            NumberAnimation {
                duration: root.duration.normal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeIn
            }
        }

        property Component exit: Component {
            NumberAnimation {
                duration: root.duration.fast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeOut
            }
        }

        property Component move: Component {
            NumberAnimation {
                duration: root.duration.fast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeInOut
            }
        }

        property Component rotate: Component {
            NumberAnimation {
                duration: root.duration.fast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeInOut
            }
        }

        property Component anchor: Component {
            AnchorAnimation {
                duration: root.duration.fast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeIn
            }
        }

        property Component longMovement: Component {
            NumberAnimation {
                duration: root.duration.normal * 2
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeIn
            }
        }

        property Component scroll: Component {
            NumberAnimation {
                duration: root.duration.normal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: transition.easing.bezierCurve.easeIn
            }
        }
    }
}
