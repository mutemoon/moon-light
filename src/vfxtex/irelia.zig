//! 翎：青瓷翎羽。翎刃、羽片、敛屏、双引连线、裂印、千片阵。
const root = @import("root.zig");
const m = @import("motif.zig");
const E = root.Entry;

pub const id = "irelia";
pub const title = "艾瑞莉娅 · 刀锋舞者";
pub const T = enum { strike, feather, quill, dart, screen, screen_sweep, link, link_glow, mark, mark_crack, field, field_ring, chime, hit, swing };
pub const list = .{
    .strike = E{ .name = "普攻·翎刃", .slot = .A, .gen = m.leaf(.{ .width = 0.2, .curve = 0.1, .feather = true, .bulge = 0.55 }) },
    .feather = E{ .name = "瓷羽", .slot = .P, .grid = 2, .variants = true, .gen = m.leaf(.{ .width = 0.24, .curve = 0.35, .feather = true, .split = 1, .bulge = 0.6 }) },
    .quill = E{ .name = "翎管碎瓷", .slot = .P, .grid = 2, .variants = true, .gen = m.shard(.{ .sides = 4, .sharp = 0.9, .chip = 0.2, .long = 1.8 }) },
    .dart = E{ .name = "利刃冲击·掠影", .slot = .Q, .gen = m.streak(.{ .width = 0.3, .head = 0.2, .tail = 1.2, .fibres = 20, .ragged = 0.3, .kink = 0.15 }) },
    .screen = E{ .name = "距破之舞·刃屏", .slot = .W, .gen = m.sigil(.{ .rings = .{ 0.9, 0, 0 }, .motif = .feathers, .motif_n = 11, .rough = 0.3 }) },
    .screen_sweep = E{ .name = "距破之舞·挥扫", .slot = .W, .gen = m.crescent(.{ .span = 1.3, .thick = 0.28, .lead = 0.6, .teeth = 0.8, .fibres = 24, .hollow = 0.3, .trail = 0.6 }) },
    .link = E{ .name = "比翼双刃·连线", .slot = .E, .tile_u = true, .gen = m.cord(.{ .strands = 2, .twist = 6, .width = 0.06, .beads = 3 }) },
    .link_glow = E{ .name = "比翼双刃·汇合", .slot = .E, .gen = m.burst(.{ .spikes = 6, .long = 0.9, .short = 0.55, .width = 0.07, .core = 0.3, .ring = 0.7 }) },
    .mark = E{ .name = "裂印", .slot = .E, .gen = m.sigil(.{ .rings = .{ 0.7, 0.45, 0 }, .spokes = 5, .motif = .feathers, .motif_n = 3, .rough = 0.6 }) },
    .mark_crack = E{ .name = "裂印·开片", .slot = .E, .gen = m.crack(.{ .scale = 6, .radial = 4, .web = 0.9, .width = 0.016, .reach = 0.75 }) },
    .field = E{ .name = "先锋之刃", .slot = .R, .gen = m.sigil(.{ .rings = .{ 0.96, 0.78, 0.5 }, .spokes = 13, .motif = .feathers, .motif_n = 16, .rough = 0.5 }) },
    .field_ring = E{ .name = "先锋之刃·旋刃", .slot = .R, .gen = m.swirl(.{ .arms = 7, .tight = 1.2, .width = 0.3, .hole = 0.3 }) },
    .chime = E{ .name = "艾欧尼亚热诚", .slot = .P, .gen = m.ring(.{ .r = 0.6, .w = 0.03, .breaks = 0.3, .ticks = 4, .tick_len = 0.22, .inner = 0.82 }) },
    .hit = E{ .name = "受击·瓷痕", .slot = .hit, .gen = m.burst(.{ .spikes = 5, .long = 0.9, .short = 0.45, .width = 0.08, .core = 0.22, .jag = 0.3 }) },
    .swing = E{ .name = "翎羽拖尾", .slot = .A, .gen = m.swing(.{ .fibres = 18, .edge = 0.07, .teeth = 0.5, .ragged = 0.2 }) },
};
