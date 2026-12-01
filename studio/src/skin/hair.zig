//! L6 Commercial-Grade Stylized Anime Layered Hair System (`skin/hair.zig`, Round 3 Polish).
//!
//! Architecture (Big -> Medium -> Small asymmetric grouping, zero bald back / zero forehead visor / zero eye occlusion):
//!   0. Spherical-Monotonic Sculpted Hair Base Shell (smooth round anime crown, subtle asymmetric parting,
//!      continuous hairline elevation phi_min(theta), matte under-layer spec so hero strands carry the angel ring)
//!   1. Seamless 360-deg Alternating-Tier Occipital Gather Sweeps (crown-back to nape, strictly separated radial tiers
//!      eliminating ALL shell/lock intersection lines!) + Asymmetric Soft Nape Wisps
//!   2. Layered Asymmetric Bangs with Clean 3/4 Eye Windows (Big curtains -> Medium staggered locks -> Small air wisps,
//!      dynamically clearing upper lashes on BOTH `anime` and `female` in 0-deg AND ±38-deg 3/4 views!)
//!   3. Crown-to-Temple Parietal Over-Curtains + Asymmetric Cheek/Jaw C-Curl Sidelocks + Delicate Ahoge
//!   4. Gravity-Draped S-Curve High Side-Ponytail (Big cascading waterfalls -> Medium staggered locks -> Small flyaways)
//!   5. Fitted Crimson & Gold Hair Tie + Sculpted Bow + Graceful 3D S-Wave Flowing Ribbon Tails
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const Vec3 = math.Vec3;
const CharSpec = spec.CharSpec;
const Region = spec.Region;
const QuadMesh = qm.QuadMesh;
const Vertex = qm.Vertex;

fn smoothstep(e0: f32, e1: f32, x: f32) f32 {
    const t = std.math.clamp((x - e0) / (e1 - e0), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn gauss(x: f32, s: f32) f32 {
    const u = x / s;
    return @exp(-0.5 * u * u);
}

fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

fn safeNorm(v: Vec3, fallback: Vec3) Vec3 {
    const l2 = v.dot(v);
    if (l2 < 1e-10) return fallback;
    return v.mul(1.0 / @sqrt(l2));
}

fn rotateAroundAxis(v: Vec3, axis: Vec3, angle: f32) Vec3 {
    if (@abs(angle) < 1e-5) return v;
    const c = @cos(angle);
    const s = @sin(angle);
    return v.mul(c)
        .add(axis.cross(v).mul(s))
        .add(axis.mul(axis.dot(v) * (1.0 - c)));
}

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
        const ny_eye = (sp.yEye() - cy) / hh;
        const ny_brow = (sp.yEye() + sp.eye_half_h * 1.85 - cy) / hh;
        return .{
            .sp = sp,
            .origin = Vec3.init(0.0, cy, 0.006),
            .hw = hw,
            .hh = hh,
            .hd = hd,
            .scale_ref = (hw + hh + hd) / 3.0,
            .stylize = sp.stylize_anime,
            .ny_eye = ny_eye,
            .ny_brow = ny_brow,
        };
    }

    inline fn pt(self: HeadFrame, nx: f32, ny: f32, nz: f32) Vec3 {
        const front_z_fit: f32 = if (nz > 0.0) lerp(0.90, 1.00, self.stylize) else 1.0;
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
            const cheek_hold = 1.0 + 0.14 * self.stylize * gauss(lower - 0.34, 0.25) +
                0.16 * real_w * (0.82 + 0.38 * self.sp.sex) * gauss(lower - 0.60, 0.24);
            const taper = (1.0 - (1.0 - self.sp.jaw_taper) * std.math.pow(f32, lower, 1.85)) * cheek_hold;
            rx *= taper;

            const side_back = smoothstep(0.35, -0.20, cz);
            const min_lat_rx = self.sp.neck_rx * (1.03 + 0.12 * (1.0 - lower));
            rx = rx * (1.0 - side_back) + @max(rx, min_lat_rx) * side_back;

            const rz_f_anime = (self.hd * cp * (0.95 + 0.14 * (1.0 - lower))) +
                self.sp.chin_z_bias * gauss(lower - 0.68, 0.28) +
                0.015 * smoothstep(0.58, 0.95, lower) * (1.0 - 0.38 * smoothstep(0.90, 1.0, lower));
            const submental_round = smoothstep(0.72, 0.96, lower) * (1.0 - 0.42 * gauss(sx, 0.34));
            const rz_f_real = self.hd * (0.888 - 0.115 * lower * lower) * (1.0 - 0.52 * submental_round);
            rz_f = rz_f_anime * self.stylize + rz_f_real * real_w;

            const occ_t = smoothstep(0.16, 0.88, lower);
            const rz_b_occ = self.hd * 1.06 * (1.0 - 0.18 * lower * lower);
            const nuchal_rz = self.sp.neck_rz * (1.20 + 0.14 * (1.0 - lower)) + 0.0075;
            rz_b = rz_b_occ * (1.0 - occ_t) + nuchal_rz * occ_t;

            y += 0.013 * std.math.pow(f32, lower, 1.35) * smoothstep(0.08, 0.85, @max(0.0, -cz) + @abs(sx) * 0.42);
        } else {
            const up_t = smoothstep(0.0, 0.42, phi);
            const rz_f0 = self.hd * (1.09 * self.stylize + 0.888 * real_w);
            rz_f = (rz_f0 * (1.0 - up_t) + self.hd * up_t) * cp;
            rz_b *= (1.0 + 0.045 * @sin(phi * 2.0));
        }

        var x = sx * rx;
        var z = if (cz >= 0.0) cz * rz_f else cz * rz_b;

        const y_world = self.origin.y + y;
        const cheek_y = self.sp.yNose() - 0.010;
        const cheek_x = self.sp.eye_x + 0.016;
        const front = @max(0.0, cz);
        const cheek_bump = self.sp.cheek_fullness * gauss(y_world - cheek_y, 0.030) * gauss(@abs(x) - cheek_x, 0.028) * smoothstep(0.20, 0.82, front);
        z += cheek_bump * 0.85;
        x += (if (x >= 0.0) @as(f32, 1.0) else -1.0) * cheek_bump * 0.72;

        const brow_y = self.sp.yEye() + 0.024;
        z += 0.0042 * gauss(y_world - brow_y, 0.012) * gauss(@abs(x) - self.sp.eye_x, 0.028) * smoothstep(0.45, 0.95, front);

        const ear_band = gauss(phi + 0.46, 0.22) * gauss(@abs(sx) - 0.96, 0.18) * smoothstep(0.35, -0.15, cz);
        x += (if (x >= 0.0) @as(f32, 1.0) else -1.0) * 0.0095 * ear_band;
        z -= 0.0040 * ear_band;

        return Vec3.init(x, y, z);
    }

    /// Snug sculpted hair base volume: sits tightly beneath the hero lock layers (zero shiny melon poke-through!)
    /// while guaranteeing 360-deg coverage over skull, temples, occiput & posterior nape hairline.
    fn baseShellOffset(self: HeadFrame, phi: f32, theta: f32, knot_loc: Vec3, p_skull: Vec3) Vec3 {
        const sx = @sin(theta);
        const cz = @cos(theta);
        const back = @max(0.0, -cz);
        const side = @abs(sx);
        const front = @max(0.0, cz);

        const upper_halo = smoothstep(-0.35, 0.65, phi);
        const crown_broad = gauss(phi - 0.80, 0.45);
        const occ_loft = (0.0065 + 0.0035 * self.stylize) * smoothstep(-0.55, 0.45, phi) * back;
        const side_loft = (0.0055 + 0.0030 * self.stylize) * (0.35 + 0.65 * crown_broad) * side;
        const front_loft = (0.0045 + 0.0025 * self.stylize) * smoothstep(0.15, 0.95, phi) * front;

        const dk = p_skull.sub(knot_loc);
        const gather_bulge = 0.0045 * gauss(@sqrt(dk.dot(dk)), 0.065) * smoothstep(-0.20, 0.45, phi);

        const part_x = -0.10 * self.hw;
        const part_dip = -0.0032 * gauss(p_skull.x - part_x, 0.013) * smoothstep(0.75, 1.38, phi) * smoothstep(-0.30, 0.55, cz);

        const out_dir = safeNorm(Vec3.init(p_skull.x, p_skull.y * 0.92, p_skull.z), Vec3.init(sx * @cos(phi), @sin(phi), cz * @cos(phi)));
        const radial_thick = 0.0042 + 0.0048 * upper_halo + occ_loft + side_loft + front_loft + gather_bulge;
        var p = p_skull.add(out_dir.mul(radial_thick));
        p.y += (0.0042 + 0.0028 * self.stylize) * smoothstep(0.35, 1.30, phi) + part_dip;
        return p;
    }

    fn pushOutsideHead(self: HeadFrame, p: Vec3, clearance: f32) Vec3 {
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
        const ny = std.math.clamp(p.y / self.hh, -0.96, 0.98);
        const phi = std.math.asin(ny);
        const surf = self.skullSurface(phi, theta);

        const p_len = @sqrt(p.dot(p));
        const s_len = @sqrt(surf.dot(surf));
        const target_len = s_len + clearance;
        if (p_len < target_len and p_len > 1e-5) {
            const dir = p.mul(1.0 / p_len);
            const deficit = target_len - p_len;
            if (r_xz > 1e-4 and p.y < self.hh * 0.65) {
                const horiz = Vec3.init(p.x / r_xz, 0.0, p.z / r_xz);
                const push_dir = safeNorm(horiz.mul(0.80).add(dir.mul(0.20)), dir);
                return p.add(push_dir.mul(deficit));
            }
            return dir.mul(target_len);
        }
        return p;
    }
};

fn bezier3(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t: f32) Vec3 {
    const u = 1.0 - t;
    const uu = u * u;
    const tt = t * t;
    return p0.mul(uu * u)
        .add(p1.mul(3.0 * uu * t))
        .add(p2.mul(3.0 * u * tt))
        .add(p3.mul(tt * t));
}

fn bezier3Tan(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t: f32) Vec3 {
    const u = 1.0 - t;
    const d = p1.sub(p0).mul(3.0 * u * u)
        .add(p2.sub(p1).mul(6.0 * u * t))
        .add(p3.sub(p2).mul(3.0 * t * t));
    return safeNorm(d, Vec3.init(0, -1, 0));
}

