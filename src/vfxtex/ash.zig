const R = @import("root.zig");

pub const id = "ash";
pub const title = "隙 · 隐竹客";
pub const T = enum { slash, whet_edge, whet_glint, whirl, whirl_cut, leaf, flake, wind, vault_dust, vault_burst, grove, grove_stalk, grove_cut, ash_trail, hit, swing };
pub const list = .{
    .slash = R.Entry{ .name = "普攻·细刃", .slot = .A, .gen = R.g(.{ .crescent = .{ .span = 1.0, .radius = 0.9, .thick = 0.16, .lead = 0.78, .fibres = 26, .hollow = 0.15, .curl = 0.4, .trail = 0.35 } }) },
    .whet_edge = R.Entry{ .name = "开刃·刃光", .slot = .Q, .gen = R.g(.{ .streak = .{ .width = 0.12, .head = 0.08, .tail = 2.8, .fibres = 4, .ragged = 0.1 } }) },
    .whet_glint = R.Entry{ .name = "开刃·锋芒", .slot = .Q, .gen = R.g(.{ .burst = .{ .spikes = 4, .long = 0.98, .short = 0.35, .width = 0.035, .core = 0.16, .jag = 0.0 } }) },
    .whirl = R.Entry{ .name = "回风·旋刃", .slot = .W, .gen = R.g(.{ .swirl = .{ .arms = 2, .tight = 0.9, .width = 0.22, .hole = 0.42, .fibres = 30 } }) },
    .whirl_cut = R.Entry{ .name = "回风·回刃", .slot = .W, .gen = R.g(.{ .crescent = .{ .span = 1.6, .radius = 0.92, .thick = 0.12, .lead = 0.85, .fibres = 30, .hollow = 0, .curl = 0.6, .trail = 0.6 } }) },
    .leaf = R.Entry{ .name = "竹叶", .slot = .P, .grid = 2, .variants = true, .gen = R.g(.{ .leaf = .{ .width = 0.13, .curve = 0.2, .veins = 9, .bulge = 0.45 } }) },
    .flake = R.Entry{ .name = "落灰片", .slot = .P, .grid = 2, .variants = true, .gen = R.g(.{ .shard = .{ .sides = 7, .sharp = 0.2, .chip = 1.0, .long = 0.8 } }) },
    .wind = R.Entry{ .name = "风痕", .slot = .E, .gen = R.g(.{ .streak = .{ .width = 0.2, .head = 0.5, .tail = 0.8, .fibres = 18, .kink = 0.6, .ragged = 0.7 } }) },
    .vault_dust = R.Entry{ .name = "借壁·壁尘", .slot = .E, .grid = 4, .gen = R.g(.{ .smoke = .{ .grow = 0.55, .warp = 0.45, .lumps = 4, .thin = 0.9, .rise = 0.05 } }) },
    .vault_burst = R.Entry{ .name = "借壁·弹射", .slot = .E, .gen = R.g(.{ .burst = .{ .spikes = 6, .long = 0.95, .short = 0.5, .width = 0.05, .core = 0.2, .jag = 0.3, .dots = 10 } }) },
    .grove = R.Entry{ .name = "过林·竹阵", .slot = .R, .gen = R.g(.{ .sigil = .{ .rings = .{ 0.9, 0.62, 0 }, .spokes = 3, .motif = .bamboo, .motif_n = 5 } }) },
    .grove_stalk = R.Entry{ .name = "过林·竹影", .slot = .R, .tile_u = true, .gen = R.g(.{ .stalk = .{ .width = 0.15, .nodes = 3 } }) },
    .grove_cut = R.Entry{ .name = "过林·掠刃", .slot = .R, .gen = R.g(.{ .streak = .{ .width = 0.18, .head = 0.1, .tail = 1.9, .fibres = 22, .ragged = 0.25, .split = 0.8 } }) },
    .ash_trail = R.Entry{ .name = "刀尾灰流", .slot = .A, .tile_u = true, .gen = R.g(.{ .cord = .{ .strands = 5, .twist = 2, .width = 0.1 } }) },
    .hit = R.Entry{ .name = "受击·细痕", .slot = .hit, .gen = R.g(.{ .burst = .{ .spikes = 3, .long = 0.98, .short = 0.55, .width = 0.05, .core = 0.14, .jag = 0.1 } }) },
    .swing = R.Entry{ .name = "叶刃拖尾", .slot = .A, .gen = R.g(.{ .swing = .{ .fibres = 14, .edge = 0.06, .chips = 0.35, .ragged = 0.5 } }) },
};
