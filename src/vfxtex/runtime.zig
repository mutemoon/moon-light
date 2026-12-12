const std = @import("std");
const root = @import("root.zig");
const F = @import("field.zig");
const m = @import("motif.zig");
const emblems = @import("emblems.zig");
pub const max_per_hero: u32 = 16;
pub const dyn_slots: u32 = 16;
pub const dyn_base: u32 = root.count;
pub const total_layers: u32 = dyn_base + dyn_slots * max_per_hero;

pub fn slotLayer(slot_idx: u32, tex_idx: u32) u16 {
    return @intCast(dyn_base + slot_idx * max_per_hero + tex_idx);
}
pub const Prim = union(enum) {
    glow: struct { power: f32 = 2.2, breakup: f32 = 0.35, wisps: f32 = 5, squash: f32 = 1 },
    streak: struct { width: f32 = 0.32, head: f32 = 0.25, tail: f32 = 1.6, fibres: f32 = 9, kink: f32 = 0, ragged: f32 = 0.35, split: f32 = 0 },
    crescent: struct { span: f32 = 1.15, radius: f32 = 0.86, thick: f32 = 0.34, lead: f32 = 0.62, teeth: f32 = 0, fibres: f32 = 14, hollow: f32 = 0.35, trail: f32 = 0.5 },
    ring: struct { r: f32 = 0.78, w: f32 = 0.06, breaks: f32 = 0.35, ticks: u32 = 0, tick_len: f32 = 0.12, inner: f32 = 0, brush: f32 = 0.5 },
    burst: struct { spikes: u32 = 7, long: f32 = 0.95, short: f32 = 0.45, width: f32 = 0.09, core: f32 = 0.32, ring: f32 = 0, jag: f32 = 0.3 },
    swirl: struct { arms: u32 = 3, tight: f32 = 2.2, width: f32 = 0.5, hole: f32 = 0.18, fibres: f32 = 18 },
    crack: struct { scale: f32 = 5, radial: u32 = 6, web: f32 = 0.6, width: f32 = 0.022, reach: f32 = 0.95 },
    shard: struct { sides: u32 = 5, sharp: f32 = 0.6, chip: f32 = 0.3, long: f32 = 1.0 },
    smoke: struct { grow: f32 = 0.5, warp: f32 = 0.6, lumps: f32 = 3, thin: f32 = 0.7, rise: f32 = 0.2 },
    veil: struct { cells: i32 = 0, crack_w: f32 = 0.035, streaks: i32 = 9, base: f32 = 0.6, film: f32 = 0.1 },
    pan: struct { kind: m.Pan = .licks, nx: i32 = 8, ny: i32 = 3, sharp: f32 = 2.5, width: f32 = 0.05 },
    swing: struct { fibres: u32 = 10, edge: f32 = 0.1, reach: f32 = 0.8, teeth: f32 = 0, hollow: f32 = 0, ragged: f32 = 0.3 },
    fox_flame: struct { tails: u32 = 3, curl: f32 = 0.55, spread: f32 = 0.75, core: f32 = 0.34 },
    heart_charm: struct { size: f32 = 0.68, hollow: f32 = 0.18, rim: f32 = 0.08, pulse: f32 = 0.3 },
    wind_spiral: struct { arms: u32 = 4, tight: f32 = 2.4, blades: u32 = 3, gap: f32 = 0.25 },
    shuriken: struct { blades: u32 = 4, spin_blur: f32 = 0.35, bore: f32 = 0.16, span: f32 = 0.88 },
    crown: struct { peaks: u32 = 3, width: f32 = 0.72, jag: f32 = 0.35, gem: bool = true },
    mirror_hex: struct { facets: u32 = 6, size: f32 = 0.78, rays: u32 = 6, bevel: f32 = 0.08 },
    void_eye: struct { size: f32 = 0.78, pupil_w: f32 = 0.09, lashes: u32 = 8, iris: f32 = 0.28 },
    lotus: struct { petals: u32 = 6, open: f32 = 0.78, width: f32 = 0.24, core: f32 = 0.18 },
    chain_rune: struct { links: u32 = 4, thick: f32 = 0.07, ring: f32 = 0.80, runes: u32 = 6 },
    snowflake: struct { branches: u32 = 6, spread: f32 = 0.78, thick: f32 = 0.045, crystal: f32 = 0.28 },
    bolt_zig: struct { jags: u32 = 5, amp: f32 = 0.22, width: f32 = 0.06, forks: u32 = 2, tile_x: bool = false },
    wave_crest: struct { curls: u32 = 3, foam: f32 = 0.35, arch: f32 = 0.72, thick: f32 = 0.14 },
    star_glyph: struct { points: u32 = 4, inner: f32 = 0.22, outer: f32 = 0.90, halo: f32 = 0.55 },
    sound_wave: struct { arcs: u32 = 4, span: f32 = 1.1, freq: f32 = 6.0, thick: f32 = 0.045 },
    claw_slash: struct { claws: u32 = 3, curve: f32 = 0.35, gap: f32 = 0.22, len: f32 = 0.85 },
    thorn_vine: struct { vines: u32 = 3, barbs: u32 = 6, curl: f32 = 0.45, thick: f32 = 0.05 },
    crosshair: struct { ring_r: f32 = 0.72, gap: f32 = 0.18, ticks: u32 = 4, thick: f32 = 0.035 },
    feather_fan: struct { plumes: u32 = 5, spread: f32 = 1.2, len: f32 = 0.86, width: f32 = 0.12 },
    gear_cog: struct { teeth: u32 = 8, outer: f32 = 0.84, inner: f32 = 0.42, bore: f32 = 0.18 },
    crow_silhouette: struct { wingspan: f32 = 0.86, sweep: f32 = 0.35, body: f32 = 0.14, tail: f32 = 0.24 },
    anchor: struct { span: f32 = 0.78, shank: f32 = 0.12, fluke: f32 = 0.34, ring: f32 = 0.18 },
    nightmare_face: struct { eye_w: f32 = 0.24, eye_h: f32 = 0.14, slant: f32 = 0.45, mouth_w: f32 = 0.56, teeth: u32 = 5 },
    chain_links: struct { links: u32 = 5, length: f32 = 1.6, thick: f32 = 0.055, width: f32 = 0.14 },
};
pub const BlendOp = enum { add, mul, max, sub };
pub const Layer = struct { prim: Prim, op: BlendOp = .add, scale: f32 = 1.0, rot: f32 = 0.0, ox: f32 = 0.0, oy: f32 = 0.0, weight: f32 = 1.0, warp: f32 = 0.0 };
pub const TexDef = struct { name: []const u8, grid: u8 = 1, variants: bool = false, tile_u: bool = false, tile: bool = false, toon: bool = false, layers: []const Layer };

