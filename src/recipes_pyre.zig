//! 炽 (Pyre): 裂斩三段重波与甜区爆裂、缚链束缚圈与拉回、掠步红影、焚躯炎域。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const style = @import("style.zig");
const data = game.data;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;
const hue = style.hue[@intFromEnum(data.HeroKind.pyre)];
const gold = style.gold;
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}
fn mm(x: f32) f32 {
    return x * toM;
}

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    v.anims.get(c.src).play(anim.clips(.pyre).casts[c.slot]);
    const p = wm(c.p);
    const tc = state.color(if (g.w.get(c.src, .unit)) |u| u.team else 0);
    switch (c.a.style) {
        .pyre_q => {
            const h = g.w.get(c.src, .hero) orelse return;
            const stage = h.kit.pyre.q_stage;
            const dir = Vec2.fromAngle(c.dir);
            if (stage == 0) {
                v.mark(.{ .p = p.add(dir.mul(3.12)), .r = 3.12, .ry = 0.90, .dur = 0.35, .col = tc, .a = 0.45, .kind = .strip, .rot = c.dir, .add = 0 });
                v.mark(.{ .p = p.add(dir.mul(5.25)), .r = 1.0, .ry = 0.90, .dur = 0.35, .col = hue, .a = 0.65, .kind = .strip, .rot = c.dir, .add = 1 });
            } else if (stage == 1) {
                v.mark(.{ .p = p.add(dir.mul(2.5)), .r = 2.5, .ry = 2.4, .dur = 0.35, .col = tc, .a = 0.45, .kind = .cone, .rot = c.dir, .param = 0.55, .add = 0 });
                v.mark(.{ .p = p.add(dir.mul(4.1)), .r = 0.85, .ry = 2.4, .dur = 0.35, .col = hue, .a = 0.65, .kind = .strip, .rot = c.dir, .add = 1 });
            } else {
                const center = p.add(dir.mul(2.0));
                v.mark(.{ .p = center, .r = 3.0, .ry = 0, .dur = 0.35, .col = tc, .a = 0.45, .kind = .ring, .add = 0 });
                v.mark(.{ .p = center, .r = 1.4, .ry = 0, .dur = 0.35, .col = hue, .a = 0.65, .kind = .ring, .add = 1 });
            }
            v.emit(.{ .kind = .spark, .n = 8, .p = at(p.add(dir.mul(0.8)), 1.4), .jitter = 0.3, .up = 1.2, .speed = .{ 1, 3 }, .life = .{ 0.25, 0.4 }, .s0 = 0.04, .col = k3(hue, 2.0) });
        },
        .pyre_w => {
            v.halo(at(p, 1.0), 0.75, k3(hue, 1.5), 0.22);
            v.emit(.{ .kind = .spark, .n = 6, .p = at(p, 1.0), .jitter = 0.25, .dir = dir3(c.dir), .speed = .{ 1, 3 }, .life = .{ 0.18, 0.3 }, .s0 = 0.04, .col = k3(gold, 1.6) });
        },
        else => {},
    }
}

pub fn release(v: *Vfx, c: anytype) void {
    const p = wm(c.p);
    switch (c.a.style) {
        .pyre_e => {
            v.anims.get(c.src).play(anim.clips(.pyre).casts[2]);
            v.splinter(at(p, 0.9), dir3(c.dir), 2.8, 0.22, k3(hue, 1.8), 0.22, .cut);
            v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.2)), .r = 1.4, .ry = 0.55, .dur = 0.26, .col = hue, .a = 0.75, .kind = .trail, .rot = c.dir, .add = 1 });
            v.emit(.{ .kind = .spark, .n = 14, .p = at(p, 0.7), .jitter = 0.35, .dir = dir3(c.dir + pi), .speed = .{ 2, 6 }, .spread = 0.4, .grav = 5, .life = .{ 0.2, 0.45 }, .s0 = 0.045, .col = k3(hue, 2.2), .col2 = gold });
        },
        .pyre_r => {
            v.anims.get(c.src).play(anim.clips(.pyre).casts[3]);
            v.shock(p, 6.0, 0.42, hue);
            v.mark(.{ .p = p, .r = 6.0, .ry = 0, .dur = 0.7, .col = hue, .a = 0.75, .kind = .disc, .add = 1 });
            v.flash(at(p, 1.2), 2.6, hue, 0.32);
            v.light(at(p, 1.8), k3(hue, 2.8), 8.0, 0.45);
            v.motes(at(p, 0.3), 26, 2.8, hue, 4.5);
            v.flecks(at(p, 1.0), .init(0, 1, 0), 22, gold, 9);
            v.bump(p, 0.38);
        },
        else => {},
    }
}

pub fn area(v: *Vfx, e: anytype) void {
    _ = v;
    _ = e;
}