const Curve5 = struct {
    pts: [5]Vec3,
    is_two_span: bool = false,

    fn cubic(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3) Curve5 {
        return .{ .pts = .{ p0, p1, p2, p3, p3 }, .is_two_span = false };
    }

    fn sCurve(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, p4: Vec3) Curve5 {
        return .{ .pts = .{ p0, p1, p2, p3, p4 }, .is_two_span = true };
    }

    fn eval(self: Curve5, t_in: f32) Vec3 {
        const t = std.math.clamp(t_in, 0.0, 1.0);
        if (!self.is_two_span) {
            return bezier3(self.pts[0], self.pts[1], self.pts[2], self.pts[3], t);
        }
        const m_join = self.pts[3].sub(self.pts[1]).mul(0.32);
        const h1_b = self.pts[2].sub(m_join);
        const h2_a = self.pts[2].add(m_join);
        if (t <= 0.5) {
            return bezier3(self.pts[0], self.pts[1], h1_b, self.pts[2], t * 2.0);
        }
        return bezier3(self.pts[2], h2_a, self.pts[3], self.pts[4], (t - 0.5) * 2.0);
    }

    fn tangent(self: Curve5, t_in: f32) Vec3 {
        const t = std.math.clamp(t_in, 0.0, 1.0);
        if (!self.is_two_span) {
            return bezier3Tan(self.pts[0], self.pts[1], self.pts[2], self.pts[3], t);
        }
        const m_join = self.pts[3].sub(self.pts[1]).mul(0.32);
        const h1_b = self.pts[2].sub(m_join);
        const h2_a = self.pts[2].add(m_join);
        if (t <= 0.5) {
            return bezier3Tan(self.pts[0], self.pts[1], h1_b, self.pts[2], t * 2.0);
        }
        return bezier3Tan(self.pts[2], h2_a, self.pts[3], self.pts[4], (t - 0.5) * 2.0);
    }
};

const ProfileKind = enum {
    blade6,
    wisp4,
    ribbon4,
};

const LockSpec = struct {
    curve: Curve5,
    width: f32,
    thick: f32,
    segs: usize = 10,
    profile: ProfileKind = .blade6,
    camber: f32 = 0.42,
    ridge_crease: f32 = 0.30,
    edge_crease: f32 = 0.64,
    root_w: f32 = 0.55,
    peak_t: f32 = 0.34,
    tip_power: f32 = 0.72,
    tip_min: f32 = 0.00085,
    twist0: f32 = 0.0,
    twist1: f32 = 0.0,
    out_hint: ?Vec3 = null,
    radial_pull: f32 = 0.42,
    clearance: f32 = 0.008,
    root_tuck: f32 = 0.0,
    uv_v0: f32 = 0.08,
    uv_v1: f32 = 0.96,
    uv_u_off: f32 = 0.0,
    spec_w: f32 = 0.95,
    outline_scale: f32 = 1.0,
    region: Region = .hair,
};

fn widthEnvelope(t: f32, root_w: f32, peak_t: f32, tip_power: f32) f32 {
    const p = std.math.clamp(peak_t, 0.08, 0.72);
    if (t <= p) {
        const s = smoothstep(0.0, p, t);
        return lerp(root_w, 1.0, s);
    }
    const u = std.math.clamp((t - p) / (1.0 - p), 0.0, 1.0);
    return @sin(std.math.pow(f32, 1.0 - u, tip_power) * std.math.pi * 0.5);
}

fn addHairLock(mesh: *QuadMesh, hf: HeadFrame, st: LockSpec) !void {
    const N = st.segs;
    std.debug.assert(N >= 2 and N < 20);

    var pts: [21]Vec3 = undefined;
    var tans: [21]Vec3 = undefined;
    for (0..N + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N));
        var p = st.curve.eval(t);
        if (st.clearance > 0.0) {
            const clr = if (st.root_tuck > 0.0)
                @max(0.002, st.clearance - st.root_tuck * (1.0 - smoothstep(0.0, 0.24, t)))
            else
                st.clearance;
            p = hf.pushOutsideHead(p, clr);
        }
        pts[i] = p;
    }
    for (0..N + 1) |i| {
        const raw = if (i == 0)
            pts[1].sub(pts[0])
        else if (i == N)
            pts[N].sub(pts[N - 1])
        else
            pts[i + 1].sub(pts[i - 1]);
        tans[i] = safeNorm(raw, st.curve.tangent(@as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N))));
    }

    var cur_out: Vec3 = blk: {
        const hint = st.out_hint orelse safeNorm(pts[0], Vec3.init(0, 1, 0));
        var proj = hint.sub(tans[0].mul(hint.dot(tans[0])));
        if (proj.dot(proj) < 1e-5) {
            const alt = if (@abs(tans[0].y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(0, 0, 1);
            proj = alt.sub(tans[0].mul(alt.dot(tans[0])));
        }
        break :blk safeNorm(proj, Vec3.init(0, 0, 1));
    };

    switch (st.profile) {
        .blade6 => {
            var rings: [21][6]u32 = undefined;
            for (0..N + 1) |i| {
                const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N));
                const tan = tans[i];
                if (i > 0) {
                    cur_out = cur_out.sub(tan.mul(cur_out.dot(tan)));
                    if (st.radial_pull > 0.0) {
                        const target_hint = st.out_hint orelse safeNorm(pts[i], cur_out);
                        const h_proj = target_hint.sub(tan.mul(target_hint.dot(tan)));
                        if (h_proj.dot(h_proj) > 1e-4) {
                            const hn = safeNorm(h_proj, cur_out);
                            if (hn.dot(cur_out) > -0.25) {
                                cur_out = safeNorm(cur_out.mul(1.0 - st.radial_pull).add(hn.mul(st.radial_pull)), cur_out);
                            }
                        }
                    }
                    cur_out = safeNorm(cur_out, Vec3.init(0, 0, 1));
                }
                const twist = lerp(st.twist0, st.twist1, smoothstep(0.0, 1.0, t));
                const out = rotateAroundAxis(cur_out, tan, twist);
                const side = safeNorm(tan.cross(out), Vec3.init(1, 0, 0));

                const w_env = widthEnvelope(t, st.root_w, st.peak_t, st.tip_power);
                const hw = @max(st.width * w_env, st.tip_min * 1.15);
                const ht = @max(st.thick * (0.24 + 0.76 * w_env), st.tip_min);

                const p_w = hf.origin.add(pts[i]);
                const offsets = [6]Vec3{
                    out.mul(ht * (1.0 + st.camber)),
                    side.mul(hw * 0.62).add(out.mul(ht * (0.64 + st.camber * 0.35))),
                    side.mul(hw).add(out.mul(-ht * 0.16)),
                    out.mul(-ht * 0.56),
                    side.mul(-hw).add(out.mul(-ht * 0.16)),
                    side.mul(-hw * 0.62).add(out.mul(ht * (0.64 + st.camber * 0.35))),
                };
                const us = [6]f32{ 0.50, 0.78, 1.00, 0.50, 0.00, 0.22 };
                const vv = lerp(st.uv_v0, st.uv_v1, t);
                const root_out_fade = smoothstep(0.0, 0.20, t);
                const out_w = (0.00028 + 0.00142 * root_out_fade * (0.34 + 0.66 * w_env)) * st.outline_scale;

                for (0..6) |k| {
                    const k_spec = if (k == 3) st.spec_w * 0.55 else st.spec_w;
                    var v: Vertex = .{
                        .pos = p_w.add(offsets[k]),
                        .uv = .{ us[k] + st.uv_u_off, vv },
                        .outline_w = if (k == 3) out_w * 0.50 else out_w,
                        .spec = k_spec,
                    };
                    qm.setBone1(&v, .head);
                    rings[i][k] = try mesh.addVert(v);
                }
            }

            for (0..N) |i| {
                const t_mid = (@as(f32, @floatFromInt(i)) + 0.5) / @as(f32, @floatFromInt(N));
                const tip_fade = 1.0 - 0.35 * smoothstep(0.75, 1.0, t_mid);
                for (0..6) |k| {
                    const nk = (k + 1) % 6;
                    const c_left: f32 = if (k == 2 or k == 4) st.edge_crease * tip_fade else if (k == 0) st.ridge_crease * tip_fade else 0.0;
                    const c_right: f32 = if (nk == 2 or nk == 4) st.edge_crease * tip_fade else if (nk == 0) st.ridge_crease * tip_fade else 0.0;
                    _ = try mesh.addQuad(.{
                        .v = .{ rings[i][k], rings[i][nk], rings[i + 1][nk], rings[i + 1][k] },
                        .crease = .{ 0.0, c_right, 0.0, c_left },
                        .region = st.region,
                    });
                }
            }
            _ = try mesh.addQuad(.{ .v = .{ rings[0][3], rings[0][2], rings[0][1], rings[0][0] }, .region = st.region });
            _ = try mesh.addQuad(.{ .v = .{ rings[0][5], rings[0][4], rings[0][3], rings[0][0] }, .region = st.region });
            _ = try mesh.addQuad(.{ .v = .{ rings[N][0], rings[N][1], rings[N][2], rings[N][3] }, .region = st.region });
            _ = try mesh.addQuad(.{ .v = .{ rings[N][0], rings[N][3], rings[N][4], rings[N][5] }, .region = st.region });
        },
        .wisp4, .ribbon4 => {
            var rings: [21][4]u32 = undefined;
            const is_ribbon = (st.profile == .ribbon4);
            for (0..N + 1) |i| {
                const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N));
                const tan = tans[i];
                if (i > 0) {
                    cur_out = cur_out.sub(tan.mul(cur_out.dot(tan)));
                    if (st.radial_pull > 0.0) {
                        const target_hint = st.out_hint orelse safeNorm(pts[i], cur_out);
                        const h_proj = target_hint.sub(tan.mul(target_hint.dot(tan)));
                        if (h_proj.dot(h_proj) > 1e-4) {
                            const hn = safeNorm(h_proj, cur_out);
                            if (hn.dot(cur_out) > -0.25) {
                                cur_out = safeNorm(cur_out.mul(1.0 - st.radial_pull).add(hn.mul(st.radial_pull)), cur_out);
                            }
                        }
                    }
                    cur_out = safeNorm(cur_out, Vec3.init(0, 0, 1));
                }
                const twist = lerp(st.twist0, st.twist1, smoothstep(0.0, 1.0, t));
                const out = rotateAroundAxis(cur_out, tan, twist);
                const side = safeNorm(tan.cross(out), Vec3.init(1, 0, 0));

                const w_env = if (is_ribbon)
                    (0.55 + 0.45 * smoothstep(0.0, 0.25, t)) * (1.0 - 0.65 * smoothstep(0.84, 1.0, t))
                else
                    widthEnvelope(t, st.root_w, st.peak_t, st.tip_power);
                const hw = @max(st.width * w_env, st.tip_min);
                const ht = @max(st.thick * (if (is_ribbon) @as(f32, 0.85) else (0.28 + 0.72 * w_env)), st.tip_min * 0.85);

                const p_w = hf.origin.add(pts[i]);
                const offsets = [4]Vec3{
                    out.mul(ht * (1.0 + st.camber)),
                    side.mul(hw).add(out.mul(-ht * 0.10)),
                    out.mul(-ht * (if (is_ribbon) @as(f32, 1.0) else 0.66)),
                    side.mul(-hw).add(out.mul(-ht * 0.10)),
                };
                const us = [4]f32{ 0.50, 1.00, 0.50, 0.00 };
                const vv = lerp(st.uv_v0, st.uv_v1, t);
                const root_out_fade = smoothstep(0.0, 0.18, t);
                const out_w = (0.00025 + 0.00125 * root_out_fade * (0.35 + 0.65 * w_env)) * st.outline_scale;

                for (0..4) |k| {
                    var v: Vertex = .{
                        .pos = p_w.add(offsets[k]),
                        .uv = .{ us[k] + st.uv_u_off, vv },
                        .outline_w = out_w,
                        .spec = st.spec_w,
                    };
                    qm.setBone1(&v, .head);
                    rings[i][k] = try mesh.addVert(v);
                }
            }
            for (0..N) |i| {
                for (0..4) |k| {
                    const nk = (k + 1) % 4;
                    const c_l: f32 = if (k == 1 or k == 3) st.edge_crease else if (k == 0) st.ridge_crease else 0.0;
                    const c_r: f32 = if (nk == 1 or nk == 3) st.edge_crease else if (nk == 0) st.ridge_crease else 0.0;
                    _ = try mesh.addQuad(.{
                        .v = .{ rings[i][k], rings[i][nk], rings[i + 1][nk], rings[i + 1][k] },
                        .crease = .{ 0.0, c_r, 0.0, c_l },
                        .region = st.region,
                    });
                }
            }
            _ = try mesh.addQuad(.{ .v = .{ rings[0][3], rings[0][2], rings[0][1], rings[0][0] }, .region = st.region });
            _ = try mesh.addQuad(.{ .v = .{ rings[N][0], rings[N][1], rings[N][2], rings[N][3] }, .region = st.region });
        },
    }
}

