#version 450

layout(location = 0) in vec4 v_color;
layout(location = 1) in float v_region;
layout(location = 2) in vec3 v_pos;

layout(std140, binding = 0) uniform UBO {
    mat4 view_proj;
    vec4 eye_pos;
    vec4 light_dir;
    vec4 head_fwd;
    vec4 head_right;
    vec4 head_up;
    vec4 params;
} ubo;

layout(location = 0) out vec4 o_color;

vec3 toSrgb(vec3 c) {
    return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
}

void main() {
    int mode = int(round(ubo.eye_pos.w));
    if (mode != 0) discard;
    int reg = int(round(v_region));
    if (reg == 12 || reg == 16 || reg == 17) discard; // no heavy outline on stage, fat, or thin veins
    bool is_anat = (reg >= 13 && reg <= 17);
    if (ubo.params.w < -0.5 && !is_anat && v_pos.x < 0.0) discard;

    // Genshin-style colored outlines + subtle anatomical ink outlines
    vec3 col;
    if (reg == 0 || reg == 1 || reg == 2) {
        col = vec3(0.38, 0.20, 0.17);
    } else if (reg == 7) {
        col = vec3(0.32, 0.17, 0.12);
    } else if (reg == 5 || reg == 6) {
        col = vec3(0.16, 0.09, 0.08);
    } else if (reg == 13) {
        col = vec3(0.28, 0.23, 0.17); // dark sepia bone ink
    } else if (reg == 14 || reg == 15) {
        col = vec3(0.18, 0.05, 0.05); // deep burgundy muscle ink
    } else {
        col = v_color.rgb * vec3(0.28, 0.22, 0.24);
    }
    o_color = vec4(toSrgb(col), 1.0);
}
