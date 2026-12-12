const R = @import("root.zig");

pub const id = "sett";
pub const title = "瑟提 · 腕豪";
pub const T = enum { strike, knuckle, combo, combo_rush, fury, blast, blast_axis, blast_side, clamp, clamp_stun, slam, slam_ring, clay, hit, swing };
pub const list = .{
    .strike = R.Entry{ .name = "普攻·拳风", .slot = .A, .gen = R.g(.{ .burst = .{ .spikes = 6, .long = 0.8, .short = 0.5, .width = 0.12, .core = 0.42, .ring = 0.6, .jag = 0.6 } }) },
    .knuckle = R.Entry{ .name = "拳印", .slot = .P, .gen = R.g(.{ .sigil = .{ .rings = .{ 0.85, 0, 0 }, .motif = .fists, .motif_n = 4, .rough = 0.9 } }) },
    .combo = R.Entry{ .name = "屈人之威·重击", .slot = .Q, .gen = R.g(.{ .burst = .{ .spikes = 8, .long = 0.95, .short = 0.45, .width = 0.1, .core = 0.35, .ring = 0.75, .jag = 0.7, .dots = 10 } }) },
    .combo_rush = R.Entry{ .name = "屈人之威·冲势", .slot = .Q, .gen = R.g(.{ .streak = .{ .width = 0.45, .head = 0.3, .tail = 1.1, .fibres = 9, .ragged = 0.7, .kink = 0.1 } }) },
    .fury = R.Entry{ .name = "沙场豪情·豪意", .slot = .P, .grid = 4, .gen = R.g(.{ .flame = .{ .tongues = 2, .height = 0.75, .flicker = 0.7 } }) },
    .blast = R.Entry{ .name = "蓄意轰拳·轰拳", .slot = .W, .gen = R.g(.{ .streak = .{ .width = 0.55, .head = 0.4, .tail = 0.6, .fibres = 12, .ragged = 0.5 } }) },
    .blast_axis = R.Entry{ .name = "蓄意轰拳·中轴", .slot = .W, .gen = R.g(.{ .streak = .{ .width = 0.14, .head = 0.1, .tail = 0.3, .fibres = 3, .ragged = 0.05, .split = 1 } }) },
    .blast_side = R.Entry{ .name = "蓄意轰拳·侧浪", .slot = .W, .gen = R.g(.{ .crescent = .{ .span = 0.9, .thick = 0.35, .lead = 0.4, .fibres = 10, .hollow = 0.3, .trail = 1.0 } }) },
    .clamp = R.Entry{ .name = "强手裂颅·双钳", .slot = .E, .gen = R.g(.{ .claw = .{ .n = 2, .curve = 0.9, .width = 0.12, .spacing = 0.9 } }) },
    .clamp_stun = R.Entry{ .name = "强手裂颅·撞晕", .slot = .E, .gen = R.g(.{ .burst = .{ .spikes = 4, .long = 0.98, .short = 0.98, .width = 0.08, .core = 0.3, .ring = 0.5, .jag = 0.2 } }) },
    .slam = R.Entry{ .name = "叹为观止·落地", .slot = .R, .gen = R.g(.{ .crack = .{ .scale = 3.2, .radial = 8, .web = 0.95, .width = 0.04, .reach = 0.97 } }) },
    .slam_ring = R.Entry{ .name = "叹为观止·震环", .slot = .R, .gen = R.g(.{ .ring = .{ .r = 0.8, .w = 0.1, .breaks = 0.2, .brush = 0.85, .glow = 0.5, .inner = 0.55 } }) },
    .clay = R.Entry{ .name = "碎块", .slot = .R, .grid = 2, .variants = true, .gen = R.g(.{ .shard = .{ .sides = 6, .sharp = 0.2, .chip = 1.0, .long = 1.0 } }) },
    .hit = R.Entry{ .name = "受击·拳痕", .slot = .hit, .gen = R.g(.{ .burst = .{ .spikes = 5, .long = 0.8, .short = 0.5, .width = 0.15, .core = 0.4, .jag = 0.8 } }) },
    .swing = R.Entry{ .name = "拳风拖尾", .slot = .A, .gen = R.g(.{ .swing = .{ .fibres = 5, .edge = 0.2, .reach = 0.7, .wisp = 0.7 } }) },
};
