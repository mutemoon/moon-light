const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const hair_extra = @import("hair_extra.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;

pub fn buildHair(out: *BakeMesh, prof: hs.HeroProfile, sp: spec.CharSpec, hr: hs.HangRig) !void {
    const pal = prof.pal;
    const head_c = hr.toGame(Vec3.init(0, sp.headCenterY(), 0.004));
    const rx = sp.head_d * 0.5 * hr.scale;
    const ry = sp.head_h * 0.5 * hr.scale;
    const rz = sp.head_w * 0.5 * hr.scale;

    const hair_root_st: mu.PartStyle = .{
        .col = pal.hair,
        .rough = 0.42,
        .ao = 0.88,
        .edge = 0.55,
        .mat_id = hs.MatId.anime_hair,
        .fam_id = hs.Fam.anime_hair,
    };
    const hair_tip_st: mu.PartStyle = .{
        .col = pal.hair_tip,
        .rough = 0.36,
        .ao = 0.96,
        .edge = 0.62,
        .mat_id = hs.MatId.anime_hair,
        .fam_id = hs.Fam.anime_hair,
    };
    const trim_st: mu.PartStyle = .{
        .col = pal.trim,
        .metal = 0.85,
        .rough = 0.28,
        .ao = 0.95,
        .edge = 0.68,
        .mat_id = hs.MatId.anime_metal,
        .fam_id = hs.Fam.anime_metal,
    };
    const band_st: mu.PartStyle = .{
        .col = pal.accent,
        .rough = 0.50,
        .ao = 0.95,
        .mat_id = hs.MatId.anime_cloth,
        .fam_id = hs.Fam.anime_cloth,
    };

    const helm_shell_st: mu.PartStyle = .{
        .col = pal.metal,
        .metal = 0.44,
        .rough = 0.38,
        .ao = 0.90,
        .edge = 0.68,
        .mat_id = hs.MatId.anime_metal,
        .fam_id = hs.Fam.anime_metal,
    };
    const helm_glow_st: mu.PartStyle = .{
        .col = pal.accent,
        .emissive = 0.28,
        .rough = 0.22,
        .ao = 0.98,
        .mat_id = hs.MatId.anime_glow,
        .fam_id = hs.Fam.glow,
    };

    if (prof.hair == .martial_topknot or prof.hair == .swordsman_ponytail) {
        try addTacticalVisorHelmet(out, head_c, rx, ry, rz, helm_shell_st, trim_st, helm_glow_st, prof.hair == .martial_topknot);
        return;
    }

    try addHairSkullCap(out, head_c, rx, ry, rz, hair_root_st);

    const bang_count: usize = 7;
    for (0..bang_count) |bi| {
        const f = @as(f32, @floatFromInt(bi)) / @as(f32, @floatFromInt(bang_count - 1)) * 2.0 - 1.0;
        const yaw = f * 0.72 + (if (bi % 2 == 0) @as(f32, 0.05) else -0.04);
        const len_k: f32 = switch (prof.hair) {
            .martial_topknot, .swept_war_mane, .horned_obsidian_crown => 0.52 + 0.14 * @abs(f) + 0.08 * @sin(@as(f32, @floatFromInt(bi)) * 1.9),
            .swordsman_ponytail, .noble_chignon, .ribbon_twin_long => 0.62 + 0.18 * @max(0.0, f) + 0.10 * @cos(@as(f32, @floatFromInt(bi)) * 2.3),
            .shattered_bob, .silver_asym_cut => 0.58 + 0.24 * @max(0.0, -f) + 0.08 * @sin(@as(f32, @floatFromInt(bi)) * 2.1),
            .wild_long, .volibear_wild_mane, .sett_crest => 0.68 + 0.20 * @abs(f) + 0.12 * @sin(@as(f32, @floatFromInt(bi)) * 2.7),
        };
        try addBangLock(out, head_c, rx, ry, rz, yaw, len_k, 0.022 + 0.008 * @abs(f), hair_root_st, hair_tip_st);
    }

    try addSideLock(out, head_c, rx, ry, rz, -1.0, 0.95, hair_root_st, hair_tip_st);
    try addSideLock(out, head_c, rx, ry, rz, 1.0, 1.15, hair_root_st, hair_tip_st);

    switch (prof.hair) {
        .martial_topknot => {
            const crown_base = head_c.add(Vec3.init(-rx * 0.22, ry * 0.90, 0));
            const crown_rings = [_]mu.RingSpec{
                .{ .center = crown_base, .rx = 0.044, .rz = 0.044, .st = trim_st, .b0 = .head },
                .{ .center = crown_base.add(Vec3.init(-0.006, 0.038, 0)), .rx = 0.050, .rz = 0.046, .st = trim_st, .b0 = .head },
                .{ .center = crown_base.add(Vec3.init(-0.010, 0.052, 0)), .rx = 0.036, .rz = 0.036, .st = trim_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &crown_rings, 10, true, false);
            const bun_rings = [_]mu.RingSpec{
                .{ .center = crown_base.add(Vec3.init(-0.008, 0.025, 0)), .rx = 0.038, .rz = 0.038, .st = hair_root_st, .b0 = .head },
                .{ .center = crown_base.add(Vec3.init(-0.012, 0.072, 0)), .rx = 0.046, .rz = 0.044, .st = hair_root_st, .b0 = .head },
                .{ .center = crown_base.add(Vec3.init(-0.014, 0.100, 0)), .rx = 0.022, .rz = 0.022, .st = hair_root_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &bun_rings, 10, true, false);
            try mu.addOrientedPrism(out, crown_base.add(Vec3.init(-0.010, 0.052, -0.105)), crown_base.add(Vec3.init(-0.010, 0.058, 0.110)), Vec3.init(1, 0, 0), .{ 0.006, 0.006 }, .{ 0.004, 0.004 }, 6, trim_st, .head);

            const hair_mid_st: mu.PartStyle = .{
                .col = mu.mix3(pal.hair, pal.hair_tip, 0.42),
                .rough = 0.39,
                .ao = 0.92,
                .edge = 0.58,
                .mat_id = hs.MatId.anime_hair,
                .fam_id = hs.Fam.anime_hair,
            };

            const back_root = head_c.add(Vec3.init(-rx * 0.88, ry * 0.14, 0));
            const back_count: usize = 6;
            for (0..back_count) |si| {
                const f = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(back_count - 1)) * 2.0 - 1.0;
                const arch = 1.0 - f * f;
                const drop = 0.48 + 0.22 * arch + 0.04 * @sin(@as(f32, @floatFromInt(si)) * 2.1);
                const z0 = f * 0.068;
                const sweep_z = 0.06 + f * 0.10;
                const r = Vec3.init(-f * 0.22, 0, 1).norm();
                const hw: f32 = 0.044 + 0.012 * arch;
                const nodes = [_]mu.RibbonNode{
                    .{ .p = back_root.add(Vec3.init(0.01, 0.03 * arch, z0)), .right = r, .half_w = hw, .thick = 0.020, .st = hair_root_st, .b0 = .head, .w0 = 0.9, .b1 = .chest },
                    .{ .p = back_root.add(Vec3.init(-0.07 - 0.02 * arch, -drop * 0.34, z0 + sweep_z * 0.35)), .right = r, .half_w = hw * 0.96, .thick = 0.016, .st = hair_root_st, .b0 = .chest, .w0 = 0.65, .b1 = .head },
                    .{ .p = back_root.add(Vec3.init(-0.11 - 0.03 * arch, -drop * 0.70, z0 + sweep_z * 0.74)), .right = r, .half_w = hw * 0.72, .thick = 0.011, .st = hair_mid_st, .b0 = .chest, .w0 = 0.85, .b1 = .spine },
                    .{ .p = back_root.add(Vec3.init(-0.14 - 0.02 * arch, -drop, z0 + sweep_z)), .right = r, .half_w = hw * 0.14, .thick = 0.004, .st = hair_tip_st, .b0 = .chest, .w0 = 0.85, .b1 = .spine },
                };
                try mu.addThickRibbon(out, &nodes);
            }

            const wind_root = head_c.add(Vec3.init(-rx * 0.76, -ry * 0.14, rz * 0.56));
            const wind_specs = [_]struct { dz: f32, dy: f32, dx: f32, w: f32, y_off: f32 }{
                .{ .dz = 0.44, .dy = -0.22, .dx = -0.10, .w = 0.048, .y_off = 0.02 },
                .{ .dz = 0.56, .dy = -0.32, .dx = -0.12, .w = 0.054, .y_off = 0.00 },
                .{ .dz = 0.48, .dy = -0.40, .dx = -0.13, .w = 0.050, .y_off = -0.02 },
                .{ .dz = 0.36, .dy = -0.46, .dx = -0.12, .w = 0.042, .y_off = -0.04 },
            };
            for (wind_specs) |ws| {
                const start = wind_root.add(Vec3.init(0, ws.y_off, 0));
                const r = Vec3.init(0.18, 0.95, -0.22).norm();
                const nodes = [_]mu.RibbonNode{
                    .{ .p = start, .right = r, .half_w = ws.w * 0.84, .thick = 0.016, .st = hair_root_st, .b0 = .head, .w0 = 0.85, .b1 = .chest },
                    .{ .p = start.add(Vec3.init(ws.dx * 0.45, ws.dy * 0.24 + 0.01, ws.dz * 0.46)), .right = r, .half_w = ws.w * 0.96, .thick = 0.014, .st = hair_root_st, .b0 = .chest, .w0 = 0.75, .b1 = .head },
                    .{ .p = start.add(Vec3.init(ws.dx * 0.78, ws.dy * 0.64, ws.dz * 0.80)), .right = r, .half_w = ws.w * 0.72, .thick = 0.010, .st = hair_mid_st, .b0 = .chest, .w0 = 0.85, .b1 = .head },
                    .{ .p = start.add(Vec3.init(ws.dx, ws.dy, ws.dz)), .right = r, .half_w = ws.w * 0.14, .thick = 0.004, .st = hair_tip_st, .b0 = .chest, .w0 = 0.85, .b1 = .head },
                };
                try mu.addThickRibbon(out, &nodes);
            }
        },
        .swordsman_ponytail => {
            const knot = head_c.add(Vec3.init(-rx * 0.85, ry * 0.56, 0.025));
            const tie_rings = [_]mu.RingSpec{
                .{ .center = knot.add(Vec3.init(0.01, -0.01, 0)), .rx = 0.030, .rz = 0.030, .st = band_st, .b0 = .head },
                .{ .center = knot.add(Vec3.init(-0.02, 0.01, 0)), .rx = 0.028, .rz = 0.028, .st = band_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &tie_rings, 8, false, false);
            try addTailStrands(out, knot, 6, 0.48, 0.044, hair_root_st, hair_tip_st, -0.45);

            const band_rings = [_]mu.RingSpec{
                .{ .center = head_c.add(Vec3.init(0.002, ry * 0.42, 0)), .rx = rx * 1.07, .rz = rz * 1.08, .st = band_st, .b0 = .head },
                .{ .center = head_c.add(Vec3.init(0.002, ry * 0.52, 0)), .rx = rx * 1.05, .rz = rz * 1.06, .st = band_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &band_rings, 14, false, false);
            try addRibbonTail(out, head_c.add(Vec3.init(-rx * 0.96, ry * 0.45, -0.02)), 0.34, 0.018, band_st);
            try addRibbonTail(out, head_c.add(Vec3.init(-rx * 0.96, ry * 0.42, 0.025)), 0.44, 0.014, band_st);
        },
        .wild_long => {
            const back_root = head_c.add(Vec3.init(-rx * 0.72, ry * 0.25, 0));
            try addTailStrands(out, back_root, 8, 0.56, 0.056, hair_root_st, hair_tip_st, -0.18);

            for ([2]f32{ -1.0, 1.0 }) |sd| {
                const p0 = head_c.add(Vec3.init(rx * 0.62, ry * 0.70, sd * rz * 0.55));
                const p1 = p0.add(Vec3.init(0.03, 0.09 + (if (sd > 0) @as(f32, 0.025) else 0), sd * 0.045));
                const p2 = p1.add(Vec3.init(-0.04, 0.11, sd * 0.05));
                const horn_rings = [_]mu.RingSpec{
                    .{ .center = p0, .rx = 0.020, .rz = 0.016, .st = trim_st, .b0 = .head },
                    .{ .center = p1, .rx = 0.014, .rz = 0.011, .st = trim_st, .b0 = .head },
                    .{ .center = p2, .rx = 0.004, .rz = 0.004, .st = band_st, .b0 = .head },
                };
                try mu.addLoftedTube(out, &horn_rings, 6, true, true);
            }
        },
        else => try hair_extra.buildExtraHair(out, prof, head_c, rx, ry, rz, hair_root_st, hair_tip_st, trim_st, band_st),
    }
}

fn addHairSkullCap(out: *BakeMesh, head_c: Vec3, rx: f32, ry: f32, rz: f32, st: mu.PartStyle) !void {
    const N_PHI: usize = 6;
    const N_THETA: usize = 16;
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
            const r_scale = 1.07 + 0.04 * (1.0 - fp);
            const p = head_c.add(Vec3.init(
                ct * cp * rx * r_scale,
                y_frac * ry * 1.08,
                st_a * cp * rz * r_scale,
            ));
            const n = p.sub(head_c).norm();
            grid[pi][ti] = try out.addVert(mu.makeVertex(p, n, st, .head, 1.0, .head));
        }
    }

    for (0..N_PHI) |pi| {
        for (0..N_THETA) |ti| {
            const tn = (ti + 1) % N_THETA;
            try out.addQuad(grid[pi][ti], grid[pi][tn], grid[pi + 1][tn], grid[pi + 1][ti]);
        }
    }
}

fn addBangLock(
    out: *BakeMesh,
    head_c: Vec3,
    rx: f32,
    ry: f32,
    rz: f32,
    yaw: f32,
    len_k: f32,
    half_w: f32,
    st_root: mu.PartStyle,
    st_tip: mu.PartStyle,
) !void {
    const dir = Vec3.init(@cos(yaw), 0, @sin(yaw)).norm();
    const right = Vec3.init(-dir.z, 0, dir.x);
    const root = head_c.add(Vec3.init(dir.x * rx * 0.96, ry * 0.86, dir.z * rz * 0.96));
    const mid = head_c.add(Vec3.init(dir.x * rx * 1.15, ry * (0.62 - 0.25 * len_k), dir.z * rz * 1.15));
    const tip = head_c.add(Vec3.init(dir.x * rx * 1.10, ry * (0.45 - 0.65 * len_k), dir.z * rz * 1.12));

    const nodes = [_]mu.RibbonNode{
        .{ .p = root, .right = right, .half_w = half_w, .thick = 0.014, .st = st_root, .b0 = .head },
        .{ .p = mid, .right = right, .half_w = half_w * 0.78, .thick = 0.011, .st = st_root, .b0 = .head },
        .{ .p = tip, .right = right, .half_w = half_w * 0.18, .thick = 0.005, .st = st_tip, .b0 = .head },
    };
    try mu.addThickRibbon(out, &nodes);
}

fn addSideLock(
    out: *BakeMesh,
    head_c: Vec3,
    rx: f32,
    ry: f32,
    rz: f32,
    side: f32,
    len_k: f32,
    st_root: mu.PartStyle,
    st_tip: mu.PartStyle,
) !void {
    const p0 = head_c.add(Vec3.init(rx * 0.30, ry * 0.55, side * rz * 1.06));
    const p1 = head_c.add(Vec3.init(rx * 0.45, ry * 0.05, side * rz * 1.12));
    const p2 = head_c.add(Vec3.init(rx * 0.55, -ry * (0.65 * len_k), side * rz * 0.94));
    const nodes = [_]mu.RibbonNode{
        .{ .p = p0, .right = Vec3.init(1, 0, 0), .half_w = 0.026, .thick = 0.016, .st = st_root, .b0 = .head },
        .{ .p = p1, .right = Vec3.init(1, 0, 0), .half_w = 0.022, .thick = 0.012, .st = st_root, .b0 = .head },
        .{ .p = p2, .right = Vec3.init(1, 0, 0), .half_w = 0.006, .thick = 0.005, .st = st_tip, .b0 = .head },
    };
    try mu.addThickRibbon(out, &nodes);
}

pub fn addTailStrands(
    out: *BakeMesh,
    origin: Vec3,
    count: usize,
    length: f32,
    width: f32,
    st_root: mu.PartStyle,
    st_tip: mu.PartStyle,
    back_sweep: f32,
) !void {
    for (0..count) |i| {
        const f = if (count <= 1) 0.0 else @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(count - 1)) * 2.0 - 1.0;
        const spread_z = f * width * 1.35;
        const drop = length * (0.85 + 0.25 * (1.0 - @abs(f)));
        const p0 = origin.add(Vec3.init(0, 0, spread_z * 0.3));
        const p1 = origin.add(Vec3.init(back_sweep * 0.55 - 0.05, -drop * 0.38, spread_z * 0.85));
        const p2 = origin.add(Vec3.init(back_sweep * 0.75 - 0.08, -drop, spread_z * 1.05));
        const r = Vec3.init(-spread_z * 0.3, 0, 1).norm();
        const nodes = [_]mu.RibbonNode{
            .{ .p = p0, .right = r, .half_w = width * 0.65, .thick = 0.022, .st = st_root, .b0 = .head },
            .{ .p = p1, .right = r, .half_w = width * 0.55, .thick = 0.016, .st = st_root, .b0 = .head },
            .{ .p = p2, .right = r, .half_w = width * 0.14, .thick = 0.006, .st = st_tip, .b0 = .head },
        };
        try mu.addThickRibbon(out, &nodes);
    }
}

pub fn addRibbonTail(out: *BakeMesh, origin: Vec3, length: f32, half_w: f32, st: mu.PartStyle) !void {
    const p0 = origin;
    const p1 = origin.add(Vec3.init(-0.14, -length * 0.45, 0.03));
    const p2 = origin.add(Vec3.init(-0.24, -length, -0.02));
    const nodes = [_]mu.RibbonNode{
        .{ .p = p0, .right = Vec3.init(0, 0, 1), .half_w = half_w, .thick = 0.007, .st = st, .b0 = .head },
        .{ .p = p1, .right = Vec3.init(0, 0, 1), .half_w = half_w * 0.9, .thick = 0.006, .st = st, .b0 = .head },
        .{ .p = p2, .right = Vec3.init(0, 0, 1), .half_w = half_w * 1.1, .thick = 0.005, .st = st, .b0 = .head },
    };
    try mu.addThickRibbon(out, &nodes);
}

fn addTacticalVisorHelmet(
    out: *BakeMesh,
    head_c: Vec3,
    rx: f32,
    ry: f32,
    rz: f32,
    shell_st: mu.PartStyle,
    trim_st: mu.PartStyle,
    glow_st: mu.PartStyle,
    heavy_crest: bool,
) !void {
    const N_PHI: usize = 6;
    const N_THETA: usize = 12;
    var grid: [N_PHI + 1][N_THETA]u32 = undefined;
    for (0..N_PHI + 1) |pi| {
        const fp = @as(f32, @floatFromInt(pi)) / @as(f32, N_PHI);
        const phi = -0.58 + fp * (std.math.pi * 0.5 + 0.58);
        const cp = @cos(phi);
        const sp_a = @sin(phi);
        for (0..N_THETA) |ti| {
            const theta = @as(f32, @floatFromInt(ti)) * std.math.tau / @as(f32, N_THETA);
            const ct = @cos(theta);
            const st_a = @sin(theta);
            const visor_cut = std.math.clamp((ct - 0.20) / 0.80, 0.0, 1.0);
            const min_y_frac = -0.58 + visor_cut * 0.96;
            const y_frac = @max(sp_a, min_y_frac);
            const back_ext = if (ct < 0) 1.0 + (-ct) * 0.24 else 1.08;
            const side_flare = 1.0 + @abs(st_a) * (1.0 - fp) * 0.14;
            const r_scale = 1.20 + 0.04 * (1.0 - fp);
            const p = head_c.add(Vec3.init(
                ct * cp * rx * r_scale * back_ext,
                y_frac * ry * 1.18,
                st_a * cp * rz * r_scale * side_flare,
            ));
            const n = p.sub(head_c).norm();
            grid[pi][ti] = try out.addVert(mu.makeVertex(p, n, shell_st, .head, 1.0, .head));
        }
    }
    for (0..N_PHI) |pi| {
        for (0..N_THETA) |ti| {
            const tn = (ti + 1) % N_THETA;
            try out.addQuad(grid[pi][ti], grid[pi][tn], grid[pi + 1][tn], grid[pi + 1][ti]);
        }
    }

    const brow_y = head_c.y + ry * 0.42;
    const visor_segs: usize = 6;
    for (0..visor_segs) |vi| {
        const a0 = -1.02 + (@as(f32, @floatFromInt(vi)) / @as(f32, visor_segs)) * 2.04;
        const a1 = -1.02 + (@as(f32, @floatFromInt(vi + 1)) / @as(f32, visor_segs)) * 2.04;
        const p0 = Vec3.init(head_c.x + @cos(a0) * rx * 1.28, brow_y - @abs(a0) * ry * 0.16, head_c.z + @sin(a0) * rz * 1.22);
        const p1 = Vec3.init(head_c.x + @cos(a1) * rx * 1.28, brow_y - @abs(a1) * ry * 0.16, head_c.z + @sin(a1) * rz * 1.22);
        try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 1, 0), .{ 0.020, 0.014 }, .{ 0.020, 0.014 }, 4, trim_st, .head);
        if (vi >= 1 and vi < visor_segs - 1) {
            try mu.addOrientedPrism(out, p0.add(Vec3.init(-0.005, -0.012, 0)), p1.add(Vec3.init(-0.005, -0.012, 0)), Vec3.init(0, 1, 0), .{ 0.008, 0.006 }, .{ 0.008, 0.006 }, 4, glow_st, .head);
        }
    }

    for ([2]f32{ -1.0, 1.0 }) |sd| {
        const temple = head_c.add(Vec3.init(rx * 0.24, ry * 0.14, sd * rz * 1.26));
        const cheek = head_c.add(Vec3.init(rx * 0.72, -ry * 0.44, sd * rz * 1.04));
        const jaw = head_c.add(Vec3.init(rx * 0.80, -ry * 0.82, sd * rz * 0.48));
        try mu.addOrientedPrism(out, temple, cheek, Vec3.init(1, 0, 0), .{ 0.036, 0.024 }, .{ 0.028, 0.020 }, 4, shell_st, .head);
        try mu.addOrientedPrism(out, cheek, jaw, Vec3.init(1, 0, 0), .{ 0.028, 0.018 }, .{ 0.018, 0.016 }, 4, shell_st, .head);
        try mu.addBox(out, head_c.add(Vec3.init(-rx * 0.04, ry * 0.04, sd * rz * 1.26)), Vec3.init(0, 0, sd), Vec3.init(0, 1, 0), .{ 0.026, 0.046, 0.042 }, trim_st, .head);
        try mu.addBox(out, head_c.add(Vec3.init(rx * 0.08, ry * 0.10, sd * rz * 1.38)), Vec3.init(0, 0, sd), Vec3.init(0, 1, 0), .{ 0.008, 0.012, 0.010 }, glow_st, .head);
    }

    try mu.addOrientedPrism(out, head_c.add(Vec3.init(rx * 0.80, -ry * 0.82, -rz * 0.48)), head_c.add(Vec3.init(rx * 0.80, -ry * 0.82, rz * 0.48)), Vec3.init(0, 1, 0), .{ 0.018, 0.016 }, .{ 0.018, 0.016 }, 4, trim_st, .head);
    const neck_rings = [_]mu.RingSpec{
        .{ .center = head_c.add(Vec3.init(-rx * 0.06, -ry * 1.48, 0)), .rx = rx * 0.84, .rz = rz * 0.92, .st = trim_st, .b0 = .neck, .w0 = 0.55, .b1 = .chest },
        .{ .center = head_c.add(Vec3.init(-rx * 0.10, -ry * 1.04, 0)), .rx = rx * 0.78, .rz = rz * 0.82, .st = trim_st, .b0 = .neck, .w0 = 0.80, .b1 = .head },
        .{ .center = head_c.add(Vec3.init(-rx * 0.12, -ry * 0.68, 0)), .rx = rx * 0.72, .rz = rz * 0.76, .st = trim_st, .b0 = .head, .w0 = 0.85, .b1 = .neck },
    };
    try mu.addLoftedTube(out, &neck_rings, 8, false, false);

    const crest_p = head_c.add(Vec3.init(rx * 1.18, ry * 0.56, 0));
    try mu.addBox(out, crest_p, Vec3.init(1, 0.2, 0).norm(), Vec3.init(0, 1, 0), .{ 0.022, 0.036, 0.022 }, trim_st, .head);
    try mu.addBox(out, crest_p.add(Vec3.init(0.016, 0.004, 0)), Vec3.init(1, 0.2, 0).norm(), Vec3.init(0, 1, 0), .{ 0.010, 0.020, 0.012 }, glow_st, .head);

    if (heavy_crest) {
        for ([2]f32{ -1.0, 1.0 }) |sd| {
            const v0 = crest_p.add(Vec3.init(0.010, -0.008, sd * 0.012));
            const v1 = crest_p.add(Vec3.init(-0.045, 0.095, sd * 0.145));
            const v2 = crest_p.add(Vec3.init(-0.085, 0.155, sd * 0.215));
            try mu.addOrientedPrism(out, v0, v1, Vec3.init(1, 0, 0), .{ 0.016, 0.008 }, .{ 0.014, 0.006 }, 4, shell_st, .head);
            try mu.addOrientedPrism(out, v1, v2, Vec3.init(1, 0, 0), .{ 0.014, 0.006 }, .{ 0.004, 0.003 }, 4, shell_st, .head);
        }
        try mu.addOrientedPrism(out, head_c.add(Vec3.init(rx * 0.85, ry * 1.12, 0)), head_c.add(Vec3.init(-rx * 1.05, ry * 1.26, 0)), Vec3.init(0, 1, 0), .{ 0.028, 0.018 }, .{ 0.044, 0.014 }, 4, trim_st, .head);
        try mu.addOrientedPrism(out, head_c.add(Vec3.init(rx * 0.55, ry * 1.18, 0)), head_c.add(Vec3.init(-rx * 0.72, ry * 1.29, 0)), Vec3.init(0, 1, 0), .{ 0.008, 0.006 }, .{ 0.009, 0.006 }, 4, glow_st, .head);
    } else {
        for ([2]f32{ -1.0, 1.0 }) |sd| {
            const v0 = crest_p.add(Vec3.init(0.010, -0.006, sd * 0.010));
            const v1 = crest_p.add(Vec3.init(-0.075, 0.115, sd * 0.140));
            try mu.addOrientedPrism(out, v0, v1, Vec3.init(1, 0, 0), .{ 0.013, 0.006 }, .{ 0.004, 0.003 }, 4, shell_st, .head);
            const f0 = head_c.add(Vec3.init(-rx * 0.35, ry * 0.64, sd * rz * 0.78));
            const f1 = head_c.add(Vec3.init(-rx * 1.38, ry * 1.12, sd * rz * 1.08));
            try mu.addOrientedPrism(out, f0, f1, Vec3.init(1, 0, 0), .{ 0.022, 0.009 }, .{ 0.005, 0.004 }, 4, trim_st, .head);
        }
        try mu.addOrientedPrism(out, head_c.add(Vec3.init(rx * 0.55, ry * 1.08, 0)), head_c.add(Vec3.init(-rx * 1.02, ry * 1.18, 0)), Vec3.init(0, 1, 0), .{ 0.020, 0.012 }, .{ 0.030, 0.008 }, 4, trim_st, .head);
        try mu.addOrientedPrism(out, head_c.add(Vec3.init(-rx * 0.10, ry * 1.15, 0)), head_c.add(Vec3.init(-rx * 0.85, ry * 1.22, 0)), Vec3.init(0, 1, 0), .{ 0.006, 0.005 }, .{ 0.006, 0.005 }, 4, glow_st, .head);
    }
}
