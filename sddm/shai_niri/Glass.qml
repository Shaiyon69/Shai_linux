import QtQuick

// A pane of glass over the blurred wallpaper.
// After editing a shader: /usr/lib/qt6/bin/qsb --qt6 -o glass.frag.qsb glass.frag (same for glass.vert)
Item {
    id: glass

    property var backdrop
    property real radius: 28
    property color tint: Qt.rgba(0.04, 0.05, 0.08, 0.5)

    // Keeps the text readable if the shader cannot run.
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: glass.radius
        color: glass.tint
        visible: shader.status === ShaderEffect.Error
    }

    ShaderEffect {
        id: shader
        anchors.fill: parent
        property var backdrop: glass.backdrop
        property real radius: Math.min(glass.radius, width / 2, height / 2)
        property real bend: 80
        property size size: Qt.size(width, height)
        property size screen: Qt.size(glass.backdrop.width, glass.backdrop.height)
        property color tint: glass.tint
        vertexShader: "glass.vert.qsb"
        fragmentShader: "glass.frag.qsb"
    }
}
