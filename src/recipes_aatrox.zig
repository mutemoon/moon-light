const H = @import("recipes_hit.zig");
const clips = @import("clips_aatrox.zig");
const P = H.style.vfx_pal;
const hue = H.hueOf(.aatrox);
const T = H.vfx.vt.aatrox;
const swing_tex = H.tx(T, .swing, .{});

fn chainRibbon(b: H.Builder, p0: H.Vec3, p1: H.Vec3, hw: f32, tex_: H.vfx.Tex, col: [3]f32, a: f32, time: f32, ink_edge: bool) void {
    const seg = p1.sub(p0);
    const len = seg.len();
    if (len < 0.08) return;
    const fwd = seg.mul(1.0 / len);
    var side = fwd.cross(H.Vec3.init(0, 1, 0));
    side = if (side.len() < 0.05) H.Vec3.init(1, 0, 0) else side.norm();
    const reps = @max(len * 0.75, 1.0);
    for ([2]H.Vec3{ side, side.cross(fwd).norm() }) |axis| {
        const d = axis.mul(hw);
        for (0..6) |si| {
            const s0 = @as(f32, @floatFromInt(si)) / 6.0;
            const s1 = @as(f32, @floatFromInt(si + 1)) / 6.0;
            const c0 = p0.add(seg.mul(s0));
            const c1 = p0.add(seg.mul(s1));
            b.s.ribbons.append(b.gpa, .{ .a = .{ c0.x + d.x, c0.y + d.y, c0.z + d.z, s0 * reps - time * 1.4 }, .b = .{ c0.x - d.x, c0.y - d.y, c0.z - d.z, s0 * reps - time * 1.4 }, .c = .{ c1.x + d.x, c1.y + d.y, c1.z + d.z, s1 * reps - time * 1.4 }, .d = .{ c1.x - d.x, c1.y - d.y, c1.z - d.z, s1 * reps - time * 1.4 }, .color = .{ col[0], col[1], col[2], a }, .fx = tex_.pack(), .sh = .{ 0.25, 0.3, 0, 1 }, .ctr = .{ 0, 0, 0, if (ink_edge) @as(f32, -0.01) else 0 }, .m = tex_.pack2() }) catch {};
        }
    }
}
fn xfPt(m: H.Mat4, c: [3]f32) H.Vec3 {
    const r = m.apply(H.Vec3.init(c[0], c[1], c[2]));
    return H.Vec3.init(r[0], r[1], r[2]);
}
fn drawWings(b: H.Builder, o: *const H.rig.Out, run: f32, time: f32) void {
    const chest_m = o.world[@backingInt(H.sk.Bone.chest)];
    const flap = @sin(time * (4.2 + run * 3.6)) * (0.14 + 0.14 * run);
    const col_m = H.m3(P.dark_red, P.blood, 0.85);
    const col_rim = H.m3(P.blood, P.orange_fire, 0.38 + 0.42 * (0.5 + 0.5 * @sin(time * 5.2)));
    for ([2]f32{ -1.0, 1.0 }) |sd| {
        const ribs = [5][2][3]f32{ .{ .{ -0.10, 0.08, sd * 0.10 }, .{ -0.52, -0.22, sd * 0.18 } }, .{ .{ -0.22, 0.34 + flap * 0.14, sd * 0.42 }, .{ -0.76, -0.06 + flap * 0.10, sd * 0.46 } }, .{ .{ -0.42, 0.48 + flap * 0.24, sd * 0.80 }, .{ -1.00, 0.08 + flap * 0.18, sd * 0.78 } }, .{ .{ -0.66, 0.44 + flap * 0.32, sd * 1.14 }, .{ -1.16, 0.16 + flap * 0.24, sd * 1.06 } }, .{ .{ -0.92, 0.30 + flap * 0.38, sd * 1.38 }, .{ -1.14, 0.22 + flap * 0.30, sd * 1.30 } } };
        for (0..4) |i| {
            const p0u = xfPt(chest_m, ribs[i][0]);
            const p0l = xfPt(chest_m, ribs[i][1]);
            const p1u = xfPt(chest_m, ribs[i + 1][0]);
            const p1l = xfPt(chest_m, ribs[i + 1][1]);
            const t0 = @as(f32, @floatFromInt(i)) * 0.25;
            const t1 = @as(f32, @floatFromInt(i + 1)) * 0.25;
            b.s.ribbons.append(b.gpa, .{ .a = .{ p0l.x, p0l.y, p0l.z, t0 }, .b = .{ p0u.x, p0u.y, p0u.z, t0 }, .c = .{ p1l.x, p1l.y, p1l.z, t1 }, .d = .{ p1u.x, p1u.y, p1u.z, t1 }, .color = .{ col_m[0] * 1.35, col_m[1] * 1.35, col_m[2] * 1.35, 0.94 }, .fx = H.tx(H.vfx.vt.shared, .pan_cloud, .{ .flow = 0.35 }).pack(), .sh = .{ 0.35, 0.1, 0, 1 }, .ctr = .{ o.chest.x, o.chest.y, o.chest.z, -10.55 }, .m = .{ -1, 0, 0, 1 } }) catch {};
            b.s.ribbons.append(b.gpa, .{ .a = .{ p0u.x, p0u.y + 0.036, p0u.z, t0 }, .b = .{ p0u.x, p0u.y - 0.036, p0u.z, t0 }, .c = .{ p1u.x, p1u.y + 0.036, p1u.z, t1 }, .d = .{ p1u.x, p1u.y - 0.036, p1u.z, t1 }, .color = .{ col_rim[0] * 1.35, col_rim[1] * 1.35, col_rim[2] * 1.35, 0.92 }, .fx = .{ -1, 0, 0, 0 }, .sh = .{ 0, 0, 0, 1 }, .ctr = .{ 0, 0, 0, 0 }, .m = .{ -1, 0, 0, 1 } }) catch {};
        }
    }
}
pub fn cast(v: *H.Vfx, g: *H.Game, c: anytype) void {
    const p = H.wm(c.p);
    switch (c.a.style) {
        .aatrox_q => {
            const h = g.w.get(c.src, .hero) orelse return;
            const d2 = H.Vec2.fromAngle(c.dir);
            v.anims.get(c.src).play((&[_]*const H.rig.Clip{ &clips.q, &clips.q2, &clips.q3 })[@min(h.kit.aatrox.q_stage, 2)]);
            H.slam(v, p.add(d2.mul(0.5)), .{ .emits = &.{ .{ .kind = .smoke, .n = 3, .p = .{ .y = 1.3 }, .jitter = 0.3, .up = 0.8, .drag = 2.5, .life = .{ 0.24, 0.38 }, .s0 = 0.28, .s1 = 0.65, .col = H.k3(H.ink, 0.9), .alpha = 0.36, .add = 0 }, .{ .kind = .spark, .n = 8, .p = .{ .x = d2.x * 0.2, .y = 1.4, .z = -d2.y * 0.2 }, .jitter = 0.28, .up = 1.4, .speed = .{ 1, 3 }, .life = .{ 0.22, 0.35 }, .s0 = 0.04, .col = H.k3(P.orange_fire, 1.7), .col2 = P.blood } } });
        },
        .aatrox_w => {
            v.anims.get(c.src).play(&clips.w);
            H.slam(v, p, .{ .halo = .{ 1.0, 0.70, H.k3(P.blood, 1.3), 0.20 }, .emits = &.{ .{ .kind = .smoke, .n = 3, .p = .{ .y = 1.0 }, .jitter = 0.2, .dir = H.dir3(c.dir), .speed = .{ 0.8, 2.0 }, .drag = 2.5, .life = .{ 0.22, 0.35 }, .s0 = 0.24, .s1 = 0.55, .col = H.k3(H.ink, 0.9), .alpha = 0.34, .add = 0 }, .{ .kind = .spark, .n = 6, .p = .{ .y = 1.0 }, .jitter = 0.22, .dir = H.dir3(c.dir), .speed = .{ 1.5, 3.5 }, .life = .{ 0.16, 0.28 }, .s0 = 0.045, .col = H.k3(P.amber, 1.6) } } });
        },
        else => v.anims.get(c.src).play(clips.casts[c.slot]),
    }
}
pub fn projectile(v: *H.Vfx, b: H.Builder, pr: *const H.game.comp.Projectile, w: H.Vec3, p_vis: H.Vec2, face_vis: f32, dt: f32) void {
    _ = pr;
    const dvec = H.Vec2.fromAngle(face_vis);
    b.decalX(p_vis.sub(dvec.mul(1.1)), 1.75, 0.56, H.ink, 0.62, .trail, face_vis, 0, 0.07, 0, 0, 1);
    b.decalX(p_vis.sub(dvec.mul(0.95)), 1.50, 0.36, P.blood, 0.85, .trail, face_vis, 0, 0.09, 1, 0, 2);
    chainRibbon(b, H.at(p_vis.sub(dvec.mul(1.6)), 1.0), w, 0.24, H.tx(T, .chain, .{ .flow = 1.6 }), H.m3(P.blood, P.orange_fire, 0.60), 1.40, v.time, true);
    v.shellNow(b, .{ .kind = .spire, .c = w.sub(H.dir3(face_vis).mul(0.30)), .r = 0.34, .h = 1.20, .dir = face_vis, .tilt = 0.32, .dur = 1, .col = H.k3(P.orange_fire, 1.40), .col2 = P.blood, .a = 0.98, .tex = H.tx(H.vfx.vt.shared, .trail, .{}), .ink = true, .rim = 1.6 }, 0.35);
    v.shellNow(b, .{ .kind = .blade, .c = w, .r = 0.85, .h = 0.35, .dir = face_vis + H.pi, .half = 0.55, .dur = 1, .col = H.k3(P.blood, 1.35), .col2 = P.amber, .a = 0.92, .tex = H.tx(T, .cleave, .{}), .ink = true, .rim = 1.2 }, 0.35);
    v.part1(w, 0.38, H.k3(P.amber, 1.8));
    v.emit(.{ .kind = .smoke, .n = v.rate(36, dt), .p = w, .jitter = 0.16, .dir = H.dir3(face_vis + H.pi), .speed = .{ 1.2, 2.8 }, .spread = 0.35, .drag = 2.6, .life = .{ 0.22, 0.40 }, .s0 = 0.26, .s1 = 0.65, .col = H.k3(H.ink, 0.95), .alpha = 0.45, .add = 0, .tex = H.tx(T, .heat, .{ .flow = 0.2 }) });
    v.emit(.{ .kind = .spark, .n = v.rate(36, dt), .p = w, .jitter = 0.14, .dir = H.dir3(face_vis + H.pi), .speed = .{ 2.0, 4.5 }, .spread = 0.4, .life = .{ 0.14, 0.26 }, .s0 = 0.04, .col = H.k3(P.orange_fire, 1.9), .col2 = P.blood });
    b.light(w, H.k3(P.orange_fire, 2.2), 5.2);
}
pub fn release(v: *H.Vfx, g: *H.Game, c: anytype) void {
    const p = H.wm(c.p);
    if (c.a.style == .aatrox_e) {
        if (g.w.get(c.src, .hero)) |h| if (h.cast.slot >= 4) v.anims.get(c.src).play(&clips.e);
        H.lane(v, p, c.dir, 2.0, .{ .ink_m = .{ 0.42, 0.26, 0.56, .trail }, .cut0 = .{ 0.9, 2.5, 0.18, H.k3(P.blood, 1.45), 0.20 } });
        v.stamp(p.add(H.Vec2.fromAngle(c.dir).mul(1.2)), 1.4, 0.48, c.dir, H.tx(T, .dash, .{}), 0.32, P.dark_red, 0.85, 0);
        H.slam(v, p, .{ .emits = &.{ .{ .kind = .smoke, .n = 6, .p = .{ .y = 0.45 }, .jitter = 0.25, .dir = H.dir3(c.dir + H.pi), .speed = .{ 1.5, 3.2 }, .spread = 0.45, .drag = 3.0, .life = .{ 0.24, 0.44 }, .s0 = 0.28, .s1 = 0.72, .col = H.k3(H.ink, 0.95), .alpha = 0.48, .add = 0 }, .{ .kind = .spark, .n = 8, .p = .{ .y = 0.65 }, .jitter = 0.25, .dir = H.dir3(c.dir + H.pi), .speed = .{ 2.0, 5.0 }, .spread = 0.4, .grav = 5, .life = .{ 0.18, 0.32 }, .s0 = 0.04, .col = H.k3(P.orange_fire, 1.7), .col2 = P.blood } } });
    } else if (c.a.style == .aatrox_r) {
        v.anims.get(c.src).play(&clips.r);
        v.mark(.{ .p = p, .r = 4.2, .ry = 0, .dur = 0.36, .delay = 0.05, .col = P.orange_fire, .a = 0.60, .kind = .shock });
        for (0..8) |i| v.fissure(p, @as(f32, @floatFromInt(i)) * H.pi * 0.25 + 0.15, 2.4 + 0.4 * @as(f32, @floatFromInt(i % 3)), 0.42, 1.8, if (i % 2 == 0) P.crimson else P.orange_fire);
        for (0..10) |i| {
            const a = @as(f32, @floatFromInt(i)) * 0.628 + v.rnd() * 0.3;
            v.emit(.{ .kind = .smoke, .n = 1, .p = H.at(p.add(H.Vec2.fromAngle(a).mul(1.8)), 0.4), .dir = H.dir3(a), .speed = .{ 2.2, 4.5 }, .spread = 0.25, .up = 0.9, .drag = 2.4, .life = .{ 0.42, 0.78 }, .s0 = 0.55, .s1 = 1.45, .col = H.k3(H.ink, 0.95), .alpha = 0.52, .add = 0, .tex = H.tx(T, .heat, .{ .flow = 0.2 }) });
            v.emit(.{ .kind = .spark, .n = 2, .p = H.at(p.add(H.Vec2.fromAngle(a).mul(1.2)), 0.8), .dir = H.dir3(a), .speed = .{ 3.0, 6.5 }, .spread = 0.35, .up = 1.6, .drag = 2.2, .life = .{ 0.25, 0.48 }, .s0 = 0.055, .col = H.k3(P.orange_fire, 1.8), .col2 = P.blood });
        }
        H.slam(v, p, .{ .scorch = .{ 4.6, 4.6, 0.52, 0.88, 0, H.tx(T, .aatrox_sigil, .{}).layer + 1 }, .s0 = .{ 5.8, 0.40, P.blood }, .stamp0 = .{ 3.8, 3.8, v.rnd() * 6, H.tx(T, .aatrox_sigil, .{}), 0.45, H.k3(H.m3(P.orange_fire, P.amber, 0.45), 1.35), 1.0, 0.08 }, .shell = .{ .kind = .dome, .c = H.at(p, 0.05), .r = 4.4, .h = 2.6, .dur = 0.36, .col = H.k3(P.blood, 1.35), .col2 = H.ink, .a = 0.88, .tex = H.tx(T, .flame, .{ .flow = 1.2, .erode = 0.45 }), .ramp = &H.vfx.ramp.bloom, .s0 = 0.35, .ink = true, .rim = 1.6 }, .sprite = .{ 1.2, H.tx(T, .aatrox_sigil, .{ .erode = 0.45 }), 1.2, 4.4, 0.30, H.k3(P.orange_fire, 1.45), 0.95, 0.2 }, .flash = .{ 1.3, 1.8, H.m3(P.orange_fire, P.amber, 0.4), 0.24 }, .light = .{ 1.8, H.k3(P.orange_fire, 2.5), 7.5, 0.45 }, .emits = &.{.{ .kind = .glow, .n = 18, .p = .{ .y = 0.6 }, .jitter = 1.5, .up = 3.2, .speed = .{ 1.5, 3.8 }, .grav = 1.5, .drag = 1.4, .life = .{ 0.45, 0.9 }, .s0 = 0.20, .col = H.k3(P.orange_fire, 1.5), .col2 = P.blood, .spin = 3, .tex = H.tx(T, .ember, .{ .erode = 0.4 }) }}, .bump = 0.48 });
    }
}
pub fn kit(v: *H.Vfx, g: *H.Game, k: anytype) void {
    _ = g;
    const p = H.wm(k.p);
    const to = H.wm(k.to);
    switch (k.tag) {
        .aatrox_q => {
            const ang = k.to.angle();
            const dir = k.to.norm();
            const seg: f32 = @floatFromInt(@min(k.seg, 2));
            const sweet_p = p.add(dir.mul(([3]f32{ 5.25, 4.20, 2.0 })[@min(k.seg, 2)]));
            if (k.seg == 0) {
                H.mark2(v, p.add(dir.mul(3.125)), 3.28, 1.02, ang, 1.0, .trapezoid, 1.10, 0.62, 0.05, 0.36, H.m3(P.blood, P.orange_fire, 0.55), 0.26, 0.92, 0.07, -0.36);
                v.shell(.{ .kind = .blade, .c = H.at(p.add(dir.mul(1.8)), 0.95), .r = 4.2, .h = 0.42, .dir = ang, .half = 0.32, .roll = H.pi * 0.44, .tilt = -0.1, .dur = 0.24, .col = H.k3(P.blood, 1.35), .col2 = P.orange_fire, .a = 0.95, .tex = H.tx(T, .cleave, .{ .erode = 0.45, .flow = -2 }), .ink = true, .rim = 1.2 });
                v.splinter(H.at(p, 0.85), H.dir3(ang), 6.2, 0.26, H.k3(P.blood, 1.5), 0.22, .cut);
                for (0..3) |i| v.fissure(p.add(dir.mul(0.8)), ang + (@as(f32, @floatFromInt(i)) - 1) * 0.09, 5.4, 0.42, 1.3, if (i == 1) P.orange_fire else P.blood);
                v.tiles(p.add(dir.mul(3.2)), 1.5, ang, 0.35, 6, H.style.soot, 0.34, 0.75, 0.02);
                v.stamp(p.add(dir.mul(3.2)), 3.1, 0.75, ang, H.tx(T, .dash, .{}), 0.42, P.blood, 0.95, 0);
                v.shards(sweet_p, 0.4, 8, H.style.soot, 5.5, 0.20);
                v.shards(sweet_p, 0.4, 5, P.blood, 6.2, 0.18);
            } else if (k.seg == 1) {
                H.mark2(v, p.add(dir.mul(2.60)), 2.52, 2.95, ang, 0.385, .trapezoid, 1.15, 0.60, 0.05, 0.333, H.m3(P.blood, P.orange_fire, 0.55), 0.30, 0.92, 0.07, -0.333);
                for (0..4) |i| {
                    const edge_p = sweet_p.add(H.Vec2.init(-dir.y, dir.x).mul((@as(f32, @floatFromInt(i)) - 1.5) * 1.25));
                    v.fissure(edge_p.sub(dir.mul(0.55)), ang + (@as(f32, @floatFromInt(i)) - 1.5) * 1.25 * 0.06, 1.35, 0.42, 1.25, if (i % 2 == 0) P.blood else P.orange_fire);
                    v.shards(edge_p, 0.32, 2, H.style.soot, 5.4, 0.21);
                    v.shards(edge_p, 0.28, 2, if (i % 2 == 0) P.orange_fire else P.blood, 6.0, 0.19);
                }
            } else H.slam(v, sweet_p, .{ .swirl = .{ 3.0, 1.4, 0.68, 0.05 }, .s0 = .{ 3.2, 0.34, P.blood }, .s1 = .{ 1.65, 0.28, P.orange_fire }, .stamp0 = .{ 3.0, 3.0, ang, H.tx(T, .cleave_sweet, .{ .erode = -0.3 }), 0.48, H.k3(H.m3(P.blood, P.orange_fire, 0.45), 1.25), 0.95, 0.15 }, .shell = .{ .kind = .dome, .c = H.at(sweet_p, 0.05), .r = 3.05, .h = 1.95, .dur = 0.34, .col = H.k3(P.blood, 1.35), .col2 = H.ink, .a = 0.92, .tex = H.tx(T, .cleave_sweet, .{ .erode = 0.45 }), .ramp = &H.vfx.ramp.bloom, .s0 = 0.35, .ink = true, .rim = 1.6 }, .shell2 = .{ .kind = .dome, .c = H.at(sweet_p, 0.08), .r = 1.50, .h = 1.55, .dur = 0.28, .col = H.k3(P.orange_fire, 1.6), .col2 = P.blood, .a = 0.90, .tex = H.tx(T, .flame, .{ .erode = 0.4 }), .ramp = &H.vfx.ramp.bloom, .s0 = 0.4, .rim = 1.8 }, .fiss = .{ 7, ang, 2.8, 0.48, 1.7, P.blood, P.orange_fire }, .tiles0 = .{ 1.5, 0, H.pi, 8, H.style.soot, 0.42, 0.9, 0.02 }, .tiles1 = .{ 2.5, 0, H.pi, 10, H.style.clay, 0.38, 0.95, 0.04 }, .shards0 = .{ 0.6, 14, H.style.soot, 6.8, 0.26 }, .shards1 = .{ 0.6, 8, P.blood, 7.2, 0.22 }, .emits = &.{.{ .kind = .smoke, .n = 9, .p = .{ .y = 0.35 }, .jitter = 0.6, .up = 0.9, .speed = .{ 2.0, 4.5 }, .drag = 2.6, .life = .{ 0.45, 0.85 }, .s0 = 0.55, .s1 = 1.45, .col = H.k3(H.ink, 0.95), .alpha = 0.54, .add = 0, .tex = H.tx(T, .heat, .{ .flow = 0.2 }) }} });
            const sd = ([3][2]f32{ .{ 1.0, 0.85 }, .{ 0.85, 2.1 }, .{ 2.7, 2.7 } })[@min(k.seg, 2)];
            const srot: f32 = if (k.seg >= 2) v.rnd() * 6 else ang;
            H.slam(v, sweet_p, .{ .scorch = .{ sd[0], sd[1], 1.4, 0.65, srot, H.tx(T, .scorch, .{}).layer + 1 }, .stamp0 = .{ sd[0] * 0.9, sd[1] * 0.9, srot, H.tx(T, .scorch, .{}), 1.3, H.m3(P.blood, P.orange_fire, 0.35), 0.9, 0 }, .sprite = .{ 0.85, H.tx(T, .strike, .{ .erode = 0.5 }), 0.75, 1.9 + 0.35 * seg, 0.20, H.k3(P.orange_fire, 1.35), 1, 0 }, .flecks = .{ 0.5, 14 + 4 * @as(usize, k.seg), P.orange_fire, 8.5 }, .flash = .{ 0.75, 1.25 + 0.25 * seg, H.m3(P.orange_fire, P.amber, 0.4), 0.20 }, .light = .{ 1.2, H.k3(P.blood, 2.2), 5.5 + seg, 0.30 }, .emits = &.{ .{ .kind = .glow, .n = 8 + 4 * @as(usize, k.seg), .p = .{ .y = 0.55 }, .jitter = 0.5, .up = 2.6, .speed = .{ 1.2, 3.5 }, .grav = 1.5, .drag = 1.4, .life = .{ 0.45, 0.9 }, .s0 = 0.16, .col = H.k3(P.orange_fire, 1.5), .col2 = P.blood, .spin = 3, .tex = H.tx(T, .ember, .{ .erode = 0.4 }) }, .{ .kind = .smoke, .n = 5, .p = .{ .y = 0.35 }, .jitter = 0.4, .up = 0.7, .drag = 2.8, .life = .{ 0.35, 0.65 }, .s0 = 0.42, .s1 = 1.05, .col = H.k3(H.ink, 0.95), .alpha = 0.46, .add = 0 } }, .bump = 0.20 + 0.08 * seg });
        },
        .aatrox_tether => {
            const wc = wCage(p, k.to.angle());
            H.mark2(v, wc.c, wc.r, wc.ry, k.to.angle(), wc.ratio, .trapezoid, 0.28, 0.62, 0.05, 0.001, P.orange_fire, 0.24, 0.72, 0.064, 0.001);
            H.slam(v, p, .{ .scorch = .{ 0.90, 0.90, 0.45, 0.72, 0, 0 }, .stamp0 = .{ 0.95, 0.95, 0, H.tx(T, .bind, .{}), 0.42, P.blood, 0.92, 0.45 }, .fiss = .{ 3, 0, 1.05, 0.30, 0.7, P.crimson, P.crimson }, .flash = .{ 1.0, 1.15, P.orange_fire, 0.20 }, .emits = &.{.{ .kind = .smoke, .n = 6, .p = .{ .y = 0.4 }, .jitter = 0.35, .up = 0.8, .drag = 2.6, .life = .{ 0.3, 0.6 }, .s0 = 0.35, .s1 = 0.95, .col = H.k3(H.ink, 0.95), .alpha = 0.46, .add = 0 }} });
        },
        .aatrox_pull => {
            const seg = p.dist(to);
            if (seg > 0.05) {
                const ang = p.sub(to).angle();
                v.splinter(H.at(to, 1.0), H.dir3(ang), seg, 0.16, H.k3(P.orange_fire, 1.7), 0.22, .cut);
                H.lane(v, to, ang, seg, .{ .ink_m = .{ 0.48, 0.34, 0.62, .trail }, .lit_m = .{ 0.42, 0.30, P.blood, 0.88, .trail }, .tiles = .{ 0, 0.6, 0.4, 5, H.style.soot, 0.32, 0.75, 0 }, .stamp0 = .{ 0.38, H.tx(T, .chain, .{}), 0.35, H.m3(P.blood, P.orange_fire, 0.5), 1.0 }, .stamp1 = .{ 0.58, H.tx(T, .chain_glow, .{}), 0.32, P.orange_fire, 0.9 } });
            }
            H.slam(v, p, .{ .flecks = .{ 0.9, 14, P.blood, 7.5 }, .flash = .{ 1.0, 1.35, H.m3(P.orange_fire, P.amber, 0.3), 0.22 }, .emits = &.{.{ .kind = .smoke, .n = 6, .p = .{ .y = 0.5 }, .jitter = 0.35, .up = 1.0, .drag = 2.6, .life = .{ 0.35, 0.65 }, .s0 = 0.38, .s1 = 0.95, .col = H.k3(H.ink, 0.95), .alpha = 0.48, .add = 0 }}, .bump = 0.22 });
        },
        .aatrox_ult => H.slam(v, p, .{ .s0 = .{ 2.8, 0.32, P.orange_fire }, .halo = .{ 1.5, 1.65, H.k3(P.blood, 1.4), 0.28 }, .motes = .{ 0.4, 12, 1.4, P.orange_fire, 3.8 } }),
        else => {},
    }
}
pub fn live(v: *H.Vfx, b: H.Builder, g: *H.Game, h: anytype, e: H.game.Entity, team: u8, st: *H.anim.State, p: H.Vec2, face: f32, dash: ?f32, dt: f32) void {
    _ = .{ e, face, team };
    const pk = &h.kit.aatrox;
    if (st.clip) |c| {
        const is_q = H.inClips(c, &.{ &clips.q, &clips.q2, &clips.q3 });
        const env = if (is_q or c == &clips.attack_a or c == &clips.attack_b) H.swingEnv(st.clip_t - c.hit, -0.13, 0.18, 14, 9) else 0;
        if (env > 0) {
            H.ribbonInk(v, b, swing_tex, &st.trail, st.nt, 26, if (is_q) 0.56 else 0.38, 0.26, if (is_q) H.m3(P.blood, P.crimson, 0.35) else H.m3(P.dark_red, P.blood, 0.6), env * (if (is_q) @as(f32, 0.96) else 0.85));
            if (is_q) {
                H.ribbon(v, b, swing_tex, &st.trail, st.nt, 22, 0.26, 0.22, H.m3(P.blood, P.orange_fire, if (pk.ult_t > 0) 0.55 else 0.35), env * 1.15);
                if (st.out) |o| v.flecks(o.head, .init(0, 0.5, 0), v.rate(75, dt), P.orange_fire, 4.5);
            }
        }
    }
    if (h.cast.slot == 0) {
        const f = H.castFrac(h, 0);
        const qs = ([_]struct { dist: f32, r: f32, ry: f32, kind: H.vfx.DK, param: f32, seed: f32, base_a: f32, top_da: f32 }{ .{ .dist = 3.125, .r = 3.28, .ry = 1.02, .kind = .trapezoid, .param = 1.0, .seed = 0.36, .base_a = 0.54, .top_da = 0.28 }, .{ .dist = 2.60, .r = 2.52, .ry = 2.95, .kind = .trapezoid, .param = 0.385, .seed = 0.333, .base_a = 0.54, .top_da = 0.28 }, .{ .dist = 2.0, .r = 3.41, .ry = 3.41, .kind = .darkin_ring, .param = 0.467, .seed = 4.0, .base_a = 0.56, .top_da = 0.26 } })[@min(pk.q_stage, 2)];
        const ctr = p.add(H.Vec2.fromAngle(pk.q_dir).mul(qs.dist));
        H.decal2(b, ctr, qs.r, qs.ry, pk.q_dir, qs.param, qs.kind, H.ink, qs.base_a + 0.18 * f, 0.05, 0, P.blood, qs.base_a + 0.06 + 0.24 * f, 0.06, f, qs.seed);
        b.decalX(ctr, qs.r, qs.ry, H.m3(P.blood, P.flame, 0.25 + 0.55 * f), qs.base_a - 0.02 + qs.top_da * f, qs.kind, pk.q_dir, qs.param, 0.072, 1, f, -qs.seed);
        if (st.out) |o| {
            v.part1(o.head, 0.45 + 0.55 * f, H.k3(P.orange_fire, 1.15 * f));
            b.light(o.head, H.k3(P.blood, 1.5 * f), 4.0);
        }
    }
    if (pk.passive_cd <= 0) if (st.out) |o| {
        H.dualLine(v, b, o.grip, o.head, 0.042, P.blood, 0.85, 0.018, P.orange_fire, 0.80);
        v.emit(.{ .kind = .glow, .n = v.rate(14, dt), .p = o.head, .jitter = 0.14, .up = 0.5, .drag = 1.5, .life = .{ 0.18, 0.34 }, .s0 = 0.055, .col = H.k3(P.blood, 1.7), .col2 = P.orange_fire });
        v.emit(.{ .kind = .glow, .n = v.rate(4, dt), .p = o.head, .jitter = 0.18, .up = 0.6, .drag = 1.5, .life = .{ 0.35, 0.65 }, .s0 = 0.11, .col = H.k3(P.crimson, 1.3), .col2 = P.orange_fire, .spin = 3, .tex = H.tx(T, .ember, .{ .erode = 0.4 }) });
    } else v.emit(.{ .kind = .glow, .n = v.rate(12, dt), .p = H.at(p, 1.4), .jitter = 0.16, .up = 0.5, .drag = 1.5, .life = .{ 0.18, 0.34 }, .s0 = 0.055, .col = H.k3(P.blood, 1.7), .col2 = P.orange_fire });
    if (pk.tether_t > 0 and g.aliveUnit(pk.tether_dst) != null) {
        const dp = H.wm(g.w.get(pk.tether_dst, .pos).?.p);
        const tp = H.wm(pk.tether_p);
        const wc = wCage(tp, pk.tether_dir);
        const prog = H.frac(pk.tether_t, H.data.aatrox.w_tether_t);
        const ccol = H.m3(P.blood, P.orange_fire, prog * 0.55);
        H.decal2(b, wc.c, wc.r, wc.ry, pk.tether_dir, wc.ratio, .trapezoid, H.ink, 0.62 + 0.22 * prog, 0.05, 0, ccol, 0.65 + 0.28 * prog, 0.064, prog, 0.0);
        b.decalX(tp, 0.80, 0.80, H.ink, 0.82, .swirl, v.time * 2.5, 0, 0.070, 0, 0.3, 1);
        b.decalX(tp, 0.72, 0.72, ccol, 0.85, .glow, 0, 0, 0.076, 1, 0, 1);
        chainRibbon(b, H.at(tp, 0.28), H.at(dp, 1.05), 0.16, H.tx(T, .chain, .{ .flow = 1.2 }), ccol, 1.25, v.time, true);
        v.line(b, H.at(tp, 0.28), H.at(dp, 1.05), 0.022, P.amber, 0.90);
        v.emit(.{ .kind = .spark, .n = v.rate(20, dt), .p = H.at(dp, 1.0), .jitter = 0.25, .up = 0.8, .life = .{ 0.14, 0.26 }, .s0 = 0.04, .col = H.k3(P.orange_fire, 1.8), .col2 = P.blood });
    }
    if (dash) |d| {
        H.decal2(b, p.sub(H.Vec2.fromAngle(d).mul(1.0)), 1.35, 0.45, d, 0, .trail, H.ink, 0.56, 0.35, 0, P.dark_red, 0.72, 0.42, 0, 1);
        v.emit(.{ .kind = .smoke, .n = v.rate(26, dt), .p = H.at(p, 0.45), .jitter = 0.2, .dir = H.dir3(d + H.pi), .speed = .{ 1, 2.5 }, .drag = 3, .life = .{ 0.22, 0.42 }, .s0 = 0.24, .s1 = 0.60, .col = H.k3(H.ink, 0.95), .alpha = 0.38, .add = 0 });
        v.emit(.{ .kind = .glow, .n = v.rate(28, dt), .p = H.at(p, 0.85), .jitter = 0.2, .dir = H.dir3(d + H.pi), .speed = .{ 1, 2.5 }, .life = .{ 0.12, 0.22 }, .s0 = 0.075, .col = H.k3(P.blood, 1.6), .col2 = P.orange_fire });
    }
    if (pk.ult_t > 0) {
        if (st.out) |o| {
            drawWings(b, &o, st.run, v.time);
            H.dualLine(v, b, o.grip, o.head, 0.048, P.orange_fire, 0.90, 0.022, P.amber, 0.85);
        }
        b.ring(p, 1.50, 0.07, P.blood, 0.38 + 0.22 * (0.5 + 0.5 * @sin(v.time * 6.0)));
        v.emit(.{ .kind = .smoke, .n = v.rate(14, dt), .p = H.at(p, 0.35), .jitter = 0.50, .flat = true, .up = 1.1, .drag = 1.6, .life = .{ 0.45, 0.85 }, .s0 = 0.34, .s1 = 0.88, .col = H.k3(H.ink, 0.95), .alpha = 0.42, .add = 0, .spin = 1, .tex = H.tx(T, .heat, .{ .flow = 0.15 }) });
        v.emit(.{ .kind = .glow, .n = v.rate(24, dt), .p = H.at(p, 0.5), .jitter = 0.65, .flat = true, .up = 2.6, .drag = 1.0, .life = .{ 0.35, 0.72 }, .s0 = 0.075, .s1 = 0.01, .col = H.k3(P.blood, 1.8), .col2 = P.orange_fire });
        v.emit(.{ .kind = .glow, .n = v.rate(6, dt), .p = H.at(p, 0.5), .jitter = 0.65, .flat = true, .up = 0.8, .drag = 2, .life = .{ 0.45, 0.75 }, .s0 = 0.48, .s1 = 0.82, .col = H.k3(P.dark_red, 1.1), .col2 = P.orange_fire, .tex = H.tx(T, .flame, .{ .flow = 0.5, .erode = 0.4 }) });
        b.light(H.at(p, 1.5), H.k3(P.blood, 1.35), 4.6);
    }
}
fn wCage(tp: H.Vec2, dir: f32) struct { c: H.Vec2, r: f32, ry: f32, ratio: f32 } {
    const c = H.data.aatrox.w_cage;
    return .{ .c = tp.add(H.Vec2.fromAngle(dir).mul((c.far - c.near) * 0.5 * H.toM)), .r = (c.near + c.far) * 0.5 * H.toM / 0.88, .ry = (c.far_hw * H.toM) / 0.84, .ratio = c.near_hw / c.far_hw };
}
