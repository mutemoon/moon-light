//! 炽：焚炎重刃。火舌序列、余烬、炽链、焚地纹、恐惧焰环、焦裂。
const root = @import("root.zig");
const m = @import("motif.zig");
const E = root.Entry;

pub const id = "pyre";
pub const title = "炽 · 焚炎君";
pub const T = enum { strike, flame, flame_lean, ember, heat, cleave, cleave_sweet, chain, chain_glow, bind, dash, scorch, pyre_ring, pyre_sigil, hit, swing };
pub const list = .{
    .strike = E{ .name = "普攻·焦刃", .slot = .A, .gen = m.crescent(.{ .span = 0.95, .thick = 0.3, .lead = 0.7, .teeth = 0.3, .fibres = 12, .hollow = 0.3, .trail = 0.8 }) },
    .flame = E{ .name = "火舌序列", .slot = .P, .grid = 4, .gen = m.flame(.{ .tongues = 2.5, .height = 1.0 }) },
    .flame_lean = E{ .name = "斜焰序列", .slot = .R, .grid = 4, .gen = m.flame(.{ .tongues = 3.5, .lean = 0.7, .height = 0.9, .flicker = 1.4 }) },
    .ember = E{ .name = "余烬", .slot = .P, .grid = 2, .variants = true, .gen = m.ember(.{ .count = 6, .tail = 0.7 }) },
    .heat = E{ .name = "热烟序列", .slot = .R, .grid = 4, .gen = m.smoke(.{ .grow = 0.6, .warp = 0.9, .lumps = 2.5, .thin = 0.6, .rise = 0.45 }) },
    .cleave = E{ .name = "裂斩·巨刃", .slot = .Q, .gen = m.crescent(.{ .span = 1.2, .thick = 0.4, .lead = 0.6, .teeth = 0.5, .fibres = 10, .hollow = 0.25, .trail = 1.0 }) },
    .cleave_sweet = E{ .name = "裂斩·甜区", .slot = .Q, .gen = m.ring(.{ .r = 0.82, .w = 0.09, .breaks = 0.25, .ticks = 0, .glow = 0.8, .brush = 0.8 }) },
    .chain = E{ .name = "缚链·链节", .slot = .W, .tile_u = true, .gen = m.cord(.{ .links = 8 }) },
    .chain_glow = E{ .name = "缚链·炽光", .slot = .W, .tile_u = true, .gen = m.cord(.{ .strands = 2, .twist = 4, .width = 0.14 }) },
    .bind = E{ .name = "缚链·束缚圈", .slot = .W, .gen = m.sigil(.{ .rings = .{ 0.93, 0.8, 0.3 }, .spokes = 0, .motif = .flames, .motif_n = 7 }) },
    .dash = E{ .name = "掠步·焰痕", .slot = .E, .gen = m.streak(.{ .width = 0.4, .head = 0.25, .tail = 1.0, .fibres = 8, .ragged = 0.9, .kink = 0.2 }) },
    .scorch = E{ .name = "焦裂", .slot = .Q, .gen = m.crack(.{ .scale = 4, .radial = 6, .web = 0.5, .width = 0.03, .reach = 0.9 }) },
    .pyre_ring = E{ .name = "焚躯·焰环", .slot = .R, .gen = m.ring(.{ .r = 0.74, .w = 0.12, .breaks = 0.15, .brush = 0.9, .glow = 0.6 }) },
    .pyre_sigil = E{ .name = "焚躯·焚地纹", .slot = .R, .gen = m.sigil(.{ .rings = .{ 0.95, 0.66, 0.42 }, .spokes = 9, .motif = .flames, .motif_n = 9, .rough = 0.9 }) },
    .hit = E{ .name = "受击·灼痕", .slot = .hit, .gen = m.burst(.{ .spikes = 6, .long = 0.85, .short = 0.45, .width = 0.11, .core = 0.34, .jag = 0.9, .dots = 8 }) },
    .swing = E{ .name = "焦刃拖尾", .slot = .A, .gen = m.swing(.{ .fibres = 10, .edge = 0.12, .chips = 0.7, .wisp = 0.8 }) },
};
