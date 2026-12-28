import QtQuick

/**
 * Quickshell's ClippingRectangle without a border, for a page that is built while it shows.
 * That one takes its rounded mask from an invisible layered Rectangle, whose layer now and
 * then is never drawn: the whole item then stays blank until it is made again. Here the mask
 * comes through a ShaderEffectSource, as the content does.
 */
Item {
    id: root

    property alias color: shader.backgroundColor
    property alias radius: mask.radius
    default property alias contentData: content.data

    // Red is what the shader reads as "inside".
    Rectangle {
        id: mask
        anchors.fill: parent
        color: "red"
    }
    Item {
        id: content
        anchors.fill: parent
    }
    ShaderEffectSource {
        id: maskSource
        hideSource: true
        sourceItem: mask
    }
    ShaderEffectSource {
        id: contentSource
        hideSource: true
        sourceItem: content
    }
    ShaderEffect {
        id: shader
        anchors.fill: parent
        fragmentShader: "qrc:/Quickshell/Widgets/shaders/cliprect.frag.qsb"
        property ShaderEffectSource rect: maskSource
        property color backgroundColor: "transparent"
        property color borderColor: "transparent"
        property ShaderEffectSource content: contentSource
    }
}
