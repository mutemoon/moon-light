//! Icon ids; drawings live in shaders/icons.glsl.
const data = @import("sim/data.zig");

pub fn ability(s: data.Style) u8 {
    return @intFromEnum(s); // cleave .. sunder = 0 .. 3; 4-11 reserved
}
pub const blink: u8 = 12;
pub fn hero(k: data.HeroKind) u8 {
    return switch (k) {
        .warden => 13,
    };
}
pub fn item(i: data.ItemId) u8 {
    return switch (i) {
        .none => 255,
        .potion => 16,
        .short_blade => 17,
        .novice_wand => 18,
        .leather_vest => 19,
        .ward_cloak => 20,
        .red_crystal, .blue_crystal => 21,
        .wind_dagger => 22,
        .eagle_glove => 23,
        .boots => 24,
        .swift_boots => 32,
        .sunder_blade, .blood_drinker => 25,
        .thunder_blades => 26,
        .war_hammer => 27,
        .star_crown => 28,
        .ember_tome => 29,
        .void_scepter, .echo_staff => 30,
        .thorn_mail => 31,
        .aegis_charm => 33,
        .titan_belt => 34,
    };
}
