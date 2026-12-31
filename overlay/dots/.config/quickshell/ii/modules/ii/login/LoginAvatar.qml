import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/** Whoever logs in, as the shell draws them: their picture in the shape they chose, or a letter. */
UserProfileAvatar {
    id: root

    // { name, realName, icon }
    property var person: null
    implicitWidth: 32
    implicitHeight: 32
    imageStyle: (root.person?.icon ?? "") !== "" ? "custom" : "expressive"
    imagePath: root.person?.icon ?? ""
    customName: root.person?.realName || root.person?.name || ""
    avatarShape: Config.options.userProfile.avatarShape
}