pub fn kit(v: *Vfx, g: *game.Game, k: anytype) void {
    _ = g;
    const p = wm(k.p);
    const to = wm(k.to);
    switch (k.tag) {
        .pyre_q => {
            const ang = k.to.angle();
            const dir = k.to.norm();
            const seg: f32 = @floatFromInt(@min(k.seg, 2));
            const sweet_p = switch (k.seg) {
                0 => p.add(dir.mul(5.2)),
                1 => p.add(dir.mul(4.0)),
                else => p.add(dir.mul(2.0)),
            };
            if (k.seg == 0) {
                v.splinter(at(p, 0.9), dir3(ang), 6.2, 0.32, k3(hue, 1.6), 0.25, .cut);
                v.mark(.{ .p = p.add(dir.mul(3.1)), .r = 3.1, .ry = 0.95, .dur = 0.38, .col = hue, .a = 0.7, .kind = .strip, .rot = ang, .add = 1 });
            } else if (k.seg == 1) {
                v.arc(p.add(dir.mul(1.8)), 3.2, ang, 0.85, 0.30, hue, 1.4, 0.85);
                v.mark(.{ .p = p.add(dir.mul(2.5)), .r = 2.6, .ry = 2.5, .dur = 0.38, .col = hue, .a = 0.75, .kind = .cone, .rot = ang, .param = 0.55, .add = 1 });
            } else {
                v.shock(sweet_p, 3.0, 0.34, hue);
                v.mark(.{ .p = sweet_p, .r = 3.0, .ry = 0, .dur = 0.45, .col = hue, .a = 0.8, .kind = .disc, .add = 1 });
            }
            v.fissure(sweet_p, ang, 1.6 + 0.3 * seg, 0.4 + 0.1 * seg, 0.9, hue);
            v.flash(at(sweet_p, 0.8), 1.3 + 0.25 * seg, m3(hue, gold, 0.45), 0.22);
            v.light(at(sweet_p, 1.2), k3(hue, 2.2), 5.0 + seg, 0.30);
            v.flecks(at(sweet_p, 0.5), .init(0, 1, 0), 14 + 4 * @as(usize, k.seg), gold, 8);
            v.bump(sweet_p, 0.18 + 0.08 * seg);
        },
        .pyre_tether => {
            v.shock(p, mm(data.pyre.w_tether_r), 0.28, hue);
            v.mark(.{ .p = p, .r = mm(data.pyre.w_tether_r), .ry = 0, .dur = data.pyre.w_tether_t, .col = hue, .a = 0.55, .kind = .ring, .add = 1 });
            v.flash(at(p, 1.0), 1.1, hue, 0.20);
        },
        .pyre_pull => {
            const d = p.sub(to);
            const len = d.len();
            if (len > 0.05) {
                const dn = d.mul(1 / len);
                v.splinter(at(to, 1.0), dir3(dn.angle()), len, 0.14, k3(gold, 1.7), 0.22, .cut);
                v.mark(.{ .p = to.add(dn.mul(len * 0.5)), .r = len * 0.5, .ry = 0.45, .dur = 0.30, .col = hue, .a = 0.85, .kind = .trail, .rot = dn.angle(), .add = 1 });
            }
            v.flash(at(p, 1.0), 1.4, gold, 0.22);
            v.flecks(at(p, 0.9), .init(0, 1, 0), 12, hue, 7);
            v.bump(p, 0.18);
        },
        .pyre_ult => {
            v.halo(at(p, 1.4), 2.2, k3(gold, 1.6), 0.35);
            v.motes(at(p, 0.4), 16, 1.5, gold, 4.0);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: anytype, e: game.Entity, team: u8, st: *anim.State, p: Vec2, dash: ?f32, dt: f32) void {
    _ = team;
    _ = e;
    const pk = &h.kit.pyre;
    if (pk.passive_cd <= 0) {
        const tip = if (st.out) |o| o.head else at(p, 1.4);
        v.emit(.{ .kind = .glow, .n = v.rate(14, dt), .p = tip, .jitter = 0.16, .up = 0.5, .drag = 1.5, .life = .{ 0.18, 0.34 }, .s0 = 0.06, .col = k3(gold, 1.8), .col2 = hue });
    }
    if (pk.tether_t > 0 and g.aliveUnit(pk.tether_dst) != null) {
        const tp = wm(pk.tether_p);
        const dp = wm(g.w.get(pk.tether_dst, .pos).?.p);
        const d = dp.sub(tp);
        const len = d.len();
        if (len > 0.05) {
            const dn = d.mul(1 / len);
            b.decalX(tp.add(dn.mul(len * 0.5)), len * 0.5, 0.22, hue, 0.75, .strip, dn.angle(), 0, 0.06, 1, 0, 0);
        }
        v.emit(.{ .kind = .spark, .n = v.rate(18, dt), .p = at(dp, 1.0), .jitter = 0.25, .up = 0.8, .life = .{ 0.15, 0.3 }, .s0 = 0.04, .col = k3(hue, 2.0) });
    }
    if (dash) |d| {
        v.emit(.{ .kind = .glow, .n = v.rate(45, dt), .p = at(p, 0.9), .jitter = 0.25, .dir = dir3(d + pi), .speed = .{ 1, 3 }, .life = .{ 0.15, 0.28 }, .s0 = 0.09, .col = k3(hue, 1.8) });
    }
    if (pk.ult_t > 0) {
        v.emit(.{ .kind = .glow, .n = v.rate(28, dt), .p = at(p, 0.5), .jitter = 0.65, .flat = true, .up = 2.6, .drag = 1.0, .life = .{ 0.35, 0.75 }, .s0 = 0.08, .s1 = 0.01, .col = k3(hue, 2.0), .col2 = gold });
        b.light(at(p, 1.6), k3(hue, 1.5), 4.5);
    }
}