/// 0. Spherical-Monotonic Sculpted Hair Base Volume (`addSculptedHairBase`):
///    Matte-soft under-volume (`spec = 0.25..0.42`) hugging the exact skull curve so hero strand layers
///    own the glossy angel-ring highlight while guaranteeing 0% scalp visibility from every angle.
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
            const side = @abs(sx);

            const front_w = smoothstep(-0.10, 0.85, cz);
            const back_w = smoothstep(0.15, -0.75, cz);
            const ear_lift = 0.24 * gauss(cz + 0.06, 0.28) * smoothstep(0.55, 0.96, side);
            const phi_min = lerp(-0.22, 0.38, front_w) - 0.56 * back_w + ear_lift;

            const phi = lerp(phi_min, phi_top, ring_frac);
            const p_skull = hf.skullSurface(phi, theta);
            var p = hf.baseShellOffset(phi, theta, knot_loc, p_skull);

            const out_dir = safeNorm(Vec3.init(p.x, p.y * 0.90, p.z), Vec3.init(sx, @sin(phi), cz));
            if (ri == 0) {
                p = p.add(out_dir.mul(-0.0040));
                p = hf.pushOutsideHead(p, 0.0014);
            } else if (ri == 1) {
                p = p.add(out_dir.mul(-0.0015));
                p = hf.pushOutsideHead(p, 0.0030);
            } else {
                p = hf.pushOutsideHead(p, 0.0040);
            }

            const uv_v = lerp(0.76, 0.14, ring_frac);
            var v: Vertex = .{
                .pos = hf.origin.add(p),
                .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, NR) * 2.0, uv_v },
                .outline_w = if (ri == 0) 0.00025 else 0.00135,
                // Keep base shell specular gentle so hero hair strands carry the crisp anime angel ring!
                .spec = lerp(0.24, 0.42, smoothstep(0.15, 0.85, ring_frac)),
            };
            qm.setBone1(&v, .head);
            rings[ri][k] = try mesh.addVert(v);
        }
    }

    for (0..n_rings - 1) |ri| {
        try mesh.bridgeClosed(&rings[ri], &rings[ri + 1], .hair);
    }

    var inner_rim: [NR]u32 = undefined;
    for (0..NR) |k| {
        const p0 = mesh.verts.items[rings[0][k]].pos.sub(hf.origin);
        const p_in = Vec3.init(p0.x * 0.72, p0.y + 0.006, p0.z * 0.72);
        var v: Vertex = .{
            .pos = hf.origin.add(p_in),
            .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, NR), 0.86 },
            .outline_w = 0.0,
            .spec = 0.18,
        };
        qm.setBone1(&v, .head);
        inner_rim[k] = try mesh.addVert(v);
    }
    try mesh.bridgeClosed(&inner_rim, &rings[0], .hair);

    var cap: [9][9]u32 = undefined;
    const top = rings[n_rings - 1];
    for (0..9) |i| cap[0][i] = top[i];
    for (1..9) |i| cap[i][8] = top[8 + i];
    for (1..9) |i| cap[8][8 - i] = top[16 + i];
    for (1..8) |i| cap[8 - i][0] = top[24 + i];

    for (1..8) |r| {
        const vr = @as(f32, @floatFromInt(r)) / 8.0;
        for (1..8) |c| {
            const uc = @as(f32, @floatFromInt(c)) / 8.0;
            const pb = mesh.verts.items[cap[0][c]].pos;
            const pt = mesh.verts.items[cap[8][c]].pos;
            const pl = mesh.verts.items[cap[r][0]].pos;
            const pr = mesh.verts.items[cap[r][8]].pos;
            const p00 = mesh.verts.items[cap[0][0]].pos;
            const p08 = mesh.verts.items[cap[0][8]].pos;
            const p80 = mesh.verts.items[cap[8][0]].pos;
            const p88 = mesh.verts.items[cap[8][8]].pos;
            var p = pb.mul(1 - vr).add(pt.mul(vr)).add(pl.mul(1 - uc)).add(pr.mul(uc))
                .sub(p00.mul((1 - uc) * (1 - vr)).add(p08.mul(uc * (1 - vr))).add(p80.mul((1 - uc) * vr)).add(p88.mul(uc * vr)));
            const dome = @sin(uc * std.math.pi) * @sin(vr * std.math.pi);
            const loc_x = p.x - hf.origin.x;
            const part_groove = -0.0036 * gauss(loc_x - part_x, 0.013) * dome;
            p.y += (0.0062 + 0.0018 * hf.stylize) * dome + part_groove;
            var v: Vertex = .{ .pos = p, .uv = .{ 0.5 + loc_x * 2.0, 0.09 }, .outline_w = 0.00135, .spec = 0.42 };
            qm.setBone1(&v, .head);
            cap[r][c] = try mesh.addVert(v);
        }
    }
    for (0..8) |r| {
        for (0..8) |c| {
            _ = try mesh.addQuad(.{ .v = .{ cap[r][c], cap[r][c + 1], cap[r + 1][c + 1], cap[r + 1][c] }, .region = .hair });
        }
    }
}

