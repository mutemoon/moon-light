//! 玄：黑窑封窑。黑烟序列、重杵砸痕、凝壳、烟爪、窑门阵。
const root = @import("root.zig");
const m = @import("motif.zig");
const E = root.Entry;

pub const id = "mordekaiser";
pub const title = "莫德凯撒 · 铁铠冥魂";
pub const T = enum { strike, smoke, smoke_aura, cinder, pestle, pestle_crack, shell, shell_crack, claw, claw_tendril, kiln, kiln_wall, ghost, hit, swing };
pub const list = .{
    .strike = E{ .name = "普攻·杵影", .slot = .A, .gen = m.crescent(.{ .span = 0.6, .thick = 0.5, .lead = 0.6, .teeth = 0.2, .fibres = 6, .hollow = 0.05, .trail = 0.9 }) },
    .smoke = E{ .name = "黑烟序列", .slot = .P, .grid = 4, .gen = m.smoke(.{ .grow = 0.55, .warp = 0.8, .lumps = 2.6, .thin = 0.5, .rise = 0.3 }) },
    .smoke_aura = E{ .name = "黑暗起兮·光环", .slot = .P, .gen = m.swirl(.{ .arms = 4, .tight = 1.0, .width = 0.6, .hole = 0.5, .fibres = 8 }) },
    .cinder = E{ .name = "窑灰", .slot = .P, .grid = 2, .variants = true, .gen = m.dust(.{ .clumps = 7, .grain = 1.0 }) },
    .pestle = E{ .name = "破灭之锤·砸痕", .slot = .Q, .gen = m.burst(.{ .spikes = 7, .long = 0.9, .short = 0.6, .width = 0.14, .core = 0.45, .ring = 0.75, .jag = 0.9 }) },
    .pestle_crack = E{ .name = "破灭之锤·地裂", .slot = .Q, .gen = m.crack(.{ .scale = 3, .radial = 5, .web = 0.8, .width = 0.035, .reach = 0.95 }) },
    .shell = E{ .name = "不坏之身·护盾壳", .slot = .W, .gen = m.crack(.{ .scale = 5, .radial = 0, .web = 1.0, .width = 0.02, .reach = 0.92 }) },
    .shell_crack = E{ .name = "不坏之身·破盾", .slot = .W, .grid = 2, .variants = true, .gen = m.shard(.{ .sides = 5, .sharp = 0.4, .chip = 0.6, .long = 1.1 }) },
    .claw = E{ .name = "断魂一扼·爪痕", .slot = .E, .gen = m.claw(.{ .n = 3, .curve = 0.6, .width = 0.1, .spacing = 0.34 }) },
    .claw_tendril = E{ .name = "断魂一扼·幽爪", .slot = .E, .gen = m.streak(.{ .width = 0.3, .head = 0.4, .tail = 0.6, .fibres = 6, .kink = 0.9, .ragged = 1.0 }) },
    .kiln = E{ .name = "轮回绝境·界门", .slot = .R, .gen = m.sigil(.{ .rings = .{ 0.95, 0.82, 0 }, .spokes = 6, .motif = .kiln, .rough = 0.7 }) },
    .kiln_wall = E{ .name = "轮回绝境·界壁", .slot = .R, .tile_u = true, .gen = m.cord(.{ .strands = 5, .twist = 1, .width = 0.25 }) },
    .ghost = E{ .name = "轮回绝境·残影", .slot = .R, .gen = m.ink(.{ .drops = 0.3, .spread = 0.6, .rim = 1.0, .streaks = 3 }) },
    .hit = E{ .name = "受击·墨痕", .slot = .hit, .gen = m.ink(.{ .drops = 0.6, .spread = 0.3, .rim = 0.7, .streaks = 6 }) },
    .swing = E{ .name = "杵烟拖尾", .slot = .A, .gen = m.swing(.{ .fibres = 6, .edge = 0.18, .wisp = 1.0, .chips = 0.3 }) },
};
