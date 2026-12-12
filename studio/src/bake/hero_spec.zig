const std = @import("std");
const math = @import("ui_kit").math;
const params = @import("../core/params.zig");
const ansur = @import("../core/ansur2.zig");
const spec = @import("../core/spec.zig");
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;

pub const HeroId = enum(u8) { warden = 0, ash = 1, aatrox = 2, riven = 3, fiora = 4, irelia = 5, camille = 6, darius = 7, mordekaiser = 8, volibear = 9, sett = 10 };

pub const BodyArchetype = enum(u8) { body_female_slim = 0, body_female_robe = 1, body_female_armor = 2, body_male_agile = 3, body_male_robe = 4, body_male_heavy = 5, body_yordle = 6, body_beast = 7, body_floating = 8 };

pub const ArchetypeProfile = struct { id: BodyArchetype, params: params.AnatomyParams, rig_height: f32, height: f32, pal: Palette };

pub const Fam = struct {
    pub const gold: u8 = 2;
    pub const silk: u8 = 3;
    pub const glow: u8 = 5;
    pub const anime_skin: u8 = 11;
    pub const anime_hair: u8 = 12;
    pub const anime_cloth: u8 = 13;
    pub const anime_metal: u8 = 14;
    pub const anime_eye: u8 = 15;
};

pub const MatId = struct {
    pub const gold: u8 = 4;
    pub const silk_team: u8 = 5;
    pub const team_glow: u8 = 11;
    pub const anime_accent: u8 = 36;
    pub const anime_skin: u8 = 44;
    pub const anime_hair: u8 = 45;
    pub const anime_cloth: u8 = 46;
    pub const anime_cloth_team: u8 = 47;
    pub const anime_metal: u8 = 48;
    pub const anime_eye: u8 = 49;
    pub const anime_glow: u8 = 50;
};

pub const GameBone = enum(u8) { hips = 0, spine = 1, chest = 2, neck = 3, head = 4, arm_l = 5, fore_l = 6, hand_l = 7, arm_r = 8, fore_r = 9, hand_r = 10, thigh_l = 11, shin_l = 12, foot_l = 13, thigh_r = 14, shin_r = 15, foot_r = 16, weapon = 17, offhand = 18, cape0 = 19, cape1 = 20, cape2 = 21, cape3 = 22, cape4 = 23, skirt_f = 24, skirt_b = 25, skirt_l = 26, skirt_r = 27, shell0 = 28, shell1 = 29, shell2 = 30, shell3 = 31, shell4 = 32, shell5 = 33, shell_r = 34, shell_l = 35 };
pub const game_bone_count = std.enums.values(GameBone).len;

pub const BakeVertex = extern struct { p: [3]f32, n: [2]i16, uv: [2]f16 = .{ 0, 0 }, tan: [4]i8 = .{ 0, 0, 0, 0 }, color: [4]u8, mat: [4]u8, bones: [4]u8, weights: [4]u8 };
pub const BakedOutput = struct { verts: []BakeVertex, indices: []u32 };

pub fn packNormal(nx: f32, ny: f32, nz: f32) [2]i16 {
    const l = @sqrt(nx * nx + ny * ny + nz * nz);
    const inv_l = if (l > 1e-6) 1.0 / l else 0.0;
    const x = if (l > 1e-6) nx * inv_l else 0.0;
    const y = if (l > 1e-6) ny * inv_l else 1.0;
    const z = if (l > 1e-6) nz * inv_l else 0.0;
    const inv = 1.0 / (@abs(x) + @abs(y) + @abs(z));
    var ox = x * inv;
    var oz = z * inv;
    if (y < 0.0) {
        const tx = (1.0 - @abs(oz)) * (if (ox >= 0.0) @as(f32, 1.0) else -1.0);
        oz = (1.0 - @abs(ox)) * (if (oz >= 0.0) @as(f32, 1.0) else -1.0);
        ox = tx;
    }
    return .{ @intFromFloat(std.math.clamp(ox, -1.0, 1.0) * 32767.0), @intFromFloat(std.math.clamp(oz, -1.0, 1.0) * 32767.0) };
}

