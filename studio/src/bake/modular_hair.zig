const std = @import("std");
const math = @import("ui_kit").math;
const ansur = @import("../core/ansur2.zig");
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;
const v3 = mu.v3;

pub const HairAsset = enum(u8) { hair_antlers, hair_beast_mane, hair_blindfold, hair_bob_short, hair_bunny_ears, hair_flame_crown, hair_fox_ears, hair_goggles, hair_hood_cowl, hair_horned_crown, hair_ice_helm, hair_jackal_helm, hair_jester_cap, hair_knight_helm, hair_long_flow, hair_ninja_mask, hair_pirate_hat, hair_ponytail_high, hair_ram_horns, hair_scout_cap, hair_skull_mask, hair_spartan_helm, hair_spiky_short, hair_sun_crown, hair_swept_noble, hair_top_hat, hair_twin_braids, hair_twin_tails, hair_void_eye, hair_wizard_hat };

fn slot(s: u8, mul: f32, metal: f32, rough: f32, edge: f32, em: f32) mu.PartStyle {
    return mu.modSlot(s, mul, metal, rough, edge, em, 0.0, true);
}

const HeadMetrics = struct { c: Vec3, crown_y: f32, eye_y: f32, rx: f32, ry: f32, rz: f32 };

fn refHeadMetrics() HeadMetrics {
    const prof = hs.archetypeProfile(.body_female_slim);
    const sp = ansur.deriveFromParams(prof.params);
    const hr = hs.HangRig.build(sp, prof.rig_height);
    const piv = hs.computeArchetypePivots(.body_female_slim)[@backingInt(hs.GameBone.head)];
    const pv = v3(piv[0], piv[1], piv[2]);
    return .{ .c = hr.toGame(v3(0, sp.headCenterY(), 0.004)).sub(pv), .crown_y = hr.toGame(v3(0, sp.yCrown(), 0)).sub(pv).y, .eye_y = hr.toGame(v3(0, sp.yEye(), 0)).sub(pv).y, .rx = sp.head_d * 0.50 * hr.scale, .ry = sp.head_h * 0.50 * hr.scale, .rz = sp.head_w * 0.50 * hr.scale };
}

const bone: hs.GameBone = .hips;

fn addDome(out: *BakeMesh, m: HeadMetrics, n_theta: usize, thr: f32, span: f32, y0: f32, y_k: f32, rx_s: f32, ry_s: f32, rz_s: f32, r_fp: f32, x_off: f32, st: mu.PartStyle) !void {
    const N_PHI: usize = 5;
    var grid: [N_PHI + 1][14]u32 = undefined;
    for (0..N_PHI + 1) |pi| {
        const fp = @as(f32, @floatFromInt(pi)) / @as(f32, N_PHI);
        const phi = -0.35 + fp * (std.math.pi * 0.5 + 0.35);
        const cp = @cos(phi);
        for (0..n_theta) |ti| {
            const theta = @as(f32, @floatFromInt(ti)) * std.math.tau / @as(f32, @floatFromInt(n_theta));
            const ct = @cos(theta);
            const p = m.c.add(v3(ct * cp * rx_s * (1.0 + r_fp * (1.0 - fp)) + x_off, @max(@sin(phi), y0 + std.math.clamp((ct - thr) / span, 0.0, 1.0) * y_k) * ry_s, @sin(theta) * cp * rz_s * (1.0 + r_fp * (1.0 - fp))));
            grid[pi][ti] = try out.addVert(mu.makeVertex(p, p.sub(m.c).norm(), st, bone, 1.0, bone));
        }
    }
    for (0..N_PHI) |pi| for (0..n_theta) |ti| try out.addQuad(grid[pi][ti], grid[pi][(ti + 1) % n_theta], grid[pi + 1][(ti + 1) % n_theta], grid[pi + 1][ti]);
}

