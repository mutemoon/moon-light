//! Character rig: authored poses are hand/foot targets plus torso angles; IK and held-item orientation do the rest.
//! Space: +x forward, +y up, +z right, character two units tall. Positive rz leans back, positive ry turns left.
const std = @import("std");
const math = @import("math");
const sk = @import("skeleton.zig");
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Bn = sk.Bone;
pub const V = [3]f32;

/// One key pose. Defaults are 磐's stance, so a key only states what differs.
pub const Pose = struct {
    hip: V = .{ 0, -0.06, 0 }, // pelvis offset
    hip_r: V = .{ 0, 0, 0.06 }, // rz, rx, ry
    spine: V = .{ -0.02, 0, 0 },
    chest: V = .{ -0.02, 0, -0.04 },
    head: V = .{ 0.04, 0.06, -0.10 },
    hand_r: V = .{ 0.34, -0.27, 0.12 }, // wrist relative to the shoulder, in chest space
    hand_l: V = .{ 0.16, -0.46, -0.10 },
    weapon: V = .{ 3.12, 0.02, 0 }, // rz, rx, ry in chest space; 0 = head up, -pi/2 forward, pi planted
    shield: V = .{ 0, 0, 0 },
    foot_r: V = .{ -0.13, 0.10, 0.20 }, // ankle, in root space
    foot_l: V = .{ 0.18, 0.10, -0.20 },
    toe: V = .{ 0, 0, 0 }, // right pitch, left pitch, unused
    /// rgb-free effect channels: kiln-mouth glow, seam heat, shell openness (0 closed .. 1 orbiting)
    fx: V = .{ 0, 0, 0 },
};
pub const Ease = enum { linear, in, out, io, snap, over };

fn curve(e: Ease, x: f32) f32 {
    const t = std.math.clamp(x, 0, 1);
    return switch (e) {
        .linear => t,
        .in => t * t * t,
        .out => 1 - (1 - t) * (1 - t) * (1 - t),
        .io => t * t * (3 - 2 * t),
        .snap => 1 - std.math.pow(f32, 1 - t, 5),
        .over => blk: { // overshoots ~8% then settles
            const u = t - 1;
            break :blk 1 + 2.2 * u * u * u + 1.2 * u * u;
        },
    };
}

/// `e` eases the segment that ends at this key.
pub const Key = struct { t: f32, e: Ease = .io, p: Pose };
/// Per-hero locomotion (docs/art.md 体型与步态): rhythm, foot path, pelvis, running upper-body posture.
pub const Gait = struct {
    asym: f32 = 0, // 0 = symmetric; warden keeps 0.08 heavy left stride
    stride_k: f32 = 1.0, // step length; at a given speed shorter steps come faster
    stance: f32 = 0.54, // share of a cycle a foot is down; below 0.5 both feet leave the ground
    width: f32 = 1.0, // foot spacing
    lift: f32 = 1.0, // swing-foot clearance
    drop: f32 = 1.0, // pelvis sink as a foot takes the load
    sway: f32 = 1.0, // pelvis side shift and roll
    bounce: f32 = 0.0,
    swing_r: f32 = 0.05,
    swing_l: f32 = 0.14,
    hand_r: V = .{ 0.10, -0.34, 0.20 },
    hand_l: V = .{ 0.16, -0.42, -0.08 },
    weapon: V = .{ 2.00, 0.25, -0.10 },
    shield: V = .{ 0, 0, 0 },
    torso_pitch: f32 = -0.08,
    torso_roll: f32 = 0.4,
};
/// One hero's clips, as the animator asks for them (clips_<id>.zig).
pub const Set = struct {
    stance: Pose = .{},
    attack_a: *const Clip,
    attack_b: *const Clip,
    casts: [4]*const Clip,
    fidget: *const Clip,
    death: *const Clip,
    /// Held for the length of a dash.
    dash: Pose,
    /// Crouched on a trunk or a wall, about to spring (隙); null for heroes who never perch.
    perch: ?Pose = null,
    /// Forward pitch of the whole carriage at rest and on the move, radians.
    lean: f32 = 0,
    /// The cast whose windup cracks the body open (磐's R).
    burst: ?*const Clip = null,
    /// Weapon & offhand tips in bone-local space (used for 3D trails and particles).
    weapon_tip: V = .{ 0, 0.76, 0 },
    offhand_tip: V = .{ 0, 0.45, 0 },
    dual_trail: bool = false,
    kick_trail: bool = false,
    gait: Gait = .{},
    recall: ?*const Clip = null,
};
pub const Clip = struct {
    keys: []const Key,
    /// Time of the hit; must equal the ability's windup.
    hit: f32,
    blend_in: f32 = 0.07,
    blend_out: f32 = 0.22,

    pub fn length(c: *const Clip) f32 {
        return c.keys[c.keys.len - 1].t;
    }
    pub fn sample(c: *const Clip, t: f32) Pose {
        if (t <= c.keys[0].t) return c.keys[0].p;
        for (c.keys[1..], 1..) |k, i| if (t < k.t) {
            const a = c.keys[i - 1];
            return lerp(a.p, k.p, curve(k.e, (t - a.t) / (k.t - a.t)));
        };
        return c.keys[c.keys.len - 1].p;
    }
    /// 0..1 influence at time t.
    pub fn weight(c: *const Clip, t: f32) f32 {
        const in = std.math.clamp(t / c.blend_in, 0, 1);
        const out = std.math.clamp((c.length() - t) / c.blend_out, 0, 1);
        return curve(.io, @min(in, out));
    }
};