pub fn unpackNormal(e: [2]i16) [3]f32 {
    var nx = @as(f32, @floatFromInt(e[0])) / 32767.0;
    var nz = @as(f32, @floatFromInt(e[1])) / 32767.0;
    const ny = 1.0 - @abs(nx) - @abs(nz);
    if (ny < 0.0) {
        const tx = (1.0 - @abs(nz)) * (if (nx >= 0.0) @as(f32, 1.0) else -1.0);
        nz = (1.0 - @abs(nx)) * (if (nz >= 0.0) @as(f32, 1.0) else -1.0);
        nx = tx;
    }
    const l = @sqrt(nx * nx + ny * ny + nz * nz);
    return if (l > 1e-6) .{ nx / l, ny / l, nz / l } else .{ 0, 1, 0 };
}

pub fn packTangent(tx: f32, ty: f32, tz: f32, sign: f32) [4]i8 {
    const l = @sqrt(tx * tx + ty * ty + tz * tz);
    const inv = if (l > 1e-6) 1.0 / l else 0.0;
    return .{ @intFromFloat(std.math.clamp(tx * inv, -1.0, 1.0) * 127.0), @intFromFloat(std.math.clamp(ty * inv, -1.0, 1.0) * 127.0), @intFromFloat(std.math.clamp(tz * inv, -1.0, 1.0) * 127.0), @intFromFloat(std.math.clamp(sign, -1.0, 1.0) * 127.0) };
}

pub const HairStyle = enum { martial_topknot, swordsman_ponytail, wild_long, shattered_bob, noble_chignon, ribbon_twin_long, silver_asym_cut, swept_war_mane, horned_obsidian_crown, volibear_wild_mane, sett_crest };
pub const OutfitStyle = enum { heavy_warden, agile_ash, warlord_aatrox, agile_riven, duelist_fiora, dancer_irelia, wire_camille, heavy_darius, overlord_mordekaiser, beast_volibear, sett_coat };
pub const WeaponKind = enum { great_hammer, tang_blade, demon_greatsword, broken_runeblade, gilded_rapier, crystal_fan_blades, wire_scythe_hook, executioner_greataxe, obsidian_core_mace, thunder_claws, composite_gauntlets };

pub const Palette = struct { skin: [3]f32, hair: [3]f32, hair_tip: [3]f32, cloth_pri: [3]f32, cloth_sec: [3]f32, cloth_drk: [3]f32, metal: [3]f32, trim: [3]f32, accent: [3]f32, eye_top: [3]f32, eye_bot: [3]f32 };
pub const HeroProfile = struct { id: HeroId, params: params.AnatomyParams, rig_height: f32, height: f32, hair: HairStyle, outfit: OutfitStyle, weapon: WeaponKind, pal: Palette };

fn srgb(hex: u24) [3]f32 {
    return .{ std.math.pow(f32, @as(f32, @floatFromInt((hex >> 16) & 0xff)) / 255.0, 2.2), std.math.pow(f32, @as(f32, @floatFromInt((hex >> 8) & 0xff)) / 255.0, 2.2), std.math.pow(f32, @as(f32, @floatFromInt(hex & 0xff)) / 255.0, 2.2) };
}

const ParamsPatch = struct { preset: params.PresetId, h: ?f32 = null, head: ?f32 = null, leg: ?f32 = null, arm: ?f32 = null, rob: ?f32 = null, sh: ?f32 = null, rib_w: ?f32 = null, rib_d: ?f32 = null, pel: ?f32 = null, jaw: ?f32 = null, neck_l: ?f32 = null, neck_i: ?f32 = null, mass: ?f32 = null, def: ?f32 = null, fat: ?f32 = null };

fn buildParams(s: ParamsPatch) params.AnatomyParams {
    var p = params.AnatomyParams.fromPreset(s.preset);
    if (s.h) |v| p.global.height_scale = v;
    if (s.head) |v| p.global.head_scale = v;
    if (s.leg) |v| p.global.leg_ratio = v;
    if (s.arm) |v| p.global.arm_ratio = v;
    if (s.rob) |v| p.bone.robustness = v;
    if (s.sh) |v| p.bone.shoulder_width = v;
    if (s.rib_w) |v| p.bone.ribcage_width = v;
    if (s.rib_d) |v| p.bone.ribcage_depth = v;
    if (s.pel) |v| p.bone.pelvis_width = v;
    if (s.jaw) |v| p.bone.jaw_width = v;
    if (s.neck_l) |v| p.bone.neck_length = v;
    if (s.neck_i) |v| p.bone.neck_incline_deg = v;
    if (s.mass) |v| p.muscle.mass = v;
    if (s.def) |v| p.muscle.definition = v;
    if (s.fat) |v| p.fat.body_fat_pct = v;
    p.skin.include_hair = false;
    return p;
}