fn addSkullCap(out: *BakeMesh, m: HeadMetrics, st_root: mu.PartStyle, st_tip: mu.PartStyle) !void {
    try addDome(out, m, 14, 0.18, 0.82, -0.35, 0.88, m.rx * 1.12, m.ry * 1.10, m.rz * 1.12, 0.04 / 1.12, 0.0, st_root);
    for (0..5) |bi| {
        const f = @as(f32, @floatFromInt(bi)) / 4.0 * 2.0 - 1.0;
        const yaw = f * 0.68 + (if (bi % 2 == 0) @as(f32, 0.05) else -0.04);
        const dir = v3(@cos(yaw), 0, @sin(yaw)).norm();
        const right = v3(-dir.z, 0, dir.x);
        try mu.addThickRibbon(out, &.{
            .{ .p = m.c.add(v3(dir.x * m.rx * 1.02, m.ry * 0.90, dir.z * m.rz * 1.02)), .right = right, .half_w = 0.025, .thick = 0.014, .st = st_root, .b0 = bone },
            .{ .p = m.c.add(v3(dir.x * m.rx * 1.22, m.ry * 0.56, dir.z * m.rz * 1.22)), .right = right, .half_w = 0.020, .thick = 0.011, .st = st_root, .b0 = bone },
            .{ .p = m.c.add(v3(dir.x * m.rx * 1.16, m.ry * (0.20 + 0.14 * @abs(f)), dir.z * m.rz * 1.18)), .right = right, .half_w = 0.006, .thick = 0.005, .st = st_tip, .b0 = bone },
        });
    }
    for ([2]f32{ -1.0, 1.0 }) |side| try mu.addThickRibbon(out, &.{
        .{ .p = m.c.add(v3(m.rx * 0.32, m.ry * 0.55, side * m.rz * 1.10)), .right = v3(1, 0, 0), .half_w = 0.024, .thick = 0.015, .st = st_root, .b0 = bone },
        .{ .p = m.c.add(v3(m.rx * 0.46, 0.0, side * m.rz * 1.16)), .right = v3(1, 0, 0), .half_w = 0.020, .thick = 0.012, .st = st_root, .b0 = bone },
        .{ .p = m.c.add(v3(m.rx * 0.56, -m.ry * 0.65, side * m.rz * 1.00)), .right = v3(1, 0, 0), .half_w = 0.006, .thick = 0.005, .st = st_tip, .b0 = bone },
    });
}

fn addBackLocks(out: *BakeMesh, m: HeadMetrics, st_root: mu.PartStyle, st_tip: mu.PartStyle, len: f32, spread_z: f32) !void {
    for ([4]f32{ -0.7, -0.24, 0.24, 0.7 }) |f| try mu.addThickRibbon(out, &.{
        .{ .p = m.c.add(v3(-m.rx * 0.85, m.ry * 0.35, f * m.rz * 0.90)), .right = v3(0, 0, 1), .half_w = 0.040, .thick = 0.020, .st = st_root, .b0 = bone },
        .{ .p = m.c.add(v3(-m.rx * 1.25 - 0.03, -len * 0.45, f * m.rz * (0.98 + spread_z))), .right = v3(0, 0, 1), .half_w = 0.032, .thick = 0.015, .st = st_root, .b0 = bone },
        .{ .p = m.c.add(v3(-m.rx * 1.32 - 0.06, -len, f * m.rz * (1.06 + spread_z))), .right = v3(0, 0, 1), .half_w = 0.008, .thick = 0.006, .st = st_tip, .b0 = bone },
    });
}

fn addFullHelm(out: *BakeMesh, m: HeadMetrics, st_m: mu.PartStyle, st_t: mu.PartStyle, st_g: mu.PartStyle, segs: usize, visor_slit: bool) !void {
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(m.c.x, m.c.y - m.ry * 0.86, 0), .rx = m.rx + 0.024, .rz = m.rz + 0.022, .st = st_m, .b0 = bone },
        .{ .center = v3(m.c.x, m.c.y, 0), .rx = m.rx + 0.030, .rz = m.rz + 0.028, .st = st_m, .b0 = bone },
        .{ .center = v3(m.c.x, m.c.y + m.ry * 0.62, 0), .rx = (m.rx + 0.026) * 0.86, .rz = (m.rz + 0.024) * 0.86, .st = st_m, .b0 = bone },
        .{ .center = v3(m.c.x, m.crown_y + 0.014, 0), .rx = 0.024, .rz = 0.024, .st = st_m, .b0 = bone },
    }, segs, true, true);
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(m.c.x, m.c.y + m.ry * 0.42, 0), .rx = m.rx + 0.030, .rz = m.rz + 0.028, .st = st_t, .b0 = bone },
        .{ .center = v3(m.c.x, m.c.y + m.ry * 0.56, 0), .rx = m.rx + 0.026, .rz = m.rz + 0.024, .st = st_t, .b0 = bone },
    }, segs, false, true);
    if (visor_slit) try mu.addBox(out, v3(m.c.x + m.rx + 0.018, m.eye_y + 0.004, 0), v3(1, 0, 0), v3(0, 1, 0), .{ 0.018, 0.014, m.rz * 0.72 }, st_g, bone);
}

