//! Hero skeleton shared by the Studio baker (bind pose) and the animator.
//! Bind pose: facing +x, +y up, +z right, limbs hanging straight down, ~2 units tall.
const std = @import("std");
const hs = @import("studio_bake").hero_spec;

pub const Bone = enum(u8) {
    hips, spine, chest, neck, head,
    arm_l, fore_l, hand_l, arm_r, fore_r, hand_r,
    thigh_l, shin_l, foot_l, thigh_r, shin_r, foot_r,
    weapon, offhand,
    cape0, cape1, cape2, cape3, cape4,
    skirt_f, skirt_b, skirt_l, skirt_r,
    shell0, shell1, shell2, shell3, shell4, shell5, // breakable body sherds / guard shields
    shell_r, shell_l, // breakable shoulders
};
pub const count = std.enums.values(Bone).len;

comptime {
    std.debug.assert(count == hs.game_bone_count);
}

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

const hero_pivots = blk: {
    @setEvalBranchQuota(500000);
    const heroes = std.enums.values(hs.HeroId);
    const archs = std.enums.values(hs.BodyArchetype);
    var t: [heroes.len + archs.len][count][3]f32 = undefined;
    for (heroes, 0..) |id, i| t[i] = hs.computeGamePivots(id);
    for (archs, 0..) |arch, i| t[heroes.len + i] = hs.computeArchetypePivots(arch);
    break :blk t;
};

/// Bind positions derived directly from Moon Studio's ANSUR II CharSpec. Limbs hang straight down so IK lengths are exact height differences.
pub fn pivots(hero: usize) [count][3]f32 {
    return hero_pivots[if (hero < hero_pivots.len) hero else 0];
}

const hero_sizes = blk: {
    @setEvalBranchQuota(400000);
    const heroes = std.enums.values(hs.HeroId);
    const archs = std.enums.values(hs.BodyArchetype);
    var t: [heroes.len + archs.len][2]f32 = undefined;
    for (heroes, 0..) |id, i| {
        const p = hs.profileOf(id);
        t[i] = .{ p.height / p.rig_height, p.height };
    }
    for (archs, 0..) |arch, i| {
        const p = hs.archetypeProfile(arch);
        t[heroes.len + i] = .{ p.height / p.rig_height, p.height };
    }
    break :blk t;
};

/// Whole-body scale over the rig (hero_spec `height / rig_height`): clips stay authored at rig size.
pub fn size(hero: usize) f32 {
    return hero_sizes[if (hero < hero_sizes.len) hero else 0][0];
}

/// Silhouette height in rig units, after `size`.
pub fn height(hero: usize) f32 {
    return hero_sizes[if (hero < hero_sizes.len) hero else 0][1];
}
