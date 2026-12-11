const std = @import("std");
const math = @import("math");
const assets = @import("assets.zig");
const sk = @import("skeleton.zig");
const rig = @import("rig.zig");
const game = @import("sim/game.zig");
const Builder = @import("gfx/builder.zig").Builder;
const data = game.data;
const Mat4 = math.Mat4;

pub const AccMotion = enum(u8) { none, wing_flap, tail_sway, orb_orbit, cape_wave, tentacle_wave };

pub const HeroLook = struct {
    body: assets.Asset,
    rig_idx: u8,
    scale_h: f32 = 1.0,
    scale_xz: f32 = 1.0,
    head_scale: f32 = 1.0,
    hair: ?assets.Asset = null,
    wpn_r: ?assets.Asset = null,
    wpn_l: ?assets.Asset = null,
    acc: ?assets.Asset = null,
    acc_bone: sk.Bone = .chest,
    acc_motion: AccMotion = .none,
    use_palette: bool = true,
};

const table = [data.hero_count]HeroLook{
    .{ .body = .warden, .rig_idx = 0, .use_palette = false },
    .{ .body = .ash, .rig_idx = 1, .use_palette = false },
    .{ .body = .aatrox, .rig_idx = 2, .use_palette = false },
    .{ .body = .riven, .rig_idx = 3, .use_palette = false },
    .{ .body = .fiora, .rig_idx = 4, .use_palette = false },
    .{ .body = .irelia, .rig_idx = 5, .use_palette = false },
    .{ .body = .camille, .rig_idx = 6, .use_palette = false },
    .{ .body = .darius, .rig_idx = 7, .use_palette = false },
    .{ .body = .mordekaiser, .rig_idx = 8, .use_palette = false },
    .{ .body = .volibear, .rig_idx = 9, .use_palette = false },
    .{ .body = .sett, .rig_idx = 10, .use_palette = false },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 0.980, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_fox_ears, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_fox_tails, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.020, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_ponytail_high, .wpn_r = .wpn_katana, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 1.020, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_swept_noble, .wpn_r = .wpn_staff_orb, .wpn_l = null, .acc = .acc_halo_ring, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.040, .scale_xz = 1.020, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_gauntlet, .wpn_l = .wpn_gauntlet, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.040, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_greatsword, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.060, .scale_xz = 1.040, .head_scale = 1.000, .hair = .hair_swept_noble, .wpn_r = .wpn_hammer, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.980, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_staff_crescent, .wpn_l = null, .acc = .acc_spider_legs, .acc_bone = .chest, .acc_motion = .tentacle_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.980, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_ponytail_high, .wpn_r = .wpn_spear, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.900, .head_scale = 1.150, .hair = .hair_beast_mane, .wpn_r = .wpn_chakram, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_robe, .rig_idx = 15, .scale_h = 1.000, .scale_xz = 0.950, .head_scale = 1.000, .hair = .hair_swept_noble, .wpn_r = .wpn_brush, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.000, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_rifle, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.020, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_ninja_mask, .wpn_r = .wpn_claw, .wpn_l = .wpn_claw, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 0.960, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_bob_short, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_floating_orbs, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.020, .scale_xz = 1.020, .head_scale = 1.000, .hair = .hair_pirate_hat, .wpn_r = .wpn_sword_short, .wpn_l = .wpn_pistol, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.140, .scale_xz = 1.140, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_shield_tower, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 1.000, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_ponytail_high, .wpn_r = .wpn_sword_short, .wpn_l = .wpn_pistol, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 0.980, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_hood_cowl, .wpn_r = .wpn_bow, .wpn_l = null, .acc = .acc_quiver_cloak, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 1.000, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_top_hat, .wpn_r = .wpn_rifle, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.800, .scale_xz = 0.960, .head_scale = 1.150, .hair = .hair_goggles, .wpn_r = .wpn_cannon, .wpn_l = .wpn_pistol, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.020, .scale_xz = 1.020, .head_scale = 1.000, .hair = .hair_ponytail_high, .wpn_r = .wpn_axe_hand, .wpn_l = .wpn_axe_hand, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 0.960, .scale_xz = 0.950, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_gauntlet, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.040, .scale_xz = 1.060, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_cannon, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_robe, .rig_idx = 15, .scale_h = 1.040, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_skull_mask, .wpn_r = .wpn_pistol, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.960, .scale_xz = 0.920, .head_scale = 1.000, .hair = .hair_twin_braids, .wpn_r = .wpn_cannon, .wpn_l = .wpn_pistol, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.980, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = null, .wpn_l = null, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 1.000, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_spear, .wpn_l = null, .acc = .acc_floating_blades, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.000, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_pistol, .wpn_l = .wpn_pistol, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.980, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_pirate_hat, .wpn_r = .wpn_pistol, .wpn_l = .wpn_pistol, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.960, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_twin_braids, .wpn_r = .wpn_chakram, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.960, .scale_xz = 0.950, .head_scale = 1.000, .hair = .hair_scout_cap, .wpn_r = .wpn_crossbow, .wpn_l = null, .acc = .acc_feather_cloak, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 0.980, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_ponytail_high, .wpn_r = .wpn_chakram, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.940, .head_scale = 1.150, .hair = .hair_horned_crown, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_demon_wings, .acc_bone = .chest, .acc_motion = .wing_flap },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.920, .head_scale = 1.180, .hair = .hair_goggles, .wpn_r = .wpn_cannon, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 0.880, .scale_xz = 0.960, .head_scale = 1.050, .hair = .hair_goggles, .wpn_r = .wpn_crossbow, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.020, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_swept_noble, .wpn_r = .wpn_bow, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.980, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_ponytail_high, .wpn_r = .wpn_crossbow, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.980, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_fox_ears, .wpn_r = .wpn_dagger, .wpn_l = .wpn_dagger, .acc = .acc_feather_cloak, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.950, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_twin_tails, .wpn_r = .wpn_pistol, .wpn_l = null, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.960, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_ninja_mask, .wpn_r = .wpn_dagger, .wpn_l = .wpn_dagger, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.000, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_crossbow, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 1.000, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_scythe, .wpn_l = null, .acc = .acc_halo_ring, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 0.960, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_sword_short, .wpn_l = null, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.980, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_claw, .wpn_l = .wpn_claw, .acc = .acc_tentacles, .acc_bone = .chest, .acc_motion = .tentacle_wave },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.800, .scale_xz = 0.880, .head_scale = 1.080, .hair = .hair_spiky_short, .wpn_r = .wpn_trident, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.980, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_dagger, .wpn_l = .wpn_dagger, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.020, .scale_xz = 1.040, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_claw, .wpn_l = .wpn_claw, .acc = .acc_demon_wings, .acc_bone = .chest, .acc_motion = .wing_flap },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 0.980, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_staff_orb, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 0.920, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_beast_mane, .wpn_r = .wpn_dagger, .wpn_l = .wpn_dagger, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.000, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_skull_mask, .wpn_r = .wpn_dagger, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.960, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_sun_crown, .wpn_r = .wpn_chakram, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.040, .scale_xz = 1.060, .head_scale = 1.000, .hair = .hair_beast_mane, .wpn_r = .wpn_claw, .wpn_l = .wpn_dagger, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 0.980, .scale_xz = 0.950, .head_scale = 1.000, .hair = .hair_jester_cap, .wpn_r = .wpn_dagger, .wpn_l = .wpn_dagger, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.000, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_hood_cowl, .wpn_r = .wpn_claw, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.030, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_skull_mask, .wpn_r = .wpn_katana, .wpn_l = .wpn_katana, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.020, .scale_xz = 1.020, .head_scale = 1.000, .hair = .hair_ice_helm, .wpn_r = null, .wpn_l = null, .acc = .acc_ice_wings, .acc_bone = .chest, .acc_motion = .wing_flap },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.800, .scale_xz = 0.840, .head_scale = 1.120, .hair = .hair_bunny_ears, .wpn_r = .wpn_orb, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.960, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_bunny_ears, .wpn_r = .wpn_staff_orb, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_robe, .rig_idx = 15, .scale_h = 1.020, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_flame_crown, .wpn_r = .wpn_orb, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.000, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_sun_crown, .wpn_r = null, .wpn_l = null, .acc = .acc_serpent_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.800, .scale_xz = 0.900, .head_scale = 1.240, .hair = .hair_goggles, .wpn_r = .wpn_hammer, .wpn_l = null, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.880, .head_scale = 1.140, .hair = .hair_ninja_mask, .wpn_r = .wpn_chakram, .wpn_l = .wpn_chakram, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.040, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_ice_helm, .wpn_r = .wpn_orb, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 0.980, .scale_xz = 0.950, .head_scale = 1.000, .hair = .hair_swept_noble, .wpn_r = .wpn_staff_orb, .wpn_l = null, .acc = .acc_halo_ring, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.020, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_hood_cowl, .wpn_r = .wpn_dagger, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.940, .scale_xz = 0.920, .head_scale = 1.000, .hair = .hair_fox_ears, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_robe, .rig_idx = 15, .scale_h = 1.000, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_tome, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.000, .scale_xz = 0.950, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_floating_orbs, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.960, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_ponytail_high, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.880, .head_scale = 1.150, .hair = .hair_scout_cap, .wpn_r = .wpn_blowdart, .wpn_l = null, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_robe, .rig_idx = 15, .scale_h = 1.020, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_pirate_hat, .wpn_r = .wpn_tome, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.900, .head_scale = 1.180, .hair = .hair_wizard_hat, .wpn_r = .wpn_staff_orb, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.020, .scale_xz = 1.020, .head_scale = 1.000, .hair = .hair_void_eye, .wpn_r = null, .wpn_l = null, .acc = .acc_tentacles, .acc_bone = .chest, .acc_motion = .tentacle_wave },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.880, .head_scale = 1.150, .hair = .hair_hood_cowl, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_robe, .rig_idx = 15, .scale_h = 1.020, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_knight_helm, .wpn_r = .wpn_staff_orb, .wpn_l = null, .acc = .acc_third_arm, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_male_robe, .rig_idx = 15, .scale_h = 1.000, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_swept_noble, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.080, .scale_xz = 1.040, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_floating_orbs, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.900, .head_scale = 1.180, .hair = .hair_goggles, .wpn_r = .wpn_barrel, .wpn_l = null, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.860, .scale_xz = 0.880, .head_scale = 1.080, .hair = .hair_long_flow, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_floating_orbs, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 0.980, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_tentacles, .acc_bone = .chest, .acc_motion = .tentacle_wave },
    .{ .body = .body_male_robe, .rig_idx = 15, .scale_h = 1.040, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.880, .scale_xz = 1.060, .head_scale = 1.120, .hair = .hair_goggles, .wpn_r = .wpn_hammer, .wpn_l = .wpn_cannon, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.080, .scale_xz = 0.880, .head_scale = 1.000, .hair = .hair_skull_mask, .wpn_r = .wpn_scythe, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.120, .scale_xz = 0.920, .head_scale = 1.000, .hair = .hair_antlers, .wpn_r = .wpn_staff_crescent, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.020, .scale_xz = 1.100, .head_scale = 1.000, .hair = .hair_skull_mask, .wpn_r = .wpn_harp, .wpn_l = null, .acc = .acc_floating_orbs, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.140, .scale_xz = 1.180, .head_scale = 1.000, .hair = .hair_ram_horns, .wpn_r = .wpn_gauntlet, .wpn_l = .wpn_gauntlet, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.100, .scale_xz = 1.140, .head_scale = 1.000, .hair = .hair_goggles, .wpn_r = .wpn_gauntlet, .wpn_l = .wpn_gauntlet, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 0.980, .scale_xz = 0.920, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_staff_crescent, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 0.980, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_swept_noble, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_halo_ring, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 1.020, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_sun_crown, .wpn_r = .wpn_sword_short, .wpn_l = .wpn_shield_kite, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.880, .head_scale = 1.150, .hair = .hair_wizard_hat, .wpn_r = .wpn_staff_orb, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.820, .scale_xz = 0.860, .head_scale = 1.080, .hair = .hair_spiky_short, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 1.000, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_demon_wings, .acc_bone = .chest, .acc_motion = .wing_flap },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 0.980, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_sun_crown, .wpn_r = .wpn_staff_crescent, .wpn_l = null, .acc = .acc_serpent_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.180, .scale_xz = 1.160, .head_scale = 1.000, .hair = .hair_knight_helm, .wpn_r = .wpn_anchor, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.000, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_fox_ears, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_feather_cloak, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 1.000, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_spear, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 1.000, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_swept_noble, .wpn_r = .wpn_pistol, .wpn_l = null, .acc = .acc_floating_orbs, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 1.000, .scale_xz = 0.950, .head_scale = 1.000, .hair = .hair_hood_cowl, .wpn_r = .wpn_cannon, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 0.960, .scale_xz = 0.920, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_harp, .wpn_l = null, .acc = .acc_angel_wings, .acc_bone = .chest, .acc_motion = .wing_flap },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 0.960, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_twin_tails, .wpn_r = .wpn_harp, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 0.980, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_staff_crescent, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.140, .scale_xz = 1.240, .head_scale = 1.050, .hair = .hair_top_hat, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.040, .scale_xz = 1.040, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_hammer, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.060, .scale_xz = 1.020, .head_scale = 1.000, .hair = .hair_flame_crown, .wpn_r = .wpn_scythe, .wpn_l = .wpn_lantern, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 0.760, .scale_xz = 0.880, .head_scale = 1.140, .hair = .hair_fox_ears, .wpn_r = .wpn_tome, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 0.980, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_clock_back, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.780, .scale_xz = 0.880, .head_scale = 1.120, .hair = .hair_hood_cowl, .wpn_r = null, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.180, .scale_xz = 1.200, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_gauntlet, .wpn_l = .wpn_gauntlet, .acc = .acc_angel_wings, .acc_bone = .chest, .acc_motion = .wing_flap },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.160, .scale_xz = 1.180, .head_scale = 1.000, .hair = .hair_antlers, .wpn_r = .wpn_gauntlet, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.100, .scale_xz = 1.180, .head_scale = 1.000, .hair = .hair_ram_horns, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.160, .scale_xz = 1.200, .head_scale = 1.000, .hair = .hair_ram_horns, .wpn_r = .wpn_hammer, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 0.920, .scale_xz = 1.120, .head_scale = 1.000, .hair = .hair_spartan_helm, .wpn_r = null, .wpn_l = null, .acc = .acc_spiked_shell, .acc_bone = .hips, .acc_motion = .none },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 1.040, .scale_xz = 1.040, .head_scale = 1.000, .hair = .hair_ice_helm, .wpn_r = .wpn_mace, .wpn_l = .wpn_shield_kite, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.020, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_ninja_mask, .wpn_r = .wpn_katana, .wpn_l = null, .acc = .acc_floating_blades, .acc_bone = .chest, .acc_motion = .orb_orbit },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.180, .scale_xz = 1.180, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_greataxe, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.140, .scale_xz = 1.180, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_claw, .wpn_l = .wpn_claw, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.100, .scale_xz = 1.120, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_gauntlet, .wpn_l = .wpn_gauntlet, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.160, .scale_xz = 1.160, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_axe_hand, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.080, .scale_xz = 1.080, .head_scale = 1.000, .hair = .hair_spiky_short, .wpn_r = .wpn_greatsword, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.120, .scale_xz = 1.240, .head_scale = 1.000, .hair = .hair_beast_mane, .wpn_r = .wpn_barrel, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_robe, .rig_idx = 12, .scale_h = 0.940, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_twin_tails, .wpn_r = .wpn_scissors, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 1.100, .scale_xz = 1.100, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_orb, .wpn_l = null, .acc = .acc_tentacles, .acc_bone = .chest, .acc_motion = .tentacle_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.080, .scale_xz = 1.060, .head_scale = 1.000, .hair = .hair_knight_helm, .wpn_r = .wpn_spear, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.040, .scale_xz = 1.040, .head_scale = 1.000, .hair = .hair_hood_cowl, .wpn_r = .wpn_lantern, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 1.020, .scale_xz = 0.960, .head_scale = 1.000, .hair = .hair_sun_crown, .wpn_r = .wpn_greatsword, .wpn_l = .wpn_sword_short, .acc = .acc_angel_wings, .acc_bone = .chest, .acc_motion = .wing_flap },
    .{ .body = .body_yordle, .rig_idx = 17, .scale_h = 0.840, .scale_xz = 0.960, .head_scale = 1.120, .hair = .hair_pirate_hat, .wpn_r = .wpn_spear, .wpn_l = .wpn_pistol, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.140, .scale_xz = 1.080, .head_scale = 1.000, .hair = .hair_jackal_helm, .wpn_r = .wpn_staff_crescent, .wpn_l = null, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.080, .scale_xz = 1.080, .head_scale = 1.000, .hair = .hair_ice_helm, .wpn_r = .wpn_axe_hand, .wpn_l = .wpn_axe_hand, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.040, .scale_xz = 1.040, .head_scale = 1.000, .hair = .hair_spartan_helm, .wpn_r = .wpn_spear, .wpn_l = .wpn_shield_kite, .acc = .acc_cape_royal, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.140, .scale_xz = 1.140, .head_scale = 1.000, .hair = .hair_jackal_helm, .wpn_r = .wpn_greataxe, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.020, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_goggles, .wpn_r = .wpn_shield_tower, .wpn_l = null, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.140, .scale_xz = 1.140, .head_scale = 1.000, .hair = .hair_beast_mane, .wpn_r = .wpn_mace, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.060, .scale_xz = 1.060, .head_scale = 1.000, .hair = .hair_ice_helm, .wpn_r = .wpn_greatsword, .wpn_l = null, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.060, .scale_xz = 1.080, .head_scale = 1.000, .hair = .hair_void_eye, .wpn_r = null, .wpn_l = null, .acc = .acc_demon_wings, .acc_bone = .chest, .acc_motion = .wing_flap },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.920, .scale_xz = 0.920, .head_scale = 1.000, .hair = .hair_bob_short, .wpn_r = .wpn_dagger, .wpn_l = .wpn_dagger, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.140, .scale_xz = 1.120, .head_scale = 1.000, .hair = .hair_knight_helm, .wpn_r = .wpn_spear, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.020, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_long_flow, .wpn_r = .wpn_scythe, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_female_slim, .rig_idx = 11, .scale_h = 0.950, .scale_xz = 0.940, .head_scale = 1.000, .hair = .hair_skull_mask, .wpn_r = .wpn_bow, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.000, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_blindfold, .wpn_r = .wpn_gauntlet, .wpn_l = .wpn_gauntlet, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.020, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_goggles, .wpn_r = .wpn_katana, .wpn_l = null, .acc = .acc_scarf_flow, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_floating, .rig_idx = 19, .scale_h = 1.040, .scale_xz = 1.020, .head_scale = 1.000, .hair = .hair_void_eye, .wpn_r = .wpn_claw, .wpn_l = .wpn_claw, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.080, .scale_xz = 1.160, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_claw, .wpn_l = .wpn_claw, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 1.020, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_horned_crown, .wpn_r = .wpn_claw, .wpn_l = .wpn_claw, .acc = .acc_demon_wings, .acc_bone = .chest, .acc_motion = .wing_flap },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.040, .scale_xz = 1.060, .head_scale = 1.000, .hair = .hair_beast_mane, .wpn_r = .wpn_claw, .wpn_l = .wpn_claw, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.160, .scale_xz = 1.240, .head_scale = 1.000, .hair = .hair_skull_mask, .wpn_r = .wpn_cannon, .wpn_l = .wpn_claw, .acc = .acc_spider_legs, .acc_bone = .chest, .acc_motion = .tentacle_wave },
    .{ .body = .body_female_armor, .rig_idx = 13, .scale_h = 1.000, .scale_xz = 0.980, .head_scale = 1.000, .hair = .hair_goggles, .wpn_r = .wpn_gauntlet, .wpn_l = .wpn_gauntlet, .acc = null, .acc_bone = .chest, .acc_motion = .none },
    .{ .body = .body_beast, .rig_idx = 18, .scale_h = 1.060, .scale_xz = 1.100, .head_scale = 1.000, .hair = .hair_beast_mane, .wpn_r = .wpn_claw, .wpn_l = .wpn_claw, .acc = .acc_tech_pack, .acc_bone = .chest, .acc_motion = .tail_sway },
    .{ .body = .body_male_agile, .rig_idx = 14, .scale_h = 1.000, .scale_xz = 1.000, .head_scale = 1.000, .hair = .hair_beast_mane, .wpn_r = .wpn_spear, .wpn_l = null, .acc = .acc_beast_tail, .acc_bone = .hips, .acc_motion = .tail_sway },
    .{ .body = .body_male_heavy, .rig_idx = 16, .scale_h = 1.080, .scale_xz = 1.080, .head_scale = 1.000, .hair = .hair_hood_cowl, .wpn_r = .wpn_spear, .wpn_l = null, .acc = .acc_cape_tattered, .acc_bone = .chest, .acc_motion = .cape_wave },
};

