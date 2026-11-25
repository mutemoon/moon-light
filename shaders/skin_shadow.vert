#version 450
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
layout(set = 0, binding = 4, std430) readonly buffer Bones { mat4 bones[]; };
layout(location = 0) in vec3 in_pos;
layout(location = 4) in uvec4 in_bones;
layout(location = 5) in vec4 in_weights;
layout(location = 6) in vec4 in_inst;

void main() {
    uint base = uint(in_inst.x + 0.5);
    mat4 m = bones[base + in_bones.x] * in_weights.x + bones[base + in_bones.y] * in_weights.y;
    gl_Position = frame.light_proj * m * vec4(in_pos, 1.0);
}
