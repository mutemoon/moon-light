//! 炽 (Pyre / Aatrox): 焦刃猩红余烬、Q 三段暗血黑描边刺框与甜区熔火、W 炽金链爪与六芒漩涡、E 暗影掠步、R 魔翼与黑金棘刺爆发。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const rig = @import("rig.zig");
const sk = @import("skeleton.zig");
const clips = @import("clips_aatrox.zig");
const style = @import("style.zig");
const data = game.data;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Vfx = vfx.Vfx;
const wm = vfx.wm;
const mm = vfx.mm;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;

const ink = style.ink;
const dark_red = style.vfx_pal.dark_red;
const blood = style.vfx_pal.blood;
const crimson = style.vfx_pal.crimson;
const flame = style.vfx_pal.flame;
const orange_fire = style.vfx_pal.orange_fire;
const amber = style.vfx_pal.amber;
const gold = style.gold;
const hue = style.hue[@intFromEnum(data.HeroKind.aatrox)];
const T = vfx.vt.aatrox;
const S = vfx.vt.shared;
const tx = vfx.tex;
const swing_tex = tx(T, .swing, .{});

fn crom(pts: []const [2]Vec3, i: usize, t: f32, w: usize) Vec3 {
    const p1 = pts[i][w];
    const p2 = pts[i + 1][w];
    const p0 = if (i == 0) p1 else pts[i - 1][w];
    const p3 = if (i + 2 >= pts.len) p2 else pts[i + 2][w];
    const t2 = t * t;
    const t3 = t2 * t;
    return p0.mul(-0.5 * t + t2 - 0.5 * t3).add(p1.mul(1 - 2.5 * t2 + 1.5 * t3)).add(p2.mul(0.5 * t + 2 * t2 - 1.5 * t3)).add(p3.mul(-0.5 * t2 + 0.5 * t3));
}

/// Ink-bordered 3D greatsword ribbon (`v_ink = 1` in ribbon.frag: pitch-black outer trail + glowing crimson blade core).
fn ribbonInk(v: *Vfx, b: Builder, tx_: vfx.Tex, pts: []const [2]Vec3, inner: f32, over: f32, col: [3]f32, a: f32) void {
    if (pts.len < 3) return;
    const fx_p = tx_.pack();
    const m_p = tx_.pack2();
    const seed = @floor(v.time * 0.5) * 0.37;
    const sub = 4;
    var prev: [2]Vec3 = undefined;
    const total: f32 = @floatFromInt((pts.len - 1) * sub);
    for (0..(pts.len - 1) * sub + 1) |k| {
        const i = @min(k / sub, pts.len - 2);
        const t = (@as(f32, @floatFromInt(k)) - @as(f32, @floatFromInt(i * sub))) / sub;
        const head = crom(pts, i, t, 0);
        const grip = crom(pts, i, t, 1);
        const d = head.sub(grip);
        const e = [2]Vec3{ head.add(d.mul(over)), head.sub(d.mul(inner)) };
        if (k > 0) {
            const ag0 = @as(f32, @floatFromInt(k - 1)) / total;
            const ag = @as(f32, @floatFromInt(k)) / total;
            b.s.ribbons.append(b.gpa, .{
                .a = .{ prev[0].x, prev[0].y, prev[0].z, ag0 },
                .b = .{ prev[1].x, prev[1].y, prev[1].z, ag0 },
                .c = .{ e[0].x, e[0].y, e[0].z, ag },
                .d = .{ e[1].x, e[1].y, e[1].z, ag },
                .color = .{ col[0], col[1], col[2], a },
                .fx = fx_p,
                .sh = .{ 0, seed, 0, 1 },
                .ctr = .{ 0, 0, 0, -0.01 },
                .m = m_p,
            }) catch {};
        }
        prev = e;
    }
}

/// 3D crossed-ribbon forged chain stretched from `p0` to `p1`.
fn chainRibbon(b: Builder, p0: Vec3, p1: Vec3, hw: f32, tex_: vfx.Tex, col: [3]f32, a: f32, time: f32, ink_edge: bool) void {
    const seg = p1.sub(p0);
    const len = seg.len();
    if (len < 0.08) return;
    const fwd = seg.mul(1.0 / len);
    const up = Vec3.init(0, 1, 0);
    var side = fwd.cross(up);
    if (side.len() < 0.05) side = Vec3.init(1, 0, 0) else side = side.norm();
    const perp = side.cross(fwd).norm();
    const reps = @max(len * 0.75, 1.0);
    const scroll = time * 1.4;
    const fx_p = tex_.pack();
    const m_p = tex_.pack2();
    const ctr_w: f32 = if (ink_edge) -0.01 else 0;
    for ([2]Vec3{ side, perp }) |axis| {
        const wv = axis.mul(hw);
        const nseg: usize = 6;
        for (0..nseg) |si| {
            const s0 = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(nseg));
            const s1 = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(nseg));
            const c0 = p0.add(seg.mul(s0));
            const c1 = p0.add(seg.mul(s1));
            b.s.ribbons.append(b.gpa, .{
                .a = .{ c0.x + wv.x, c0.y + wv.y, c0.z + wv.z, s0 * reps - scroll },
                .b = .{ c0.x - wv.x, c0.y - wv.y, c0.z - wv.z, s0 * reps - scroll },
                .c = .{ c1.x + wv.x, c1.y + wv.y, c1.z + wv.z, s1 * reps - scroll },
                .d = .{ c1.x - wv.x, c1.y - wv.y, c1.z - wv.z, s1 * reps - scroll },
                .color = .{ col[0], col[1], col[2], a },
                .fx = fx_p,
                .sh = .{ 0.25, 0.3, 0, 1 },
                .ctr = .{ 0, 0, 0, ctr_w },
                .m = m_p,
            }) catch {};
        }
    }
}

