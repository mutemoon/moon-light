//! First-principles seamless Anime Head & Layered Eyes/Lashes/Eyebrows/Smile generator.
//! Refined round-2 anime facial anatomy: soft youthful cheek-to-chin curve, crisp anime 90-deg profile nose,
//! snug almond eye socket (zero sclera poke-through!), bold hugging upper lash with cat-eye wing & crease,
//! delicate anime smile line, and soft arched eyebrows.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const body = @import("body.zig");
const Vec3 = math.Vec3;
const CharSpec = spec.CharSpec;
const Region = spec.Region;
const QuadMesh = qm.QuadMesh;
const Vertex = qm.Vertex;

const N = body.N_TORSO; // 24

fn smoothstep(e0: f32, e1: f32, x: f32) f32 {
    const t = std.math.clamp((x - e0) / (e1 - e0), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn gauss(x: f32, s: f32) f32 {
    const u = x / s;
    return @exp(-0.5 * u * u);
}

/// Evaluates first-principles Genshin anime head surface point at vertical `v` (0 = chin base, 1 = crown)
/// and azimuth `theta` (0 = front +Z, pi/2 = left +X, pi = back -Z).
fn headShellPoint(sp: CharSpec, v: f32, theta: f32) struct { p: Vec3, uv: [2]f32, blush: f32, nose_mask: f32 } {
    const sx = @sin(theta);
    const cz = @cos(theta);
    const front = @max(0.0, cz);
    const back = @max(0.0, -cz);
    const side = @abs(sx);

    const hw = sp.head_w * 0.5;
    const hh = sp.head_h * 0.5;
    const hd = sp.head_d * 0.5;
    const cy = sp.headCenterY();
    const cz0: f32 = 0.006;

    const phi = -std.math.pi * 0.46 + v * std.math.pi * 0.95;
    const cp = @cos(phi);
    const sphi = @sin(phi);

    var rx = hw * cp;
    var rz_f = hd * cp;
    var rz_b = hd * 1.06 * cp;
    var y = cy + hh * sphi;

    const real_w = 1.0 - sp.stylize_anime;
    if (phi < 0.0) {
        const lower = std.math.clamp(-phi / (std.math.pi * 0.46), 0.0, 1.0); // 0 mid-face -> 1 chin
        // Soft full anime cheek down to lower=0.58; sculpted gonial breadth clearing mandible + masseter on real presets!
        const cheek_hold = 1.0 + 0.14 * sp.stylize_anime * gauss(lower - 0.34, 0.25) +
            0.16 * real_w * (0.82 + 0.38 * sp.sex) * gauss(lower - 0.60, 0.24);
        const taper = (1.0 - (1.0 - sp.jaw_taper) * std.math.pow(f32, lower, 1.85)) * cheek_hold;
        rx *= taper;
        // Soft round chin width near front midline so chin isn't a needle point
        if (lower > 0.65) {
            const min_chin_rx = (0.020 + 0.0085 * real_w * (0.75 + 0.45 * sp.sex)) * (1.0 - 0.30 * (lower - 0.65) / 0.35);
            rx = @max(rx, min_chin_rx);
        }
        // CRITICAL CRANIO-CERVICAL INVARIANT: Lateral mastoid & posterior occipital skull base NEVER pinch
        // narrower than the cylindrical neck (`neck_rx`, `neck_rz`), preventing upside-down overhang normals!
        const side_back = smoothstep(0.35, -0.20, cz);
        const min_lat_rx = sp.neck_rx * (1.03 + 0.12 * (1.0 - lower));
        rx = rx * (1.0 - side_back) + @max(rx, min_lat_rx) * side_back;

        // Anime lower-face profile + forward chin shelf vs Orthognathic real-human Ricketts E-line profile!
        const rz_f_anime = (hd * cp * (0.95 + 0.14 * (1.0 - lower))) +
            sp.chin_z_bias * gauss(lower - 0.68, 0.28) +
            0.015 * smoothstep(0.58, 0.95, lower) * (1.0 - 0.38 * smoothstep(0.90, 1.0, lower));
        const submental_round = smoothstep(0.72, 0.96, lower) * (1.0 - 0.42 * gauss(sx, 0.34));
        const rz_f_real = hd * (0.888 - 0.115 * lower * lower) * (1.0 - 0.52 * submental_round);
        rz_f = rz_f_anime * sp.stylize_anime + rz_f_real * real_w;

        // True Anatomical Occipital-to-Nuchal Curve (accounts for `cz0 = +0.006` vs `body.zig` `z_center = -0.0015`
        // so `0.006 - nuchal_rz` aligns to 0.1mm with `neck_ring.z` -> ZERO posterior V-notch at `rings[0]`!):
        const occ_t = smoothstep(0.16, 0.88, lower);
        const rz_b_occ = hd * 1.06 * (1.0 - 0.18 * lower * lower);
        const nuchal_rz = sp.neck_rz * (1.20 + 0.14 * (1.0 - lower)) + 0.0075;
        rz_b = rz_b_occ * (1.0 - occ_t) + nuchal_rz * occ_t;

        // Gentle monotonic occipital base rise (stays strictly below `rings[1]` -> zero quad folding!)
        y += 0.013 * std.math.pow(f32, lower, 1.35) * smoothstep(0.08, 0.85, back + side * 0.42);
    } else {
        const up_t = smoothstep(0.0, 0.42, phi);
        const rz_f0 = hd * (1.09 * sp.stylize_anime + 0.888 * real_w);
        rz_f = (rz_f0 * (1.0 - up_t) + hd * up_t) * cp;
        rz_b *= (1.0 + 0.045 * @sin(phi * 2.0));
    }

    var x = sx * rx;
    var z = cz0 + (if (cz >= 0) cz * rz_f else cz * rz_b);

    const y_eye = sp.yEye();
    const y_nose = sp.yNose();
    const y_mouth = sp.yMouth();
    const y_chin = sp.y_chin;

    // 1) Youthful soft anime buccal cheek fullness (creates Yoimiya's iconic cute 3/4 silhouette!)
    const cheek_y = y_nose - 0.010;
    const cheek_x = sp.eye_x + 0.016;
    const cheek_bump = sp.cheek_fullness * gauss(y - cheek_y, 0.030) * gauss(@abs(x) - cheek_x, 0.028) * smoothstep(0.20, 0.82, front);
    z += cheek_bump * 0.85;
    x += (if (x >= 0) @as(f32, 1) else -1) * cheek_bump * 0.72;

    // 2) Subtle brow arch & clean shallow orbital pocket
    const brow_y = y_eye + 0.024;
    z += 0.0038 * gauss(y - brow_y, 0.011) * gauss(@abs(x) - sp.eye_x, 0.026) * smoothstep(0.5, 0.95, front);
    const orb_d = gauss(y - y_eye, 0.018) * gauss(@abs(x) - sp.eye_x, 0.022) * smoothstep(0.55, 0.95, front);
    z -= 0.0065 * orb_d;

    // 3) Crisp delicate anime nose (clearly readable in 90-deg profile AND clean in front/3-4!)
    const nose_x = gauss(x, 0.0072);
    const nasion_dip = -0.0045 * gauss(y - (y_eye + 0.003), 0.0085) * gauss(x, 0.010);
    const bridge = gauss(y - (y_nose + 0.013), 0.012) * 0.0095;
    const tip = gauss(y - (y_nose + sp.nose_upturn), 0.0062) * sp.nose_protrusion;
    const subnasale = -0.0035 * gauss(y - (y_nose - 0.009), 0.0055) * gauss(x, 0.009);
    z += (nasion_dip + bridge + tip + subnasale) * nose_x * smoothstep(0.75, 0.98, front);
    const nose_mask = std.math.clamp((tip / @max(sp.nose_protrusion, 1e-4)) * gauss(x, 0.0065) * smoothstep(0.84, 0.99, front), 0.0, 1.0);

    // 4) Delicate anime lips & soft chin curve (readable in 90-deg profile!)
    const mouth_x = gauss(x, sp.mouth_half_w * 0.88);
    const up_lip = 0.0068 * gauss(y - (y_mouth + 0.0042), 0.0038) * mouth_x;
    const lo_lip = 0.0058 * gauss(y - (y_mouth - 0.0048), 0.0042) * mouth_x;
    const mouth_seam = -0.0026 * gauss(y - y_mouth, 0.0020) * mouth_x;
    const chin_dip = -0.0045 * gauss(y - (y_mouth - 0.013), 0.0055) * gauss(x, 0.016);
    const chin_tip = 0.0062 * gauss(y - (y_chin + 0.012), 0.011) * gauss(x, 0.018);
    z += (up_lip + lo_lip + mouth_seam + chin_dip + chin_tip) * smoothstep(0.72, 0.98, front);

    const face_u = std.math.clamp(0.5 + x / (sp.head_w * 1.04), 0.0, 1.0);
    const face_v = std.math.clamp((y - y_chin) / (sp.head_h * 0.82), 0.0, 1.0);

    // Soft warm Yoimiya cheek blush sitting right under outer eyes
    const blush = gauss(y - (y_eye - 0.024), 0.015) * gauss(@abs(x) - (sp.eye_x + 0.005), 0.020) * smoothstep(0.42, 0.92, front);
    return .{ .p = Vec3.init(x, y, z), .uv = .{ face_u, face_v }, .blush = blush, .nose_mask = nose_mask };
}

/// Builds 3D anatomical Genshin eye complex:
/// Almond-shaped curved sclera sitting cleanly inside orbit (zero rectangular overhang!),
/// large expressive concave parallax iris tucked under the bold upper lash arc,
/// double-eyelid crease, crisp lower lash accent, and graceful arched brow.
fn buildEyeAndBrow(mesh: *QuadMesh, sp: CharSpec, side: f32) !void {
    const cx = side * sp.eye_x;
    const cy = sp.yEye();
    const surf_z = headShellPoint(sp, 0.40, side * 0.42).p.z;
    // Seat sclera snugly right at orbital plane curve so zero white corner pokes past eyelid skin!
    const eye_z = surf_z - 0.0038;

    const ew = sp.eye_half_w;
    const eh = sp.eye_half_h;
    const tilt = sp.eye_tilt;

    // 1. Almond-Shaped Curved Sclera (elliptical quad grid shaped to exact anime eye opening — NEVER a protruding rectangle!)
    const NU: usize = 8;
    const NV: usize = 6;
    var sgrid: [NV + 1][NU + 1]u32 = undefined;
    for (0..NV + 1) |j| {
        const fv = @as(f32, @floatFromInt(j)) / @as(f32, NV); // 0 bottom, 1 top
        const ny = fv * 2.0 - 1.0;
        for (0..NU + 1) |i| {
            const fu = @as(f32, @floatFromInt(i)) / @as(f32, NU);
            const nx = fu * 2.0 - 1.0;
            // Smooth almond envelope: narrows cleanly at inner & outer canthi!
            const almond_h = @sqrt(@max(0.04, 1.0 - 0.88 * nx * nx));
            const lx = nx * ew * 0.96;
            const ly = ny * eh * 0.90 * almond_h;
            const skull_curve = -0.0115 * (nx * nx) - 0.0045 * (ny * ny);
            const y_tilt = ly + (lx * side) * tilt;
            var v: Vertex = .{
                .pos = Vec3.init(cx + lx, cy + y_tilt, eye_z + skull_curve),
                .uv = .{ fu, fv },
                .outline_w = 0.0,
                .spec = 0.2,
            };
            qm.setBone1(&v, .head);
            sgrid[j][i] = try mesh.addVert(v);
        }
    }
    for (0..NV) |j| {
        for (0..NU) |i| {
            _ = try mesh.addQuad(.{
                .v = .{ sgrid[j][i], sgrid[j][i + 1], sgrid[j + 1][i + 1], sgrid[j + 1][i] },
                .region = .eye_sclera,
            });
        }
    }

    // 2. Large Expressive Concave Iris Bowl (bigger Yoimiya proportions, top arc hugged by bold upper lash!)
    const iris_rx = ew * 0.70;
    const iris_ry = eh * 0.98;
    const iris_cx = cx - side * 0.0012;
    const iris_cy = cy + eh * 0.05;
    const INU: usize = 8;
    const INV: usize = 8;
    var igrid: [INV + 1][INU + 1]u32 = undefined;
    for (0..INV + 1) |j| {
        const fv = @as(f32, @floatFromInt(j)) / @as(f32, INV);
        const ny = fv * 2.0 - 1.0;
        for (0..INU + 1) |i| {
            const fu = @as(f32, @floatFromInt(i)) / @as(f32, INU);
            const nx = fu * 2.0 - 1.0;
            const dx = nx * @sqrt(@max(0.0, 1.0 - 0.5 * ny * ny));
            const dy = ny * @sqrt(@max(0.0, 1.0 - 0.5 * nx * nx));
            const r2 = dx * dx + dy * dy;
            const lx = dx * iris_rx;
            const ly = dy * iris_ry;
            const rim_z = eye_z + 0.0020 - 0.0110 * ((lx / ew) * (lx / ew)) - 0.004 * ((ly / eh) * (ly / eh));
            const concave = -0.0016 * @max(0.0, 1.0 - r2);
            var v: Vertex = .{
                .pos = Vec3.init(iris_cx + lx, iris_cy + ly + (lx * side) * tilt * 0.5, rim_z + concave),
                .uv = .{ 0.5 + dx * 0.48, 0.5 - dy * 0.48 },
                .outline_w = 0.0,
                .spec = 0.9,
            };
            qm.setBone1(&v, .head);
            igrid[j][i] = try mesh.addVert(v);
        }
    }
    for (0..INV) |j| {
        for (0..INU) |i| {
            _ = try mesh.addQuad(.{
                .v = .{ igrid[j][i], igrid[j][i + 1], igrid[j + 1][i + 1], igrid[j + 1][i] },
                .region = .eye_iris,
            });
        }
    }

    // 3. Bold Sculpted 3D Upper Eyelash Ribbon (hugs right across top of iris + Yoimiya cat-eye wing!)
    const NL: usize = 12;
    var lash_lo: [NL + 1]u32 = undefined;
    var lash_hi: [NL + 1]u32 = undefined;
    for (0..NL + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, NL);
        const s_pos = -0.98 + t * 2.16; // -0.98 inner canthus -> +1.18 flared outer lash wing!
        const lx = side * s_pos * ew;
        // Arch hugs the upper iris smoothly and flares gracefully outward!
        const arch = @sin(std.math.clamp(t / 0.90, 0.0, 1.0) * std.math.pi);
        const wing_lift = smoothstep(0.76, 1.0, t) * 0.0036;
        const y_base = cy + eh * (0.04 + 0.78 * std.math.pow(f32, @max(arch, 0.0), 0.65)) + wing_lift + (lx * side) * tilt;
        // Bold Genshin upper lash thickness (widest above iris outer half, crisp taper at corners!)
        const thick = 0.0016 + 0.0048 * @sin(t * std.math.pi) * (0.65 + 0.55 * t);
        const z_arc = eye_z + 0.0044 - 0.0120 * (s_pos * s_pos);

        var v0: Vertex = .{ .pos = Vec3.init(cx + lx, y_base - thick * 0.45, z_arc + 0.0005), .outline_w = 0.0004 };
        var v1: Vertex = .{ .pos = Vec3.init(cx + lx, y_base + thick * 0.65, z_arc + 0.0028), .outline_w = 0.0005 };
        qm.setBone1(&v0, .head);
        qm.setBone1(&v1, .head);
        lash_lo[i] = try mesh.addVert(v0);
        lash_hi[i] = try mesh.addVert(v1);
    }
    if (side > 0) {
        try mesh.bridgeOpen(&lash_lo, &lash_hi, .eyelash);
    } else {
        var rl: [NL + 1]u32 = undefined;
        var rh: [NL + 1]u32 = undefined;
        for (0..NL + 1) |i| {
            rl[i] = lash_lo[NL - i];
            rh[i] = lash_hi[NL - i];
        }
        try mesh.bridgeOpen(&rl, &rh, .eyelash);
    }

    // Crisp subtle anime Double-Eyelid Crease (双眼皮线) 3.8mm above upper lash!
    const NC: usize = 8;
    var cr_lo: [NC + 1]u32 = undefined;
    var cr_hi: [NC + 1]u32 = undefined;
    for (0..NC + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, NC);
        const s_pos = -0.78 + t * 1.62;
        const lx = side * s_pos * ew;
        const arch = @sin(t * std.math.pi);
        const y_c = cy + eh * (0.58 + 0.56 * arch) + 0.0022 + (lx * side) * tilt;
        const z_c = eye_z + 0.0052 - 0.0118 * (s_pos * s_pos);
        const th = 0.00045 + 0.00045 * arch;
        var v0: Vertex = .{ .pos = Vec3.init(cx + lx, y_c - th, z_c), .outline_w = 0.0 };
        var v1: Vertex = .{ .pos = Vec3.init(cx + lx, y_c + th, z_c + 0.0002), .outline_w = 0.0 };
        qm.setBone1(&v0, .head);
        qm.setBone1(&v1, .head);
        cr_lo[i] = try mesh.addVert(v0);
        cr_hi[i] = try mesh.addVert(v1);
    }
    if (side > 0) {
        try mesh.bridgeOpen(&cr_lo, &cr_hi, .eyebrow);
    } else {
        var rl: [NC + 1]u32 = undefined;
        var rh: [NC + 1]u32 = undefined;
        for (0..NC + 1) |i| {
            rl[i] = cr_lo[NC - i];
            rh[i] = cr_hi[NC - i];
        }
        try mesh.bridgeOpen(&rl, &rh, .eyebrow);
    }

    // Delicate lower lash rim hugging bottom of sclera
    const NLL: usize = 6;
    var ll_lo: [NLL + 1]u32 = undefined;
    var ll_hi: [NLL + 1]u32 = undefined;
    for (0..NLL + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, NLL);
        const s_pos = -0.60 + t * 1.54;
        const lx = side * s_pos * ew;
        const dip = @sin(t * std.math.pi);
        const y_base = cy - eh * (0.48 + 0.36 * dip) + (lx * side) * tilt * 0.7;
        const thick = 0.0007 + 0.0009 * dip;
        const z_arc = eye_z + 0.0036 - 0.0115 * (s_pos * s_pos);
        var v0: Vertex = .{ .pos = Vec3.init(cx + lx, y_base - thick, z_arc), .outline_w = 0.0 };
        var v1: Vertex = .{ .pos = Vec3.init(cx + lx, y_base + thick * 0.35, z_arc + 0.0003), .outline_w = 0.0 };
        qm.setBone1(&v0, .head);
        qm.setBone1(&v1, .head);
        ll_lo[i] = try mesh.addVert(v0);
        ll_hi[i] = try mesh.addVert(v1);
    }
    if (side > 0) {
        try mesh.bridgeOpen(&ll_lo, &ll_hi, .eyelash);
    } else {
        var rl: [NLL + 1]u32 = undefined;
        var rh: [NLL + 1]u32 = undefined;
        for (0..NLL + 1) |i| {
            rl[i] = ll_lo[NLL - i];
            rh[i] = ll_hi[NLL - i];
        }
        try mesh.bridgeOpen(&rl, &rh, .eyelash);
    }

    // 4. Delicate Gently Arched Anime Eyebrow (warm golden-brown, visible softly through bangs!)
    const NB: usize = 8;
    var br_lo: [NB + 1]u32 = undefined;
    var br_hi: [NB + 1]u32 = undefined;
    for (0..NB + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, NB);
        const s_pos = -0.88 + t * 1.92;
        const lx = side * s_pos * (ew * 1.04);
        const arch = @sin(t * std.math.pi) * 0.0055 - t * 0.0018;
        const y_b = cy + eh * 1.78 + arch;
        const thick = 0.0009 + 0.0014 * (1.0 - 0.50 * t) * @sin(@min(t * 1.08 + 0.08, 1.0) * std.math.pi);
        const z_b = eye_z + 0.0085 - 0.0125 * (s_pos * s_pos);
        var v0: Vertex = .{ .pos = Vec3.init(cx + lx, y_b - thick * 0.5, z_b), .outline_w = 0.0 };
        var v1: Vertex = .{ .pos = Vec3.init(cx + lx, y_b + thick * 0.5, z_b + 0.0004), .outline_w = 0.0 };
        qm.setBone1(&v0, .head);
        qm.setBone1(&v1, .head);
        br_lo[i] = try mesh.addVert(v0);
        br_hi[i] = try mesh.addVert(v1);
    }
    if (side > 0) {
        try mesh.bridgeOpen(&br_lo, &br_hi, .eyebrow);
    } else {
        var rl: [NB + 1]u32 = undefined;
        var rh: [NB + 1]u32 = undefined;
        for (0..NB + 1) |i| {
            rl[i] = br_lo[NB - i];
            rh[i] = br_hi[NB - i];
        }
        try mesh.bridgeOpen(&rl, &rh, .eyebrow);
    }
}