pub fn of(k: data.HeroKind) HeroLook {
    return table[@intFromEnum(k)];
}

pub fn drawAttachments(b: Builder, k: data.HeroKind, o: *const rig.Out, look: Builder.Look, t: f32, run: f32) void {
    const lk = of(k);
    if (lk.hair) |h| {
        const hm = o.world[@intFromEnum(sk.Bone.head)].mul(Mat4.scale(lk.head_scale, lk.head_scale, lk.head_scale));
        b.draw(h, &.{hm}, look);
    }
    if (lk.wpn_r) |wr| b.draw(wr, &.{o.world[@intFromEnum(sk.Bone.weapon)]}, look);
    if (lk.wpn_l) |wl| b.draw(wl, &.{o.world[@intFromEnum(sk.Bone.offhand)]}, look);
    if (lk.acc) |a| {
        const mount = o.world[@intFromEnum(lk.acc_bone)];
        var ab = [3]Mat4{ mount, mount, mount };
        switch (lk.acc_motion) {
            .wing_flap => {
                const fl = 0.14 + 0.16 * run + @sin(t * (4.0 + run * 4.0)) * (0.15 + 0.18 * run);
                ab[1] = mount.mul(Mat4.rotY(-fl).mul(Mat4.rotX(0.06 * run)));
                ab[2] = mount.mul(Mat4.rotY(fl).mul(Mat4.rotX(-0.06 * run)));
            },
            .tail_sway => {
                const sw = @sin(t * (2.6 + run * 3.8)) * 0.20;
                ab[1] = mount.mul(Mat4.rotY(sw).mul(Mat4.rotZ(-0.10 * run)));
                ab[2] = ab[1].mul(Mat4.rotY(sw * 1.15));
            },
            .orb_orbit => {
                ab[1] = mount.mul(Mat4.rotY(t * 1.4).mul(Mat4.translate(0, @sin(t * 2.4) * 0.04, 0)));
                ab[2] = mount.mul(Mat4.rotY(-t * 1.7).mul(Mat4.translate(0, @cos(t * 2.1) * 0.04, 0)));
            },
            .tentacle_wave => {
                const bob_a = @sin(t * 2.8) * 0.042;
                ab[1] = mount.mul(Mat4.translate(0, bob_a, 0).mul(Mat4.rotZ(0.08 * @sin(t * 2.2))));
                ab[2] = mount.mul(Mat4.translate(0, -bob_a * 0.8, 0).mul(Mat4.rotZ(-0.08 * @cos(t * 1.9))));
            },
            .cape_wave => {
                const fl = -0.05 - 0.34 * run + @sin(t * (2.4 + run * 4.8)) * (0.04 + 0.08 * run);
                ab[1] = mount.mul(Mat4.rotZ(fl));
                ab[2] = ab[1].mul(Mat4.rotZ(fl * 0.75));
            },
            .none => {},
        }
        b.draw(a, &ab, look);
    }
}