/// Swept broad 3D crimson-black Darkin demon banner wings anchored to Aatrox's chest during R (World Ender).
fn drawWings(b: Builder, o: *const rig.Out, run: f32, time: f32) void {
    const chest_m = o.world[@intFromEnum(sk.Bone.chest)];
    const flap = @sin(time * (4.2 + run * 3.6)) * (0.14 + 0.14 * run);
    const pulse = 0.5 + 0.5 * @sin(time * 5.2);
    const tex_m = tx(S, .pan_cloud, .{ .flow = 0.35 }).pack();
    const col_m = m3(dark_red, blood, 0.85);
    const col_rim = m3(blood, orange_fire, 0.38 + 0.42 * pulse);
    const xfPt = struct {
        fn atLocal(m: Mat4, x: f32, y: f32, z: f32) Vec3 {
            const r = m.apply(Vec3.init(x, y, z));
            return Vec3.init(r[0], r[1], r[2]);
        }
    }.atLocal;
    const ctr = o.chest;
    for ([2]f32{ -1.0, 1.0 }) |sd| {
        const ribs = [5][2][3]f32{
            .{ .{ -0.10, 0.08, sd * 0.10 }, .{ -0.52, -0.22, sd * 0.18 } },
            .{ .{ -0.22, 0.34 + flap * 0.14, sd * 0.42 }, .{ -0.76, -0.06 + flap * 0.10, sd * 0.46 } },
            .{ .{ -0.42, 0.48 + flap * 0.24, sd * 0.80 }, .{ -1.00, 0.08 + flap * 0.18, sd * 0.78 } },
            .{ .{ -0.66, 0.44 + flap * 0.32, sd * 1.14 }, .{ -1.16, 0.16 + flap * 0.24, sd * 1.06 } },
            .{ .{ -0.92, 0.30 + flap * 0.38, sd * 1.38 }, .{ -1.14, 0.22 + flap * 0.30, sd * 1.30 } },
        };
        for (0..4) |i| {
            const p0u = xfPt(chest_m, ribs[i][0][0], ribs[i][0][1], ribs[i][0][2]);
            const p0l = xfPt(chest_m, ribs[i][1][0], ribs[i][1][1], ribs[i][1][2]);
            const p1u = xfPt(chest_m, ribs[i + 1][0][0], ribs[i + 1][0][1], ribs[i + 1][0][2]);
            const p1l = xfPt(chest_m, ribs[i + 1][1][0], ribs[i + 1][1][1], ribs[i + 1][1][2]);
            const s0 = @as(f32, @floatFromInt(i)) * 0.25;
            const s1 = @as(f32, @floatFromInt(i + 1)) * 0.25;
            b.s.ribbons.append(b.gpa, .{
                .a = .{ p0l.x, p0l.y, p0l.z, s0 },
                .b = .{ p0u.x, p0u.y, p0u.z, s0 },
                .c = .{ p1l.x, p1l.y, p1l.z, s1 },
                .d = .{ p1u.x, p1u.y, p1u.z, s1 },
                .color = .{ col_m[0] * 1.35, col_m[1] * 1.35, col_m[2] * 1.35, 0.94 },
                .fx = tex_m,
                .sh = .{ 0.35, 0.1, 0, 1 },
                .ctr = .{ ctr.x, ctr.y, ctr.z, -10.55 },
                .m = .{ -1, 0, 0, 1 },
            }) catch {};
            // Glowing crimson leading bone spar & finger strut.
            b.s.ribbons.append(b.gpa, .{
                .a = .{ p0u.x, p0u.y + 0.036, p0u.z, s0 },
                .b = .{ p0u.x, p0u.y - 0.036, p0u.z, s0 },
                .c = .{ p1u.x, p1u.y + 0.036, p1u.z, s1 },
                .d = .{ p1u.x, p1u.y - 0.036, p1u.z, s1 },
                .color = .{ col_rim[0] * 1.35, col_rim[1] * 1.35, col_rim[2] * 1.35, 0.92 },
                .fx = .{ -1, 0, 0, 0 },
                .sh = .{ 0, 0, 0, 1 },
                .ctr = .{ 0, 0, 0, 0 },
                .m = .{ -1, 0, 0, 1 },
            }) catch {};
        }
    }
}

