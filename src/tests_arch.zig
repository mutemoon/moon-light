//! Unit and integration tests for the 8 special-ability architecture pillars.
const std = @import("std");
const game = @import("sim/game.zig");
const combat = @import("sim/combat.zig");
const abilities = @import("sim/abilities.zig");
const effect = @import("sim/effect.zig");
const field = @import("sim/field.zig");
const projectile = @import("sim/projectile.zig");
const spellbook = @import("sim/spellbook.zig");
const hash = @import("sim/hash.zig");
const math = @import("math");
const data = game.data;
const Game = game.Game;
const Vec2 = math.Vec2;
const expect = std.testing.expect;
const approx = std.testing.expectApproxEqAbs;

fn at(x: f32, y: f32) Vec2 {
    return .{ .x = 7000 + (x - 53) * 100, .y = 7000 + (y - 53) * 100 };
}

fn run(g: *Game, seconds: f32) void {
    const end = g.time + seconds;
    while (g.time < end and g.winner == null) g.tick();
}

fn sandboxDuel(kind: data.HeroKind) !*Game {
    const g = try Game.create(std.testing.allocator, .{ .seed = 7, .player = kind, .sandbox = true });
    while (g.w.get(g.player, .hero).?.level < 18) g.giveXp(g.player, 1000);
    for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
    g.teleport(g.player, at(50, 53));
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0;
    g.tick();
    return g;
}

fn putFoe(g: *Game, idx: usize, p: Vec2) game.Entity {
    const e = g.heroes[1][idx];
    g.teleport(e, p);
    g.w.get(e, .attack).?.cd = 1e9;
    g.w.get(e, .buffs).?.add(.{ .kind = .stats, .stats = .{ .hp = 1e5 }, .time = 99 });
    g.tick();
    return e;
}

// ===================================================================
// 1. Sylas-style Spell Steal (Hijack)
// ===================================================================

test "arch 1: spell steal converts AP to AD on stolen darius R, clears after use, triggers warden R reassemble, and expires" {
    const g = try sandboxDuel(.ash);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = putFoe(g, 0, at(52, 53));

    // Grant AP via .stats buff and steal darius's AD true-damage R with convert_ad_to_ap = true.
    g.w.get(g.player, .buffs).?.add(.{ .kind = .stats, .stats = .{ .ap = 600 }, .time = 30 });
    g.tick();

    spellbook.stealAbility(h, 3, .darius, 3, 2, 15.0, true);
    const sp = spellbook.resolveSlot(h, 3);
    try expect(sp.is_override);
    try expect(sp.owner_kind == .darius);
    try expect(sp.origin_slot == 3);
    try expect(sp.rank == 2);
    try expect(sp.convert_ad_to_ap);

    const st = g.w.get(g.player, .stats).?.*;
    const raw_no_ap = data.hero(.darius).abilities[3].damage(2, .{ .ad = st.ad });
    const converted_dmg = spellbook.computeDamage(sp, st);
    // 600 AP * 0.6 ratio * 1.20 AD scaling = +432 true damage.
    try approx(raw_no_ap + 432.0, converted_dmg, 0.5);

    g.events.clearRetainingCapacity();
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = g.w.get(foe, .pos).?.p } });
    run(g, 0.50);

    var true_dmg_seen: f32 = 0;
    for (g.events.items) |ev| if (ev == .damage and ev.damage.dst.eql(foe) and ev.damage.dtype == .true_damage) {
        true_dmg_seen += ev.damage.amount;
    };
    try approx(converted_dmg, true_dmg_seen, 1.0);
    try expect(hp0 - g.w.get(foe, .health).?.hp > raw_no_ap + 200.0);
    // Single-use override clears after casting.
    try expect(!h.spell.overrides[3].active);
    try expect(!spellbook.resolveSlot(h, 3).is_override);
    try expect(spellbook.resolveSlot(h, 3).owner_kind == .ash);

    // Warden R stolen onto ash triggers reassemble pull-back 3s later.
    h.cd[3] = 0;
    h.mp = 300;
    g.teleport(foe, at(54, 53));
    g.tick();
    spellbook.stealAbility(h, 3, .warden, 3, 1, 15.0, true);
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = g.w.get(foe, .pos).?.p } });
    run(g, 0.70);
    try expect(!h.spell.overrides[3].active);
    try expect(h.kit.shell > 0);

    const dist_before = g.w.get(foe, .pos).?.p.dist(g.w.get(g.player, .pos).?.p);
    g.events.clearRetainingCapacity();
    run(g, 3.10);
    var saw_reassemble = false;
    for (g.events.items) |ev| if (ev == .kit and ev.kit.tag == .reassemble) {
        saw_reassemble = true;
    };
    try expect(saw_reassemble);
    try expect(h.kit.shell == 0);
    const dist_after = g.w.get(foe, .pos).?.p.dist(g.w.get(g.player, .pos).?.p);
    try expect(dist_after < dist_before - 50.0);

    // Expire timer clears unused stolen spell.
    h.cd[3] = 0;
    spellbook.stealAbility(h, 3, .darius, 3, 1, 1.0, false);
    try expect(h.spell.overrides[3].active);
    run(g, 1.10);
    try expect(!h.spell.overrides[3].active);
    try expect(spellbook.resolveSlot(h, 3).owner_kind == .ash);
}

