const std = @import("std");
const sh = @import("shared.zig");
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const Vec3 = sh.Vec3;
const CharSpec = spec.CharSpec;
const Region = spec.Region;
const QuadMesh = qm.QuadMesh;
const Vertex = qm.Vertex;

const HeadFrame = struct {
    sp: CharSpec,
    origin: Vec3,
    hw: f32,
    hh: f32,
    hd: f32,
    scale_ref: f32,
    stylize: f32,
    ny_eye: f32,
    ny_brow: f32,

    fn init(sp: CharSpec) HeadFrame {
        const hw = sp.head_w * 0.5;
        const hh = sp.head_h * 0.5;
        const hd = sp.head_d * 0.5;
        const cy = sp.headCenterY();
        return .{ .sp = sp, .origin = Vec3.init(0.0, cy, 0.006), .hw = hw, .hh = hh, .hd = hd, .scale_ref = (hw + hh + hd) / 3.0, .stylize = sp.stylize_anime, .ny_eye = (sp.yEye() - cy) / hh, .ny_brow = (sp.yEye() + sp.eye_half_h * 1.85 - cy) / hh };
    }

    inline fn pt(self: HeadFrame, nx: f32, ny: f32, nz: f32) Vec3 {
        const front_z_fit: f32 = if (nz > 0.0) sh.lerp(0.90, 1.00, self.stylize) else 1.0;
        return Vec3.init(nx * self.hw, ny * self.hh, nz * self.hd * front_z_fit);
    }

    fn skullSurface(self: HeadFrame, phi: f32, theta: f32) Vec3 {
        const sx = @sin(theta);
        const cz = @cos(theta);
        const cp = @cos(phi);
        const sphi = @sin(phi);
        const real_w = 1.0 - self.stylize;

        var rx = self.hw * cp;
        var rz_f = self.hd * cp;
        var rz_b = self.hd * 1.06 * cp;
        var y = self.hh * sphi;

        if (phi < 0.0) {
            const lower = std.math.clamp(-phi / (std.math.pi * 0.46), 0.0, 1.0);
            const cheek_hold = 1.0 + 0.14 * self.stylize * sh.gauss(lower - 0.34, 0.25) + 0.16 * real_w * (0.82 + 0.38 * self.sp.sex) * sh.gauss(lower - 0.60, 0.24);
            rx *= (1.0 - (1.0 - self.sp.jaw_taper) * std.math.pow(f32, lower, 1.85)) * cheek_hold;

            const side_back = sh.smoothstep(0.35, -0.20, cz);
            const min_lat_rx = self.sp.neck_rx * (1.03 + 0.12 * (1.0 - lower));
            rx = rx * (1.0 - side_back) + @max(rx, min_lat_rx) * side_back;

            const rz_f_anime = (self.hd * cp * (0.95 + 0.14 * (1.0 - lower))) + self.sp.chin_z_bias * sh.gauss(lower - 0.68, 0.28) + 0.015 * sh.smoothstep(0.58, 0.95, lower) * (1.0 - 0.38 * sh.smoothstep(0.90, 1.0, lower));
            const submental_round = sh.smoothstep(0.72, 0.96, lower) * (1.0 - 0.42 * sh.gauss(sx, 0.34));
            const rz_f_real = self.hd * (0.888 - 0.115 * lower * lower) * (1.0 - 0.52 * submental_round);
            rz_f = rz_f_anime * self.stylize + rz_f_real * real_w;

            const occ_t = sh.smoothstep(0.16, 0.88, lower);
            const rz_b_occ = self.hd * 1.06 * (1.0 - 0.18 * lower * lower);
            const nuchal_rz = self.sp.neck_rz * (1.20 + 0.14 * (1.0 - lower)) + 0.0075;
            rz_b = rz_b_occ * (1.0 - occ_t) + nuchal_rz * occ_t;

            y += 0.013 * std.math.pow(f32, lower, 1.35) * sh.smoothstep(0.08, 0.85, @max(0.0, -cz) + @abs(sx) * 0.42);
        } else {
            const up_t = sh.smoothstep(0.0, 0.42, phi);
            const rz_f0 = self.hd * (1.09 * self.stylize + 0.888 * real_w);
            rz_f = (rz_f0 * (1.0 - up_t) + self.hd * up_t) * cp;
            rz_b *= (1.0 + 0.045 * @sin(phi * 2.0));
        }

        var x = sx * rx;
        var z = if (cz >= 0.0) cz * rz_f else cz * rz_b;

        const y_world = self.origin.y + y;
        const front = @max(0.0, cz);
        const cheek_bump = self.sp.cheek_fullness * sh.gauss(y_world - (self.sp.yNose() - 0.010), 0.030) * sh.gauss(@abs(x) - (self.sp.eye_x + 0.016), 0.028) * sh.smoothstep(0.20, 0.82, front);
        z += cheek_bump * 0.85;
        x += (if (x >= 0.0) @as(f32, 1.0) else -1.0) * cheek_bump * 0.72;
        z += 0.0042 * sh.gauss(y_world - (self.sp.yEye() + 0.024), 0.012) * sh.gauss(@abs(x) - self.sp.eye_x, 0.028) * sh.smoothstep(0.45, 0.95, front);

        const ear_band = sh.gauss(phi + 0.46, 0.22) * sh.gauss(@abs(sx) - 0.96, 0.18) * sh.smoothstep(0.35, -0.15, cz);
        x += (if (x >= 0.0) @as(f32, 1.0) else -1.0) * 0.0095 * ear_band;
        z -= 0.0040 * ear_band;
        return Vec3.init(x, y, z);
    }

    fn baseShellOffset(self: HeadFrame, phi: f32, theta: f32, knot_loc: Vec3, p_skull: Vec3) Vec3 {
        const sx = @sin(theta);
        const cz = @cos(theta);
        const occ_loft = (0.0065 + 0.0035 * self.stylize) * sh.smoothstep(-0.55, 0.45, phi) * @max(0.0, -cz);
        const side_loft = (0.0055 + 0.0030 * self.stylize) * (0.35 + 0.65 * sh.gauss(phi - 0.80, 0.45)) * @abs(sx);
        const front_loft = (0.0045 + 0.0025 * self.stylize) * sh.smoothstep(0.15, 0.95, phi) * @max(0.0, cz);
        const dk = p_skull.sub(knot_loc);
        const gather_bulge = 0.0045 * sh.gauss(@sqrt(dk.dot(dk)), 0.065) * sh.smoothstep(-0.20, 0.45, phi);
        const part_dip = -0.0032 * sh.gauss(p_skull.x + 0.10 * self.hw, 0.013) * sh.smoothstep(0.75, 1.38, phi) * sh.smoothstep(-0.30, 0.55, cz);
        const out_dir = sh.safeNorm(Vec3.init(p_skull.x, p_skull.y * 0.92, p_skull.z), Vec3.init(sx * @cos(phi), @sin(phi), cz * @cos(phi)));
        const radial_thick = 0.0042 + 0.0048 * sh.smoothstep(-0.35, 0.65, phi) + occ_loft + side_loft + front_loft + gather_bulge;
        var p = p_skull.add(out_dir.mul(radial_thick));
        p.y += (0.0042 + 0.0028 * self.stylize) * sh.smoothstep(0.35, 1.30, phi) + part_dip;
        return p;
    }

    pub fn pushOutsideHead(self: HeadFrame, p: Vec3, clearance: f32) Vec3 {
        if (p.y < -self.hh * 0.86) {
            const nr_x = self.sp.neck_rx + clearance + 0.003;
            const nr_z = self.sp.neck_rz + clearance + 0.003;
            const zc: f32 = -0.007;
            const dx = p.x / nr_x;
            const dz = (p.z - zc) / nr_z;
            const d2 = dx * dx + dz * dz;
            if (d2 < 1.0 and d2 > 1e-6) {
                const inv = 1.0 / @sqrt(d2);
                return Vec3.init(p.x * inv, p.y, zc + (p.z - zc) * inv);
            }
            return p;
        }
        const r_xz = @sqrt(p.x * p.x + p.z * p.z);
        const theta = std.math.atan2(p.x, p.z);
        const phi = std.math.asin(std.math.clamp(p.y / self.hh, -0.96, 0.98));
        const surf = self.skullSurface(phi, theta);
        const p_len = @sqrt(p.dot(p));
        const target_len = @sqrt(surf.dot(surf)) + clearance;
        if (p_len < target_len and p_len > 1e-5) {
            const dir = p.mul(1.0 / p_len);
            if (r_xz > 1e-4 and p.y < self.hh * 0.65) {
                const horiz = Vec3.init(p.x / r_xz, 0.0, p.z / r_xz);
                return p.add(sh.safeNorm(horiz.mul(0.80).add(dir.mul(0.20)), dir).mul(target_len - p_len));
            }
            return dir.mul(target_len);
        }
        return p;
    }
};

