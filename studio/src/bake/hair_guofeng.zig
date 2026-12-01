//! Guofeng stylized anime hair + martial/swordsman/warlord crowns in Game bind space (+X forward, +Y up, +Z right).
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const hair_extra = @import("hair_extra.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;

/// Builds head skull cap, layered asymmetric bangs, side locks, crown/ribbon, and silhouette hair bundle.
pub fn buildHair(out: *BakeMesh, prof: hs.HeroProfile, sp: spec.CharSpec, hr: hs.HangRig) !void {
    const pal = prof.pal;
    const head_c = hr.toGame(Vec3.init(0, sp.headCenterY(), 0.004));
    const rx = sp.head_d * 0.5 * hr.scale; // front-back (+X)
    const ry = sp.head_h * 0.5 * hr.scale; // vertical (+Y)
    const rz = sp.head_w * 0.5 * hr.scale; // left-right (+Z)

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

    // 1. Sculpted cranial hair base shell (covers top/back/temples without covering eyes/face)
    try addHairSkullCap(out, head_c, rx, ry, rz, hair_root_st);

    // 2. Layered asymmetric front bangs + temple side-locks (clear of eyes, framing cheeks)
    const bang_count: usize = 7;
    for (0..bang_count) |bi| {
        const f = @as(f32, @floatFromInt(bi)) / @as(f32, @floatFromInt(bang_count - 1)) * 2.0 - 1.0; // -1..+1
        const yaw = f * 0.72 + (if (bi % 2 == 0) @as(f32, 0.05) else -0.04);
        const len_k: f32 = switch (prof.hair) {
            .martial_topknot, .swept_war_mane, .horned_kiln_crown => 0.52 + 0.14 * @abs(f) + 0.08 * @sin(@as(f32, @floatFromInt(bi)) * 1.9),
            .swordsman_ponytail, .noble_chignon, .ribbon_twin_long => 0.62 + 0.18 * @max(0.0, f) + 0.10 * @cos(@as(f32, @floatFromInt(bi)) * 2.3),
            .shattered_bob, .silver_asym_cut => 0.58 + 0.24 * @max(0.0, -f) + 0.08 * @sin(@as(f32, @floatFromInt(bi)) * 2.1),
            .wild_long, .storm_wild_mane, .brawler_crest => 0.68 + 0.20 * @abs(f) + 0.12 * @sin(@as(f32, @floatFromInt(bi)) * 2.7),
        };
        try addBangLock(out, head_c, rx, ry, rz, yaw, len_k, 0.022 + 0.008 * @abs(f), hair_root_st, hair_tip_st);
    }

    // Two long framing cheek locks (asymmetric left/right)
    try addSideLock(out, head_c, rx, ry, rz, -1.0, 0.95, hair_root_st, hair_tip_st);
    try addSideLock(out, head_c, rx, ry, rz, 1.0, 1.15, hair_root_st, hair_tip_st);

    // 3. Silhouette-defining hero hair & headgear
    switch (prof.hair) {
        .martial_topknot => {
            // High martial topknot + golden battle crown + short back plume
            const crown_base = head_c.add(Vec3.init(-rx * 0.14, ry * 0.94, 0));
            const crown_rings = [_]mu.RingSpec{
                .{ .center = crown_base, .rx = 0.052, .rz = 0.052, .st = trim_st, .b0 = .head },
                .{ .center = crown_base.add(Vec3.init(-0.005, 0.055, 0)), .rx = 0.062, .rz = 0.058, .st = trim_st, .b0 = .head },
                .{ .center = crown_base.add(Vec3.init(-0.010, 0.075, 0)), .rx = 0.044, .rz = 0.044, .st = trim_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &crown_rings, 10, true, false);

            // Topknot hair tuft rising out of crown + trailing back tail
            try addTailStrands(out, crown_base.add(Vec3.init(-0.01, 0.06, 0)), 3, 0.24, 0.036, hair_root_st, hair_tip_st, -0.35);
            try addTailStrands(out, head_c.add(Vec3.init(-rx * 0.92, -ry * 0.20, 0)), 4, 0.26, 0.042, hair_root_st, hair_tip_st, -0.15);
        },
        .swordsman_ponytail => {
            // Asymmetric off-center high swordsman ponytail + forehead headband & fluttering ribbon
            const knot = head_c.add(Vec3.init(-rx * 0.85, ry * 0.56, 0.025));
            const tie_rings = [_]mu.RingSpec{
                .{ .center = knot.add(Vec3.init(0.01, -0.01, 0)), .rx = 0.030, .rz = 0.030, .st = band_st, .b0 = .head },
                .{ .center = knot.add(Vec3.init(-0.02, 0.01, 0)), .rx = 0.028, .rz = 0.028, .st = band_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &tie_rings, 8, false, false);
            try addTailStrands(out, knot, 6, 0.48, 0.044, hair_root_st, hair_tip_st, -0.45);

            // Forehead ribbon band + two uneven fluttering ends
            const band_rings = [_]mu.RingSpec{
                .{ .center = head_c.add(Vec3.init(0.002, ry * 0.42, 0)), .rx = rx * 1.07, .rz = rz * 1.08, .st = band_st, .b0 = .head },
                .{ .center = head_c.add(Vec3.init(0.002, ry * 0.52, 0)), .rx = rx * 1.05, .rz = rz * 1.06, .st = band_st, .b0 = .head },
            };
            try mu.addLoftedTube(out, &band_rings, 14, false, false);
            try addRibbonTail(out, head_c.add(Vec3.init(-rx * 0.96, ry * 0.45, -0.02)), 0.34, 0.018, band_st);
            try addRibbonTail(out, head_c.add(Vec3.init(-rx * 0.96, ry * 0.42, 0.025)), 0.44, 0.014, band_st);
        },
        .wild_long => {
            // Sweeping layered warlord hair + crimson tips + twin dark-gold brow horns
            const back_root = head_c.add(Vec3.init(-rx * 0.72, ry * 0.25, 0));
            try addTailStrands(out, back_root, 8, 0.56, 0.056, hair_root_st, hair_tip_st, -0.18);

            // Twin asymmetric dark-gold demon-general hairpins / brow horns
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
            const ct = @cos(theta); // +X front
            const st_a = @sin(theta); // +Z right

            // Keep front face open below forehead (ct > 0.35 rises cleanly above brows)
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
