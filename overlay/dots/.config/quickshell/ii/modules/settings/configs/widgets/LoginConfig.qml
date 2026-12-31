import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.settings.configs.lockscreen

/**
 * Settings → Lock screen → Login screen: SDDM's, put in place here, in the lock screen's look
 * or one of its own. That one's pages are the lock screen's, told by LockTarget whose they are.
 */
Item {
    id: root
    anchors.fill: parent

    property bool showBackButton: true
    signal goBack()
    property alias activeSubPage: subPages.activeSubPage

    Component.onCompleted: LoginScreen.refresh()
    LoginTarget {}

    LockPageFrame {
        id: page
        title: Translation.tr("Login screen")
        showBackButton: root.showBackButton
        onGoBack: root.goBack()
        opacity: subPages.slideProgress
        stage: Component {
            LoginStage {}
        }

        // ── In place or not ─────────────────────────────────────────────
        ContentSection {
            icon: "login"
            title: Translation.tr("On this computer")

            NoticeBox {
                visible: LoginScreen.status !== null && !LoginScreen.othersOwn
                materialIcon: !LoginScreen.available ? "block" : LoginScreen.updateAvailable ? "upgrade" : LoginScreen.installed ? "check" : "login"
                text: !LoginScreen.available ? Translation.tr("The login screen is SDDM's work, and SDDM is not installed.")
                    : LoginScreen.job === "install" ? Translation.tr("Putting it in place…")
                    : LoginScreen.job === "remove" ? Translation.tr("Bringing the old one back…")
                    : LoginScreen.updateAvailable ? Translation.tr("A newer login screen came with the shell.")
                    : LoginScreen.overruledBy !== "" ? Translation.tr("It is in place, but does not show yet.")
                    : LoginScreen.installed ? Translation.tr("You see it the next time you log in. Whatever you change here goes along by itself.")
                    : Translation.tr("The picture above can be your login screen. Your password is asked once; the login screen you have now comes back when you take this one off.")

                AppRowButton {
                    visible: LoginScreen.available && (!LoginScreen.installed || LoginScreen.updateAvailable)
                    enabled: LoginScreen.job === ""
                    symbol: LoginScreen.installed ? "upgrade" : "download"
                    label: LoginScreen.installed ? Translation.tr("Update") : Translation.tr("Use it")
                    onClicked: LoginScreen.install()
                }
                AppRowButton {
                    visible: LoginScreen.installed
                    enabled: LoginScreen.job === ""
                    danger: true
                    symbol: "delete"
                    label: Translation.tr("Take it off")
                    tooltip: Translation.tr("The login screen you had before comes back")
                    onClicked: LoginScreen.remove()
                }
            }
            NoticeBox {
                visible: LoginScreen.othersOwn
                materialIcon: "group"
                text: Translation.tr("Another user of this computer put the login screen in place, and it wears their look.")
            }
            NoticeBox {
                visible: LoginScreen.error !== ""
                error: true
                materialIcon: "error"
                text: LoginScreen.error
            }
            NoticeBox {
                visible: LoginScreen.available && !(LoginScreen.status?.running ?? true)
                materialIcon: "info"
                text: Translation.tr("Something other than SDDM greets you when this computer starts, so this screen will not show.")
            }
            NoticeBox {
                visible: LoginScreen.overruledBy !== ""
                error: true
                materialIcon: "warning"
                text: Translation.tr("%1 chooses another theme and has the last word. Without its Current line, this one shows.").arg(LoginScreen.overruledBy)
            }
            NoticeBox {
                visible: LoginScreen.installed && LoginScreen.notes.includes("video")
                materialIcon: "movie"
                text: Translation.tr("The video wallpaper is too big to copy, so one still picture of it stands on the login screen.")
            }
        }

        // ── What it wears ───────────────────────────────────────────────
        ContentSection {
            icon: "palette"
            title: Translation.tr("Look")

            ConfigSwitch {
                buttonIcon: "sync"
                text: Translation.tr("Look like the lock screen")
                checked: LoginScreen.conf.follow
                onCheckedChanged: if (LoginScreen.conf.follow !== checked)
                    LoginScreen.setFollow(checked)
                StyledToolTip {
                    text: Translation.tr("Every change of the lock screen shows on the login screen too. Off, it starts from the lock screen's look and goes its own way.")
                }
            }
            ContentSubsection {
                title: Translation.tr("Login wallpaper")
                icon: "wallpaper"
                Layout.fillWidth: true
                ConfigSelectionArray {
                    readonly property string stored: LoginScreen.conf.wallpaper
                    currentValue: stored === "lock" || stored === "desktop" ? stored : "own"
                    onSelected: value => value === "own" ? picker.open() : LoginScreen.conf.wallpaper = value
                    options: [
                        { displayName: Translation.tr("The lock screen's"), icon: "lock", value: "lock" },
                        { displayName: Translation.tr("The desktop's"), icon: "desktop_windows", value: "desktop" },
                        { displayName: currentValue === "own" ? FileUtils.fileNameForPath(stored) : Translation.tr("Another…"), icon: "folder_open", value: "own" }
                    ]
                    LockFilePicker {
                        id: picker
                        patterns: "*.jpg *.jpeg *.png *.webp *.avif *.bmp *.mp4 *.webm *.mkv *.mov"
                        onPicked: path => LoginScreen.conf.wallpaper = path
                    }
                }
            }
        }

        ContentSection {
            visible: !LoginScreen.conf.follow
            icon: "tune"
            title: Translation.tr("Its own look")

            ConfigSubpageRow {
                buttonIcon: "schedule"
                title: Translation.tr("Login clock")
                description: Translation.tr("Dozens of clocks or your own, fonts, colors, every part")
                configPage: Qt.resolvedUrl("LockClockConfig.qml")
            }
            ConfigSubpageRow {
                buttonIcon: "partly_cloudy_day"
                title: Translation.tr("Login date & weather")
                description: Translation.tr("What the line under the clock says")
                configPage: Qt.resolvedUrl("LockWeatherConfig.qml")
            }
            ConfigSubpageRow {
                buttonIcon: "widgets"
                title: Translation.tr("Login widgets")
                description: Translation.tr("Battery, weather, uptime and this device under the clock")
                configPage: Qt.resolvedUrl("LockWidgetsConfig.qml")
            }
            ConfigSubpageRow {
                buttonIcon: "wallpaper"
                title: Translation.tr("Login background")
                description: Translation.tr("Blur, dim, color, depth")
                configPage: Qt.resolvedUrl("LoginBackgroundConfig.qml")
            }
            ConfigSubpageRow {
                buttonIcon: "dashboard"
                title: Translation.tr("Login layout")
                description: Translation.tr("Where everything stands, what the corners hold, the password field")
                configPage: Qt.resolvedUrl("LoginLayoutConfig.qml")
            }
            ConfigSubpageRow {
                buttonIcon: "brightness_empty"
                title: Translation.tr("Login Always On Display")
                description: Translation.tr("A clock on black once nobody has touched anything for a while")
                configPage: Qt.resolvedUrl("LoginAodConfig.qml")
            }
            AppRowButton {
                Layout.topMargin: 4
                symbol: "content_copy"
                label: Translation.tr("Start again from the lock screen's look")
                onClicked: LoginScreen.copyLock()
            }
        }
    }

    ConfigSubPageHost {
        id: subPages
        anchors.fill: parent
        z: 10
    }
}
