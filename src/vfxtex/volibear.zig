const R = @import("root.zig");

pub const id = "volibear";
pub const title = "沃利贝尔 · 不灭狂雷";
pub const T = enum { strike, bolt, bolt_fork, rush, rush_dust, bite, bite_mark, strike_zone, strike_ring, crash, crash_crack, cloud, surge, hit, arc_cage, arc_web, swing };
pub const list = .{
    .strike = R.Entry{ .name = "普攻·爪击", .slot = .A, .gen = R.g(.{ .claw = .{ .n = 3, .curve = 0.25, .width = 0.09, .spacing = 0.3 } }) },
    .bolt = R.Entry{ .name = "雷痕", .slot = .E, .gen = R.g(.{ .bolt = .{ .branches = 2, .jag = 0.3, .width = 0.03 } }) },
    .bolt_fork = R.Entry{ .name = "分叉雷", .slot = .E, .gen = R.g(.{ .bolt = .{ .branches = 5, .jag = 0.45, .width = 0.022, .glow = 0.12 } }) },
    .rush = R.Entry{ .name = "擂首一击·疾痕", .slot = .Q, .gen = R.g(.{ .streak = .{ .width = 0.36, .head = 0.2, .tail = 1.4, .fibres = 11, .ragged = 0.6 } }) },
    .rush_dust = R.Entry{ .name = "擂首一击·奔尘", .slot = .Q, .grid = 4, .gen = R.g(.{ .smoke = .{ .grow = 0.5, .warp = 0.5, .lumps = 4.5, .thin = 0.9, .rise = 0.1 } }) },
    .bite = R.Entry{ .name = "暴怒撕咬·咬合", .slot = .W, .gen = R.g(.{ .crescent = .{ .span = 1.0, .thick = 0.3, .lead = 0.5, .teeth = 1.0, .fibres = 8, .hollow = 0.6, .curl = 0.8 } }) },
    .bite_mark = R.Entry{ .name = "暴怒撕咬·齿印", .slot = .W, .gen = R.g(.{ .sigil = .{ .rings = .{ 0.7, 0, 0 }, .motif = .axes, .motif_n = 6, .rough = 0.8 } }) },
    .strike_zone = R.Entry{ .name = "霹雳天降·雷阵", .slot = .E, .gen = R.g(.{ .sigil = .{ .rings = .{ 0.95, 0.72, 0.28 }, .spokes = 0, .motif = .bolts, .motif_n = 7 } }) },
    .strike_ring = R.Entry{ .name = "霹雳天降·雷环", .slot = .E, .gen = R.g(.{ .ring = .{ .r = 0.9, .w = 0.04, .breaks = 0.4, .ticks = 15, .tick_len = 0.14, .brush = 0.6 } }) },
    .crash = R.Entry{ .name = "天声震落·跃砸", .slot = .R, .gen = R.g(.{ .burst = .{ .spikes = 10, .long = 0.98, .short = 0.6, .width = 0.12, .core = 0.4, .ring = 0.85, .jag = 0.9, .dots = 26 } }) },
    .crash_crack = R.Entry{ .name = "天声震落·裂地", .slot = .R, .gen = R.g(.{ .crack = .{ .scale = 2.8, .radial = 10, .web = 0.9, .width = 0.032, .reach = 0.99 } }) },
    .cloud = R.Entry{ .name = "雷云序列", .slot = .E, .grid = 4, .gen = R.g(.{ .smoke = .{ .grow = 0.35, .warp = 1.0, .lumps = 3.2, .thin = 0.4, .rise = -0.1 } }) },
    .surge = R.Entry{ .name = "狂雷渐起", .slot = .P, .gen = R.g(.{ .swirl = .{ .arms = 3, .tight = 2.8, .width = 0.4, .hole = 0.25 } }) },
    .hit = R.Entry{ .name = "受击·雷痕", .slot = .hit, .gen = R.g(.{ .bolt = .{ .branches = 3, .jag = 0.5, .width = 0.04, .glow = 0.2 } }) },
    .arc_cage = R.Entry{ .name = "霹雳天降·雷柱", .slot = .E, .tile_u = true, .gen = R.g(.{ .veil = .{ .cells = 9, .crack_w = 0.016, .streaks = 14, .base = 0.8, .film = 0.08, .jit = 1.0 } }) },
    .arc_web = R.Entry{ .name = "电网流纹（遮罩）", .slot = .E, .tile = true, .gen = R.g(.{ .pan = .{ .kind = .web, .nx = 7, .ny = 4, .width = 0.022 } }) },
    .swing = R.Entry{ .name = "雷爪拖尾", .slot = .A, .gen = R.g(.{ .swing = .{ .fibres = 6, .edge = 0.1, .chips = 0.9, .ragged = 0.8 } }) },
};