pub fn lerp(a: Pose, b: Pose, t: f32) Pose {
    var r: Pose = undefined;
    r.weapon = slerp(a.weapon, b.weapon, t);
    r.shield = slerp(a.shield, b.shield, t);
    inline for (comptime @typeInfo(Pose).@"struct".field_names) |n| {
        if (comptime std.mem.eql(u8, n, "weapon") or std.mem.eql(u8, n, "shield")) continue;
        for (0..3) |i| @field(r, n)[i] = @field(a, n)[i] + (@field(b, n)[i] - @field(a, n)[i]) * t;
    }
    return r;
}

const Quat = [4]f32; // x y z w
fn qmul(a: Quat, b: Quat) Quat {
    return .{
        a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
        a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
        a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
        a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
    };
}
fn quat(r: V) Quat {
    const z: Quat = .{ 0, 0, @sin(r[0] / 2), @cos(r[0] / 2) };
    const x: Quat = .{ @sin(r[1] / 2), 0, 0, @cos(r[1] / 2) };
    const y: Quat = .{ 0, @sin(r[2] / 2), 0, @cos(r[2] / 2) };
    return qmul(y, qmul(x, z));
}
/// Shortest-arc blend of two (rz, rx, ry) orientations: held items swing the short way round.
fn slerp(a: V, b: V, t: f32) V {
    if (t <= 0) return a;
    if (t >= 1) return b;
    const p = quat(a);
    var q = quat(b);
    var d = p[0] * q[0] + p[1] * q[1] + p[2] * q[2] + p[3] * q[3];
    if (d < 0) {
        for (&q) |*x| x.* = -x.*;
        d = -d;
    }
    var k0 = 1 - t;
    var k1 = t;
    if (d < 0.9995) {
        const th = std.math.acos(d);
        k0 = @sin((1 - t) * th) / @sin(th);
        k1 = @sin(t * th) / @sin(th);
    }
    var m: Quat = undefined;
    for (0..4) |i| m[i] = p[i] * k0 + q[i] * k1;
    const l = 1 / @sqrt(m[0] * m[0] + m[1] * m[1] + m[2] * m[2] + m[3] * m[3]);
    const x = m[0] * l;
    const y = m[1] * l;
    const z = m[2] * l;
    const w = m[3] * l;
    const r12 = 2 * (y * z - w * x);
    return .{
        std.math.atan2(2 * (x * y + w * z), 1 - 2 * (x * x + z * z)),
        -std.math.asin(std.math.clamp(r12, -1, 1)),
        std.math.atan2(2 * (x * z + w * y), 1 - 2 * (x * x + y * y)),
    };
}

/// Free joints that follow physics rather than keys.
pub const Loose = struct { cape: [5]V = @splat(.{ 0, 0, 0 }), skirt: [4]V = @splat(.{ 0, 0, 0 }) };

pub const Out = struct {
    skin: [sk.count]Mat4,
    world: [sk.count]Mat4 = @splat(Mat4.identity),
    /// World-space points effects attach to.
    head: Vec3, // weapon head
    skull: Vec3,
    grip: Vec3,
    off_head: Vec3,
    off_grip: Vec3,
    foot_r: Vec3,
    foot_l: Vec3,
    shield: Vec3,
    chest: Vec3,
};

fn v(a: V) Vec3 {
    return .init(a[0], a[1], a[2]);
}
fn rot(r: V) Mat4 {
    return Mat4.rotY(r[2]).mul(Mat4.rotX(r[1])).mul(Mat4.rotZ(r[0]));
}
fn pt(m: Mat4, p: Vec3) Vec3 {
    const r = m.apply(p);
    return .init(r[0], r[1], r[2]);
}
fn dirOf(m: Mat4, p: Vec3) Vec3 {
    return pt(m, p).sub(pt(m, .{}));
}
/// Orthonormal frame with -y along `down` and x near `fwd`, scaled by k.
fn frame(at: Vec3, down: Vec3, fwd: Vec3, k: f32) Mat4 {
    const y = down.norm().mul(-1);
    const z = fwd.cross(y).norm();
    const x = y.cross(z);
    return .{ .m = .{ x.x * k, x.y * k, x.z * k, 0, y.x * k, y.y * k, y.z * k, 0, z.x * k, z.y * k, z.z * k, 0, at.x, at.y, at.z, 1 } };
}

