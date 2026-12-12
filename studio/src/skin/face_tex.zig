const std = @import("std");

pub const SDF_SIZE: u32 = 256;
pub const EYE_SIZE: u32 = 512;

fn smoothstep(e0: f32, e1: f32, x: f32) f32 {
    const t = std.math.clamp((x - e0) / (e1 - e0), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0.0, 1.0);
}

fn srgbToLin(c: [3]f32) [3]f32 {
    return .{ std.math.pow(f32, clamp01(c[0]), 2.2), std.math.pow(f32, clamp01(c[1]), 2.2), std.math.pow(f32, clamp01(c[2]), 2.2) };
}

fn mix3(a: [3]f32, b: [3]f32, t: f32) [3]f32 {
    return .{ a[0] * (1.0 - t) + b[0] * t, a[1] * (1.0 - t) + b[1] * t, a[2] * (1.0 - t) + b[2] * t };
}

fn gauss1(x: f32, c: f32, s: f32) f32 {
    return @exp(-std.math.pow(f32, (x - c) / s, 2.0));
}

fn spotHl(nx: f32, ny: f32, cx: f32, cy: f32, rx: f32, ry: f32, e0: f32) f32 {
    const d = @sqrt(std.math.pow(f32, (nx - cx) / rx, 2.0) + std.math.pow(f32, (ny - cy) / ry, 2.0));
    return 1.0 - smoothstep(e0, 1.02, d);
}

pub fn generateFaceSdf(gpa: std.mem.Allocator) ![]u8 {
    const buf = try gpa.alloc(u8, SDF_SIZE * SDF_SIZE);
    for (0..SDF_SIZE) |y| {
        const v = (@as(f32, @floatFromInt(y)) + 0.5) / @as(f32, SDF_SIZE);
        const shift = 0.048 * gauss1(v, 0.38, 0.13) - 0.058 * gauss1(v, 0.26, 0.16) + 0.032 * gauss1(v, 0.58, 0.10) - 0.028 * gauss1(v, 0.10, 0.11);
        for (0..SDF_SIZE) |x| {
            const u = (@as(f32, @floatFromInt(x)) + 0.5) / @as(f32, SDF_SIZE);
            buf[y * SDF_SIZE + x] = @intFromFloat(std.math.round(clamp01(0.06 + 0.88 * (u + shift)) * 255.0));
        }
    }
    return buf;
}

pub fn generateEyeAtlas(gpa: std.mem.Allocator) ![]u8 {
    const buf = try gpa.alloc(u8, EYE_SIZE * EYE_SIZE * 4);
    const col_top = srgbToLin(.{ 0.32, 0.10, 0.08 });
    const col_mid = srgbToLin(.{ 0.86, 0.36, 0.10 });
    const col_bot = srgbToLin(.{ 0.99, 0.82, 0.24 });
    const col_rim = srgbToLin(.{ 0.15, 0.05, 0.04 });
    const col_pupil = srgbToLin(.{ 0.18, 0.05, 0.04 });
    const col_sclera = srgbToLin(.{ 0.96, 0.95, 0.98 });
    const col_halo = srgbToLin(.{ 0.98, 0.62, 0.16 });
    const sh_tint = [3]f32{ 0.38, 0.30, 0.42 };

    for (0..EYE_SIZE) |py| {
        const ny = ((@as(f32, @floatFromInt(py)) + 0.5) / @as(f32, EYE_SIZE) - 0.5) * 2.0;
        const vt = clamp01((ny + 0.72) / 1.50);
        const base_col = mix3(mix3(col_top, col_mid, smoothstep(0.08, 0.52, vt)), col_bot, smoothstep(0.46, 0.88, vt));
        const lid_sh = 1.0 - smoothstep(-0.65, -0.05, ny);
        for (0..EYE_SIZE) |px| {
            const nx = ((@as(f32, @floatFromInt(px)) + 0.5) / @as(f32, EYE_SIZE) - 0.5) * 2.0;
            const r = @sqrt(nx * nx + ny * ny);
            const ang = std.math.atan2(ny, nx);
            const spoke = 0.5 + 0.5 * @sin(ang * 20.0 + 0.5 * @sin(ang * 5.0));
            const petal = gauss1(r, 0.58, 0.14);
            const lower_crescent = smoothstep(0.10, 0.72, ny) * smoothstep(0.86, 0.48, r) * smoothstep(0.24, 0.45, r);
            var col = base_col;
            for (0..3) |c| col[c] *= (0.85 + 0.25 * spoke * petal);
            col = mix3(col, .{ col_bot[0] * 1.15, col_bot[1] * 1.15, col_bot[2] * 1.15 }, lower_crescent * 0.55);
            const r_pup = @sqrt((nx / 0.28) * (nx / 0.28) + (ny / 0.34) * (ny / 0.34));
            col = mix3(col, col_halo, gauss1(r_pup, 1.18, 0.28) * 0.42);
            col = mix3(col, col_pupil, 1.0 - smoothstep(0.82, 1.05, r_pup));
            col = mix3(col, col_rim, smoothstep(0.75, 0.89, r));
            for (0..3) |c| col[c] *= (1.0 - (1.0 - sh_tint[c]) * lid_sh * 0.80);
            col = mix3(col, col_sclera, smoothstep(0.92, 0.99, r));
            const hl = clamp01(spotHl(nx, ny, -0.36, -0.30, 0.21, 0.17, 0.74) + spotHl(nx, ny, 0.34, 0.32, 0.10, 0.10, 0.68) * 0.85 + spotHl(nx, ny, 0.18, -0.44, 0.06, 0.06, 0.65) * 0.70);
            col = mix3(col, .{ 1.0, 1.0, 1.0 }, hl);
            const idx = (py * EYE_SIZE + px) * 4;
            for (0..3) |c| buf[idx + c] = @intFromFloat(std.math.round(clamp01(col[c]) * 255.0));
            buf[idx + 3] = 255;
        }
    }
    return buf;
}