pub fn cast(v: *Vfx, g: *game.Game, c: anytype) void {
    const p = wm(c.p);
    switch (c.a.style) {
        .aatrox_q => {
            const h = g.w.get(c.src, .hero) orelse return;
            const q_clip: *const rig.Clip = switch (h.kit.aatrox.q_stage) {
                0 => &clips.q,
                1 => &clips.q2,
                else => &clips.q3,
            };
            v.anims.get(c.src).play(q_clip);
            const dir = Vec2.fromAngle(c.dir);
            v.emit(.{ .kind = .smoke, .n = 3, .p = at(p.add(dir.mul(0.5)), 1.3), .jitter = 0.3, .up = 0.8, .drag = 2.5, .life = .{ 0.24, 0.38 }, .s0 = 0.28, .s1 = 0.65, .col = k3(ink, 0.9), .alpha = 0.36, .add = 0 });
            v.emit(.{ .kind = .spark, .n = 8, .p = at(p.add(dir.mul(0.7)), 1.4), .jitter = 0.28, .up = 1.4, .speed = .{ 1, 3 }, .life = .{ 0.22, 0.35 }, .s0 = 0.04, .col = k3(orange_fire, 1.7), .col2 = blood });
        },
        .aatrox_w => {
            v.anims.get(c.src).play(&clips.w);
            v.halo(at(p, 1.0), 0.70, k3(blood, 1.3), 0.20);
            v.emit(.{ .kind = .smoke, .n = 3, .p = at(p, 1.0), .jitter = 0.2, .dir = dir3(c.dir), .speed = .{ 0.8, 2.0 }, .drag = 2.5, .life = .{ 0.22, 0.35 }, .s0 = 0.24, .s1 = 0.55, .col = k3(ink, 0.9), .alpha = 0.34, .add = 0 });
            v.emit(.{ .kind = .spark, .n = 6, .p = at(p, 1.0), .jitter = 0.22, .dir = dir3(c.dir), .speed = .{ 1.5, 3.5 }, .life = .{ 0.16, 0.28 }, .s0 = 0.045, .col = k3(amber, 1.6) });
        },
        else => v.anims.get(c.src).play(clips.casts[c.slot]),
    }
}

/// W 缚链 projectile in flight: molten-gold clawed fang head trailing black-crimson ink smoke & glowing chain.
pub fn projectile(v: *Vfx, b: Builder, pr: *const game.comp.Projectile, w: Vec3, p_vis: Vec2, face_vis: f32, dt: f32) void {
    const dvec = Vec2.fromAngle(face_vis);
    const tail_p = p_vis.sub(dvec.mul(1.6));
    // Dark smoky ink wake on ground & air behind the chained claw.
    b.decalX(p_vis.sub(dvec.mul(1.1)), 1.75, 0.56, ink, 0.62, .trail, face_vis, 0, 0.07, 0, 0, 1);
    b.decalX(p_vis.sub(dvec.mul(0.95)), 1.50, 0.36, blood, 0.85, .trail, face_vis, 0, 0.09, 1, 0, 2);
    chainRibbon(b, at(tail_p, 1.0), w, 0.24, tx(T, .chain, .{ .flow = 1.6 }), m3(blood, orange_fire, 0.60), 1.40, v.time, true);
    // Fiery molten claw/fang projectile core + pincer prongs.
    v.shellNow(b, .{ .kind = .spire, .c = w.sub(dir3(face_vis).mul(0.30)), .r = 0.34, .h = 1.20, .dir = face_vis, .tilt = 0.32, .dur = 1, .col = k3(orange_fire, 1.40), .col2 = blood, .a = 0.98, .tex = tx(S, .trail, .{}), .ink = true, .rim = 1.6 }, 0.35);
    v.shellNow(b, .{ .kind = .blade, .c = w, .r = 0.85, .h = 0.35, .dir = face_vis + pi, .half = 0.55, .dur = 1, .col = k3(blood, 1.35), .col2 = amber, .a = 0.92, .tex = tx(T, .cleave, .{}), .ink = true, .rim = 1.2 }, 0.35);
    v.part1(w, 0.38, k3(amber, 1.8));
    v.emit(.{ .kind = .smoke, .n = v.rate(36, dt), .p = w, .jitter = 0.16, .dir = dir3(face_vis + pi), .speed = .{ 1.2, 2.8 }, .spread = 0.35, .drag = 2.6, .life = .{ 0.22, 0.40 }, .s0 = 0.26, .s1 = 0.65, .col = k3(ink, 0.95), .alpha = 0.45, .add = 0, .tex = tx(T, .heat, .{ .flow = 0.2 }) });
    v.emit(.{ .kind = .spark, .n = v.rate(36, dt), .p = w, .jitter = 0.14, .dir = dir3(face_vis + pi), .speed = .{ 2.0, 4.5 }, .spread = 0.4, .life = .{ 0.14, 0.26 }, .s0 = 0.04, .col = k3(orange_fire, 1.9), .col2 = blood });
    _ = pr;
    b.light(w, k3(orange_fire, 2.2), 5.2);
}

