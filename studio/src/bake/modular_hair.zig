//! 30 bone-local modular hairstyles & headgears around `Bone.head` pivot (0,0,0).
//! Open-face spherical skull shell + curved bangs keeps every modular hero's face & eyes visible.
//! Single `pal_slot` per lofted piece prevents cross-ring vertex-slot interpolation bands.
const std = @import("std");
const math = @import("ui_kit").math;
const ansur = @import("../core/ansur2.zig");
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const baker = @import("baker.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;

pub const HairAsset = enum(u8) {
    hair_antlers,
    hair_beast_mane,
    hair_blindfold,
    hair_bob_short,
    hair_bunny_ears,
    hair_flame_crown,
    hair_fox_ears,
    hair_goggles,
    hair_hood_cowl,
    hair_horned_crown,
    hair_ice_helm,
    hair_jackal_helm,
    hair_jester_cap,
    hair_knight_helm,
    hair_long_flow,
    hair_ninja_mask,
    hair_pirate_hat,
    hair_ponytail_high,
    hair_ram_horns,
    hair_scout_cap,
    hair_skull_mask,
    hair_spartan_helm,
    hair_spiky_short,
    hair_sun_crown,
    hair_swept_noble,
    hair_top_hat,
    hair_twin_braids,
    hair_twin_tails,
    hair_void_eye,
    hair_wizard_hat,
};

fn shade(k: f32) [3]f32 {
    const lin = std.math.pow(f32, k, 2.2);
    return .{ lin, lin, lin };
}

fn slot(s: u8, mul: f32, metal: f32, rough: f32, edge: f32, em: f32) mu.PartStyle {
    return .{
        .col = shade(mul),
        .emissive = em,
        .metal = metal,
        .rough = rough,
        .ao = 0.94,
        .edge = edge,
        .mat_id = if (em > 0.05) hs.MatId.anime_glow else if (metal > 0.4) hs.MatId.anime_metal else hs.MatId.anime_hair,
        .fam_id = if (em > 0.05) hs.Fam.glow else if (metal > 0.4) hs.Fam.anime_metal else hs.Fam.anime_hair,
        .pal_slot = s,
    };
}

const HeadMetrics = struct {
    c: Vec3,
    crown_y: f32,
    eye_y: f32,
    rx: f32,
    ry: f32,
    rz: f32,
};

fn refHeadMetrics() HeadMetrics {
    const prof = hs.archetypeProfile(.body_female_slim);
    const sp = ansur.deriveFromParams(prof.params);
    const hr = hs.HangRig.build(sp, prof.rig_height);
    const piv = hs.computeArchetypePivots(.body_female_slim)[@intFromEnum(hs.GameBone.head)];
    const pv = Vec3.init(piv[0], piv[1], piv[2]);
    const center = hr.toGame(Vec3.init(0, sp.headCenterY(), 0.004)).sub(pv);
    const crown = hr.toGame(Vec3.init(0, sp.yCrown(), 0)).sub(pv);
    const eye = hr.toGame(Vec3.init(0, sp.yEye(), 0)).sub(pv);
    return .{
        .c = center,
        .crown_y = crown.y,
        .eye_y = eye.y,
        .rx = sp.head_d * 0.50 * hr.scale,
        .ry = sp.head_h * 0.50 * hr.scale,
        .rz = sp.head_w * 0.50 * hr.scale,
    };
}

const bone: hs.GameBone = .hips;

/// Open-face spherical hair shell (`hair_guofeng` proportions) leaving eyes, nose & mouth cleanly exposed.
fn addSkullCap(out: *BakeMesh, m: HeadMetrics, st_root: mu.PartStyle, st_tip: mu.PartStyle, with_bangs: bool) !void {
    const N_PHI: usize = 5;
    const N_THETA: usize = 14;
    var grid: [N_PHI + 1][N_THETA]u32 = undefined;
    for (0..N_PHI + 1) |pi| {
        const fp = @as(f32, @floatFromInt(pi)) / @as(f32, N_PHI);
        const phi = -0.35 + fp * (std.math.pi * 0.5 + 0.35);
        const cp = @cos(phi);
        const sp_a = @sin(phi);
        for (0..N_THETA) |ti| {
            const theta = @as(f32, @floatFromInt(ti)) * std.math.tau / @as(f32, N_THETA);
            const ct = @cos(theta);
            const st_a = @sin(theta);
            const front_lift = std.math.clamp((ct - 0.18) / 0.82, 0.0, 1.0);
            const min_y_frac = -0.35 + front_lift * 0.88;
            const y_frac = @max(sp_a, min_y_frac);
            const r_scale = 1.12 + 0.04 * (1.0 - fp);
            const p = m.c.add(Vec3.init(ct * cp * m.rx * r_scale, y_frac * m.ry * 1.10, st_a * cp * m.rz * r_scale));
            const n = p.sub(m.c).norm();
            grid[pi][ti] = try out.addVert(mu.makeVertex(p, n, st_root, bone, 1.0, bone));
        }
    }
    for (0..N_PHI) |pi| {
        for (0..N_THETA) |ti| {
            const tn = (ti + 1) % N_THETA;
            try out.addQuad(grid[pi][ti], grid[pi][tn], grid[pi + 1][tn], grid[pi + 1][ti]);
        }
    }

    if (!with_bangs) return;
    // Curved forehead bangs (clear of eyes) + temple cheek locks
    for (0..5) |bi| {
        const f = @as(f32, @floatFromInt(bi)) / 4.0 * 2.0 - 1.0;
        const yaw = f * 0.68 + (if (bi % 2 == 0) @as(f32, 0.05) else -0.04);
        const dir = Vec3.init(@cos(yaw), 0, @sin(yaw)).norm();
        const right = Vec3.init(-dir.z, 0, dir.x);
        const root = m.c.add(Vec3.init(dir.x * m.rx * 1.02, m.ry * 0.90, dir.z * m.rz * 1.02));
        const mid = m.c.add(Vec3.init(dir.x * m.rx * 1.22, m.ry * 0.56, dir.z * m.rz * 1.22));
        const tip = m.c.add(Vec3.init(dir.x * m.rx * 1.16, m.ry * (0.20 + 0.14 * @abs(f)), dir.z * m.rz * 1.18));
        try mu.addThickRibbon(out, &.{
            .{ .p = root, .right = right, .half_w = 0.025, .thick = 0.014, .st = st_root, .b0 = bone },
            .{ .p = mid, .right = right, .half_w = 0.020, .thick = 0.011, .st = st_root, .b0 = bone },
            .{ .p = tip, .right = right, .half_w = 0.006, .thick = 0.005, .st = st_tip, .b0 = bone },
        });
    }
    for ([2]f32{ -1.0, 1.0 }) |side| {
        const p0 = m.c.add(Vec3.init(m.rx * 0.32, m.ry * 0.55, side * m.rz * 1.10));
        const p1 = m.c.add(Vec3.init(m.rx * 0.46, 0.0, side * m.rz * 1.16));
        const p2 = m.c.add(Vec3.init(m.rx * 0.56, -m.ry * 0.65, side * m.rz * 1.00));
        try mu.addThickRibbon(out, &.{
            .{ .p = p0, .right = Vec3.init(1, 0, 0), .half_w = 0.024, .thick = 0.015, .st = st_root, .b0 = bone },
            .{ .p = p1, .right = Vec3.init(1, 0, 0), .half_w = 0.020, .thick = 0.012, .st = st_root, .b0 = bone },
            .{ .p = p2, .right = Vec3.init(1, 0, 0), .half_w = 0.006, .thick = 0.005, .st = st_tip, .b0 = bone },
        });
    }
}

fn addBackLocks(out: *BakeMesh, m: HeadMetrics, st_root: mu.PartStyle, st_tip: mu.PartStyle, len: f32, spread_z: f32) !void {
    const locks = [_]f32{ -0.7, -0.24, 0.24, 0.7 };
    for (locks) |f| {
        const top = m.c.add(Vec3.init(-m.rx * 0.85, m.ry * 0.35, f * m.rz * 0.90));
        const mid = m.c.add(Vec3.init(-m.rx * 1.25 - 0.03, -len * 0.45, f * m.rz * (0.98 + spread_z)));
        const tip = m.c.add(Vec3.init(-m.rx * 1.32 - 0.06, -len, f * m.rz * (1.06 + spread_z)));
        try mu.addThickRibbon(out, &.{
            .{ .p = top, .right = Vec3.init(0, 0, 1), .half_w = 0.040, .thick = 0.020, .st = st_root, .b0 = bone },
            .{ .p = mid, .right = Vec3.init(0, 0, 1), .half_w = 0.032, .thick = 0.015, .st = st_root, .b0 = bone },
            .{ .p = tip, .right = Vec3.init(0, 0, 1), .half_w = 0.008, .thick = 0.006, .st = st_tip, .b0 = bone },
        });
    }
}

/// Sculpted domed helmet (single `st_m` slot on main dome + separate brow crest & visor).
fn addFullHelm(out: *BakeMesh, m: HeadMetrics, st_m: mu.PartStyle, st_t: mu.PartStyle, st_g: mu.PartStyle, segs: usize, visor_slit: bool) !void {
    const rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(m.c.x, m.c.y - m.ry * 0.86, 0), .rx = m.rx + 0.024, .rz = m.rz + 0.022, .st = st_m, .b0 = bone },
        .{ .center = Vec3.init(m.c.x, m.c.y, 0), .rx = m.rx + 0.030, .rz = m.rz + 0.028, .st = st_m, .b0 = bone },
        .{ .center = Vec3.init(m.c.x, m.c.y + m.ry * 0.62, 0), .rx = (m.rx + 0.026) * 0.86, .rz = (m.rz + 0.024) * 0.86, .st = st_m, .b0 = bone },
        .{ .center = Vec3.init(m.c.x, m.crown_y + 0.014, 0), .rx = 0.024, .rz = 0.024, .st = st_m, .b0 = bone },
    };
    try mu.addLoftedTube(out, &rings, segs, true, true);
    // Separate brow band (single `st_t` slot)
    const brow = [_]mu.RingSpec{
        .{ .center = Vec3.init(m.c.x, m.c.y + m.ry * 0.42, 0), .rx = m.rx + 0.030, .rz = m.rz + 0.028, .st = st_t, .b0 = bone },
        .{ .center = Vec3.init(m.c.x, m.c.y + m.ry * 0.56, 0), .rx = m.rx + 0.026, .rz = m.rz + 0.024, .st = st_t, .b0 = bone },
    };
    try mu.addLoftedTube(out, &brow, segs, false, true);
    if (visor_slit) {
        try mu.addBox(out, Vec3.init(m.c.x + m.rx + 0.018, m.eye_y + 0.004, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.018, 0.014, m.rz * 0.72 }, st_g, bone);
    }
}