// ===================================================================
// 2. Viego-style Corpse & Possession (Morph)
// ===================================================================

test "arch 2: corpse morph swaps kit/items/proj_speed/CDs and restores on free R, expiry, and death" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const at_comp = g.w.get(g.player, .attack).?;
    const hp_comp = g.w.get(g.player, .health).?;

    // Set distinctive original items, proj_speed, and CDs on warden.
    h.items[0] = .dorans_blade;
    at_comp.proj_speed = 900;
    h.cd = .{ 5.0, 4.0, 3.0, 0.0 };
    h.cd_max = .{ 7.0, 14.0, 13.0, 90.0 };
    hp_comp.hp = 400;

    // Kill enemy aatrox and spawn its corpse with an item.
    const foe = g.heroes[1][2]; // aatrox
    const fp = at(52, 53);
    g.teleport(foe, fp);
    g.hit(.{ .src = g.player, .dst = foe, .amount = 99999, .dtype = .true_damage });
    g.tick();
    try expect(!g.w.get(foe, .unit).?.alive);

    const corpse_items: [6]data.ItemId = .{ .eclipse, .none, .none, .none, .none, .none };
    const corpse_idx = g.fields.spawnCorpse(foe, 1, fp, .{
        .kind = .aatrox,
        .level = 6,
        .items = corpse_items,
        .max_hp = 1500,
    }, 20.0).?;

    const hp_pre_morph = hp_comp.hp;
    g.events.clearRetainingCapacity();
    try expect(spellbook.beginMorph(g, g.player, corpse_idx));

    try expect(h.spell.morph.active);
    try expect(h.kind == .aatrox);
    try expect(h.items[0] == .eclipse);
    try expect(at_comp.proj_speed == data.hero(.aatrox).projectile_speed);
    try expect(h.cd[0] == 0 and h.cd[1] == 0 and h.cd[2] == 0);
    try expect(h.spell.overrides[3].active);
    try expect(h.spell.overrides[3].origin_hero == .warden);
    try expect(h.spell.overrides[3].free_mana);
    try expect(hp_comp.hp > hp_pre_morph + 100.0);

    var saw_morph_start = false;
    for (g.events.items) |ev| if (ev == .morph and ev.morph.start and ev.morph.kind == .aatrox) {
        saw_morph_start = true;
    };
    try expect(saw_morph_start);

    // Casting Q uses possessed aatrox's kit.
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    run(g, 0.45);
    try expect(h.kit.aatrox.q_stage == 1);

    // Casting free slot 3 (original warden R) works even at 0 mana and ends morph, restoring original state.
    h.mp = 0;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = fp } });
    run(g, 0.70);
    try expect(!h.spell.morph.active);
    try expect(h.kind == .warden);
    try expect(h.items[0] == .dorans_blade);
    try expect(at_comp.proj_speed == 900);
    try expect(h.cd[0] > 4.5);
    try expect(!h.spell.overrides[3].active);

    // Second morph: verify 10s duration expiry restores original state.
    h.cd = .{ 6.0, 0, 0, 0 };
    h.cd_max = .{ 7.0, 14.0, 13.0, 90.0 };
    const corpse2 = g.fields.spawnCorpse(g.heroes[1][3], 1, fp, .{
        .kind = .riven,
        .level = 6,
        .items = .{ .heartsteel, .none, .none, .none, .none, .none },
        .max_hp = 1200,
    }, 20.0).?;
    try expect(spellbook.beginMorph(g, g.player, corpse2));
    try expect(h.kind == .riven);
    try expect(h.items[0] == .heartsteel);
    run(g, 10.10);
    try expect(!h.spell.morph.active);
    try expect(h.kind == .warden);
    try expect(h.items[0] == .dorans_blade);
    try expect(at_comp.proj_speed == 900);
    try approx(@as(f32, 6.0), h.cd[0], 0.25);
    try expect(!h.spell.overrides[3].active);

    // Third morph: verify dying while morphed restores original state.
    const killer = putFoe(g, 0, at(53, 53));
    const corpse3 = g.fields.spawnCorpse(g.heroes[1][1], 1, fp, .{
        .kind = .ash,
        .level = 6,
        .items = .{ .eclipse, .none, .none, .none, .none, .none },
        .max_hp = 1200,
    }, 20.0).?;
    try expect(spellbook.beginMorph(g, g.player, corpse3));
    try expect(h.kind == .ash);
    g.hit(.{ .src = killer, .dst = g.player, .amount = 99999, .dtype = .true_damage });
    g.tick();
    try expect(!g.w.get(g.player, .unit).?.alive);
    try expect(!h.spell.morph.active);
    try expect(h.kind == .warden);
    try expect(h.items[0] == .dorans_blade);
    try expect(at_comp.proj_speed == 900);
    try expect(!h.spell.overrides[3].active);
}

