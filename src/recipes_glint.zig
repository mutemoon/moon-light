//! 甄 (Glint): 鉴瑕方位破绽（含大招四方向罗盘）、3D 细剑金带、点刺长芒、卸势金屏反刺、四鉴翠金回血阵。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const clips = @import("clips_glint.zig");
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
const hue = style.hue[@intFromEnum(data.HeroKind.glint)];
const gold = style.gold;
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .glint_q => v.splinter(at(p, 1.0), dir3(c.dir), 3.6, 0.10, k3(gold, 1.5), 0.18, .cut),
        .glint_w => {
            v.halo(at(p, 1.0), 1.1, k3(gold, 1.4), 0.35);
            v.flash(at(p, 1.0), 0.9, gold, 0.16);
        },
        .glint_e => v.flecks(at(p, 1.0), dir3(c.dir), 6, gold, 5.5),
        .glint_r => {
            v.dial(p, 2.8, 0.7, gold, 1);
            v.flash(at(p, 1.2), 1.3, gold, 0.22);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    const p = wm(c.p);
    if (c.a.style == .glint_q) {
        v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.8)), .r = 2.0, .ry = 0.22, .dur = 0.22, .col = gold, .a = 0.85, .kind = .trail, .rot = c.dir, .add = 1 });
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
    const ang = if (to.sub(p).len() > 0.05) to.sub(p).angle() else 0;
    switch (k.tag) {
        .glint_vital => {
            v.splinter(at(p, 1.05), dir3(ang), 2.4, 0.14, k3(gold, 1.6), 0.20, .cut);
            v.flash(at(p, 1.0), 1.15, gold, 0.18);
            v.emit(.{ .kind = .star, .n = 6, .p = at(p, 1.1), .jitter = 0.35, .up = 1.4, .drag = 2.5, .life = .{ 0.25, 0.5 }, .s0 = 0.16, .col = k3(gold, 1.5), .col2 = moon });
            v.flecks(at(p, 1.0), dir3(ang), 8, hue, 6.5);
        },
        .glint_parry => {
            if (k.seg == 0) {
                v.halo(at(p, 1.0), 1.25, k3(gold, 1.4), 0.30);
                v.flash(at(p, 1.0), 0.9, moon, 0.16);
                return;
            }
            v.anims.get(k.src).play(&clips.w_rip);
            const cc = k.seg >= 2;
            const len = @max(to.sub(p).len(), 6.5);
            v.shock(p, if (cc) 3.0 else 1.8, if (cc) 0.36 else 0.25, gold);
            v.splinter(at(p, 1.0), dir3(ang), len, if (cc) 0.22 else 0.14, k3(gold, if (cc) 1.8 else 1.5), 0.24, .cut);
            v.splinter(at(p, 1.0), dir3(ang), len, if (cc) 0.10 else 0.06, k3(moon, 1.6), 0.20, .cut);
            v.mark(.{ .p = p.add(Vec2.fromAngle(ang).mul(len * 0.5)), .r = len * 0.5, .ry = 0.24, .dur = 0.24, .col = gold, .a = 0.80, .kind = .trail, .rot = ang, .add = 1 });
            if (cc) {
                v.fissure(p, ang, len * 0.85, 0.34, 1.0, gold);
                v.emit(.{ .kind = .star, .n = 10, .p = at(p.add(Vec2.fromAngle(ang).mul(2.5)), 1.0), .jitter = 0.6, .up = 1.5, .drag = 2, .life = .{ 0.25, 0.5 }, .s0 = 0.18, .col = k3(gold, 1.8), .col2 = moon });
                v.bump(p, 0.28);
            }
            v.light(at(p, 1.1), k3(gold, 2.2), 5.5, 0.28);
        },
        .glint_r => {
            for (0..4) |i| {
                const va = @as(f32, @floatFromInt(i)) * (pi * 0.5);
                v.splinter(at(p, 1.05), dir3(va), 1.8, 0.10, k3(gold, 1.6), 0.28, .cut);
            }
            const d = p.sub(to);
            if (d.len() > 0.1) v.splinter(at(to, 1.05), dir3(d.angle()), d.len(), 0.10, k3(gold, 1.5), 0.22, .cut);
            v.dial(p, 2.4, 0.8, gold, 1);
            v.flash(at(p, 1.1), 1.3, gold, 0.22);
        },
        .glint_zone => {
            v.shock(p, 5.0, 0.55, style.ui.good);
            v.dial(p, 5.0, 0.9, gold, 1);
            for (0..4) |i| v.arc(p, 4.4, @as(f32, @floatFromInt(i)) * (pi * 0.5), 0.55, 0.26, style.ui.good, 0.75, 0.8);
            v.motes(at(p, 0.3), 24, 3.2, style.ui.good, 3.0);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = e;
    _ = face;
    const gk = &h.kit.glint;
    const tc = state.color(@intCast(team));
    const o_opt = st.out;

    // 3D gilded rapier ribbon on attacks & dashes.
    if (st.clip) |c| {
        const swing = c == &clips.attack_a or c == &clips.attack_b or c == &clips.q or c == &clips.w_rip or c == &clips.r;
        const active = if (c == &clips.w_rip) st.clip_t < 0.26 else (@abs(st.clip_t - c.hit) < 0.15);
        if (swing and active and st.nt >= 3) {
            const col = if (gk.e_hits == 1 or c == &clips.w_rip) gold else m3(gold, moon, 0.40);
            const w_rib: f32 = if (c == &clips.w_rip or c == &clips.r) 0.30 else 0.22;
            v.ribbon(b, st.trail[0..@min(st.nt, 20)], w_rib, 0.22, col, 1.25);
        }
    }
    if (dash != null and st.nt >= 3) {
        v.ribbon(b, st.trail[0..@min(st.nt, 16)], 0.22, 0.18, m3(gold, moon, 0.35), 1.15);
    }

    // E 连刺 active blade edge highlight.
    if (gk.e_hits > 0) if (o_opt) |o| {
        const ec = if (gk.e_hits == 1) gold else moon;
        v.line(b, o.grip, o.head, 0.032, ec, 0.88);
    };

    // W 卸势 parry stance + forward team-colored riposte strip telegraph.
    if (gk.parry_t > 0) {
        const f = std.math.clamp(1 - gk.parry_t / data.glint.parry_dur, 0, 1);
        const pd = Vec2.fromAngle(gk.parry_dir);
        b.decalX(p.add(pd.mul(3.75)), 3.75, 0.85, tc, 0.22 + 0.24 * f, .strip, gk.parry_dir, 0, 0.05, 0, f, 0);
        b.ring(p, 1.2, 0.10, gold, 0.92);
        b.decalX(p, 1.2, 1.2, gold, 0.50, .dial, v.time * 3, 1, 0.07, 1, 0, 1);
        if (o_opt) |o| v.line(b, o.grip, o.head, 0.04, gold, 0.95);
    }

    if (gk.zone_t > 0) {
        const zp = wm(gk.zone_p);
        b.ring(zp, 5.0, 0.12, style.ui.good, 0.65);
        b.decalX(zp, 5.0, 5.0, hue, 0.32, .dial, v.time * 0.4, 1, 0.07, 1, 0, 2);
        v.motes(at(zp, 0.2), v.rate(14, dt), 3.6, style.ui.good, 2.0);
    }

    // R 四鉴 4-vital compass around locked target.
    if (!gk.r_dst.isNone() and gk.r_t > 0) {
        if (g.w.get(gk.r_dst, .pos)) |tp| {
            const target_p = wm(tp.p);
            if (v.visible(target_p)) {
                b.ring(target_p, 1.38, 0.05, gold, 0.45);
                for (0..4) |dir_i| {
                    if ((gk.r_mask & (@as(u8, 1) << @intCast(dir_i))) == 0) continue;
                    const va = @as(f32, @floatFromInt(dir_i)) * (pi * 0.5);
                    b.decalX(target_p, 1.38, 1.38, gold, 0.92, .arc, va, 0.48, 0.07, 1, 0, 0.6);
                    v.part1(at(target_p.add(Vec2.fromAngle(va).mul(1.38)), 0.85), 0.22, k3(gold, 1.4));
                }
            }
        }
    }

    // Passive vital arc around locked target (skip if R already displays 4 vitals on same target).
    if (!gk.vital_dst.isNone() and gk.vital_t > 0 and !(gk.r_t > 0 and gk.r_dst.eql(gk.vital_dst))) {
        if (g.w.get(gk.vital_dst, .pos)) |tp| {
            const target_p = wm(tp.p);
            if (v.visible(target_p)) {
                const va = @as(f32, @floatFromInt(gk.vital_dir)) * (pi * 0.5);
                b.decalX(target_p, 1.25, 1.25, gold, 0.85, .arc, va, 0.55, 0.07, 1, 0, 0.5);
                v.part1(at(target_p.add(Vec2.fromAngle(va).mul(1.25)), 0.85), 0.20, k3(gold, 1.3));
            }
        }
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, push: f32, size: f32, crit: bool) void {
    const col = if (crit or st == .glint_e or st == .glint_r) gold else hue;
    v.splinter(at_p, dir3(push), 2.1 * size, 0.12 * size, k3(col, 1.6), 0.18, .cut);
    v.flash(at_p, 0.9 * size, col, 0.16);
    v.flecks(at_p, fwd, 6, col, 7.5);
}