fn shellVForY(sp: CharSpec, y: f32) f32 {
    const s = std.math.clamp((y - sp.headCenterY()) / (sp.head_h * 0.5), -0.98, 0.98);
    const phi = std.math.asin(s);
    return std.math.clamp((phi + std.math.pi * 0.46) / (std.math.pi * 0.95), 0.02, 0.98);
}

/// Adds a crisp delicate Genshin anime smile line + subtle anime nose-tip accent anchored to exact sculpted shell Z!
fn buildAnimeSmile(mesh: *QuadMesh, sp: CharSpec) !void {
    const NS: usize = 10;
    const my = sp.yMouth();
    const mw = sp.mouth_half_w * 0.92;
    const vm = shellVForY(sp, my);
    const mz = headShellPoint(sp, vm, 0.0).p.z + 0.0026;
    var lo: [NS + 1]u32 = undefined;
    var hi: [NS + 1]u32 = undefined;
    for (0..NS + 1) |i| {
        const s = (@as(f32, @floatFromInt(i)) / @as(f32, NS)) * 2.0 - 1.0; // -1..+1
        const x = s * mw;
        // Cheerful delicate Yoimiya smile arc (gentle dip at center, warm lift at corners!)
        const smile_y = my + 0.0028 * s * s - 0.0005 * (1.0 - s * s);
        const z = mz - 0.0046 * s * s;
        const th = 0.00045 + 0.00085 * (1.0 - s * s);
        var v0: Vertex = .{ .pos = Vec3.init(x, smile_y - th, z), .outline_w = 0.0, .spec = 0.3 };
        var v1: Vertex = .{ .pos = Vec3.init(x, smile_y + th * 0.8, z + 0.0002), .outline_w = 0.0, .spec = 0.3 };
        qm.setBone1(&v0, .head);
        qm.setBone1(&v1, .head);
        lo[i] = try mesh.addVert(v0);
        hi[i] = try mesh.addVert(v1);
    }
    try mesh.bridgeOpen(&lo, &hi, .lip);

    // Subtle delicate Genshin nose-tip shadow accent (tiny warm soft wedge right at the sculpted nose apex!)
    const ny = sp.yNose() + sp.nose_upturn * 0.25;
    const vn = shellVForY(sp, ny);
    const nz = headShellPoint(sp, vn, 0.0).p.z + 0.0010;
    var n0: Vertex = .{ .pos = Vec3.init(-0.0012, ny - 0.0014, nz - 0.0004), .outline_w = 0.0, .spec = 0.0 };
    var n1: Vertex = .{ .pos = Vec3.init(0.0012, ny - 0.0014, nz - 0.0004), .outline_w = 0.0, .spec = 0.0 };
    var n2: Vertex = .{ .pos = Vec3.init(0.0008, ny + 0.0020, nz + 0.0003), .outline_w = 0.0, .spec = 0.0 };
    var n3: Vertex = .{ .pos = Vec3.init(-0.0008, ny + 0.0020, nz + 0.0003), .outline_w = 0.0, .spec = 0.0 };
    qm.setBone1(&n0, .head);
    qm.setBone1(&n1, .head);
    qm.setBone1(&n2, .head);
    qm.setBone1(&n3, .head);
    const ni0 = try mesh.addVert(n0);
    const ni1 = try mesh.addVert(n1);
    const ni2 = try mesh.addVert(n2);
    const ni3 = try mesh.addVert(n3);
    _ = try mesh.addQuad(.{ .v = .{ ni0, ni1, ni2, ni3 }, .region = .lip });
}

