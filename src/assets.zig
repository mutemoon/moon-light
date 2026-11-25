//! Every mesh in the game. Sculpted at build time (src/sculpt), drawn through one pipeline.
pub const Asset = enum(u8) {
    warden, // heroes first, in data.HeroKind order
    melee, ranged, siege,
    tower, core,
    pine_a, pine_b, rock_a, rock_b, lantern, pedestal,
    shard, rubble, // effects debris
};

/// Frequency of the damage seams, per bind-space metre.
pub fn seamFreq(a: Asset) f32 {
    return switch (a) {
        .warden => 4.2,
        .tower => 1.5,
        .core => 1.1,
        else => 3.0,
    };
}
pub const count = @typeInfo(Asset).@"enum".field_names.len;