const Anchor = enum { abs, to_knot, from_base };

const LockDef = struct {
    anchor: Anchor = .abs,
    two_span: bool = false,
    p: [5][3]f32,
    w: f32,
    t: f32,
    segs: usize = 10,
    prof: sh.ProfileKind = .blade6,
    camber: f32 = 0.42,
    ridge: f32 = 0.30,
    edge: f32 = 0.64,
    rw: f32 = 0.55,
    pt: f32 = 0.34,
    tp: f32 = 0.72,
    tw0: f32 = 0.0,
    tw1: f32 = 0.0,
    hint: ?[3]f32 = null,
    rp: f32 = 0.42,
    clr: f32 = 0.008,
    rt: f32 = 0.0,
    v0: f32 = 0.08,
    v1: f32 = 0.96,
    uo: f32 = 0.0,
    sw: f32 = 0.95,
    os: f32 = 1.0,
    reg: Region = .hair,
};

fn c4(p0: [3]f32, p1: [3]f32, p2: [3]f32, p3: [3]f32) [5][3]f32 {
    return .{ p0, p1, p2, p3, p3 };
}

fn c5(p0: [3]f32, p1: [3]f32, p2: [3]f32, p3: [3]f32, p4: [3]f32) [5][3]f32 {
    return .{ p0, p1, p2, p3, p4 };
}

fn emitLocks(mesh: *QuadMesh, hf: HeadFrame, base: Vec3, knot: Vec3, s: f32, defs: []const LockDef) !void {
    for (defs) |d| {
        var cp: [5]Vec3 = undefined;
        for (0..5) |i| {
            const c = d.p[i];
            cp[i] = switch (d.anchor) {
                .abs => hf.pt(c[0], c[1], c[2]),
                .to_knot => if (i == 3) knot else hf.pt(c[0], c[1], c[2]),
                .from_base => if (i == 0 and c[0] == 0 and c[1] == 0 and c[2] == 0) base else base.add(hf.pt(c[0], c[1], c[2])),
            };
        }
        var ls: sh.LockSpec = .{ .curve = if (d.two_span) sh.Curve5.twoSpan(cp[0], cp[1], cp[2], cp[3], cp[4]) else sh.Curve5.cubic(cp[0], cp[1], cp[2], cp[3]), .w = d.w * s, .t = d.t * s };
        inline for (@typeInfo(sh.LockSpec).@"struct".field_names) |name| {
            if (comptime (@hasField(LockDef, name) and !std.mem.eql(u8, name, "w") and !std.mem.eql(u8, name, "t") and !std.mem.eql(u8, name, "hint"))) {
                @field(ls, name) = @field(d, name);
            }
        }
        if (d.hint) |h| ls.hint = Vec3.init(h[0], h[1], h[2]);
        try sh.addHairLock(mesh, hf, ls);
    }
}

