//! First-principles Guide-Strand 3D Ribbon Hair generator (Yoimiya-inspired silhouette, Round 2):
//! Fixed outward CCW winding on every solid cambered strand, smooth nape-hugging scalp cap (zero flat shelf!),
//! full overlapping layered bangs (no skinny toothpick gaps), sweeping cheek locks, and voluminous high side-ponytail!
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const Vec3 = math.Vec3;
const CharSpec = spec.CharSpec;
const Region = spec.Region;
const QuadMesh = qm.QuadMesh;
const Vertex = qm.Vertex;

const Strand = struct {
    pts: [4]Vec3, // cubic Bezier control points relative to head center
    width: f32,
    thick: f32,
    camber: f32 = 0.38,
    segs: usize = 9,
    region: Region = .hair,
    spec_w: f32 = 1.0,
};

fn bezier3(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t: f32) Vec3 {
    const u = 1.0 - t;
    const uu = u * u;
    const tt = t * t;
    return p0.mul(uu * u).add(p1.mul(3.0 * uu * t)).add(p2.mul(3.0 * u * tt)).add(p3.mul(tt * t));
}

fn bezier3Tan(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t: f32) Vec3 {
    const u = 1.0 - t;
    return p1.sub(p0).mul(3.0 * u * u)
        .add(p2.sub(p1).mul(6.0 * u * t))
        .add(p3.sub(p2).mul(3.0 * t * t))
        .norm();
}

/// Emits one closed, outward-oriented 4-sided cambered 3D anime hair lock tapering smoothly to a crisp anime tip!
fn addStrand(mesh: *QuadMesh, origin: Vec3, st: Strand) !void {
    const N = st.segs;
    var rings: [16][4]u32 = undefined;
    std.debug.assert(N < 16);

    for (0..N + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N));
        const p_loc = bezier3(st.pts[0], st.pts[1], st.pts[2], st.pts[3], t);
        const tan = bezier3Tan(st.pts[0], st.pts[1], st.pts[2], st.pts[3], t);

        var out = p_loc;
        if (out.dot(out) < 1e-4) out = Vec3.init(0, 1, 0);
        out = out.sub(tan.mul(out.dot(tan)));
        if (out.dot(out) < 1e-5) out = Vec3.init(0, 0, 1);
        out = out.norm();
        const side = tan.cross(out).norm(); // side x tan = +out!

        const w_env = @sin(std.math.pow(f32, 1.0 - t, 0.70) * std.math.pi * 0.5) * (0.52 + 0.48 * @min(t * 4.2, 1.0));
        const hw = @max(st.width * w_env, 0.0014);
        const ht = @max(st.thick * (0.38 + 0.62 * w_env), 0.0012);

        const p_world = origin.add(p_loc);
        // Right-handed outward order: 0=outer, 1=+side, 2=inner, 3=-side
        // Check: (p1 - p0) x (+tan) = (+side - out) x (+tan) = (+out + side) -> 100% OUTWARD CCW!
        const offsets = [4]Vec3{
            out.mul(ht * (1.0 + st.camber)),
            side.mul(hw).add(out.mul(-ht * 0.12)),
            out.mul(-ht * 0.85),
            side.mul(-hw).add(out.mul(-ht * 0.12)),
        };
        const us = [4]f32{ 0.5, 1.0, 0.5, 0.0 };

        for (0..4) |k| {
            var v: Vertex = .{
                .pos = p_world.add(offsets[k]),
                .uv = .{ us[k], t },
                .outline_w = if (i == 0) 0.0008 else 0.0019 * (0.45 + 0.55 * w_env),
                .spec = st.spec_w,
            };
            qm.setBone1(&v, .head);
            rings[i][k] = try mesh.addVert(v);
        }
    }

    for (0..N) |i| {
        try mesh.bridgeClosed(&rings[i], &rings[i + 1], st.region);
    }
    // Root cap faces -tan (reverse of ring[0]); tip cap faces +tan (forward ring[N]!)
    _ = try mesh.addQuad(.{ .v = .{ rings[0][3], rings[0][2], rings[0][1], rings[0][0] }, .region = st.region });
    _ = try mesh.addQuad(.{ .v = .{ rings[N][0], rings[N][1], rings[N][2], rings[N][3] }, .region = st.region });
}