// ===================================================================
// 3. Jayce-style 8-Ability Multi-Form
// ===================================================================

test "arch 3: toggleForm swaps form, cooldown arrays, decays alt_cd while transformed, and FormMod/alt_abilities types" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;

    // Put form 0 slot 0 on a 6s CD.
    h.cd[0] = 6.0;
    h.cd_max[0] = 6.0;
    h.spell.alt_cd[1] = 2.5;
    h.spell.alt_cd_max[1] = 8.0;

    g.events.clearRetainingCapacity();
    spellbook.toggleForm(g, g.player);
    try expect(h.spell.form == 1);
    try approx(@as(f32, 2.5), h.cd[1], 0.001);
    try approx(@as(f32, 8.0), h.cd_max[1], 0.001);
    try approx(@as(f32, 6.0), h.spell.alt_cd[0], 0.001);
    try approx(@as(f32, 6.0), h.spell.alt_cd_max[0], 0.001);

    var saw_swap = false;
    for (g.events.items) |ev| if (ev == .form_swap and ev.form_swap.form == 1) {
        saw_swap = true;
    };
    try expect(saw_swap);

    // Tick 3 seconds in form 1: alt_cd[0] must tick down too.
    run(g, 3.0);
    try approx(@as(f32, 3.0), h.spell.alt_cd[0], 0.12);

    // Toggle back to form 0: h.cd[0] is ~3s.
    spellbook.toggleForm(g, g.player);
    try expect(h.spell.form == 0);
    try approx(@as(f32, 3.0), h.cd[0], 0.12);
    try approx(@as(f32, 6.0), h.cd_max[0], 0.001);

    // Verify HeroDef alt_abilities / alt_form layout and spellbook form helpers on single-form fallback.
    const form_mod: data.FormMod = .{
        .range_delta = 350,
        .proj_speed = 1600,
        .stats = .{ .ad = 25, .armor = 15 },
    };
    var dual_def = data.hero(.warden).*;
    dual_def.alt_abilities = dual_def.abilities;
    dual_def.alt_form = form_mod;
    try expect(dual_def.alt_abilities != null);
    try expect(dual_def.alt_form.?.range_delta == 350);
    try expect(dual_def.alt_form.?.proj_speed == 1600);
    try expect(dual_def.alt_form.?.stats.ad == 25);

    h.spell.form = 1;
    const sp_fallback = spellbook.resolveSlot(h, 0);
    try expect(sp_fallback.def == &data.hero(.warden).abilities[0]);
    try expect(spellbook.activeRangeDelta(h) == 0);
    try expect(spellbook.activeFormStats(h).ad == 0);
}

