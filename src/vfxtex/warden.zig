//! 磐 · 镇岳卫：玄铁重锤、六面菱形阵盾、琥珀地脉震波与镇岳合围环阵。
const root = @import("root.zig");
const m = @import("motif.zig");
const E = root.Entry;

pub const id = "warden";
pub const title = "磐 · 镇岳卫";
pub const T = enum { strike, cleave, cleave_wake, vent, seam, chip, tile, mend, mend_ring, charge_dust, charge_trail, stun, sunder, sunder_web, reform, hit, glaze_shell, kiln_web, swing };
pub const list = .{
    .strike = E{ .name = "普攻·锤影", .slot = .A, .gen = m.crescent(.{ .span = 0.82, .thick = 0.40, .lead = 0.72, .teeth = 0.14, .fibres = 11, .hollow = 0.25 }) },
    .cleave = E{ .name = "裂岳·重弧", .slot = .Q, .gen = m.crescent(.{ .span = 1.25, .thick = 0.36, .lead = 0.68, .teeth = 0.18, .fibres = 16, .hollow = 0.42, .trail = 0.72 }) },
    .cleave_wake = E{ .name = "裂岳·余波", .slot = .Q, .gen = m.crescent(.{ .span = 1.35, .radius = 0.9, .thick = 0.18, .lead = 0.52, .fibres = 22, .hollow = 0, .trail = 0.9 }) },
    .vent = E{ .name = "裂岳·地脉波", .slot = .Q, .gen = m.streak(.{ .width = 0.34, .head = 0.32, .tail = 0.92, .fibres = 12, .ragged = 0.32, .kink = 0.18 }) },
    .seam = E{ .name = "负岳·地脉纹", .slot = .P, .gen = m.crack(.{ .scale = 3.8, .radial = 6, .web = 0.18, .width = 0.022, .reach = 0.92 }) },
    .chip = E{ .name = "菱盾·晶芒", .slot = .P, .grid = 2, .variants = true, .gen = m.shard(.{ .sides = 4, .sharp = 0.85, .facets = 4, .chip = 0.08, .long = 1.15 }) },
    .tile = E{ .name = "玄岩·碎石", .slot = .E, .grid = 2, .variants = true, .gen = m.shard(.{ .sides = 5, .sharp = 0.48, .facets = 3, .chip = 0.18, .long = 1.22 }) },
    .mend = E{ .name = "磐壁·阵印", .slot = .W, .gen = m.sigil(.{ .rings = .{ 0.92, 0.72, 0.34 }, .spokes = 6, .motif = .diamonds, .motif_n = 6, .rough = 0.18 }) },
    .mend_ring = E{ .name = "磐壁·盾环", .slot = .W, .gen = m.ring(.{ .r = 0.80, .w = 0.058, .breaks = 0.24, .ticks = 12, .tick_len = 0.15, .brush = 0.35 }) },
    .charge_dust = E{ .name = "破关·尘岚", .slot = .E, .grid = 2, .variants = true, .gen = m.dust(.{ .clumps = 4, .grain = 0.65 }) },
    .charge_trail = E{ .name = "破关·冲痕", .slot = .E, .gen = m.streak(.{ .width = 0.40, .head = 0.18, .tail = 1.3, .fibres = 14, .ragged = 0.35 }) },
    .stun = E{ .name = "破关·震印", .slot = .E, .gen = m.burst(.{ .spikes = 8, .long = 0.92, .short = 0.44, .width = 0.08, .core = 0.28, .ring = 0.64, .jag = 0.25 }) },
    .sunder = E{ .name = "镇岳阵·展阵", .slot = .R, .gen = m.burst(.{ .spikes = 6, .long = 0.98, .short = 0.48, .width = 0.10, .core = 0.36, .ring = 0.82, .jag = 0.25, .dots = 18 }) },
    .sunder_web = E{ .name = "镇岳阵·地脉阵", .slot = .R, .gen = m.sigil(.{ .rings = .{ 0.94, 0.66, 0.28 }, .spokes = 6, .motif = .diamonds, .motif_n = 6, .rough = 0.26 }) },
    .reform = E{ .name = "镇岳阵·合围旋", .slot = .R, .gen = m.swirl(.{ .arms = 6, .tight = 1.8, .width = 0.28, .hole = 0.15 }) },
    .hit = E{ .name = "受击·锤印", .slot = .hit, .gen = m.burst(.{ .spikes = 4, .long = 0.95, .short = 0.36, .width = 0.13, .core = 0.32, .jag = 0.2 }) },
    .glaze_shell = E{ .name = "镇岳阵·护幕", .slot = .R, .tile_u = true, .gen = m.veil(.{ .cells = 0, .streaks = 12, .base = 0.42, .film = 0.08 }) },
    .kiln_web = E{ .name = "地脉流光（遮罩）", .slot = .R, .tile = true, .gen = m.pan(.{ .kind = .licks, .nx = 6, .ny = 4, .sharp = 2.0 }) },
    .swing = E{ .name = "锤风拖尾", .slot = .A, .gen = m.swing(.{ .fibres = 9, .edge = 0.16, .teeth = 0.12, .chips = 0.15 }) },
};
