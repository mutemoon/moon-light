const root = @import("root.zig");
const m = @import("motif.zig");
const E = root.Entry;

pub const id = "riven";
pub const title = "锐雯 · 放逐之刃";
pub const T = enum { strike, broken, snow, dash, dash_third, slam_cracks, quake, quake_wave, glaze, glaze_sheen, reforge, reforge_edge, moon_cut, moon_field, focus, hit, swing };
pub const list = .{
    .strike = E{ .name = "普攻·残锋", .slot = .A, .gen = m.crescent(.{ .span = 0.9, .thick = 0.22, .lead = 0.75, .teeth = 0.9, .fibres = 18, .hollow = 0.3 }) },
    .broken = E{ .name = "断刃片", .slot = .P, .grid = 2, .variants = true, .gen = m.shard(.{ .sides = 3, .sharp = 1.0, .chip = 0.4, .long = 1.6 }) },
    .snow = E{ .name = "残雪", .slot = .P, .grid = 2, .variants = true, .gen = m.sigil(.{ .rings = .{ 0, 0, 0 }, .motif = .snow }) },
    .dash = E{ .name = "折翼之舞·突斩", .slot = .Q, .gen = m.streak(.{ .width = 0.26, .head = 0.15, .tail = 1.5, .fibres = 16, .ragged = 0.4, .split = 0.5 }) },
    .dash_third = E{ .name = "折翼之舞·三段", .slot = .Q, .gen = m.crescent(.{ .span = 1.4, .thick = 0.3, .lead = 0.55, .teeth = 0.6, .fibres = 20, .hollow = 0.4, .trail = 0.9 }) },
    .slam_cracks = E{ .name = "折翼三段·裂地纹", .slot = .Q, .gen = m.crack(.{ .scale = 4.2, .radial = 7, .web = 0.20, .width = 0.028, .reach = 0.94 }) },
    .quake = E{ .name = "震魂怒吼·声环", .slot = .W, .gen = m.ring(.{ .r = 0.84, .w = 0.05, .breaks = 0.22, .ticks = 17, .tick_len = 0.08, .inner = 0.62, .brush = 0.4 }) },
    .quake_wave = E{ .name = "震魂怒吼·震纹", .slot = .W, .gen = m.sigil(.{ .rings = .{ 0.94, 0.76, 0.55 }, .spokes = 11, .motif = .needles, .motif_n = 8 }) },
    .glaze = E{ .name = "勇往直前·护盾壳", .slot = .E, .gen = m.crack(.{ .scale = 7, .radial = 0, .web = 0.9, .width = 0.012, .reach = 0.85 }) },
    .glaze_sheen = E{ .name = "勇往直前·盾光", .slot = .E, .gen = m.glow(.{ .power = 1.2, .breakup = 0.6, .wisps = 3, .squash = 2.2 }) },
    .reforge = E{ .name = "放逐之锋·铸光", .slot = .R, .gen = m.streak(.{ .width = 0.2, .head = 0.06, .tail = 0.6, .fibres = 6, .ragged = 0.05 }) },
    .reforge_edge = E{ .name = "放逐之锋·长锋", .slot = .R, .gen = m.crescent(.{ .span = 1.1, .radius = 0.92, .thick = 0.2, .lead = 0.8, .fibres = 30, .hollow = 0.6, .trail = 0.5 }) },
    .moon_cut = E{ .name = "疾风斩·月刃", .slot = .R, .gen = m.crescent(.{ .span = 0.32, .radius = 0.9, .thick = 0.24, .lead = 0.5, .teeth = 0.2, .fibres = 12, .hollow = 0.4, .curl = 0.0, .trail = 0.55 }) },
    .moon_field = E{ .name = "疾风斩·月痕", .slot = .R, .gen = m.sigil(.{ .rings = .{ 0.95, 0.5, 0 }, .motif = .moon_phases, .motif_n = 5 }) },
    .focus = E{ .name = "符文之刃", .slot = .P, .gen = m.burst(.{ .spikes = 3, .long = 0.9, .short = 0.7, .width = 0.06, .core = 0.2, .ring = 0.45 }) },
    .hit = E{ .name = "受击·断痕", .slot = .hit, .gen = m.burst(.{ .spikes = 4, .long = 0.98, .short = 0.38, .width = 0.07, .core = 0.18, .jag = 0.4 }) },
    .swing = E{ .name = "残锋拖尾", .slot = .A, .gen = m.swing(.{ .fibres = 16, .edge = 0.08, .teeth = 0.9, .chips = 0.4 }) },
};
