const R = @import("root.zig");

pub const id = "darius";
pub const title = "德莱厄斯 · 诺克萨斯之手";
pub const T = enum { strike, chip, bleed, bleed_full, spin, spin_inner, chop, chop_slow, drag, drag_cone, execute, execute_slit, boil, hit, swing };
pub const list = .{
    .strike = R.Entry{ .name = "普攻·斧影", .slot = .A, .gen = R.g(.{ .crescent = .{ .span = 0.85, .thick = 0.45, .lead = 0.8, .teeth = 1.0, .fibres = 8, .hollow = 0.15 } }) },
    .chip = R.Entry{ .name = "铁屑", .slot = .P, .grid = 2, .variants = true, .gen = R.g(.{ .shard = .{ .sides = 3, .sharp = 0.7, .chip = 1.2, .long = 1.0 } }) },
    .bleed = R.Entry{ .name = "出血·血纹", .slot = .P, .gen = R.g(.{ .ink = .{ .drops = 0.8, .spread = 0.35, .rim = 0.3, .streaks = 4 } }) },
    .bleed_full = R.Entry{ .name = "出血·血怒", .slot = .P, .gen = R.g(.{ .crack = .{ .scale = 5, .radial = 5, .web = 0.6, .width = 0.03, .reach = 0.8 } }) },
    .spin = R.Entry{ .name = "大杀四方·外圈", .slot = .Q, .gen = R.g(.{ .swirl = .{ .arms = 2, .tight = 0.5, .width = 0.42, .hole = 0.55, .fibres = 12 } }) },
    .spin_inner = R.Entry{ .name = "大杀四方·内圈", .slot = .Q, .gen = R.g(.{ .ring = .{ .r = 0.5, .w = 0.08, .breaks = 0.5, .brush = 0.9 } }) },
    .chop = R.Entry{ .name = "致残打击·重劈", .slot = .W, .gen = R.g(.{ .crescent = .{ .span = 0.7, .thick = 0.55, .lead = 0.85, .teeth = 0.8, .fibres = 6, .hollow = 0.1, .trail = 0.4 } }) },
    .chop_slow = R.Entry{ .name = "致残打击·减速纹", .slot = .W, .gen = R.g(.{ .crack = .{ .scale = 3, .radial = 4, .web = 0.2, .width = 0.05, .reach = 0.95 } }) },
    .drag = R.Entry{ .name = "无情铁手·拖痕", .slot = .E, .gen = R.g(.{ .claw = .{ .n = 4, .curve = 0.3, .width = 0.08, .spacing = 0.3 } }) },
    .drag_cone = R.Entry{ .name = "无情铁手·回钩", .slot = .E, .gen = R.g(.{ .crescent = .{ .span = 1.0, .thick = 0.25, .lead = 0.35, .teeth = 0.5, .fibres = 14, .curl = 1.0, .trail = 0.5 } }) },
    .execute = R.Entry{ .name = "诺克萨斯断头台·跃斩", .slot = .R, .gen = R.g(.{ .streak = .{ .width = 0.5, .head = 0.12, .tail = 0.7, .fibres = 9, .ragged = 0.8 } }) },
    .execute_slit = R.Entry{ .name = "诺克萨斯断头台·裂痕", .slot = .R, .gen = R.g(.{ .streak = .{ .width = 0.3, .head = 0.4, .tail = 0.4, .fibres = 5, .ragged = 0.5, .split = 1 } }) },
    .boil = R.Entry{ .name = "血怒气焰", .slot = .P, .grid = 4, .gen = R.g(.{ .flame = .{ .tongues = 4, .height = 0.8, .flicker = 1.6 } }) },
    .hit = R.Entry{ .name = "受击·崩口", .slot = .hit, .gen = R.g(.{ .burst = .{ .spikes = 5, .long = 0.98, .short = 0.5, .width = 0.14, .core = 0.28, .jag = 1.0 } }) },
    .swing = R.Entry{ .name = "斧影拖尾", .slot = .A, .gen = R.g(.{ .swing = .{ .fibres = 8, .edge = 0.16, .teeth = 0.6, .chips = 0.6 } }) },
};
