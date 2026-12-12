const R = @import("root.zig");

pub const id = "shared";
pub const title = "通用";
pub const T = enum { glow, wisp, spark, fleck, star, ring, mist, dust, ember, slit, moonring, crackle, trail, sherd, veil, blade, pan_licks, pan_cloud, pan_grain };
pub const list = .{
    .glow = R.Entry{ .name = "柔光", .slot = .shared, .gen = R.g(.{ .glow = .{ .power = 2.4, .breakup = 0.25 } }) },
    .wisp = R.Entry{ .name = "碎光絮", .slot = .shared, .gen = R.g(.{ .glow = .{ .power = 1.6, .breakup = 0.9, .wisps = 7 } }) },
    .spark = R.Entry{ .name = "火星长痕", .slot = .shared, .gen = R.g(.{ .streak = .{ .width = 0.16, .head = 0.12, .tail = 2.4, .fibres = 5, .ragged = 0.2 } }) },
    .fleck = R.Entry{ .name = "碎芒", .slot = .shared, .gen = R.g(.{ .streak = .{ .width = 0.30, .head = 0.3, .tail = 1.1, .fibres = 7, .kink = 0.25 } }) },
    .star = R.Entry{ .name = "星芒", .slot = .shared, .gen = R.g(.{ .burst = .{ .spikes = 4, .long = 0.98, .short = 0.62, .width = 0.07, .core = 0.28, .jag = 0.1 } }) },
    .ring = R.Entry{ .name = "笔触环", .slot = .shared, .gen = R.g(.{ .ring = .{ .r = 0.8, .w = 0.05, .breaks = 0.3 } }) },
    .mist = R.Entry{ .name = "冷雾序列", .slot = .shared, .grid = 4, .gen = R.g(.{ .smoke = .{ .grow = 0.45, .warp = 0.7, .thin = 0.8 } }) },
    .dust = R.Entry{ .name = "尘团", .slot = .shared, .grid = 2, .variants = true, .gen = R.g(.{ .dust = .{ .clumps = 5, .grain = 0.6 } }) },
    .ember = R.Entry{ .name = "余烬团", .slot = .shared, .grid = 2, .variants = true, .gen = R.g(.{ .ember = .{ .count = 4, .tail = 0.4 } }) },
    .slit = R.Entry{ .name = "墨缝月边", .slot = .shared, .gen = R.g(.{ .streak = .{ .width = 0.22, .head = 0.5, .tail = 0.5, .fibres = 3, .ragged = 0.15, .split = 1 } }) },
    .moonring = R.Entry{ .name = "收拢月环", .slot = .shared, .gen = R.g(.{ .ring = .{ .r = 0.72, .w = 0.045, .breaks = 0.2, .ticks = 9, .tick_len = 0.1, .inner = 0.5 } }) },
    .crackle = R.Entry{ .name = "几何切纹", .slot = .shared, .gen = R.g(.{ .crack = .{ .scale = 6, .radial = 5, .web = 0.7, .width = 0.018 } }) },
    .trail = R.Entry{ .name = "拖尾流纹", .slot = .shared, .tile_u = true, .gen = R.g(.{ .cord = .{ .strands = 4, .twist = 3, .width = 0.12 } }) },
    .sherd = R.Entry{ .name = "碎片", .slot = .shared, .grid = 2, .variants = true, .gen = R.g(.{ .shard = .{ .sides = 5, .sharp = 0.6 } }) },
    .veil = R.Entry{ .name = "光壳", .slot = .shared, .tile_u = true, .gen = R.g(.{ .veil = .{ .streaks = 10, .base = 0.5 } }) },
    .pan_licks = R.Entry{ .name = "流焰纹（遮罩）", .slot = .shared, .tile = true, .gen = R.g(.{ .pan = .{ .kind = .licks, .nx = 10, .ny = 3 } }) },
    .pan_cloud = R.Entry{ .name = "云絮纹（遮罩）", .slot = .shared, .tile = true, .gen = R.g(.{ .pan = .{ .kind = .cloud, .nx = 4, .sharp = 2 } }) },
    .pan_grain = R.Entry{ .name = "碎星纹（遮罩）", .slot = .shared, .tile = true, .gen = R.g(.{ .pan = .{ .kind = .grain, .nx = 9, .width = 0.14 } }) },
    .blade = R.Entry{ .name = "立体刃光", .slot = .shared, .gen = R.g(.{ .streak = .{ .width = 0.6, .head = 0.12, .tail = 1.9, .fibres = 14, .ragged = 0.3 } }) },
};