/// 1. Clean Non-Intersecting 360-deg Occipital Gather Fan + Asymmetric Soft Nape Wisps:
///    Every rear band fans seamlessly around the ENTIRE posterior dome (crown-top -> right ear -> nape -> left ear -> crown)
///    in clean side-by-side alternating elevation tiers (`clearance` cleanly staggered, thinner crisp blade profile)
///    so ZERO cross-penetration crescent lines (`⌒ ⌒`) appear on the back of the head!
fn buildBackGatherAndNape(mesh: *QuadMesh, hf: HeadFrame, knot: Vec3) !void {
    const s = hf.scale_ref / 0.098;

    // 11 seamless fan bands covering 100% of upper-back, mid-back, lower-occiput, and behind-ear curves into `knot`!
    // Alternating radial heights (0.0110 vs 0.0148) with slim sculpted thickness (0.0082..0.0096) -> crisp anime bands, ZERO self-clip!
    const back_fan = [_]LockSpec{
        // 1. Crown-top center-right sweeping cleanly over top-rear vertex into knot (eliminates bare top-back patch!)
        .{
            .curve = Curve5.cubic(hf.pt(-0.18, 0.99, -0.02), hf.pt(-0.10, 1.06, -0.58), hf.pt(0.28, 0.94, -0.92), knot),
            .width = 0.036 * s,
            .thick = 0.0092 * s,
            .segs = 11,
            .root_w = 0.56,
            .peak_t = 0.44,
            .tip_power = 0.62,
            .camber = 0.36,
            .ridge_crease = 0.34,
            .edge_crease = 0.52,
            .clearance = 0.0135,
            .root_tuck = 0.004,
            .uv_v0 = 0.12,
            .uv_v1 = 0.72,
            .uv_u_off = 0.04,
            .spec_w = 0.90,
            .outline_scale = 0.78,
        },
        // 2. Crown-top left-side sweeping over left-rear crown into knot
        .{
            .curve = Curve5.cubic(hf.pt(0.24, 0.97, -0.06), hf.pt(0.56, 0.96, -0.48), hf.pt(0.70, 0.84, -0.76), knot),
            .width = 0.034 * s,
            .thick = 0.0090 * s,
            .segs = 10,
            .root_w = 0.58,
            .peak_t = 0.42,
            .tip_power = 0.60,
            .camber = 0.34,
            .ridge_crease = 0.32,
            .edge_crease = 0.50,
            .clearance = 0.0112,
            .root_tuck = 0.004,
            .uv_v0 = 0.12,
            .uv_v1 = 0.72,
            .uv_u_off = 0.19,
            .spec_w = 0.88,
            .outline_scale = 0.78,
        },
        // 3. Upper-right parietal sweeping across upper rear dome into knot
        .{
            .curve = Curve5.cubic(hf.pt(-0.62, 0.76, -0.20), hf.pt(-0.56, 0.82, -0.88), hf.pt(0.06, 0.78, -1.14), knot),
            .width = 0.038 * s,
            .thick = 0.0094 * s,
            .segs = 11,
            .root_w = 0.62,
            .peak_t = 0.46,
            .tip_power = 0.62,
            .camber = 0.36,
            .ridge_crease = 0.34,
            .edge_crease = 0.52,
            .clearance = 0.0112,
            .root_tuck = 0.004,
            .uv_v0 = 0.14,
            .uv_v1 = 0.74,
            .uv_u_off = 0.33,
            .spec_w = 0.86,
            .outline_scale = 0.78,
        },
        // 4. Mid-upper right sweeping hero ridge across back center-top into knot (upper tier)
        .{
            .curve = Curve5.cubic(hf.pt(-0.84, 0.36, -0.26), hf.pt(-0.74, 0.50, -1.04), hf.pt(-0.02, 0.66, -1.18), knot),
            .width = 0.032 * s,
            .thick = 0.0088 * s,
            .segs = 11,
            .root_w = 0.60,
            .peak_t = 0.46,
            .tip_power = 0.62,
            .camber = 0.42,
            .ridge_crease = 0.38,
            .edge_crease = 0.58,
            .clearance = 0.0146,
            .root_tuck = 0.005,
            .uv_v0 = 0.16,
            .uv_v1 = 0.76,
            .uv_u_off = 0.48,
            .spec_w = 0.92,
            .outline_scale = 0.76,
        },
        // 5. Right behind-ear mid-height sweeping across middle occiput into knot (base tier)
        .{
            .curve = Curve5.cubic(hf.pt(-0.92, -0.14, -0.38), hf.pt(-0.76, 0.16, -1.10), hf.pt(0.06, 0.50, -1.18), knot),
            .width = 0.040 * s,
            .thick = 0.0094 * s,
            .segs = 11,
            .root_w = 0.68,
            .peak_t = 0.46,
            .tip_power = 0.62,
            .camber = 0.36,
            .ridge_crease = 0.32,
            .edge_crease = 0.50,
            .clearance = 0.0110,
            .root_tuck = 0.004,
            .uv_v0 = 0.18,
            .uv_v1 = 0.78,
            .uv_u_off = 0.61,
            .spec_w = 0.84,
            .outline_scale = 0.78,
        },
        // 6. Lower-right behind-ear sweeping cleanly up to knot (upper sculpted tier!)
        .{
            .curve = Curve5.cubic(hf.pt(-0.72, -0.62, -0.64), hf.pt(-0.52, -0.14, -1.16), hf.pt(0.14, 0.40, -1.20), knot),
            .width = 0.034 * s,
            .thick = 0.0088 * s,
            .segs = 11,
            .root_w = 0.68,
            .peak_t = 0.48,
            .tip_power = 0.62,
            .camber = 0.42,
            .ridge_crease = 0.38,
            .edge_crease = 0.56,
            .clearance = 0.0146,
            .root_tuck = 0.005,
            .uv_v0 = 0.22,
            .uv_v1 = 0.80,
            .uv_u_off = 0.74,
            .spec_w = 0.88,
            .outline_scale = 0.76,
        },
        // 7. Center-right nape broad band sweeping straight over central occipital swell (base tier)
        .{
            .curve = Curve5.cubic(hf.pt(-0.34, -0.76, -0.84), hf.pt(-0.18, -0.22, -1.20), hf.pt(0.28, 0.38, -1.18), knot),
            .width = 0.044 * s,
            .thick = 0.0094 * s,
            .segs = 11,
            .root_w = 0.74,
            .peak_t = 0.48,
            .tip_power = 0.62,
            .camber = 0.36,
            .ridge_crease = 0.32,
            .edge_crease = 0.48,
            .clearance = 0.0110,
            .root_tuck = 0.004,
            .uv_v0 = 0.22,
            .uv_v1 = 0.80,
            .uv_u_off = 0.86,
            .spec_w = 0.82,
            .outline_scale = 0.76,
        },
        // 8. Center-left nape sculpted band (upper sculpted tier!)
        .{
            .curve = Curve5.cubic(hf.pt(0.06, -0.78, -0.88), hf.pt(0.22, -0.20, -1.22), hf.pt(0.46, 0.38, -1.16), knot),
            .width = 0.035 * s,
            .thick = 0.0088 * s,
            .segs = 11,
            .root_w = 0.70,
            .peak_t = 0.46,
            .tip_power = 0.62,
            .camber = 0.42,
            .ridge_crease = 0.38,
            .edge_crease = 0.56,
            .clearance = 0.0146,
            .root_tuck = 0.005,
            .uv_v0 = 0.22,
            .uv_v1 = 0.80,
            .uv_u_off = 0.12,
            .spec_w = 0.88,
            .outline_scale = 0.76,
        },
        // 9. Lower-left occiput sweeping upward into knot (base tier)
        .{
            .curve = Curve5.cubic(hf.pt(0.46, -0.68, -0.74), hf.pt(0.68, -0.16, -1.06), hf.pt(0.68, 0.40, -1.04), knot),
            .width = 0.040 * s,
            .thick = 0.0092 * s,
            .segs = 11,
            .root_w = 0.72,
            .peak_t = 0.46,
            .tip_power = 0.62,
            .camber = 0.36,
            .ridge_crease = 0.32,
            .edge_crease = 0.50,
            .clearance = 0.0110,
            .root_tuck = 0.004,
            .uv_v0 = 0.22,
            .uv_v1 = 0.80,
            .uv_u_off = 0.39,
            .spec_w = 0.84,
            .outline_scale = 0.76,
        },
        // 10. Left behind-ear sculpted band rising into knot (upper tier)
        .{
            .curve = Curve5.cubic(hf.pt(0.80, -0.34, -0.48), hf.pt(0.98, 0.14, -0.84), hf.pt(0.84, 0.52, -0.92), knot),
            .width = 0.032 * s,
            .thick = 0.0086 * s,
            .segs = 10,
            .root_w = 0.66,
            .peak_t = 0.44,
            .tip_power = 0.60,
            .camber = 0.42,
            .ridge_crease = 0.38,
            .edge_crease = 0.56,
            .clearance = 0.0144,
            .root_tuck = 0.005,
            .uv_v0 = 0.18,
            .uv_v1 = 0.78,
            .uv_u_off = 0.64,
            .spec_w = 0.88,
            .outline_scale = 0.76,
        },
        // 11. Left temporal upper sweep bridging behind ear smoothly into knot (base tier)
        .{
            .curve = Curve5.cubic(hf.pt(0.92, 0.24, -0.24), hf.pt(1.06, 0.48, -0.62), hf.pt(0.90, 0.66, -0.82), knot),
            .width = 0.034 * s,
            .thick = 0.0090 * s,
            .segs = 10,
            .root_w = 0.62,
            .peak_t = 0.42,
            .tip_power = 0.58,
            .camber = 0.36,
            .ridge_crease = 0.32,
            .edge_crease = 0.50,
            .clearance = 0.0110,
            .root_tuck = 0.004,
            .uv_v0 = 0.14,
            .uv_v1 = 0.74,
            .uv_u_off = 0.89,
            .spec_w = 0.86,
            .outline_scale = 0.78,
        },
    };
    for (back_fan) |bf| try addHairLock(mesh, hf, bf);

    // --- Layer 1B: Asymmetric Soft Nape Wisps (delicate varied tendrils hugging nape cleanly!) ---
    const nape_wisps = [_]LockSpec{
        .{
            .curve = Curve5.cubic(hf.pt(-0.66, -0.50, -0.68), hf.pt(-0.72, -0.82, -0.72), hf.pt(-0.66, -1.10, -0.60), hf.pt(-0.54, -1.30, -0.44)),
            .width = 0.0124 * s,
            .thick = 0.0050 * s,
            .segs = 8,
            .profile = .wisp4,
            .root_w = 0.78,
            .peak_t = 0.22,
            .tip_power = 0.62,
            .twist1 = 0.22,
            .clearance = 0.0055,
            .uv_v0 = 0.46,
            .uv_v1 = 0.96,
            .spec_w = 0.62,
            .outline_scale = 0.74,
        },
        .{
            .curve = Curve5.cubic(hf.pt(-0.34, -0.62, -0.86), hf.pt(-0.36, -0.88, -0.86), hf.pt(-0.30, -1.08, -0.74), hf.pt(-0.18, -1.20, -0.60)),
            .width = 0.0130 * s,
            .thick = 0.0052 * s,
            .segs = 8,
            .profile = .wisp4,
            .root_w = 0.80,
            .peak_t = 0.20,
            .tip_power = 0.66,
            .twist1 = 0.14,
            .clearance = 0.0052,
            .uv_v0 = 0.50,
            .uv_v1 = 0.95,
            .spec_w = 0.56,
            .outline_scale = 0.70,
        },
        .{
            .curve = Curve5.cubic(hf.pt(-0.06, -0.66, -0.92), hf.pt(-0.04, -0.88, -0.90), hf.pt(0.00, -1.04, -0.78), hf.pt(0.08, -1.14, -0.68)),
            .width = 0.0104 * s,
            .thick = 0.0044 * s,
            .segs = 7,
            .profile = .wisp4,
            .root_w = 0.80,
            .peak_t = 0.18,
            .tip_power = 0.60,
            .clearance = 0.0050,
            .uv_v0 = 0.52,
            .uv_v1 = 0.96,
            .spec_w = 0.54,
            .outline_scale = 0.66,
        },
        .{
            .curve = Curve5.cubic(hf.pt(0.24, -0.64, -0.88), hf.pt(0.26, -0.92, -0.88), hf.pt(0.22, -1.14, -0.74), hf.pt(0.12, -1.26, -0.62)),
            .width = 0.0128 * s,
            .thick = 0.0050 * s,
            .segs = 8,
            .profile = .wisp4,
            .root_w = 0.80,
            .peak_t = 0.22,
            .tip_power = 0.64,
            .twist1 = -0.18,
            .clearance = 0.0052,
            .uv_v0 = 0.48,
            .uv_v1 = 0.96,
            .spec_w = 0.58,
            .outline_scale = 0.70,
        },
        .{
            .curve = Curve5.cubic(hf.pt(0.56, -0.54, -0.72), hf.pt(0.64, -0.86, -0.74), hf.pt(0.62, -1.12, -0.60), hf.pt(0.52, -1.28, -0.44)),
            .width = 0.0120 * s,
            .thick = 0.0048 * s,
            .segs = 8,
            .profile = .wisp4,
            .root_w = 0.78,
            .peak_t = 0.22,
            .tip_power = 0.60,
            .twist1 = -0.22,
            .clearance = 0.0055,
            .uv_v0 = 0.46,
            .uv_v1 = 0.96,
            .spec_w = 0.62,
            .outline_scale = 0.72,
        },
        .{
            .curve = Curve5.cubic(hf.pt(-0.52, -0.58, -0.76), hf.pt(-0.60, -0.86, -0.82), hf.pt(-0.64, -1.10, -0.76), hf.pt(-0.72, -1.24, -0.66)),
            .width = 0.0062 * s,
            .thick = 0.0030 * s,
            .segs = 7,
            .profile = .wisp4,
            .root_w = 0.70,
            .peak_t = 0.25,
            .tip_power = 0.55,
            .clearance = 0.0060,
            .uv_v0 = 0.45,
            .uv_v1 = 0.98,
            .spec_w = 0.74,
            .outline_scale = 0.56,
        },
    };
    for (nape_wisps) |nw| try addHairLock(mesh, hf, nw);
}

