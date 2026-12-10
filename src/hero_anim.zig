//! 160-hero 3D animation mapping: sets, per-skill cast clips, channel poses, and windup scaling.
const std = @import("std");
const rig = @import("rig.zig");
const game = @import("sim/game.zig");
const lib = @import("clips_library.zig");
const clips_warden = @import("clips_warden.zig");
const clips_ash = @import("clips_ash.zig");
const clips_aatrox = @import("clips_aatrox.zig");
const clips_riven = @import("clips_riven.zig");
const clips_fiora = @import("clips_fiora.zig");
const clips_irelia = @import("clips_irelia.zig");
const clips_camille = @import("clips_camille.zig");
const clips_darius = @import("clips_darius.zig");
const clips_mordekaiser = @import("clips_mordekaiser.zig");
const clips_volibear = @import("clips_volibear.zig");
const clips_sett = @import("clips_sett.zig");
const data = game.data;

const HeroAnimSpec = struct {
    set: *const rig.Set,
    casts: [4]*const rig.Clip,
    channels: [4]?*const rig.Pose = .{ null, null, null, null },
};

const core_sets = [data.core_hero_count]*const rig.Set{
    &clips_warden.set,
    &clips_ash.set,
    &clips_aatrox.set,
    &clips_riven.set,
    &clips_fiora.set,
    &clips_irelia.set,
    &clips_camille.set,
    &clips_darius.set,
    &clips_mordekaiser.set,
    &clips_volibear.set,
    &clips_sett.set,
};

