//! 魁：陶拳重拳。拳印、连拳冲痕、烈劲、轰劲中轴、夹撞、抱砸落地。
const root = @import("root.zig");
const m = @import("motif.zig");
const E = root.Entry;

pub const id = "sett";
pub const title = "瑟提 · 腕豪";
pub const T = enum { strike, knuckle, combo, combo_rush, fury, blast, blast_axis, blast_side, clamp, clamp_stun, slam, slam_ring, clay, hit, swing };
pub const list = .{
    .strike = E{ .name = "普攻·拳风", .slot = .A, .gen = m.burst(.{ .spikes = 6, .long = 0.8, .short = 0.5, .width = 0.12, .core = 0.42, .ring = 0.6, .jag = 0.6 }) },
    .knuckle = E{ .name = "拳印", .slot = .P, .gen = m.sigil(.{ .rings = .{ 0.85, 0, 0 }, .motif = .fists, .motif_n = 4, .rough = 0.9 }) },
    .combo = E{ .name = "屈人之威·重击", .slot = .Q, .gen = m.burst(.{ .spikes = 8, .long = 0.95, .short = 0.45, .width = 0.1, .core = 0.35, .ring = 0.75, .jag = 0.7, .dots = 10 }) },
    .combo_rush = E{ .name = "屈人之威·冲势", .slot = .Q, .gen = m.streak(.{ .width = 0.45, .head = 0.3, .tail = 1.1, .fibres = 9, .ragged = 0.7, .kink = 0.1 }) },
    .fury = E{ .name = "沙场豪情·豪意", .slot = .P, .grid = 4, .gen = m.flame(.{ .tongues = 2, .height = 0.75, .flicker = 0.7 }) },
    .blast = E{ .name = "蓄意轰拳·轰拳", .slot = .W, .gen = m.streak(.{ .width = 0.55, .head = 0.4, .tail = 0.6, .fibres = 12, .ragged = 0.5 }) },
    .blast_axis = E{ .name = "蓄意轰拳·中轴", .slot = .W, .gen = m.streak(.{ .width = 0.14, .head = 0.1, .tail = 0.3, .fibres = 3, .ragged = 0.05, .split = 1 }) },
    .blast_side = E{ .name = "蓄意轰拳·侧浪", .slot = .W, .gen = m.crescent(.{ .span = 0.9, .thick = 0.35, .lead = 0.4, .fibres = 10, .hollow = 0.3, .trail = 1.0 }) },
    .clamp = E{ .name = "强手裂颅·双钳", .slot = .E, .gen = m.claw(.{ .n = 2, .curve = 0.9, .width = 0.12, .spacing = 0.9 }) },
    .clamp_stun = E{ .name = "强手裂颅·撞晕", .slot = .E, .gen = m.burst(.{ .spikes = 4, .long = 0.98, .short = 0.98, .width = 0.08, .core = 0.3, .ring = 0.5, .jag = 0.2 }) },
    .slam = E{ .name = "叹为观止·落地", .slot = .R, .gen = m.crack(.{ .scale = 3.2, .radial = 8, .web = 0.95, .width = 0.04, .reach = 0.97 }) },
    .slam_ring = E{ .name = "叹为观止·震环", .slot = .R, .gen = m.ring(.{ .r = 0.8, .w = 0.1, .breaks = 0.2, .brush = 0.85, .glow = 0.5, .inner = 0.55 }) },
    .clay = E{ .name = "陶块", .slot = .R, .grid = 2, .variants = true, .gen = m.shard(.{ .sides = 6, .sharp = 0.2, .chip = 1.0, .long = 1.0 }) },
    .hit = E{ .name = "受击·拳痕", .slot = .hit, .gen = m.burst(.{ .spikes = 5, .long = 0.8, .short = 0.5, .width = 0.15, .core = 0.4, .jag = 0.8 }) },
    .swing = E{ .name = "拳风拖尾", .slot = .A, .gen = m.swing(.{ .fibres = 5, .edge = 0.2, .reach = 0.7, .wisp = 0.7 }) },
};