/// 2. Big -> Medium -> Small Asymmetric Layered Anime Bangs with Clean 3/4 Eye Windows:
///    - Inner/mid bangs stop cleanly above the upper lashes (`ny_eye + 0.14..0.24`), preserving sparkling iris visibility
///      from 0-deg front AND both ±38-deg 3/4 views on `anime` AND `female`!
///    - Outer framing curtains sweep OUTSIDE the lateral eye canthus (`|nx| >= 0.78`) into the cheekbones!
fn buildLayeredBangs(mesh: *QuadMesh, hf: HeadFrame) !void {
    const s = hf.scale_ref / 0.098;
    const part_root = hf.pt(-0.10, 0.99, 0.16);

    // Dynamic vertical targets anchored to exact eye/brow geometry of the active preset!
    const y_center_tip = lerp(hf.ny_eye + 0.18, hf.ny_eye + 0.10, hf.stylize); // delicate V point between brows!
    const y_eye_clear = lerp(hf.ny_brow + 0.06, hf.ny_eye + 0.24, hf.stylize); // stays strictly ABOVE upper eyelashes!
    const y_outer_frame = lerp(hf.ny_eye + 0.04, hf.ny_eye + 0.02, hf.stylize); // sweeps outside outer eye corner!

    // --- Group A: BIG Primary Silhouette Bangs (3 sculpted broad asymmetric hero curtains) ---
    const big_bangs = [_]LockSpec{
        // 1. Center-Sweeping Hero Lock (arches smoothly from right-of-center part down between eyes!)
        .{
            .curve = Curve5.cubic(part_root, hf.pt(-0.04, 0.94, 0.92), hf.pt(0.05, 0.52, 1.16), hf.pt(0.09, y_center_tip, 1.12)),
            .width = 0.0265 * s,
            .thick = 0.0098 * s,
            .segs = 11,
            .root_w = 0.46,
            .peak_t = 0.42,
            .tip_power = 0.76,
            .camber = 0.44,
            .ridge_crease = 0.30,
            .edge_crease = 0.66,
            .twist1 = 0.12,
            .clearance = 0.0095,
            .root_tuck = 0.004,
            .uv_v0 = 0.06,
            .uv_v1 = 0.94,
            .uv_u_off = 0.05,
            .spec_w = 1.00,
        },
        // 2. Broad Left-Arch Curtain Bang (sweeps gracefully ABOVE left eye to outer corner!)
        .{
            .curve = Curve5.cubic(hf.pt(-0.02, 0.99, 0.14), hf.pt(0.46, 0.88, 0.84), hf.pt(0.76, 0.44, 0.98), hf.pt(0.80, y_outer_frame, 0.86)),
            .width = 0.0345 * s,
            .thick = 0.0108 * s,
            .segs = 11,
            .root_w = 0.48,
            .peak_t = 0.44,
            .tip_power = 0.76,
            .camber = 0.42,
            .ridge_crease = 0.28,
            .edge_crease = 0.64,
            .twist1 = 0.14,
            .clearance = 0.0095,
            .root_tuck = 0.004,
            .uv_v0 = 0.06,
            .uv_v1 = 0.94,
            .uv_u_off = 0.32,
            .spec_w = 0.98,
        },
        // 3. Broad Right-Arch Curtain Bang (slightly wider & gracefully framing outside right eye!)
        .{
            .curve = Curve5.cubic(hf.pt(-0.14, 0.99, 0.14), hf.pt(-0.52, 0.86, 0.84), hf.pt(-0.80, 0.40, 0.96), hf.pt(-0.82, y_outer_frame - 0.05, 0.84)),
            .width = 0.0365 * s,
            .thick = 0.0110 * s,
            .segs = 11,
            .root_w = 0.50,
            .peak_t = 0.44,
            .tip_power = 0.76,
            .camber = 0.42,
            .ridge_crease = 0.28,
            .edge_crease = 0.64,
            .twist1 = -0.14,
            .clearance = 0.0095,
            .root_tuck = 0.004,
            .uv_v0 = 0.06,
            .uv_v1 = 0.94,
            .uv_u_off = 0.61,
            .spec_w = 0.98,
        },
    };
    for (big_bangs) |b| try addHairLock(mesh, hf, b);

    // --- Group B: MEDIUM Layered Bang Locks (staggered airy locks strictly clearing upper lashes!) ---
    const med_bangs = [_]LockSpec{
        // 1. Right-center brow-skimming lock (stops neatly above right upper lash — 100% clear right eye in 3/4!)
        .{
            .curve = Curve5.cubic(part_root, hf.pt(-0.30, 0.92, 0.92), hf.pt(-0.42, 0.56, 1.12), hf.pt(-0.34, y_eye_clear, 1.10)),
            .width = 0.0235 * s,
            .thick = 0.0086 * s,
            .segs = 10,
            .root_w = 0.46,
            .peak_t = 0.40,
            .tip_power = 0.72,
            .camber = 0.46,
            .ridge_crease = 0.34,
            .edge_crease = 0.68,
            .twist1 = -0.10,
            .clearance = 0.0115,
            .root_tuck = 0.004,
            .uv_v0 = 0.08,
            .uv_v1 = 0.92,
            .uv_u_off = 0.80,
            .spec_w = 1.00,
        },
        // 2. Left-center airy lock (stops neatly above left upper lash — 100% clear left eye in 3/4!)
        .{
            .curve = Curve5.cubic(hf.pt(-0.04, 0.99, 0.18), hf.pt(0.26, 0.92, 0.94), hf.pt(0.42, 0.56, 1.14), hf.pt(0.38, y_eye_clear + 0.02, 1.10)),
            .width = 0.0215 * s,
            .thick = 0.0082 * s,
            .segs = 10,
            .root_w = 0.44,
            .peak_t = 0.40,
            .tip_power = 0.70,
            .camber = 0.48,
            .ridge_crease = 0.36,
            .edge_crease = 0.68,
            .clearance = 0.0118,
            .root_tuck = 0.004,
            .uv_v0 = 0.08,
            .uv_v1 = 0.92,
            .uv_u_off = 0.17,
            .spec_w = 1.00,
        },
        // 3. Left Outer-Canthus Side-Bang (bridges temple smoothly down beside left cheekbone, outside eye!)
        .{
            .curve = Curve5.cubic(hf.pt(0.08, 0.98, 0.08), hf.pt(0.70, 0.80, 0.64), hf.pt(0.96, 0.20, 0.68), hf.pt(0.88, -0.44, 0.60)),
            .width = 0.0245 * s,
            .thick = 0.0092 * s,
            .segs = 11,
            .root_w = 0.48,
            .peak_t = 0.42,
            .tip_power = 0.72,
            .camber = 0.42,
            .edge_crease = 0.64,
            .twist1 = 0.16,
            .clearance = 0.0100,
            .root_tuck = 0.004,
            .uv_v0 = 0.08,
            .uv_v1 = 0.95,
            .uv_u_off = 0.45,
            .spec_w = 0.96,
        },
        // 4. Right Outer-Canthus Side-Bang (bridges temple smoothly down beside right cheekbone, outside eye!)
        .{
            .curve = Curve5.cubic(hf.pt(-0.20, 0.98, 0.08), hf.pt(-0.74, 0.78, 0.62), hf.pt(-0.98, 0.16, 0.66), hf.pt(-0.88, -0.52, 0.58)),
            .width = 0.0255 * s,
            .thick = 0.0094 * s,
            .segs = 11,
            .root_w = 0.48,
            .peak_t = 0.42,
            .tip_power = 0.72,
            .camber = 0.42,
            .edge_crease = 0.64,
            .twist1 = -0.16,
            .clearance = 0.0100,
            .root_tuck = 0.004,
            .uv_v0 = 0.08,
            .uv_v1 = 0.95,
            .uv_u_off = 0.72,
            .spec_w = 0.96,
        },
    };
    for (med_bangs) |mb| try addHairLock(mesh, hf, mb);

    // --- Group C: SMALL Delicate Forehead Wisps (3 airy translucent tips — zero eye obstruction!) ---
    const small_bangs = [_]LockSpec{
        .{
            .curve = Curve5.cubic(part_root, hf.pt(-0.08, 0.90, 0.98), hf.pt(-0.04, 0.48, 1.22), hf.pt(0.03, y_center_tip - 0.05, 1.15)),
            .width = 0.0070 * s,
            .thick = 0.0036 * s,
            .segs = 10,
            .profile = .wisp4,
            .root_w = 0.46,
            .peak_t = 0.36,
            .tip_power = 0.60,
            .edge_crease = 0.64,
            .clearance = 0.0140,
            .root_tuck = 0.004,
            .uv_v0 = 0.10,
            .uv_v1 = 0.98,
            .spec_w = 1.00,
            .outline_scale = 0.66,
        },
        .{
            .curve = Curve5.cubic(hf.pt(-0.14, 0.98, 0.20), hf.pt(-0.46, 0.86, 0.92), hf.pt(-0.62, 0.48, 1.06), hf.pt(-0.66, y_eye_clear - 0.06, 0.98)),
            .width = 0.0066 * s,
            .thick = 0.0034 * s,
            .segs = 9,
            .profile = .wisp4,
            .root_w = 0.45,
            .peak_t = 0.36,
            .tip_power = 0.58,
            .clearance = 0.0140,
            .root_tuck = 0.004,
            .uv_v0 = 0.10,
            .uv_v1 = 0.98,
            .spec_w = 1.00,
            .outline_scale = 0.64,
        },
        .{
            .curve = Curve5.cubic(hf.pt(0.02, 0.98, 0.20), hf.pt(0.50, 0.84, 0.90), hf.pt(0.80, 0.40, 0.92), hf.pt(0.86, y_outer_frame - 0.08, 0.82)),
            .width = 0.0064 * s,
            .thick = 0.0034 * s,
            .segs = 9,
            .profile = .wisp4,
            .root_w = 0.45,
            .peak_t = 0.36,
            .tip_power = 0.58,
            .clearance = 0.0140,
            .root_tuck = 0.004,
            .uv_v0 = 0.10,
            .uv_v1 = 0.98,
            .spec_w = 1.00,
            .outline_scale = 0.64,
        },
    };
    for (small_bangs) |sb| try addHairLock(mesh, hf, sb);
}

