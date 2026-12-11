#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "style.glsl"
layout(set = 0, binding = 4, std430) readonly buffer Bones { mat4 bones[]; };
layout(location = 0) in vec3 in_pos;
layout(location = 1) in vec2 in_normal;
layout(location = 2) in vec4 in_color;
layout(location = 3) in vec4 in_mat;
layout(location = 4) in uvec4 in_bones;
layout(location = 5) in vec4 in_weights;
layout(location = 6) in vec4 in_inst;
layout(location = 7) in vec4 in_team;
layout(location = 8) in vec4 in_hue;
layout(location = 9) in vec4 in_hit;
layout(location = 10) in vec2 in_fade_pal;
layout(location = 11) in vec2 in_uv;
layout(location = 12) in vec4 in_tan;
layout(location = 0) out vec3 v_pos;
layout(location = 1) out vec3 v_normal;
layout(location = 2) out vec4 v_color;
layout(location = 3) out vec4 v_mat;
layout(location = 4) out vec3 v_bind;
layout(location = 5) flat out uint v_fam;
layout(location = 6) flat out vec4 v_inst;
layout(location = 7) flat out vec4 v_hue;
layout(location = 8) flat out float v_freq;
layout(location = 9) flat out vec4 v_hit;
layout(location = 10) flat out float v_fade;
layout(location = 11) out vec2 v_uv;
layout(location = 12) out vec4 v_tan;

vec3 unpackNormal(vec2 e) {
    vec3 n = vec3(e.x, 1.0 - abs(e.x) - abs(e.y), e.y);
    if (n.y < 0.0) {
        vec2 s = vec2(n.x >= 0.0 ? 1.0 : -1.0, n.z >= 0.0 ? 1.0 : -1.0);
        n.xz = (1.0 - abs(n.zx)) * s;
    }
    return normalize(n);
}

void main() {
    uint base = uint(in_inst.x + 0.5);
    mat4 m = bones[base + in_bones.x] * in_weights.x + bones[base + in_bones.y] * in_weights.y;
    vec4 p = m * vec4(in_pos, 1.0);
    v_pos = p.xyz;
    vec3 s = vec3(dot(m[0].xyz, m[0].xyz), dot(m[1].xyz, m[1].xyz), dot(m[2].xyz, m[2].xyz));
    vec3 ln = unpackNormal(in_normal);
    v_normal = mat3(m) * (ln / max(s, vec3(1e-6)));
    v_uv = in_uv;
    v_tan = vec4(mat3(m) * in_tan.xyz, in_tan.w);
    v_fam = in_bones.w;
    v_color = in_color;
    uint pal_slot = uint(in_weights.z * 255.0 + 0.5);
    if (in_fade_pal.y >= -0.5 && pal_slot > 0u) {
        uint pb = uint(in_fade_pal.y + 0.5);
        vec3 pc = in_color.rgb;
        if (pal_slot <= 4u) pc = bones[pb][pal_slot - 1u].rgb;
        else if (pal_slot <= 8u) pc = bones[pb + 1u][pal_slot - 5u].rgb;
        else pc = in_hue.rgb;
        if (pal_slot == 9u && in_bones.w == FAM_anime_eye) {
            v_color.rgb = in_color.a > 0.04 ? pc * in_color.rgb : in_color.rgb;
        } else {
            v_color.rgb = pc * in_color.rgb;
        }
    }
    vec3 team = in_team.rgb * (in_color.a > 0.02 ? 1.0 : 0.74);
    if (in_bones.w == FAM_linen) team = mix(vec3(dot(team, vec3(0.3, 0.5, 0.2))), team, 0.62) * 0.82;
    if (in_inst.z > 9.5) {
        v_color.rgb = mix(v_color.rgb, in_team.rgb, clamp(in_inst.z - 10.0, 0.0, 1.0));
    } else if (in_inst.z > 3.5) {
        v_color.rgb = in_team.rgb;
    } else {
        v_color.rgb = mix(v_color.rgb, team, in_weights.w);
    }
    v_mat = in_mat;
    v_bind = in_pos;
    v_inst = in_inst;
    v_hue = in_hue;
    v_freq = in_team.w;
    v_hit = in_hit;
    v_fade = in_fade_pal.x;
    gl_Position = frame.view_proj * p;
}
