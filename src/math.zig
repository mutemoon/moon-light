const std = @import("std");

pub const Vec2 = struct {
    x: f32 = 0,
    y: f32 = 0,

    pub fn init(x: f32, y: f32) Vec2 {
        return .{ .x = x, .y = y };
    }
    pub fn add(a: Vec2, b: Vec2) Vec2 {
        return .{ .x = a.x + b.x, .y = a.y + b.y };
    }
    pub fn sub(a: Vec2, b: Vec2) Vec2 {
        return .{ .x = a.x - b.x, .y = a.y - b.y };
    }
    pub fn mul(a: Vec2, s: f32) Vec2 {
        return .{ .x = a.x * s, .y = a.y * s };
    }
    pub fn dot(a: Vec2, b: Vec2) f32 {
        return a.x * b.x + a.y * b.y;
    }
    pub fn len(a: Vec2) f32 {
        return @sqrt(a.dot(a));
    }
    pub fn dist(a: Vec2, b: Vec2) f32 {
        return a.sub(b).len();
    }
    pub fn norm(a: Vec2) Vec2 {
        const l = a.len();
        return if (l < 1e-5) .{ .x = 1, .y = 0 } else a.mul(1 / l);
    }
    pub fn lerp(a: Vec2, b: Vec2, t: f32) Vec2 {
        return a.add(b.sub(a).mul(t));
    }
    pub fn angle(a: Vec2) f32 {
        return std.math.atan2(a.y, a.x);
    }
    pub fn fromAngle(t: f32) Vec2 {
        return .{ .x = @cos(t), .y = @sin(t) };
    }
    /// Distance from `p` to the segment a-b.
    pub fn segDist(p: Vec2, a: Vec2, b: Vec2) f32 {
        const ab = b.sub(a);
        const d = ab.dot(ab);
        const t = if (d < 1e-6) 0 else std.math.clamp(p.sub(a).dot(ab) / d, 0, 1);
        return p.dist(a.add(ab.mul(t)));
    }
};

pub fn lerpAngle(a: f32, b: f32, t: f32) f32 {
    var d = @mod(b - a, 2 * std.math.pi);
    if (d > std.math.pi) d -= 2 * std.math.pi;
    return a + d * t;
}

pub const Vec3 = struct {
    x: f32 = 0,
    y: f32 = 0,
    z: f32 = 0,

    pub fn init(x: f32, y: f32, z: f32) Vec3 {
        return .{ .x = x, .y = y, .z = z };
    }
    pub fn add(a: Vec3, b: Vec3) Vec3 {
        return .{ .x = a.x + b.x, .y = a.y + b.y, .z = a.z + b.z };
    }
    pub fn sub(a: Vec3, b: Vec3) Vec3 {
        return .{ .x = a.x - b.x, .y = a.y - b.y, .z = a.z - b.z };
    }
    pub fn mul(a: Vec3, s: f32) Vec3 {
        return .{ .x = a.x * s, .y = a.y * s, .z = a.z * s };
    }
    pub fn dot(a: Vec3, b: Vec3) f32 {
        return a.x * b.x + a.y * b.y + a.z * b.z;
    }
    pub fn cross(a: Vec3, b: Vec3) Vec3 {
        return .{ .x = a.y * b.z - a.z * b.y, .y = a.z * b.x - a.x * b.z, .z = a.x * b.y - a.y * b.x };
    }
    pub fn len(a: Vec3) f32 {
        return @sqrt(a.dot(a));
    }
    pub fn dist(a: Vec3, b: Vec3) f32 {
        return a.sub(b).len();
    }
    pub fn norm(a: Vec3) Vec3 {
        return a.mul(1 / @max(@sqrt(a.dot(a)), 1e-6));
    }
};

/// Column-major, matching GLSL. Column vectors: clip = P * V * p.
pub const Mat4 = extern struct {
    m: [16]f32,

    pub const identity: Mat4 = .{ .m = .{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } };

    pub fn mul(a: Mat4, b: Mat4) Mat4 {
        var r: Mat4 = undefined;
        for (0..4) |c| for (0..4) |row| {
            var s: f32 = 0;
            for (0..4) |k| s += a.m[k * 4 + row] * b.m[c * 4 + k];
            r.m[c * 4 + row] = s;
        };
        return r;
    }
    pub fn apply(a: Mat4, p: Vec3) [4]f32 {
        var r: [4]f32 = undefined;
        for (0..4) |i| r[i] = a.m[i] * p.x + a.m[4 + i] * p.y + a.m[8 + i] * p.z + a.m[12 + i];
        return r;
    }
    /// Vulkan clip space: y down, z 0..1.
    pub fn perspective(fovy: f32, aspect: f32, n: f32, f: f32) Mat4 {
        const t = 1 / @tan(fovy / 2);
        return .{ .m = .{ t / aspect, 0, 0, 0, 0, -t, 0, 0, 0, 0, f / (n - f), -1, 0, 0, n * f / (n - f), 0 } };
    }
    pub fn ortho(hw: f32, hh: f32, n: f32, f: f32) Mat4 {
        return .{ .m = .{ 1 / hw, 0, 0, 0, 0, -1 / hh, 0, 0, 0, 0, 1 / (n - f), 0, 0, 0, n / (n - f), 1 } };
    }
    pub fn lookAt(eye: Vec3, at: Vec3, up: Vec3) Mat4 {
        const f = at.sub(eye).norm();
        const s = f.cross(up).norm();
        const u = s.cross(f);
        return .{ .m = .{ s.x, u.x, -f.x, 0, s.y, u.y, -f.y, 0, s.z, u.z, -f.z, 0, -s.dot(eye), -u.dot(eye), f.dot(eye), 1 } };
    }
    pub fn translate(x: f32, y: f32, z: f32) Mat4 {
        var r = identity;
        r.m[12] = x;
        r.m[13] = y;
        r.m[14] = z;
        return r;
    }
    pub fn scale(x: f32, y: f32, z: f32) Mat4 {
        var r = identity;
        r.m[0] = x;
        r.m[5] = y;
        r.m[10] = z;
        return r;
    }
    pub fn rotX(a: f32) Mat4 {
        const s = @sin(a);
        const k = @cos(a);
        return .{ .m = .{ 1, 0, 0, 0, 0, k, s, 0, 0, -s, k, 0, 0, 0, 0, 1 } };
    }
    pub fn rotY(a: f32) Mat4 {
        const s = @sin(a);
        const k = @cos(a);
        return .{ .m = .{ k, 0, -s, 0, 0, 1, 0, 0, s, 0, k, 0, 0, 0, 0, 1 } };
    }
    pub fn rotZ(a: f32) Mat4 {
        const s = @sin(a);
        const k = @cos(a);
        return .{ .m = .{ k, s, 0, 0, -s, k, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } };
    }
    /// Translate * rotY(yaw) * rotZ(roll) * scale.
    pub fn trs(t: Vec3, yaw: f32, roll: f32, s: Vec3) Mat4 {
        const cy = @cos(yaw);
        const sy = @sin(yaw);
        const cr = @cos(roll);
        const sr = @sin(roll);
        return .{ .m = .{
            cy * cr * s.x,  sr * s.x, -sy * cr * s.x, 0,
            -cy * sr * s.y, cr * s.y, sy * sr * s.y,  0,
            sy * s.z,       0,        cy * s.z,       0,
            t.x,            t.y,      t.z,            1,
        } };
    }
};