fn addSculptedHairBase(mesh: *QuadMesh, hf: HeadFrame, knot_loc: Vec3) !void {
    const NR: usize = 32;
    const n_rings: usize = 10;
    var rings: [n_rings][NR]u32 = undefined;
    const part_x = -0.10 * hf.hw;
    const phi_top: f32 = 1.24;

    for (0..n_rings) |ri| {
        const ring_frac = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(n_rings - 1));
        for (0..NR) |k| {
            const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, NR));
            const sx = @sin(theta);
            const cz = @cos(theta);
            const ear_lift = 0.24 * sh.gauss(cz + 0.06, 0.28) * sh.smoothstep(0.55, 0.96, @abs(sx));
            const phi_min = sh.lerp(-0.22, 0.38, sh.smoothstep(-0.10, 0.85, cz)) - 0.56 * sh.smoothstep(0.15, -0.75, cz) + ear_lift;
            const phi = sh.lerp(phi_min, phi_top, ring_frac);
            var p = hf.baseShellOffset(phi, theta, knot_loc, hf.skullSurface(phi, theta));
            const out_dir = sh.safeNorm(Vec3.init(p.x, p.y * 0.90, p.z), Vec3.init(sx, @sin(phi), cz));
            if (ri <= 1) {
                p = hf.pushOutsideHead(p.add(out_dir.mul(if (ri == 0) @as(f32, -0.0040) else -0.0015)), if (ri == 0) @as(f32, 0.0014) else 0.0030);
            } else p = hf.pushOutsideHead(p, 0.0040);
            rings[ri][k] = try sh.addBone1Vert(mesh, hf.origin.add(p), .{ @as(f32, @floatFromInt(k)) / @as(f32, NR) * 2.0, sh.lerp(0.76, 0.14, ring_frac) }, if (ri == 0) 0.00025 else 0.00135, sh.lerp(0.24, 0.42, sh.smoothstep(0.15, 0.85, ring_frac)), 0.0, .head);
        }
    }
    for (0..n_rings - 1) |ri| try mesh.bridgeClosed(&rings[ri], &rings[ri + 1], .hair);

    var inner_rim: [NR]u32 = undefined;
    for (0..NR) |k| {
        const p0 = mesh.verts.items[rings[0][k]].pos.sub(hf.origin);
        inner_rim[k] = try sh.addBone1Vert(mesh, hf.origin.add(Vec3.init(p0.x * 0.72, p0.y + 0.006, p0.z * 0.72)), .{ @as(f32, @floatFromInt(k)) / @as(f32, NR), 0.86 }, 0.0, 0.18, 0.0, .head);
    }
    try mesh.bridgeClosed(&inner_rim, &rings[0], .hair);

    var cap: [9][9]u32 = undefined;
    sh.fillGridBorder(9, 9, &cap, &rings[n_rings - 1]);
    for (1..8) |r| {
        const vr = @as(f32, @floatFromInt(r)) / 8.0;
        for (1..8) |c| {
            const uc = @as(f32, @floatFromInt(c)) / 8.0;
            var p = sh.coonsCellPos(mesh, &cap, r, c, 8, 8);
            const dome = @sin(uc * std.math.pi) * @sin(vr * std.math.pi);
            const loc_x = p.x - hf.origin.x;
            p.y += (0.0062 + 0.0018 * hf.stylize) * dome - 0.0036 * sh.gauss(loc_x - part_x, 0.013) * dome;
            cap[r][c] = try sh.addBone1Vert(mesh, p, .{ 0.5 + loc_x * 2.0, 0.09 }, 0.00135, 0.42, 0.0, .head);
        }
    }
    try sh.emitGridQuads(mesh, &cap, 8, 8, .hair);
}

const back_fan_defs = [_]LockDef{
    .{ .anchor = .to_knot, .p = c4(.{ -0.18, 0.99, -0.02 }, .{ -0.10, 1.06, -0.58 }, .{ 0.28, 0.94, -0.92 }, .{ 0, 0, 0 }), .w = 0.036, .t = 0.0092, .segs = 11, .rw = 0.56, .pt = 0.44, .tp = 0.62, .camber = 0.36, .ridge = 0.34, .edge = 0.52, .clr = 0.0135, .rt = 0.004, .v0 = 0.12, .v1 = 0.72, .uo = 0.04, .sw = 0.90, .os = 0.78 },
    .{ .anchor = .to_knot, .p = c4(.{ 0.24, 0.97, -0.06 }, .{ 0.56, 0.96, -0.48 }, .{ 0.70, 0.84, -0.76 }, .{ 0, 0, 0 }), .w = 0.034, .t = 0.0090, .segs = 10, .rw = 0.58, .pt = 0.42, .tp = 0.60, .camber = 0.34, .ridge = 0.32, .edge = 0.50, .clr = 0.0112, .rt = 0.004, .v0 = 0.12, .v1 = 0.72, .uo = 0.19, .sw = 0.88, .os = 0.78 },
    .{ .anchor = .to_knot, .p = c4(.{ -0.62, 0.76, -0.20 }, .{ -0.56, 0.82, -0.88 }, .{ 0.06, 0.78, -1.14 }, .{ 0, 0, 0 }), .w = 0.038, .t = 0.0094, .segs = 11, .rw = 0.62, .pt = 0.46, .tp = 0.62, .camber = 0.36, .ridge = 0.34, .edge = 0.52, .clr = 0.0112, .rt = 0.004, .v0 = 0.14, .v1 = 0.74, .uo = 0.33, .sw = 0.86, .os = 0.78 },
    .{ .anchor = .to_knot, .p = c4(.{ -0.84, 0.36, -0.26 }, .{ -0.74, 0.50, -1.04 }, .{ -0.02, 0.66, -1.18 }, .{ 0, 0, 0 }), .w = 0.032, .t = 0.0088, .segs = 11, .rw = 0.60, .pt = 0.46, .tp = 0.62, .camber = 0.42, .ridge = 0.38, .edge = 0.58, .clr = 0.0146, .rt = 0.005, .v0 = 0.16, .v1 = 0.76, .uo = 0.48, .sw = 0.92, .os = 0.76 },
    .{ .anchor = .to_knot, .p = c4(.{ -0.92, -0.14, -0.38 }, .{ -0.76, 0.16, -1.10 }, .{ 0.06, 0.50, -1.18 }, .{ 0, 0, 0 }), .w = 0.040, .t = 0.0094, .segs = 11, .rw = 0.68, .pt = 0.46, .tp = 0.62, .camber = 0.36, .ridge = 0.32, .edge = 0.50, .clr = 0.0110, .rt = 0.004, .v0 = 0.18, .v1 = 0.78, .uo = 0.61, .sw = 0.84, .os = 0.78 },
    .{ .anchor = .to_knot, .p = c4(.{ -0.72, -0.62, -0.64 }, .{ -0.52, -0.14, -1.16 }, .{ 0.14, 0.40, -1.20 }, .{ 0, 0, 0 }), .w = 0.034, .t = 0.0088, .segs = 11, .rw = 0.68, .pt = 0.48, .tp = 0.62, .camber = 0.42, .ridge = 0.38, .edge = 0.56, .clr = 0.0146, .rt = 0.005, .v0 = 0.22, .v1 = 0.80, .uo = 0.74, .sw = 0.88, .os = 0.76 },
    .{ .anchor = .to_knot, .p = c4(.{ -0.34, -0.76, -0.84 }, .{ -0.18, -0.22, -1.20 }, .{ 0.28, 0.38, -1.18 }, .{ 0, 0, 0 }), .w = 0.044, .t = 0.0094, .segs = 11, .rw = 0.74, .pt = 0.48, .tp = 0.62, .camber = 0.36, .ridge = 0.32, .edge = 0.48, .clr = 0.0110, .rt = 0.004, .v0 = 0.22, .v1 = 0.80, .uo = 0.86, .sw = 0.82, .os = 0.76 },
    .{ .anchor = .to_knot, .p = c4(.{ 0.06, -0.78, -0.88 }, .{ 0.22, -0.20, -1.22 }, .{ 0.46, 0.38, -1.16 }, .{ 0, 0, 0 }), .w = 0.035, .t = 0.0088, .segs = 11, .rw = 0.70, .pt = 0.46, .tp = 0.62, .camber = 0.42, .ridge = 0.38, .edge = 0.56, .clr = 0.0146, .rt = 0.005, .v0 = 0.22, .v1 = 0.80, .uo = 0.12, .sw = 0.88, .os = 0.76 },
    .{ .anchor = .to_knot, .p = c4(.{ 0.46, -0.68, -0.74 }, .{ 0.68, -0.16, -1.06 }, .{ 0.68, 0.40, -1.04 }, .{ 0, 0, 0 }), .w = 0.040, .t = 0.0092, .segs = 11, .rw = 0.72, .pt = 0.46, .tp = 0.62, .camber = 0.36, .ridge = 0.32, .edge = 0.50, .clr = 0.0110, .rt = 0.004, .v0 = 0.22, .v1 = 0.80, .uo = 0.39, .sw = 0.84, .os = 0.76 },
    .{ .anchor = .to_knot, .p = c4(.{ 0.80, -0.34, -0.48 }, .{ 0.98, 0.14, -0.84 }, .{ 0.84, 0.52, -0.92 }, .{ 0, 0, 0 }), .w = 0.032, .t = 0.0086, .segs = 10, .rw = 0.66, .pt = 0.44, .tp = 0.60, .camber = 0.42, .ridge = 0.38, .edge = 0.56, .clr = 0.0144, .rt = 0.005, .v0 = 0.18, .v1 = 0.78, .uo = 0.64, .sw = 0.88, .os = 0.76 },
    .{ .anchor = .to_knot, .p = c4(.{ 0.92, 0.24, -0.24 }, .{ 1.06, 0.48, -0.62 }, .{ 0.90, 0.66, -0.82 }, .{ 0, 0, 0 }), .w = 0.034, .t = 0.0090, .segs = 10, .rw = 0.62, .pt = 0.42, .tp = 0.58, .camber = 0.36, .ridge = 0.32, .edge = 0.50, .clr = 0.0110, .rt = 0.004, .v0 = 0.14, .v1 = 0.74, .uo = 0.89, .sw = 0.86, .os = 0.78 },
};

