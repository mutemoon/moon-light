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
    return 2 * pi * stance / (2 * half * scale);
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
    var q: rig.Pose = .{};
    var x: [2]f32 = undefined;
    var load: [2]f32 = .{ 0, 0 }; // weight on each foot, early stance heaviest
    for ([_]f32{ 0, left_at }, 0..) |off, i| {
        const ph = @mod(phase - off, 2 * pi) / (2 * pi);
        const right = i == 0;
        var f: [3]f32 = .{ 0, 0.10, if (right) @as(f32, 0.17) else -0.15 };
        var toe: f32 = 0;
        const c: f32 = -0.01; // planted range sits a touch behind the hip: the heel lift buys reach at the back
        if (ph < stance) {
            const t = ph / stance;
            f[0] = c + half * (1 - 2 * t);
            toe = if (t > 0.72) -(t - 0.72) * 2.4 else if (t < 0.14) (0.14 - t) * 2.6 else 0;
            f[1] += @max(0, t - 0.72) * 0.26;
            load[i] = bump(t / 0.62);
        } else {
            const t = (ph - stance) / (1 - stance);
            const e = t * t * (3 - 2 * t);
            f[0] = c + half * (-1 + 2 * e);
            // Lift scales with the stride: a shuffle barely clears the ground.
            const lift = 0.06 + 0.42 * half;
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
    const k = half / full;
    // Lands heavy on the slumped left side, lighter on the right.
    const drop = 0.018 * load[0] + 0.03 * load[1];
    const lead = (x[0] - x[1]) / (2 * full);
    q.hip = .{ 0.03, -0.085 - drop * k, (0.028 * load[0] - 0.042 * load[1]) * k };
    q.hip_r = .{ -0.10 - drop * k, (0.08 * load[0] - 0.11 * load[1]) * k, 0.06 + 0.11 * lead };
    return .{ .pose = q, .lead = lead };
}

test "planted feet keep pace with the ground and stay within reach" {
    const sk = @import("skeleton.zig");
    const math = @import("math.zig");
    const scale: f32 = 1.36;
    const piv = sk.pivots(0);
    for ([_]f32{ 1.2, 3.25, 4.4 }) |speed| {
        const half = stride(speed);
        const per_m = rate(half, scale);
        const steps = 400;
        const ds = 2 * pi / per_m / steps; // metres per sample over one cycle
        var prev: [2]?f32 = .{ null, null };
        var worst: f32 = 0;
        var walked: f32 = 0;
        for (0..steps * 2) |n| {
            const d = ds * @as(f32, @floatFromInt(n));
            const lo = lower(d * per_m, half);
            const m = math.Mat4.translate(d, 0, 0).mul(math.Mat4.scale(scale, scale, scale));
            const o = rig.solve(0, m, lo.pose, .{});
            for ([_]sk.Bone{ .foot_r, .foot_l }, 0..) |b, i| {
                const ankle = o.skin[@intFromEnum(b)].apply(.init(piv[@intFromEnum(b)][0], piv[@intFromEnum(b)][1], piv[@intFromEnum(b)][2]));
                const want = if (i == 0) lo.pose.foot_r else lo.pose.foot_l;
                // IK must actually reach the target, or the foot skates.
                try std.testing.expect(@abs(ankle[0] - (d + want[0] * scale)) < 0.01);
                const ph = @mod(d * per_m - (if (i == 0) @as(f32, 0) else left_at), 2 * pi) / (2 * pi);
                const planted = ph > 0.02 and ph < stance * 0.7; // before the heel lifts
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
