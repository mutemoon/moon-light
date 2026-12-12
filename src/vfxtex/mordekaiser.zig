const R = @import("root.zig");

pub const id = "mordekaiser";
pub const title = "莫德凯撒 · 铁铠冥魂";
pub const T = enum { strike, smoke, smoke_aura, cinder, pestle, pestle_crack, shell, shell_crack, claw, claw_tendril, kiln, kiln_wall, ghost, hit, swing };
pub const list = .{
    .strike = R.Entry{ .name = "普攻·杵影", .slot = .A, .gen = R.g(.{ .crescent = .{ .span = 0.6, .thick = 0.5, .lead = 0.6, .teeth = 0.2, .fibres = 6, .hollow = 0.05, .trail = 0.9 } }) },
    .smoke = R.Entry{ .name = "黑烟序列", .slot = .P, .grid = 4, .gen = R.g(.{ .smoke = .{ .grow = 0.55, .warp = 0.8, .lumps = 2.6, .thin = 0.5, .rise = 0.3 } }) },
    .smoke_aura = R.Entry{ .name = "黑暗起兮·光环", .slot = .P, .gen = R.g(.{ .swirl = .{ .arms = 4, .tight = 1.0, .width = 0.6, .hole = 0.5, .fibres = 8 } }) },
    .cinder = R.Entry{ .name = "冥尘", .slot = .P, .grid = 2, .variants = true, .gen = R.g(.{ .dust = .{ .clumps = 7, .grain = 1.0 } }) },
    .pestle = R.Entry{ .name = "破灭之锤·砸痕", .slot = .Q, .gen = R.g(.{ .burst = .{ .spikes = 7, .long = 0.9, .short = 0.6, .width = 0.14, .core = 0.45, .ring = 0, .jag = 0.9 } }) },
    .pestle_crack = R.Entry{ .name = "破灭之锤·地裂", .slot = .Q, .gen = R.g(.{ .crack = .{ .scale = 3, .radial = 5, .web = 0.8, .width = 0.035, .reach = 0.95 } }) },
    .shell = R.Entry{ .name = "不坏之身·护盾壳", .slot = .W, .gen = R.g(.{ .crack = .{ .scale = 5, .radial = 0, .web = 1.0, .width = 0.02, .reach = 0.92 } }) },
    .shell_crack = R.Entry{ .name = "不坏之身·破盾", .slot = .W, .grid = 2, .variants = true, .gen = R.g(.{ .shard = .{ .sides = 5, .sharp = 0.4, .chip = 0.6, .long = 1.1 } }) },
    .claw = R.Entry{ .name = "断魂一扼·爪痕", .slot = .E, .gen = R.g(.{ .claw = .{ .n = 3, .curve = 0.6, .width = 0.1, .spacing = 0.34 } }) },
    .claw_tendril = R.Entry{ .name = "断魂一扼·幽爪", .slot = .E, .gen = R.g(.{ .streak = .{ .width = 0.3, .head = 0.4, .tail = 0.6, .fibres = 6, .kink = 0.9, .ragged = 1.0 } }) },
    .kiln = R.Entry{ .name = "轮回绝境·界门", .slot = .R, .gen = R.g(.{ .sigil = .{ .rings = .{ 0.95, 0.82, 0 }, .spokes = 6, .motif = .kiln, .rough = 0.7 } }) },
    .kiln_wall = R.Entry{ .name = "轮回绝境·界壁", .slot = .R, .tile_u = true, .gen = R.g(.{ .cord = .{ .strands = 5, .twist = 1, .width = 0.25 } }) },
    .ghost = R.Entry{ .name = "轮回绝境·残影", .slot = .R, .gen = R.g(.{ .ink = .{ .drops = 0.3, .spread = 0.6, .rim = 1.0, .streaks = 3 } }) },
    .hit = R.Entry{ .name = "受击·墨痕", .slot = .hit, .gen = R.g(.{ .ink = .{ .drops = 0.6, .spread = 0.3, .rim = 0.7, .streaks = 6 } }) },
    .swing = R.Entry{ .name = "杵烟拖尾", .slot = .A, .gen = R.g(.{ .swing = .{ .fibres = 6, .edge = 0.18, .wisp = 1.0, .chips = 0.3 } }) },
};