const nape_wisp_defs = [_]LockDef{
    .{ .p = c4(.{ -0.66, -0.50, -0.68 }, .{ -0.72, -0.82, -0.72 }, .{ -0.66, -1.10, -0.60 }, .{ -0.54, -1.30, -0.44 }), .w = 0.0124, .t = 0.0050, .segs = 8, .prof = .wisp4, .rw = 0.78, .pt = 0.22, .tp = 0.62, .tw1 = 0.22, .clr = 0.0055, .v0 = 0.46, .sw = 0.62, .os = 0.74 },
    .{ .p = c4(.{ -0.34, -0.62, -0.86 }, .{ -0.36, -0.88, -0.86 }, .{ -0.30, -1.08, -0.74 }, .{ -0.18, -1.20, -0.60 }), .w = 0.0130, .t = 0.0052, .segs = 8, .prof = .wisp4, .rw = 0.80, .pt = 0.20, .tp = 0.66, .tw1 = 0.14, .clr = 0.0052, .v0 = 0.50, .v1 = 0.95, .sw = 0.56, .os = 0.70 },
    .{ .p = c4(.{ -0.06, -0.66, -0.92 }, .{ -0.04, -0.88, -0.90 }, .{ 0.00, -1.04, -0.78 }, .{ 0.08, -1.14, -0.68 }), .w = 0.0104, .t = 0.0044, .segs = 7, .prof = .wisp4, .rw = 0.80, .pt = 0.18, .tp = 0.60, .clr = 0.0050, .v0 = 0.52, .sw = 0.54, .os = 0.66 },
    .{ .p = c4(.{ 0.24, -0.64, -0.88 }, .{ 0.26, -0.92, -0.88 }, .{ 0.22, -1.14, -0.74 }, .{ 0.12, -1.26, -0.62 }), .w = 0.0128, .t = 0.0050, .segs = 8, .prof = .wisp4, .rw = 0.80, .pt = 0.22, .tp = 0.64, .tw1 = -0.18, .clr = 0.0052, .v0 = 0.48, .sw = 0.58, .os = 0.70 },
    .{ .p = c4(.{ 0.56, -0.54, -0.72 }, .{ 0.64, -0.86, -0.74 }, .{ 0.62, -1.12, -0.60 }, .{ 0.52, -1.28, -0.44 }), .w = 0.0120, .t = 0.0048, .segs = 8, .prof = .wisp4, .rw = 0.78, .pt = 0.22, .tp = 0.60, .tw1 = -0.22, .clr = 0.0055, .v0 = 0.46, .sw = 0.62, .os = 0.72 },
    .{ .p = c4(.{ -0.52, -0.58, -0.76 }, .{ -0.60, -0.86, -0.82 }, .{ -0.64, -1.10, -0.76 }, .{ -0.72, -1.24, -0.66 }), .w = 0.0062, .t = 0.0030, .segs = 7, .prof = .wisp4, .rw = 0.70, .pt = 0.25, .tp = 0.55, .clr = 0.0060, .v0 = 0.45, .v1 = 0.98, .sw = 0.74, .os = 0.56 },
};

