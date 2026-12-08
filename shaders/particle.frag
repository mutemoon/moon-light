#version 450
#extension GL_GOOGLE_include_directive : require
#include "noise.glsl"
#include "common.glsl"
#include "vfxtex.glsl"
layout(location = 0) in vec2 v_uv;
layout(location = 1) in vec4 v_color;
layout(location = 2) flat in vec4 v_param;
layout(location = 3) flat in vec4 v_tex;
layout(location = 4) flat in vec4 v_tex2;
layout(location = 0) out vec4 o_color;

void main() {
    float r = length(v_uv), a;
    // Saturate in linear space while keeping the HDR peak.
    float peak = max(max(v_color.r, max(v_color.g, v_color.b)), 1e-3);
    vec3 col = pow(v_color.rgb / peak, vec3(2.0)) * peak;
    if (v_param.w < 0.5) col = v_color.rgb;
    int kind = int(v_param.x + 0.5);
    if (v_tex.x >= 0.0) {     // procedural texture layer
        vec2 puv = vfxWarp(v_uv * 0.5 + 0.5, v_tex2, v_param.y, frame.sun.w);
        vec4 s = vfxMask(vfxSample(v_tex, puv, v_param.y, v_param.z, frame.sun.w), v_tex2, v_uv * 0.5 + 0.5, v_param.y, frame.sun.w);
        a = s.r;
        col = v_param.w < 0.5 ? v_color.rgb * (0.45 + 0.85 * s.g) : vfxTint(col, s.g) * (0.85 + 0.3 * s.a);
        if (v_param.x >= 10.0) {
            float fill_u = clamp(v_param.x - 10.0, 0.0, 1.0);
            float py = v_uv.y * 0.5 + 0.5;
            float filled = step(py, fill_u);
            col = mix(col * 0.18, col * 1.45, filled);
            a *= mix(0.65, 1.0, filled);
        }
    } else if (kind == 0) {            // glow
        a = pow(max(1.0 - r, 0.0), 2.0);
    } else if (kind == 1) {     // spark / streak
        a = pow(max(1.0 - abs(v_uv.y), 0.0), 1.5) * pow(max(1.0 - abs(v_uv.x), 0.0), 0.7);
        col += vec3(0.25) * a * length(col);
    } else if (kind == 2) {     // smoke
        float n = fbm(v_uv * 1.8 + v_param.y * 17.0 + v_param.z * 0.8);
        a = smoothstep(1.0, 0.25, r + (n - 0.5) * 1.1);
        col *= 0.65 + 0.7 * n + 0.25 * v_uv.y;
    } else if (kind == 3) {     // four-point star
        vec2 q = abs(v_uv);
        a = pow(max(1.0 - r, 0.0), 2.5) + smoothstep(0.10, 0.0, q.x * q.y * 8.0) * pow(max(1.0 - r, 0.0), 1.5);
    } else if (kind == 4) {     // ring
        a = smoothstep(0.16, 0.0, abs(r - 0.82));
    } else if (kind == 5) {     // flame
        float n = fbm(v_uv * 2.2 + vec2(v_param.y * 23.0, -v_param.z * 2.5));
        a = smoothstep(0.9, 0.1, r + (n - 0.45) * 0.9 + v_param.z * 0.35);
        col = mix(col, col * vec3(1.6, 1.9, 2.4), smoothstep(0.5, 1.0, a));
    } else if (kind == 7) {     // cut: an ink slit with a bright hard edge
        float d = abs(v_uv.x) + pow(abs(v_uv.y), 0.8) * 1.4;
        a = smoothstep(1.0, 0.85, d);
        col *= smoothstep(0.50, 0.62, d);
    } else {                    // feather / leaf sliver
        a = smoothstep(1.0, 0.75, abs(v_uv.x) + pow(abs(v_uv.y), 0.8) * 1.4);
    }
    a *= v_color.a;
    o_color = vec4(col * a, a * (1.0 - v_param.w));
}