fn palFromHex(h: [11]u24) Palette {
    var pal: Palette = undefined;
    inline for (@typeInfo(Palette).@"struct".field_names, 0..) |name, i| @field(pal, name) = srgb(h[i]);
    return pal;
}

const HeroRow = struct { id: HeroId, p: ParamsPatch, rig: f32, h: f32, hair: HairStyle, outfit: OutfitStyle, weapon: WeaponKind, hex: [11]u24 };

const hero_rows = [_]HeroRow{
    .{ .id = .warden, .p = .{ .preset = .anime_male, .h = 1.11, .head = 0.86, .leg = 1.13, .rob = 1.06, .sh = 1.26, .rib_w = 1.08, .rib_d = 1.02, .pel = 0.88, .jaw = 0.84, .mass = 1.02, .def = 0.58, .fat = 0.10 }, .rig = 2.04, .h = 2.34, .hair = .martial_topknot, .outfit = .heavy_warden, .weapon = .great_hammer, .hex = .{ 0xE2C1AF, 0x18191C, 0x9BA6B0, 0x181A1E, 0x2A2D34, 0x121316, 0xC4C4BE, 0x3A3E46, 0xFF9A2E, 0x6E3208, 0xFFB338 } },
    .{ .id = .ash, .p = .{ .preset = .anime_male, .h = 1.05, .head = 0.88, .leg = 1.15, .rob = 0.94, .sh = 1.08, .rib_w = 0.98, .pel = 0.88, .jaw = 0.84, .neck_i = 8.0, .mass = 0.88, .def = 0.54, .fat = 0.10 }, .rig = 1.92, .h = 2.14, .hair = .swordsman_ponytail, .outfit = .agile_ash, .weapon = .tang_blade, .hex = .{ 0xE0C0AC, 0x1A1D24, 0x92A4C4, 0x1A1E26, 0x2C323C, 0x12141A, 0xB8BDC4, 0x484F5A, 0xA892FF, 0x34235E, 0xC2AAFF } },
    .{ .id = .aatrox, .p = .{ .preset = .anime_male, .h = 1.09, .leg = 1.12, .head = 0.94, .rob = 1.14, .sh = 1.20, .rib_w = 1.12, .pel = 0.94, .jaw = 0.94, .neck_l = 1.08, .mass = 1.10, .def = 0.68, .fat = 0.11 }, .rig = 2.08, .h = 2.20, .hair = .wild_long, .outfit = .warlord_aatrox, .weapon = .demon_greatsword, .hex = .{ 0xD49F80, 0x211920, 0x8C2323, 0x4B181C, 0xCFC4BC, 0x19151B, 0x27232A, 0xDF9E46, 0xF04438, 0x5B1111, 0xFF5A36 } },
    .{ .id = .riven, .p = .{ .preset = .anime_teen, .h = 0.98, .leg = 0.98, .head = 1.12, .sh = 0.84, .rib_w = 0.88, .jaw = 0.88, .mass = 0.66, .def = 0.42 }, .rig = 1.90, .h = 1.80, .hair = .shattered_bob, .outfit = .agile_riven, .weapon = .broken_runeblade, .hex = .{ 0xE8C0A8, 0xCFD8DC, 0x4BE3B4, 0x233838, 0xD6ECE4, 0x141F22, 0x3B4A4D, 0xC5D2BA, 0x4BE3B4, 0x124E45, 0x5CF2C4 } },
    .{ .id = .fiora, .p = .{ .preset = .anime_teen, .h = 1.00, .leg = 1.14, .sh = 0.92, .pel = 0.82, .jaw = 0.85, .neck_l = 1.10, .mass = 0.70, .def = 0.36 }, .rig = 1.93, .h = 2.00, .hair = .noble_chignon, .outfit = .duelist_fiora, .weapon = .gilded_rapier, .hex = .{ 0xECC6AE, 0x4B1D2C, 0x8D364D, 0x202A40, 0xE2DFD6, 0x151B28, 0x4A5061, 0xF2CE5E, 0xF2CE5E, 0x6B4B0E, 0xFFD86B } },
    .{ .id = .irelia, .p = .{ .preset = .anime_teen, .h = 0.96, .leg = 0.96, .head = 1.18, .sh = 0.80, .rib_w = 0.86, .neck_l = 1.04, .jaw = 0.84, .mass = 0.60, .def = 0.30 }, .rig = 1.86, .h = 1.70, .hair = .ribbon_twin_long, .outfit = .dancer_irelia, .weapon = .crystal_fan_blades, .hex = .{ 0xEED0BE, 0x1C1B26, 0x7B4268, 0x2C2D3B, 0xEAE2E4, 0x191822, 0xD2C8CF, 0xDFB884, 0xEC6EB4, 0x6C1E4D, 0xF482C2 } },
    .{ .id = .camille, .p = .{ .preset = .anime_teen, .h = 1.01, .leg = 1.16, .sh = 0.86, .pel = 0.88, .jaw = 0.86, .neck_l = 1.20, .mass = 0.72, .def = 0.44, .fat = 0.16 }, .rig = 1.94, .h = 2.10, .hair = .silver_asym_cut, .outfit = .wire_camille, .weapon = .wire_scythe_hook, .hex = .{ 0xE5BEAA, 0x9BA7BA, 0x4E6894, 0x1F2C42, 0xCDD9E8, 0x131926, 0x52617A, 0xBAC8DB, 0x8EB8FA, 0x224378, 0xA4C8FF } },
    .{ .id = .darius, .p = .{ .preset = .anime_male, .h = 1.10, .head = 0.88, .leg = 0.98, .rob = 1.40, .sh = 1.35, .rib_w = 1.30, .rib_d = 1.18, .pel = 0.98, .jaw = 1.08, .neck_l = 0.86, .mass = 1.45, .def = 0.70, .fat = 0.12 }, .rig = 2.10, .h = 2.40, .hair = .swept_war_mane, .outfit = .heavy_darius, .weapon = .executioner_greataxe, .hex = .{ 0xCE997C, 0x232227, 0x73322E, 0x3E2323, 0xC2B6AE, 0x1D1819, 0x36363D, 0xB88B58, 0xB83B2E, 0x54120F, 0xE04E3E } },
    .{ .id = .mordekaiser, .p = .{ .preset = .anime_male, .h = 1.12, .head = 0.86, .leg = 0.92, .rob = 1.42, .sh = 1.30, .rib_w = 1.28, .rib_d = 1.30, .pel = 1.22, .neck_l = 0.80, .mass = 1.40, .def = 0.56, .fat = 0.22 }, .rig = 2.14, .h = 2.45, .hair = .horned_obsidian_crown, .outfit = .overlord_mordekaiser, .weapon = .obsidian_core_mace, .hex = .{ 0xC99E8B, 0x1B1926, 0x4E3888, 0x252236, 0xB8B5C8, 0x14131E, 0x222532, 0x9C8AB8, 0x6B48CC, 0x2B1966, 0x8D6BFF } },
    .{ .id = .volibear, .p = .{ .preset = .anime_male, .h = 1.10, .head = 0.86, .leg = 0.90, .arm = 1.15, .rob = 1.45, .sh = 1.35, .rib_w = 1.32, .rib_d = 1.24, .pel = 0.96, .jaw = 1.10, .neck_l = 0.78, .neck_i = 18.0, .mass = 1.50, .def = 0.70, .fat = 0.13 }, .rig = 2.09, .h = 2.50, .hair = .volibear_wild_mane, .outfit = .beast_volibear, .weapon = .thunder_claws, .hex = .{ 0xD7A990, 0xD8E4EB, 0x28C4FF, 0x22303D, 0xCFDCE6, 0x161D26, 0x3B4756, 0xC29D5B, 0x28C4FF, 0x0D4D70, 0x52D4FF } },
    .{ .id = .sett, .p = .{ .preset = .anime_male, .h = 1.08, .arm = 1.14, .leg = 0.94, .head = 0.92, .rob = 1.30, .sh = 1.30, .rib_w = 1.22, .rib_d = 1.14, .neck_l = 0.84, .mass = 1.34, .def = 0.74, .fat = 0.12 }, .rig = 2.06, .h = 2.30, .hair = .sett_crest, .outfit = .sett_coat, .weapon = .composite_gauntlets, .hex = .{ 0xDDA987, 0x9E361E, 0xFF5E2B, 0x3D2E27, 0xBFB3A2, 0x201916, 0x47423F, 0xD89A46, 0xFF5E2B, 0x6E2009, 0xFF7B47 } },
};

