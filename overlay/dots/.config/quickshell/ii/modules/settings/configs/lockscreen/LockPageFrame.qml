import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/**
 * A lock screen sub-page: its title, the lock live under it, and the settings scrolling
 * below, so that what a setting changes stays in sight. `stage` replaces the live lock.
 */
Item {
    id: root
    anchors.fill: parent

    property string title: ""
    // True from the start: told once it is loaded, the page would jump down by a header.
    property bool showBackButton: true
    signal goBack()

    property Component stage: Component {
        Loader {
            readonly property real aspect: item?.aspect ?? 16 / 9
            sourceComponent: LockTarget.login ? login : lock
            Component {
                id: lock
                LockPreview {}
            }
            Component {
                id: login
                LoginStage {}
            }
        }
    }
    readonly property alias stageItem: stageLoader.item
    readonly property alias flickable: page.flickable
    property alias contentY: page.contentY
    default property alias contentData: page.contentData

    readonly property real aspect: stageLoader.item?.aspect ?? 16 / 9
    readonly property real stageHeight: Math.round(Math.min(root.width / root.aspect, Math.max(200, root.height * 0.42)))

    ConfigSubPageHeader {
        id: header
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        visible: root.showBackButton
        title: root.title
        onBack: root.goBack()
    }
    Loader {
        id: stageLoader
        anchors {
            top: root.showBackButton ? header.bottom : parent.top
            topMargin: root.showBackButton ? 12 : 0
            horizontalCenter: parent.horizontalCenter
        }
        width: Math.round(root.stageHeight * root.aspect)
        height: root.stageHeight
        sourceComponent: root.stage
    }
    Item {
        anchors {
            top: stageLoader.bottom
            topMargin: 12
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        ContentPage {
            id: page
            anchors.fill: parent
            forceWidth: false
        }
    }
}
