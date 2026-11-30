#version 450

layout(location = 0) in vec4 v_color;
layout(location = 0) out vec4 o_color;

void main() {
    vec3 srgb = pow(clamp(v_color.rgb, 0.0, 1.0), vec3(1.0 / 2.2));
    o_color = vec4(srgb, clamp(v_color.a, 0.0, 1.0));
}
