//! Lightweight visual constants and helpers shared between the 3D view and standalone UI.
const style = @import("style.zig");
const data = @import("sim/data.zig");

pub const ally = style.team[0];
pub const enemy = style.team[1];
pub var side: u8 = 0;
pub var thinned: [256]f32 = @splat(0);
const hero_fade_max: f32 = 0.55;

pub fn teamColor(t: u8, viewer: u8) [3]f32 {
    if (t > 1) return style.wild;
    return style.team[t ^ viewer];
}

pub fn heroFade(team: u8, viewer: u8, brush: u8) f32 {
    if (team != viewer or brush == 0) return 0;
    return thinned[brush] * hero_fade_max;
}

pub fn slotOffset(i: usize) f32 {
    return @as(f32, @floatFromInt(i)) - @as(f32, @floatFromInt(data.hero_count - 1)) / 2;
}