/// 3. Crown-to-Temple Parietal Over-Curtains + Asymmetric Face-Framing Sidelocks + Delicate Ahoge:
///    Adds lush crown-parting parietal drapes covering the upper side dome seamlessly (eliminating smooth bald-cap look
///    in side/3-4 views!), flowing continuously into cheek-hugging C-curl sidelocks and airy cheek flyaways!
fn buildSideLocksAndAhoge(mesh: *QuadMesh, hf: HeadFrame, knot: Vec3) !void {
    const s = hf.scale_ref / 0.098;

    // --- Crown-to-Temple Parietal Over-Curtains (sculpted strand flow over upper side skull like ref #2!) ---
    const crown_drapes = [_]LockSpec{
        // Left upper-front parietal curtain draping from parting cleanly down over left temple into cheek lock
        .{
            .curve = Curve5.cubic(hf.pt(-0.04, 1.00, 0.06), hf.pt(0.58, 0.92, 0.14), hf.pt(1.04, 0.38, 0.16), hf.pt(1.08, -0.34, 0.16)),
            .width = 0.033 * s,
            .thick = 0.0086 * s,
            .segs = 11,
            .root_w = 0.46,
            .peak_t = 0.46,
            .tip_power = 0.68,
            .camber = 0.36,
            .ridge_crease = 0.32,
            .edge_crease = 0.52,
            .clearance = 0.0115,
            .root_tuck = 0.004,
            .uv_v0 = 0.06,
            .uv_v1 = 0.88,
            .uv_u_off = 0.14,
            .spec_w = 0.96,
            .outline_scale = 0.78,
        },
        // Left mid-parietal curtain sweeping smoothly backward from crown into ponytail knot!
        .{
            .curve = Curve5.cubic(hf.pt(0.04, 1.00, -0.04), hf.pt(0.76, 0.88, -0.18), hf.pt(0.96, 0.72, -0.58), knot),
            .width = 0.034 * s,
            .thick = 0.0088 * s,
            .segs = 10,
            .root_w = 0.48,
            .peak_t = 0.44,
            .tip_power = 0.60,
            .camber = 0.36,
            .ridge_crease = 0.32,
            .edge_crease = 0.50,
            .clearance = 0.0120,
            .root_tuck = 0.004,
            .uv_v0 = 0.08,
            .uv_v1 = 0.74,
            .uv_u_off = 0.38,
            .spec_w = 0.94,
            .outline_scale = 0.76,
        },
        // Right upper-front parietal curtain draping from parting seamlessly over right temple into cheek lock!
        .{
            .curve = Curve5.cubic(hf.pt(-0.14, 1.00, 0.06), hf.pt(-0.64, 0.90, 0.12), hf.pt(-1.06, 0.34, 0.14), hf.pt(-1.10, -0.38, 0.14)),
            .width = 0.035 * s,
            .thick = 0.0088 * s,
            .segs = 11,
            .root_w = 0.46,
            .peak_t = 0.46,
            .tip_power = 0.68,
            .camber = 0.36,
            .ridge_crease = 0.32,
            .edge_crease = 0.52,
            .clearance = 0.0115,
            .root_tuck = 0.004,
            .uv_v0 = 0.06,
            .uv_v1 = 0.88,
            .uv_u_off = 0.62,
            .spec_w = 0.96,
            .outline_scale = 0.78,
        },
        // Right mid-parietal curtain sweeping diagonally back across right side crown toward occiput/knot!
        .{
            .curve = Curve5.cubic(hf.pt(-0.16, 1.00, -0.06), hf.pt(-0.78, 0.84, -0.22), hf.pt(-0.98, 0.44, -0.58), hf.pt(-0.60, 0.32, -1.04)),
            .width = 0.035 * s,
            .thick = 0.0088 * s,
            .segs = 10,
            .root_w = 0.48,
            .peak_t = 0.46,
            .tip_power = 0.62,
            .camber = 0.36,
            .ridge_crease = 0.32,
            .edge_crease = 0.50,
            .clearance = 0.0118,
            .root_tuck = 0.004,
            .uv_v0 = 0.08,
            .uv_v1 = 0.80,
            .uv_u_off = 0.85,
            .spec_w = 0.92,
            .outline_scale = 0.76,
        },
    };
    for (crown_drapes) |cd| try addHairLock(mesh, hf, cd);

    const side_locks = [_]LockSpec{
        // --- LEFT (+X) SIDE (gracefully framing cheek, subtly shorter than right side) ---
        .{
            .curve = Curve5.sCurve(
                hf.pt(0.16, 0.98, 0.02),
                hf.pt(0.92, 0.68, 0.34),
                hf.pt(1.08, -0.18, 0.40),
                hf.pt(0.98, -0.88, 0.46),
                hf.pt(0.68, -1.24, 0.54),
            ),
            .width = 0.0240 * s,
            .thick = 0.0092 * s,
            .segs = 14,
            .root_w = 0.46,
            .peak_t = 0.44,
            .tip_power = 0.72,
            .camber = 0.42,
            .ridge_crease = 0.32,
            .edge_crease = 0.66,
            .twist0 = 0.04,
            .twist1 = 0.32,
            .clearance = 0.0095,
            .root_tuck = 0.004,
            .uv_v0 = 0.08,
            .uv_v1 = 0.96,
            .uv_u_off = 0.11,
            .spec_w = 0.98,
        },
        .{
            .curve = Curve5.sCurve(
                hf.pt(0.26, 0.96, -0.10),
                hf.pt(1.02, 0.60, 0.10),
                hf.pt(1.14, -0.20, 0.08),
                hf.pt(1.10, -0.76, 0.12),
                hf.pt(1.22, -1.04, 0.18),
            ),
            .width = 0.0250 * s,
            .thick = 0.0094 * s,
            .segs = 13,
            .root_w = 0.48,
            .peak_t = 0.44,
            .tip_power = 0.70,
            .camber = 0.40,
            .edge_crease = 0.64,
            .twist1 = -0.18,
            .clearance = 0.0110,
            .root_tuck = 0.004,
            .uv_v0 = 0.09,
            .uv_v1 = 0.96,
            .uv_u_off = 0.44,
            .spec_w = 0.95,
        },
        .{
            .curve = Curve5.cubic(hf.pt(0.40, 0.90, -0.22), hf.pt(1.10, 0.38, -0.14), hf.pt(1.14, -0.38, -0.18), hf.pt(0.92, -0.92, -0.12)),
            .width = 0.0245 * s,
            .thick = 0.0090 * s,
            .segs = 11,
            .root_w = 0.50,
            .peak_t = 0.44,
            .tip_power = 0.68,
            .camber = 0.36,
            .edge_crease = 0.58,
            .clearance = 0.0105,
            .root_tuck = 0.004,
            .uv_v0 = 0.10,
            .uv_v1 = 0.94,
            .uv_u_off = 0.73,
            .spec_w = 0.88,
        },
        .{
            .curve = Curve5.sCurve(
                hf.pt(0.24, 0.96, 0.08),
                hf.pt(1.04, 0.56, 0.40),
                hf.pt(1.18, -0.24, 0.44),
                hf.pt(1.10, -0.92, 0.48),
                hf.pt(0.84, -1.32, 0.56),
            ),
            .width = 0.0056 * s,
            .thick = 0.0031 * s,
            .segs = 12,
            .profile = .wisp4,
            .root_w = 0.46,
            .peak_t = 0.36,
            .tip_power = 0.58,
            .clearance = 0.0128,
            .root_tuck = 0.004,
            .uv_v0 = 0.10,
            .uv_v1 = 0.98,
            .spec_w = 1.00,
            .outline_scale = 0.58,
        },

        // --- RIGHT (-X) SIDE (subtly longer & lusher to counterbalance high left-side ponytail!) ---
        .{
            .curve = Curve5.sCurve(
                hf.pt(-0.22, 0.98, 0.02),
                hf.pt(-0.96, 0.66, 0.34),
                hf.pt(-1.10, -0.22, 0.40),
                hf.pt(-0.98, -0.98, 0.48),
                hf.pt(-0.62, -1.36, 0.56),
            ),
            .width = 0.0260 * s,
            .thick = 0.0096 * s,
            .segs = 14,
            .root_w = 0.46,
            .peak_t = 0.44,
            .tip_power = 0.72,
            .camber = 0.42,
            .ridge_crease = 0.32,
            .edge_crease = 0.66,
            .twist0 = -0.04,
            .twist1 = -0.34,
            .clearance = 0.0095,
            .root_tuck = 0.004,
            .uv_v0 = 0.08,
            .uv_v1 = 0.96,
            .uv_u_off = 0.22,
            .spec_w = 0.98,
        },
        .{
            .curve = Curve5.sCurve(
                hf.pt(-0.32, 0.96, -0.10),
                hf.pt(-1.04, 0.58, 0.08),
                hf.pt(-1.18, -0.24, 0.06),
                hf.pt(-1.14, -0.82, 0.10),
                hf.pt(-1.28, -1.14, 0.16),
            ),
            .width = 0.0265 * s,
            .thick = 0.0098 * s,
            .segs = 13,
            .root_w = 0.48,
            .peak_t = 0.44,
            .tip_power = 0.70,
            .camber = 0.40,
            .edge_crease = 0.64,
            .twist1 = 0.20,
            .clearance = 0.0110,
            .root_tuck = 0.004,
            .uv_v0 = 0.09,
            .uv_v1 = 0.96,
            .uv_u_off = 0.59,
            .spec_w = 0.96,
        },
        .{
            .curve = Curve5.cubic(hf.pt(-0.44, 0.90, -0.22), hf.pt(-1.12, 0.36, -0.14), hf.pt(-1.16, -0.42, -0.18), hf.pt(-0.94, -1.00, -0.12)),
            .width = 0.0255 * s,
            .thick = 0.0092 * s,
            .segs = 11,
            .root_w = 0.50,
            .peak_t = 0.44,
            .tip_power = 0.68,
            .camber = 0.36,
            .edge_crease = 0.58,
            .clearance = 0.0105,
            .root_tuck = 0.004,
            .uv_v0 = 0.10,
            .uv_v1 = 0.94,
            .uv_u_off = 0.84,
            .spec_w = 0.88,
        },
        .{
            .curve = Curve5.sCurve(
                hf.pt(-0.30, 0.96, 0.06),
                hf.pt(-1.08, 0.52, 0.38),
                hf.pt(-1.24, -0.28, 0.42),
                hf.pt(-1.16, -0.98, 0.46),
                hf.pt(-0.90, -1.42, 0.54),
            ),
            .width = 0.0058 * s,
            .thick = 0.0031 * s,
            .segs = 12,
            .profile = .wisp4,
            .root_w = 0.46,
            .peak_t = 0.36,
            .tip_power = 0.58,
            .clearance = 0.0128,
            .root_tuck = 0.004,
            .uv_v0 = 0.10,
            .uv_v1 = 0.98,
            .spec_w = 1.00,
            .outline_scale = 0.58,
        },
        .{
            .curve = Curve5.cubic(hf.pt(-0.42, 0.88, -0.04), hf.pt(-1.14, 0.32, 0.16), hf.pt(-1.26, -0.38, 0.12), hf.pt(-1.42, -0.74, 0.08)),
            .width = 0.0056 * s,
            .thick = 0.0029 * s,
            .segs = 10,
            .profile = .wisp4,
            .root_w = 0.46,
            .peak_t = 0.36,
            .tip_power = 0.56,
            .clearance = 0.0128,
            .root_tuck = 0.004,
            .uv_v0 = 0.18,
            .uv_v1 = 0.98,
            .spec_w = 0.96,
            .outline_scale = 0.56,
        },
    };
    for (side_locks) |sl| try addHairLock(mesh, hf, sl);

    // --- Delicate Graceful Crown Ahoge ---
    const ahoge = [_]LockSpec{
        .{
            .curve = Curve5.sCurve(
                hf.pt(-0.10, 1.00, 0.04),
                hf.pt(-0.14, 1.32, 0.06),
                hf.pt(-0.46, 1.38, 0.02),
                hf.pt(-0.70, 1.24, -0.04),
                hf.pt(-0.62, 1.12, -0.08),
            ),
            .width = 0.0072 * s,
            .thick = 0.0036 * s,
            .segs = 11,
            .profile = .wisp4,
            .root_w = 0.62,
            .peak_t = 0.26,
            .tip_power = 0.58,
            .out_hint = Vec3.init(0.0, 0.2, 1.0),
            .radial_pull = 0.0,
            .clearance = 0.0,
            .uv_v0 = 0.14,
            .uv_v1 = 0.96,
            .spec_w = 1.00,
            .outline_scale = 0.70,
        },
        .{
            .curve = Curve5.cubic(
                hf.pt(-0.06, 1.00, -0.02),
                hf.pt(-0.08, 1.22, -0.04),
                hf.pt(-0.28, 1.26, -0.08),
                hf.pt(-0.42, 1.16, -0.12),
            ),
            .width = 0.0044 * s,
            .thick = 0.0024 * s,
            .segs = 8,
            .profile = .wisp4,
            .root_w = 0.60,
            .peak_t = 0.25,
            .tip_power = 0.54,
            .out_hint = Vec3.init(0.0, 0.2, 1.0),
            .radial_pull = 0.0,
            .clearance = 0.0,
            .uv_v0 = 0.16,
            .uv_v1 = 0.96,
            .spec_w = 0.96,
            .outline_scale = 0.56,
        },
    };
    for (ahoge) |ah| try addHairLock(mesh, hf, ah);
}

