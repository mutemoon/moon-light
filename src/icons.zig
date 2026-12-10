//! Icon ids; drawings live in shaders/icons.glsl.
const data = @import("sim/data.zig");

pub fn ability(s: data.Style) u8 {
    return switch (s) {
        .cleave, .mend, .charge, .sunder, .whet, .whirl, .vault, .grove, .aatrox_q, .aatrox_w, .aatrox_e, .aatrox_r => @intFromEnum(s),
        .riven_q, .fiora_q, .camille_q, .darius_q, .arc_slash, .dash_strike, .bolt_phys => 8,
        .riven_w, .darius_e, .mordekaiser_e, .sett_e, .zone_magic, .zone_phys, .wall_field => 9,
        .riven_e, .irelia_q, .camille_e, .bolt_magic, .summon_cast => 10,
        .riven_r, .fiora_w, .irelia_w => 1,
        .fiora_e, .volibear_w, .sett_q, .buff_haste, .buff_shield => 4,
        .fiora_r, .irelia_r, .camille_r, .mordekaiser_r, .ult_burst => 3,
        .irelia_e, .camille_w, .darius_w, .mordekaiser_q, .volibear_e, .sett_w => 0,
        .mordekaiser_w => 1,
        .volibear_q => 2,
        .volibear_r, .sett_r, .darius_r, .ult_control => 11,
    };
}
pub const blink: u8 = 12;
// Hero stat rows in the bottom panel (hud.zig); drawn in icons.glsl 35-42.
pub const stat_attack: u8 = 35;
pub const stat_power: u8 = 36;
pub const stat_armor: u8 = 37;
pub const stat_resist: u8 = 38;
pub const stat_aspeed: u8 = 39;
pub const stat_crit: u8 = 40;
pub const stat_speed: u8 = 41;
pub const stat_haste: u8 = 42;
pub const hud_gold: u8 = 43;
pub const hud_cs: u8 = 44;
pub const hud_shop: u8 = 45;
pub const hud_tower: u8 = 46;
pub fn hero(k: data.HeroKind) u8 {
    return switch (@intFromEnum(data.visualBase(k))) {
        0 => 13,
        1 => 14,
        2 => 15,
        3 => 47,
        4 => 48,
        5 => 49,
        6 => 50,
        7 => 51,
        8 => 52,
        9 => 53,
        10 => 54,
        else => 13,
    };
}
pub fn item(i: data.ItemId) u8 {
    return switch (i) {
        .none => 255,
        .potion => 16,
        .dorans_blade, .long_sword, .pickaxe, .vamp_scepter, .dirk => 17,
        .dorans_ring, .amp_tome, .blasting_wand, .needless_rod, .fiendish_codex => 18,
        .dorans_shield, .cloth_armor, .bramble_vest, .sunfire_aegis, .jaksho, .overlords_bloodmail, .deaths_dance => 19,
        .null_mantle, .spirit_visage, .unending_despair => 20,
        .ruby_crystal, .sapphire_crystal, .glowing_mote, .heartsteel => 21,
        .dagger, .hearthbound, .botrk, .sheen => 22,
        .crit_cloak, .steraks_gage => 23,
        .boots, .steelcaps, .merc_treads => 24,
        .ionian_boots, .berserkers, .sorc_shoes => 32,
        .bf_sword, .tiamat, .ravenous_hydra, .stridebreaker, .sundered_sky, .eclipse, .infinity_edge, .bloodthirster, .bastionbreaker => 25,
        .trinity_force, .spear_shojin => 26,
        .caulfields, .phage, .tunneler, .black_cleaver => 27,
        .rabadons => 28,
        .haunting_guise, .liandrys, .riftmaker, .bloodletters_curse => 29,
        .void_staff, .rylais => 30,
        .thornmail => 31,
        .zhonyas => 33,
        .giants_belt, .bami_cinder => 34,
    };
}