pub fn profileOf(id: HeroId) HeroProfile {
    const r = hero_rows[@backingInt(id)];
    std.debug.assert(r.id == id);
    return .{ .id = r.id, .params = buildParams(r.p), .rig_height = r.rig, .height = r.h, .hair = r.hair, .outfit = r.outfit, .weapon = r.weapon, .pal = palFromHex(r.hex) };
}

pub inline fn studioToGame(p: Vec3, scale: f32, ground_y_shift: f32) Vec3 {
    return Vec3.init(p.z * scale, (p.y + ground_y_shift) * scale, -p.x * scale);
}

pub inline fn studioDirToGame(d: Vec3) Vec3 {
    return Vec3.init(d.z, d.y, -d.x).norm();
}

fn vLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

pub const HangRig = struct {
    studio_mats: [spec.bone_count]Mat4,
    game_joints: [spec.bone_count]Vec3,
    scale: f32,
    y_shift: f32,

    pub fn build(sp: spec.CharSpec, rig_height: f32) HangRig {
        const bind = sp.joints();
        var skin: [spec.bone_count]Mat4 = @splat(Mat4.identity);
        var out_joints = bind;
        const down = Vec3.init(0, -1, 0);
        const chains = [_]struct { b: [3]spec.Bone, rot_end: bool }{
            .{ .b = .{ .upper_arm_l, .forearm_l, .hand_l }, .rot_end = true }, .{ .b = .{ .upper_arm_r, .forearm_r, .hand_r }, .rot_end = true },
            .{ .b = .{ .thigh_l, .shin_l, .foot_l }, .rot_end = false },       .{ .b = .{ .thigh_r, .shin_r, .foot_r }, .rot_end = false },
        };
        for (chains) |ch| {
            const b0 = @backingInt(ch.b[0]);
            const b1 = @backingInt(ch.b[1]);
            const b2 = @backingInt(ch.b[2]);
            const j0 = bind[b0];
            const j1 = bind[b1];
            const j2 = bind[b2];
            const l1 = vLen(j1.sub(j0));
            const l2 = vLen(j2.sub(j1));
            const j1_new = Vec3.init(j0.x, j0.y - l1, j0.z);
            const j2_new = Vec3.init(j0.x, j0.y - l1 - l2, j0.z);
            const d2 = j2.sub(j1).norm();
            skin[b0] = rotBetweenAt(j0, j0, j1.sub(j0).norm(), down);
            skin[b1] = rotBetweenAt(j1, j1_new, d2, down);
            skin[b2] = if (ch.rot_end) rotBetweenAt(j2, j2_new, d2, down) else Mat4.translate(j2_new.x - j2.x, j2_new.y - j2.y, j2_new.z - j2.z);
            out_joints[b0] = j0;
            out_joints[b1] = j1_new;
            out_joints[b2] = j2_new;
        }
        return .{ .studio_mats = skin, .game_joints = out_joints, .scale = rig_height / sp.height, .y_shift = 0.0 };
    }

    pub fn withGround(self: HangRig, min_studio_y: f32) HangRig {
        var r = self;
        r.y_shift = -min_studio_y;
        return r;
    }

    pub fn toGame(self: HangRig, studio_pt: Vec3) Vec3 {
        return studioToGame(studio_pt, self.scale, self.y_shift);
    }

    pub fn studioBoneToGame(b: spec.Bone) GameBone {
        const s2g = comptime blk: {
            var t: [spec.bone_count]GameBone = @splat(.chest);
            for (bone_pairs) |bp| t[@backingInt(bp[1])] = bp[0];
            std.debug.assert(bone_pairs.len + 3 == spec.bone_count);
            break :blk t;
        };
        return s2g[@backingInt(b)];
    }
};