/// 4. Gravity-Draped S-Curve Multi-Layer High Side-Ponytail:
///    Big cascading waterfalls -> Medium staggered locks -> Small expressive silky flyaways.
fn buildSidePonytail(mesh: *QuadMesh, hf: HeadFrame, knot: Vec3) !void {
    const s = hf.scale_ref / 0.098;

    const big_tail = [_]LockSpec{
        // 1. Primary Hero Outer Waterfall Bundle
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.74, 0.44, -0.20)),
                knot.add(hf.pt(1.14, -0.14, -0.40)),
                knot.add(hf.pt(1.16, -0.96, -0.52)),
                knot.add(hf.pt(1.36, -1.66, -0.38)),
            ),
            .width = 0.037 * s,
            .thick = 0.0160 * s,
            .segs = 14,
            .root_w = 0.42,
            .peak_t = 0.34,
            .tip_power = 0.76,
            .camber = 0.48,
            .ridge_crease = 0.36,
            .edge_crease = 0.64,
            .twist0 = 0.05,
            .twist1 = 0.42,
            .out_hint = Vec3.init(0.72, 0.45, 0.52),
            .radial_pull = 0.14,
            .clearance = 0.0,
            .uv_v0 = 0.08,
            .uv_v1 = 0.96,
            .uv_u_off = 0.06,
            .spec_w = 1.00,
        },
        // 2. Primary Posterior Main Cascade
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.52, 0.36, -0.64)),
                knot.add(hf.pt(0.80, -0.28, -1.00)),
                knot.add(hf.pt(0.72, -1.16, -1.02)),
                knot.add(hf.pt(0.90, -1.84, -0.78)),
            ),
            .width = 0.039 * s,
            .thick = 0.0170 * s,
            .segs = 14,
            .root_w = 0.44,
            .peak_t = 0.36,
            .tip_power = 0.78,
            .camber = 0.46,
            .ridge_crease = 0.34,
            .edge_crease = 0.62,
            .twist0 = -0.12,
            .twist1 = 0.28,
            .out_hint = Vec3.init(0.40, 0.45, -0.80),
            .radial_pull = 0.12,
            .clearance = 0.0,
            .uv_v0 = 0.10,
            .uv_v1 = 0.96,
            .uv_u_off = 0.31,
            .spec_w = 0.96,
        },
        // 3. Upper Crest Arching Lock
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.62, 0.66, -0.36)),
                knot.add(hf.pt(1.20, 0.34, -0.60)),
                knot.add(hf.pt(1.44, -0.40, -0.72)),
                knot.add(hf.pt(1.66, -0.98, -0.60)),
            ),
            .width = 0.032 * s,
            .thick = 0.0140 * s,
            .segs = 13,
            .root_w = 0.42,
            .peak_t = 0.32,
            .tip_power = 0.72,
            .camber = 0.48,
            .ridge_crease = 0.38,
            .edge_crease = 0.66,
            .twist0 = 0.12,
            .twist1 = 0.36,
            .out_hint = Vec3.init(0.45, 0.85, -0.25),
            .radial_pull = 0.10,
            .clearance = 0.0,
            .uv_v0 = 0.08,
            .uv_v1 = 0.96,
            .uv_u_off = 0.54,
            .spec_w = 1.00,
        },
        // 4. Inner-Back Under-Cascade
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.28, 0.18, -0.64)),
                knot.add(hf.pt(0.36, -0.44, -0.94)),
                knot.add(hf.pt(0.20, -1.18, -0.86)),
                knot.add(hf.pt(0.06, -1.72, -0.64)),
            ),
            .width = 0.035 * s,
            .thick = 0.0150 * s,
            .segs = 13,
            .root_w = 0.44,
            .peak_t = 0.38,
            .tip_power = 0.74,
            .camber = 0.40,
            .edge_crease = 0.56,
            .twist1 = -0.24,
            .out_hint = Vec3.init(-0.15, 0.25, -0.95),
            .radial_pull = 0.12,
            .clearance = 0.009,
            .uv_v0 = 0.12,
            .uv_v1 = 0.96,
            .uv_u_off = 0.77,
            .spec_w = 0.82,
        },
        // 5. Front-Side Facing Cascade
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.70, 0.20, -0.02)),
                knot.add(hf.pt(1.02, -0.44, -0.06)),
                knot.add(hf.pt(0.92, -1.08, -0.02)),
                knot.add(hf.pt(0.80, -1.50, 0.14)),
            ),
            .width = 0.030 * s,
            .thick = 0.0130 * s,
            .segs = 13,
            .root_w = 0.42,
            .peak_t = 0.34,
            .tip_power = 0.70,
            .camber = 0.46,
            .ridge_crease = 0.36,
            .edge_crease = 0.64,
            .twist1 = 0.30,
            .out_hint = Vec3.init(0.78, 0.25, 0.58),
            .radial_pull = 0.14,
            .clearance = 0.009,
            .uv_v0 = 0.10,
            .uv_v1 = 0.96,
            .uv_u_off = 0.91,
            .spec_w = 0.98,
        },
    };
    for (big_tail) |bt| try addHairLock(mesh, hf, bt);

    const med_tail = [_]LockSpec{
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.72, 0.52, -0.10)),
                knot.add(hf.pt(1.30, 0.12, -0.22)),
                knot.add(hf.pt(1.44, -0.52, -0.24)),
                knot.add(hf.pt(1.66, -0.92, -0.10)),
            ),
            .width = 0.0195 * s,
            .thick = 0.0086 * s,
            .segs = 12,
            .root_w = 0.40,
            .peak_t = 0.32,
            .tip_power = 0.66,
            .camber = 0.48,
            .edge_crease = 0.68,
            .twist1 = 0.24,
            .out_hint = Vec3.init(0.72, 0.58, 0.38),
            .radial_pull = 0.08,
            .clearance = 0.0,
            .uv_v0 = 0.10,
            .uv_v1 = 0.96,
            .uv_u_off = 0.18,
            .spec_w = 1.00,
        },
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.42, 0.44, -0.74)),
                knot.add(hf.pt(0.70, -0.14, -1.18)),
                knot.add(hf.pt(0.54, -0.90, -1.22)),
                knot.add(hf.pt(0.36, -1.48, -1.00)),
            ),
            .width = 0.0225 * s,
            .thick = 0.0094 * s,
            .segs = 12,
            .root_w = 0.40,
            .peak_t = 0.34,
            .tip_power = 0.68,
            .camber = 0.48,
            .edge_crease = 0.66,
            .twist1 = -0.30,
            .out_hint = Vec3.init(0.28, 0.42, -0.86),
            .radial_pull = 0.08,
            .clearance = 0.0,
            .uv_v0 = 0.12,
            .uv_v1 = 0.96,
            .uv_u_off = 0.41,
            .spec_w = 0.96,
        },
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.66, 0.28, -0.54)),
                knot.add(hf.pt(1.14, -0.30, -0.88)),
                knot.add(hf.pt(1.22, -1.08, -0.92)),
                knot.add(hf.pt(1.06, -1.74, -0.72)),
            ),
            .width = 0.0215 * s,
            .thick = 0.0092 * s,
            .segs = 13,
            .root_w = 0.40,
            .peak_t = 0.36,
            .tip_power = 0.68,
            .camber = 0.46,
            .edge_crease = 0.66,
            .twist1 = 0.34,
            .out_hint = Vec3.init(0.65, 0.32, -0.68),
            .radial_pull = 0.08,
            .clearance = 0.0,
            .uv_v0 = 0.12,
            .uv_v1 = 0.96,
            .uv_u_off = 0.63,
            .spec_w = 0.96,
        },
        .{
            .curve = Curve5.cubic(
                knot,
                knot.add(hf.pt(0.74, 0.10, 0.06)),
                knot.add(hf.pt(1.08, -0.52, 0.08)),
                knot.add(hf.pt(1.20, -1.02, 0.18)),
            ),
            .width = 0.0180 * s,
            .thick = 0.0080 * s,
            .segs = 10,
            .root_w = 0.42,
            .peak_t = 0.34,
            .tip_power = 0.64,
            .camber = 0.46,
            .edge_crease = 0.68,
            .twist1 = 0.22,
            .out_hint = Vec3.init(0.75, 0.15, 0.64),
            .radial_pull = 0.10,
            .clearance = 0.009,
            .uv_v0 = 0.12,
            .uv_v1 = 0.96,
            .uv_u_off = 0.82,
            .spec_w = 0.98,
        },
        .{
            .curve = Curve5.cubic(
                knot,
                knot.add(hf.pt(0.44, -0.08, -0.44)),
                knot.add(hf.pt(0.66, -0.74, -0.58)),
                knot.add(hf.pt(0.52, -1.28, -0.42)),
            ),
            .width = 0.0195 * s,
            .thick = 0.0085 * s,
            .segs = 10,
            .root_w = 0.44,
            .peak_t = 0.36,
            .tip_power = 0.66,
            .camber = 0.38,
            .edge_crease = 0.58,
            .out_hint = Vec3.init(0.55, -0.20, -0.80),
            .radial_pull = 0.10,
            .clearance = 0.009,
            .uv_v0 = 0.16,
            .uv_v1 = 0.96,
            .uv_u_off = 0.29,
            .spec_w = 0.80,
        },
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.46, 0.64, -0.54)),
                knot.add(hf.pt(0.92, 0.34, -0.92)),
                knot.add(hf.pt(1.06, -0.28, -1.10)),
                knot.add(hf.pt(1.18, -0.88, -1.02)),
            ),
            .width = 0.0185 * s,
            .thick = 0.0082 * s,
            .segs = 11,
            .root_w = 0.40,
            .peak_t = 0.30,
            .tip_power = 0.66,
            .camber = 0.48,
            .edge_crease = 0.66,
            .out_hint = Vec3.init(0.25, 0.78, -0.58),
            .radial_pull = 0.08,
            .clearance = 0.0,
            .uv_v0 = 0.09,
            .uv_v1 = 0.95,
            .uv_u_off = 0.71,
            .spec_w = 0.98,
        },
    };
    for (med_tail) |mt| try addHairLock(mesh, hf, mt);

    // Graceful silky S-wave flyaway tips (refined smoother arch, no sharp hook!)
    const small_tail = [_]LockSpec{
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.48, 0.78, -0.40)),
                knot.add(hf.pt(1.04, 0.66, -0.62)),
                knot.add(hf.pt(1.44, 0.18, -0.74)),
                knot.add(hf.pt(1.74, 0.24, -0.68)),
            ),
            .width = 0.0088 * s,
            .thick = 0.0040 * s,
            .segs = 12,
            .profile = .wisp4,
            .root_w = 0.52,
            .peak_t = 0.28,
            .tip_power = 0.56,
            .out_hint = Vec3.init(0.32, 0.88, -0.35),
            .radial_pull = 0.0,
            .clearance = 0.0,
            .uv_v0 = 0.10,
            .uv_v1 = 0.98,
            .spec_w = 1.00,
            .outline_scale = 0.68,
        },
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.84, 0.30, -0.16)),
                knot.add(hf.pt(1.36, -0.24, -0.34)),
                knot.add(hf.pt(1.48, -0.90, -0.38)),
                knot.add(hf.pt(1.72, -1.28, -0.22)),
            ),
            .width = 0.0072 * s,
            .thick = 0.0034 * s,
            .segs = 11,
            .profile = .wisp4,
            .root_w = 0.50,
            .peak_t = 0.30,
            .tip_power = 0.56,
            .out_hint = Vec3.init(0.82, 0.35, 0.45),
            .radial_pull = 0.0,
            .clearance = 0.0,
            .uv_v0 = 0.12,
            .uv_v1 = 0.98,
            .spec_w = 1.00,
            .outline_scale = 0.62,
        },
        .{
            .curve = Curve5.sCurve(
                knot,
                knot.add(hf.pt(0.44, 0.26, -0.80)),
                knot.add(hf.pt(0.80, -0.40, -1.24)),
                knot.add(hf.pt(0.82, -1.24, -1.22)),
                knot.add(hf.pt(1.06, -1.82, -0.98)),
            ),
            .width = 0.0074 * s,
            .thick = 0.0036 * s,
            .segs = 12,
            .profile = .wisp4,
            .root_w = 0.48,
            .peak_t = 0.32,
            .tip_power = 0.56,
            .out_hint = Vec3.init(0.35, 0.30, -0.88),
            .radial_pull = 0.0,
            .clearance = 0.0,
            .uv_v0 = 0.14,
            .uv_v1 = 0.98,
            .spec_w = 0.98,
            .outline_scale = 0.62,
        },
        .{
            .curve = Curve5.cubic(
                knot,
                knot.add(hf.pt(0.56, 0.00, 0.08)),
                knot.add(hf.pt(0.90, -0.64, 0.14)),
                knot.add(hf.pt(0.70, -1.24, 0.30)),
            ),
            .width = 0.0062 * s,
            .thick = 0.0030 * s,
            .segs = 10,
            .profile = .wisp4,
            .root_w = 0.48,
            .peak_t = 0.30,
            .tip_power = 0.56,
            .out_hint = Vec3.init(0.70, 0.10, 0.70),
            .radial_pull = 0.0,
            .clearance = 0.010,
            .uv_v0 = 0.16,
            .uv_v1 = 0.98,
            .spec_w = 1.00,
            .outline_scale = 0.58,
        },
    };
    for (small_tail) |st| try addHairLock(mesh, hf, st);
}

