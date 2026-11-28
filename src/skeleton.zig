//! Hero skeleton shared by the sculpting tool (bind pose) and the animator.
//! Bind pose: facing +x, +y up, +z right, limbs hanging straight down, 2 units tall.
const std = @import("std");

pub const Bone = enum(u8) {
    hips, spine, chest, neck, head,
    arm_l, fore_l, hand_l, arm_r, fore_r, hand_r,
    thigh_l, shin_l, foot_l, thigh_r, shin_r, foot_r,
    weapon, offhand,
    cape0, cape1, cape2, cape3, cape4,
    skirt_f, skirt_b, skirt_l, skirt_r,
    shell0, shell1, shell2, shell3, shell4, shell5, // breakable body sherds, sector i of 6 from +x toward +z
    shell_r, shell_l, // breakable shoulders
};
pub const count = std.enums.values(Bone).len;

pub const Vertex = extern struct {
    p: [3]f32,
    n: [3]f32,
    color: [4]u8, // rgb (sRGB), emissive
    mat: [4]u8, // metal, rough, ao, edge (128 = flat)
    bones: [4]u8, // two indices, material id (metrics), material family
    weights: [4]u8, // two weights, unused, team-colour fraction
};

/// Mesh blob: 2 x Header per asset (full detail, gameplay LOD), then vertices, then u32 indices.
pub const Header = extern struct { first_index: u32, index_count: u32, first_vertex: u32, vertex_count: u32 };


/// 磐's vat: slumped to his left. Shared by the sculpt, the rig and the sherd pivots.
pub const vat = struct {
    pub const centre = [3]f32{ -0.04, 1.00, -0.02 };
    pub const tilt_x: f32 = -0.50;
    pub const tilt_z: f32 = 0.12;
    /// Sherd boundaries in degrees around the vat axis: one big piece, the rest uneven.
    pub const edges = [7]f32{ -50, 38, 85, 150, 182, 262, 310 };
    pub fn mid(i: usize) f32 {
        return (edges[i] + edges[i + 1]) * 0.5 * std.math.pi / 180.0;
    }
    /// Vat space -> body space.
    pub fn place(q: [3]f32) [3]f32 {
        const cz = @cos(tilt_z);
        const sz = @sin(tilt_z);
        const cx = @cos(tilt_x);
        const sx = @sin(tilt_x);
        const x = q[0] * cz - q[1] * sz;
        const y = q[0] * sz + q[1] * cz;
        return .{ centre[0] + x, centre[1] + y * cx - q[2] * sx, centre[2] + y * sx + q[2] * cx };
    }
};

pub const parent = blk: {
    var p: [count]u8 = @splat(0);
    const set = struct {
        fn f(a: *[count]u8, b: Bone, q: Bone) void {
            a[@intFromEnum(b)] = @intFromEnum(q);
        }
    }.f;
    set(&p, .spine, .hips);
    set(&p, .chest, .spine);
    set(&p, .neck, .chest);
    set(&p, .head, .neck);
    set(&p, .arm_l, .chest);
    set(&p, .fore_l, .arm_l);
    set(&p, .hand_l, .fore_l);
    set(&p, .arm_r, .chest);
    set(&p, .fore_r, .arm_r);
    set(&p, .hand_r, .fore_r);
    set(&p, .shin_l, .thigh_l);
    set(&p, .foot_l, .shin_l);
    set(&p, .shin_r, .thigh_r);
    set(&p, .foot_r, .shin_r);
    set(&p, .weapon, .hand_r);
    set(&p, .offhand, .hand_l);
    set(&p, .cape0, .chest);
    set(&p, .cape1, .cape0);
    set(&p, .cape2, .cape1);
    set(&p, .cape3, .cape2);
    set(&p, .cape4, .cape3);
    for (0..6) |i| p[@intFromEnum(Bone.shell0) + i] = @intFromEnum(Bone.chest);
    set(&p, .shell_r, .chest);
    set(&p, .shell_l, .chest);
    break :blk p;
};

