const root = @import("root.zig");
const m = @import("motif.zig");
const E = root.Entry;

pub const id = "fiora";
pub const title = "菲奥娜 · 无双剑姬";
pub const T = enum { strike, thrust, thrust_tip, q_beam, flaw, flaw_break, parry, parry_flash, flurry, flurry_star, verdict, verdict_ring, mend_zone, mend_wisp, hit, parry_dome, swing };
pub const list = .{
    .strike = E{ .name = "普攻·针影", .slot = .A, .gen = m.streak(.{ .width = 0.1, .head = 0.04, .tail = 3.0, .fibres = 3, .ragged = 0.05 }) },
    .thrust = E{ .name = "破空斩·突刺", .slot = .Q, .gen = m.streak(.{ .width = 0.16, .head = 0.05, .tail = 2.2, .fibres = 10, .ragged = 0.2, .split = 0.6 }) },
    .thrust_tip = E{ .name = "破空斩·锋尖", .slot = .Q, .gen = m.burst(.{ .spikes = 4, .long = 0.98, .short = 0.22, .width = 0.03, .core = 0.12, .jag = 0 }) },
    .q_beam = E{ .name = "破空斩·光束", .slot = .Q, .gen = m.streak(.{ .width = 0.42, .head = 0.10, .tail = 0.10, .fibres = 12, .ragged = 0.08, .split = 0.0 }) },
    .flaw = E{ .name = "决斗之舞·破绽", .slot = .P, .gen = m.sigil(.{ .rings = .{ 0.62, 0.36, 0 }, .spokes = 4, .motif = .needles, .motif_n = 4, .rough = 0.1 }) },
    .flaw_break = E{ .name = "决斗之舞·破碎", .slot = .P, .gen = m.burst(.{ .spikes = 8, .long = 0.95, .short = 0.5, .width = 0.06, .core = 0.22, .ring = 0.55, .jag = 0.2, .dots = 12 }) },
    .parry = E{ .name = "劳伦特心眼刀·格挡环", .slot = .W, .gen = m.ring(.{ .r = 0.7, .w = 0.035, .breaks = 0.12, .ticks = 24, .tick_len = 0.18, .inner = 0.5, .brush = 0.3 }) },
    .parry_flash = E{ .name = "劳伦特心眼刀·反刺", .slot = .W, .gen = m.burst(.{ .spikes = 12, .long = 0.98, .short = 0.6, .width = 0.035, .core = 0.18, .jag = 0.05 }) },
    .flurry = E{ .name = "夺命连刺·刺影", .slot = .E, .gen = m.claw(.{ .n = 4, .curve = 0.05, .width = 0.045, .spacing = 0.24 }) },
    .flurry_star = E{ .name = "夺命连刺·暴芒", .slot = .E, .gen = m.burst(.{ .spikes = 5, .long = 0.95, .short = 0.5, .width = 0.05, .core = 0.25, .jag = 0.1 }) },
    .verdict = E{ .name = "无双挑战·鉴阵", .slot = .R, .gen = m.sigil(.{ .rings = .{ 0.95, 0.84, 0.3 }, .spokes = 4, .motif = .moon_phases, .motif_n = 4, .rough = 0.2 }) },
    .verdict_ring = E{ .name = "无双挑战·锁环", .slot = .R, .gen = m.ring(.{ .r = 0.86, .w = 0.06, .breaks = 0.45, .ticks = 4, .tick_len = 0.3 }) },
    .mend_zone = E{ .name = "无双挑战·回血阵", .slot = .R, .gen = m.sigil(.{ .rings = .{ 0.93, 0.6, 0.25 }, .spokes = 0, .motif = .feathers, .motif_n = 8 }) },
    .mend_wisp = E{ .name = "回血絮", .slot = .R, .grid = 4, .gen = m.smoke(.{ .grow = 0.3, .warp = 0.9, .lumps = 5, .thin = 1.0, .rise = 0.6 }) },
    .hit = E{ .name = "受击·针孔", .slot = .hit, .gen = m.burst(.{ .spikes = 3, .long = 0.98, .short = 0.7, .width = 0.035, .core = 0.12, .jag = 0 }) },
    .parry_dome = E{ .name = "劳伦特心眼刀·格挡穹", .slot = .W, .tile_u = true, .gen = m.veil(.{ .streaks = 16, .base = 0.3, .film = 0.05 }) },
    .swing = E{ .name = "金线拖尾", .slot = .A, .gen = m.swing(.{ .fibres = 22, .edge = 0.05, .reach = 0.65, .ragged = 0.1 }) },
};
