#version 440
layout(location = 0) in vec2 uv;
layout(location = 1) in vec2 screenUv;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float bend;
    vec2 size;
    vec2 screen;
    vec4 tint;
};
layout(binding = 1) uniform sampler2D backdrop;

// Distance to the edge of the rounded box, negative inside.
float box(vec2 p) {
    vec2 q = abs(p) - size * 0.5 + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

void main() {
    vec2 p = (uv - 0.5) * size;
    float d = box(p);
    vec2 normal = normalize(vec2(box(p + vec2(1, 0)) - box(p - vec2(1, 0)),
                                 box(p + vec2(0, 1)) - box(p - vec2(0, 1))) + 1e-5);
    // The rim bends the picture like a lens; the middle stays straight.
    float width = min(28.0, min(size.x, size.y) * 0.5);
    float edge = clamp(1.0 + d / width, 0.0, 1.0);
    vec2 shift = -normal * edge * edge * bend / screen;
    vec3 color = vec3(texture(backdrop, screenUv + shift * 1.08).r,
                      texture(backdrop, screenUv + shift).g,
                      texture(backdrop, screenUv + shift * 0.92).b);
    color = mix(color, tint.rgb, tint.a);
    // Light from the top left, with a weaker reflection opposite.
    float facing = dot(normal, normalize(vec2(-0.6, -1.0)));
    float rim = smoothstep(-2.0, -0.5, d);
    color += rim * (0.10 + 0.45 * max(facing, 0.0) + 0.20 * max(-facing, 0.0));
    color += edge * edge * 0.05;
    float alpha = clamp(0.5 - d, 0.0, 1.0) * qt_Opacity;
    fragColor = vec4(clamp(color, 0.0, 1.0) * alpha, alpha);
}
