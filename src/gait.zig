//! Walking ground contact: stride from speed, planted feet, the pelvis riding whichever foot carries the load.
//! Local rig space (rig.zig): +x forward, +y up, +z right; feet in root space, two units tall.
const std = @import("std");
const rig = @import("rig.zig");
const pi = std.math.pi;

/// Share of a cycle each foot spends on the ground: a little double support, never airborne.
pub const stance: f32 = 0.54;
/// The heavy left side lands late: right-to-left takes longer than left-to-right.
const left_at: f32 = pi * 1.08;
const full: f32 = 0.27; // half-stride at a jog; legs this short reach no further
const ref_speed: f32 = 3.25; // metres per second

/// Half-stride in rig units for a ground speed in metres per second: short steps when slow.
pub fn stride(speed: f32) f32 {
    return full * std.math.clamp(0.45 + 0.55 * speed / ref_speed, 0.45, 1.08);
}

/// Phase radians per metre walked, so a planted foot keeps pace with the ground.
pub fn rate(half: f32, scale: f32) f32 {
    return rateStyled(half, scale, .{});
}

/// `rate` for a hero's gait: its step length and ground contact set the cadence.
pub fn rateStyled(half: f32, scale: f32, g: rig.Gait) f32 {
    return 2 * pi * g.stance / (2 * half * g.stride_k * scale);
}

pub const Lower = struct {
    pose: rig.Pose,
    /// Right foot ahead of the left, -1..1: arms and shoulders counter it.
    lead: f32,
};

fn bump(t: f32) f32 {
    return @sin(pi * std.math.clamp(t, 0, 1));
}

/// Feet, hips and pelvis for a phase. Stance feet move back at exactly ground speed.
pub fn lower(phase: f32, half: f32) Lower {
    return lowerStyled(phase, half, .{ .asym = 0.08 });
}

/// Hero-parameterized stride cycle: symmetric by default, asymmetric when `g.asym > 0`.
pub fn lowerStyled(phase: f32, half: f32, g: rig.Gait) Lower {
    var q: rig.Pose = .{};
    var x: [2]f32 = undefined;
    var load: [2]f32 = .{ 0, 0 }; // weight on each foot, early stance heaviest
    const half_s = half * g.stride_k;
    const left_off = pi * (1.0 + g.asym);
    const z_r: f32 = (if (g.asym > 0) @as(f32, 0.17) else 0.16) * g.width;
    const z_l: f32 = (if (g.asym > 0) @as(f32, -0.15) else -0.16) * g.width;
    const st = g.stance;
    for ([_]f32{ 0, left_off }, 0..) |off, i| {
        const ph = @mod(phase - off, 2 * pi) / (2 * pi);
        const right = i == 0;
        var f: [3]f32 = .{ 0, 0.10, if (right) z_r else z_l };
        var toe: f32 = 0;
        const c: f32 = -0.01; // planted range sits a touch behind the hip: the heel lift buys reach at the back
        if (ph < st) {
            const t = ph / st;
            f[0] = c + half_s * (1 - 2 * t);
            toe = if (t > 0.72) -(t - 0.72) * 2.4 else if (t < 0.14) (0.14 - t) * 2.6 else 0;
            f[1] += @max(0, t - 0.72) * 0.26;
            load[i] = bump(t / 0.62);
        } else {
            const t = (ph - st) / (1 - st);
            const e = t * t * (3 - 2 * t);
            f[0] = c + half_s * (-1 + 2 * e);
            // Lift scales with the stride: a shuffle barely clears the ground.
            const lift = (0.06 + 0.42 * half_s) * g.lift;
            f[1] += 0.073 * (1 - t) * (1 - t) + @sin(t * pi) * lift;
            f[2] += (if (right) @as(f32, 0.025) else -0.02) * @sin(t * pi); // swing foot clears the planted ankle
            toe = -0.6 * (1 - t) + 0.32 * t;
        }
        x[i] = f[0];
        if (right) {
            q.foot_r = f;
            q.toe[0] = toe;
        } else {
            q.foot_l = f;
            q.toe[1] = toe;
        }
    }
    const k = half_s / full;
    // The body rises as the loaded foot pushes off and stays up while neither carries weight.
    const bounce = g.bounce * (1 - @min(1, load[0] + load[1])) * k;
    const lead = (x[0] - x[1]) / (2 * full);
    const sw = g.sway;
    if (g.asym > 0) {
        // Lands heavy on the slumped left side, lighter on the right.
        const drop = (0.018 * load[0] + 0.03 * load[1]) * g.drop;
        q.hip = .{ 0.03, -0.085 - drop * k + bounce, (0.028 * load[0] - 0.042 * load[1]) * k * sw };
        q.hip_r = .{ -0.10 - drop * k, (0.08 * load[0] - 0.11 * load[1]) * k * sw, 0.06 + 0.11 * lead * sw };
    } else {
        const drop = 0.022 * (load[0] + load[1]) * g.drop;
        q.hip = .{ 0.02, -0.075 - drop * k + bounce, 0.03 * (load[0] - load[1]) * k * sw };
        q.hip_r = .{ -0.08 - drop * k, 0.09 * (load[0] - load[1]) * k * sw, 0.12 * lead * sw };
    }
    return .{ .pose = q, .lead = lead };
}

