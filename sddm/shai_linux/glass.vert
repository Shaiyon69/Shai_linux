#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 uv;
layout(location = 1) out vec2 screenUv;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float bend;
    vec2 size;
    vec2 screen;
    vec4 tint;
};
void main() {
    uv = qt_MultiTexCoord0;
    gl_Position = qt_Matrix * qt_Vertex;
    // Where this point is on the screen, so the glass follows the item. OpenGL's y axis points up.
    screenUv = vec2(gl_Position.x, -gl_Position.y) / gl_Position.w * 0.5 + 0.5;
}