const Limb = struct { upper: Mat4, lower: Mat4, end: Vec3 };
/// Two-bone IK. `pole` is the direction the joint bends toward; `fwd` orients the limb's front.
fn limb(a: Vec3, target: Vec3, l1: f32, l2: f32, pole: Vec3, fwd: Vec3, k: f32) Limb {
    var d = target.sub(a);
    const raw = @sqrt(d.dot(d));
    const len = std.math.clamp(raw, @abs(l1 - l2) + 0.02 * k, (l1 + l2) * 0.998);
    d = d.mul(1 / @max(raw, 1e-5));
    const end = a.add(d.mul(len));
    const x = (l1 * l1 - l2 * l2 + len * len) / (2 * len);
    const h = @sqrt(@max(0, l1 * l1 - x * x));
    const side = pole.sub(d.mul(pole.dot(d))).norm();
    const j = a.add(d.mul(x)).add(side.mul(h));
    return .{ .upper = frame(a, j.sub(a), fwd, k), .lower = frame(j, end.sub(j), fwd, k), .end = end };
}

pub fn solve(hero: usize, root: Mat4, p: Pose, l: Loose) Out {
    return solveEx(hero, root, p, l, .{ 0, 0.76, 0 }, .{ 0, 0.45, 0 });
}

pub fn solveEx(hero: usize, root: Mat4, p: Pose, l: Loose, tip_r: V, tip_l: V) Out {
    const piv = sk.pivots(hero);
    const k = @sqrt(root.m[0] * root.m[0] + root.m[1] * root.m[1] + root.m[2] * root.m[2]);
    var w: [sk.count]Mat4 = undefined;
    const B = struct {
        fn i(b: Bn) usize {
            return @intFromEnum(b);
        }
        fn child(ww: *[sk.count]Mat4, pv: [sk.count]V, b: Bn, r: Mat4) void {
            const par = sk.parent[i(b)];
            const o = v(pv[i(b)]).sub(v(pv[par]));
            ww[i(b)] = ww[par].mul(Mat4.translate(o.x, o.y, o.z)).mul(r);
        }
    };
    w[B.i(.hips)] = root.mul(Mat4.translate(p.hip[0], piv[0][1] + p.hip[1], p.hip[2])).mul(rot(p.hip_r));
    B.child(&w, piv, .spine, rot(p.spine));
    B.child(&w, piv, .chest, rot(p.chest));
    B.child(&w, piv, .neck, rot(.{ p.head[0] * 0.4, p.head[1] * 0.4, p.head[2] * 0.4 }));
    B.child(&w, piv, .head, rot(.{ p.head[0] * 0.6, p.head[1] * 0.6, p.head[2] * 0.6 }));
    const chest = w[B.i(.chest)];

    for ([_]f32{ -1, 1 }) |sd| {
        // Arm
        const ai = B.i(if (sd < 0) .arm_l else .arm_r);
        const hand = if (sd < 0) p.hand_l else p.hand_r;
        const sh = v(piv[ai]).sub(v(piv[B.i(.chest)]));
        const a1 = piv[ai][1] - piv[ai + 1][1];
        const a2 = piv[ai + 1][1] - piv[ai + 2][1];
        const arm = limb(pt(chest, sh), pt(chest, sh.add(v(hand))), a1 * k, a2 * k, dirOf(chest, .init(-0.75, -0.35, sd * 0.55)), dirOf(chest, .init(1, 0, 0)), k);
        w[ai] = arm.upper;
        w[ai + 1] = arm.lower;
        w[ai + 2] = arm.lower.mul(Mat4.translate(0, -a2, 0));
        // Leg
        const li = B.i(if (sd < 0) .thigh_l else .thigh_r);
        const foot = if (sd < 0) p.foot_l else p.foot_r;
        const pitch = if (sd < 0) p.toe[1] else p.toe[0];
        const splay = -sd * 0.16;
        const ankle = pt(root, v(foot));
        const fw = dirOf(root, .init(@cos(splay), 0, -@sin(splay)));
        const leg = limb(pt(w[0], v(piv[li]).sub(v(piv[0]))), ankle, (piv[li][1] - piv[li + 1][1]) * k, (piv[li + 1][1] - piv[li + 2][1]) * k, fw.add(dirOf(root, .init(0, 0.1, sd * 0.15))), fw, k);
        w[li] = leg.upper;
        w[li + 1] = leg.lower;
        w[li + 2] = frame(leg.end, dirOf(root, .init(0, -1, 0)), fw, k).mul(Mat4.rotZ(pitch));
        // Held item: sits in the fist, oriented in chest space
        const b: Bn = if (sd < 0) .offhand else .weapon;
        const grip = pt(w[ai + 2], .init(0, -0.09, 0));
        var m = chest.mul(rot(if (sd < 0) p.shield else p.weapon));
        m.m[12] = grip.x;
        m.m[13] = grip.y;
        m.m[14] = grip.z;
        w[B.i(b)] = m;
        const sb = B.i(if (sd < 0) .shell_l else .shell_r);
        B.child(&w, piv, @enumFromInt(sb), Mat4.identity);
        if (sd < 0) { // the porcelain shoulder rides between chest and arm
            const up = Vec3.init(arm.upper.m[4] / k, arm.upper.m[5] / k, arm.upper.m[6] / k);
            const mid = dirOf(chest, .init(0, 1, 0)).norm().mul(2.2).add(up).norm();
            w[sb] = frame(pt(w[sb], .{}), mid.mul(-1), dirOf(chest, .init(1, 0, 0)), k);
        }
    }
    for (0..5) |i| B.child(&w, piv, @enumFromInt(B.i(.cape0) + i), rot(l.cape[i]));
    for (0..4) |i| B.child(&w, piv, @enumFromInt(B.i(.skirt_f) + i), rot(l.skirt[i]));
    for (0..6) |i| B.child(&w, piv, @enumFromInt(B.i(.shell0) + i), Mat4.identity);

    // Shell openness: sherds leave the body and orbit it.
    if (p.fx[2] > 0.001) {
        const o = p.fx[2];
        for (0..8) |i| {
            const b = B.i(.shell0) + i;
            const fi: f32 = @floatFromInt(i);
            const oi = std.math.clamp((o - fi * 0.025) / @max(1.0 - fi * 0.025, 0.25), 0, 1);
            const base = if (i < 6) sk.vat.mid(i) else (if (i == 6) @as(f32, -2.4) else -1.4);
            const a = base + p.fx[1] * 1.0;
            const r = 0.38 + oi * (0.62 + 0.16 * @sin(fi * 2.4) + 0.035 * @sin(p.fx[1] * 2.4 + fi));
            const y = 1.12 + oi * (0.22 * @sin(fi * 1.9 + p.fx[1] * 1.3) + (if (i >= 6) @as(f32, 0.35) else 0));
            const spin = oi * (0.5 * @sin(fi * 3.1 + p.fx[1] * 0.8));
            const c = Mat4.translate(p.hip[0], y - 0.0, p.hip[2]).mul(Mat4.rotY(-a)).mul(Mat4.translate(r, 0, 0)).mul(Mat4.rotZ(spin + oi * 0.25)).mul(Mat4.rotX(spin * 1.4)).mul(Mat4.rotY(base));
            const free = root.mul(c);
            w[b] = mixM(w[b], free, @min(1, oi * 3));
        }
    }
    var out: Out = undefined;
    out.world = w;
    for (0..sk.count) |i| out.skin[i] = w[i].mul(Mat4.translate(-piv[i][0], -piv[i][1], -piv[i][2]));
    out.head = pt(w[B.i(.weapon)], v(tip_r));
    out.skull = pt(w[B.i(.head)], .init(0, 0.22, 0));
    out.grip = pt(w[B.i(.weapon)], .{});
    out.off_head = pt(w[B.i(.offhand)], v(tip_l));
    out.off_grip = pt(w[B.i(.offhand)], .{});
    out.foot_r = pt(w[B.i(.foot_r)], .init(0.18, -0.05, 0));
    out.foot_l = pt(w[B.i(.foot_l)], .init(0.18, -0.05, 0));
    out.shield = pt(w[B.i(.shell_l)], .init(0.1, 0, -0.1));
    out.chest = pt(chest, .init(0.1, 0.02, 0));
    return out;
}

pub fn applyRoot(o: *Out, xf: Mat4) void {
    for (&o.skin) |*m| m.* = xf.mul(m.*);
    for (&o.world) |*m| m.* = xf.mul(m.*);
    inline for (.{ "head", "skull", "grip", "off_head", "off_grip", "foot_r", "foot_l", "shield", "chest" }) |f| {
        @field(o, f) = pt(xf, @field(o, f));
    }
}

fn mixM(a: Mat4, b: Mat4, t: f32) Mat4 {
    var r: Mat4 = undefined;
    for (0..16) |i| r.m[i] = a.m[i] + (b.m[i] - a.m[i]) * t;
    return r;
}