pub fn release(v: *Vfx, g: *game.Game, c: anytype) void {
    const p = wm(c.p);
    switch (c.a.style) {
        .aatrox_e => {
            if (g.w.get(c.src, .hero)) |h| if (h.cast.slot >= 4) v.anims.get(c.src).play(&clips.e);
            // Crisp dark-crimson shadow dash streak.
            v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.0)), .r = 1.25, .ry = 0.42, .dur = 0.26, .col = ink, .a = 0.56, .kind = .trail, .rot = c.dir, .add = 0 });
            v.splinter(at(p, 0.9), dir3(c.dir), 2.5, 0.18, k3(blood, 1.45), 0.20, .cut);
            v.stamp(p.add(Vec2.fromAngle(c.dir).mul(1.2)), 1.4, 0.48, c.dir, tx(T, .dash, .{}), 0.32, dark_red, 0.85, 0);
            v.emit(.{ .kind = .smoke, .n = 6, .p = at(p, 0.45), .jitter = 0.25, .dir = dir3(c.dir + pi), .speed = .{ 1.5, 3.2 }, .spread = 0.45, .drag = 3.0, .life = .{ 0.24, 0.44 }, .s0 = 0.28, .s1 = 0.72, .col = k3(ink, 0.95), .alpha = 0.48, .add = 0 });
            v.emit(.{ .kind = .spark, .n = 8, .p = at(p, 0.65), .jitter = 0.25, .dir = dir3(c.dir + pi), .speed = .{ 2.0, 5.0 }, .spread = 0.4, .grav = 5, .life = .{ 0.18, 0.32 }, .s0 = 0.04, .col = k3(orange_fire, 1.7), .col2 = blood });
        },
        .aatrox_r => {
            v.anims.get(c.src).play(&clips.r);
            // Pitch-black radial spikes + molten gold-orange eruption core (R_sheet row 1 col 1-2).
            v.mark(.{ .p = p, .r = 4.6, .ry = 4.6, .dur = 0.52, .col = ink, .a = 0.88, .kind = .scorch, .height = 0.08, .add = 0, .tex = tx(T, .aatrox_sigil, .{}).layer + 1 });
            v.stamp(p, 3.8, 3.8, v.rnd() * 6, tx(T, .aatrox_sigil, .{}), 0.45, k3(m3(orange_fire, amber, 0.45), 1.35), 1.0, 0.08);
            v.shell(.{ .kind = .dome, .c = at(p, 0.05), .r = 4.4, .h = 2.6, .dur = 0.36, .col = k3(blood, 1.35), .col2 = ink, .a = 0.88, .tex = tx(T, .flame, .{ .flow = 1.2, .erode = 0.45 }), .ramp = &vfx.ramp.bloom, .s0 = 0.35, .ink = true, .rim = 1.6 });
            v.shock(p, 5.8, 0.40, blood);
            v.mark(.{ .p = p, .r = 4.2, .ry = 0, .dur = 0.36, .delay = 0.05, .col = orange_fire, .a = 0.60, .kind = .shock });
            v.sprite(at(p, 1.2), tx(T, .aatrox_sigil, .{ .erode = 0.45 }), 1.2, 4.4, 0.30, k3(orange_fire, 1.45), 0.95, 0.2);
            for (0..8) |i| {
                const a = @as(f32, @floatFromInt(i)) * pi * 0.25 + 0.15;
                v.fissure(p, a, 2.4 + 0.4 * @as(f32, @floatFromInt(i % 3)), 0.42, 1.8, if (i % 2 == 0) crimson else orange_fire);
            }
            for (0..10) |i| {
                const a = @as(f32, @floatFromInt(i)) * 0.628 + v.rnd() * 0.3;
                v.emit(.{ .kind = .smoke, .n = 1, .p = at(p.add(Vec2.fromAngle(a).mul(1.8)), 0.4), .dir = dir3(a), .speed = .{ 2.2, 4.5 }, .spread = 0.25, .up = 0.9, .drag = 2.4, .life = .{ 0.42, 0.78 }, .s0 = 0.55, .s1 = 1.45, .col = k3(ink, 0.95), .alpha = 0.52, .add = 0, .tex = tx(T, .heat, .{ .flow = 0.2 }) });
                v.emit(.{ .kind = .spark, .n = 2, .p = at(p.add(Vec2.fromAngle(a).mul(1.2)), 0.8), .dir = dir3(a), .speed = .{ 3.0, 6.5 }, .spread = 0.35, .up = 1.6, .drag = 2.2, .life = .{ 0.25, 0.48 }, .s0 = 0.055, .col = k3(orange_fire, 1.8), .col2 = blood });
            }
            v.emit(.{ .kind = .glow, .n = 18, .p = at(p, 0.6), .jitter = 1.5, .up = 3.2, .speed = .{ 1.5, 3.8 }, .grav = 1.5, .drag = 1.4, .life = .{ 0.45, 0.9 }, .s0 = 0.20, .col = k3(orange_fire, 1.5), .col2 = blood, .spin = 3, .tex = tx(T, .ember, .{ .erode = 0.4 }) });
            v.flash(at(p, 1.3), 1.8, m3(orange_fire, amber, 0.4), 0.24);
            v.light(at(p, 1.8), k3(orange_fire, 2.5), 7.5, 0.45);
            v.bump(p, 0.48);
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
        .aatrox_q => {
            const ang = k.to.angle();
            const dir = k.to.norm();
            const seg: f32 = @floatFromInt(@min(k.seg, 2));
            const sweet_p = switch (k.seg) {
                0 => p.add(dir.mul(5.25)),
                1 => p.add(dir.mul(4.20)),
                else => p.add(dir.mul(2.0)),
            };
            if (k.seg == 0) {
                // Q1 scorched narrow trench + downward vertical darkin blade + sweetspot rectangle flash.
                const q1_ctr = p.add(dir.mul(3.125));
                v.mark(.{ .p = q1_ctr, .r = 3.28, .ry = 1.02, .dur = 1.10, .col = ink, .a = 0.62, .kind = .trapezoid, .rot = ang, .param = 1.0, .seed = 0.36, .add = 0, .height = 0.05 });
                v.mark(.{ .p = q1_ctr, .r = 3.28, .ry = 1.02, .dur = 0.26, .col = m3(blood, orange_fire, 0.55), .a = 0.92, .kind = .trapezoid, .rot = ang, .param = 1.0, .seed = -0.36, .add = 1, .height = 0.07 });
                v.shell(.{ .kind = .blade, .c = at(p.add(dir.mul(1.8)), 0.95), .r = 4.2, .h = 0.42, .dir = ang, .half = 0.32, .roll = pi * 0.44, .tilt = -0.1, .dur = 0.24, .col = k3(blood, 1.35), .col2 = orange_fire, .a = 0.95, .tex = tx(T, .cleave, .{ .erode = 0.45, .flow = -2 }), .ink = true, .rim = 1.2 });
                v.splinter(at(p, 0.85), dir3(ang), 6.2, 0.26, k3(blood, 1.5), 0.22, .cut);
                for (0..3) |i| {
                    const df = (@as(f32, @floatFromInt(i)) - 1) * 0.09;
                    v.fissure(p.add(dir.mul(0.8)), ang + df, 5.4, 0.42, 1.3, if (i == 1) orange_fire else blood);
                }
                v.tiles(p.add(dir.mul(3.2)), 1.5, ang, 0.35, 6, style.soot, 0.34, 0.75, 0.02);
                v.stamp(p.add(dir.mul(3.2)), 3.1, 0.75, ang, tx(T, .dash, .{}), 0.42, blood, 0.95, 0);
                v.shards(sweet_p, 0.4, 8, style.soot, 5.5, 0.20);
                v.shards(sweet_p, 0.4, 5, blood, 6.2, 0.18);
            } else if (k.seg == 1) {
                // Q2 scorched flaring trapezoid + sweetspot trapezoid flash + linear edge fissures & shards.
                const q2_ctr = p.add(dir.mul(2.60));
                const side = Vec2.init(-dir.y, dir.x);
                v.mark(.{ .p = q2_ctr, .r = 2.52, .ry = 2.95, .dur = 1.15, .col = ink, .a = 0.60, .kind = .trapezoid, .rot = ang, .param = 0.385, .seed = 0.333, .add = 0, .height = 0.05 });
                v.mark(.{ .p = q2_ctr, .r = 2.52, .ry = 2.95, .dur = 0.30, .col = m3(blood, orange_fire, 0.55), .a = 0.92, .kind = .trapezoid, .rot = ang, .param = 0.385, .seed = -0.333, .add = 1, .height = 0.07 });
                for (0..4) |i| {
                    const lat = (@as(f32, @floatFromInt(i)) - 1.5) * 1.25;
                    const edge_p = sweet_p.add(side.mul(lat));
                    v.fissure(edge_p.sub(dir.mul(0.55)), ang + lat * 0.06, 1.35, 0.42, 1.25, if (i % 2 == 0) blood else orange_fire);
                    v.shards(edge_p, 0.32, 2, style.soot, 5.4, 0.21);
                    v.shards(edge_p, 0.28, 2, if (i % 2 == 0) orange_fire else blood, 6.0, 0.19);
                }
            } else {
                // Q3 meteoric circular crater: ink+crimson 3D dome shockwave + fiery inner sweetspot blast.
                v.mark(.{ .p = sweet_p, .r = 3.0, .ry = 3.0, .dur = 1.4, .col = ink, .a = 0.68, .kind = .swirl, .add = 0, .height = 0.05 });
                v.shell(.{ .kind = .dome, .c = at(sweet_p, 0.05), .r = 3.05, .h = 1.95, .dur = 0.34, .col = k3(blood, 1.35), .col2 = ink, .a = 0.92, .tex = tx(T, .cleave_sweet, .{ .erode = 0.45 }), .ramp = &vfx.ramp.bloom, .s0 = 0.35, .ink = true, .rim = 1.6 });
                v.shell(.{ .kind = .dome, .c = at(sweet_p, 0.08), .r = 1.50, .h = 1.55, .dur = 0.28, .col = k3(orange_fire, 1.6), .col2 = blood, .a = 0.90, .tex = tx(T, .flame, .{ .erode = 0.4 }), .ramp = &vfx.ramp.bloom, .s0 = 0.4, .rim = 1.8 });
                v.shock(sweet_p, 3.2, 0.34, blood);
                v.shock(sweet_p, 1.65, 0.28, orange_fire);
                v.stamp(sweet_p, 3.0, 3.0, ang, tx(T, .cleave_sweet, .{ .erode = -0.3 }), 0.48, k3(m3(blood, orange_fire, 0.45), 1.25), 0.95, 0.15);
                for (0..7) |i| {
                    const a = @as(f32, @floatFromInt(i)) * (pi * 2.0 / 7.0) + ang;
                    v.fissure(sweet_p, a, 2.8, 0.48, 1.7, if (i % 2 == 0) blood else orange_fire);
                }
                v.tiles(sweet_p, 1.5, 0, pi, 8, style.soot, 0.42, 0.9, 0.02);
                v.tiles(sweet_p, 2.5, 0, pi, 10, style.clay, 0.38, 0.95, 0.04);
                v.shards(sweet_p, 0.6, 14, style.soot, 6.8, 0.26);
                v.shards(sweet_p, 0.6, 8, blood, 7.2, 0.22);
                v.emit(.{ .kind = .smoke, .n = 9, .p = at(sweet_p, 0.35), .jitter = 0.6, .up = 0.9, .speed = .{ 2.0, 4.5 }, .drag = 2.6, .life = .{ 0.45, 0.85 }, .s0 = 0.55, .s1 = 1.45, .col = k3(ink, 0.95), .alpha = 0.54, .add = 0, .tex = tx(T, .heat, .{ .flow = 0.2 }) });
            }
            const scorch_rx: f32 = switch (k.seg) {
                0 => 1.0,
                1 => 0.85,
                else => 2.7,
            };
            const scorch_ry: f32 = switch (k.seg) {
                0 => 0.85,
                1 => 2.1,
                else => 2.7,
            };
            const scorch_rot: f32 = if (k.seg >= 2) v.rnd() * 6 else ang;
            v.mark(.{ .p = sweet_p, .r = scorch_rx, .ry = scorch_ry, .dur = 1.4, .col = ink, .a = 0.65, .kind = .scorch, .rot = scorch_rot, .add = 0, .height = 0.05, .tex = tx(T, .scorch, .{}).layer + 1 });
            v.stamp(sweet_p, scorch_rx * 0.9, scorch_ry * 0.9, scorch_rot, tx(T, .scorch, .{}), 1.3, m3(blood, orange_fire, 0.35), 0.9, 0);
            v.sprite(at(sweet_p, 0.85), tx(T, .strike, .{ .erode = 0.5 }), 0.75, 1.9 + 0.35 * seg, 0.20, k3(orange_fire, 1.35), 1, 0);
            v.emit(.{ .kind = .glow, .n = 8 + 4 * @as(usize, k.seg), .p = at(sweet_p, 0.55), .jitter = 0.5, .up = 2.6, .speed = .{ 1.2, 3.5 }, .grav = 1.5, .drag = 1.4, .life = .{ 0.45, 0.9 }, .s0 = 0.16, .col = k3(orange_fire, 1.5), .col2 = blood, .spin = 3, .tex = tx(T, .ember, .{ .erode = 0.4 }) });
            v.emit(.{ .kind = .smoke, .n = 5, .p = at(sweet_p, 0.35), .jitter = 0.4, .up = 0.7, .drag = 2.8, .life = .{ 0.35, 0.65 }, .s0 = 0.42, .s1 = 1.05, .col = k3(ink, 0.95), .alpha = 0.46, .add = 0 });
            v.flash(at(sweet_p, 0.75), 1.25 + 0.25 * seg, m3(orange_fire, amber, 0.4), 0.20);
            v.light(at(sweet_p, 1.2), k3(blood, 2.2), 5.5 + seg, 0.30);
            v.flecks(at(sweet_p, 0.5), .init(0, 1, 0), 14 + 4 * @as(usize, k.seg), orange_fire, 8.5);
            v.bump(sweet_p, 0.20 + 0.08 * seg);
        },
        .aatrox_tether => {
            const ang = k.to.angle();
            const cage_c = p.add(Vec2.fromAngle(ang).mul(0.25));
            // Closed W-cage impact flash (seed 0.001 avoids v.mark zero-seed randomization while keeping abs(seed) < 0.01).
            v.mark(.{ .p = cage_c, .r = 2.68, .ry = 3.27, .dur = 0.28, .col = ink, .a = 0.62, .kind = .trapezoid, .rot = ang, .param = 0.582, .seed = 0.001, .add = 0, .height = 0.05 });
            v.mark(.{ .p = cage_c, .r = 2.68, .ry = 3.27, .dur = 0.24, .col = orange_fire, .a = 0.72, .kind = .trapezoid, .rot = ang, .param = 0.582, .seed = 0.001, .add = 1, .height = 0.064 });
            v.mark(.{ .p = p, .r = 0.90, .ry = 0.90, .dur = 0.45, .col = ink, .a = 0.72, .kind = .scorch, .add = 0, .height = 0.05 });
            v.stamp(p, 0.95, 0.95, 0, tx(T, .bind, .{}), 0.42, blood, 0.92, 0.45);
            for (0..3) |i| v.fissure(p, @as(f32, @floatFromInt(i)) * (pi * 2.0 / 3.0), 1.05, 0.30, 0.7, crimson);
            v.flash(at(p, 1.0), 1.15, orange_fire, 0.20);
            v.emit(.{ .kind = .smoke, .n = 6, .p = at(p, 0.4), .jitter = 0.35, .up = 0.8, .drag = 2.6, .life = .{ 0.3, 0.6 }, .s0 = 0.35, .s1 = 0.95, .col = k3(ink, 0.95), .alpha = 0.46, .add = 0 });
        },
        .aatrox_pull => {
            const d = p.sub(to);
            const len = d.len();
            if (len > 0.05) {
                const dn = d.mul(1 / len);
                v.splinter(at(to, 1.0), dir3(dn.angle()), len, 0.16, k3(orange_fire, 1.7), 0.22, .cut);
                v.mark(.{ .p = to.add(dn.mul(len * 0.5)), .r = len * 0.5, .ry = 0.48, .dur = 0.34, .col = ink, .a = 0.62, .kind = .trail, .rot = dn.angle(), .add = 0 });
                v.mark(.{ .p = to.add(dn.mul(len * 0.5)), .r = len * 0.5, .ry = 0.42, .dur = 0.30, .col = blood, .a = 0.88, .kind = .trail, .rot = dn.angle(), .add = 1 });
                v.tiles(to, 0.6, dn.angle(), 0.4, 5, style.soot, 0.32, 0.75, 0);
                v.stamp(to.add(dn.mul(len * 0.5)), len * 0.5, 0.38, dn.angle(), tx(T, .chain, .{}), 0.35, m3(blood, orange_fire, 0.5), 1.0, 0);
                v.stamp(to.add(dn.mul(len * 0.5)), len * 0.5, 0.58, dn.angle(), tx(T, .chain_glow, .{}), 0.32, orange_fire, 0.9, 0);
            }
            v.flash(at(p, 1.0), 1.35, m3(orange_fire, amber, 0.3), 0.22);
            v.emit(.{ .kind = .smoke, .n = 6, .p = at(p, 0.5), .jitter = 0.35, .up = 1.0, .drag = 2.6, .life = .{ 0.35, 0.65 }, .s0 = 0.38, .s1 = 0.95, .col = k3(ink, 0.95), .alpha = 0.48, .add = 0 });
            v.flecks(at(p, 0.9), .init(0, 1, 0), 14, blood, 7.5);
            v.bump(p, 0.22);
        },
        .aatrox_ult => {
            v.shock(p, 2.8, 0.32, orange_fire);
            v.halo(at(p, 1.5), 1.65, k3(blood, 1.4), 0.28);
            v.motes(at(p, 0.4), 12, 1.4, orange_fire, 3.8);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: anytype, e: game.Entity, team: u8, st: *anim.State, p: Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = e;
    _ = face;
    _ = team;
    const pk = &h.kit.aatrox;
    const def = data.hero(h.kind);
    const o_opt = st.out;

    // Ink-outlined crimson greatsword ribbon on attacks & Q1/Q2/Q3 (+ hot fiery core during Q).
    if (st.clip) |c| {
        const is_q = c == &clips.q or c == &clips.q2 or c == &clips.q3;
        const swing = is_q or c == &clips.attack_a or c == &clips.attack_b;
        const t = st.clip_t - c.hit;
        if (swing and t > -0.13 and t < 0.18 and st.nt >= 3) {
            const env = std.math.clamp((0.18 - t) * 9, 0, 1) * std.math.clamp((t + 0.13) * 14, 0, 1);
            const col = if (is_q) m3(blood, crimson, 0.35) else m3(dark_red, blood, 0.6);
            ribbonInk(v, b, swing_tex, st.trail[0..@min(st.nt, 26)], if (is_q) 0.56 else 0.38, 0.26, col, env * (if (is_q) @as(f32, 0.96) else 0.85));
            if (is_q) {
                v.ribbonT(b, swing_tex, st.trail[0..@min(st.nt, 22)], 0.26, 0.22, m3(blood, orange_fire, if (pk.ult_t > 0) 0.55 else 0.35), env * 1.15);
                if (o_opt) |o| v.flecks(o.head, .init(0, 0.5, 0), v.rate(75, dt), orange_fire, 4.5);
            }
        }
    }

    // Q1/Q2/Q3 Darkin ground telegraphs (ink shadow backing + barbed crimson rails + molten sweetspot).
    if (h.cast.slot == 0) {
        const f = std.math.clamp(1 - h.cast.t / @max(def.abilities[0].windup, 0.01), 0, 1);
        const qdir = Vec2.fromAngle(pk.q_dir);
        const sw_col = m3(blood, flame, 0.25 + 0.55 * f);
        if (pk.q_stage == 0) {
            const ctr = p.add(qdir.mul(3.125));
            b.decalX(ctr, 3.28, 1.02, ink, 0.54 + 0.18 * f, .trapezoid, pk.q_dir, 1.0, 0.05, 0, f, 0.36);
            b.decalX(ctr, 3.28, 1.02, blood, 0.60 + 0.24 * f, .trapezoid, pk.q_dir, 1.0, 0.06, 1, f, 0.36);
            b.decalX(ctr, 3.28, 1.02, sw_col, 0.52 + 0.28 * f, .trapezoid, pk.q_dir, 1.0, 0.072, 1, f, -0.36);
        } else if (pk.q_stage == 1) {
            const ctr = p.add(qdir.mul(2.60));
            b.decalX(ctr, 2.52, 2.95, ink, 0.54 + 0.18 * f, .trapezoid, pk.q_dir, 0.385, 0.05, 0, f, 0.333);
            b.decalX(ctr, 2.52, 2.95, blood, 0.60 + 0.24 * f, .trapezoid, pk.q_dir, 0.385, 0.06, 1, f, 0.333);
            b.decalX(ctr, 2.52, 2.95, sw_col, 0.52 + 0.28 * f, .trapezoid, pk.q_dir, 0.385, 0.072, 1, f, -0.333);
        } else {
            const ctr = p.add(qdir.mul(2.0));
            b.decalX(ctr, 3.41, 3.41, ink, 0.56 + 0.18 * f, .darkin_ring, pk.q_dir, 0.467, 0.05, 0, f, 4.0);
            b.decalX(ctr, 3.41, 3.41, blood, 0.62 + 0.24 * f, .darkin_ring, pk.q_dir, 0.467, 0.06, 1, f, 4.0);
            b.decalX(ctr, 3.41, 3.41, sw_col, 0.54 + 0.26 * f, .darkin_ring, pk.q_dir, 0.467, 0.072, 1, f, -4.0);
        }
        if (o_opt) |o| {
            v.part1(o.head, 0.45 + 0.55 * f, k3(orange_fire, 1.15 * f));
            b.light(o.head, k3(blood, 1.5 * f), 4.0);
        }
    }

    // Passive 焦刃 ready: glowing blood-crimson greatsword edge & subtle embers.
    if (pk.passive_cd <= 0) {
        if (o_opt) |o| {
            v.line(b, o.grip, o.head, 0.042, blood, 0.85);
            v.line(b, o.grip, o.head, 0.018, orange_fire, 0.80);
            v.emit(.{ .kind = .glow, .n = v.rate(14, dt), .p = o.head, .jitter = 0.14, .up = 0.5, .drag = 1.5, .life = .{ 0.18, 0.34 }, .s0 = 0.055, .col = k3(blood, 1.7), .col2 = orange_fire });
            v.emit(.{ .kind = .glow, .n = v.rate(4, dt), .p = o.head, .jitter = 0.18, .up = 0.6, .drag = 1.5, .life = .{ 0.35, 0.65 }, .s0 = 0.11, .col = k3(crimson, 1.3), .col2 = orange_fire, .spin = 3, .tex = tx(T, .ember, .{ .erode = 0.4 }) });
        } else {
            v.emit(.{ .kind = .glow, .n = v.rate(12, dt), .p = at(p, 1.4), .jitter = 0.16, .up = 0.5, .drag = 1.5, .life = .{ 0.18, 0.34 }, .s0 = 0.055, .col = k3(blood, 1.7), .col2 = orange_fire });
        }
    }

    // W 缚链: 4-sided flaring darkin trapezoid cage + central vortex pit + 3D forged crimson-gold chain.
    if (pk.tether_t > 0 and g.aliveUnit(pk.tether_dst) != null) {
        const tp = wm(pk.tether_p);
        const dp = wm(g.w.get(pk.tether_dst, .pos).?.p);
        const cage_c = tp.add(Vec2.fromAngle(pk.tether_dir).mul(0.25));
        const prog = std.math.clamp(1 - pk.tether_t / data.aatrox.w_tether_t, 0, 1);
        const ccol = m3(blood, orange_fire, prog * 0.55);
        b.decalX(cage_c, 2.68, 3.27, ink, 0.62 + 0.22 * prog, .trapezoid, pk.tether_dir, 0.582, 0.05, 0, prog, 0.0);
        b.decalX(cage_c, 2.68, 3.27, ccol, 0.65 + 0.28 * prog, .trapezoid, pk.tether_dir, 0.582, 0.064, 1, prog, 0.0);
        b.decalX(tp, 0.80, 0.80, ink, 0.82, .swirl, v.time * 2.5, 0, 0.070, 0, 0.3, 1);
        b.decalX(tp, 0.72, 0.72, ccol, 0.85, .glow, 0, 0, 0.076, 1, 0, 1);
        chainRibbon(b, at(tp, 0.28), at(dp, 1.05), 0.16, tx(T, .chain, .{ .flow = 1.2 }), ccol, 1.25, v.time, true);
        v.line(b, at(tp, 0.28), at(dp, 1.05), 0.022, amber, 0.90);
        v.emit(.{ .kind = .spark, .n = v.rate(20, dt), .p = at(dp, 1.0), .jitter = 0.25, .up = 0.8, .life = .{ 0.14, 0.26 }, .s0 = 0.04, .col = k3(orange_fire, 1.8), .col2 = blood });
    }

    // E 掠步: dark crimson-black shadow streak (never obscures Q telegraph during Q+E combo).
    if (dash) |d| {
        b.decalX(p.sub(Vec2.fromAngle(d).mul(1.0)), 1.35, 0.45, ink, 0.56, .trail, d, 0, 0.35, 0, 0, 1);
        b.decalX(p.sub(Vec2.fromAngle(d).mul(1.0)), 1.30, 0.35, dark_red, 0.72, .trail, d, 0, 0.42, 1, 0, 1);
        v.emit(.{ .kind = .smoke, .n = v.rate(26, dt), .p = at(p, 0.45), .jitter = 0.2, .dir = dir3(d + pi), .speed = .{ 1, 2.5 }, .drag = 3, .life = .{ 0.22, 0.42 }, .s0 = 0.24, .s1 = 0.60, .col = k3(ink, 0.95), .alpha = 0.38, .add = 0 });
        v.emit(.{ .kind = .glow, .n = v.rate(28, dt), .p = at(p, 0.85), .jitter = 0.2, .dir = dir3(d + pi), .speed = .{ 1, 2.5 }, .life = .{ 0.12, 0.22 }, .s0 = 0.075, .col = k3(blood, 1.6), .col2 = orange_fire });
    }

    // R 焚躯: unfurled dark-crimson demon wings + swirling black-blood aura & molten sword edge.
    if (pk.ult_t > 0) {
        if (o_opt) |o| {
            drawWings(b, &o, st.run, v.time);
            v.line(b, o.grip, o.head, 0.048, orange_fire, 0.90);
            v.line(b, o.grip, o.head, 0.022, amber, 0.85);
        }
        const pulse = 0.5 + 0.5 * @sin(v.time * 6.0);
        b.ring(p, 1.50, 0.07, blood, 0.38 + 0.22 * pulse);
        v.emit(.{ .kind = .smoke, .n = v.rate(14, dt), .p = at(p, 0.35), .jitter = 0.50, .flat = true, .up = 1.1, .drag = 1.6, .life = .{ 0.45, 0.85 }, .s0 = 0.34, .s1 = 0.88, .col = k3(ink, 0.95), .alpha = 0.42, .add = 0, .spin = 1, .tex = tx(T, .heat, .{ .flow = 0.15 }) });
        v.emit(.{ .kind = .glow, .n = v.rate(24, dt), .p = at(p, 0.5), .jitter = 0.65, .flat = true, .up = 2.6, .drag = 1.0, .life = .{ 0.35, 0.72 }, .s0 = 0.075, .s1 = 0.01, .col = k3(blood, 1.8), .col2 = orange_fire });
        v.emit(.{ .kind = .glow, .n = v.rate(6, dt), .p = at(p, 0.5), .jitter = 0.65, .flat = true, .up = 0.8, .drag = 2, .life = .{ 0.45, 0.75 }, .s0 = 0.48, .s1 = 0.82, .col = k3(dark_red, 1.1), .col2 = orange_fire, .tex = tx(T, .flame, .{ .flow = 0.5, .erode = 0.4 }) });
        b.light(at(p, 1.5), k3(blood, 1.35), 4.6);
    }
}