// ===================================================================
// 4. Yasuo Wind Wall (.block_proj) & Braum Shield (.intercept_first_proj)
// ===================================================================

test "arch 4: wind wall blocks enemy linear/homing projectiles while passing allied projectiles" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const foe = putFoe(g, 0, at(55, 53));
    const p_pos = g.w.get(g.player, .pos).?.p;
    const f_pos = g.w.get(foe, .pos).?.p;

    // Wall normal points east (dir_angle = 0), so segment spans north-south between player and foe.
    _ = g.fields.spawnWindWall(g.player, 0, at(52.5, 53), 0, 250, 4.0);

    const p_hp0 = g.w.get(g.player, .health).?.hp;
    const f_hp0 = g.w.get(foe, .health).?.hp;

    _ = projectile.spawnLinear(g, .{
        .src = foe,
        .team = 1,
        .start = f_pos.add(.{ .x = -50, .y = 0 }),
        .dir = .{ .x = -1, .y = 0 },
        .speed = 1200,
        .range = 800,
        .width = 40,
        .dmg = 200,
        .dtype = .true_damage,
    });
    _ = projectile.spawnHoming(g, .{
        .src = foe,
        .team = 1,
        .start = f_pos.add(.{ .x = -50, .y = 20 }),
        .target = g.player,
        .speed = 1200,
        .dmg = 200,
        .dtype = .true_damage,
    });
    // Allied projectile crossing the same wall from player toward foe must NOT be blocked.
    _ = projectile.spawnLinear(g, .{
        .src = g.player,
        .team = 0,
        .start = p_pos.add(.{ .x = 50, .y = 0 }),
        .dir = .{ .x = 1, .y = 0 },
        .speed = 1200,
        .range = 800,
        .width = 40,
        .dmg = 150,
        .dtype = .true_damage,
    });

    g.events.clearRetainingCapacity();
    run(g, 0.70);

    var block_events: u32 = 0;
    for (g.events.items) |ev| if (ev == .proj_interact and ev.proj_interact.kind == .block) {
        block_events += 1;
    };
    try expect(block_events == 2);
    try expect(g.w.get(g.player, .health).?.hp >= p_hp0);
    try approx(f_hp0 - 150.0, g.w.get(foe, .health).?.hp, 5.0);
}

test "arch 4: braum shield follows owner, absorbs first projectile for 0 dmg, and reduces second to 0.65x" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const foe = putFoe(g, 0, at(55, 53));
    const p_pos0 = g.w.get(g.player, .pos).?.p;

    const shield_idx = g.fields.spawnShieldWall(g.player, 0, p_pos0, 0, 200, 5.0).?;
    const wall_y0 = (g.fields.list[shield_idx].p.y + g.fields.list[shield_idx].p2.y) * 0.5;

    // Move owner north and verify shield follows.
    g.command(g.player, .{ .move = at(50, 56) });
    run(g, 0.40);
    const p_pos1 = g.w.get(g.player, .pos).?.p;
    try expect(p_pos1.y > p_pos0.y + 50.0);
    const wall_y1 = (g.fields.list[shield_idx].p.y + g.fields.list[shield_idx].p2.y) * 0.5;
    try approx(p_pos1.y, wall_y1, 1.0);
    try expect(wall_y1 > wall_y0 + 50.0);

    g.command(g.player, .stop);
    g.teleport(foe, p_pos1.add(.{ .x = 400, .y = 0 }));
    g.tick();

    // Freeze regen effect by comparing exact damage events + HP.
    const f_pos = g.w.get(foe, .pos).?.p;
    const hp_before_1 = g.w.get(g.player, .health).?.hp;
    g.events.clearRetainingCapacity();
    _ = projectile.spawnLinear(g, .{
        .src = foe,
        .team = 1,
        .start = f_pos.add(.{ .x = -50, .y = 0 }),
        .dir = .{ .x = -1, .y = 0 },
        .speed = 1500,
        .range = 600,
        .width = 40,
        .dmg = 100,
        .dtype = .true_damage,
    });
    run(g, 0.35);

    var intercept_1: u32 = 0;
    var dmg_1: f32 = 0;
    for (g.events.items) |ev| {
        if (ev == .proj_interact and ev.proj_interact.kind == .intercept) intercept_1 += 1;
        if (ev == .damage and ev.damage.dst.eql(g.player)) dmg_1 += ev.damage.amount;
    }
    try expect(intercept_1 == 1);
    try expect(dmg_1 == 0);
    try expect(g.w.get(g.player, .health).?.hp >= hp_before_1);

    // Second projectile deals 65% reduced damage (0.65x).
    g.events.clearRetainingCapacity();
    _ = projectile.spawnLinear(g, .{
        .src = foe,
        .team = 1,
        .start = f_pos.add(.{ .x = -50, .y = 0 }),
        .dir = .{ .x = -1, .y = 0 },
        .speed = 1500,
        .range = 600,
        .width = 40,
        .dmg = 100,
        .dtype = .true_damage,
    });
    run(g, 0.35);

    var intercept_2: u32 = 0;
    var dmg_2: f32 = 0;
    for (g.events.items) |ev| {
        if (ev == .proj_interact and ev.proj_interact.kind == .intercept) intercept_2 += 1;
        if (ev == .damage and ev.damage.dst.eql(g.player)) dmg_2 += ev.damage.amount;
    }
    try expect(intercept_2 == 1);
    try approx(@as(f32, 65.0), dmg_2, 0.5);
}