fn buildHair(out: *BakeMesh, kind: HairAsset, lod_level: u8) !void {
    const m = refHeadMetrics();
    const s8: usize = if (lod_level == 0) 10 else 8;
    const h0 = slot(2, 1.0, 0.0, 0.44, 0.56, 0.0);
    const h1 = slot(3, 1.0, 0.0, 0.42, 0.58, 0.0);
    const met = slot(7, 1.0, 0.82, 0.30, 0.68, 0.0);
    const trm = slot(8, 1.0, 0.88, 0.24, 0.76, 0.0);
    const acc = slot(9, 1.0, 0.12, 0.30, 0.65, 0.38);

    switch (kind) {
        .hair_long_flow => {
            try addSkullCap(out, m, h0, h1, true);
            try addBackLocks(out, m, h0, h1, 0.54, 0.16);
        },
        .hair_bob_short => {
            try addSkullCap(out, m, h0, h1, true);
            try addBackLocks(out, m, h0, h1, 0.20, 0.06);
        },
        .hair_spiky_short => {
            try addSkullCap(out, m, h0, h1, true);
            for (0..6) |i| {
                const a = -1.0 + 2.0 * @as(f32, @floatFromInt(i)) / 5.0;
                const p0 = Vec3.init(m.c.x + @cos(a) * 0.03, m.crown_y - 0.01, @sin(a) * 0.06);
                const p1 = Vec3.init(m.c.x - 0.05 + @cos(a) * 0.06, m.crown_y + 0.09 + @as(f32, @floatFromInt(i % 2)) * 0.03, @sin(a) * 0.11);
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 1, 0), .{ 0.032, 0.022 }, .{ 0.004, 0.004 }, 4, h1, bone);
            }
        },
        .hair_swept_noble => {
            try addSkullCap(out, m, h0, h1, true);
            for (0..5) |i| {
                const sz = -0.8 + 0.4 * @as(f32, @floatFromInt(i));
                const p0 = Vec3.init(m.c.x + 0.03, m.crown_y - 0.01, sz * 0.07);
                const p1 = Vec3.init(m.c.x - 0.12, m.crown_y + 0.05, sz * 0.10);
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 1, 0), .{ 0.032, 0.024 }, .{ 0.008, 0.008 }, 4, h1, bone);
            }
            try addBackLocks(out, m, h0, h1, 0.26, 0.05);
        },
        .hair_ponytail_high => {
            try addSkullCap(out, m, h0, h1, true);
            try mu.addSphere(out, Vec3.init(m.c.x - m.rx * 0.98, m.crown_y - 0.01, 0), 0.032, 6, trm, bone);
            const p0 = Vec3.init(m.c.x - m.rx * 1.0, m.crown_y - 0.01, 0);
            const p1 = Vec3.init(m.c.x - m.rx - 0.13, m.c.y - 0.05, 0);
            const p2 = Vec3.init(m.c.x - m.rx - 0.18, m.c.y - 0.42, 0);
            try mu.addOrientedPrism(out, p0, p1, Vec3.init(1, 0, 0), .{ 0.042, 0.042 }, .{ 0.054, 0.054 }, 6, h0, bone);
            try mu.addOrientedPrism(out, p1, p2, Vec3.init(1, 0, 0), .{ 0.054, 0.054 }, .{ 0.009, 0.009 }, 6, h1, bone);
        },
        .hair_twin_tails => {
            try addSkullCap(out, m, h0, h1, true);
            for ([2]f32{ -1, 1 }) |sz| {
                const top = Vec3.init(m.c.x - 0.03, m.crown_y - 0.02, sz * (m.rz + 0.025));
                const mid = Vec3.init(m.c.x - 0.06, m.c.y - 0.08, sz * (m.rz + 0.13));
                const bot = Vec3.init(m.c.x - 0.08, m.c.y - 0.54, sz * (m.rz + 0.18));
                try mu.addSphere(out, top, 0.026, 6, acc, bone);
                try mu.addOrientedPrism(out, top, mid, Vec3.init(1, 0, 0), .{ 0.034, 0.034 }, .{ 0.044, 0.044 }, 6, h0, bone);
                try mu.addOrientedPrism(out, mid, bot, Vec3.init(1, 0, 0), .{ 0.044, 0.044 }, .{ 0.008, 0.008 }, 6, h1, bone);
            }
        },
        .hair_twin_braids => {
            try addSkullCap(out, m, h0, h1, true);
            for ([2]f32{ -1, 1 }) |sz| {
                const top = Vec3.init(m.c.x - 0.04, m.c.y, sz * (m.rz + 0.01));
                const mid = Vec3.init(m.c.x + 0.03, m.c.y - 0.24, sz * (m.rz + 0.04));
                const bot = Vec3.init(m.c.x + 0.05, m.c.y - 0.50, sz * (m.rz + 0.02));
                try mu.addOrientedPrism(out, top, mid, Vec3.init(1, 0, 0), .{ 0.024, 0.024 }, .{ 0.022, 0.022 }, 6, h0, bone);
                try mu.addOrientedPrism(out, mid, bot, Vec3.init(1, 0, 0), .{ 0.022, 0.022 }, .{ 0.008, 0.008 }, 6, h1, bone);
                try mu.addSphere(out, bot, 0.018, 6, trm, bone);
            }
        },
        .hair_fox_ears => {
            try addSkullCap(out, m, h0, h1, true);
            try addBackLocks(out, m, h0, h1, 0.42, 0.12);
            for ([2]f32{ -1, 1 }) |sz| {
                const e0 = Vec3.init(m.c.x + 0.01, m.crown_y - 0.02, sz * 0.065);
                const e1 = Vec3.init(m.c.x + 0.02, m.crown_y + 0.12, sz * 0.112);
                try mu.addOrientedPrism(out, e0, e1, Vec3.init(1, 0, 0), .{ 0.032, 0.022 }, .{ 0.004, 0.004 }, 4, h1, bone);
            }
        },
        .hair_bunny_ears => {
            try addSkullCap(out, m, h0, h1, true);
            for ([2]f32{ -1, 1 }) |sz| {
                const e0 = Vec3.init(m.c.x, m.crown_y - 0.02, sz * 0.052);
                const e1 = Vec3.init(m.c.x - 0.04, m.crown_y + 0.21, sz * 0.092);
                try mu.addOrientedPrism(out, e0, e1, Vec3.init(1, 0, 0), .{ 0.024, 0.034 }, .{ 0.013, 0.018 }, 6, h1, bone);
            }
        },
        .hair_antlers => {
            try addSkullCap(out, m, h0, h1, true);
            try addBackLocks(out, m, h0, h1, 0.40, 0.10);
            for ([2]f32{ -1, 1 }) |sz| {
                const b0 = Vec3.init(m.c.x + 0.02, m.crown_y - 0.01, sz * 0.055);
                const b1 = Vec3.init(m.c.x - 0.02, m.crown_y + 0.16, sz * 0.15);
                const b2 = Vec3.init(m.c.x - 0.05, m.crown_y + 0.28, sz * 0.21);
                try mu.addOrientedPrism(out, b0, b1, Vec3.init(1, 0, 0), .{ 0.015, 0.015 }, .{ 0.011, 0.011 }, 4, trm, bone);
                try mu.addOrientedPrism(out, b1, b2, Vec3.init(1, 0, 0), .{ 0.011, 0.011 }, .{ 0.004, 0.004 }, 4, acc, bone);
                try mu.addOrientedPrism(out, b1, Vec3.init(m.c.x + 0.07, m.crown_y + 0.24, sz * 0.13), Vec3.init(1, 0, 0), .{ 0.009, 0.009 }, .{ 0.003, 0.003 }, 4, trm, bone);
            }
        },
        .hair_ram_horns => {
            try addSkullCap(out, m, h0, h1, true);
            for ([2]f32{ -1, 1 }) |sz| {
                const c0 = Vec3.init(m.c.x, m.crown_y - 0.01, sz * 0.062);
                const c1 = Vec3.init(m.c.x - 0.06, m.crown_y + 0.07, sz * 0.15);
                const c2 = Vec3.init(m.c.x - 0.09, m.c.y - 0.02, sz * 0.17);
                const c3 = Vec3.init(m.c.x + 0.03, m.c.y - 0.04, sz * 0.13);
                try mu.addOrientedPrism(out, c0, c1, Vec3.init(1, 0, 0), .{ 0.026, 0.026 }, .{ 0.024, 0.024 }, 6, trm, bone);
                try mu.addOrientedPrism(out, c1, c2, Vec3.init(1, 0, 0), .{ 0.024, 0.024 }, .{ 0.017, 0.017 }, 6, met, bone);
                try mu.addOrientedPrism(out, c2, c3, Vec3.init(1, 0, 0), .{ 0.017, 0.017 }, .{ 0.005, 0.005 }, 6, acc, bone);
            }
        },
        .hair_horned_crown => {
            try addSkullCap(out, m, h0, h1, true);
            try mu.addCylinderLimb(out, Vec3.init(m.c.x, m.crown_y - 0.025, 0), Vec3.init(m.c.x, m.crown_y + 0.01, 0), .{ m.rx + 0.026, m.rz + 0.026 }, .{ m.rx + 0.026, m.rz + 0.026 }, s8, trm, bone);
            for ([2]f32{ -1, 1 }) |sz| {
                const h_a = Vec3.init(m.c.x + 0.02, m.crown_y, sz * (m.rz + 0.01));
                const h_b = Vec3.init(m.c.x - 0.03, m.crown_y + 0.18, sz * (m.rz + 0.11));
                try mu.addOrientedPrism(out, h_a, h_b, Vec3.init(1, 0, 0), .{ 0.026, 0.020 }, .{ 0.004, 0.004 }, 4, trm, bone);
            }
        },
        .hair_sun_crown => {
            try addSkullCap(out, m, h0, h1, true);
            try addBackLocks(out, m, h0, h1, 0.44, 0.12);
            for (0..5) |i| {
                const a = -0.9 + 0.45 * @as(f32, @floatFromInt(i));
                const p0 = Vec3.init(m.c.x + 0.03, m.crown_y - 0.01, @sin(a) * 0.075);
                const p1 = Vec3.init(m.c.x + 0.04, m.crown_y + 0.14, @sin(a) * 0.13);
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(1, 0, 0), .{ 0.015, 0.016 }, .{ 0.003, 0.003 }, 4, if (i == 2) acc else trm, bone);
            }
        },
        .hair_flame_crown => {
            try addSkullCap(out, m, h0, h1, true);
            for (0..6) |i| {
                const a = @as(f32, @floatFromInt(i)) * std.math.tau / 6.0;
                const p0 = Vec3.init(m.c.x + @cos(a) * m.rx, m.crown_y - 0.015, @sin(a) * m.rz);
                const p1 = Vec3.init(m.c.x + @cos(a) * (m.rx + 0.03), m.crown_y + 0.17, @sin(a) * (m.rz + 0.03));
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 1, 0), .{ 0.028, 0.013 }, .{ 0.004, 0.004 }, 4, acc, bone);
            }
        },
        .hair_wizard_hat => {
            try addSkullCap(out, m, h0, h1, true);
            try addBackLocks(out, m, h0, h1, 0.36, 0.08);
            const brim = [_]mu.RingSpec{
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y - 0.035, 0), .rx = m.rx + 0.20, .rz = m.rz + 0.20, .st = h0, .b0 = bone },
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y - 0.005, 0), .rx = m.rx + 0.04, .rz = m.rz + 0.04, .st = h0, .b0 = bone },
                .{ .center = Vec3.init(m.c.x - 0.03, m.crown_y + 0.14, 0), .rx = m.rx * 0.62, .rz = m.rz * 0.62, .st = h0, .b0 = bone },
                .{ .center = Vec3.init(m.c.x - 0.14, m.crown_y + 0.30, 0.03), .rx = 0.012, .rz = 0.012, .st = h0, .b0 = bone },
            };
            try mu.addLoftedTube(out, &brim, s8, true, true);
            const band = [_]mu.RingSpec{
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y - 0.008, 0), .rx = m.rx + 0.046, .rz = m.rz + 0.046, .st = trm, .b0 = bone },
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y + 0.022, 0), .rx = m.rx + 0.042, .rz = m.rz + 0.042, .st = trm, .b0 = bone },
            };
            try mu.addLoftedTube(out, &band, s8, false, true);
        },
        .hair_pirate_hat => {
            try addSkullCap(out, m, h0, h1, true);
            try addBackLocks(out, m, h0, h1, 0.34, 0.08);
            const hat = [_]mu.RingSpec{
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y - 0.035, 0), .rx = m.rx + 0.12, .rz = m.rz + 0.16, .st = h0, .b0 = bone },
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y + 0.055, 0), .rx = m.rx + 0.07, .rz = m.rz + 0.04, .st = h0, .b0 = bone },
            };
            try mu.addLoftedTube(out, &hat, 6, true, true);
            try mu.addOrientedPrism(out, Vec3.init(m.c.x - 0.03, m.crown_y + 0.04, -0.09), Vec3.init(m.c.x - 0.18, m.crown_y + 0.14, -0.16), Vec3.init(0, 1, 0), .{ 0.020, 0.042 }, .{ 0.007, 0.014 }, 4, acc, bone);
        },
        .hair_top_hat => {
            try addSkullCap(out, m, h0, h1, true);
            try addBackLocks(out, m, h0, h1, 0.30, 0.05);
            const hat = [_]mu.RingSpec{
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y - 0.035, 0), .rx = m.rx + 0.07, .rz = m.rz + 0.07, .st = met, .b0 = bone },
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y - 0.012, 0), .rx = m.rx + 0.018, .rz = m.rz + 0.018, .st = met, .b0 = bone },
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y + 0.135, 0), .rx = m.rx + 0.024, .rz = m.rz + 0.024, .st = met, .b0 = bone },
            };
            try mu.addLoftedTube(out, &hat, s8, true, true);
            const band = [_]mu.RingSpec{
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y - 0.008, 0), .rx = m.rx + 0.025, .rz = m.rz + 0.025, .st = trm, .b0 = bone },
                .{ .center = Vec3.init(m.c.x - 0.01, m.crown_y + 0.016, 0), .rx = m.rx + 0.025, .rz = m.rz + 0.025, .st = trm, .b0 = bone },
            };
            try mu.addLoftedTube(out, &band, s8, false, true);
        },
        .hair_scout_cap => {
            try addSkullCap(out, m, h0, h1, true);
            try mu.addBox(out, Vec3.init(m.c.x + 0.08, m.crown_y - 0.02, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.058, 0.010, m.rz * 0.72 }, trm, bone);
            for ([2]f32{ -1, 1 }) |sz| try mu.addSphere(out, Vec3.init(m.c.x + 0.05, m.crown_y + 0.01, sz * 0.042), 0.022, 6, acc, bone);
        },
        .hair_goggles => {
            try addSkullCap(out, m, h0, h1, true);
            for ([2]f32{ -1, 1 }) |sz| {
                try mu.addCylinderLimb(out, Vec3.init(m.c.x + m.rx - 0.01, m.crown_y - 0.03, sz * 0.046), Vec3.init(m.c.x + m.rx + 0.025, m.crown_y - 0.03, sz * 0.046), .{ 0.030, 0.030 }, .{ 0.030, 0.030 }, 8, trm, bone);
                try mu.addSphere(out, Vec3.init(m.c.x + m.rx + 0.020, m.crown_y - 0.03, sz * 0.046), 0.023, 6, acc, bone);
            }
        },
        .hair_blindfold => {
            try addSkullCap(out, m, h0, h1, true);
            try mu.addCylinderLimb(out, Vec3.init(m.c.x, m.eye_y - 0.016, 0), Vec3.init(m.c.x, m.eye_y + 0.020, 0), .{ m.rx + 0.016, m.rz + 0.016 }, .{ m.rx + 0.016, m.rz + 0.016 }, s8, trm, bone);
        },
        .hair_ninja_mask => {
            try addSkullCap(out, m, h0, h1, true);
            try mu.addCylinderLimb(out, Vec3.init(m.c.x, m.c.y - m.ry * 0.85, 0), Vec3.init(m.c.x, m.eye_y - 0.012, 0), .{ m.rx + 0.016, m.rz + 0.016 }, .{ m.rx + 0.015, m.rz + 0.015 }, s8, h0, bone);
            try mu.addOrientedPrism(out, Vec3.init(m.c.x - m.rx, m.c.y, 0), Vec3.init(m.c.x - m.rx - 0.22, m.c.y - 0.14, 0.05), Vec3.init(0, 1, 0), .{ 0.020, 0.032 }, .{ 0.008, 0.012 }, 4, acc, bone);
        },
        .hair_hood_cowl => {
            // Open-face draped hood leaving face & eyes visible + pointed rear hood tail
            try addSkullCap(out, m, h0, h1, true);
            const N_PHI: usize = 5;
            const N_THETA: usize = 12;
            var grid: [N_PHI + 1][N_THETA]u32 = undefined;
            for (0..N_PHI + 1) |pi| {
                const fp = @as(f32, @floatFromInt(pi)) / @as(f32, N_PHI);
                const phi = -0.35 + fp * (std.math.pi * 0.5 + 0.35);
                const cp = @cos(phi);
                const sp_a = @sin(phi);
                for (0..N_THETA) |ti| {
                    const theta = @as(f32, @floatFromInt(ti)) * std.math.tau / @as(f32, N_THETA);
                    const ct = @cos(theta);
                    const st_a = @sin(theta);
                    const front_lift = std.math.clamp((ct - 0.05) / 0.95, 0.0, 1.0);
                    const y_frac = @max(sp_a, -0.40 + front_lift * 1.15);
                    const p = m.c.add(Vec3.init(ct * cp * (m.rx + 0.036) - 0.02, y_frac * (m.ry + 0.030), st_a * cp * (m.rz + 0.036)));
                    const n = p.sub(m.c).norm();
                    grid[pi][ti] = try out.addVert(mu.makeVertex(p, n, trm, bone, 1.0, bone));
                }
            }
            for (0..N_PHI) |pi| for (0..N_THETA) |ti| {
                const tn = (ti + 1) % N_THETA;
                try out.addQuad(grid[pi][ti], grid[pi][tn], grid[pi + 1][tn], grid[pi + 1][ti]);
            };
            try mu.addOrientedPrism(out, Vec3.init(m.c.x - m.rx, m.crown_y + 0.01, 0), Vec3.init(m.c.x - m.rx - 0.14, m.crown_y + 0.04, 0), Vec3.init(0, 1, 0), .{ 0.048, 0.042 }, .{ 0.008, 0.008 }, 4, trm, bone);
        },
        .hair_jester_cap => {
            try addSkullCap(out, m, h0, h1, true);
            for ([2]f32{ -1, 1 }) |sz| {
                const p0 = Vec3.init(m.c.x, m.crown_y - 0.02, sz * 0.045);
                const p1 = Vec3.init(m.c.x - 0.05, m.crown_y + 0.13, sz * 0.16);
                const p2 = Vec3.init(m.c.x + 0.03, m.c.y + 0.03, sz * 0.22);
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(1, 0, 0), .{ 0.032, 0.028 }, .{ 0.024, 0.022 }, 6, h0, bone);
                try mu.addOrientedPrism(out, p1, p2, Vec3.init(1, 0, 0), .{ 0.024, 0.022 }, .{ 0.008, 0.008 }, 6, h1, bone);
                try mu.addSphere(out, p2, 0.022, 6, acc, bone);
            }
        },
        .hair_knight_helm => try addFullHelm(out, m, met, trm, acc, s8, true),
        .hair_spartan_helm => {
            try addFullHelm(out, m, met, trm, acc, s8, true);
            for (0..5) |i| {
                const x = m.c.x + 0.05 - 0.04 * @as(f32, @floatFromInt(i));
                try mu.addBox(out, Vec3.init(x, m.crown_y + 0.065, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.024, 0.062, 0.016 }, acc, bone);
            }
        },
        .hair_ice_helm => {
            try addFullHelm(out, m, met, trm, acc, s8, false);
            for ([2]f32{ -1, 1 }) |sz| {
                try mu.addOrientedPrism(out, Vec3.init(m.c.x, m.crown_y - 0.01, sz * m.rz), Vec3.init(m.c.x - 0.09, m.crown_y + 0.16, sz * (m.rz + 0.07)), Vec3.init(1, 0, 0), .{ 0.024, 0.012 }, .{ 0.003, 0.003 }, 4, acc, bone);
            }
        },
        .hair_jackal_helm => {
            try addFullHelm(out, m, met, trm, acc, s8, true);
            for ([2]f32{ -1, 1 }) |sz| {
                try mu.addOrientedPrism(out, Vec3.init(m.c.x - 0.01, m.crown_y - 0.01, sz * 0.055), Vec3.init(m.c.x - 0.04, m.crown_y + 0.21, sz * 0.085), Vec3.init(1, 0, 0), .{ 0.028, 0.015 }, .{ 0.005, 0.004 }, 4, trm, bone);
            }
            try mu.addBox(out, Vec3.init(m.c.x + m.rx + 0.036, m.c.y - 0.01, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.050, 0.026, 0.042 }, trm, bone);
        },
        .hair_skull_mask => {
            try addSkullCap(out, m, h0, h1, true);
            try mu.addSphere(out, Vec3.init(m.c.x + 0.025, m.c.y, 0), m.rz + 0.012, s8, trm, bone);
            for ([2]f32{ -1, 1 }) |sz| try mu.addSphere(out, Vec3.init(m.c.x + m.rx + 0.014, m.eye_y, sz * 0.036), 0.016, 6, acc, bone);
        },
        .hair_beast_mane => {
            try addSkullCap(out, m, h0, h1, true);
            for (0..8) |i| {
                const a = @as(f32, @floatFromInt(i)) * std.math.tau / 8.0;
                const p0 = Vec3.init(m.c.x + @cos(a) * m.rx, m.c.y + 0.02, @sin(a) * m.rz);
                const p1 = Vec3.init(m.c.x - 0.06 + @cos(a) * (m.rx + 0.08), m.c.y - 0.14, @sin(a) * (m.rz + 0.08));
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 1, 0), .{ 0.038, 0.022 }, .{ 0.006, 0.006 }, 4, if (i % 2 == 0) h0 else h1, bone);
            }
        },
        .hair_void_eye => {
            try addFullHelm(out, m, h0, trm, acc, s8, false);
            try mu.addSphere(out, Vec3.init(m.c.x + m.rx + 0.010, m.c.y + 0.01, 0), 0.060, s8, acc, bone);
        },
    }
}

pub fn bakeHair(gpa: std.mem.Allocator, kind: HairAsset) ![2]baker.BakedOutput {
    var pair: [2]baker.BakedOutput = undefined;
    for (0..2) |li| {
        var out = BakeMesh.init(gpa);
        errdefer out.deinit();
        try buildHair(&out, kind, @intCast(li));
        pair[li] = .{
            .verts = try out.verts.toOwnedSlice(gpa),
            .indices = try out.indices.toOwnedSlice(gpa),
        };
    }
    return pair;
}
