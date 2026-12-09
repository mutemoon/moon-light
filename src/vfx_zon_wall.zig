//! `.zon` wall mist: a field that hugs the contour of the wall it was cast against, traced once and cached.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const rig = @import("rig.zig");
const style = @import("style.zig");
const state = @import("view_state.zig");
const vfx = @import("vfx.zig");
const vfx_mesh = @import("vfx_mesh.zig");
const zon = @import("vfx_zon.zig");
const Builder = @import("gfx/builder.zig").Builder;

const map = game.map;
const Vec2 = math.Vec2;
const Vfx = vfx.Vfx;
const at = vfx.at;
const k3 = vfx.k3;
const toM: f32 = 1.0 / map.unit_per_m;

const kit = @import("vfx_zon_kit.zig");
const wallGrad = kit.wallGrad;

const WallArm = struct {
    pts: [64]Vec2 = @splat(.{}),
    normals: [64]Vec2 = @splat(.{}),
    arc: [64]f32 = @splat(0),
    len: usize = 0,
};

const WallContour = struct {
    valid: bool = false,
    wall_id: u16 = 0,
    seed_qx: i32 = 0,
    seed_qy: i32 = 0,
    arm_cw: WallArm = .{},
    arm_ccw: WallArm = .{},
};

var wcontours: [8]WallContour = @splat(.{});

var wcontour_next: usize = 0;

pub fn reset() void {
    wcontours = @splat(.{});
    wcontour_next = 0;
}

fn traceWallArm(start: Vec2, sign: f32, stop_pt: ?Vec2) WallArm {
    var arm: WallArm = .{};
    const ds: f32 = 0.9;
    arm.pts[0] = start;
    arm.normals[0] = wallGrad(start);
    arm.arc[0] = 0;
    arm.len = 1;
    var prev = start;
    var cur_arc: f32 = 0;
    while (arm.len < arm.pts.len) {
        const n_prev = arm.normals[arm.len - 1];
        const tang = Vec2.init(-n_prev.y * sign, n_prev.x * sign);
        var next = prev.add(tang.mul(ds));
        for (0..3) |_| {
            const w = game.map.terrain.wall(next);
            next = next.sub(wallGrad(next).mul(std.math.clamp(w, -0.6, 0.6)));
        }
        const sl = next.dist(prev);
        if (sl < 0.15) break;
        cur_arc += sl;
        arm.pts[arm.len] = next;
        arm.normals[arm.len] = wallGrad(next);
        arm.arc[arm.len] = cur_arc;
        arm.len += 1;
        prev = next;
        if (arm.len > 4 and next.dist(start) < ds * 1.15) break;
        if (stop_pt) |sp| if (arm.len > 2 and next.dist(sp) < ds * 1.15) break;
    }
    return arm;
}

fn getOrTraceWallContour(wall_id: u16, seed_m: Vec2) *const WallContour {
    const qx: i32 = @intFromFloat(@round(seed_m.x * 2.0));
    const qy: i32 = @intFromFloat(@round(seed_m.y * 2.0));
    for (&wcontours) |*wc| {
        if (wc.valid and wc.wall_id == wall_id and wc.seed_qx == qx and wc.seed_qy == qy) return wc;
    }
    var p0 = seed_m;
    for (0..12) |_| {
        const w = game.map.terrain.wall(p0);
        if (@abs(w) < 0.05) break;
        p0 = p0.sub(wallGrad(p0).mul(std.math.clamp(w, -0.5, 0.5)));
    }
    const arm_cw = traceWallArm(p0, 1.0, null);
    const stop_cw: ?Vec2 = if (arm_cw.len > 2) arm_cw.pts[arm_cw.len - 1] else null;
    const arm_ccw = traceWallArm(p0, -1.0, stop_cw);
    const slot = &wcontours[wcontour_next % wcontours.len];
    wcontour_next +%= 1;
    slot.* = .{
        .valid = true,
        .wall_id = wall_id,
        .seed_qx = qx,
        .seed_qy = qy,
        .arm_cw = arm_cw,
        .arm_ccw = arm_ccw,
    };
    return slot;
}