/// Smooth cranium & nape-hugging scalp cap (tapers cleanly inward at nape — zero abrupt bob shelf!).
fn addScalpCap(mesh: *QuadMesh, sp: CharSpec) !void {
    const cy = sp.headCenterY();
    const cz0: f32 = 0.005;
    const hw = sp.head_w * 0.54;
    const hh = sp.head_h * 0.54;
    const hd = sp.head_d * 0.55;

    const NR: usize = 20;
    const rings_phi = [_]f32{ -0.78, -0.45, -0.10, 0.25, 0.62, 0.98, 1.28 };
    var rings: [rings_phi.len][NR]u32 = undefined;
    for (rings_phi, 0..) |phi, ri| {
        const cp = @cos(phi);
        const sphi = @sin(phi);
        for (0..NR) |k| {
            const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, NR));
            const sx = @sin(theta);
            const cz = @cos(theta);
            // Front hairline lifts high behind bangs (never shows a straight bar!); back hugs nape smoothly!
            const front_lift: f32 = if (cz > 0) 0.088 * cz * @max(0.0, 1.0 - phi * 0.80) else -0.014 * (-cz) * @max(0.0, 0.4 - phi);
            var y = cy + hh * sphi + front_lift;
            var r_scale: f32 = 1.0;
            if (cz > 0.15 and ri <= 3) r_scale = 0.84;
            if (ri == 0 and cz <= 0.0) r_scale = 0.72;
            if (ri <= 2 and cz > 0.12) y = @max(y, sp.yEye() + 0.068);
            const x = sx * hw * cp * r_scale;
            const z = cz0 + cz * hd * (if (cz < 0) @as(f32, 1.08) else 0.95) * cp * r_scale;
            var v: Vertex = .{
                .pos = Vec3.init(x, y, z),
                .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, NR), 0.15 + 0.55 * @as(f32, @floatFromInt(ri)) / 6.0 },
                .outline_w = if (ri == 0) 0.0008 else 0.0019,
                .spec = 0.88,
            };
            qm.setBone1(&v, .head);
            rings[ri][k] = try mesh.addVert(v);
        }
    }
    for (0..rings_phi.len - 1) |ri| {
        try mesh.bridgeClosed(&rings[ri], &rings[ri + 1], .hair);
    }
    var cap: [6][6]u32 = undefined;
    const top = rings[rings_phi.len - 1];
    for (0..6) |i| cap[0][i] = top[i];
    for (1..6) |i| cap[i][5] = top[5 + i];
    for (1..6) |i| cap[5][5 - i] = top[10 + i];
    for (1..5) |i| cap[5 - i][0] = top[15 + i];
    for (1..5) |r| {
        const vr = @as(f32, @floatFromInt(r)) / 5.0;
        for (1..5) |c| {
            const uc = @as(f32, @floatFromInt(c)) / 5.0;
            const pb = mesh.verts.items[cap[0][c]].pos;
            const pt = mesh.verts.items[cap[5][c]].pos;
            const pl = mesh.verts.items[cap[r][0]].pos;
            const pr = mesh.verts.items[cap[r][5]].pos;
            const p00 = mesh.verts.items[cap[0][0]].pos;
            const p05 = mesh.verts.items[cap[0][5]].pos;
            const p50 = mesh.verts.items[cap[5][0]].pos;
            const p55 = mesh.verts.items[cap[5][5]].pos;
            var p = pb.mul(1 - vr).add(pt.mul(vr)).add(pl.mul(1 - uc)).add(pr.mul(uc))
                .sub(p00.mul((1 - uc) * (1 - vr)).add(p05.mul(uc * (1 - vr))).add(p50.mul((1 - uc) * vr)).add(p55.mul(uc * vr)));
            p.y += 0.014 * @sin(uc * std.math.pi) * @sin(vr * std.math.pi);
            var v: Vertex = .{ .pos = p, .uv = .{ 0.5, 0.1 }, .outline_w = 0.0018, .spec = 0.88 };
            qm.setBone1(&v, .head);
            cap[r][c] = try mesh.addVert(v);
        }
    }
    for (0..5) |r| {
        for (0..5) |c| {
            _ = try mesh.addQuad(.{ .v = .{ cap[r][c], cap[r][c + 1], cap[r + 1][c + 1], cap[r + 1][c] }, .region = .hair });
        }
    }
}