const side_and_ahoge_defs = [_]LockDef{
    .{ .p = c4(.{ -0.04, 1.00, 0.06 }, .{ 0.58, 0.92, 0.14 }, .{ 1.04, 0.38, 0.16 }, .{ 1.08, -0.34, 0.16 }), .w = 0.033, .t = 0.0086, .segs = 11, .rw = 0.46, .pt = 0.46, .tp = 0.68, .camber = 0.36, .ridge = 0.32, .edge = 0.52, .clr = 0.0115, .rt = 0.004, .v0 = 0.06, .v1 = 0.88, .uo = 0.14, .sw = 0.96, .os = 0.78 },
    .{ .anchor = .to_knot, .p = c4(.{ 0.04, 1.00, -0.04 }, .{ 0.76, 0.88, -0.18 }, .{ 0.96, 0.72, -0.58 }, .{ 0, 0, 0 }), .w = 0.034, .t = 0.0088, .segs = 10, .rw = 0.48, .pt = 0.44, .tp = 0.60, .camber = 0.36, .ridge = 0.32, .edge = 0.50, .clr = 0.0120, .rt = 0.004, .v0 = 0.08, .v1 = 0.74, .uo = 0.38, .sw = 0.94, .os = 0.76 },
    .{ .p = c4(.{ -0.14, 1.00, 0.06 }, .{ -0.64, 0.90, 0.12 }, .{ -1.06, 0.34, 0.14 }, .{ -1.10, -0.38, 0.14 }), .w = 0.035, .t = 0.0088, .segs = 11, .rw = 0.46, .pt = 0.46, .tp = 0.68, .camber = 0.36, .ridge = 0.32, .edge = 0.52, .clr = 0.0115, .rt = 0.004, .v0 = 0.06, .v1 = 0.88, .uo = 0.62, .sw = 0.96, .os = 0.78 },
    .{ .p = c4(.{ -0.16, 1.00, -0.06 }, .{ -0.78, 0.84, -0.22 }, .{ -0.98, 0.44, -0.58 }, .{ -0.60, 0.32, -1.04 }), .w = 0.035, .t = 0.0088, .segs = 10, .rw = 0.48, .pt = 0.46, .tp = 0.62, .camber = 0.36, .ridge = 0.32, .edge = 0.50, .clr = 0.0118, .rt = 0.004, .v0 = 0.08, .v1 = 0.80, .uo = 0.85, .sw = 0.92, .os = 0.76 },
    .{ .two_span = true, .p = c5(.{ 0.16, 0.98, 0.02 }, .{ 0.92, 0.68, 0.34 }, .{ 1.08, -0.18, 0.40 }, .{ 0.98, -0.88, 0.46 }, .{ 0.68, -1.24, 0.54 }), .w = 0.0240, .t = 0.0092, .segs = 14, .rw = 0.46, .pt = 0.44, .tp = 0.72, .ridge = 0.32, .edge = 0.66, .tw0 = 0.04, .tw1 = 0.32, .clr = 0.0095, .rt = 0.004, .uo = 0.11, .sw = 0.98 },
    .{ .two_span = true, .p = c5(.{ 0.26, 0.96, -0.10 }, .{ 1.02, 0.60, 0.10 }, .{ 1.14, -0.20, 0.08 }, .{ 1.10, -0.76, 0.12 }, .{ 1.22, -1.04, 0.18 }), .w = 0.0250, .t = 0.0094, .segs = 13, .rw = 0.48, .pt = 0.44, .tp = 0.70, .camber = 0.40, .tw1 = -0.18, .clr = 0.0110, .rt = 0.004, .v0 = 0.09, .uo = 0.44 },
    .{ .p = c4(.{ 0.40, 0.90, -0.22 }, .{ 1.10, 0.38, -0.14 }, .{ 1.14, -0.38, -0.18 }, .{ 0.92, -0.92, -0.12 }), .w = 0.0245, .t = 0.0090, .segs = 11, .rw = 0.50, .pt = 0.44, .tp = 0.68, .camber = 0.36, .edge = 0.58, .clr = 0.0105, .rt = 0.004, .v0 = 0.10, .v1 = 0.94, .uo = 0.73, .sw = 0.88 },
    .{ .two_span = true, .p = c5(.{ 0.24, 0.96, 0.08 }, .{ 1.04, 0.56, 0.40 }, .{ 1.18, -0.24, 0.44 }, .{ 1.10, -0.92, 0.48 }, .{ 0.84, -1.32, 0.56 }), .w = 0.0056, .t = 0.0031, .segs = 12, .prof = .wisp4, .rw = 0.46, .pt = 0.36, .tp = 0.58, .clr = 0.0128, .rt = 0.004, .v0 = 0.10, .v1 = 0.98, .sw = 1.00, .os = 0.58 },
    .{ .two_span = true, .p = c5(.{ -0.22, 0.98, 0.02 }, .{ -0.96, 0.66, 0.34 }, .{ -1.10, -0.22, 0.40 }, .{ -0.98, -0.98, 0.48 }, .{ -0.62, -1.36, 0.56 }), .w = 0.0260, .t = 0.0096, .segs = 14, .rw = 0.46, .pt = 0.44, .tp = 0.72, .ridge = 0.32, .edge = 0.66, .tw0 = -0.04, .tw1 = -0.34, .clr = 0.0095, .rt = 0.004, .uo = 0.22, .sw = 0.98 },
    .{ .two_span = true, .p = c5(.{ -0.32, 0.96, -0.10 }, .{ -1.04, 0.58, 0.08 }, .{ -1.18, -0.24, 0.06 }, .{ -1.14, -0.82, 0.10 }, .{ -1.28, -1.14, 0.16 }), .w = 0.0265, .t = 0.0098, .segs = 13, .rw = 0.48, .pt = 0.44, .tp = 0.70, .camber = 0.40, .tw1 = 0.20, .clr = 0.0110, .rt = 0.004, .v0 = 0.09, .uo = 0.59, .sw = 0.96 },
    .{ .p = c4(.{ -0.44, 0.90, -0.22 }, .{ -1.12, 0.36, -0.14 }, .{ -1.16, -0.42, -0.18 }, .{ -0.94, -1.00, -0.12 }), .w = 0.0255, .t = 0.0092, .segs = 11, .rw = 0.50, .pt = 0.44, .tp = 0.68, .camber = 0.36, .edge = 0.58, .clr = 0.0105, .rt = 0.004, .v0 = 0.10, .v1 = 0.94, .uo = 0.84, .sw = 0.88 },
    .{ .two_span = true, .p = c5(.{ -0.30, 0.96, 0.06 }, .{ -1.08, 0.52, 0.38 }, .{ -1.24, -0.28, 0.42 }, .{ -1.16, -0.98, 0.46 }, .{ -0.90, -1.42, 0.54 }), .w = 0.0058, .t = 0.0031, .segs = 12, .prof = .wisp4, .rw = 0.46, .pt = 0.36, .tp = 0.58, .clr = 0.0128, .rt = 0.004, .v0 = 0.10, .v1 = 0.98, .sw = 1.00, .os = 0.58 },
    .{ .p = c4(.{ -0.42, 0.88, -0.04 }, .{ -1.14, 0.32, 0.16 }, .{ -1.26, -0.38, 0.12 }, .{ -1.42, -0.74, 0.08 }), .w = 0.0056, .t = 0.0029, .segs = 10, .prof = .wisp4, .rw = 0.46, .pt = 0.36, .tp = 0.56, .clr = 0.0128, .rt = 0.004, .v0 = 0.18, .v1 = 0.98, .sw = 0.96, .os = 0.56 },
    .{ .two_span = true, .p = c5(.{ -0.10, 1.00, 0.04 }, .{ -0.14, 1.32, 0.06 }, .{ -0.46, 1.38, 0.02 }, .{ -0.70, 1.24, -0.04 }, .{ -0.62, 1.12, -0.08 }), .w = 0.0072, .t = 0.0036, .segs = 11, .prof = .wisp4, .rw = 0.62, .pt = 0.26, .tp = 0.58, .hint = .{ 0.0, 0.2, 1.0 }, .rp = 0.0, .clr = 0.0, .v0 = 0.14, .sw = 1.00, .os = 0.70 },
    .{ .p = c4(.{ -0.06, 1.00, -0.02 }, .{ -0.08, 1.22, -0.04 }, .{ -0.28, 1.26, -0.08 }, .{ -0.42, 1.16, -0.12 }), .w = 0.0044, .t = 0.0024, .segs = 8, .prof = .wisp4, .rw = 0.60, .pt = 0.25, .tp = 0.54, .hint = .{ 0.0, 0.2, 1.0 }, .rp = 0.0, .clr = 0.0, .v0 = 0.16, .sw = 0.96, .os = 0.56 },
};