pub fn renderWallContourMist(
    s: *const zon.Slot,
    v: *Vfx,
    b: Builder,
    f: *const game.field.Field,
    fd: zon.FieldVfx,
    elapsed: f32,
    seed_m: Vec2,
    col: [3]f32,
    col2: [3]f32,
    ring_c: [3]f32,
    ground_c: [3]f32,
    emit_c: [3]f32,
    tx_opt: ?vfx.Tex,
) bool {
    const wc = getOrTraceWallContour(f.wall_id, seed_m);
    const wave_dist: f32 = if (f.spread_speed > 0.01) elapsed * (f.spread_speed * toM) else 999.0;
    const band_w: f32 = @max(f.radius * toM, 1.4);
    const etx_opt = if (fd.emit_tex.len > 0) kit.plainTex(s, fd.emit_tex, 0.3, 0.4, fd.toon) else tx_opt;
    const fx_pk = if (tx_opt) |tx| tx.pack() else [4]f32{ -1, 0, 0, 0 };
    const m_pk = if (tx_opt) |tx| tx.pack2() else [4]f32{ -1, 0, 0, 1 };

    for ([_]*const WallArm{ &wc.arm_cw, &wc.arm_ccw }) |arm| {
        if (arm.len < 2) continue;
        const total_arc = arm.arc[arm.len - 1];
        var tip_pos: ?Vec2 = null;
        for (0..arm.len - 1) |i| {
            if (arm.arc[i] > wave_dist) break;
            const p0 = arm.pts[i];
            const p1 = arm.pts[i + 1];
            const n0 = arm.normals[i];
            const n1 = arm.normals[i + 1];
            const seg_end_t = std.math.clamp((wave_dist - arm.arc[i]) / @max(arm.arc[i + 1] - arm.arc[i], 0.1), 0, 1);
            const q1 = p0.lerp(p1, seg_end_t);
            const qn1 = n0.lerp(n1, seg_end_t);
            const edge_k = std.math.clamp((wave_dist - arm.arc[i]) / 1.4, 0.25, 1.0);
            const uv_u0 = arm.arc[i] * 0.24 - v.time * fd.scroll[0];
            const uv_u1 = (arm.arc[i] + (arm.arc[i + 1] - arm.arc[i]) * seg_end_t) * 0.24 - v.time * fd.scroll[0];
            const y0 = state.gy(p0);
            const y1 = state.gy(q1);
            const o0 = p0.add(n0.mul(band_w));
            const o1 = q1.add(qn1.mul(band_w));
            const oy0 = state.gy(o0);
            const oy1 = state.gy(o1);
            const ctr = p0.lerp(o1, 0.5);

            // Dark ground shadow base + textured billowing ground shroud.
            b.s.ribbons.append(b.gpa, .{
                .a = .{ p0.x, y0 + 0.06, -p0.y, uv_u0 },
                .b = .{ o0.x, oy0 + 0.06, -o0.y, uv_u0 },
                .c = .{ q1.x, y1 + 0.06, -q1.y, uv_u1 },
                .d = .{ o1.x, oy1 + 0.06, -o1.y, uv_u1 },
                .color = .{ style.ink[0], style.ink[1], style.ink[2], 0.56 * edge_k },
            }) catch {};
            b.s.ribbons.append(b.gpa, .{
                .a = .{ p0.x, y0 + 0.10, -p0.y, uv_u0 },
                .b = .{ o0.x, oy0 + 0.10, -o0.y, uv_u0 },
                .c = .{ q1.x, y1 + 0.10, -q1.y, uv_u1 },
                .d = .{ o1.x, oy1 + 0.10, -o1.y, uv_u1 },
                .color = .{ ground_c[0], ground_c[1], ground_c[2], fd.ground_a * edge_k },
                .fx = fx_pk,
                .sh = .{ 0.25, 0, 0, 1 }, // lint:ok ribbon params, not a colour
                .ctr = .{ ctr.x, y0 + 0.1, -ctr.y, 0.18 },
                .m = m_pk,
            }) catch {};
            // Vertical billowing wall mist curtain.
            const c0 = p0.add(n0.mul(band_w * 0.18));
            const c1 = q1.add(qn1.mul(band_w * 0.18));
            b.s.ribbons.append(b.gpa, .{
                .a = .{ c0.x, y0 + 0.05, -c0.y, uv_u0 },
                .b = .{ c0.x, y0 + fd.h, -c0.y, uv_u0 },
                .c = .{ c1.x, y1 + 0.05, -c1.y, uv_u1 },
                .d = .{ c1.x, y1 + fd.h, -c1.y, uv_u1 },
                .color = .{ col[0], col[1], col[2], fd.wall_a * edge_k },
                .fx = fx_pk,
                .sh = .{ 0.30, 0, 0, 1 }, // lint:ok ribbon params, not a colour
                .ctr = .{ ctr.x, y0 + fd.h * 0.5, -ctr.y, 0.25 },
                .m = m_pk,
            }) catch {};
            // Crisp outer rim line along mist boundary.
            if (fd.perimeter_ring and fd.ring_a > 0.01) {
                const seg_o = o1.sub(o0);
                const sl_o = seg_o.len();
                if (sl_o > 0.04) {
                    const rw = fd.ring_w;
                    const rn = Vec2.init(-seg_o.y / sl_o * rw, seg_o.x / sl_o * rw);
                    b.s.ribbons.append(b.gpa, .{
                        .a = .{ o0.x + rn.x, oy0 + 0.12, -(o0.y + rn.y), uv_u0 },
                        .b = .{ o0.x - rn.x, oy0 + 0.12, -(o0.y - rn.y), uv_u0 },
                        .c = .{ o1.x + rn.x, oy1 + 0.12, -(o1.y + rn.y), uv_u1 },
                        .d = .{ o1.x - rn.x, oy1 + 0.12, -(o1.y - rn.y), uv_u1 },
                        .color = .{ ring_c[0], ring_c[1], ring_c[2], fd.ring_a * edge_k },
                    }) catch {};
                }
            }
            if (arm.arc[i + 1] > wave_dist) {
                tip_pos = q1.add(qn1.mul(band_w * 0.45));
            } else if ((i % 4 == 0) and etx_opt != null) {
                const wp = p0.add(n0.mul(band_w * 0.42));
                v.emit(.{
                    .kind = .glow,
                    .n = v.rate(4.0, 1.0 / 60.0),
                    .p = at(wp, 0.35),
                    .jitter = 0.45,
                    .flat = true,
                    .up = 1.4,
                    .life = .{ 0.35, 0.65 },
                    .s0 = fd.emit_size,
                    .s1 = fd.emit_size * 0.35,
                    .col = emit_c,
                    .col2 = col2,
                    .alpha = 0.72,
                    .add = fd.emit_add,
                    .tex = etx_opt,
                });
            }
        }
        if (tip_pos) |tp| if (wave_dist < total_arc) {
            v.part1(at(tp, 0.55), 0.45, k3(ring_c, 2.3));
            b.light(at(tp, 0.75), k3(col, 2.2), 5.0);
            if (etx_opt) |etx| v.emit(.{
                .kind = .glow,
                .n = 2,
                .p = at(tp, 0.4),
                .jitter = 0.35,
                .up = 1.6,
                .life = .{ 0.22, 0.42 },
                .s0 = fd.emit_size * 1.4,
                .s1 = fd.emit_size * 0.4,
                .col = ring_c,
                .col2 = col,
                .alpha = 0.88,
                .add = fd.emit_add,
                .tex = etx,
            });
        };
    }
    return true;
}
