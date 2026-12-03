//! 磐：金缮玄盾。开片裂刃、金缝、盾片、窑砖、归体旋流。
const root = @import("root.zig");
const m = @import("motif.zig");
const E = root.Entry;

pub const id = "warden";
pub const title = "磐 · 镇岳卫";
pub const T = enum { strike, cleave, cleave_wake, vent, seam, chip, tile, mend, mend_ring, charge_dust, charge_trail, stun, sunder, sunder_web, reform, hit, glaze_shell, kiln_web, swing };
pub const list = .{
    .strike = E{ .name = "普攻·锤影", .slot = .A, .gen = m.crescent(.{ .span = 0.8, .thick = 0.42, .lead = 0.7, .teeth = 0.4, .fibres = 9, .hollow = 0.2 }) },
    .cleave = E{ .name = "开片·重刃", .slot = .Q, .gen = m.crescent(.{ .span = 1.25, .thick = 0.36, .lead = 0.66, .teeth = 0.7, .fibres = 16, .hollow = 0.45, .trail = 0.7 }) },
    .cleave_wake = E{ .name = "开片·余波", .slot = .Q, .gen = m.crescent(.{ .span = 1.35, .radius = 0.9, .thick = 0.18, .lead = 0.5, .fibres = 24, .hollow = 0, .trail = 0.9 }) },
    .vent = E{ .name = "开片·泄裂", .slot = .Q, .gen = m.streak(.{ .width = 0.38, .head = 0.35, .tail = 0.9, .fibres = 12, .ragged = 0.6, .kink = 0.3 }) },
    .seam = E{ .name = "金缮·金缝", .slot = .P, .gen = m.crack(.{ .scale = 4.5, .radial = 7, .web = 0.85, .width = 0.02, .reach = 0.92 }) },
    .chip = E{ .name = "盾片", .slot = .P, .grid = 2, .variants = true, .gen = m.shard(.{ .sides = 6, .sharp = 0.3, .chip = 0.5 }) },
    .tile = E{ .name = "窑砖", .slot = .E, .grid = 2, .variants = true, .gen = m.shard(.{ .sides = 4, .sharp = 0.1, .chip = 0.8, .long = 1.3 }) },
    .mend = E{ .name = "弥合·缝阵", .slot = .W, .gen = m.sigil(.{ .rings = .{ 0.92, 0.74, 0.38 }, .spokes = 7, .motif = .seams }) },
    .mend_ring = E{ .name = "弥合·收环", .slot = .W, .gen = m.ring(.{ .r = 0.78, .w = 0.07, .breaks = 0.42, .ticks = 13, .tick_len = 0.16, .brush = 0.7 }) },
    .charge_dust = E{ .name = "倾窑·窑尘", .slot = .E, .grid = 2, .variants = true, .gen = m.dust(.{ .clumps = 4, .grain = 0.8 }) },
    .charge_trail = E{ .name = "倾窑·冲痕", .slot = .E, .gen = m.streak(.{ .width = 0.42, .head = 0.18, .tail = 1.3, .fibres = 14, .ragged = 0.5 }) },
    .stun = E{ .name = "倾窑·震星", .slot = .E, .gen = m.burst(.{ .spikes = 9, .long = 0.9, .short = 0.42, .width = 0.08, .core = 0.25, .ring = 0.62, .jag = 0.5 }) },
    .sunder = E{ .name = "碎身·崩散", .slot = .R, .gen = m.burst(.{ .spikes = 11, .long = 0.98, .short = 0.55, .width = 0.1, .core = 0.38, .ring = 0.8, .jag = 0.8, .dots = 22 }) },
    .sunder_web = E{ .name = "碎身·裂网", .slot = .R, .gen = m.crack(.{ .scale = 3.5, .radial = 9, .web = 1.0, .width = 0.026, .reach = 0.98 }) },
    .reform = E{ .name = "碎身·归体旋", .slot = .R, .gen = m.swirl(.{ .arms = 5, .tight = 1.6, .width = 0.35, .hole = 0.12 }) },
    .hit = E{ .name = "受击·锤痕", .slot = .hit, .gen = m.burst(.{ .spikes = 5, .long = 0.95, .short = 0.4, .width = 0.12, .core = 0.3, .jag = 0.6 }) },
    .glaze_shell = E{ .name = "碎身·金缮壳", .slot = .R, .tile_u = true, .gen = m.veil(.{ .cells = 7, .crack_w = 0.03, .streaks = 6, .base = 0.32, .film = 0.035 }) },
    .kiln_web = E{ .name = "窑裂流纹（遮罩）", .slot = .R, .tile = true, .gen = m.pan(.{ .kind = .web, .nx = 5, .ny = 5, .width = 0.05 }) },
    .swing = E{ .name = "锤风拖尾", .slot = .A, .gen = m.swing(.{ .fibres = 7, .edge = 0.14, .teeth = 0.3, .chips = 0.5 }) },
};