const ponytail_defs = [_]LockDef{
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.74, 0.44, -0.20 }, .{ 1.14, -0.14, -0.40 }, .{ 1.16, -0.96, -0.52 }, .{ 1.36, -1.66, -0.38 }), .w = 0.037, .t = 0.0160, .segs = 14, .rw = 0.42, .tp = 0.76, .camber = 0.48, .ridge = 0.36, .tw0 = 0.05, .tw1 = 0.42, .hint = .{ 0.72, 0.45, 0.52 }, .rp = 0.14, .clr = 0.0, .uo = 0.06, .sw = 1.00 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.52, 0.36, -0.64 }, .{ 0.80, -0.28, -1.00 }, .{ 0.72, -1.16, -1.02 }, .{ 0.90, -1.84, -0.78 }), .w = 0.039, .t = 0.0170, .segs = 14, .rw = 0.44, .pt = 0.36, .tp = 0.78, .camber = 0.46, .ridge = 0.34, .edge = 0.62, .tw0 = -0.12, .tw1 = 0.28, .hint = .{ 0.40, 0.45, -0.80 }, .rp = 0.12, .clr = 0.0, .v0 = 0.10, .uo = 0.31, .sw = 0.96 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.62, 0.66, -0.36 }, .{ 1.20, 0.34, -0.60 }, .{ 1.44, -0.40, -0.72 }, .{ 1.66, -0.98, -0.60 }), .w = 0.032, .t = 0.0140, .segs = 13, .rw = 0.42, .pt = 0.32, .tp = 0.72, .camber = 0.48, .ridge = 0.38, .edge = 0.66, .tw0 = 0.12, .tw1 = 0.36, .hint = .{ 0.45, 0.85, -0.25 }, .rp = 0.10, .clr = 0.0, .uo = 0.54, .sw = 1.00 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.28, 0.18, -0.64 }, .{ 0.36, -0.44, -0.94 }, .{ 0.20, -1.18, -0.86 }, .{ 0.06, -1.72, -0.64 }), .w = 0.035, .t = 0.0150, .segs = 13, .rw = 0.44, .pt = 0.38, .tp = 0.74, .camber = 0.40, .edge = 0.56, .tw1 = -0.24, .hint = .{ -0.15, 0.25, -0.95 }, .rp = 0.12, .clr = 0.009, .v0 = 0.12, .uo = 0.77, .sw = 0.82 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.70, 0.20, -0.02 }, .{ 1.02, -0.44, -0.06 }, .{ 0.92, -1.08, -0.02 }, .{ 0.80, -1.50, 0.14 }), .w = 0.030, .t = 0.0130, .segs = 13, .rw = 0.42, .tp = 0.70, .camber = 0.46, .ridge = 0.36, .tw1 = 0.30, .hint = .{ 0.78, 0.25, 0.58 }, .rp = 0.14, .clr = 0.009, .v0 = 0.10, .uo = 0.91, .sw = 0.98 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.72, 0.52, -0.10 }, .{ 1.30, 0.12, -0.22 }, .{ 1.44, -0.52, -0.24 }, .{ 1.66, -0.92, -0.10 }), .w = 0.0195, .t = 0.0086, .segs = 12, .rw = 0.40, .pt = 0.32, .tp = 0.66, .camber = 0.48, .edge = 0.68, .tw1 = 0.24, .hint = .{ 0.72, 0.58, 0.38 }, .rp = 0.08, .clr = 0.0, .v0 = 0.10, .uo = 0.18, .sw = 1.00 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.42, 0.44, -0.74 }, .{ 0.70, -0.14, -1.18 }, .{ 0.54, -0.90, -1.22 }, .{ 0.36, -1.48, -1.00 }), .w = 0.0225, .t = 0.0094, .segs = 12, .rw = 0.40, .tp = 0.68, .camber = 0.48, .edge = 0.66, .tw1 = -0.30, .hint = .{ 0.28, 0.42, -0.86 }, .rp = 0.08, .clr = 0.0, .v0 = 0.12, .uo = 0.41, .sw = 0.96 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.66, 0.28, -0.54 }, .{ 1.14, -0.30, -0.88 }, .{ 1.22, -1.08, -0.92 }, .{ 1.06, -1.74, -0.72 }), .w = 0.0215, .t = 0.0092, .segs = 13, .rw = 0.40, .pt = 0.36, .tp = 0.68, .camber = 0.46, .edge = 0.66, .tw1 = 0.34, .hint = .{ 0.65, 0.32, -0.68 }, .rp = 0.08, .clr = 0.0, .v0 = 0.12, .uo = 0.63, .sw = 0.96 },
    .{ .anchor = .from_base, .p = c4(.{ 0, 0, 0 }, .{ 0.74, 0.10, 0.06 }, .{ 1.08, -0.52, 0.08 }, .{ 1.20, -1.02, 0.18 }), .w = 0.0180, .t = 0.0080, .segs = 10, .rw = 0.42, .tp = 0.64, .camber = 0.46, .edge = 0.68, .tw1 = 0.22, .hint = .{ 0.75, 0.15, 0.64 }, .rp = 0.10, .clr = 0.009, .v0 = 0.12, .uo = 0.82, .sw = 0.98 },
    .{ .anchor = .from_base, .p = c4(.{ 0, 0, 0 }, .{ 0.44, -0.08, -0.44 }, .{ 0.66, -0.74, -0.58 }, .{ 0.52, -1.28, -0.42 }), .w = 0.0195, .t = 0.0085, .segs = 10, .rw = 0.44, .pt = 0.36, .tp = 0.66, .camber = 0.38, .edge = 0.58, .hint = .{ 0.55, -0.20, -0.80 }, .rp = 0.10, .clr = 0.009, .v0 = 0.16, .uo = 0.29, .sw = 0.80 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.46, 0.64, -0.54 }, .{ 0.92, 0.34, -0.92 }, .{ 1.06, -0.28, -1.10 }, .{ 1.18, -0.88, -1.02 }), .w = 0.0185, .t = 0.0082, .segs = 11, .rw = 0.40, .pt = 0.30, .tp = 0.66, .camber = 0.48, .edge = 0.66, .hint = .{ 0.25, 0.78, -0.58 }, .rp = 0.08, .clr = 0.0, .v0 = 0.09, .v1 = 0.95, .uo = 0.71, .sw = 0.98 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.48, 0.78, -0.40 }, .{ 1.04, 0.66, -0.62 }, .{ 1.44, 0.18, -0.74 }, .{ 1.74, 0.24, -0.68 }), .w = 0.0088, .t = 0.0040, .segs = 12, .prof = .wisp4, .rw = 0.52, .pt = 0.28, .tp = 0.56, .hint = .{ 0.32, 0.88, -0.35 }, .rp = 0.0, .clr = 0.0, .v0 = 0.10, .v1 = 0.98, .sw = 1.00, .os = 0.68 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.84, 0.30, -0.16 }, .{ 1.36, -0.24, -0.34 }, .{ 1.48, -0.90, -0.38 }, .{ 1.72, -1.28, -0.22 }), .w = 0.0072, .t = 0.0034, .segs = 11, .prof = .wisp4, .rw = 0.50, .pt = 0.30, .tp = 0.56, .hint = .{ 0.82, 0.35, 0.45 }, .rp = 0.0, .clr = 0.0, .v0 = 0.12, .v1 = 0.98, .sw = 1.00, .os = 0.62 },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0, 0, 0 }, .{ 0.44, 0.26, -0.80 }, .{ 0.80, -0.40, -1.24 }, .{ 0.82, -1.24, -1.22 }, .{ 1.06, -1.82, -0.98 }), .w = 0.0074, .t = 0.0036, .segs = 12, .prof = .wisp4, .rw = 0.48, .pt = 0.32, .tp = 0.56, .hint = .{ 0.35, 0.30, -0.88 }, .rp = 0.0, .clr = 0.0, .v0 = 0.14, .v1 = 0.98, .sw = 0.98, .os = 0.62 },
    .{ .anchor = .from_base, .p = c4(.{ 0, 0, 0 }, .{ 0.56, 0.00, 0.08 }, .{ 0.90, -0.64, 0.14 }, .{ 0.70, -1.24, 0.30 }), .w = 0.0062, .t = 0.0030, .segs = 10, .prof = .wisp4, .rw = 0.48, .pt = 0.30, .tp = 0.56, .hint = .{ 0.70, 0.10, 0.70 }, .rp = 0.0, .clr = 0.010, .v0 = 0.16, .v1 = 0.98, .sw = 1.00, .os = 0.58 },
};