/// Bind positions. Limbs hang straight down so IK lengths are just height differences; sides need not match.
pub fn pivots(hero: usize) [count][3]f32 {
    if (hero == 1) return ash;
    var r: [count][3]f32 = @splat(.{ 0, 1, 0 });
    const P = struct {
        fn f(a: *[count][3]f32, b: Bone, x: f32, y: f32, z: f32) void {
            a[@intFromEnum(b)] = .{ x, y, z };
        }
    }.f;
    P(&r, .hips, 0, 0.74, 0);
    P(&r, .spine, 0, 0.82, 0);
    P(&r, .chest, 0, 0.94, 0);
    P(&r, .neck, 0.36, 1.26, 0.26);
    P(&r, .head, 0.41, 1.30, 0.27);
    P(&r, .arm_r, 0.06, 1.24, 0.46);
    P(&r, .fore_r, 0.06, 0.95, 0.46);
    P(&r, .hand_r, 0.06, 0.68, 0.46);
    P(&r, .arm_l, 0.14, 1.26, -0.70);
    P(&r, .fore_l, 0.14, 0.98, -0.70);
    P(&r, .hand_l, 0.14, 0.72, -0.70);
    P(&r, .thigh_r, 0, 0.68, 0.15);
    P(&r, .shin_r, 0.01, 0.40, 0.15);
    P(&r, .foot_r, 0, 0.10, 0.15);
    P(&r, .thigh_l, 0, 0.68, -0.15);
    P(&r, .shin_l, 0.01, 0.40, -0.15);
    P(&r, .foot_l, 0, 0.10, -0.15);
    P(&r, .weapon, 0.06, 0.59, 0.46);
    P(&r, .offhand, 0.14, 0.63, -0.70);
    for (0..5) |i| r[@intFromEnum(Bone.cape0) + i] = .{ -0.40, 0.98 - 0.17 * @as(f32, @floatFromInt(i)), 0.02 };
    P(&r, .skirt_f, 0.20, 0.76, 0.06);
    P(&r, .skirt_b, -0.20, 0.76, 0);
    P(&r, .skirt_l, 0, 0.76, -0.20);
    P(&r, .skirt_r, 0, 0.76, 0.20);
    for (0..6) |i| {
        const a = vat.mid(i);
        r[@intFromEnum(Bone.shell0) + i] = vat.place(.{ 0.38 * @cos(a), 0.16, 0.42 * @sin(a) });
    }
    P(&r, .shell_r, -0.42, 1.72, -0.34); // broken flue
    P(&r, .shell_l, 0.10, 1.44, -0.66); // porcelain shoulder
    return r;
}

/// 隙: tall and thin, the vase pitched forward so neck and head sit ahead of the hips; long shins for perching.
const ash = blk: {
    var r: [count][3]f32 = @splat(.{ 0, 1.1, 0 });
    const P = struct {
        fn f(a: *[count][3]f32, b: Bone, x: f32, y: f32, z: f32) void {
            a[@intFromEnum(b)] = .{ x, y, z };
        }
    }.f;
    P(&r, .hips, 0, 0.86, 0);
    P(&r, .spine, 0.01, 0.98, 0);
    P(&r, .chest, 0.04, 1.14, 0);
    P(&r, .neck, 0.30, 1.46, 0.01);
    P(&r, .head, 0.33, 1.50, 0.01);
    P(&r, .arm_r, 0.16, 1.36, 0.25);
    P(&r, .fore_r, 0.16, 1.07, 0.26);
    P(&r, .hand_r, 0.16, 0.80, 0.26);
    P(&r, .arm_l, 0.13, 1.34, -0.22);
    P(&r, .fore_l, 0.13, 1.06, -0.23);
    P(&r, .hand_l, 0.13, 0.80, -0.23);
    P(&r, .thigh_r, 0, 0.82, 0.10);
    P(&r, .shin_r, 0.01, 0.46, 0.10);
    P(&r, .foot_r, 0, 0.10, 0.10);
    P(&r, .thigh_l, 0, 0.82, -0.09);
    P(&r, .shin_l, 0.01, 0.47, -0.09);
    P(&r, .foot_l, 0, 0.10, -0.09);
    P(&r, .weapon, 0.16, 0.72, 0.26);
    P(&r, .offhand, 0.13, 0.74, -0.23);
    for (0..5) |i| r[@intFromEnum(Bone.cape0) + i] = .{ -0.17, 0.94 - 0.15 * @as(f32, @floatFromInt(i)), 0.03 };
    P(&r, .skirt_f, 0.14, 0.86, 0.02);
    P(&r, .skirt_b, -0.14, 0.86, 0);
    P(&r, .skirt_l, 0, 0.86, -0.14);
    P(&r, .skirt_r, 0, 0.86, 0.14);
    break :blk r;
};
