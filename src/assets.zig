//! Every mesh in the game. Sculpted at build time (src/sculpt), drawn through one pipeline.
pub const Asset = enum(u8) {
    warden, // heroes first, in data.HeroKind order
    ash,
    pyre,
    shard,
    glint,
    plume,
    cord,
    grit,
    soot,
    storm,
    brawl,
    melee, ranged, siege,
    tower, core, barracks,
    pine_a, pine_b, rock_a, rock_b, lantern, pedestal,
    sherd, rubble, // effects debris
    bush, reed, saggar, jar, mouth, flue, merchant,
    oak, sapling, snag, log, stump, grass, fern, bloom, vine, lily, rush, pebbles, roots, caps, trunk, // sculpt/flora.zig
    crag, boulder, ledge, cleft, // sculpt/stone.zig
    wolf, turtle, hen, chick, beetle, golem, furnace, dragon, // sculpt/wild.zig
    banner, barrel, turret, apex_turret, jack_box, shark, shark_fin, trident, scythe, critter, hourglass, spear, greatsword, axe, spectral_rider, tentacle, gauntlet, forge_ram, mushroom, rooster_head, // sculpt/kit_props.zig
    _, // wall chunks follow: `chunk`
};

/// Frequency of the damage seams, per bind-space metre.
pub fn seamFreq(a: Asset) f32 {
    return switch (a) {
        .warden, .grit, .storm, .brawl => 4.2,
        .ash, .glint, .plume, .cord => 5.6,
        .pyre, .shard, .soot => 4.5,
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