fn rotBetweenAt(src_pivot: Vec3, dst_pivot: Vec3, from_dir: Vec3, to_dir: Vec3) Mat4 {
    const a = from_dir.norm();
    const b = to_dir.norm();
    const axis_raw = a.cross(b);
    const sin_a = vLen(axis_raw);
    const cos_a = std.math.clamp(a.dot(b), -1.0, 1.0);
    var r = Mat4.identity;
    if (sin_a > 1e-5) {
        const k = axis_raw.mul(1.0 / sin_a);
        const angle = std.math.atan2(sin_a, cos_a);
        const c = @cos(angle);
        const s = @sin(angle);
        const t = 1.0 - c;
        r = .{ .m = .{
            t * k.x * k.x + c,       t * k.x * k.y + k.z * s, t * k.x * k.z - k.y * s, 0,
            t * k.x * k.y - k.z * s, t * k.y * k.y + c,       t * k.y * k.z + k.x * s, 0,
            t * k.x * k.z + k.y * s, t * k.y * k.z - k.x * s, t * k.z * k.z + c,       0,
            0,                       0,                       0,                       1,
        } };
    }
    return Mat4.translate(dst_pivot.x, dst_pivot.y, dst_pivot.z)
        .mul(r)
        .mul(Mat4.translate(-src_pivot.x, -src_pivot.y, -src_pivot.z));
}