fn evalDefPx(def: *const TexDef, p: m.P) m.Px {
    var acc: m.Px = .{ 0, 0, 0, 0 };
    for (def.layers, 0..) |ly, li| {
        var q = if (ly.rot != 0) F.rot((p.x - ly.ox) / @max(ly.scale, 0.05), (p.y - ly.oy) / @max(ly.scale, 0.05), -ly.rot) else .{ (p.x - ly.ox) / @max(ly.scale, 0.05), (p.y - ly.oy) / @max(ly.scale, 0.05) };
        if (ly.warp > 0) {
            const qx = q[0];
            const qy = q[1];
            q = .{ qx + (F.fbm(qx * 3.2, qy * 3.2, p.seed +% 19, 3) - 0.5) * ly.warp, qy + (F.fbm(qx * 3.2 + 4.1, qy * 3.2 - 2.3, p.seed +% 53, 3) - 0.5) * ly.warp };
        }
        var lp = p;
        lp.x = q[0];
        lp.y = q[1];
        const c = switch (ly.prim) {
            inline .glow, .streak, .crescent, .ring, .burst, .swirl, .crack, .shard, .smoke, .veil, .pan, .swing => |o, tag| m.evalDispatch(lp, @field(std.meta.Tag(m.Prim), @tagName(tag)), o, true),
            else => emblems.eval(m.makeCtx(lp, true, 5), ly.prim),
        };
        const w = ly.weight;
        if (li == 0) {
            acc = .{ F.clamp01(c[0] * w), F.clamp01(c[1] * w), c[2], c[3] };
            continue;
        }
        const a = acc;
        acc = switch (ly.op) {
            .add => .{ F.clamp01(a[0] + c[0] * w), F.clamp01(a[1] + c[1] * w), F.clamp01(F.mix(a[2], c[2], F.clamp01(c[0] * w))), F.mix(a[3], c[3], 0.5) },
            .mul => .{ F.clamp01(a[0] * F.mix(1.0 - F.clamp01(w), c[0], 1.0)), F.clamp01(a[1] * (0.5 + 0.7 * c[0])), a[2], a[3] },
            .max => .{ @max(a[0], F.clamp01(c[0] * w)), @max(a[1], F.clamp01(c[1] * w)), if (c[0] * w > a[0]) c[2] else a[2], a[3] },
            .sub => .{ F.clamp01(a[0] - c[0] * w), F.clamp01(a[1] - c[1] * w * 0.5), a[2], a[3] },
        };
    }
    return acc;
}
pub fn paintDef(def: *const TexDef, out_mip0: []u8) void {
    F.paintGrid(root.size, def.grid, def.tile_u, def.tile, F.seedOf(def.name), true, out_mip0, def, evalDefPx);
}
pub fn slotMipOffsets(offsets: *[root.mips]usize) usize {
    return F.mipOffsets(offsets, root.size, max_per_hero);
}
pub fn buildSlotMips(defs: []const TexDef, buf: []u8, offsets: [root.mips]usize) void {
    F.runPool(8, 0, max_per_hero, .{ .defs = defs, .buf = buf, .offsets = offsets }, struct {
        fn f(ctx: anytype, idx: u32) void {
            const n0 = @as(usize, root.size) * root.size * 4;
            const dst0 = ctx.buf[ctx.offsets[0] + n0 * idx ..][0..n0];
            if (idx < ctx.defs.len) paintDef(&ctx.defs[idx], dst0) else @memset(dst0, 0);
            F.mipChain(ctx.buf, &ctx.offsets, idx, root.size, root.mips);
        }
    }.f);
}
test "runtime: paints layered emblem textures cleanly across all 9 unique hero SDFs" {
    const px = try std.testing.allocator.alloc(u8, @as(usize, root.size) * root.size * 4);
    defer std.testing.allocator.free(px);
    inline for (@typeInfo(Prim).@"union".field_names[12..], 0..) |name, idx| {
        const layers = [_]Layer{ .{ .prim = @unionInit(Prim, name, .{}), .warp = 0.05 }, .{ .prim = .{ .glow = .{ .power = 2.0 } }, .weight = 0.25 } };
        paintDef(&.{ .name = if (idx == 0) "a" else "b", .layers = &layers }, px);
        var sum: u64 = 0;
        for (px) |b| sum += b;
        try std.testing.expect(sum > 0);
    }
}