/// Sleek crimson & gold Yoimiya hair tie nestled cleanly around ponytail base.
fn addHairOrnament(mesh: *QuadMesh, origin: Vec3) !void {
    const center = origin.add(Vec3.init(0.068, 0.112, -0.056));
    const axis = Vec3.init(0.55, 0.52, -0.65).norm();
    const u_ax = axis.cross(Vec3.init(0, 1, 0)).norm();
    const v_ax = axis.cross(u_ax).norm();

    const NU: usize = 12;
    const NV: usize = 6;
    const R: f32 = 0.025;
    const r: f32 = 0.0085;
    var grid: [NU][NV]u32 = undefined;
    for (0..NU) |i| {
        const a = @as(f32, @floatFromInt(i)) * (std.math.tau / @as(f32, NU));
        const rad = u_ax.mul(@cos(a)).add(v_ax.mul(@sin(a)));
        const ring_c = center.add(rad.mul(R));
        for (0..NV) |j| {
            const b = @as(f32, @floatFromInt(j)) * (std.math.tau / @as(f32, NV));
            const off = rad.mul(@cos(b) * r).add(axis.mul(@sin(b) * r));
            var v: Vertex = .{ .pos = ring_c.add(off), .uv = .{ 0.5, 0.5 }, .outline_w = 0.0014, .spec = 0.9 };
            qm.setBone1(&v, .head);
            grid[i][j] = try mesh.addVert(v);
        }
    }
    for (0..NU) |i| {
        const ni = (i + 1) % NU;
        const reg: Region = if (i % 4 == 0) .gold else .cloth_pri;
        for (0..NV) |j| {
            const nj = (j + 1) % NV;
            _ = try mesh.addQuad(.{ .v = .{ grid[i][j], grid[ni][j], grid[ni][nj], grid[i][nj] }, .region = reg });
        }
    }
}