// ===================================================================
// 5. Mel Rebuttal (.reflect_proj)
// ===================================================================

const reflect_stun_ability: data.Ability = .{
    .name = "test_reflect_stun",
    .desc = "",
    .kind = .bolt,
    .style = .cleave,
    .cd = 5,
    .mana = 0,
    .dmg = 100,
    .dtype = .true_damage,
    .cc = .stun,
    .cc_amt = 1,
    .cc_dur = 1.0,
};

test "arch 5: reflect field rebounds linear CC skillshot and homing projectile with 1.25x damage and stun" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const foe = putFoe(g, 0, at(55, 53));
    const p_pos = g.w.get(g.player, .pos).?.p;
    const f_pos = g.w.get(foe, .pos).?.p;

    _ = g.fields.spawnReflectField(g.player, 0, p_pos, 150, 4.0, 1.25);

    const p_hp0 = g.w.get(g.player, .health).?.hp;
    g.events.clearRetainingCapacity();

    const lin = projectile.spawnLinear(g, .{
        .src = foe,
        .team = 1,
        .start = f_pos.add(.{ .x = -50, .y = 0 }),
        .dir = .{ .x = -1, .y = 0 },
        .speed = 1500,
        .range = 900,
        .width = 40,
        .dmg = 100,
        .dtype = .true_damage,
        .ability = &reflect_stun_ability,
    });
    const hom = projectile.spawnHoming(g, .{
        .src = foe,
        .team = 1,
        .start = f_pos.add(.{ .x = -50, .y = 20 }),
        .target = g.player,
        .speed = 1500,
        .dmg = 80,
        .dtype = .true_damage,
    });

    // Advance until both projectiles enter the reflect field and flip ownership.
    var both_reflected = false;
    for (0..30) |_| {
        g.tick();
        const pl = g.w.get(lin, .proj);
        const ph = g.w.get(hom, .proj);
        if (pl != null and ph != null and pl.?.reflected and ph.?.reflected) {
            try expect(pl.?.team == 0 and pl.?.src.eql(g.player));
            try expect(ph.?.team == 0 and ph.?.src.eql(g.player));
            try expect(ph.?.target.eql(foe));
            both_reflected = true;
            break;
        }
    }
    try expect(both_reflected);

    // Continue until reflected projectiles strike the original enemy caster.
    run(g, 0.70);

    var reflect_events: u32 = 0;
    var foe_true_dmg: f32 = 0;
    for (g.events.items) |ev| {
        if (ev == .proj_interact and ev.proj_interact.kind == .reflect) reflect_events += 1;
        if (ev == .damage and ev.damage.dst.eql(foe) and ev.damage.dtype == .true_damage) {
            foe_true_dmg += ev.damage.amount;
        }
    }
    try expect(reflect_events == 2);
    try expect(g.w.get(g.player, .health).?.hp >= p_hp0);
    // (100 + 80) * 1.25 = 225 true damage.
    try approx(@as(f32, 225.0), foe_true_dmg, 1.0);
    try expect(g.w.get(foe, .buffs).?.has(.stun));
}