const bone_pairs = [_]struct { GameBone, spec.Bone }{
    .{ .hips, .pelvis },      .{ .spine, .spine_low }, .{ .chest, .chest },
    .{ .neck, .neck },        .{ .head, .head },       .{ .arm_l, .upper_arm_l },
    .{ .fore_l, .forearm_l }, .{ .hand_l, .hand_l },   .{ .arm_r, .upper_arm_r },
    .{ .fore_r, .forearm_r }, .{ .hand_r, .hand_r },   .{ .thigh_l, .thigh_l },
    .{ .shin_l, .shin_l },    .{ .foot_l, .foot_l },   .{ .thigh_r, .thigh_r },
    .{ .shin_r, .shin_r },    .{ .foot_r, .foot_r },
};

inline fn setPivot(out: *[game_bone_count][3]f32, gb: GameBone, v: Vec3) void {
    out[@backingInt(gb)] = .{ v.x, v.y, v.z };
}

pub fn computeParamsPivots(ap: params.AnatomyParams, rig_height: f32) [game_bone_count][3]f32 {
    const sp = ansur.deriveFromParams(ap);
    const hr = HangRig.build(sp, rig_height);
    const j = hr.game_joints;
    const s = hr.scale;

    var out: [game_bone_count][3]f32 = @splat(.{ 0, 1.0, 0 });
    for (bone_pairs) |bp| setPivot(&out, bp[0], studioToGame(j[@backingInt(bp[1])], s, 0));

    const grip_drop = sp.hand_len * 0.55 * s;
    for ([2]struct { GameBone, GameBone }{ .{ .weapon, .hand_r }, .{ .offhand, .hand_l } }) |wp| {
        const g = out[@backingInt(wp[1])];
        out[@backingInt(wp[0])] = .{ g[0], g[1] - grip_drop, g[2] };
    }

    const chest_g = out[@backingInt(GameBone.chest)];
    const hips_g = out[@backingInt(GameBone.hips)];
    for (0..5) |ci| setPivot(&out, @fromBackingInt(@intCast(@backingInt(GameBone.cape0) + ci)), Vec3.init(chest_g[0] - 0.16, chest_g[1] + 0.08 - 0.22 * @as(f32, @floatFromInt(ci)), chest_g[2]));
    for ([4]struct { GameBone, f32, f32 }{ .{ .skirt_f, 0.14, 0 }, .{ .skirt_b, -0.14, 0 }, .{ .skirt_l, 0, -0.16 }, .{ .skirt_r, 0, 0.16 } }) |sk| setPivot(&out, sk[0], Vec3.init(hips_g[0] + sk[1], hips_g[1], hips_g[2] + sk[2]));
    for ([6]f32{ -0.45, 0.42, 1.38, 2.28, 3.30, 4.45 }, 0..) |ang, si| setPivot(&out, @fromBackingInt(@intCast(@backingInt(GameBone.shell0) + si)), Vec3.init(chest_g[0] + @cos(ang) * 0.34, chest_g[1] - 0.04, chest_g[2] + @sin(ang) * 0.34));
    for ([2]struct { GameBone, GameBone, f32 }{ .{ .shell_l, .arm_l, -0.04 }, .{ .shell_r, .arm_r, 0.04 } }) |shd| {
        const g = out[@backingInt(shd[1])];
        out[@backingInt(shd[0])] = .{ g[0], g[1] + 0.08, g[2] + shd[2] };
    }
    return out;
}

pub fn computeGamePivots(id: HeroId) [game_bone_count][3]f32 {
    const prof = profileOf(id);
    return computeParamsPivots(prof.params, prof.rig_height);
}

