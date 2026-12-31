import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.settings.configs.lockscreen

/** Settings → Lock screen → Login screen → Background: the lock's effects and looks, and depth. */
LoginPageFrame {
    id: pageRoot
    title: Translation.tr("Login background")

    readonly property var look: LoginScreen.conf.look

    stage: Component {
        LoginStage {
            trying: looks.hoveredPreset
        }
    }

    // As LockHero lays them under the lock.
    Item {
        id: effects
        readonly property int gap: 12
        readonly property bool wide: effects.width >= 620
        visible: pageRoot.own
        Layout.fillWidth: true
        // The ring of the chosen look stands `inset` outside its picture; the page would cut it off.
        implicitHeight: effects.wide ? looks.fillHeight : pane.implicitHeight + effects.gap + looks.implicitHeight

        LockEffectsPane {
            id: pane
            lock: pageRoot.look
            y: effects.wide ? looks.inset : 0
            width: effects.wide ? Math.round(Math.max(300, Math.min(520, (effects.width - effects.gap) * 0.55))) : effects.width
            presetName: looks.chosenName
            tryingName: looks.hoveredPreset ? looks.names[looks.hoveredPreset.id] : ""
        }
        LockPresetStrip {
            id: looks
            lock: pageRoot.look
            path: FileUtils.trimFileProtocol(LoginScreen.pictures[""].path)
            aspect: pageRoot.aspect
            x: effects.wide ? pane.width + effects.gap - looks.inset : 0
            y: effects.wide ? 0 : pane.implicitHeight + effects.gap
            width: effects.width - looks.x
            fillHeight: effects.wide ? pane.implicitHeight + looks.inset * 2 : -1
        }
    }

    ContentSection {
        visible: pageRoot.own
        icon: "layers"
        title: Translation.tr("Depth")
        ConfigSwitch {
            buttonIcon: "layers"
            text: Translation.tr("Wallpaper subject in front of the login clock")
            checked: pageRoot.look.depth.enable
            onCheckedChanged: pageRoot.look.depth.enable = checked
            StyledToolTip {
                text: Translation.tr("The clock stands behind the person or thing in the picture.")
            }
        }
        LockDepthRow {
            visible: pageRoot.look.depth.enable
        }
        ConfigSlider {
            visible: pageRoot.look.depth.enable
            buttonIcon: "opacity"
            text: Translation.tr("Login subject opacity")
            from: 0.1
            to: 1
            stepSize: 0.05
            value: pageRoot.look.depth.opacity
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: pageRoot.look.depth.opacity = Math.round(value * 100) / 100
        }
    }
}
