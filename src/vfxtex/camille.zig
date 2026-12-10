//! 弦：银丝剪锋。丝线、剪口、弧扫、悬索、月牢禁区。
const root = @import("root.zig");
const m = @import("motif.zig");
const E = root.Entry;

pub const id = "camille";
pub const title = "卡蜜尔 · 青钢影";
pub const T = enum { strike, silk, snip, snip_true, sweep, sweep_outer, rope, rope_hook, bounce, cell, cell_wall, cell_threads, ward, hit, swing };
pub const list = .{
    .strike = E{ .name = "普攻·剪影", .slot = .A, .gen = m.crescent(.{ .span = 0.7, .thick = 0.14, .lead = 0.8, .fibres = 28, .hollow = 0.2 }) },
    .silk = E{ .name = "银丝", .slot = .P, .tile_u = true, .gen = m.cord(.{ .strands = 3, .twist = 1.5, .width = 0.035 }) },
    .snip = E{ .name = "精准礼仪·剪口", .slot = .Q, .gen = m.claw(.{ .n = 2, .curve = -0.5, .width = 0.06, .spacing = 0.15 }) },
    .snip_true = E{ .name = "精准礼仪·真伤缝", .slot = .Q, .gen = m.streak(.{ .width = 0.24, .head = 0.45, .tail = 0.45, .fibres = 4, .ragged = 0.1, .split = 1 }) },
    .sweep = E{ .name = "战术横扫·扇刃", .slot = .W, .gen = m.crescent(.{ .span = 1.4, .radius = 0.92, .thick = 0.22, .lead = 0.5, .fibres = 34, .hollow = 0.5, .trail = 0.8 }) },
    .sweep_outer = E{ .name = "战术横扫·外圈", .slot = .W, .gen = m.ring(.{ .r = 0.86, .w = 0.04, .breaks = 0.55, .ticks = 21, .tick_len = 0.06 }) },
    .rope = E{ .name = "钩索·索", .slot = .E, .tile_u = true, .gen = m.cord(.{ .strands = 4, .twist = 5, .width = 0.07 }) },
    .rope_hook = E{ .name = "钩索·钩爪", .slot = .E, .gen = m.burst(.{ .spikes = 3, .long = 0.85, .short = 0.75, .width = 0.09, .core = 0.22, .jag = 0.05 }) },
    .bounce = E{ .name = "钩索·蹬壁", .slot = .E, .gen = m.dust(.{ .clumps = 6, .grain = 0.4 }) },
    .cell = E{ .name = "海克斯最后通牒·禁区", .slot = .R, .gen = m.sigil(.{ .rings = .{ 0.96, 0.88, 0.2 }, .spokes = 0, .motif = .threads, .motif_n = 6, .rough = 0.2 }) },
    .cell_wall = E{ .name = "海克斯最后通牒·壁", .slot = .R, .tile_u = true, .gen = m.cord(.{ .strands = 6, .twist = 2.5, .width = 0.22 }) },
    .cell_threads = E{ .name = "海克斯最后通牒·结界网", .slot = .R, .gen = m.crack(.{ .scale = 3, .radial = 8, .web = 0.4, .width = 0.008, .reach = 0.98 }) },
    .ward = E{ .name = "适应性防御·盾光", .slot = .P, .gen = m.glow(.{ .power = 1.0, .breakup = 0.5, .wisps = 9, .squash = 1.0 }) },
    .hit = E{ .name = "受击·丝痕", .slot = .hit, .gen = m.claw(.{ .n = 3, .curve = 0.2, .width = 0.035, .spacing = 0.2 }) },
    .swing = E{ .name = "丝线拖尾", .slot = .A, .gen = m.swing(.{ .fibres = 26, .edge = 0.05, .hollow = 0.5, .ragged = 0.15 }) },
};
