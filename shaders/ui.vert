#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
layout(location = 0) in vec4 in_rect;   // x, y, w, h in framebuffer pixels
layout(location = 1) in vec4 in_uv;     // atlas uv rect
layout(location = 2) in vec4 in_color;
layout(location = 3) in vec4 in_border; // border rgba
layout(location = 4) in vec4 in_param;  // mode, radius, border width, value
layout(location = 0) out vec2 v_local;
layout(location = 1) out vec2 v_uv;
layout(location = 2) flat out vec4 v_color;
layout(location = 3) flat out vec4 v_border;
layout(location = 4) flat out vec4 v_param;
layout(location = 5) flat out vec2 v_size;

void main() {
    vec2 c = vec2(gl_VertexIndex & 1, (gl_VertexIndex >> 1) & 1);
    vec2 p = in_rect.xy + c * in_rect.zw;
    v_local = c * in_rect.zw;
    v_uv = mix(in_uv.xy, in_uv.zw, c);
    v_color = in_color;
    v_border = in_border;
    v_param = in_param;
    v_size = in_rect.zw;
    gl_Position = vec4(p / frame.screen.xy * 2.0 - 1.0, 0.0, 1.0);
}
