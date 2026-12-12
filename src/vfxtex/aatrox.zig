const R = @import("root.zig");

pub const id = "aatrox";
pub const title = "亚托克斯 · 暗裔剑魔";
pub const T = enum { strike, flame, flame_lean, ember, heat, cleave, cleave_sweet, chain, chain_glow, bind, dash, scorch, aatrox_ring, aatrox_sigil, hit, swing };
pub const list = .{
    .strike = R.Entry{ .name = "普攻·赐死剑气", .slot = .A, .gen = R.g(.{ .crescent = .{ .span = 0.95, .thick = 0.3, .lead = 0.7, .teeth = 0.3, .fibres = 12, .hollow = 0.3, .trail = 0.8 } }) },
    .flame = R.Entry{ .name = "火舌序列", .slot = .P, .grid = 4, .gen = R.g(.{ .flame = .{ .tongues = 2.5, .height = 1.0 } }) },
    .flame_lean = R.Entry{ .name = "斜焰序列", .slot = .R, .grid = 4, .gen = R.g(.{ .flame = .{ .tongues = 3.5, .lean = 0.7, .height = 0.9, .flicker = 1.4 } }) },
    .ember = R.Entry{ .name = "余烬", .slot = .P, .grid = 2, .variants = true, .gen = R.g(.{ .ember = .{ .count = 6, .tail = 0.7 } }) },
    .heat = R.Entry{ .name = "热烟序列", .slot = .R, .grid = 4, .gen = R.g(.{ .smoke = .{ .grow = 0.6, .warp = 0.9, .lumps = 2.5, .thin = 0.6, .rise = 0.45 } }) },
    .cleave = R.Entry{ .name = "暗裔利刃·巨刃", .slot = .Q, .gen = R.g(.{ .crescent = .{ .span = 1.25, .thick = 0.44, .lead = 0.68, .teeth = 0.65, .fibres = 12, .hollow = 0.22, .trail = 1.0 } }) },
    .cleave_sweet = R.Entry{ .name = "暗裔利刃·甜区", .slot = .Q, .gen = R.g(.{ .ring = .{ .r = 0.82, .w = 0.09, .breaks = 0.25, .ticks = 0, .glow = 0.8, .brush = 0.8 } }) },
    .chain = R.Entry{ .name = "恶火束链·链节", .slot = .W, .tile_u = true, .gen = R.g(.{ .cord = .{ .links = 10, .width = 0.09 } }) },
    .chain_glow = R.Entry{ .name = "恶火束链·炽光", .slot = .W, .tile_u = true, .gen = R.g(.{ .cord = .{ .strands = 2, .twist = 5, .width = 0.15 } }) },
    .bind = R.Entry{ .name = "恶火束链·束缚圈", .slot = .W, .gen = R.g(.{ .swirl = .{ .arms = 4, .tight = 2.6, .width = 0.55, .hole = 0.14, .fibres = 16 } }) },
    .dash = R.Entry{ .name = "暗影冲决·焰痕", .slot = .E, .gen = R.g(.{ .streak = .{ .width = 0.4, .head = 0.25, .tail = 1.0, .fibres = 8, .ragged = 0.9, .kink = 0.2 } }) },
    .scorch = R.Entry{ .name = "焦裂", .slot = .Q, .gen = R.g(.{ .crack = .{ .scale = 4, .radial = 6, .web = 0.5, .width = 0.03, .reach = 0.9 } }) },
    .aatrox_ring = R.Entry{ .name = "大灭·焰环", .slot = .R, .gen = R.g(.{ .ring = .{ .r = 0.74, .w = 0.12, .breaks = 0.15, .brush = 0.9, .glow = 0.6 } }) },
    .aatrox_sigil = R.Entry{ .name = "大灭·棘刺爆裂", .slot = .R, .gen = R.g(.{ .burst = .{ .spikes = 14, .long = 0.98, .short = 0.54, .width = 0.085, .core = 0.36, .ring = 0.52, .jag = 0.95, .dots = 14 } }) },
    .hit = R.Entry{ .name = "受击·灼痕", .slot = .hit, .gen = R.g(.{ .burst = .{ .spikes = 6, .long = 0.85, .short = 0.45, .width = 0.11, .core = 0.34, .jag = 0.9, .dots = 8 } }) },
    .swing = R.Entry{ .name = "赐死剑气拖尾", .slot = .A, .gen = R.g(.{ .swing = .{ .fibres = 12, .edge = 0.16, .chips = 0.85, .wisp = 0.9 } }) },
};