const bow_loop_defs = [_]LockDef{
    .{ .anchor = .from_base, .p = c4(.{ 0, 0, 0 }, .{ 0.26, 0.28, 0.14 }, .{ 0.40, 0.12, 0.16 }, .{ 0.10, -0.02, 0.04 }), .w = 0.0110, .t = 0.0030, .segs = 8, .prof = .ribbon4, .camber = 0.28, .edge = 0.65, .hint = .{ 0.45, 0.45, 0.75 }, .rp = 0.0, .clr = 0.0, .sw = 0.72, .os = 0.80, .reg = .cloth_pri },
    .{ .anchor = .from_base, .p = c4(.{ 0, 0, 0 }, .{ -0.18, 0.26, -0.24 }, .{ -0.24, 0.08, -0.38 }, .{ -0.04, -0.04, -0.12 }), .w = 0.0110, .t = 0.0030, .segs = 8, .prof = .ribbon4, .camber = 0.28, .edge = 0.65, .hint = .{ -0.35, 0.55, -0.75 }, .rp = 0.0, .clr = 0.0, .sw = 0.72, .os = 0.80, .reg = .cloth_pri },
};

const ribbon_tail_defs = [_]LockDef{
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0.12, -0.04, -0.24 }, .{ 0.42, -0.40, -0.60 }, .{ 0.24, -0.96, -0.78 }, .{ 0.56, -1.48, -0.72 }, .{ 0.32, -1.96, -0.52 }), .w = 0.0124, .t = 0.0021, .segs = 13, .prof = .ribbon4, .camber = 0.22, .edge = 0.72, .tw0 = 0.20, .tw1 = -0.45, .hint = .{ 0.30, 0.15, -0.94 }, .rp = 0.0, .clr = 0.011, .sw = 0.72, .os = 0.78, .reg = .cloth_pri },
    .{ .anchor = .from_base, .two_span = true, .p = c5(.{ 0.24, -0.04, 0.00 }, .{ 0.64, -0.40, -0.02 }, .{ 0.80, -0.90, 0.10 }, .{ 0.64, -1.34, 0.22 }, .{ 0.86, -1.66, 0.34 }), .w = 0.0108, .t = 0.0020, .segs = 12, .prof = .ribbon4, .camber = 0.22, .edge = 0.72, .tw0 = -0.14, .tw1 = 0.38, .hint = .{ 0.68, 0.12, 0.72 }, .rp = 0.0, .clr = 0.011, .sw = 0.72, .os = 0.76, .reg = .cloth_pri },
    .{ .anchor = .from_base, .p = c4(.{ 0.16, -0.06, -0.20 }, .{ 0.40, -0.42, -0.46 }, .{ 0.32, -0.88, -0.56 }, .{ 0.46, -1.26, -0.48 }), .w = 0.0032, .t = 0.0017, .segs = 9, .prof = .wisp4, .rw = 0.80, .pt = 0.40, .tp = 0.65, .hint = .{ 0.30, 0.15, -0.94 }, .rp = 0.0, .clr = 0.011, .sw = 0.95, .os = 0.52, .reg = .gold },
};