// ===================================================================
// 6. Boomerang & Orbit Projectiles
// ===================================================================

test "arch 6: boomerang hits once outbound (magic), tracks moved caster back, hits again (true), and despawns" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const foe = putFoe(g, 0, at(53, 53)); // 300 units east of player at(50, 53)
    const p_pos = g.w.get(g.player, .pos).?.p;

    const b_proj = projectile.spawnBoomerang(g, .{
        .src = g.player,
        .team = 0,
        .start = p_pos,
        .dir = .{ .x = 1, .y = 0 },
        .speed = 1200,
        .range = 600,
        .width = 50,
        .dmg = 100,
        .return_dmg = 150,
        .dtype = .magic,
        .return_dtype = .true_damage,
    });

    // Outbound leg: crosses foe once.
    g.events.clearRetainingCapacity();
    run(g, 0.35);
    var magic_hits: u32 = 0;
    for (g.events.items) |ev| if (ev == .damage and ev.damage.dst.eql(foe) and ev.damage.dtype == .magic) {
        magic_hits += 1;
    };
    try expect(magic_hits == 1);
    try expect(g.w.get(b_proj, .proj).?.mode == .boomerang_out);

    // Move caster to a new position before return; return leg tracks new position through foe.
    g.teleport(g.player, at(49, 53.5));
    g.events.clearRetainingCapacity();
    run(g, 1.0);

    var true_hits: u32 = 0;
    var true_amt: f32 = 0;
    for (g.events.items) |ev| if (ev == .damage and ev.damage.dst.eql(foe) and ev.damage.dtype == .true_damage) {
        true_hits += 1;
        true_amt += ev.damage.amount;
    };
    try expect(true_hits == 1);
    try approx(@as(f32, 150.0), true_amt, 0.5);
    try expect(!g.w.has(b_proj, .proj));
}

test "arch 6: orbit projectile revolves around caster, acquires nearby enemy, transitions to homing, and hits" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const foe = putFoe(g, 0, at(70, 53)); // far outside acquisition range

    const orb = projectile.spawnOrbit(g, .{
        .src = g.player,
        .team = 0,
        .angle = 0,
        .radius = 140,
        .orbit_speed = 4.0,
        .ttl = 3.0,
        .fly_speed = 1400,
        .dmg = 120,
        .dtype = .magic,
    });

    run(g, 0.20);
    const orb_p = g.w.get(orb, .proj).?;
    try expect(orb_p.mode == .orbit);
    try expect(orb_p.orbit_angle > 0.5);

    // Move enemy hero within 550 acquisition range.
    g.teleport(foe, at(53, 53)); // 300 units away
    g.tick();
    try expect(g.w.get(orb, .proj).?.mode == .homing);
    try expect(g.w.get(orb, .proj).?.target.eql(foe));

    g.events.clearRetainingCapacity();
    run(g, 0.50);
    var hit_seen = false;
    for (g.events.items) |ev| if (ev == .damage and ev.damage.dst.eql(foe) and ev.damage.dtype == .magic) {
        hit_seen = true;
    };
    try expect(hit_seen);
    try expect(!g.w.has(orb, .proj));
}

// ===================================================================
// 7. Expanded CC & Status Taxonomy
// ===================================================================