pub fn computeArchetypePivots(arch: BodyArchetype) [game_bone_count][3]f32 {
    const prof = archetypeProfile(arch);
    return computeParamsPivots(prof.params, prof.rig_height);
}

const ArchRow = struct { id: BodyArchetype, p: ParamsPatch, rig: f32, h: f32 };
const arch_rows = [_]ArchRow{
    .{ .id = .body_female_slim, .p = .{ .preset = .anime_teen, .h = 0.99, .leg = 1.12, .head = 1.06, .sh = 0.84, .rib_w = 0.86, .pel = 0.94, .jaw = 0.84, .neck_l = 1.08, .mass = 0.64, .def = 0.34 }, .rig = 1.92, .h = 1.92 },
    .{ .id = .body_female_robe, .p = .{ .preset = .anime_teen, .h = 0.98, .leg = 1.08, .head = 1.08, .sh = 0.82, .rib_w = 0.84, .pel = 0.92, .jaw = 0.82, .neck_l = 1.10, .mass = 0.58, .def = 0.28 }, .rig = 1.90, .h = 1.88 },
    .{ .id = .body_female_armor, .p = .{ .preset = .anime_teen, .h = 1.03, .leg = 1.14, .head = 0.98, .sh = 0.96, .rib_w = 0.94, .pel = 0.94, .jaw = 0.86, .neck_l = 1.08, .mass = 0.78, .def = 0.44 }, .rig = 1.98, .h = 2.08 },
    .{ .id = .body_male_agile, .p = .{ .preset = .anime_male, .h = 1.02, .leg = 1.08, .rob = 0.92, .sh = 0.98, .rib_w = 0.95, .pel = 0.90, .jaw = 0.86, .mass = 0.86, .def = 0.52, .fat = 0.10 }, .rig = 1.95, .h = 2.02 },
    .{ .id = .body_male_robe, .p = .{ .preset = .anime_male, .h = 1.05, .leg = 1.04, .rob = 0.96, .sh = 1.04, .rib_w = 0.98, .pel = 0.92, .jaw = 0.86, .mass = 0.84, .def = 0.46, .fat = 0.12 }, .rig = 2.00, .h = 2.10 },
    .{ .id = .body_male_heavy, .p = .{ .preset = .anime_male, .h = 1.10, .head = 0.88, .leg = 0.98, .rob = 1.32, .sh = 1.24, .rib_w = 1.18, .rib_d = 1.14, .pel = 0.96, .jaw = 1.02, .neck_l = 0.88, .mass = 1.28, .def = 0.66, .fat = 0.12 }, .rig = 2.08, .h = 2.34 },
    .{ .id = .body_yordle, .p = .{ .preset = .anime_teen, .h = 0.78, .head = 1.32, .leg = 0.78, .arm = 0.92, .rob = 0.95, .sh = 0.86, .rib_w = 0.92, .pel = 0.94, .jaw = 0.96, .neck_l = 0.78, .mass = 0.56, .def = 0.20, .fat = 0.16 }, .rig = 1.56, .h = 1.48 },
    .{ .id = .body_beast, .p = .{ .preset = .anime_male, .h = 1.10, .head = 0.88, .leg = 0.92, .arm = 1.16, .rob = 1.42, .sh = 1.32, .rib_w = 1.28, .rib_d = 1.24, .pel = 1.00, .jaw = 1.10, .neck_l = 0.80, .neck_i = 16.0, .mass = 1.44, .def = 0.68, .fat = 0.14 }, .rig = 2.09, .h = 2.45 },
    .{ .id = .body_floating, .p = .{ .preset = .anime_teen, .h = 1.02, .leg = 1.06, .head = 1.02, .sh = 0.92, .rib_w = 0.90, .pel = 0.88, .neck_l = 1.12, .mass = 0.68, .def = 0.36 }, .rig = 1.96, .h = 2.04 },
};

pub fn archetypeProfile(arch: BodyArchetype) ArchetypeProfile {
    const r = arch_rows[@backingInt(arch)];
    std.debug.assert(r.id == arch);
    return .{ .id = arch, .params = buildParams(r.p), .rig_height = r.rig, .height = r.h, .pal = palFromHex(.{ 0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0xD8D8D8, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0xC0C0C0, 0xFFFFFF }) };
}
