//! Quality and TBDR performance profile for desktop vs iOS.
const std = @import("std");
const c = @import("c");
const platform = @import("../platform.zig");

pub const max_bloom_levels = 5;

pub const Profile = struct {
    samples: u32,
    shadow_size: u32,
    bloom_levels: usize,
    render_scale: f32,
    max_short_side: u32,
    cull_back: bool,
    transient_msaa_depth: bool,

    pub const desktop: Profile = .{
        .samples = c.VK_SAMPLE_COUNT_4_BIT,
        .shadow_size = 2048,
        .bloom_levels = max_bloom_levels,
        .render_scale = 1.0,
        .max_short_side = 4096,
        .cull_back = false,
        .transient_msaa_depth = false,
    };

    /// 60fps mobile smooth preset: cuts MSAA/shadow/bloom/fillrate for Apple TBDR GPUs while UI stays native-res.
    pub const mobile_smooth: Profile = .{
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
        .shadow_size = 1024,
        .bloom_levels = 3,
        .render_scale = 0.72,
        .max_short_side = 900,
        .cull_back = true,
        .transient_msaa_depth = true,
    };

    pub fn default() Profile {
        return if (platform.is_ios) mobile_smooth else desktop;
    }

    pub fn forThermal(base: Profile, thermal: u8) Profile {
        if (!platform.is_ios) return base;
        var p = base;
        p.render_scale = switch (thermal) {
            0, 1 => base.render_scale,
            2 => @min(base.render_scale, 0.60),
            else => @min(base.render_scale, 0.50),
        };
        return p;
    }

    pub fn sceneExtent(p: Profile, swap: c.VkExtent2D) c.VkExtent2D {
        if (p.render_scale >= 0.999 and @min(swap.width, swap.height) <= p.max_short_side) return swap;
        const short: f32 = @floatFromInt(@min(swap.width, swap.height));
        const cap = @as(f32, @floatFromInt(p.max_short_side)) / @max(short, 1.0);
        const s = @min(p.render_scale, cap);
        return .{
            .width = @max(64, @as(u32, @intFromFloat(@round(@as(f32, @floatFromInt(swap.width)) * s)))),
            .height = @max(64, @as(u32, @intFromFloat(@round(@as(f32, @floatFromInt(swap.height)) * s)))),
        };
    }
};
