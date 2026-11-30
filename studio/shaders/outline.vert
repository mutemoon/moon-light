#version 450

layout(location = 0) in vec3 in_pos;
layout(location = 1) in vec3 in_geo_n;
layout(location = 2) in vec3 in_shade_n;
layout(location = 3) in vec3 in_smooth_n;
layout(location = 4) in vec2 in_uv;
layout(location = 5) in vec2 in_quad_uv;
layout(location = 6) in vec4 in_color;
layout(location = 7) in vec4 in_meta;

layout(std140, binding = 0) uniform UBO {
    mat4 view_proj;
    vec4 eye_pos;     // xyz = camera, w = view_mode
    vec4 light_dir;
    vec4 head_fwd;    // w = outline_scale
    vec4 head_right;  // w = screen_h
    vec4 head_up;
    vec4 params;
} ubo;

layout(location = 0) out vec4 v_color;
layout(location = 1) out float v_region;
layout(location = 2) out vec3 v_pos;

void main() {
    float width = in_meta.y * ubo.head_fwd.w;
    vec3 sn = normalize(in_smooth_n);
    // Distance-compensated smooth extrusion so outlines look crisp both in full-body and face close-ups!
    float dist = length(ubo.eye_pos.xyz - in_pos);
    float ext = width * clamp(dist * 0.48, 0.32, 1.45);
    vec3 pos = in_pos + sn * ext;
    gl_Position = ubo.view_proj * vec4(pos, 1.0);
    // Slight depth bias pushes outlines cleanly behind interior edges
    gl_Position.z += 0.00018 * gl_Position.w;
    v_color = in_color;
    v_region = in_meta.x;
    v_pos = in_pos;
}
