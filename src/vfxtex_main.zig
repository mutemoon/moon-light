//! `zig build vfxtex -- [set|all]`: paints every procedural effect texture and writes contact sheets
//! zig-out/look/vfxtex_<set>.png (hero-tinted composite on dark + R/G/B/A channel strip) with metrics.
const std = @import("std");
const vt = @import("vfxtex/root.zig");
const style = @import("style.zig");
const png = @import("gfx/png.zig");

const cols = 5;
const thumb = 256;
const strip = 64;

/// The same tint split the particle shader uses: edges saturate and darken, the core brightens.
pub fn shade(tint: [3]f32, px: []const u8) [3]f32 {
    const r = @as(f32, @floatFromInt(px[0])) / 255;
    const g = @as(f32, @floatFromInt(px[1])) / 255;
    const d = @as(f32, @floatFromInt(px[3])) / 255;
    var out: [3]f32 = undefined;
    const peak = @max(tint[0], @max(tint[1], tint[2]));
    for (0..3) |k| {
        const edge = tint[k] * tint[k] / peak * 0.7;
        const core = tint[k] * 1.7;
        out[k] = (edge + (core - edge) * g) * r * (0.8 + 0.4 * d);
    }
    return out;
}

fn tintOf(set: usize) [3]f32 {
    if (set == 0) return style.moon;
    return style.hue[set - 1];
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    var args = init.minimal.args.iterate();
    _ = args.next();
    const want = args.next() orelse "all";

    var at = try vt.atlas.build(gpa, 0);
    defer at.deinit(gpa);
    const bytes = at.data.len;
    std.debug.print("vfxtex: {d} textures, {d} sets, painted in {d:.0} ms, {d:.1} MB with mips\n", .{ vt.count, vt.sets.len, at.ms, @as(f32, @floatFromInt(bytes)) / 1e6 });
    std.Io.Dir.cwd().createDirPath(io, "zig-out/look") catch {};

    const bg = style.k(style.ink, 0.35);
    for (vt.sets, 0..) |s, si| {
        if (!std.mem.eql(u8, want, "all") and !std.mem.eql(u8, want, s.id)) continue;
        const n = s.entries.len;
        const rows = (n + cols - 1) / cols;
        const w: u32 = cols * thumb;
        const ch = thumb + strip;
        const h: u32 = @intCast(rows * ch);
        const rgb = try gpa.alloc(u8, @as(usize, w) * h * 3);
        defer gpa.free(rgb);
        for (0..@as(usize, w) * h) |i| for (0..3) |k| {
            rgb[i * 3 + k] = @intFromFloat(bg[k] * 255);
        };
        var flips: usize = 0;
        var cover: f32 = 0;
        for (s.entries, 0..) |e, ei| {
            if (e.grid > 1) flips += 1;
            const l: u32 = s.base + @as(u32, @intCast(ei));
            const lay = at.layer(l, 0);
            const ox = (ei % cols) * thumb;
            const oy = (ei / cols) * ch;
            var sum: f32 = 0;
            for (0..thumb) |y| for (0..thumb) |x| {
                const p = lay[(y * vt.size + x) * 4 ..][0..4];
                sum += @as(f32, @floatFromInt(p[0])) / 255;
                const c = shade(tintOf(si), p);
                const o = ((oy + y) * w + ox + x) * 3;
                for (0..3) |k| {
                    const v = bg[k] + (1 - @exp(-c[k] * 1.5));
                    rgb[o + k] = @intFromFloat(std.math.clamp(v, 0, 1) * 255);
                }
            };
            cover += sum / (thumb * thumb);
            // Channel strip: R shape, G core, B erode, A detail, each a 64px grey thumb from mip 2.
            const m2 = at.layer(l, 2);
            for (0..4) |chn| for (0..strip) |y| for (0..strip) |x| {
                const v = m2[(y * 64 + x) * 4 + chn];
                const o = ((oy + thumb + y) * w + ox + chn * strip + x) * 3;
                for (0..3) |k| rgb[o + k] = v;
            };
            std.debug.print("  {s}.{d:0>2} {s} [{t}] grid {d}{s}\n", .{ s.id, ei, e.name, e.slot, e.grid, if (e.variants) " variants" else "" });
        }
        const path = try std.fmt.allocPrint(gpa, "zig-out/look/vfxtex_{s}.png", .{s.id});
        defer gpa.free(path);
        try png.write(gpa, io, path, rgb, w, h);
        std.debug.print("{s} {s}: {d} textures, {d} flipbooks/variant sheets, mean coverage {d:.2}\n", .{ path, s.title, n, flips, cover / @as(f32, @floatFromInt(n)) });
    }
}