fn buildLayeredBangs(mesh: *QuadMesh, hf: HeadFrame, s: f32) !void {
    const yc = sh.lerp(hf.ny_eye + 0.18, hf.ny_eye + 0.10, hf.stylize);
    const ye = sh.lerp(hf.ny_brow + 0.06, hf.ny_eye + 0.24, hf.stylize);
    const yo = sh.lerp(hf.ny_eye + 0.04, hf.ny_eye + 0.02, hf.stylize);
    const pr = [3]f32{ -0.10, 0.99, 0.16 };
    const bang_defs = [_]LockDef{
        .{ .p = c4(pr, .{ -0.04, 0.94, 0.92 }, .{ 0.05, 0.52, 1.16 }, .{ 0.09, yc, 1.12 }), .w = 0.0265, .t = 0.0098, .segs = 11, .rw = 0.46, .pt = 0.42, .tp = 0.76, .camber = 0.44, .edge = 0.66, .tw1 = 0.12, .clr = 0.0095, .rt = 0.004, .v0 = 0.06, .v1 = 0.94, .uo = 0.05, .sw = 1.00 },
        .{ .p = c4(.{ -0.02, 0.99, 0.14 }, .{ 0.46, 0.88, 0.84 }, .{ 0.76, 0.44, 0.98 }, .{ 0.80, yo, 0.86 }), .w = 0.0345, .t = 0.0108, .segs = 11, .rw = 0.48, .pt = 0.44, .tp = 0.76, .ridge = 0.28, .tw1 = 0.14, .clr = 0.0095, .rt = 0.004, .v0 = 0.06, .v1 = 0.94, .uo = 0.32, .sw = 0.98 },
        .{ .p = c4(.{ -0.14, 0.99, 0.14 }, .{ -0.52, 0.86, 0.84 }, .{ -0.80, 0.40, 0.96 }, .{ -0.82, yo - 0.05, 0.84 }), .w = 0.0365, .t = 0.0110, .segs = 11, .rw = 0.50, .pt = 0.44, .tp = 0.76, .ridge = 0.28, .tw1 = -0.14, .clr = 0.0095, .rt = 0.004, .v0 = 0.06, .v1 = 0.94, .uo = 0.61, .sw = 0.98 },
        .{ .p = c4(pr, .{ -0.30, 0.92, 0.92 }, .{ -0.42, 0.56, 1.12 }, .{ -0.34, ye, 1.10 }), .w = 0.0235, .t = 0.0086, .rw = 0.46, .pt = 0.40, .camber = 0.46, .ridge = 0.34, .edge = 0.68, .tw1 = -0.10, .clr = 0.0115, .rt = 0.004, .v1 = 0.92, .uo = 0.80, .sw = 1.00 },
        .{ .p = c4(.{ -0.04, 0.99, 0.18 }, .{ 0.26, 0.92, 0.94 }, .{ 0.42, 0.56, 1.14 }, .{ 0.38, ye + 0.02, 1.10 }), .w = 0.0215, .t = 0.0082, .rw = 0.44, .pt = 0.40, .tp = 0.70, .camber = 0.48, .ridge = 0.36, .edge = 0.68, .clr = 0.0118, .rt = 0.004, .v1 = 0.92, .uo = 0.17, .sw = 1.00 },
        .{ .p = c4(.{ 0.08, 0.98, 0.08 }, .{ 0.70, 0.80, 0.64 }, .{ 0.96, 0.20, 0.68 }, .{ 0.88, -0.44, 0.60 }), .w = 0.0245, .t = 0.0092, .segs = 11, .rw = 0.48, .pt = 0.42, .tw1 = 0.16, .clr = 0.0100, .rt = 0.004, .v1 = 0.95, .uo = 0.45, .sw = 0.96 },
        .{ .p = c4(.{ -0.20, 0.98, 0.08 }, .{ -0.74, 0.78, 0.62 }, .{ -0.98, 0.16, 0.66 }, .{ -0.88, -0.52, 0.58 }), .w = 0.0255, .t = 0.0094, .segs = 11, .rw = 0.48, .pt = 0.42, .tw1 = -0.16, .clr = 0.0100, .rt = 0.004, .v1 = 0.95, .uo = 0.72, .sw = 0.96 },
        .{ .p = c4(pr, .{ -0.08, 0.90, 0.98 }, .{ -0.04, 0.48, 1.22 }, .{ 0.03, yc - 0.05, 1.15 }), .w = 0.0070, .t = 0.0036, .prof = .wisp4, .rw = 0.46, .pt = 0.36, .tp = 0.60, .clr = 0.0140, .rt = 0.004, .v0 = 0.10, .v1 = 0.98, .sw = 1.00, .os = 0.66 },
        .{ .p = c4(.{ -0.14, 0.98, 0.20 }, .{ -0.46, 0.86, 0.92 }, .{ -0.62, 0.48, 1.06 }, .{ -0.66, ye - 0.06, 0.98 }), .w = 0.0066, .t = 0.0034, .segs = 9, .prof = .wisp4, .rw = 0.45, .pt = 0.36, .tp = 0.58, .clr = 0.0140, .rt = 0.004, .v0 = 0.10, .v1 = 0.98, .sw = 1.00, .os = 0.64 },
        .{ .p = c4(.{ 0.02, 0.98, 0.20 }, .{ 0.50, 0.84, 0.90 }, .{ 0.80, 0.40, 0.92 }, .{ 0.86, yo - 0.08, 0.82 }), .w = 0.0064, .t = 0.0034, .segs = 9, .prof = .wisp4, .rw = 0.45, .pt = 0.36, .tp = 0.58, .clr = 0.0140, .rt = 0.004, .v0 = 0.10, .v1 = 0.98, .sw = 1.00, .os = 0.64 },
    };
    try emitLocks(mesh, hf, Vec3{}, Vec3{}, s, &bang_defs);
}

fn buildHairOrnament(mesh: *QuadMesh, hf: HeadFrame, knot: Vec3, s: f32) !void {
    const axis = sh.safeNorm(Vec3.init(0.66, 0.34, -0.62), Vec3.init(1, 0, 0));
    const knot_w = hf.origin.add(knot);
    try sh.addTorusRing(mesh, knot_w.sub(axis.mul(0.005 * s)), axis, 0.0245 * s, 0.0064 * s, .cloth_pri, .cloth_pri, 0);
    try sh.addTorusRing(mesh, knot_w.add(axis.mul(0.0055 * s)), axis, 0.0235 * s, 0.0060 * s, .cloth_pri, .gold, 4);
    try sh.addTorusRing(mesh, knot_w.add(axis.mul(0.0005 * s)), axis, 0.0262 * s, 0.0034 * s, .gold, .gold, 0);

    const bow_anchor = knot.add(hf.pt(0.14, 0.24, -0.14));
    try emitLocks(mesh, hf, bow_anchor, knot, s, &bow_loop_defs);
    try emitLocks(mesh, hf, knot, knot, s, &ribbon_tail_defs);
}

pub fn buildHair(mesh: *QuadMesh, sp: CharSpec) !void {
    const hf = HeadFrame.init(sp);
    const knot = hf.pt(0.68, 0.66, -0.82);
    const s = hf.scale_ref / 0.098;

    try addSculptedHairBase(mesh, hf, knot);
    try emitLocks(mesh, hf, Vec3{}, knot, s, &back_fan_defs);
    try emitLocks(mesh, hf, Vec3{}, knot, s, &nape_wisp_defs);
    try buildLayeredBangs(mesh, hf, s);
    try emitLocks(mesh, hf, Vec3{}, knot, s, &side_and_ahoge_defs);
    try emitLocks(mesh, hf, knot, knot, s, &ponytail_defs);
    try buildHairOrnament(mesh, hf, knot, s);
}
