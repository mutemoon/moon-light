//! 磐 (Warden) signature kit: 负岳裂痕蓄势、磐壁化盾、镇岳阵外扩归体。
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const effect = @import("effect.zig");
const kit_api = @import("kit_api.zig");

const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const Ability = data.Ability;
const dt = types.dt;

pub const shell_time: f32 = 3;

/// Cracks a warden can hold.
pub fn crackCap(max_hp: f32) f32 {
    return max_hp * 0.4;
}

/// 0..1, drives the glowing seams on the model.
pub fn crackFraction(h: *const comp.Hero, max_hp: f32) f32 {
    if (h.kit.shell > 0) return 0.5;
    return std.math.clamp(h.kit.cracks / crackCap(max_hp), 0, 1);
}

/// Shield granted on top of the base; spends all cracks.
pub fn mend(h: *comp.Hero) f32 {
    const v = h.kit.cracks;
    h.kit.cracks = 0;
    return v;
}

pub fn bonusDamage(h: *const comp.Hero, a: *const Ability) f32 {
    return switch (a.style) {
        .cleave => h.kit.cracks * 0.25,
        .sunder => h.kit.cracks * 0.6,
        else => 0,
    };
}

pub fn onHurt(h: *comp.Hero, max_hp: f32, dealt: f32, _: data.DamageType) void {
    h.kit.cracks = @min(crackCap(max_hp), h.kit.cracks + dealt * 0.4);
}

pub fn tickShell(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.shell > 0) {
        h.kit.shell -= dt;
        if (h.kit.shell <= 0) reassemble(g, e);
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const hp = g.w.get(e, .health).?;
    if (g.time - hp.last_hit > 5) h.kit.cracks = @max(0, h.kit.cracks - hp.max * 0.06 * dt);
    tickShell(g, e, h);
}

pub fn special(ctx: kit_api.CastCtx) void {
    if (ctx.spell.def.style == .sunder) sunder(ctx.g, ctx.e, ctx.spell.def, ctx.dmg);
}

/// R: burst the shell outward; it comes back `shell_time` later.
pub fn sunder(g: *Game, e: Entity, a: *const Ability, dmg: f32) void {
    const h = g.w.get(e, .hero).?;
    const p = g.w.get(e, .pos).?.p;
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = a.radius, .a = a, .src = e } });
    abilities.circle(g, e, g.w.get(e, .unit).?.team, p, a.radius, a, dmg, 0);
    h.kit.shell = shell_time;
    g.w.get(e, .buffs).?.add(.{ .kind = .ms, .value = 0.25, .time = shell_time });
}

fn reassemble(g: *Game, e: Entity) void {
    const h = g.w.get(e, .hero).?;
    const hp = g.w.get(e, .health).?;
    const a = &data.hero(.warden).abilities[3];
    const p = g.w.get(e, .pos).?.p;
    h.kit.shell = 0;
    var heroes: f32 = 0;
    for (g.heroes[1 - g.w.get(e, .unit).?.team]) |x| if (g.aliveUnit(x) != null and g.w.get(x, .pos).?.p.dist(p) < a.radius + 60) {
        heroes += 1;
    };
    const r_rank = @max(1, h.rank[3]);
    abilities.circle(g, e, g.w.get(e, .unit).?.team, p, a.radius, a, a.damage(r_rank, g.w.get(e, .stats).?.*) * 0.5, -250);
    _ = effect.healUnit(g, e, e, h.kit.cracks * 0.5 + hp.max * 0.06 * heroes);
    h.kit.cracks = 0;
    g.emit(.{ .kit = .{ .src = e, .tag = .reassemble, .p = p } });
}