fn ease(x: f32) f32 {
    const t = std.math.clamp(x, 0, 1);
    return t * t * (3 - 2 * t);
}

fn mix(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

fn mix3(a: [3]f32, b: [3]f32, t: f32) [3]f32 {
    return .{ mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t) };
}

/// Full-body procedural locomotion: hero-specific running posture, start/stop accel lean, turn banking, stun & recall.
pub fn locomotion(set: *const rig.Set, phase: f32, run_in: f32, stride_v: f32, turn: f32, accel: f32, time: f32, dash: bool, stun: bool, recall: bool) rig.Pose {
    var q: rig.Pose = set.stance;
    const idle = 1 - @min(run_in, 1);
    const r = @min(run_in, 1);
    const br = @sin(time * 1.7);
    q.chest[0] += br * 0.022 * idle;
    q.hand_r[1] += br * 0.008 * idle;
    q.hand_l[1] += br * 0.012 * idle;
    q.head[1] += @sin(time * 0.9) * 0.03 * idle;
    const g = set.gait;
    if (r > 0.01) {
        const lo = lowerStyled(phase, stride_v, g);
        const ld = lo.lead;
        const c2 = @cos(phase * 2);
        var run_q = lo.pose;
        run_q.spine = .{ g.torso_pitch, -g.torso_roll * run_q.hip_r[1], -0.07 * ld };
        run_q.chest = .{ g.torso_pitch * 0.75, -0.3 * run_q.hip_r[1], -0.04 - 0.13 * ld };
        run_q.head = .{ 0.18, -0.3 * run_q.hip_r[1], -0.06 + 0.07 * ld };
        run_q.hand_r = .{ g.hand_r[0] - g.swing_r * ld, g.hand_r[1] + 0.02 * c2, g.hand_r[2] };
        run_q.weapon = .{ g.weapon[0] + 0.05 * c2, g.weapon[1] + 0.10 * ld, g.weapon[2] };
        run_q.shield = .{ g.shield[0] - 0.04 * c2, g.shield[1] - 0.08 * ld, g.shield[2] };
        run_q.hand_l = .{ g.hand_l[0] + g.swing_l * ld, g.hand_l[1] + 0.03 * ld * ld, g.hand_l[2] };
        const legs = ease(r / 0.25);
        const body = ease(r);
        const idle_q = q;
        q = rig.lerp(idle_q, run_q, body);
        inline for (.{ "foot_r", "foot_l", "toe", "hip" }) |n| @field(q, n) = mix3(@field(idle_q, n), @field(run_q, n), legs);
    }
    const accel_p = std.math.clamp(accel, -1, 1);
    if (accel_p > 0.02) {
        q.spine[0] -= accel_p * 0.14;
        q.chest[0] -= accel_p * 0.10;
        q.hip[0] += accel_p * 0.04;
    } else if (accel_p < -0.02) {
        const brk = -accel_p;
        q.spine[0] += brk * 0.12;
        q.chest[0] += brk * 0.08;
        q.hip[1] -= brk * 0.04;
        q.hip[0] -= brk * 0.03;
    }
    q.spine[0] -= set.lean;
    q.chest[0] -= set.lean * 0.6;
    q.head[0] += set.lean * 0.8;
    q.hip[0] += set.lean * 0.15;
    if (dash) {
        q = set.dash;
    } else if (recall and !stun) {
        if (set.recall) |rc| {
            q = rc.sample(@mod(time, rc.length()));
        } else {
            const breath = @sin(time * 2.6);
            q.hip[1] -= 0.10;
            q.spine[0] = 0.04;
            q.chest[0] = 0.06;
            q.head[0] = -0.14 + breath * 0.03;
            q.hand_l = .{ 0.32, -0.06 + breath * 0.03, 0.04 };
            q.hand_r = .{ 0.18, -0.34, 0.20 };
            q.fx[0] = 0.65 + 0.35 * breath;
        }
    }
    if (stun) {
        const w = @sin(time * 7);
        q.hip[1] -= 0.10;
        q.spine[0] -= 0.16;
        q.chest[1] += w * 0.12;
        q.head = .{ 0.10, w * 0.25, @cos(time * 5) * 0.3 };
        q.hand_l = .{ 0.10, -0.50, -0.16 };
    }
    q.hip_r[1] += turn * 0.4;
    q.chest[1] += turn * 0.22;
    q.head[2] += turn * 0.30;
    return q;
}

