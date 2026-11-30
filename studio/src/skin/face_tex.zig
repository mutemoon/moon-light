//! Procedural high-resolution Stylized Anime Face SDF Shadow Map (256x256 R8)
//! and Multi-Layer Golden-Amber Anime Eye Atlas (512x512 RGBA8, linear RGB!).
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
    return .{
        std.math.pow(f32, clamp01(c[0]), 2.2),
        std.math.pow(f32, clamp01(c[1]), 2.2),
        std.math.pow(f32, clamp01(c[2]), 2.2),
    };
}

/// Generates a Genshin-style anime Face Shadow Threshold Map (256x256 R8).
pub fn generateFaceSdf(gpa: std.mem.Allocator) ![]u8 {
    const buf = try gpa.alloc(u8, SDF_SIZE * SDF_SIZE);
    for (0..SDF_SIZE) |y| {
        const v = (@as(f32, @floatFromInt(y)) + 0.5) / @as(f32, SDF_SIZE);
        for (0..SDF_SIZE) |x| {
            const u = (@as(f32, @floatFromInt(x)) + 0.5) / @as(f32, SDF_SIZE);

            const nose_v = @exp(-std.math.pow(f32, (v - 0.38) / 0.13, 2.0));
            const cheek_v = @exp(-std.math.pow(f32, (v - 0.26) / 0.16, 2.0));
            const brow_v = @exp(-std.math.pow(f32, (v - 0.58) / 0.10, 2.0));
            const chin_v = @exp(-std.math.pow(f32, (v - 0.10) / 0.11, 2.0));

            const center_shift = 0.048 * nose_v - 0.058 * cheek_v + 0.032 * brow_v - 0.028 * chin_v;
            const u_warped = u + center_shift;

            const val = clamp01(0.06 + 0.88 * u_warped);
            buf[y * SDF_SIZE + x] = @intFromFloat(std.math.round(val * 255.0));
        }
    }
    return buf;
}

