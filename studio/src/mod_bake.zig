//! Unified module root for Moon Studio hero specs & baking under `studio/src/`.
const std = @import("std");
const jobs = @import("core/jobs.zig");
pub const hero_spec = @import("bake/hero_spec.zig");
pub const baker = @import("bake/baker.zig");
pub const HeroId = hero_spec.HeroId;
pub const BodyArchetype = hero_spec.BodyArchetype;
pub const WeaponAsset = modular_weapons.WeaponAsset;
pub const HairAsset = modular_hair.HairAsset;
pub const AccAsset = modular_acc.AccAsset;
pub const modular_weapons = @import("bake/modular_weapons.zig");
pub const modular_hair = @import("bake/modular_hair.zig");
pub const modular_acc = @import("bake/modular_acc.zig");
pub const BakeVertex = hero_spec.BakeVertex;
pub const Fam = hero_spec.Fam;
pub const MatId = hero_spec.MatId;
pub const GameBone = hero_spec.GameBone;
pub const game_bone_count = hero_spec.game_bone_count;
pub const BakedOutput = baker.BakedOutput;
pub const computeGamePivots = hero_spec.computeGamePivots;
pub const computeArchetypePivots = hero_spec.computeArchetypePivots;
pub const archetypeProfile = hero_spec.archetypeProfile;
pub const bakeHero = baker.bakeHero;
pub const bakeHeroPair = baker.bakeHeroPair;
pub const bakeModularBody = baker.bakeModularBody;
pub const bakeWeapon = modular_weapons.bakeWeapon;
pub const bakeHair = modular_hair.bakeHair;
pub const bakeAcc = modular_acc.bakeAcc;

pub fn initJobs(io: std.Io) void {
    jobs.initGlobal(io);
}

pub fn deinitJobs() void {
    jobs.deinitGlobal();
}
