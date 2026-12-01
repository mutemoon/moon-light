//! Lightweight visual constants and helpers shared across 3D, VFX, animation and UI without pulling in world scenery.
const math = @import("math.zig");
const style = @import("style.zig");
const data = @import("sim/data.zig");
const terrain = @import("sim/terrain.zig");

pub const ally = style.team[0];
pub const enemy = style.team[1];
pub var side: u8 = 0;
/// Watching a replay with both sides' units shown, whatever the followed team can see.
pub var reveal: bool = false;
pub var flat_ground: bool = false;
pub var thinned: [256]f32 = @splat(0);
const hero_fade_max: f32 = 0.55;

pub fn teamColor(t: u8, viewer: u8) [3]f32 {
    if (t > 1) return style.wild;
    return style.team[t ^ viewer];
}

pub fn color(t: u8) [3]f32 {
    return teamColor(t, side);
}

pub fn turnSign() f32 {
    return if (side == 0) 1 else -1;
}

pub fn gy(p: math.Vec2) f32 {
    return if (flat_ground) 0 else terrain.floor(p);
}

pub fn heroFade(team: u8, viewer: u8, brush: u8) f32 {
    if (team != viewer or brush == 0) return 0;
    return thinned[brush] * hero_fade_max;
}

pub fn slotOffset(i: usize) f32 {
    return @as(f32, @floatFromInt(i)) - @as(f32, @floatFromInt(data.hero_count - 1)) / 2;
}