test "arch 7: silence, disarm, blind, and grounded enforcement" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = putFoe(g, 0, at(51, 53));
    const pb = g.w.get(g.player, .buffs).?;

    // .silence: blocks abilities.cast, allows .move.
    try expect(effect.applyCc(g, foe, g.player, .silence, 1.5, 0));
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = g.w.get(foe, .pos).?.p } });
    try expect(h.cast.slot >= 4 and h.cd[0] == 0);
    const p_sil0 = g.w.get(g.player, .pos).?.p;
    g.command(g.player, .{ .move = at(50, 55) });
    run(g, 0.25);
    try expect(g.w.get(g.player, .pos).?.p.dist(p_sil0) > 30.0);
    pb.* = .{};
    g.command(g.player, .stop);
    g.teleport(g.player, at(50, 53));
    g.tick();

    // .disarm: blocks basic attack damage, allows .move.
    try expect(effect.applyCc(g, foe, g.player, .disarm, 1.5, 0));
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .attack = foe });
    run(g, 0.50);
    try expect(g.w.get(foe, .health).?.hp >= foe_hp0);
    const p_dis0 = g.w.get(g.player, .pos).?.p;
    g.command(g.player, .{ .move = at(50, 55) });
    run(g, 0.25);
    try expect(g.w.get(g.player, .pos).?.p.dist(p_dis0) > 30.0);
    pb.* = .{};
    g.command(g.player, .stop);
    g.teleport(g.player, at(50, 53));
    g.tick();

    // .blind: attack swings but misses (0 damage).
    try expect(effect.applyCc(g, foe, g.player, .blind, 1.5, 0));
    g.w.get(g.player, .attack).?.cd = 0;
    const foe_hp1 = g.w.get(foe, .health).?.hp;
    g.events.clearRetainingCapacity();
    g.command(g.player, .{ .attack = foe });
    run(g, 0.50);
    for (g.events.items) |ev| try expect(!(ev == .damage and ev.damage.dst.eql(foe)));
    try expect(g.w.get(foe, .health).?.hp >= foe_hp1);
    pb.* = .{};
    g.command(g.player, .stop);

    // .grounded: blocks .blink and .dash ability (warden E), allows .move.
    try expect(effect.applyCc(g, foe, g.player, .grounded, 1.5, 0));
    const p_gnd0 = g.w.get(g.player, .pos).?.p;
    g.command(g.player, .{ .blink = at(53, 53) });
    try expect(g.w.get(g.player, .pos).?.p.dist(p_gnd0) < 1.0);
    try expect(h.blink_cd == 0);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = at(53, 53) } });
    try expect(h.cast.slot >= 4 and h.cd[2] == 0);
    g.command(g.player, .{ .move = at(50, 55) });
    run(g, 0.25);
    try expect(g.w.get(g.player, .pos).?.p.dist(p_gnd0) > 30.0);
}

test "arch 7: fear, charm, taunt forced movement and targeting" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const foe = putFoe(g, 0, at(54, 53));
    const pb = g.w.get(g.player, .buffs).?;

    // .fear: walks AWAY from src.
    const d_fear0 = g.w.get(g.player, .pos).?.p.dist(g.w.get(foe, .pos).?.p);
    try expect(effect.applyCc(g, foe, g.player, .fear, 0.8, 0));
    run(g, 0.40);
    try expect(g.w.get(g.player, .pos).?.p.dist(g.w.get(foe, .pos).?.p) > d_fear0 + 30.0);
    pb.* = .{};

    // .charm: walks TOWARD src.
    g.teleport(g.player, at(50, 53));
    g.tick();
    const d_charm0 = g.w.get(g.player, .pos).?.p.dist(g.w.get(foe, .pos).?.p);
    try expect(effect.applyCc(g, foe, g.player, .charm, 0.8, 0));
    run(g, 0.40);
    try expect(g.w.get(g.player, .pos).?.p.dist(g.w.get(foe, .pos).?.p) < d_charm0 - 30.0);
    pb.* = .{};

    // .taunt: forces unit to attack src even when idle.
    g.teleport(g.player, at(53, 53)); // 100 units from foe at(54, 53)
    g.tick();
    g.w.get(g.player, .attack).?.cd = 0;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    try expect(effect.applyCc(g, foe, g.player, .taunt, 1.0, 0));
    run(g, 0.60);
    try expect(g.w.get(foe, .health).?.hp < foe_hp0);
}

