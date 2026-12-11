const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const clips = @import("clips_irelia.zig");
const style = @import("style.zig");
const data = game.data;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Vfx = vfx.Vfx;
const wm = vfx.wm;
const mm = vfx.mm;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;
const hue = style.hue[@backingInt(data.HeroKind.irelia)];
const T = vfx.vt.irelia;
const tx = vfx.tex;
const swing_tex = tx(T, .swing, .{});
const gold = style.gold;
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    v.anims.get(c.src).play(clips.casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .irelia_q => v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.2)), .r = 1.6, .ry = 0.45, .dur = 0.22, .col = hue, .a = 0.72, .kind = .trail, .rot = c.dir, .add = 1 }),
        .irelia_w => v.halo(at(p, 1.0), 1.35, k3(m3(hue, moon, 0.4), 1.4), 0.35),
        .irelia_e => v.flecks(at(p, 1.0), dir3(c.dir), 6, hue, 6.0),
        .irelia_r => {
            v.flash(at(p, 1.1), 1.1, hue, 0.18);
            v.flecks(at(p, 1.0), dir3(c.dir), 10, hue, 7.0);
            v.light(at(p, 1.4), k3(hue, 2.2), 6.5, 0.35);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    _ = g;
    const p = wm(c.p);
    if (c.a.style == .irelia_r) {
        for ([_]f32{ -0.14, 0, 0.14 }) |da| {
            v.splinter(at(p, 1.0), dir3(c.dir + da), 6.5, 0.18, k3(hue, 1.5), 0.24, .cut);
            v.bolt(at(p, 1.0), dir3(c.dir + da), 22, 2.0, 0.55, tx(T, .dart, .{ .flow = 2, .erode = 0.4 }), 0.3, k3(hue, 1.2));
        }
    }
}

fn pinPlant(v: *Vfx, p: Vec2) void {
    v.splinter(at(p, 1.8), .init(0, -1, 0), 1.6, 0.10, k3(moon, 1.5), 0.16, .cut);
    v.mark(.{ .p = p, .r = 0.85, .ry = 0.85, .dur = 0.55, .col = hue, .a = 0.85, .kind = .vital, .seed = -4.0, .add = 1 });
    v.stamp(p, 0.9, 0.9, v.rnd() * 6, tx(T, .mark, .{}), 1.0, hue, 0.85, 0.05);
    v.stamp(p, 1.0, 1.0, v.rnd() * 6, tx(T, .mark_crack, .{}), 1.2, m3(hue, moon, 0.3), 0.7, 0);
    v.flash(at(p, 0.9), 0.9, m3(moon, hue, 0.55), 0.18);
    v.emit(.{ .kind = .star, .n = 6, .p = at(p, 1.0), .jitter = 0.25, .up = 1.1, .drag = 2.5, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = k3(hue, 1.5), .col2 = moon });
}

fn drawPin(v: *Vfx, b: Builder, ep: Vec2, rad: f32, pulse: f32) void {
    const r = @max(0.68, rad * 0.78);
    b.ring(ep, r, 0.085, hue, 0.86);
    b.ring(ep, r * 1.08, 0.04, m3(hue, moon, 0.4), 0.42 + 0.28 * pulse);
    v.line(b, at(ep, 0.10), at(ep, 1.55), 0.046, moon, 0.92);
    v.line(b, at(ep, 0.18), at(ep, 1.45), 0.086, hue, 0.42 + 0.28 * pulse);
    v.part1(at(ep, 1.55), 0.24 + 0.06 * pulse, k3(hue, 1.4));
}

pub fn area(v: *Vfx, e: anytype) void {
    _ = v;
    _ = e;
}