pub fn buildHead(mesh: *QuadMesh, sp: CharSpec, neck_ring: [N]u32) !void {
    const vs = [_]f32{
        0.04, 0.10, 0.16, 0.21, 0.26, 0.31, 0.37, 0.43, 0.49, 0.55, 0.63, 0.74, 0.86, 0.95,
    };

    var rings: [vs.len][N]u32 = undefined;
    for (vs, 0..) |vv, ri| {
        for (0..N) |k| {
            const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, N));
            const cz = @cos(theta);
            const hp = headShellPoint(sp, vv, theta);
            var pos = hp.p;
            if (ri == 0) {
                const np = mesh.verts.items[neck_ring[k]].pos;
                const p1_y = headShellPoint(sp, vs[1], theta).p.y;
                // Smooth anatomical neck-to-jaw/occiput transition across sides & back while keeping front chin crisp
                // and guaranteeing strict vertical monotonicity (`np.y < rings[0].y < rings[1].y`) 360 deg around!
                const side_back = smoothstep(0.50, -0.30, cz);
                const blend_w = side_back * (0.36 + 0.12 * (1.0 - sp.stylize_anime));
                pos = pos.mul(1.0 - blend_w).add(np.mul(blend_w));
                const lo_y = @min(np.y + 0.005, p1_y - 0.006);
                const hi_y = @max(lo_y + 0.001, p1_y - 0.0045);
                pos.y = std.math.clamp(pos.y, lo_y, hi_y);
            }
            const sx_h = @sin(theta);
            const prof_mid = gauss(sx_h, 0.16) * @max(0.0, cz);
            const ant_groove = if (ri <= 1) smoothstep(-0.05, 0.40, cz) * (1.0 - prof_mid) else 0.0;
            const sil_w: f32 = if (ri <= 2 or @abs(sx_h) > 0.62 or cz < 0.0)
                (0.00145 * (1.0 - ant_groove) + 0.00016 * ant_groove)
            else
                0.0003;
            var v: Vertex = .{
                .pos = pos,
                .uv = hp.uv,
                .outline_w = sil_w,
                .spec = hp.nose_mask,
                .extra = hp.blush,
            };
            qm.setBone1(&v, .head);
            rings[ri][k] = try mesh.addVert(v);
        }
    }

    // Dedicated anatomical Submental Ring (`neck_ring` hyoid throat corner -> `submental_ring` mylohyoid floor -> `rings[0]` jawline):
    // Produces a crisp ~105-deg cervicomental angle in profile and even quad aspect ratios 360 deg around the neck-head junction!
    var submental_ring: [N]u32 = undefined;
    for (0..N) |k| {
        const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, N));
        const cz = @cos(theta);
        const front = @max(0.0, cz);
        const np = mesh.verts.items[neck_ring[k]].pos;
        const jp = mesh.verts.items[rings[0][k]].pos;
        const t_rad: f32 = 0.48 + 0.04 * front;
        const t_y: f32 = 0.50 + 0.22 * front;
        const spos = Vec3.init(
            np.x + (jp.x - np.x) * t_rad,
            np.y + (jp.y - np.y) * t_y + 0.0018 * front,
            np.z + (jp.z - np.z) * t_rad,
        );
        const sx_s = @sin(theta);
        const prof_mid_s = gauss(sx_s, 0.16) * front;
        const ant_groove_s = smoothstep(-0.05, 0.40, cz) * (1.0 - prof_mid_s);
        const sub_out = (0.00145 * (1.0 - prof_mid_s) + 0.00080 * prof_mid_s) * (1.0 - ant_groove_s) + 0.00016 * ant_groove_s;
        var sv: Vertex = .{
            .pos = spos,
            .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, N), spos.y / sp.height },
            .outline_w = sub_out,
            .spec = 0.0,
            .extra = 0.0,
        };
        qm.setBone2(&sv, .neck, 0.45, .head, 0.55);
        submental_ring[k] = try mesh.addVert(sv);
    }

    try mesh.bridgeClosed(&neck_ring, &submental_ring, .body_skin);
    try mesh.bridgeClosed(&submental_ring, &rings[0], .body_skin);

    var left_eye_quads: [4]u32 = undefined;
    var left_eye_n: usize = 0;
    var right_eye_quads: [4]u32 = undefined;
    var right_eye_n: usize = 0;
    var mouth_quads: [4]u32 = undefined;
    var mouth_n: usize = 0;
    var left_ear_quads: [4]u32 = undefined;
    var left_ear_n: usize = 0;
    var right_ear_quads: [4]u32 = undefined;
    var right_ear_n: usize = 0;

    for (0..vs.len - 1) |ri| {
        for (0..N) |k| {
            const nk = (k + 1) % N;
            const theta = (@as(f32, @floatFromInt(k)) + 0.5) * (std.math.tau / @as(f32, N));
            const reg: Region = if (@cos(theta) > -0.15 and ri >= 1 and ri <= 11) .face_skin else .body_skin;
            const qid = try mesh.addQuad(.{
                .v = .{ rings[ri][k], rings[ri][nk], rings[ri + 1][nk], rings[ri + 1][k] },
                .region = reg,
            });
            if ((ri == 6 or ri == 7) and (k == 1 or k == 2)) {
                left_eye_quads[left_eye_n] = qid;
                left_eye_n += 1;
            }
            if ((ri == 6 or ri == 7) and (k == 21 or k == 22)) {
                right_eye_quads[right_eye_n] = qid;
                right_eye_n += 1;
            }
            if ((ri == 2 or ri == 3) and (k == 23 or k == 0)) {
                mouth_quads[mouth_n] = qid;
                mouth_n += 1;
            }
            if ((ri == 4 or ri == 5) and (k == 5 or k == 6)) {
                left_ear_quads[left_ear_n] = qid;
                left_ear_n += 1;
            }
            if ((ri == 4 or ri == 5) and (k == 17 or k == 18)) {
                right_ear_quads[right_ear_n] = qid;
                right_ear_n += 1;
            }
        }
    }

    // 6x6 quad crown cap (watertight, zero pole pinching)
    var crown: [7][7]u32 = undefined;
    const top = rings[vs.len - 1];
    for (0..7) |i| crown[0][i] = top[i];
    for (1..7) |i| crown[i][6] = top[6 + i];
    for (1..7) |i| crown[6][6 - i] = top[12 + i];
    for (1..6) |i| crown[6 - i][0] = top[18 + i];
    const crown_y = sp.yCrown();
    for (1..6) |r| {
        const vr = @as(f32, @floatFromInt(r)) / 6.0;
        for (1..6) |c| {
            const uc = @as(f32, @floatFromInt(c)) / 6.0;
            const pb = mesh.verts.items[crown[0][c]].pos;
            const pt = mesh.verts.items[crown[6][c]].pos;
            const pl = mesh.verts.items[crown[r][0]].pos;
            const pr = mesh.verts.items[crown[r][6]].pos;
            const p00 = mesh.verts.items[crown[0][0]].pos;
            const p06 = mesh.verts.items[crown[0][6]].pos;
            const p60 = mesh.verts.items[crown[6][0]].pos;
            const p66 = mesh.verts.items[crown[6][6]].pos;
            var p = pb.mul(1 - vr).add(pt.mul(vr)).add(pl.mul(1 - uc)).add(pr.mul(uc))
                .sub(p00.mul((1 - uc) * (1 - vr)).add(p06.mul(uc * (1 - vr))).add(p60.mul((1 - uc) * vr)).add(p66.mul(uc * vr)));
            const du = uc * 2.0 - 1.0;
            const dv = vr * 2.0 - 1.0;
            const dome = @max(0.0, 1.0 - 0.55 * (du * du + dv * dv));
            p.y = p.y * (1.0 - 0.65 * dome) + crown_y * (0.65 * dome);
            var v: Vertex = .{ .pos = p, .uv = .{ 0.5, 1.0 }, .outline_w = 0.0016 };
            qm.setBone1(&v, .head);
            crown[r][c] = try mesh.addVert(v);
        }
    }
    for (0..6) |r| {
        for (0..6) |c| {
            _ = try mesh.addQuad(.{ .v = .{ crown[r][c], crown[r][c + 1], crown[r + 1][c + 1], crown[r + 1][c] }, .region = .body_skin });
        }
    }

    // Concentric mouth orbicularis oris topology (keep skin color clean — delicate smile ribbon draws the crisp anime line!)
    if (mouth_n == 4) {
        var mr1 = try mesh.insetPatch(&mouth_quads, 0.72, 0.0016, .face_skin, .face_skin, 0.0, false);
        mr1.deinit(mesh.gpa);
        var mr2 = try mesh.insetPatch(&mouth_quads, 0.56, 0.0008, .face_skin, .face_skin, 0.0, false);
        for (mr2.items) |vid| mesh.verts.items[vid].outline_w = 0.0;
        mr2.deinit(mesh.gpa);
    }

    // Sculpted Ears
    for ([2][]const u32{ left_ear_quads[0..left_ear_n], right_ear_quads[0..right_ear_n] }) |ear_qs| {
        if (ear_qs.len == 4) {
            var e1 = try mesh.insetPatch(ear_qs, 0.85, 0.009, .body_skin, .body_skin, 0.0, false);
            for (e1.items) |vid| {
                mesh.verts.items[vid].pos.z -= 0.0055;
                mesh.verts.items[vid].outline_w = 0.0014;
            }
            e1.deinit(mesh.gpa);
            var e2 = try mesh.insetPatch(ear_qs, 0.62, -0.0035, .body_skin, .body_skin, 0.1, false);
            e2.deinit(mesh.gpa);
        }
    }

    // Concentric Eye Orbital Loops (2 clean loops sculpting subtle shallow anime socket — closed socket behind curved sclera!)
    if (left_eye_n == 4 and right_eye_n == 4) {
        for ([2]*const [4]u32{ &left_eye_quads, &right_eye_quads }) |eqs| {
            var r1 = try mesh.insetPatch(eqs, 0.78, -0.0020, .face_skin, .face_skin, 0.0, false);
            for (r1.items) |vid| mesh.verts.items[vid].outline_w = 0.0;
            r1.deinit(mesh.gpa);
            var r2 = try mesh.insetPatch(eqs, 0.68, -0.0050, .face_skin, .face_skin, 0.0, false);
            for (r2.items) |vid| mesh.verts.items[vid].outline_w = 0.0;
            r2.deinit(mesh.gpa);
        }
    }

    // Attach 3D Multi-Layer Anatomical Eyes, Eyelashes, Over-Hair Eyebrows & Delicate Anime Smile!
    try buildEyeAndBrow(mesh, sp, 1.0);
    try buildEyeAndBrow(mesh, sp, -1.0);
    try buildAnimeSmile(mesh, sp);
}
