import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * A list over the tab, as the translator's language page: it rises in, Esc or Back leaves in
 * half that time, and `dismissed` fires once it is gone, for the host to unload it.
 */
Rectangle {
    id: root

    property string title: ""
    default property alias content: body.data
    /** What fits without scrolling, for a page whose list scrolls itself. */
    readonly property alias viewHeight: flick.height

    signal dismissed()

    function leave(): void {
        entrance.stop();
        if (ClockStyle.reducedMotion)
            root.dismissed();
        else if (!exit.running)
            exit.start();
    }

    color: Appearance.colors.colLayer0
    opacity: ClockStyle.reducedMotion ? 1 : 0
    transform: Translate {
        id: rise
        y: ClockStyle.reducedMotion ? 0 : ClockStyle.enterOffset
    }

    // The tab behind must not answer the keys, so the page takes the focus.
    focus: true
    Component.onCompleted: {
        root.forceActiveFocus();
        if (!ClockStyle.reducedMotion)
            entrance.start();
    }
    Keys.onEscapePressed: root.leave()

    ParallelAnimation {
        id: entrance
        NumberAnimation {
            target: root
            property: "opacity"
            to: 1
            duration: ClockStyle.motionEnter.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        }
        NumberAnimation {
            target: rise
            property: "y"
            to: 0
            duration: ClockStyle.motionEnter.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        }
    }
    ParallelAnimation {
        id: exit
        onFinished: root.dismissed()
        NumberAnimation {
            target: root
            property: "opacity"
            to: 0
            duration: Appearance.animation.surfaceExit.duration
            easing.type: Appearance.animation.surfaceExit.type
            easing.bezierCurve: Appearance.animation.surfaceExit.bezierCurve
        }
        NumberAnimation {
            target: rise
            property: "y"
            to: ClockStyle.enterOffset
            duration: Appearance.animation.surfaceExit.duration
            easing.type: Appearance.animation.surfaceExit.type
            easing.bezierCurve: Appearance.animation.surfaceExit.bezierCurve
        }
    }

    // The page swallows the clicks that land between its controls.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: Appearance.rounding.small
        }
        spacing: ClockStyle.gapSmall

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.topMargin: ClockStyle.gapTiny
            spacing: ClockStyle.gapSmall

            ClockIconButton {
                symbol: "arrow_back"
                tooltip: Translation.tr("Back (Esc)")
                onClicked: root.leave()
            }
            StyledText {
                Layout.fillWidth: true
                text: root.title
                font.family: ClockStyle.fontTitle
                font.variableAxes: ClockStyle.axesTitle
                font.pixelSize: ClockStyle.textTitle
                color: ClockStyle.colOnSurface
                elide: Text.ElideRight
            }
        }

        StyledFlickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: body.implicitHeight

            ColumnLayout {
                id: body
                width: flick.width
            }
        }
    }
}
