//! What a blow does to whoever takes it. One shape per damage type, thrown the way the blow went. Rules: docs/art.md 受击.
const std = @import("std");
const math = @import("math.zig");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const vfx = @import("vfx.zig");
const style = @import("style.zig");
const map = game.map;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const toM: f32 = 1.0 / map.unit_per_m;

/// Small blows closer together than this share one shape.
const merge = 0.07;

pub fn damage(v: *Vfx, g: *game.Game, d: anytype) void {
    const u = g.w.get(d.dst, .unit) orelse return;
    const max = g.w.get(d.dst, .health).?.max;
    const p = d.p.mul(toM);
    const s = v.anims.get(d.dst);
    const by_hero = g.w.has(d.src, .hero);
    const is_hero = u.kind == .hero;
    const built = u.kind.structure();

    if (d.dst.eql(g.player)) {
        v.hurt = @min(1, v.hurt + d.amount / max * 3);
        if (d.amount > max * 0.08) v.shake = @min(1, v.shake + 0.18);
    }
    if (!v.visible(p)) return;

    // Pushed away from the source; with none (fountain, own burn) straight back off its feet.
    const face = if (g.w.get(d.dst, .pos)) |ps| ps.face else 0;
    var push = face + std.math.pi;
    var gap: f32 = 1e9;
    if (g.w.get(d.src, .pos)) |sp| {
        const w = p.sub(sp.p.mul(toM));
        gap = w.dist(.{});
        if (gap > 0.05) push = w.angle();
    }
    // A tenth of the bar is already a solid blow.
    const share = d.amount / @max(max, 1);
    const power = std.math.clamp(@sqrt(share / 0.16), 0.12, 1) * (if (d.crit) @as(f32, 1.15) else 1);
    s.hit.take(if (built) 0.35 else power * 0.42, push, d.dtype);

    // Crits and heavy blows hang for a moment, on both sides if they are touching.
    const heavy = by_hero and !built and (d.crit or (!d.basic and d.dtype == .physical and share > 0.06));
    if (heavy) {
        const hang: f32 = if (d.crit) 0.045 else std.math.clamp(0.03 + share * 0.2, 0.04, 0.07);
        s.stop = @max(s.stop, hang);
        if (gap < 6) {
            const a = v.anims.get(d.src);
            a.stop = @max(a.stop, hang);
        }
    }

    if (s.hit.last < merge and !d.crit and share < 0.06) return;
    s.hit.last = 0;

    const tall: f32 = if (is_hero) 1.25 else if (built) 1.6 else 0.65;
    const girth: f32 = if (is_hero) 0.62 else if (built) 1.1 else 0.32;
    const fwd = dir3(push);
    // Drawn on the camera's side of the body, or the body hides it.
    const near: Vec3 = .init(0, 0.35 * girth, 1.1 * girth * view.turnSign());
    const hit = at(p.sub(Vec2.fromAngle(push).mul(girth * 0.8)), tall).add(near);
    const full = by_hero or is_hero;
    const size = (if (is_hero or built) @as(f32, 1) else 0.6) * (0.35 + 0.85 * power);
    switch (d.dtype) {
        .physical => physical(v, hit, p, fwd, push, size, power, full, d.crit, is_hero or built),
        .magic => {
            v.halo(hit, 0.95 * size, k3(style.ui.magic, 1.1), 0.22);
            if (full) v.emit(.{ .kind = .star, .n = 4, .p = hit, .jitter = 0.4 * size, .up = 1.3, .drag = 2, .life = .{ 0.25, 0.55 }, .s0 = 0.17 * size, .col = k3(style.moon, 1.3), .col2 = style.ui.magic });
        },
        .true_damage => {
            const up = Vec3.init(0, 1, 0);
            v.splinter(hit.sub(up.mul(0.9 * size)), up, 1.9 * size, 0.26 * size, k3(style.moon, 1.15), 0.28, .cut);
        },
    }
}

fn physical(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, power: f32, full: bool, crit: bool, big: bool) void {
    const col = k3(style.ui.physical, 1.2);
    // One long, the rest short and uneven; the fan leans to one side, chosen per blow.
    const lean: f32 = if (v.rnd() < 0.5) -1 else 1;
    const fan = [_][3]f32{ .{ 0.45, 1.00, 0.55 }, .{ -1.25, 0.62, 0.30 }, .{ 2.10, 0.42, 0.50 }, .{ -2.6, 0.30, 0.90 } };
    const n: usize = if (!full) 1 else if (power > 0.45) 4 else 2;
    for (fan[0..n]) |f| {
        const d = dir3(push + lean * f[0]).add(.init(0, f[2], 0));
        const l = @sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
        v.splinter(hit, d.mul(1 / l), 1.5 * size * f[1], 0.20 * size * (0.4 + 0.6 * f[1]), col, 0.16 + 0.05 * f[1], .sliver);
    }
    if (full) v.flecks(hit, fwd, 2 + @as(usize, @intFromFloat(power * 4)), style.ui.physical, 5);
    if (full and big and power > 0.35) chips(v, p, push, 1 + @as(usize, @intFromFloat(power * 4)), style.clay, 0.12);
    if (!crit) return;
    const d = dir3(push - lean * 0.9).add(.init(0, 0.8, 0)).mul(0.75);
    v.splinter(hit, d, 2.1 * size, 0.30 * size, k3(style.gold, 1.5), 0.24, .sliver);
    v.splinter(hit, d.mul(-1), 0.8 * size, 0.22 * size, k3(style.gold, 1.5), 0.18, .sliver);
    v.light(hit, k3(style.gold, 1.6), 3.5, 0.18);
    chips(v, p, push, 2, style.porcelain, 0.13);
}

/// Ware knocked off in the direction of the blow.
fn chips(v: *Vfx, p: Vec2, push: f32, n: usize, col: [3]f32, size: f32) void {
    for (0..n) |_| {
        const a = push + (v.rnd() - 0.5) * 1.5;
        const s = size * (0.45 + v.rnd());
        const sp = 1.6 + 2.6 * v.rnd();
        v.prop(.{ .kind = .shard, .p = at(p.add(Vec2.fromAngle(push).mul(0.2)), 0.9), .v = dir3(a).mul(sp).add(.init(0, 1.5 + 2 * v.rnd(), 0)), .s = .init(s, s, s), .col = col, .yaw = a, .roll = v.rnd() * 6, .spin = (v.rnd() - 0.5) * 16, .dur = 0.8 + v.rnd() * 0.4, .spike = false });
    }
}