fn addTorusRing(
    mesh: *QuadMesh,
    center: Vec3,
    axis: Vec3,
    major_r: f32,
    minor_r: f32,
    reg_primary: Region,
    reg_accent: Region,
    accent_mod: usize,
) !void {
    const ax = safeNorm(axis, Vec3.init(0, 1, 0));
    const ref_up = if (@abs(ax.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(0, 0, 1);
    const u_ax = safeNorm(ax.cross(ref_up), Vec3.init(1, 0, 0));
    const v_ax = safeNorm(ax.cross(u_ax), Vec3.init(0, 0, 1));

    const NU: usize = 16;
    const NV: usize = 8;
    var grid: [NU][NV]u32 = undefined;
    for (0..NU) |i| {
        const a = @as(f32, @floatFromInt(i)) * (std.math.tau / @as(f32, NU));
        const rad = u_ax.mul(@cos(a)).add(v_ax.mul(@sin(a)));
        const ring_c = center.add(rad.mul(major_r));
        for (0..NV) |j| {
            const b = @as(f32, @floatFromInt(j)) * (std.math.tau / @as(f32, NV));
            const off = rad.mul(@cos(b) * minor_r).add(ax.mul(@sin(b) * minor_r));
            var v: Vertex = .{
                .pos = ring_c.add(off),
                .uv = .{ @as(f32, @floatFromInt(i)) / @as(f32, NU), @as(f32, @floatFromInt(j)) / @as(f32, NV) },
                .outline_w = 0.0011,
                .spec = 0.92,
            };
            qm.setBone1(&v, .head);
            grid[i][j] = try mesh.addVert(v);
        }
    }
    for (0..NU) |i| {
        const ni = (i + 1) % NU;
        const reg: Region = if (accent_mod > 0 and (i % accent_mod == 0)) reg_accent else reg_primary;
        for (0..NV) |j| {
            const nj = (j + 1) % NV;
            _ = try mesh.addQuad(.{ .v = .{ grid[i][j], grid[ni][j], grid[ni][nj], grid[i][nj] }, .region = reg });
        }
    }
}

/// 5. Fitted Crimson & Gold Hair Tie + Sculpted Knot Bow + Graceful 3D S-Wave Flowing Ribbon Tails.
fn buildHairOrnament(mesh: *QuadMesh, hf: HeadFrame, knot: Vec3) !void {
    const s = hf.scale_ref / 0.098;
    const axis = safeNorm(Vec3.init(0.66, 0.34, -0.62), Vec3.init(1, 0, 0));
    const knot_w = hf.origin.add(knot);

    try addTorusRing(mesh, knot_w.sub(axis.mul(0.005 * s)), axis, 0.0245 * s, 0.0064 * s, .cloth_pri, .cloth_pri, 0);
    try addTorusRing(mesh, knot_w.add(axis.mul(0.0055 * s)), axis, 0.0235 * s, 0.0060 * s, .cloth_pri, .gold, 4);
    try addTorusRing(mesh, knot_w.add(axis.mul(0.0005 * s)), axis, 0.0262 * s, 0.0034 * s, .gold, .gold, 0);

    const bow_anchor = knot.add(hf.pt(0.14, 0.24, -0.14));
    const bow_loops = [_]LockSpec{
        .{
            .curve = Curve5.cubic(
                bow_anchor,
                bow_anchor.add(hf.pt(0.26, 0.28, 0.14)),
                bow_anchor.add(hf.pt(0.40, 0.12, 0.16)),
                bow_anchor.add(hf.pt(0.10, -0.02, 0.04)),
            ),
            .width = 0.0110 * s,
            .thick = 0.0030 * s,
            .segs = 8,
            .profile = .ribbon4,
            .camber = 0.28,
            .edge_crease = 0.65,
            .out_hint = Vec3.init(0.45, 0.45, 0.75),
            .radial_pull = 0.0,
            .clearance = 0.0,
            .spec_w = 0.72,
            .outline_scale = 0.80,
            .region = .cloth_pri,
        },
        .{
            .curve = Curve5.cubic(
                bow_anchor,
                bow_anchor.add(hf.pt(-0.18, 0.26, -0.24)),
                bow_anchor.add(hf.pt(-0.24, 0.08, -0.38)),
                bow_anchor.add(hf.pt(-0.04, -0.04, -0.12)),
            ),
            .width = 0.0110 * s,
            .thick = 0.0030 * s,
            .segs = 8,
            .profile = .ribbon4,
            .camber = 0.28,
            .edge_crease = 0.65,
            .out_hint = Vec3.init(-0.35, 0.55, -0.75),
            .radial_pull = 0.0,
            .clearance = 0.0,
            .spec_w = 0.72,
            .outline_scale = 0.80,
            .region = .cloth_pri,
        },
    };
    for (bow_loops) |bl| try addHairLock(mesh, hf, bl);

    const ribbon_tails = [_]LockSpec{
        // Longer flowing posterior ribbon tail with expressive 3D S-wave flutter (never a stiff vertical line in back view!)
        .{
            .curve = Curve5.sCurve(
                knot.add(hf.pt(0.12, -0.04, -0.24)),
                knot.add(hf.pt(0.42, -0.40, -0.60)),
                knot.add(hf.pt(0.24, -0.96, -0.78)),
                knot.add(hf.pt(0.56, -1.48, -0.72)),
                knot.add(hf.pt(0.32, -1.96, -0.52)),
            ),
            .width = 0.0124 * s,
            .thick = 0.0021 * s,
            .segs = 13,
            .profile = .ribbon4,
            .camber = 0.22,
            .edge_crease = 0.72,
            .twist0 = 0.20,
            .twist1 = -0.45,
            .out_hint = Vec3.init(0.30, 0.15, -0.94),
            .radial_pull = 0.0,
            .clearance = 0.011,
            .spec_w = 0.72,
            .outline_scale = 0.78,
            .region = .cloth_pri,
        },
        // Shorter swinging outer-side ribbon tail curving smoothly alongside ponytail
        .{
            .curve = Curve5.sCurve(
                knot.add(hf.pt(0.24, -0.04, 0.00)),
                knot.add(hf.pt(0.64, -0.40, -0.02)),
                knot.add(hf.pt(0.80, -0.90, 0.10)),
                knot.add(hf.pt(0.64, -1.34, 0.22)),
                knot.add(hf.pt(0.86, -1.66, 0.34)),
            ),
            .width = 0.0108 * s,
            .thick = 0.0020 * s,
            .segs = 12,
            .profile = .ribbon4,
            .camber = 0.22,
            .edge_crease = 0.72,
            .twist0 = -0.14,
            .twist1 = 0.38,
            .out_hint = Vec3.init(0.68, 0.12, 0.72),
            .radial_pull = 0.0,
            .clearance = 0.011,
            .spec_w = 0.72,
            .outline_scale = 0.76,
            .region = .cloth_pri,
        },
        // Delicate gold tassel trim fluttering gently between the ribbons
        .{
            .curve = Curve5.cubic(
                knot.add(hf.pt(0.16, -0.06, -0.20)),
                knot.add(hf.pt(0.40, -0.42, -0.46)),
                knot.add(hf.pt(0.32, -0.88, -0.56)),
                knot.add(hf.pt(0.46, -1.26, -0.48)),
            ),
            .width = 0.0032 * s,
            .thick = 0.0017 * s,
            .segs = 9,
            .profile = .wisp4,
            .root_w = 0.80,
            .peak_t = 0.40,
            .tip_power = 0.65,
            .out_hint = Vec3.init(0.30, 0.15, -0.94),
            .radial_pull = 0.0,
            .clearance = 0.011,
            .spec_w = 0.95,
            .outline_scale = 0.52,
            .region = .gold,
        },
    };
    for (ribbon_tails) |rt| try addHairLock(mesh, hf, rt);
}

pub fn buildHair(mesh: *QuadMesh, sp: CharSpec) !void {
    const hf = HeadFrame.init(sp);
    const knot = hf.pt(0.68, 0.66, -0.82);

    try addSculptedHairBase(mesh, hf, knot);
    try buildBackGatherAndNape(mesh, hf, knot);
    try buildLayeredBangs(mesh, hf);
    try buildSideLocksAndAhoge(mesh, hf, knot);
    try buildSidePonytail(mesh, hf, knot);
    try buildHairOrnament(mesh, hf, knot);
}