test "runtime: max blend picks winning channel 2 and warp reads unmutated x" {
    const l0 = Layer{ .prim = .{ .glow = .{ .power = 2.0 } }, .weight = 0.2 };
    const l1 = Layer{ .prim = .{ .streak = .{ .width = 0.5 } }, .op = .max, .weight = 1.0 };
    const def0: TexDef = .{ .name = "t0", .layers = &.{l0} };
    const def1: TexDef = .{ .name = "t1", .layers = &.{l1} };
    const def_max: TexDef = .{ .name = "tmax", .layers = &.{ l0, l1 } };
    var checked_max = false;
    for ([_]f32{ -0.4, -0.2, 0.0, 0.2, 0.4 }) |sx| {
        for ([_]f32{ -0.1, 0.0, 0.1 }) |sy| {
            const p: m.P = .{ .x = sx, .y = sy, .u = 0.5 + sx * 0.5, .v = 0.5 + sy * 0.5, .t = 0, .frame = 0, .frames = 1, .px = 1.0 / 128.0, .seed = 7 };
            const c0 = evalDefPx(&def0, p);
            const c1 = evalDefPx(&def1, p);
            if (c1[0] > c0[0] + 0.05 and @abs(c1[2] - c0[2]) > 0.05) {
                const out = evalDefPx(&def_max, p);
                try std.testing.expectApproxEqAbs(c1[2], out[2], 1e-5);
                checked_max = true;
            }
        }
    }
    try std.testing.expect(checked_max);

    const wlayer = Layer{ .prim = .{ .glow = .{ .power = 2.0, .breakup = 0.4 } }, .warp = 0.35 };
    const ulayer = Layer{ .prim = wlayer.prim };
    const def_w: TexDef = .{ .name = "tw", .layers = &.{wlayer} };
    const def_u: TexDef = .{ .name = "tu", .layers = &.{ulayer} };
    const pw: m.P = .{ .x = 0.2, .y = -0.15, .u = 0.6, .v = 0.425, .t = 0, .frame = 0, .frames = 1, .px = 1.0 / 128.0, .seed = 11 };
    const qx = pw.x + (F.fbm(pw.x * 3.2, pw.y * 3.2, pw.seed +% 19, 3) - 0.5) * 0.35;
    const qy = pw.y + (F.fbm(pw.x * 3.2 + 4.1, pw.y * 3.2 - 2.3, pw.seed +% 53, 3) - 0.5) * 0.35;
    var pu = pw;
    pu.x = qx;
    pu.y = qy;
    const got_w = evalDefPx(&def_w, pw);
    const exp_w = evalDefPx(&def_u, pu);
    try std.testing.expectApproxEqAbs(exp_w[0], got_w[0], 1e-5);
    try std.testing.expectApproxEqAbs(exp_w[2], got_w[2], 1e-5);
}
