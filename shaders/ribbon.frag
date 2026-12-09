#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "style.glsl"
#include "noise.glsl"
#include "vfxtex.glsl"
layout(location = 0) in vec2 v_uv;   // trail: x age, y across (0 outer edge, 1 inner); shell: texture uv
layout(location = 1) in vec4 v_color;
layout(location = 2) in vec4 v_fx;
layout(location = 3) in vec4 v_sh;
layout(location = 4) in float v_rim;
layout(location = 5) flat in vec4 v_m;
layout(location = 6) flat in float v_ink;
layout(location = 0) out vec4 o_color;

void main() {
    vec3 col = srgb(v_color.rgb);
    if (v_fx.x >= 0.0) {
        vec2 wuv = vfxWarp(v_uv, v_m, v_sh.y, frame.sun.w);
        vec4 s = vfxMask(vfxSample(v_fx, wuv, v_sh.y, v_sh.x, frame.sun.w), v_m, v_uv, v_sh.y, frame.sun.w);
        if (v_ink > 1.5) {
            vec3 c = srgb(ST_ink) * 0.12 + vfxTint(col, s.g) * (0.30 * s.g + 1.45 * v_rim);
            float a = clamp(v_color.a * max(0.88, s.r), 0.0, 1.0);
            o_color = vec4(c, a);
            return;
        }
        if (v_ink > 0.5) {
            float core_f = smoothstep(0.28, 0.65, s.r);
            vec3 c = mix(srgb(ST_ink) * 0.9, vfxTint(col, s.g), core_f) + col * 1.15 * v_rim * smoothstep(0.05, 0.4, s.r);
            float a = clamp(s.r * v_color.a, 0.0, 1.0);
            o_color = vec4(c * a, a * 0.85);
            return;
        }
        vec3 c = vfxTint(col, s.g) * s.r + col * 1.3 * v_rim * (0.35 + 0.65 * s.a) * smoothstep(0.02, 0.3, s.r);
        o_color = vec4(c * v_color.a, 0.0);
        return;
    }
    if (v_uv.x < -0.5) {
        float y = v_uv.y;
        float edge = smoothstep(0.0, 0.22, y) * smoothstep(1.0, 0.78, y);
        float core = exp(-abs(y - 0.5) * 7.5);
        vec3 c = col * edge * 1.15 + col * core * 1.45;
        o_color = vec4(c * v_color.a, 0.0);
        return;
    }
    float age = v_uv.x, y = v_uv.y;
    float streak = fbm(vec2(age * 2.5 - frame.sun.w * 1.5, y * 11.0));
    float body = smoothstep(1.0, 0.35, y) * smoothstep(0.0, 0.08, y);
    float tail = pow(clamp(1.0 - age, 0.0, 1.0), 1.1);
    float a = body * tail * (0.35 + 0.9 * streak);
    float hot = smoothstep(0.30, 0.04, abs(y - 0.12)) * pow(clamp(1.0 - age, 0.0, 1.0), 3.0);
    // The hot edge brightens along the trail's own hue (no white).
    vec3 c = col * a * 1.6 + col * 1.7 * hot * 1.6;
    o_color = vec4(c * v_color.a, 0.0);
}
