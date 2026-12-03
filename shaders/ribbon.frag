#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
#include "noise.glsl"
#include "vfxtex.glsl"
layout(location = 0) in vec2 v_uv;   // trail: x age, y across (0 outer edge, 1 inner); shell: texture uv
layout(location = 1) in vec4 v_color;
layout(location = 2) in vec4 v_fx;
layout(location = 3) in vec4 v_sh;
layout(location = 4) in float v_rim;
layout(location = 5) flat in vec4 v_m;
layout(location = 0) out vec4 o_color;

void main() {
    vec3 col = srgb(v_color.rgb);
    if (v_fx.x >= 0.0) {
        // Textured shell: dissolving skin, hot core along the hue, brighter at grazing angles.
        vec4 s = vfxMask(vfxSample(v_fx, v_uv, v_sh.y, v_sh.x, frame.sun.w), v_m, v_uv, v_sh.y, frame.sun.w);
        vec3 c = vfxTint(col, s.g) * s.r + col * 1.3 * v_rim * (0.35 + 0.65 * s.a) * smoothstep(0.02, 0.3, s.r);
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