const spec_table = [data.hero_count]HeroAnimSpec{
    .{ .set = &clips_warden.set, .casts = clips_warden.set.casts }, // warden
    .{ .set = &clips_ash.set, .casts = clips_ash.set.casts }, // ash
    .{ .set = &clips_aatrox.set, .casts = clips_aatrox.set.casts }, // aatrox
    .{ .set = &clips_riven.set, .casts = clips_riven.set.casts }, // riven
    .{ .set = &clips_fiora.set, .casts = clips_fiora.set.casts }, // fiora
    .{ .set = &clips_irelia.set, .casts = clips_irelia.set.casts }, // irelia
    .{ .set = &clips_camille.set, .casts = clips_camille.set.casts }, // camille
    .{ .set = &clips_darius.set, .casts = clips_darius.set.casts }, // darius
    .{ .set = &clips_mordekaiser.set, .casts = clips_mordekaiser.set.casts }, // mordekaiser
    .{ .set = &clips_volibear.set, .casts = clips_volibear.set.casts }, // volibear
    .{ .set = &clips_sett.set, .casts = clips_sett.set.casts }, // sett
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.orb_throw, &lib.self_flourish, &lib.kiss_charm, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // ahri
    .{ .set = &lib.set_katana, .casts = .{ &lib.katana_thrust, &lib.wind_slash, &lib.dash_blink, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // yasuo
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.orb_throw, &lib.self_flourish, &lib.staff_toss, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // mel
    .{ .set = &lib.set_martial_monk, .casts = .{ &lib.whip_lash, &lib.uppercut_punch, &lib.hook_cast, &lib.staff_raise }, .channels = .{ null, null, null, null } }, // sylas
    .{ .set = &lib.set_greatsword, .casts = .{ &lib.katana_thrust, &lib.heavy_charge, &lib.dash_blink, &lib.overhead_slam }, .channels = .{ null, null, null, null } }, // viego
    .{ .set = &lib.set_polearm, .casts = .{ &lib.overhead_slam, &lib.roar_buff, &lib.rifle_snipe, &lib.self_flourish }, .channels = .{ null, null, null, null } }, // jayce
    .{ .set = &lib.set_mage_staff, .casts = .{ &lib.orb_throw, &lib.toss_lob, &lib.tether_drain, &lib.dive_burrow }, .channels = .{ null, null, null, null } }, // elise
    .{ .set = &lib.set_polearm, .casts = .{ &lib.katana_thrust, &lib.toss_lob, &lib.heal_bless, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // nidalee
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.toss_lob, &lib.roar_buff, &lib.leap_pounce, &lib.ground_stomp }, .channels = .{ null, null, null, null } }, // gnar
    .{ .set = &lib.set_mage_staff, .casts = .{ &lib.staff_toss, &lib.heal_bless, &lib.tether_drain, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // hwei
    .{ .set = &lib.set_gunner_rifle, .casts = .{ &lib.rifle_snipe, &lib.self_flourish, &lib.orb_throw, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // aphelios
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.orb_throw, &lib.dash_blink, &lib.blade_spin, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // zed
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.orb_throw, &lib.self_flourish, &lib.heal_bless, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // orianna
    .{ .set = &lib.set_katana, .casts = .{ &lib.rifle_snipe, &lib.roar_buff, &lib.toss_lob, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // gangplank
    .{ .set = &lib.set_vanguard_shield, .casts = .{ &lib.uppercut_punch, &lib.leap_pounce, &lib.shield_plant, &lib.ground_stomp }, .channels = .{ null, null, &lib.chan_shield_brace, null } }, // braum
    .{ .set = &lib.set_gunner_dual, .casts = .{ &lib.rifle_snipe, &lib.blade_spin, &lib.dash_blink, &lib.blade_spin }, .channels = .{ null, null, null, &lib.chan_whirl } }, // samira
    .{ .set = &lib.set_archer_bow, .casts = .{ &lib.bow_draw, &lib.bow_draw, &lib.orb_throw, &lib.bow_draw }, .channels = .{ null, null, null, null } }, // ashe
    .{ .set = &lib.set_gunner_rifle, .casts = .{ &lib.rifle_snipe, &lib.toss_lob, &lib.backflip_shot, &lib.rifle_snipe }, .channels = .{ null, null, null, &lib.chan_bow_draw } }, // caitlyn
    .{ .set = &lib.set_gunner_dual, .casts = .{ &lib.toss_lob, &lib.dash_blink, &lib.gun_barrage, &lib.rifle_snipe }, .channels = .{ null, null, null, null } }, // corki
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.self_flourish, &lib.roar_buff, &lib.toss_lob, &lib.wind_slash }, .channels = .{ null, null, null, null } }, // draven
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.orb_throw, &lib.orb_throw, &lib.dash_blink, &lib.bow_draw }, .channels = .{ null, null, null, null } }, // ezreal
    .{ .set = &lib.set_gunner_rifle, .casts = .{ &lib.rifle_snipe, &lib.toss_lob, &lib.dash_blink, &lib.rifle_snipe }, .channels = .{ null, null, null, null } }, // graves
    .{ .set = &lib.set_gunner_rifle, .casts = .{ &lib.toss_lob, &lib.rifle_snipe, &lib.toss_lob, &lib.rifle_snipe }, .channels = .{ null, null, null, &lib.chan_bow_draw } }, // jhin
    .{ .set = &lib.set_gunner_rifle, .casts = .{ &lib.self_flourish, &lib.rifle_snipe, &lib.toss_lob, &lib.rifle_snipe }, .channels = .{ null, null, null, null } }, // jinx
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.sky_summon, &lib.orb_throw, &lib.dash_blink, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // kaisa
    .{ .set = &lib.set_polearm, .casts = .{ &lib.katana_thrust, &lib.orb_throw, &lib.roar_buff, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // kalista
    .{ .set = &lib.set_gunner_dual, .casts = .{ &lib.rifle_snipe, &lib.orb_throw, &lib.dash_blink, &lib.gun_barrage }, .channels = .{ null, null, null, &lib.chan_gun_barrage } }, // lucian
    .{ .set = &lib.set_gunner_dual, .casts = .{ &lib.rifle_snipe, &lib.self_flourish, &lib.sky_summon, &lib.gun_barrage }, .channels = .{ null, null, null, &lib.chan_gun_barrage } }, // missfortune
    .{ .set = &lib.set_katana, .casts = .{ &lib.whip_lash, &lib.self_flourish, &lib.dash_blink, &lib.blade_spin }, .channels = .{ null, null, null, null } }, // nilah
    .{ .set = &lib.set_archer_bow, .casts = .{ &lib.bow_draw, &lib.roar_buff, &lib.backflip_shot, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // quinn
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.orb_throw, &lib.self_flourish, &lib.self_flourish, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // sivir
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.orb_throw, &lib.breath_roar, &lib.dash_blink, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // smolder
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.roar_buff, &lib.leap_pounce, &lib.toss_lob, &lib.rifle_snipe }, .channels = .{ null, null, null, null } }, // tristana
    .{ .set = &lib.set_archer_bow, .casts = .{ &lib.self_flourish, &lib.toss_lob, &lib.roar_buff, &lib.bow_draw }, .channels = .{ null, null, null, null } }, // twitch
    .{ .set = &lib.set_archer_bow, .casts = .{ &lib.bow_draw, &lib.self_flourish, &lib.bow_draw, &lib.bow_draw }, .channels = .{ &lib.chan_bow_draw, null, null, null } }, // varus
    .{ .set = &lib.set_archer_bow, .casts = .{ &lib.dash_blink, &lib.bow_draw, &lib.bow_draw, &lib.self_flourish }, .channels = .{ null, null, null, null } }, // vayne
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.orb_throw, &lib.self_flourish, &lib.roar_buff, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // xayah
    .{ .set = &lib.set_gunner_dual, .casts = .{ &lib.rifle_snipe, &lib.rifle_snipe, &lib.dash_blink, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // zeri
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.flurry_stab, &lib.toss_lob, &lib.backflip_shot, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // akali
    .{ .set = &lib.set_archer_bow, .casts = .{ &lib.orb_throw, &lib.self_flourish, &lib.hook_cast, &lib.rifle_snipe }, .channels = .{ null, null, null, &lib.chan_bow_draw } }, // akshan
    .{ .set = &lib.set_katana, .casts = .{ &lib.wind_slash, &lib.self_flourish, &lib.dash_blink, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // diana
    .{ .set = &lib.set_katana, .casts = .{ &lib.orb_throw, &lib.toss_lob, &lib.dash_blink, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // ekko
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.whip_lash, &lib.kiss_charm, &lib.claw_rend, &lib.backflip_shot }, .channels = .{ null, null, null, null } }, // evelynn
    .{ .set = &lib.set_polearm, .casts = .{ &lib.dash_blink, &lib.self_flourish, &lib.leap_pounce, &lib.toss_lob }, .channels = .{ null, null, null, null } }, // fizz
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.orb_throw, &lib.blade_spin, &lib.dash_blink, &lib.blade_spin }, .channels = .{ null, null, null, &lib.chan_whirl } }, // katarina
    .{ .set = &lib.set_beast_feral, .casts = .{ &lib.claw_rend, &lib.orb_throw, &lib.leap_pounce, &lib.self_flourish }, .channels = .{ null, null, null, null } }, // khazix
    .{ .set = &lib.set_mage_staff, .casts = .{ &lib.orb_throw, &lib.dash_blink, &lib.tether_drain, &lib.self_flourish }, .channels = .{ null, null, null, null } }, // leblanc
    .{ .set = &lib.set_beast_feral, .casts = .{ &lib.orb_throw, &lib.dash_blink, &lib.leap_pounce, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // naafiri
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.hook_cast, &lib.dive_burrow, &lib.dash_blink, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // pyke
    .{ .set = &lib.set_katana, .casts = .{ &lib.wind_slash, &lib.dash_blink, &lib.dash_blink, &lib.ground_stomp }, .channels = .{ null, null, null, null } }, // qiyana
    .{ .set = &lib.set_beast_feral, .casts = .{ &lib.claw_rend, &lib.roar_buff, &lib.toss_lob, &lib.self_flourish }, .channels = .{ null, null, null, null } }, // rengar
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.dash_blink, &lib.toss_lob, &lib.orb_throw, &lib.self_flourish }, .channels = .{ null, null, null, null } }, // shaco
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.orb_throw, &lib.leap_pounce, &lib.dash_blink, &lib.blade_spin }, .channels = .{ null, null, null, null } }, // talon
    .{ .set = &lib.set_katana, .casts = .{ &lib.katana_thrust, &lib.wind_slash, &lib.dash_blink, &lib.katana_thrust }, .channels = .{ null, null, null, null } }, // yone
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.orb_throw, &lib.staff_raise, &lib.orb_throw, &lib.sky_summon }, .channels = .{ null, null, null, &lib.chan_sky_cast } }, // anivia
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.orb_throw, &lib.breath_roar, &lib.self_flourish, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // annie
    .{ .set = &lib.set_mage_staff, .casts = .{ &lib.orb_throw, &lib.dash_blink, &lib.wind_slash, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // aurora
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.orb_throw, &lib.sky_summon, &lib.orb_throw, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // brand
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.toss_lob, &lib.breath_roar, &lib.orb_throw, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // cassiopeia
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.toss_lob, &lib.rifle_snipe, &lib.toss_lob, &lib.self_flourish }, .channels = .{ null, null, null, null } }, // heimerdinger
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.orb_throw, &lib.self_flourish, &lib.dash_blink, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // kennen
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.orb_throw, &lib.ground_stomp, &lib.orb_throw, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // lissandra
    .{ .set = &lib.set_mage_staff, .casts = .{ &lib.staff_toss, &lib.staff_toss, &lib.staff_raise, &lib.beam_channel }, .channels = .{ null, null, null, &lib.chan_beam } }, // lux
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.sky_summon, &lib.toss_lob, &lib.orb_throw, &lib.beam_channel }, .channels = .{ null, null, null, &lib.chan_tether } }, // malzahar
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.toss_lob, &lib.self_flourish, &lib.orb_throw, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // neeko
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.orb_throw, &lib.staff_raise, &lib.orb_throw, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // ryze
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.orb_throw, &lib.tether_drain, &lib.wind_slash, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // syndra
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.orb_throw, &lib.ground_stomp, &lib.toss_lob, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // taliyah
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.rifle_snipe, &lib.roar_buff, &lib.rifle_snipe, &lib.toss_lob }, .channels = .{ null, null, null, null } }, // teemo
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.card_flick, &lib.card_flick, &lib.self_flourish, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // twisted_fate
    .{ .set = &lib.set_mage_staff, .casts = .{ &lib.orb_throw, &lib.sky_summon, &lib.staff_raise, &lib.orb_throw }, .channels = .{ null, null, null, null } }, // veigar
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.orb_throw, &lib.wind_slash, &lib.ground_stomp, &lib.beam_channel }, .channels = .{ null, null, null, &lib.chan_beam } }, // velkoz
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.orb_throw, &lib.roar_buff, &lib.toss_lob, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // vex
    .{ .set = &lib.set_mage_staff, .casts = .{ &lib.orb_throw, &lib.staff_raise, &lib.beam_channel, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // viktor
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.tether_drain, &lib.dive_burrow, &lib.roar_buff, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // vladimir
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.beam_channel, &lib.sky_summon, &lib.orb_throw, &lib.beam_channel }, .channels = .{ &lib.chan_beam, null, null, &lib.chan_sky_cast } }, // xerath
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.toss_lob, &lib.toss_lob, &lib.toss_lob, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // ziggs
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.orb_throw, &lib.self_flourish, &lib.toss_lob, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // zoe
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.staff_raise, &lib.toss_lob, &lib.whip_lash, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // zyra
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.wind_slash, &lib.sky_summon, &lib.tether_drain, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // swain
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.breath_roar, &lib.self_flourish, &lib.rifle_snipe, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // rumble
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.roar_buff, &lib.tether_drain, &lib.wind_slash, &lib.leap_pounce }, .channels = .{ null, &lib.chan_tether, null, &lib.chan_sky_cast } }, // fiddlesticks
    .{ .set = &lib.set_mage_staff, .casts = .{ &lib.tether_drain, &lib.staff_raise, &lib.heal_bless, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // ivern
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.orb_throw, &lib.heal_bless, &lib.dash_blink, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // bard
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.ground_stomp, &lib.dash_blink, &lib.roar_buff, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // alistar
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.hook_cast, &lib.roar_buff, &lib.uppercut_punch, &lib.ground_stomp }, .channels = .{ null, null, null, null } }, // blitzcrank
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.staff_toss, &lib.orb_throw, &lib.heal_bless, &lib.sky_summon }, .channels = .{ null, null, null, &lib.chan_sky_cast } }, // janna
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.orb_throw, &lib.tether_drain, &lib.heal_bless, &lib.self_flourish }, .channels = .{ null, null, null, null } }, // karma
    .{ .set = &lib.set_vanguard_shield, .casts = .{ &lib.overhead_slam, &lib.shield_plant, &lib.katana_thrust, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // leona
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.orb_throw, &lib.staff_toss, &lib.heal_bless, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // lulu
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.orb_throw, &lib.toss_lob, &lib.heal_bless, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // milio
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.orb_throw, &lib.sky_summon, &lib.heal_bless, &lib.tether_drain }, .channels = .{ null, null, null, null } }, // morgana
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.toss_lob, &lib.heal_bless, &lib.self_flourish, &lib.staff_raise }, .channels = .{ null, null, null, null } }, // nami
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.hook_cast, &lib.shield_plant, &lib.ground_stomp, &lib.overhead_slam }, .channels = .{ null, null, null, null } }, // nautilus
    .{ .set = &lib.set_martial_monk, .casts = .{ &lib.orb_throw, &lib.leap_pounce, &lib.dash_blink, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // rakan
    .{ .set = &lib.set_polearm, .casts = .{ &lib.katana_thrust, &lib.leap_pounce, &lib.roar_buff, &lib.ground_stomp }, .channels = .{ null, null, null, null } }, // rell
    .{ .set = &lib.set_mage_orb, .casts = .{ &lib.tether_drain, &lib.self_flourish, &lib.orb_throw, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // renata
    .{ .set = &lib.set_gunner_rifle, .casts = .{ &lib.rifle_snipe, &lib.orb_throw, &lib.self_flourish, &lib.beam_channel }, .channels = .{ null, null, null, &lib.chan_beam } }, // senna
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.orb_throw, &lib.heal_bless, &lib.wind_slash, &lib.beam_channel }, .channels = .{ null, null, null, null } }, // seraphine
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.orb_throw, &lib.heal_bless, &lib.self_flourish, &lib.beam_channel }, .channels = .{ null, null, null, null } }, // sona
    .{ .set = &lib.set_mage_staff, .casts = .{ &lib.sky_summon, &lib.heal_bless, &lib.sky_summon, &lib.staff_raise }, .channels = .{ null, null, null, null } }, // soraka
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.whip_lash, &lib.dive_burrow, &lib.roar_buff, &lib.dive_burrow }, .channels = .{ null, null, null, null } }, // tahm_kench
    .{ .set = &lib.set_vanguard_shield, .casts = .{ &lib.heal_bless, &lib.shield_plant, &lib.beam_channel, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // taric
    .{ .set = &lib.set_polearm, .casts = .{ &lib.hook_cast, &lib.toss_lob, &lib.whip_lash, &lib.ground_stomp }, .channels = .{ null, null, null, null } }, // thresh
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.orb_throw, &lib.dash_blink, &lib.heal_bless, &lib.beam_channel }, .channels = .{ null, null, null, &lib.chan_beam } }, // yuumi
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.toss_lob, &lib.self_flourish, &lib.staff_raise, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // zilean
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.whip_lash, &lib.roar_buff, &lib.ground_stomp, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // amumu
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.wind_slash, &lib.shield_plant, &lib.dash_blink, &lib.leap_pounce }, .channels = .{ null, &lib.chan_shield_brace, null, null } }, // galio
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.ground_stomp, &lib.dive_burrow, &lib.toss_lob, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // maokai
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.claw_rend, &lib.roar_buff, &lib.toss_lob, &lib.sky_summon }, .channels = .{ null, null, null, &lib.chan_sky_cast } }, // nunu
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.ground_stomp, &lib.breath_roar, &lib.dash_blink, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // ornn
    .{ .set = &lib.set_beast_feral, .casts = .{ &lib.dive_burrow, &lib.shield_plant, &lib.roar_buff, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // rammus
    .{ .set = &lib.set_vanguard_shield, .casts = .{ &lib.dash_blink, &lib.overhead_slam, &lib.wind_slash, &lib.orb_throw }, .channels = .{ null, null, null, null } }, // sejuani
    .{ .set = &lib.set_katana, .casts = .{ &lib.self_flourish, &lib.staff_raise, &lib.dash_blink, &lib.sky_summon }, .channels = .{ null, null, null, &lib.chan_sky_cast } }, // shen
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.heavy_charge, &lib.roar_buff, &lib.roar_buff, &lib.dash_blink }, .channels = .{ &lib.chan_overhead_charge, null, null, null } }, // sion
    .{ .set = &lib.set_beast_feral, .casts = .{ &lib.ground_stomp, &lib.shield_plant, &lib.dash_blink, &lib.claw_rend }, .channels = .{ null, null, null, null } }, // skarner
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.whip_lash, &lib.ground_stomp, &lib.leap_pounce, &lib.ground_stomp }, .channels = .{ null, &lib.chan_bow_draw, null, null } }, // zac
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.toss_lob, &lib.roar_buff, &lib.uppercut_punch, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // drmundo
    .{ .set = &lib.set_greatsword, .casts = .{ &lib.overhead_slam, &lib.shield_plant, &lib.blade_spin, &lib.overhead_slam }, .channels = .{ null, null, &lib.chan_whirl, null } }, // garen
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.toss_lob, &lib.roar_buff, &lib.dash_blink, &lib.toss_lob }, .channels = .{ null, null, null, null } }, // gragas
    .{ .set = &lib.set_katana, .casts = .{ &lib.scissor_snip, &lib.self_flourish, &lib.dash_blink, &lib.orb_throw }, .channels = .{ null, null, null, null } }, // gwen
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.overhead_slam, &lib.leap_pounce, &lib.tether_drain, &lib.ground_stomp }, .channels = .{ null, null, null, null } }, // illaoi
    .{ .set = &lib.set_polearm, .casts = .{ &lib.katana_thrust, &lib.roar_buff, &lib.toss_lob, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // jarvan
    .{ .set = &lib.set_polearm, .casts = .{ &lib.leap_pounce, &lib.overhead_slam, &lib.blade_spin, &lib.roar_buff }, .channels = .{ null, null, &lib.chan_whirl, null } }, // jax
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.wind_slash, &lib.heal_bless, &lib.overhead_slam, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // kayle
    .{ .set = &lib.set_yordle_bouncy, .casts = .{ &lib.hook_cast, &lib.flurry_stab, &lib.dash_blink, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // kled
    .{ .set = &lib.set_polearm, .casts = .{ &lib.overhead_slam, &lib.staff_raise, &lib.sky_summon, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // nasus
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.toss_lob, &lib.roar_buff, &lib.overhead_slam, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // olaf
    .{ .set = &lib.set_vanguard_shield, .casts = .{ &lib.katana_thrust, &lib.leap_pounce, &lib.shield_plant, &lib.leap_pounce }, .channels = .{ &lib.chan_bow_draw, null, &lib.chan_shield_brace, null } }, // pantheon
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.blade_spin, &lib.overhead_slam, &lib.dash_blink, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // renekton
    .{ .set = &lib.set_vanguard_shield, .casts = .{ &lib.roar_buff, &lib.toss_lob, &lib.uppercut_punch, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // singed
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.claw_rend, &lib.roar_buff, &lib.sky_summon, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // trundle
    .{ .set = &lib.set_greatsword, .casts = .{ &lib.roar_buff, &lib.roar_buff, &lib.blade_spin, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // tryndamere
    .{ .set = &lib.set_floating_ethereal, .casts = .{ &lib.dash_blink, &lib.wind_slash, &lib.roar_buff, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // belveth
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.leap_pounce, &lib.claw_rend, &lib.roar_buff, &lib.dash_blink }, .channels = .{ null, null, &lib.chan_overhead_charge, null } }, // briar
    .{ .set = &lib.set_polearm, .casts = .{ &lib.blade_spin, &lib.roar_buff, &lib.dash_blink, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // hecarim
    .{ .set = &lib.set_polearm, .casts = .{ &lib.blade_spin, &lib.overhead_slam, &lib.dive_burrow, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // kayn
    .{ .set = &lib.set_archer_bow, .casts = .{ &lib.dash_blink, &lib.orb_throw, &lib.bow_draw, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // kindred
    .{ .set = &lib.set_martial_monk, .casts = .{ &lib.sonic_wave, &lib.dash_blink, &lib.ground_stomp, &lib.roundhouse_kick }, .channels = .{ null, null, null, null } }, // leesin
    .{ .set = &lib.set_katana, .casts = .{ &lib.dash_blink, &lib.heal_bless, &lib.self_flourish, &lib.roar_buff }, .channels = .{ null, &lib.chan_shield_brace, null, null } }, // masteryi
    .{ .set = &lib.set_assassin_dual, .casts = .{ &lib.wind_slash, &lib.self_flourish, &lib.tether_drain, &lib.dash_blink }, .channels = .{ null, null, null, null } }, // nocturne
    .{ .set = &lib.set_beast_feral, .casts = .{ &lib.claw_rend, &lib.dive_burrow, &lib.claw_rend, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // reksai
    .{ .set = &lib.set_martial_monk, .casts = .{ &lib.claw_rend, &lib.roar_buff, &lib.breath_roar, &lib.leap_pounce }, .channels = .{ null, null, null, null } }, // shyvana
    .{ .set = &lib.set_martial_monk, .casts = .{ &lib.claw_rend, &lib.shield_plant, &lib.roar_buff, &lib.roar_buff }, .channels = .{ null, null, null, null } }, // udyr
    .{ .set = &lib.set_juggernaut, .casts = .{ &lib.toss_lob, &lib.gun_barrage, &lib.dash_blink, &lib.hook_cast }, .channels = .{ null, &lib.chan_gun_barrage, null, null } }, // urgot
    .{ .set = &lib.set_martial_monk, .casts = .{ &lib.heavy_charge, &lib.uppercut_punch, &lib.uppercut_punch, &lib.dash_blink }, .channels = .{ &lib.chan_bow_draw, null, null, null } }, // vi
    .{ .set = &lib.set_beast_feral, .casts = .{ &lib.claw_rend, &lib.roar_buff, &lib.roar_buff, &lib.leap_pounce }, .channels = .{ null, null, null, &lib.chan_tether } }, // warwick
    .{ .set = &lib.set_polearm, .casts = .{ &lib.overhead_slam, &lib.self_flourish, &lib.dash_blink, &lib.blade_spin }, .channels = .{ null, null, null, &lib.chan_whirl } }, // wukong
    .{ .set = &lib.set_polearm, .casts = .{ &lib.overhead_slam, &lib.staff_raise, &lib.toss_lob, &lib.sky_summon }, .channels = .{ null, null, null, null } }, // yorick
};

pub fn setOf(k: data.HeroKind) *const rig.Set {
    return spec_table[@intFromEnum(k)].set;
}

pub fn castClip(k: data.HeroKind, slot: u8) *const rig.Clip {
    return spec_table[@intFromEnum(k)].casts[@min(slot, 3)];
}

pub fn channelPose(k: data.HeroKind, slot: u8) ?rig.Pose {
    const p = spec_table[@intFromEnum(k)].channels[@min(slot, 3)] orelse return null;
    return p.*;
}

/// Scales clip playback speed so `clip.hit` lands near the ability's sim `windup`.
pub fn clipRateFor(clip: *const rig.Clip, windup: f32) f32 {
    if (windup <= 0.04 or clip.hit <= 0.04) return 1.0;
    return std.math.clamp(clip.hit / windup, 0.45, 2.2);
}