fn addPairLimb(out: *BakeMesh, a: Vec3, b_pt: Vec3, c_pt: ?Vec3, d_pt: ?Vec3, r: [4][2]f32, st: [3]mu.PartStyle, segs: usize) !void {
    try mu.addOrientedPrism(out, a, b_pt, v3(1, 0, 0), r[0], r[1], segs, st[0], bone);
    if (c_pt) |cp| try mu.addOrientedPrism(out, b_pt, cp, v3(1, 0, 0), r[1], r[2], segs, st[1], bone);
    if (c_pt != null and d_pt != null) try mu.addOrientedPrism(out, c_pt.?, d_pt.?, v3(1, 0, 0), r[2], r[3], segs, st[2], bone);
}

fn buildHair(out: *BakeMesh, kind: HairAsset, lod_level: u8) !void {
    const m = refHeadMetrics();
    const s8: usize = if (lod_level == 0) 10 else 8;
    const h0 = slot(2, 1.0, 0.0, 0.44, 0.56, 0.0);
    const h1 = slot(3, 1.0, 0.0, 0.42, 0.58, 0.0);
    const met = slot(7, 1.0, 0.82, 0.30, 0.68, 0.0);
    const trm = slot(8, 1.0, 0.88, 0.24, 0.76, 0.0);
    const acc = slot(9, 1.0, 0.12, 0.30, 0.65, 0.38);

    const HelmCfg = enum { none, dark_visor, dark_open, h0_open };
    const BaseCfg = struct { helm: HelmCfg = .none, back: ?[2]f32 = null };
    const bases = std.enums.EnumArray(HairAsset, BaseCfg).initDefault(.{}, .{
        .hair_long_flow = .{ .back = .{ 0.54, 0.16 } },
        .hair_bob_short = .{ .back = .{ 0.20, 0.06 } },
        .hair_swept_noble = .{ .back = .{ 0.26, 0.05 } },
        .hair_fox_ears = .{ .back = .{ 0.42, 0.12 } },
        .hair_antlers = .{ .back = .{ 0.40, 0.10 } },
        .hair_sun_crown = .{ .back = .{ 0.44, 0.12 } },
        .hair_wizard_hat = .{ .back = .{ 0.36, 0.08 } },
        .hair_pirate_hat = .{ .back = .{ 0.34, 0.08 } },
        .hair_top_hat = .{ .back = .{ 0.30, 0.05 } },
        .hair_knight_helm = .{ .helm = .dark_visor },
        .hair_spartan_helm = .{ .helm = .dark_visor },
        .hair_jackal_helm = .{ .helm = .dark_visor },
        .hair_ice_helm = .{ .helm = .dark_open },
        .hair_void_eye = .{ .helm = .h0_open },
    });
    const bcfg = bases.get(kind);
    switch (bcfg.helm) {
        .none => try addSkullCap(out, m, h0, h1),
        .dark_visor, .dark_open => try addFullHelm(out, m, met, trm, acc, s8, bcfg.helm == .dark_visor),
        .h0_open => try addFullHelm(out, m, h0, trm, acc, s8, false),
    }
    if (bcfg.back) |bk| try addBackLocks(out, m, h0, h1, bk[0], bk[1]);

    switch (kind) {
        .hair_long_flow, .hair_bob_short, .hair_knight_helm => {},
        .hair_spiky_short => for (0..6) |i| {
            const a = -1.0 + 2.0 * @as(f32, @floatFromInt(i)) / 5.0;
            try mu.addOrientedPrism(out, v3(m.c.x + @cos(a) * 0.03, m.crown_y - 0.01, @sin(a) * 0.06), v3(m.c.x - 0.05 + @cos(a) * 0.06, m.crown_y + 0.09 + @as(f32, @floatFromInt(i % 2)) * 0.03, @sin(a) * 0.11), v3(0, 1, 0), .{ 0.032, 0.022 }, .{ 0.004, 0.004 }, 4, h1, bone);
        },
        .hair_swept_noble => for (0..5) |i| {
            const sz = -0.8 + 0.4 * @as(f32, @floatFromInt(i));
            try mu.addOrientedPrism(out, v3(m.c.x + 0.03, m.crown_y - 0.01, sz * 0.07), v3(m.c.x - 0.12, m.crown_y + 0.05, sz * 0.10), v3(0, 1, 0), .{ 0.032, 0.024 }, .{ 0.008, 0.008 }, 4, h1, bone);
        },
        .hair_ponytail_high => {
            const p0 = v3(m.c.x - m.rx * 1.0, m.crown_y - 0.01, 0);
            try mu.addSphere(out, v3(m.c.x - m.rx * 0.98, m.crown_y - 0.01, 0), 0.032, 6, trm, bone);
            try addPairLimb(out, p0, v3(m.c.x - m.rx - 0.13, m.c.y - 0.05, 0), v3(m.c.x - m.rx - 0.18, m.c.y - 0.42, 0), null, .{ .{ 0.042, 0.042 }, .{ 0.054, 0.054 }, .{ 0.009, 0.009 }, .{ 0, 0 } }, .{ h0, h1, h1 }, 6);
        },
        .hair_twin_tails => for ([2]f32{ -1, 1 }) |sz| {
            const top = v3(m.c.x - 0.03, m.crown_y - 0.02, sz * (m.rz + 0.025));
            try mu.addSphere(out, top, 0.026, 6, acc, bone);
            try addPairLimb(out, top, v3(m.c.x - 0.06, m.c.y - 0.08, sz * (m.rz + 0.13)), v3(m.c.x - 0.08, m.c.y - 0.54, sz * (m.rz + 0.18)), null, .{ .{ 0.034, 0.034 }, .{ 0.044, 0.044 }, .{ 0.008, 0.008 }, .{ 0, 0 } }, .{ h0, h1, h1 }, 6);
        },
        .hair_twin_braids => for ([2]f32{ -1, 1 }) |sz| {
            const bot = v3(m.c.x + 0.05, m.c.y - 0.50, sz * (m.rz + 0.02));
            try addPairLimb(out, v3(m.c.x - 0.04, m.c.y, sz * (m.rz + 0.01)), v3(m.c.x + 0.03, m.c.y - 0.24, sz * (m.rz + 0.04)), bot, null, .{ .{ 0.024, 0.024 }, .{ 0.022, 0.022 }, .{ 0.008, 0.008 }, .{ 0, 0 } }, .{ h0, h1, h1 }, 6);
            try mu.addSphere(out, bot, 0.018, 6, trm, bone);
        },
        .hair_fox_ears => for ([2]f32{ -1, 1 }) |sz| try mu.addOrientedPrism(out, v3(m.c.x + 0.01, m.crown_y - 0.02, sz * 0.065), v3(m.c.x + 0.02, m.crown_y + 0.12, sz * 0.112), v3(1, 0, 0), .{ 0.032, 0.022 }, .{ 0.004, 0.004 }, 4, h1, bone),
        .hair_bunny_ears => for ([2]f32{ -1, 1 }) |sz| try mu.addOrientedPrism(out, v3(m.c.x, m.crown_y - 0.02, sz * 0.052), v3(m.c.x - 0.04, m.crown_y + 0.21, sz * 0.092), v3(1, 0, 0), .{ 0.024, 0.034 }, .{ 0.013, 0.018 }, 6, h1, bone),
        .hair_antlers => for ([2]f32{ -1, 1 }) |sz| {
            const b1 = v3(m.c.x - 0.02, m.crown_y + 0.16, sz * 0.15);
            try addPairLimb(out, v3(m.c.x + 0.02, m.crown_y - 0.01, sz * 0.055), b1, v3(m.c.x - 0.05, m.crown_y + 0.28, sz * 0.21), null, .{ .{ 0.015, 0.015 }, .{ 0.011, 0.011 }, .{ 0.004, 0.004 }, .{ 0, 0 } }, .{ trm, acc, acc }, 4);
            try mu.addOrientedPrism(out, b1, v3(m.c.x + 0.07, m.crown_y + 0.24, sz * 0.13), v3(1, 0, 0), .{ 0.009, 0.009 }, .{ 0.003, 0.003 }, 4, trm, bone);
        },
        .hair_ram_horns => for ([2]f32{ -1, 1 }) |sz| try addPairLimb(out, v3(m.c.x, m.crown_y - 0.01, sz * 0.062), v3(m.c.x - 0.06, m.crown_y + 0.07, sz * 0.15), v3(m.c.x - 0.09, m.c.y - 0.02, sz * 0.17), v3(m.c.x + 0.03, m.c.y - 0.04, sz * 0.13), .{ .{ 0.026, 0.026 }, .{ 0.024, 0.024 }, .{ 0.017, 0.017 }, .{ 0.005, 0.005 } }, .{ trm, met, acc }, 6),
        .hair_horned_crown => {
            try mu.addCylinderLimb(out, v3(m.c.x, m.crown_y - 0.025, 0), v3(m.c.x, m.crown_y + 0.01, 0), .{ m.rx + 0.026, m.rz + 0.026 }, .{ m.rx + 0.026, m.rz + 0.026 }, s8, trm, bone);
            for ([2]f32{ -1, 1 }) |sz| try mu.addOrientedPrism(out, v3(m.c.x + 0.02, m.crown_y, sz * (m.rz + 0.01)), v3(m.c.x - 0.03, m.crown_y + 0.18, sz * (m.rz + 0.11)), v3(1, 0, 0), .{ 0.026, 0.020 }, .{ 0.004, 0.004 }, 4, trm, bone);
        },
        .hair_sun_crown => for (0..5) |i| {
            const a = -0.9 + 0.45 * @as(f32, @floatFromInt(i));
            try mu.addOrientedPrism(out, v3(m.c.x + 0.03, m.crown_y - 0.01, @sin(a) * 0.075), v3(m.c.x + 0.04, m.crown_y + 0.14, @sin(a) * 0.13), v3(1, 0, 0), .{ 0.015, 0.016 }, .{ 0.003, 0.003 }, 4, if (i == 2) acc else trm, bone);
        },
        .hair_flame_crown => for (0..6) |i| {
            const a = @as(f32, @floatFromInt(i)) * std.math.tau / 6.0;
            try mu.addOrientedPrism(out, v3(m.c.x + @cos(a) * m.rx, m.crown_y - 0.015, @sin(a) * m.rz), v3(m.c.x + @cos(a) * (m.rx + 0.03), m.crown_y + 0.17, @sin(a) * (m.rz + 0.03)), v3(0, 1, 0), .{ 0.028, 0.013 }, .{ 0.004, 0.004 }, 4, acc, bone);
        },
        .hair_wizard_hat => {
            try mu.addLoftedTube(out, &.{
                .{ .center = v3(m.c.x - 0.01, m.crown_y - 0.035, 0), .rx = m.rx + 0.20, .rz = m.rz + 0.20, .st = h0, .b0 = bone },
                .{ .center = v3(m.c.x - 0.01, m.crown_y - 0.005, 0), .rx = m.rx + 0.04, .rz = m.rz + 0.04, .st = h0, .b0 = bone },
                .{ .center = v3(m.c.x - 0.03, m.crown_y + 0.14, 0), .rx = m.rx * 0.62, .rz = m.rz * 0.62, .st = h0, .b0 = bone },
                .{ .center = v3(m.c.x - 0.14, m.crown_y + 0.30, 0.03), .rx = 0.012, .rz = 0.012, .st = h0, .b0 = bone },
            }, s8, true, true);
            try mu.addLoftedTube(out, &.{ .{ .center = v3(m.c.x - 0.01, m.crown_y - 0.008, 0), .rx = m.rx + 0.046, .rz = m.rz + 0.046, .st = trm, .b0 = bone }, .{ .center = v3(m.c.x - 0.01, m.crown_y + 0.022, 0), .rx = m.rx + 0.042, .rz = m.rz + 0.042, .st = trm, .b0 = bone } }, s8, false, true);
        },
        .hair_pirate_hat => {
            try mu.addLoftedTube(out, &.{ .{ .center = v3(m.c.x - 0.01, m.crown_y - 0.035, 0), .rx = m.rx + 0.12, .rz = m.rz + 0.16, .st = h0, .b0 = bone }, .{ .center = v3(m.c.x - 0.01, m.crown_y + 0.055, 0), .rx = m.rx + 0.07, .rz = m.rz + 0.04, .st = h0, .b0 = bone } }, 6, true, true);
            try mu.addOrientedPrism(out, v3(m.c.x - 0.03, m.crown_y + 0.04, -0.09), v3(m.c.x - 0.18, m.crown_y + 0.14, -0.16), v3(0, 1, 0), .{ 0.020, 0.042 }, .{ 0.007, 0.014 }, 4, acc, bone);
        },
        .hair_top_hat => {
            try mu.addLoftedTube(out, &.{
                .{ .center = v3(m.c.x - 0.01, m.crown_y - 0.035, 0), .rx = m.rx + 0.07, .rz = m.rz + 0.07, .st = met, .b0 = bone },
                .{ .center = v3(m.c.x - 0.01, m.crown_y - 0.012, 0), .rx = m.rx + 0.018, .rz = m.rz + 0.018, .st = met, .b0 = bone },
                .{ .center = v3(m.c.x - 0.01, m.crown_y + 0.135, 0), .rx = m.rx + 0.024, .rz = m.rz + 0.024, .st = met, .b0 = bone },
            }, s8, true, true);
            try mu.addLoftedTube(out, &.{ .{ .center = v3(m.c.x - 0.01, m.crown_y - 0.008, 0), .rx = m.rx + 0.025, .rz = m.rz + 0.025, .st = trm, .b0 = bone }, .{ .center = v3(m.c.x - 0.01, m.crown_y + 0.016, 0), .rx = m.rx + 0.025, .rz = m.rz + 0.025, .st = trm, .b0 = bone } }, s8, false, true);
        },
        .hair_scout_cap => {
            try mu.addBox(out, v3(m.c.x + 0.08, m.crown_y - 0.02, 0), v3(1, 0, 0), v3(0, 1, 0), .{ 0.058, 0.010, m.rz * 0.72 }, trm, bone);
            for ([2]f32{ -1, 1 }) |sz| try mu.addSphere(out, v3(m.c.x + 0.05, m.crown_y + 0.01, sz * 0.042), 0.022, 6, acc, bone);
        },
        .hair_goggles => for ([2]f32{ -1, 1 }) |sz| {
            try mu.addCylinderLimb(out, v3(m.c.x + m.rx - 0.01, m.crown_y - 0.03, sz * 0.046), v3(m.c.x + m.rx + 0.025, m.crown_y - 0.03, sz * 0.046), .{ 0.030, 0.030 }, .{ 0.030, 0.030 }, 8, trm, bone);
            try mu.addSphere(out, v3(m.c.x + m.rx + 0.020, m.crown_y - 0.03, sz * 0.046), 0.023, 6, acc, bone);
        },
        .hair_blindfold => try mu.addCylinderLimb(out, v3(m.c.x, m.eye_y - 0.016, 0), v3(m.c.x, m.eye_y + 0.020, 0), .{ m.rx + 0.016, m.rz + 0.016 }, .{ m.rx + 0.016, m.rz + 0.016 }, s8, trm, bone),
        .hair_ninja_mask => {
            try mu.addCylinderLimb(out, v3(m.c.x, m.c.y - m.ry * 0.85, 0), v3(m.c.x, m.eye_y - 0.012, 0), .{ m.rx + 0.016, m.rz + 0.016 }, .{ m.rx + 0.015, m.rz + 0.015 }, s8, h0, bone);
            try mu.addOrientedPrism(out, v3(m.c.x - m.rx, m.c.y, 0), v3(m.c.x - m.rx - 0.22, m.c.y - 0.14, 0.05), v3(0, 1, 0), .{ 0.020, 0.032 }, .{ 0.008, 0.012 }, 4, acc, bone);
        },
        .hair_hood_cowl => {
            try addDome(out, m, 12, 0.05, 0.95, -0.40, 1.15, m.rx + 0.036, m.ry + 0.030, m.rz + 0.036, 0.0, -0.02, trm);
            try mu.addOrientedPrism(out, v3(m.c.x - m.rx, m.crown_y + 0.01, 0), v3(m.c.x - m.rx - 0.14, m.crown_y + 0.04, 0), v3(0, 1, 0), .{ 0.048, 0.042 }, .{ 0.008, 0.008 }, 4, trm, bone);
        },
        .hair_jester_cap => for ([2]f32{ -1, 1 }) |sz| {
            const p2 = v3(m.c.x + 0.03, m.c.y + 0.03, sz * 0.22);
            try addPairLimb(out, v3(m.c.x, m.crown_y - 0.02, sz * 0.045), v3(m.c.x - 0.05, m.crown_y + 0.13, sz * 0.16), p2, null, .{ .{ 0.032, 0.028 }, .{ 0.024, 0.022 }, .{ 0.008, 0.008 }, .{ 0, 0 } }, .{ h0, h1, h1 }, 6);
            try mu.addSphere(out, p2, 0.022, 6, acc, bone);
        },
        .hair_spartan_helm => for (0..5) |i| try mu.addBox(out, v3(m.c.x + 0.05 - 0.04 * @as(f32, @floatFromInt(i)), m.crown_y + 0.065, 0), v3(1, 0, 0), v3(0, 1, 0), .{ 0.024, 0.062, 0.016 }, acc, bone),
        .hair_ice_helm => for ([2]f32{ -1, 1 }) |sz| try mu.addOrientedPrism(out, v3(m.c.x, m.crown_y - 0.01, sz * m.rz), v3(m.c.x - 0.09, m.crown_y + 0.16, sz * (m.rz + 0.07)), v3(1, 0, 0), .{ 0.024, 0.012 }, .{ 0.003, 0.003 }, 4, acc, bone),
        .hair_jackal_helm => {
            for ([2]f32{ -1, 1 }) |sz| try mu.addOrientedPrism(out, v3(m.c.x - 0.01, m.crown_y - 0.01, sz * 0.055), v3(m.c.x - 0.04, m.crown_y + 0.21, sz * 0.085), v3(1, 0, 0), .{ 0.028, 0.015 }, .{ 0.005, 0.004 }, 4, trm, bone);
            try mu.addBox(out, v3(m.c.x + m.rx + 0.036, m.c.y - 0.01, 0), v3(1, 0, 0), v3(0, 1, 0), .{ 0.050, 0.026, 0.042 }, trm, bone);
        },
        .hair_skull_mask => {
            try mu.addSphere(out, v3(m.c.x + 0.025, m.c.y, 0), m.rz + 0.012, s8, trm, bone);
            for ([2]f32{ -1, 1 }) |sz| try mu.addSphere(out, v3(m.c.x + m.rx + 0.014, m.eye_y, sz * 0.036), 0.016, 6, acc, bone);
        },
        .hair_beast_mane => for (0..8) |i| {
            const a = @as(f32, @floatFromInt(i)) * std.math.tau / 8.0;
            try mu.addOrientedPrism(out, v3(m.c.x + @cos(a) * m.rx, m.c.y + 0.02, @sin(a) * m.rz), v3(m.c.x - 0.06 + @cos(a) * (m.rx + 0.08), m.c.y - 0.14, @sin(a) * (m.rz + 0.08)), v3(0, 1, 0), .{ 0.038, 0.022 }, .{ 0.006, 0.006 }, 4, if (i % 2 == 0) h0 else h1, bone);
        },
        .hair_void_eye => try mu.addSphere(out, v3(m.c.x + m.rx + 0.010, m.c.y + 0.01, 0), 0.060, s8, acc, bone),
    }
}

pub fn bakeHair(gpa: std.mem.Allocator, kind: HairAsset) ![2]hs.BakedOutput {
    return mu.bakePair(gpa, kind, buildHair);
}
