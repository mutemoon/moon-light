//! Every mesh in the game. Sculpted at build time (src/sculpt), drawn through one pipeline.
pub const Asset = enum(u16) {
    warden, // heroes first, in data.HeroKind order
    ash,
    aatrox,
    riven,
    fiora,
    irelia,
    camille,
    darius,
    mordekaiser,
    volibear,
    sett,
    melee, ranged, siege,
    tower, core, barracks,
    pine_a, pine_b, rock_a, rock_b, lantern, pedestal,
    sherd, rubble, // effects debris
    bush, reed, saggar, jar, mouth, flue, merchant,
    oak, sapling, snag, log, stump, grass, fern, bloom, vine, lily, rush, pebbles, roots, caps, trunk, // sculpt/flora.zig
    crag, boulder, ledge, cleft, // sculpt/stone.zig
    wolf, turtle, hen, chick, beetle, golem, furnace, dragon, // sculpt/wild.zig
    banner, barrel, turret, apex_turret, jack_box, shark, shark_fin, trident, scythe, critter, hourglass, spear, greatsword, axe, spectral_rider, tentacle, gauntlet, forge_ram, mushroom, rooster_head, // sculpt/kit_props.zig
    // Modular base body archetypes (9)
    body_female_slim, body_female_robe, body_female_armor, body_male_agile, body_male_robe, body_male_heavy, body_yordle, body_beast, body_floating,
    // Modular weapons (32)
    wpn_anchor, wpn_axe_hand, wpn_barrel, wpn_blowdart, wpn_bow, wpn_brush, wpn_cannon, wpn_chakram, wpn_claw, wpn_crossbow, wpn_dagger, wpn_gauntlet, wpn_greataxe, wpn_greatsword, wpn_hammer, wpn_harp, wpn_katana, wpn_lantern, wpn_mace, wpn_orb, wpn_pistol, wpn_rifle, wpn_scissors, wpn_scythe, wpn_shield_kite, wpn_shield_tower, wpn_spear, wpn_staff_crescent, wpn_staff_orb, wpn_sword_short, wpn_tome, wpn_trident,
    // Modular hair & headgear (30)
    hair_antlers, hair_beast_mane, hair_blindfold, hair_bob_short, hair_bunny_ears, hair_flame_crown, hair_fox_ears, hair_goggles, hair_hood_cowl, hair_horned_crown, hair_ice_helm, hair_jackal_helm, hair_jester_cap, hair_knight_helm, hair_long_flow, hair_ninja_mask, hair_pirate_hat, hair_ponytail_high, hair_ram_horns, hair_scout_cap, hair_skull_mask, hair_spartan_helm, hair_spiky_short, hair_sun_crown, hair_swept_noble, hair_top_hat, hair_twin_braids, hair_twin_tails, hair_void_eye, hair_wizard_hat,
    // Modular dynamic accessories (20)
    acc_angel_wings, acc_beast_tail, acc_cape_royal, acc_cape_tattered, acc_clock_back, acc_demon_wings, acc_feather_cloak, acc_floating_blades, acc_floating_orbs, acc_fox_tails, acc_halo_ring, acc_ice_wings, acc_quiver_cloak, acc_scarf_flow, acc_serpent_tail, acc_spider_legs, acc_spiked_shell, acc_tech_pack, acc_tentacles, acc_third_arm,
    _, // wall chunks follow: `chunk`
};

/// Frequency of the damage seams, per bind-space metre.
pub fn seamFreq(a: Asset) f32 {
    return switch (a) {
        .warden, .darius, .volibear, .sett => 4.2,
        .ash, .fiora, .irelia, .camille => 5.6,
        .aatrox, .riven, .mordekaiser => 4.5,
        .tower => 1.5,
        .core => 1.1,
        .barracks => 1.3,
        else => 3.0,
    };
}
/// Ankle-high growth: culled tightly, casts no shadow.
pub fn small(a: Asset) bool {
    return switch (a) {
        .grass, .fern, .bloom, .rush, .reed, .lily, .pebbles, .caps => true,
        else => false,
    };
}
/// Assets in assets.bin; the rest live in terrain.bin.
pub const named = @typeInfo(Asset).@"enum".field_names.len;
/// Walls: `chunks`² squares of `chunk_m` metres, starting `chunk_margin` outside the map.
pub const chunks = 12;
pub const chunk_m: f32 = 14;
pub const chunk_margin: f32 = 14;
pub fn chunk(i: usize) Asset {
    return @enumFromInt(named + i);
}
pub const count = named + chunks * chunks;
