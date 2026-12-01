//! Unified module root for Moon Studio hero specs & baking under `studio/src/`.
const std = @import("std");
const jobs = @import("core/jobs.zig");
pub const hero_spec = @import("bake/hero_spec.zig");
pub const baker = @import("bake/baker.zig");
pub const HeroId = hero_spec.HeroId;
pub const BakeVertex = hero_spec.BakeVertex;
pub const Fam = hero_spec.Fam;
pub const MatId = hero_spec.MatId;
pub const GameBone = hero_spec.GameBone;
pub const game_bone_count = hero_spec.game_bone_count;
pub const BakedOutput = baker.BakedOutput;
pub const computeGamePivots = hero_spec.computeGamePivots;
pub const bakeHero = baker.bakeHero;
pub const bakeHeroPair = baker.bakeHeroPair;

pub fn initJobs(io: std.Io) void {
    jobs.initGlobal(io);
}

pub fn deinitJobs() void {
    jobs.deinitGlobal();
}
