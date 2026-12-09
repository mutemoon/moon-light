//! Bot ability combos, retreat tools and waveclear casts per hero kit.
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const kits = @import("kits.zig");
const common = @import("heroes/common.zig");
const kit_api = @import("kit_api.zig");

const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;

pub fn combo(ctx: kit_api.AiCtx) bool {
    const g = ctx.g;
    const h = ctx.h;
    const st = ctx.st;
    const p = ctx.p;
    const a = ctx.a;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    if (kits.aiCombo(ctx)) |handled| return handled;
    if (@intFromEnum(h.kind) >= data.core_hero_count) return common.standardAiCombo(ctx);
    const my_hp = g.w.get(ctx.e, .health).?;
    switch (a.style) {
        .vault => if (dist > st.range + 150 and dist < 900 and kits.ash.wallAhead(g, p, tp, a.range) != null) return ctx.cast(tp),
        .grove => if (dist < a.range * 1.5) {
            grove(g, ctx.e, p, tp.add(vel.mul(0.5)));
            return true;
        },
        .pyre_q => if (dist < 600) return ctx.cast(tp.add(vel.mul(0.25))),
        .pyre_e => if (dist > st.range + 60 and dist < 560) return ctx.cast(tp),
        .pyre_r => if (dist < 620 and my_hp.hp < my_hp.max * 0.75) return ctx.cast(tp),
        .shard_q => if (dist < 350) return ctx.cast(tp.add(vel.mul(0.15))),
        .shard_w => if (dist < a.radius) return ctx.cast(tp),
        .shard_e => if (dist > st.range + 40 and dist < 420) return ctx.cast(tp),
        .shard_r => if ((h.kit.shard.ult_t <= 0 and dist < 550 and my_hp.hp < my_hp.max * 0.85) or (h.kit.shard.ult_t > 0 and dist < a.range * 0.85 and ehp.hp < ehp.max * 0.45)) return ctx.cast(tp),
        .glint_q => if (dist < a.range + 180) return ctx.cast(tp),
        .glint_w => if (dist < 650 and my_hp.hp < my_hp.max * 0.65) return ctx.cast(tp),
        .glint_e => if (dist < st.range + 150) return ctx.cast(tp),
        .glint_r => if (dist < a.range and ehp.hp > ehp.max * 0.25) return ctx.cast(tp),
        .plume_q => if (dist < a.range) return ctx.cast(tp),
        .plume_w => if ((h.kit.plume.w_t <= 0 and dist < 500 and my_hp.hp < my_hp.max * 0.55) or (h.kit.plume.w_t > 0 and data.plume.w_max_hold - h.kit.plume.w_t >= 0.45)) return ctx.cast(tp),
        .plume_e => if (dist < a.range * 0.85) {
            const d = tp.sub(p).norm();
            const off = if (h.kit.plume.e1_t <= 0) tp.add(d.mul(160)) else p.add(d.mul(80));
            return ctx.cast(off);
        },
        .cord_q => if (dist < st.range + 150) return ctx.cast(tp),
        .cord_w => if (dist < a.range and dist > 200) return ctx.cast(tp),
        .cord_e => if (h.kit.cord.e_wall_t > 0) {
            return ctx.cast(tp);
        } else if (dist > st.range + 120 and dist < 900 and kits.ash.wallAhead(g, p, tp, a.range) != null) {
            return ctx.cast(tp);
        },
        .cord_r => if (dist < a.range) return ctx.cast(tp),
        .grit_q => if (dist < a.radius) return ctx.cast(tp),
        .grit_w => if (dist < 320) return ctx.cast(tp),
        .grit_e => if (dist < a.range) return ctx.cast(tp),
        .grit_r => if (dist < a.range and (ehp.hp < ehp.max * 0.45 or h.kit.grit.r_win > 0)) return ctx.cast(tp),
        .soot_q => if (dist < a.range * 0.9) return ctx.cast(tp.add(vel.mul(0.25))),
        .soot_w => if ((h.kit.soot.w_shield_t <= 0 and dist < 450 and my_hp.hp < my_hp.max * 0.75) or (h.kit.soot.w_shield_t > 0 and my_hp.hp < my_hp.max * 0.55 and h.kit.soot.w_shield_t < 3.0)) return ctx.cast(p),
        .soot_e => if (dist < a.range * 0.9) return ctx.cast(tp),
        .soot_r => if (dist < a.range) return ctx.cast(tp),
        .storm_q => if (dist < 600) return ctx.cast(tp),
        .storm_w => if (dist < a.range) return ctx.cast(tp),
        .storm_e => if (dist < a.range * 0.8) return ctx.cast(tp.add(vel.mul(0.8))),
        .storm_r => if (dist < a.range + 200) return ctx.cast(tp),
        .brawl_q => if (dist < 600) return ctx.cast(tp),
        .brawl_w => if (dist < a.range * 0.85 and (h.kit.brawl.grit > my_hp.max * 0.12 or my_hp.hp < my_hp.max * 0.45)) return ctx.cast(tp),
        .brawl_e => if (dist < a.range) return ctx.cast(tp),
        .brawl_r => if (dist < a.range) return ctx.cast(tp),
        else => if (dist < a.radius) return ctx.cast(p),
    }
    return false;
}

/// 隙's R: a zigzag through the target, the heavy last leg ending on it.
fn grove(g: *Game, e: Entity, p: Vec2, t: Vec2) void {
    const d = t.sub(p).norm();
    const side = Vec2.init(-d.y, d.x);
    for ([_]Vec2{ t.add(d.mul(180)).add(side.mul(220)), t.sub(side.mul(260)), t }) |at| g.command(e, .{ .cast = .{ .slot = 3, .at = at } });
}

pub fn defensive(g: *Game, e: Entity, h: *comp.Hero, p: Vec2, home: Vec2, hero_d: f32, slot: u8, a: *const data.Ability) bool {
    const away = p.add(home.sub(p).norm().mul(@max(a.range, 300)));
    switch (a.style) {
        .vault, .cord_e => {
            if (kits.ash.wallAhead(g, p, away, a.range) != null or (h.kind == .cord and h.kit.cord.e_wall_t > 0)) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = away } });
                return true;
            }
        },
        .pyre_e, .shard_e, .glint_q, .storm_q, .brawl_q => {
            g.command(e, .{ .cast = .{ .slot = slot, .at = away } });
            return true;
        },
        .glint_w, .plume_w, .soot_w, .brawl_w => if (hero_d < 700) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = away } });
            return true;
        },
        else => {},
    }
    return false;
}

pub fn farmCast(g: *Game, e: Entity, h: *comp.Hero, p: Vec2, minion: Entity) void {
    const a = &data.hero(h.kind).abilities[0];
    const mp = g.w.get(minion, .pos).?.p;
    const d = mp.dist(p);
    const max_r = if (a.range > 0) a.range else if (a.radius > 0) a.radius else 320;
    if (h.rank[0] >= 2 and abilities.ready(h, 0) and d < max_r) {
        g.command(e, .{ .cast = .{ .slot = 0, .at = mp } });
    }
}