test "planted feet keep pace with the ground and stay within reach" {
    const anim = @import("anim.zig");
    const data = @import("sim/game.zig").data;
    for (0..data.core_hero_count) |i| {
        const k: data.HeroKind = @enumFromInt(i);
        try plantedFeet(anim.heroRig(k), anim.heroScale(k), anim.clips(k).gait);
    }
}

fn plantedFeet(hero: usize, scale: f32, g: rig.Gait) !void {
    const sk = @import("skeleton.zig");
    const math = @import("math");
    const piv = sk.pivots(hero);
    for ([_]f32{ 1.2, 3.25, 4.4 }) |speed| {
        const half = stride(speed);
        const per_m = rateStyled(half, scale, g);
        const steps = 400;
        const ds = 2 * pi / per_m / steps; // metres per sample over one cycle
        var prev: [2]?f32 = .{ null, null };
        var worst: f32 = 0;
        var walked: f32 = 0;
        for (0..steps * 2) |n| {
            const d = ds * @as(f32, @floatFromInt(n));
            const lo = lowerStyled(d * per_m, half, g);
            const m = math.Mat4.translate(d, 0, 0).mul(math.Mat4.scale(scale, scale, scale));
            const o = rig.solve(hero, m, lo.pose, .{});
            for ([_]sk.Bone{ .foot_r, .foot_l }, 0..) |b, i| {
                const ankle = o.skin[@intFromEnum(b)].apply(.init(piv[@intFromEnum(b)][0], piv[@intFromEnum(b)][1], piv[@intFromEnum(b)][2]));
                const want = if (i == 0) lo.pose.foot_r else lo.pose.foot_l;
                // IK must actually reach the target, or the foot skates.
                try std.testing.expect(@abs(ankle[0] - (d + want[0] * scale)) < 0.01);
                const ph = @mod(d * per_m - (if (i == 0) @as(f32, 0) else pi * (1 + g.asym)), 2 * pi) / (2 * pi);
                const planted = ph > 0.02 and ph < g.stance * 0.7; // before the heel lifts
                if (planted) {
                    if (prev[i]) |p| {
                        worst = @max(worst, @abs(ankle[0] - p));
                        walked += ds;
                    }
                    prev[i] = ankle[0];
                } else prev[i] = null;
            }
        }
        // Less than a twentieth of the ground covered shows as skating on any sample.
        try std.testing.expect(worst < ds * 0.05);
        try std.testing.expect(walked > 0);
    }
}
