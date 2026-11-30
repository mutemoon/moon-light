#version 450

layout(location = 0) in vec3 in_pos;
layout(location = 1) in vec4 in_color;

layout(std140, binding = 0) uniform UBO {
    mat4 view_proj;
    vec4 eye_pos;
    vec4 light_dir;
    vec4 head_fwd;
    vec4 head_right;
    vec4 head_up;
    vec4 params;
} ubo;

layout(location = 0) out vec4 v_color;

void main() {
    v_color = in_color;
    gl_Position = ubo.view_proj * vec4(in_pos, 1.0);
    // Tiny depth bias forward so lines/markers sitting on bone or muscle cortex never z-fight.
    gl_Position.z -= 0.00018 * gl_Position.w;
}