/// Generates a rich 512x512 RGBA8 Yoimiya-inspired Genshin Anime Iris Texture in LINEAR space
/// (so toon.frag's toSrgb() produces crisp, jewel-like fiery gold-amber-crimson eyes, never washed out!).
pub fn generateEyeAtlas(gpa: std.mem.Allocator) ![]u8 {
    const buf = try gpa.alloc(u8, EYE_SIZE * EYE_SIZE * 4);
    // Author colors in perceptual sRGB, then convert to linear for UNORM texture + toSrgb() pipeline!
    const col_top = srgbToLin(.{ 0.32, 0.10, 0.08 });    // deep rich mahogany-crimson upper iris
    const col_mid = srgbToLin(.{ 0.86, 0.36, 0.10 });    // vibrant fiery vermilion-amber
    const col_bot = srgbToLin(.{ 0.99, 0.82, 0.24 });    // sunlit golden lower crescent
    const col_rim = srgbToLin(.{ 0.15, 0.05, 0.04 });    // crisp dark warm espresso limbal ring
    const col_pupil = srgbToLin(.{ 0.18, 0.05, 0.04 });  // deep garnet pupil
    const col_sclera = srgbToLin(.{ 0.96, 0.95, 0.98 }); // clean sclera edge outside iris circle
    const col_halo = srgbToLin(.{ 0.98, 0.62, 0.16 });   // golden inner petal glow

    for (0..EYE_SIZE) |py| {
        const v = (@as(f32, @floatFromInt(py)) + 0.5) / @as(f32, EYE_SIZE);
        const ny = (v - 0.5) * 2.0; // -1 top, +1 bottom
        for (0..EYE_SIZE) |px| {
            const u = (@as(f32, @floatFromInt(px)) + 0.5) / @as(f32, EYE_SIZE);
            const nx = (u - 0.5) * 2.0;
            const r = @sqrt(nx * nx + ny * ny);
            const ang = std.math.atan2(ny, nx);

            const vt = clamp01((ny + 0.72) / 1.50);
            var col: [3]f32 = undefined;
            for (0..3) |c| {
                const t1 = smoothstep(0.08, 0.52, vt);
                const t2 = smoothstep(0.46, 0.88, vt);
                const top_mid = col_top[c] * (1.0 - t1) + col_mid[c] * t1;
                col[c] = top_mid * (1.0 - t2) + col_bot[c] * t2;
            }

            // Signature Genshin radial jewel facets & lower golden crescent glow
            const spoke = 0.5 + 0.5 * @sin(ang * 20.0 + 0.5 * @sin(ang * 5.0));
            const petal = @exp(-std.math.pow(f32, (r - 0.58) / 0.14, 2.0));
            const lower_crescent = smoothstep(0.10, 0.72, ny) * smoothstep(0.86, 0.48, r) * smoothstep(0.24, 0.45, r);
            for (0..3) |c| {
                col[c] *= (0.85 + 0.25 * spoke * petal);
                col[c] = col[c] * (1.0 - lower_crescent * 0.55) + col_bot[c] * 1.15 * (lower_crescent * 0.55);
            }

            // Crisp dark central pupil (slightly vertically elongated like anime pupils!)
            const r_pup = @sqrt((nx / 0.28) * (nx / 0.28) + (ny / 0.34) * (ny / 0.34));
            const pupil_m = 1.0 - smoothstep(0.82, 1.05, r_pup);
            const halo_m = @exp(-std.math.pow(f32, (r_pup - 1.18) / 0.28, 2.0));
            for (0..3) |c| {
                col[c] = col[c] * (1.0 - halo_m * 0.42) + col_halo[c] * (halo_m * 0.42);
                col[c] = col[c] * (1.0 - pupil_m) + col_pupil[c] * pupil_m;
            }

            // Bold dark limbal outer border (makes Genshin eyes read cleanly even from far MOBA camera!)
            const rim_m = smoothstep(0.75, 0.89, r);
            for (0..3) |c| col[c] = col[c] * (1.0 - rim_m) + col_rim[c] * rim_m;

            // Upper eyelid cool-violet shadow across top 38% of iris
            const lid_sh = 1.0 - smoothstep(-0.65, -0.05, ny);
            const sh_tint = [3]f32{ 0.38, 0.30, 0.42 };
            for (0..3) |c| col[c] *= (1.0 - (1.0 - sh_tint[c]) * lid_sh * 0.80);

            // Soft blend to sclera right at very outer border (r > 0.94) so disc edge is silky anti-aliased
            const edge_out = smoothstep(0.92, 0.99, r);
            for (0..3) |c| col[c] = col[c] * (1.0 - edge_out) + col_sclera[c] * edge_out;

            // Crisp anime specular catchlights (main bright oval upper-left + tiny jewel dot lower-right!)
            const d_hl1 = @sqrt(std.math.pow(f32, (nx + 0.36) / 0.21, 2.0) + std.math.pow(f32, (ny + 0.30) / 0.17, 2.0));
            const hl1 = 1.0 - smoothstep(0.74, 1.02, d_hl1);
            const d_hl2 = @sqrt(std.math.pow(f32, (nx - 0.34) / 0.10, 2.0) + std.math.pow(f32, (ny - 0.32) / 0.10, 2.0));
            const hl2 = 1.0 - smoothstep(0.68, 1.02, d_hl2);
            const d_hl3 = @sqrt(std.math.pow(f32, (nx - 0.18) / 0.06, 2.0) + std.math.pow(f32, (ny + 0.44) / 0.06, 2.0));
            const hl3 = 1.0 - smoothstep(0.65, 1.02, d_hl3);
            const hl = clamp01(hl1 + hl2 * 0.85 + hl3 * 0.70);
            for (0..3) |c| col[c] = col[c] * (1.0 - hl) + 1.0 * hl;

            const idx = (py * EYE_SIZE + px) * 4;
            buf[idx + 0] = @intFromFloat(std.math.round(clamp01(col[0]) * 255.0));
            buf[idx + 1] = @intFromFloat(std.math.round(clamp01(col[1]) * 255.0));
            buf[idx + 2] = @intFromFloat(std.math.round(clamp01(col[2]) * 255.0));
            buf[idx + 3] = 255;
        }
    }
    return buf;
}