test "arch 7: knockup/suppress ignore tenacity & cancel dashes; spell_shield & unstoppable immunities" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = putFoe(g, 0, at(54, 53));
    const pb = g.w.get(g.player, .buffs).?;
    const pm = g.w.get(g.player, .mover).?;

    // Equip high-tenacity items: merc_treads (30%) + steraks_gage (20%) => 44% tenacity.
    h.items[0] = .merc_treads;
    h.items[1] = .steraks_gage;

    try expect(effect.applyCc(g, foe, g.player, .stun, 1.0, 0));
    var stun_t: f32 = 0;
    for (pb.list) |x| if (x.kind == .stun) {
        stun_t = x.time;
    };
    try approx(@as(f32, 0.56), stun_t, 0.01);
    pb.* = .{};

    // .knockup ignores tenacity and cancels an active dash.
    try expect(effect.dashUnit(g, g.player, .{ .cursor = at(56, 53), .range = 500, .speed = 600 }));
    try expect(pm.dash_t > 0.3);
    try expect(effect.applyCc(g, foe, g.player, .knockup, 1.0, 0));
    var ku_t: f32 = 0;
    for (pb.list) |x| if (x.kind == .knockup) {
        ku_t = x.time;
    };
    try approx(@as(f32, 1.0), ku_t, 0.01);
    g.tick();
    try expect(pm.dash_t == 0);
    pb.* = .{};

    // .suppress ignores tenacity and cancels an active dash.
    g.teleport(g.player, at(50, 53));
    g.tick();
    try expect(effect.dashUnit(g, g.player, .{ .cursor = at(56, 53), .range = 500, .speed = 600 }));
    try expect(pm.dash_t > 0.3);
    try expect(effect.applyCc(g, foe, g.player, .suppress, 1.0, 0));
    var sup_t: f32 = 0;
    for (pb.list) |x| if (x.kind == .suppress) {
        sup_t = x.time;
    };
    try approx(@as(f32, 1.0), sup_t, 0.01);
    g.tick();
    try expect(pm.dash_t == 0);
    pb.* = .{};

    // .spell_shield absorbs one applyCc call, then subsequent CC lands.
    pb.add(.{ .kind = .spell_shield, .time = 5.0 });
    try expect(!effect.applyCc(g, foe, g.player, .stun, 1.0, 0));
    try expect(!pb.has(.stun));
    try expect(!pb.has(.spell_shield));
    try expect(effect.applyCc(g, foe, g.player, .stun, 1.0, 0));
    try expect(pb.has(.stun));
    pb.* = .{};

    // .unstoppable ignores applyCc and displaceUnit.
    pb.add(.{ .kind = .unstoppable, .time = 5.0 });
    try expect(!effect.applyCc(g, foe, g.player, .stun, 1.0, 0));
    try expect(!pb.has(.stun));
    effect.displaceUnit(g, g.player, g.w.get(foe, .pos).?.p, 300);
    try expect(pm.dash_t == 0);
}

// ===================================================================
// 8. Determinism & Save/Load Snapshot Round-Trip
// ===================================================================

test "arch 8: save/load round-trip preserves hash immediately and after 30 ticks with active arch state" {
    const g = try sandboxDuel(.warden);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const p_pos = g.w.get(g.player, .pos).?.p;

    // Populate wind wall, reflect field, corpse, boomerang projectile, stolen spell override, and morph.
    _ = g.fields.spawnWindWall(g.player, 0, at(52, 53), 0, 200, 5.0);
    _ = g.fields.spawnReflectField(g.player, 0, p_pos, 150, 5.0, 1.25);
    const corpse_idx = g.fields.spawnCorpse(g.heroes[1][2], 1, at(53, 53), .{
        .kind = .aatrox,
        .level = 5,
        .items = .{ .eclipse, .none, .none, .none, .none, .none },
        .max_hp = 1400,
    }, 15.0).?;
    _ = projectile.spawnBoomerang(g, .{
        .src = g.player,
        .team = 0,
        .start = p_pos,
        .dir = .{ .x = 1, .y = 0 },
        .speed = 1100,
        .range = 600,
        .width = 45,
        .dmg = 90,
        .return_dmg = 120,
    });
    spellbook.stealAbility(h, 2, .darius, 3, 2, 12.0, true);
    try expect(spellbook.beginMorph(g, g.player, corpse_idx));

    var snap: std.ArrayList(u8) = .empty;
    defer snap.deinit(std.testing.allocator);
    try g.save(std.testing.allocator, &snap);

    const g2 = try Game.create(std.testing.allocator, .{ .seed = 99, .sandbox = true });
    defer g2.destroy();
    g2.load(snap.items);

    try expect(hash.of(g) == hash.of(g2));
    for (0..30) |_| {
        g.tick();
        g2.tick();
    }
    try expect(hash.of(g) == hash.of(g2));
}