pub fn buildHair(mesh: *QuadMesh, sp: CharSpec) !void {
    const origin = Vec3.init(0, sp.headCenterY(), 0.006);
    try addScalpCap(mesh, sp);

    // =========================================================================
    // 1. Full Layered Yoimiya Bangs (broad sweeping foreground planes + delicate parted wisps!)
    //    No toothpick gaps — overlaps smoothly across entire forehead hairline!
    // =========================================================================
    const bangs = [_]Strand{
        // Broad left-forehead sweeping bang curtain (sweeps gently outward above left eye!)
        .{ .pts = .{ Vec3.init(-0.004, 0.132, 0.024), Vec3.init(0.026, 0.112, 0.094), Vec3.init(0.048, 0.052, 0.101), Vec3.init(0.056, -0.004, 0.090) }, .width = 0.036, .thick = 0.011 },
        // Broad right-forehead sweeping bang curtain (sweeps softly across right brow!)
        .{ .pts = .{ Vec3.init(0.002, 0.132, 0.024), Vec3.init(-0.030, 0.112, 0.094), Vec3.init(-0.050, 0.052, 0.100), Vec3.init(-0.054, -0.006, 0.090) }, .width = 0.036, .thick = 0.011 },
        // Center-left delicate parting lock (leaves airy window between brows!)
        .{ .pts = .{ Vec3.init(-0.002, 0.132, 0.030), Vec3.init(0.004, 0.104, 0.102), Vec3.init(0.012, 0.046, 0.106), Vec3.init(0.006, -0.014, 0.100) }, .width = 0.017, .thick = 0.009 },
        // Center-right fine accent wisp
        .{ .pts = .{ Vec3.init(-0.006, 0.130, 0.030), Vec3.init(-0.016, 0.100, 0.102), Vec3.init(-0.022, 0.044, 0.105), Vec3.init(-0.016, -0.006, 0.099) }, .width = 0.015, .thick = 0.008 },
        // Outer left temple broad lock blending seamlessly into side-cheek framing lock
        .{ .pts = .{ Vec3.init(0.022, 0.124, 0.016), Vec3.init(0.072, 0.094, 0.074), Vec3.init(0.092, 0.028, 0.074), Vec3.init(0.084, -0.042, 0.068) }, .width = 0.034, .thick = 0.012 },
        // Outer right temple broad lock
        .{ .pts = .{ Vec3.init(-0.022, 0.124, 0.016), Vec3.init(-0.072, 0.094, 0.074), Vec3.init(-0.092, 0.028, 0.074), Vec3.init(-0.084, -0.044, 0.068) }, .width = 0.034, .thick = 0.012 },
    };
    for (bangs) |b| try addStrand(mesh, origin, b);

    // =========================================================================
    // 2. Iconic Face-Framing Cheek Locks (sweeping cleanly behind the 90-deg eye/nose profile!)
    // =========================================================================
    const side_locks = [_]Strand{
        .{ .pts = .{ Vec3.init(0.044, 0.112, -0.002), Vec3.init(0.098, 0.054, 0.030), Vec3.init(0.098, -0.042, 0.036), Vec3.init(0.068, -0.138, 0.046) }, .width = 0.028, .thick = 0.012, .segs = 11 },
        .{ .pts = .{ Vec3.init(-0.044, 0.112, -0.002), Vec3.init(-0.098, 0.052, 0.028), Vec3.init(-0.098, -0.046, 0.034), Vec3.init(-0.068, -0.128, 0.044) }, .width = 0.028, .thick = 0.012, .segs = 11 },
        .{ .pts = .{ Vec3.init(0.052, 0.102, -0.022), Vec3.init(0.108, 0.036, 0.002), Vec3.init(0.106, -0.048, -0.004), Vec3.init(0.088, -0.115, 0.004) }, .width = 0.032, .thick = 0.013 },
        .{ .pts = .{ Vec3.init(-0.052, 0.102, -0.022), Vec3.init(-0.108, 0.036, 0.002), Vec3.init(-0.106, -0.048, -0.004), Vec3.init(-0.086, -0.108, 0.004) }, .width = 0.032, .thick = 0.013 },
    };
    for (side_locks) |sl| try addStrand(mesh, origin, sl);

    // =========================================================================
    // 3. Back Crown Sweeps & Soft Nape Locks (smooth rounded back-of-head profile!)
    // =========================================================================
    const knot = Vec3.init(0.066, 0.108, -0.054);
    const back_sweeps = [_]Strand{
        .{ .pts = .{ Vec3.init(-0.062, 0.088, -0.036), Vec3.init(-0.050, 0.082, -0.104), Vec3.init(0.014, 0.094, -0.096), knot }, .width = 0.038, .thick = 0.014 },
        .{ .pts = .{ Vec3.init(-0.044, 0.008, -0.088), Vec3.init(-0.014, 0.046, -0.118), Vec3.init(0.034, 0.082, -0.098), knot }, .width = 0.042, .thick = 0.015 },
        .{ .pts = .{ Vec3.init(0.022, 0.006, -0.094), Vec3.init(0.050, 0.046, -0.114), Vec3.init(0.064, 0.082, -0.090), knot }, .width = 0.040, .thick = 0.014 },
        .{ .pts = .{ Vec3.init(0.072, 0.040, -0.054), Vec3.init(0.102, 0.066, -0.074), Vec3.init(0.090, 0.094, -0.068), knot }, .width = 0.034, .thick = 0.013 },
        // Soft tapered nape wisps hugging the back of the neck cleanly
        .{ .pts = .{ Vec3.init(-0.040, -0.038, -0.084), Vec3.init(-0.046, -0.074, -0.088), Vec3.init(-0.042, -0.108, -0.078), Vec3.init(-0.048, -0.132, -0.066) }, .width = 0.024, .thick = 0.010 },
        .{ .pts = .{ Vec3.init(0.000, -0.042, -0.090), Vec3.init(0.002, -0.078, -0.092), Vec3.init(0.004, -0.110, -0.080), Vec3.init(0.008, -0.134, -0.068) }, .width = 0.026, .thick = 0.010 },
        .{ .pts = .{ Vec3.init(0.038, -0.038, -0.084), Vec3.init(0.044, -0.074, -0.088), Vec3.init(0.042, -0.108, -0.078), Vec3.init(0.046, -0.130, -0.066) }, .width = 0.024, .thick = 0.010 },
    };
    for (back_sweeps) |bs| try addStrand(mesh, origin, bs);

    // =========================================================================
    // 4. Voluminous Energetic High Side-Ponytail (broad sunlit flame-like clusters like Yoimiya!)
    // =========================================================================
    const tail_tufts = [_]Strand{
        .{ .pts = .{ knot, Vec3.init(0.120, 0.160, -0.066), Vec3.init(0.178, 0.164, -0.074), Vec3.init(0.222, 0.128, -0.080) }, .width = 0.040, .thick = 0.018, .segs = 10 },
        .{ .pts = .{ knot, Vec3.init(0.130, 0.134, -0.056), Vec3.init(0.186, 0.112, -0.066), Vec3.init(0.218, 0.066, -0.074) }, .width = 0.038, .thick = 0.017, .segs = 10 },
        .{ .pts = .{ knot, Vec3.init(0.118, 0.110, -0.098), Vec3.init(0.168, 0.064, -0.130), Vec3.init(0.194, -0.015, -0.136) }, .width = 0.042, .thick = 0.019, .segs = 11 },
        .{ .pts = .{ knot, Vec3.init(0.094, 0.092, -0.118), Vec3.init(0.124, 0.022, -0.156), Vec3.init(0.136, -0.072, -0.150) }, .width = 0.040, .thick = 0.018, .segs = 11 },
        .{ .pts = .{ knot, Vec3.init(0.092, 0.168, -0.078), Vec3.init(0.126, 0.196, -0.098), Vec3.init(0.160, 0.198, -0.112) }, .width = 0.030, .thick = 0.014, .segs = 9 },
        .{ .pts = .{ knot, Vec3.init(0.116, 0.078, -0.068), Vec3.init(0.162, 0.020, -0.076), Vec3.init(0.196, -0.026, -0.064) }, .width = 0.030, .thick = 0.014, .segs = 9 },
    };
    for (tail_tufts) |tt| try addStrand(mesh, origin, tt);

    try addHairOrnament(mesh, origin);
}
