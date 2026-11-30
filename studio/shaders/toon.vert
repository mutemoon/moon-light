#version 450

layout(location = 0) in vec3 in_pos;
layout(location = 1) in vec3 in_geo_n;
layout(location = 2) in vec3 in_shade_n;
layout(location = 3) in vec3 in_smooth_n;
layout(location = 4) in vec2 in_uv;
layout(location = 5) in vec2 in_quad_uv;
layout(location = 6) in vec4 in_color; // rgb = albedo, a = cavity AO
layout(location = 7) in vec4 in_meta;  // x = region, y = outline_w, z = spec, w = blush/extra

layout(std140, binding = 0) uniform UBO {
    mat4 view_proj;
    vec4 eye_pos;     // xyz = camera, w = view_mode
    vec4 light_dir;   // xyz = toward sun (norm), w = yaw
    vec4 head_fwd;    // xyz = head forward, w = outline_scale
    vec4 head_right;  // xyz = head right (+x), w = screen_h
    vec4 head_up;     // xyz = head up (+y), w = reserved
    vec4 params;      // x = rim_str, y = sss_str, z = over_hair_alpha, w = reserved
} ubo;

layout(location = 0) out vec3 v_pos;
layout(location = 1) out vec3 v_geo_n;
layout(location = 2) out vec3 v_shade_n;
layout(location = 3) out vec2 v_uv;
layout(location = 4) out vec2 v_quad_uv;
layout(location = 5) out vec4 v_color;
layout(location = 6) out vec4 v_meta;

void main() {
    v_pos = in_pos;
    v_geo_n = normalize(in_geo_n);
    v_shade_n = normalize(in_shade_n);
    v_uv = in_uv;
    v_quad_uv = in_quad_uv;
    v_color = in_color;
    v_meta = in_meta;
    gl_Position = ubo.view_proj * vec4(in_pos, 1.0);
}