pub fn kit(v: *Vfx, g: *game.Game, k: anytype) void {
    _ = g;
    const p = wm(k.p);
    const to = wm(k.to);
    const d = to.sub(p);
    switch (k.tag) {
        .irelia_w => {
            v.anims.get(k.src).play(&clips.w_rel);
            const charge = @as(f32, @floatFromInt(k.seg)) / 100.0;
            const len = @max(d.len(), 2.4);
            const ang = if (d.len() > 0.05) d.angle() else 0;
            const fwd = Vec2.fromAngle(ang);
            const mid = p.add(fwd.mul(len * 0.5));
            v.mark(.{ .p = mid, .r = len * 0.5, .ry = 1.20, .dur = 0.60, .col = style.ink, .a = 0.45, .kind = .strip, .rot = ang, .add = 0 });
            v.mark(.{ .p = mid, .r = len * 0.5, .ry = 1.20, .dur = 0.32, .col = k3(hue, 1.15), .a = 0.65 + 0.25 * charge, .kind = .strip, .rot = ang, .add = 1 });
            v.mark(.{ .p = mid, .r = len * 0.5, .ry = 0.65, .dur = 0.28, .col = m3(hue, moon, 0.4), .a = 0.85, .kind = .trail, .rot = ang, .add = 1 });
            v.splinter(at(p, 1.0), dir3(ang), len, 0.22 + 0.16 * charge, k3(hue, 1.5), 0.24, .cut);
            v.splinter(at(p, 1.05), dir3(ang), len * 0.92, 0.11 + 0.08 * charge, k3(moon, 1.4), 0.20, .cut);
            v.bolt(at(p, 1.0), dir3(ang), 24, 2.2, 0.65, tx(T, .dart, .{ .flow = 2, .erode = 0.4 }), 0.28, k3(hue, 1.2));
            for ([_]f32{ 0.25, 0.55, 0.82 }) |frac| {
                const sp = p.add(fwd.mul(len * frac));
                v.emit(.{ .kind = .glow, .n = 2 + @as(usize, @intFromFloat(charge * 2)), .p = at(sp, 1.0), .jitter = 0.35, .dir = dir3(ang), .speed = .{ 3, 7 }, .spread = 0.25, .up = 0.6, .grav = 1.5, .drag = 2.5, .life = .{ 0.45, 0.85 }, .s0 = 0.2, .col = k3(hue, 1.1), .col2 = moon, .spin = 4, .tex = tx(T, .feather, .{ .erode = 0.4 }) });
                v.shards(sp, 0.35, 2 + @as(usize, @intFromFloat(charge * 2)), style.porcelain, 5.0, 0.16);
            }
            v.flash(at(p.add(fwd.mul(1.0)), 1.0), 1.1 + 0.4 * charge, m3(moon, hue, 0.55), 0.18);
            v.bump(p, 0.14 + 0.12 * charge);
        },
        .irelia_e => {
            if (k.seg == 0) {
                pinPlant(v, p);
            } else if (k.seg == 1) {
                pinPlant(v, p);
                if (d.len() > 0.05) {
                    v.flash(at(p.lerp(to, 0.5), 0.9), 0.75, k3(hue, 1.15), 0.14);
                }
            } else {
                v.anims.get(k.src).play(&clips.e2);
                if (d.len() > 0.05) {
                    const ang = d.angle();
                    const mid = p.lerp(to, 0.5);
                    v.splinter(at(p, 1.0), dir3(ang), d.len(), 0.22, k3(hue, 1.65), 0.28, .cut);
                    v.splinter(at(to, 1.0), dir3(ang + pi), d.len(), 0.12, k3(moon, 1.65), 0.24, .cut);
                    v.mark(.{ .p = mid, .r = d.len() * 0.5, .ry = 0.45, .dur = 0.35, .col = hue, .a = 0.78, .kind = .trail, .rot = ang, .add = 1 });
                    v.flash(at(mid, 1.0), 1.4, m3(moon, hue, 0.55), 0.22);
                    v.stamp(mid, d.len() * 0.5, 0.42, ang, tx(T, .link, .{}), 0.48, k3(hue, 1.15), 1.0, 0);
                    v.sprite(at(mid, 1.0), tx(T, .link_glow, .{ .erode = 0.5 }), 0.7, 2.0, 0.26, k3(hue, 1.25), 1, 0.35);
                    v.emit(.{ .kind = .star, .n = 6, .p = at(p, 1.0), .jitter = 0.25, .up = 1.2, .drag = 2, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = k3(hue, 1.6), .col2 = moon });
                    v.emit(.{ .kind = .star, .n = 6, .p = at(to, 1.0), .jitter = 0.25, .up = 1.2, .drag = 2, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = k3(hue, 1.6), .col2 = moon });
                    v.light(at(mid, 1.2), k3(hue, 2.0), d.len() * 0.5 + 2.5, 0.26);
                    v.bump(mid, 0.24);
                } else {
                    v.flash(at(p, 1.0), 1.2, m3(moon, hue, 0.55), 0.22);
                    v.sprite(at(p, 1.0), tx(T, .link_glow, .{ .erode = 0.5 }), 0.6, 1.7, 0.24, k3(hue, 1.2), 1, 0.3);
                    v.emit(.{ .kind = .star, .n = 8, .p = at(p, 1.0), .jitter = 0.3, .up = 1.2, .drag = 2, .life = .{ 0.25, 0.45 }, .s0 = 0.14, .col = k3(hue, 1.6), .col2 = moon });
                    v.bump(p, 0.20);
                }
            }
        },
        .irelia_cage => {
            const cr = data.irelia.cage_r * toM;
            v.mark(.{ .p = p, .r = cr * 0.95, .ry = 0, .dur = 1.0, .col = style.ink, .a = 0.42, .kind = .swirl, .add = 0 });
            v.shock(p, cr, 0.50, hue);
            v.dial(p, cr, 0.9, hue, 1);
            v.stamp(p, cr, cr, v.rnd() * 6, tx(T, .field, .{}), 1.2, hue, 0.8, 0.08);
            v.stamp(p, cr * 0.85, cr * 0.85, 0, tx(T, .field_ring, .{ .erode = -0.3 }), 0.6, k3(m3(hue, moon, 0.3), 1.05), 0.85, -0.3);
            v.teeth(p, cr, 10, style.porcelain, 0.22, 0.95, 0.15);
            v.light(at(p, 1.4), k3(hue, 2.2), cr + 2.0, 0.40);
            v.bump(p, 0.25);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = e;
    _ = face;
    const pk = &h.kit.irelia;
    const tc = state.color(@intCast(team));
    const def = data.hero(h.kind);
    const o_opt = st.out;

    if (st.clip) |c| {
        const right_on = c == &clips.attack_a or c == &clips.q or c == &clips.w_rel or c == &clips.e or c == &clips.e2 or c == &clips.r;
        const left_on = c == &clips.attack_b or c == &clips.q or c == &clips.w_rel or c == &clips.e or c == &clips.e2 or c == &clips.r;
        const win = if (c.hit == 0) st.clip_t < 0.28 else (@abs(st.clip_t - c.hit) < 0.16);
        const wide = c == &clips.r or c == &clips.w_rel;
        if (win) {
            if (right_on and st.nt >= 3) v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 22)], if (wide) 0.38 else 0.26, 0.24, hue, 1.25);
            if (left_on and st.nt_l >= 3) v.ribbonT(b, swing_tex, st.trail_l[0..@min(st.nt_l, 22)], if (wide) 0.38 else 0.26, 0.24, m3(hue, moon, 0.45), 1.25);
        }
    }
    if (dash != null) {
        if (st.nt >= 3) v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 18)], 0.26, 0.20, hue, 1.1);
        if (st.nt_l >= 3) v.ribbonT(b, swing_tex, st.trail_l[0..@min(st.nt_l, 18)], 0.26, 0.20, m3(hue, moon, 0.45), 1.1);
    }

    if (pk.stacks > 0) {
        const sc = if (pk.stacks >= 4) m3(hue, gold, 0.35) else hue;
        const sf = @as(f32, @floatFromInt(pk.stacks)) / 4.0;
        if (o_opt) |o| {
            v.line(b, o.grip, o.head, 0.028 + 0.012 * sf, sc, 0.55 + 0.35 * sf);
            v.line(b, o.off_grip, o.off_head, 0.028 + 0.012 * sf, sc, 0.55 + 0.35 * sf);
        }
        if (pk.stacks >= 4) {
            v.emit(.{ .kind = .star, .n = v.rate(10, dt), .p = at(p, 1.2), .jitter = 0.55, .up = 0.9, .drag = 1.5, .life = .{ 0.3, 0.6 }, .s0 = 0.09, .col = k3(hue, 1.4), .col2 = gold });
        }
    }

    if (pk.w_t > 0) {
        const f = std.math.clamp(1 - pk.w_t / data.irelia.w_max_hold, 0, 1);
        const wr = mm(def.abilities[1].range);
        const wd = Vec2.fromAngle(pk.w_dir);
        b.decalX(p.add(wd.mul(wr * 0.5)), wr * 0.5, 1.2, tc, 0.20 + 0.26 * f, .strip, pk.w_dir, 0, 0.05, 0, f, 0);
        b.ring(p, 1.45, 0.10, moon, 0.80);
        b.decalX(p, 1.45, 1.45, hue, 0.45, .dial, v.time * 2.5, 1, 0.07, 1, 0, 1);
    }

    const e_rad = mm(def.abilities[2].radius);
    if (pk.e1_t > 0) {
        drawPin(v, b, wm(pk.e1_p), e_rad, 0.35 + 0.25 * @sin(v.time * 7.0));
    }
    if (pk.e_snap_t > 0) {
        const prog = std.math.clamp(1.0 - pk.e_snap_t / data.irelia.e_snap_delay, 0.0, 1.0);
        const p1 = wm(pk.e1_p);
        const p2 = wm(pk.e2_p);
        drawPin(v, b, p1, e_rad, 0.5 + 0.5 * prog);
        drawPin(v, b, p2, e_rad, 0.5 + 0.5 * prog);
        const seg = p2.sub(p1);
        const len = seg.len();
        if (len > 0.05) {
            const ang = seg.angle();
            const mid = p1.lerp(p2, 0.5);
            b.decalX(mid, len * 0.5, e_rad, style.ink, 0.45 + 0.20 * prog, .strip, ang, 0, 0.06, 0, 0, 0);
            b.decalX(mid, len * 0.5, e_rad * (0.90 - 0.32 * prog), tc, 0.22 + 0.26 * prog, .strip, ang, 0, 0.06, 1, 0, 0);
            b.decalX(mid, len * 0.56, e_rad * 1.15, m3(hue, moon, 0.35 + 0.45 * prog), 0.72 + 0.24 * prog, .trapezoid, ang, 1.0, 0.06, 1, prog, 0);
            v.line(b, at(p1, 0.88), at(p2, 0.88), 0.05 + 0.04 * prog, hue, 0.62 + 0.34 * prog);
            v.line(b, at(p1, 0.88), at(p2, 0.88), 0.02 + 0.024 * prog, moon, 0.78 + 0.20 * prog);
            const slide = 0.5 * prog * prog;
            const c1 = p1.lerp(p2, slide);
            const c2 = p2.lerp(p1, slide);
            v.part1(at(c1, 0.90), 0.22 + 0.14 * prog, k3(m3(hue, moon, prog), 1.5));
            v.part1(at(c2, 0.90), 0.22 + 0.14 * prog, k3(m3(hue, moon, prog), 1.5));
        } else {
            b.ring(p1, e_rad * (1.0 - 0.45 * prog), 0.08, m3(hue, moon, prog), 0.75 + 0.20 * prog);
            v.part1(at(p1, 0.90), 0.28 + 0.18 * prog, k3(hue, 1.5));
        }
    }

    for (pk.mark_dst, pk.mark_t) |md, mt| {
        if (mt <= 0 or g.aliveUnit(md) == null) continue;
        const tp = wm(g.w.get(md, .pos).?.p);
        if (!v.visible(tp)) continue;
        b.decalX(tp, 1.42, 1.42, style.ink, 0.78, .vital, v.time * 0.4, 0, 0.055, 0, 0, -4.0);
        b.decalX(tp, 1.36, 1.36, m3(gold, moon, 0.55), 1.0, .vital, v.time * 0.4, 0, 0.072, 1, 0, -4.0);
        const crest_col = m3(gold, moon, 0.55);
        const cy = (if (g.w.get(md, .hero)) |dh| anim.heroTop(dh.kind) else 1.5) + 0.46;
        const top = at(tp, cy + 0.36);
        const bot = at(tp, cy - 0.36);
        const axes = [_]Vec2{ .{ .x = 0.36, .y = 0 }, .{ .x = 0, .y = 0.36 } };
        for (axes) |ax| {
            const p_pos = at(tp.add(ax), cy);
            const p_neg = at(tp.sub(ax), cy);
            v.line(b, top, p_pos, 0.036, crest_col, 0.95);
            v.line(b, p_pos, bot, 0.036, crest_col, 0.95);
            v.line(b, bot, p_neg, 0.036, crest_col, 0.95);
            v.line(b, p_neg, top, 0.036, crest_col, 0.95);
        }
        v.line(b, at(tp, cy - 0.37), at(tp, cy + 0.37), 0.05, m3(moon, gold, 0.4), 0.98);
        v.part1(at(tp, cy), 0.34, k3(gold, 1.7));
        v.part1(at(tp, cy), 0.44, k3(hue, 0.9));
    }

    if (pk.cage_t > 0) {
        const cp = wm(pk.cage_p);
        const cr = data.irelia.cage_r * toM;
        b.ring(cp, cr, 0.12, hue, 0.72);
        b.decalX(cp, cr, cr, moon, 0.32, .dial, -v.time * 0.6, 1, 0.07, 1, 0, 2);
        for (0..8) |i| {
            const a = v.time * 0.8 + @as(f32, @floatFromInt(i)) * (pi * 0.25);
            const vp = cp.add(Vec2.fromAngle(a).mul(cr));
            v.line(b, at(vp, 0.15), at(vp, 1.85), 0.048, m3(style.vfx_pal.sky, moon, 0.45), 0.92);
            v.part1(at(vp, 1.85), 0.22, k3(style.vfx_pal.sky, 1.6));
        }
        v.motes(at(cp, 0.2), v.rate(10, dt), cr * 0.8, hue, 2.2);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, push: f32, size: f32) void {
    v.splinter(at_p, dir3(push + 0.4).add(.init(0, 0.4, 0)).norm(), 1.8 * size, 0.16 * size, k3(hue, 1.5), 0.18, .cut);
    v.sprite(at_p, tx(T, .chime, .{ .erode = 0.5 }), (if (st == .irelia_r) @as(f32, 1.3) else 0.95) * size, 0.4 * size, 0.2, k3(hue, 1.2), 1, 0.5);
    v.emit(.{ .kind = .glow, .n = 2, .p = at_p, .jitter = 0.15, .up = 0.8, .grav = 1.5, .drag = 2.5, .life = .{ 0.4, 0.7 }, .s0 = 0.16 * size, .col = k3(hue, 1.1), .spin = 4, .tex = tx(T, .quill, .{ .erode = 0.35 }) });
    v.emit(.{ .kind = .star, .n = 4, .p = at_p, .jitter = 0.25, .up = 1.0, .drag = 2.5, .life = .{ 0.20, 0.42 }, .s0 = 0.14 * size, .col = k3(hue, 1.5), .col2 = moon });
    _ = fwd;
}
