//! Osteology Module 4: Pectoral Girdle (S-Clavicle, Curved Scapula) & Upper Limb (Humerus, Ulna, Radius, 27-Bone Hand) (`bone_arm.zig`).
//! Pure-Zig procedural medical osteology — zero external meshes.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const bs = @import("sculpt.zig");
const anchors_mod = @import("../anchors.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;
const LandmarkAtlas = ansur.LandmarkAtlas;
const QuadMesh = qm.QuadMesh;
const AnatomyScene = sys.AnatomyScene;

// =============================================================================
// LOCAL-TO-WORLD ORTHONORMAL FRAME TRANSFORM FOR SDF EXTRACTION
// =============================================================================

const FrameXform = struct {
    atlas: *const LandmarkAtlas,
    bone: Bone,
    origin: Vec3,
    ux: Vec3,
    uy: Vec3,
    uz: Vec3,

    fn map(self: FrameXform, lp: Vec3) Vec3 {
        const bp = self.origin
            .add(self.ux.mul(lp.x))
            .add(self.uy.mul(lp.y))
            .add(self.uz.mul(lp.z));
        return self.atlas.pt(self.bone, bp);
    }

    fn needsFlip(self: FrameXform) bool {
        return self.ux.cross(self.uy).dot(self.uz) < 0.0;
    }
};

fn vLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

fn vLerp(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.mul(1.0 - t).add(b.mul(t));
}

// =============================================================================
// 1. S-CURVED CLAVICLE (Continuous C-infinity Analytical S-Curve SDF — Zero Lumps!)
// =============================================================================

const ClavicleCtx = struct {
    len: f32,
    k: f32,
    br: f32,
    sex: f32,
    stylize_anime: f32,
    s_amp_med: f32,
    s_amp_lat: f32,

    /// Smooth physiological clavicle S-curve centerline:
    /// x: 0 (sternal end seated in manubrium clavicular notch) -> len (acromial end flush with AC facet)
    /// y: superior (+Y)
    /// z: anterior (+Z)
    fn centerAt(self: ClavicleCtx, t: f32) Vec3 {
        const tc = std.math.clamp(t, 0.0, 1.0);
        const s1 = @sin(tc * std.math.pi);
        // Medial 2/3 boldly convex anteriorly (+Z) arching over Rib 1;
        // lateral 1/3 smoothly concave anteriorly (-Z) wrapping around coracoid and meeting acromion flush (ZERO hook-back kink!)
        const sex_bow = 0.88 + 0.22 * self.sex;
        const z_med = self.s_amp_med * s1 * (1.0 - 0.54 * tc);
        const z_lat = self.s_amp_lat * std.math.pow(f32, tc, 2.55) * (1.0 - tc) * 7.8;
        const z = (z_med - z_lat) * sex_bow;
        // Gentle superior arch over medial/mid shaft that smoothly levels off horizontally across lateral 1/3
        // so the AC end sits calm & flush with the acromion roof (ZERO ski-tip upturn!).
        const y = 0.0042 * self.k * s1 * (0.58 + 0.42 * tc) * (1.0 - 0.35 * self.stylize_anime);
        return Vec3.init(tc * self.len, y, z);
    }

    fn tangentAt(self: ClavicleCtx, t: f32) Vec3 {
        const eps: f32 = 0.004;
        const a = self.centerAt(@max(0.0, t - eps));
        const b = self.centerAt(@min(1.0, t + eps));
        const d = b.sub(a);
        return if (d.dot(d) > 1e-10) d.norm() else Vec3.init(1, 0, 0);
    }

    fn eval(self: ClavicleCtx, p: Vec3) f32 {
        const br = self.br;
        const sex_r = 0.90 + 0.18 * self.sex; // slimmer female shaft, heavier rugged male shaft

        // Exact closest curve parameter t via 3 fast damped Newton projections along monotonic X curve!
        var t = std.math.clamp(p.x / @max(self.len, 0.05), 0.0, 1.0);
        for (0..3) |_| {
            const c = self.centerAt(t);
            const tan = self.tangentAt(t);
            const proj = p.sub(c).dot(tan);
            t = std.math.clamp(t + proj / @max(self.len, 0.05), 0.0, 1.0);
        }

        const c = self.centerAt(t);
        const tan = self.tangentAt(t);
        const up = Vec3.init(0, 1, 0).sub(tan.mul(tan.y)).norm();
        const ant = up.cross(tan).norm(); // anterior-posterior perpendicular axis

        const rel = p.sub(c);
        const dt = rel.dot(tan); // nonzero only past t=0 or t=1 ends!
        const dv = rel.dot(up);
        const dw = rel.dot(ant);

        // Smooth C-infinity anatomical cross-section along clavicle:
        // - Sternal end (t -> 0): robust prismatic/bulbous knob seated deeply in manubrium notch
        // - Mid shaft (t ~ 0.35..0.58): sleek rounded-triangular shaft
        // - Lateral 1/3 (t -> 1): flattens superoinferiorly while broadening anteroposteriorly into flat acromial paddle!
        const st_w = std.math.pow(f32, @max(0.0, 1.0 - t / 0.25), 2.0);
        const lat_w = bs.smoothstep(0.54, 0.96, t);

        const ry = (0.0056 + 0.0056 * st_w - 0.0014 * lat_w) * br * sex_r; // superoinferior half-height
        const rz = (0.0063 + 0.0046 * st_w + 0.0056 * lat_w) * br * sex_r; // anteroposterior half-width
        const r_end = @min(ry, rz);

        // Exact ellipsoidal tube cross-section distance
        const k0 = @sqrt((dv / ry) * (dv / ry) + (dw / rz) * (dw / rz) + (dt / r_end) * (dt / r_end));
        var d: f32 = if (k0 < 1e-5) -r_end else blk: {
            const k1 = @sqrt((dv / (ry * ry)) * (dv / (ry * ry)) + (dw / (rz * rz)) * (dw / (rz * rz)) + (dt / (r_end * r_end)) * (dt / (r_end * r_end)));
            break :blk k0 * (k0 - 1.0) / @max(k1, 1e-6);
        };

        // Prismatic sternal head flare + crisp oblique saddle SC articular facet seating snugly into manubrium notch!
        const c_st = self.centerAt(0.010);
        const st_knob = bs.sdEllipsoid(p, c_st.add(Vec3.init(-0.0020 * br, 0.0014 * br, 0.0005 * br)), Vec3.init(0.0102, 0.0118, 0.0108).mul(br * sex_r));
        d = bs.smin(d, st_knob, 0.0038 * br);
        d = bs.smax(d, bs.sdPlane(p, Vec3.init(-0.0054 * br, 0, 0), Vec3.init(-0.92, -0.36, 0.14)), 0.0018 * br);

        // Broad flat acromial paddle aligned flush & level with acromion top plane (ZERO upturned corner!)
        const c_ac = self.centerAt(0.975);
        const ac_pad = bs.sdEllipsoid(p, c_ac.add(Vec3.init(0.0010 * br, -0.0007 * br, -0.0004 * br)), Vec3.init(0.0110, 0.0042 * sex_r, 0.0110 * sex_r).mul(br));
        d = bs.smin(d, ac_pad, 0.0032 * br);
        // Smooth flat-beveled oblique AC articular facet facing anteromedial acromion face cleanly (~1mm joint cleft)
        d = bs.smax(d, bs.sdPlane(p, Vec3.init(self.len + 0.0026 * br, 0, 0), Vec3.init(0.94, 0.08, -0.32)), 0.0016 * br);

        // Conoid tubercle & trapezoid line on posteroinferior surface of lateral 1/3 (right above coracoid!)
        const con_k = 0.78 + 0.34 * self.sex;
        const c_con = self.centerAt(0.75).add(Vec3.init(0, -0.0046 * br, -0.0062 * br));
        d = bs.smin(d, bs.sdEllipsoid(p, c_con, Vec3.init(0.0068, 0.0042, 0.0052).mul(br * con_k)), 0.0030 * br);

        // Subtle inferior subclavian groove along middle third
        const sg_a = self.centerAt(0.28).add(Vec3.init(0, -0.0074 * br * sex_r, 0));
        const sg_b = self.centerAt(0.60).add(Vec3.init(0, -0.0070 * br * sex_r, 0));
        d = bs.sdSub(d, bs.sdCapsule(p, sg_a, sg_b, 0.0028 * br), 0.0024 * br);

        return d;
    }
};

// =============================================================================
// 2. CURVED TRIANGULAR SCAPULA (Solid Rib-Conforming Curved Blade, Fossae,
//    Oblique Scapular Spine, Broad Overhanging Acromion, Concave Glenoid, Hooked Coracoid!)
// =============================================================================

const ScapulaCtx = struct {
    // Local frame:
    // +X = lateral (toward glenoid / acromion)
    // +Y = superior (inferior angle -> superior border)
    // +Z = posterior (outward from posterior ribcage)
    v_sup_med: Vec3,
    v_spine_med: Vec3,
    v_inf: Vec3,
    v_neck: Vec3,
    p_glenoid: Vec3,
    p_acro_root: Vec3,
    p_acro_mid: Vec3,
    p_acro_tip: Vec3,
    p_cor_base: Vec3,
    p_cor_knee: Vec3,
    p_cor_tip: Vec3,
    glen_dir: Vec3,
    k: f32,
    br: f32,
    sex: f32,
    curve_x: f32,
    curve_y: f32,

    const SpineGeom = struct {
        sp0: Vec3,
        sp_root_hi: Vec3,
        sp_root_lo: Vec3,
        sp1: Vec3,
        sp2: Vec3,
        sp_b_mid: Vec3,
        sp_b_lat: Vec3,
        delt_c: Vec3,
    };

    /// Single source of truth for scapular spine coordinates — shared between eval() and AABB!
    fn spineGeom(self: ScapulaCtx) SpineGeom {
        const k = self.k;
        const br = self.br;
        const crest_h = (0.94 + 0.22 * self.sex) * br;
        const sp_z0 = self.bladeSurfZ(self.v_spine_med.x + 0.005 * k, self.v_spine_med.y);
        // Smooth triangular root of scapular spine blending flush from medial border (deltoid/trapezius gliding triangle)
        const sp0 = Vec3.init(self.v_spine_med.x + 0.005 * k, self.v_spine_med.y, sp_z0 + 0.0020 * br);
        const sp_root_hi = Vec3.init(self.v_spine_med.x + 0.002 * k, self.v_spine_med.y + 0.013 * k, sp_z0 + 0.0012 * br);
        const sp_root_lo = Vec3.init(self.v_spine_med.x + 0.002 * k, self.v_spine_med.y - 0.014 * k, sp_z0 + 0.0012 * br);
        // Spine rises monotonically and cleanly from medial triangular root into acromial angle (crisp straight crest, ZERO mid-hump!)
        const sp1 = vLerp(sp0, self.p_acro_root, 0.54).add(Vec3.init(0.0, 0.0028 * k, 0.0138 * crest_h));
        const sp2 = self.p_acro_root;
        const sp_b_mid = Vec3.init(sp1.x, sp1.y - 0.003 * k, self.bladeSurfZ(sp1.x, sp1.y - 0.003 * k));
        const sp_b_lat = Vec3.init(self.v_neck.x - 0.009 * k, self.v_neck.y + 0.007 * k, self.bladeSurfZ(self.v_neck.x - 0.009 * k, self.v_neck.y + 0.007 * k));
        // Deltoid tubercle along inferior lip of mid-medial spine crest
        const delt_c = vLerp(sp0, sp1, 0.58).add(Vec3.init(0.0, -0.0054 * br, 0.0026 * br));
        return .{
            .sp0 = sp0,
            .sp_root_hi = sp_root_hi,
            .sp_root_lo = sp_root_lo,
            .sp1 = sp1,
            .sp2 = sp2,
            .sp_b_mid = sp_b_mid,
            .sp_b_lat = sp_b_lat,
            .delt_c = delt_c,
        };
    }

    /// Rib-conforming posterior arch Z surface of the scapular blade at local (x, y).
    fn bladeSurfZ(self: ScapulaCtx, x: f32, y: f32) f32 {
        // Organic posterior bow (+Z in middle) curving anteriorly (-Z) laterally & vertically around posterior-lateral ribcage,
        // creating the genuine concave anterior SUBSCAPULAR FOSSA hugging Ribs 2-7!
        const base_arch = 0.0135 * self.k - self.curve_x * (x * x) - self.curve_y * (y * y);
        // Broad gentle posterior concavity in the infraspinous fossa below the spine (keeps full cortical thickness!)
        const inf_cx = 0.50 * (self.v_inf.x + self.v_spine_med.x) + 0.020 * self.k;
        const inf_cy = 0.55 * self.v_inf.y + 0.45 * self.v_spine_med.y;
        const dx = (x - inf_cx) / (0.036 * self.k);
        const dy = (y - inf_cy) / (0.048 * self.k);
        const fossa_dimple = -0.0040 * self.br * @exp(-0.5 * (dx * dx + dy * dy));
        // Concave supraspinous fossa above the spine!
        const sup_cx = 0.48 * self.v_sup_med.x + 0.52 * self.v_neck.x;
        const sup_cy = 0.50 * self.v_sup_med.y + 0.50 * self.v_spine_med.y + 0.004 * self.k;
        const sdx = (x - sup_cx) / (0.032 * self.k);
        const sdy = (y - sup_cy) / (0.016 * self.k);
        const supra_dimple = -0.0030 * self.br * @exp(-0.5 * (sdx * sdx + sdy * sdy));
        return base_arch + fossa_dimple + supra_dimple;
    }

    fn eval(self: ScapulaCtx, p: Vec3) f32 {
        const br = self.br;
        const k = self.k;
        const sex_edge = 0.88 + 0.22 * self.sex;

        // --- 1. SOLID CURVED RIB-CONFORMING SCAPULAR BLADE (Organic Medial Bow + Thick Axillary Pillar!) ---
        const z_s = self.bladeSurfZ(p.x, p.y);
        const pb = Vec3.init(p.x, p.y, p.z - z_s);

        // Softened superior angle & rounded inferior apex eliminate harsh Dorito corners or "toe nub" at bottom!
        const v_sup_soft = self.v_sup_med.add(Vec3.init(0.003 * k, -0.004 * k, 0.0));
        const v_inf_soft = self.v_inf.add(Vec3.init(0.003 * k, 0.006 * k, 0.0));
        // Mid-medial bowed vertex breaks up straight-edge ruler silhouette along vertebral border!
        const v_med_bow = vLerp(v_inf_soft, self.v_spine_med, 0.50).add(Vec3.init(-0.0078 * k, 0.0, 0.0));
        // Bold straight-organic axillary pillar contour along lateral border supporting glenoid neck!
        const v_lat_mid = vLerp(v_inf_soft, self.v_neck, 0.46).add(Vec3.init(0.0008 * k, 0.0, 0.0));

        // 4 watertight winding-independent triangles forming organic curved anatomical scapula blade!
        const d_t0 = bs.sdTrianglePlate(pb, v_sup_soft, self.v_spine_med, self.v_neck, 0.0);
        const d_t1 = bs.sdTrianglePlate(pb, self.v_spine_med, v_med_bow, self.v_neck, 0.0);
        const d_t2 = bs.sdTrianglePlate(pb, v_med_bow, v_inf_soft, v_lat_mid, 0.0);
        const d_t3 = bs.sdTrianglePlate(pb, v_med_bow, v_lat_mid, self.v_neck, 0.0);
        const d_sheet = @min(@min(d_t0, d_t1), @min(d_t2, d_t3));

        // Solid base cortical plate (~7.6mm total thickness so even at 2.4mm voxel size it has ZERO pinholes!)
        const h_thick = 0.0038 * br;
        var blade = d_sheet - h_thick;

        // Broad, smoothly rounded U-shaped INFERIOR ANGLE (sculpted teres major tongue matching ZBrush reference — zero sharp cone!)
        const inf_pad = bs.sdEllipsoid(
            pb,
            v_inf_soft.add(Vec3.init(0.0042 * k, 0.0090 * k, 0.0005 * br)),
            Vec3.init(0.0155 * k, 0.0145 * k, 0.0056 * br * sex_edge),
        );
        blade = bs.smin(blade, inf_pad, 0.0120 * br);

        // Softly rounded SUPERIOR ANGLE curving gracefully into superior border
        const sup_pad = bs.sdEllipsoid(
            pb,
            v_sup_soft.add(Vec3.init(0.0082 * k, -0.0040 * k, 0.0)),
            Vec3.init(0.0135 * k, 0.0102 * k, 0.0048 * br * sex_edge),
        );
        blade = bs.smin(blade, sup_pad, 0.0090 * br);

        // Stout reinforced LATERAL (AXILLARY) BORDER pillar supporting glenoid neck + teres major/minor ridge!
        const ax_a = v_inf_soft.add(Vec3.init(0.0065 * br, 0.006 * k, 0.0010 * br));
        const ax_m = v_lat_mid.add(Vec3.init(0.0035 * br, 0.0, 0.0010 * br));
        const ax_b = self.v_neck.add(Vec3.init(-0.001 * br, -0.015 * k, -0.0008 * br));
        const lat_lo = bs.sdRoundCone(pb, ax_a, ax_m, 0.0064 * br * sex_edge, 0.0072 * br * sex_edge);
        const lat_hi = bs.sdRoundCone(pb, ax_m, ax_b, 0.0072 * br * sex_edge, 0.0092 * br * sex_edge);
        blade = bs.smin(blade, bs.smin(lat_lo, lat_hi, 0.0060 * br), 0.0070 * br);

        // Gently convex organic MEDIAL (VERTEBRAL) BORDER rim (continuous smooth curve from inferior angle to superior angle!)
        const med_lo1 = bs.sdRoundCone(pb, v_inf_soft.add(Vec3.init(-0.001 * k, 0.004 * k, 0.0004 * br)), v_med_bow, 0.0056 * br * sex_edge, 0.0050 * br * sex_edge);
        const med_lo2 = bs.sdRoundCone(pb, v_med_bow, self.v_spine_med, 0.0050 * br * sex_edge, 0.0052 * br * sex_edge);
        const med_hi = bs.sdRoundCone(pb, self.v_spine_med, v_sup_soft.add(Vec3.init(0.003 * k, -0.002 * k, 0.0004 * br)), 0.0052 * br * sex_edge, 0.0046 * br * sex_edge);
        const med_rim = bs.smin(med_lo1, bs.smin(med_lo2, med_hi, 0.0055 * br), 0.0055 * br);
        blade = bs.smin(blade, med_rim, 0.0065 * br);

        // Subtle superior border rim leading smoothly to suprascapular notch
        const sup_mid = vLerp(v_sup_soft, self.v_neck, 0.48).add(Vec3.init(0.0, 0.0015 * k, 0.0));
        const sup_rim = bs.sdRoundCone(pb, v_sup_soft.add(Vec3.init(0.005 * k, -0.001 * k, 0)), sup_mid, 0.0044 * br, 0.0038 * br);
        blade = bs.smin(blade, sup_rim, 0.0050 * br);

        // Crisp U-shaped SUPRASCAPULAR NOTCH carved cleanly into superior border just medial to coracoid base!
        const notch_c = vLerp(v_sup_soft, self.v_neck, 0.68).add(Vec3.init(0.0, 0.0038 * k, 0.0));
        const notch_cyl = bs.sdCapsule(pb, notch_c.add(Vec3.init(0, 0, -0.028 * k)), notch_c.add(Vec3.init(0, 0, 0.028 * k)), 0.0068 * br);
        blade = bs.sdSub(blade, notch_cyl, 0.0020 * br);

        // Broad smooth posterior basin relief in infraspinous & supraspinous fossae (strictly shallow on +Z face only, never perforating!)
        const inf_cx = 0.50 * (v_inf_soft.x + self.v_spine_med.x) + 0.020 * k;
        const inf_cy = 0.55 * v_inf_soft.y + 0.45 * self.v_spine_med.y;
        const inf_scoop = bs.sdEllipsoid(pb, Vec3.init(inf_cx, inf_cy, 0.0152 * br), Vec3.init(0.029 * k, 0.040 * k, 0.0128 * br));
        const sup_cx = 0.46 * v_sup_soft.x + 0.54 * self.v_neck.x;
        const sup_cy = 0.52 * v_sup_soft.y + 0.48 * self.v_spine_med.y + 0.003 * k;
        const sup_scoop = bs.sdEllipsoid(pb, Vec3.init(sup_cx, sup_cy, 0.0142 * br), Vec3.init(0.026 * k, 0.014 * k, 0.0114 * br));
        blade = bs.sdSub(blade, inf_scoop, 0.0064 * br);
        blade = bs.sdSub(blade, sup_scoop, 0.0046 * br);

        var d = blade;

        // --- 2. BOLD OBLIQUE SCAPULAR SPINE + TRIANGULAR MEDIAL ROOT + BROAD OVERHANGING ACROMION ROOF ---
        const sg = self.spineGeom();

        // Triangular smooth root of spine blending flush into vertebral border (trapezius aponeurosis gliding face!)
        const root_tri = bs.sdTrianglePlate(p, sg.sp_root_hi, sg.sp_root_lo, vLerp(sg.sp0, sg.sp1, 0.36), 0.0040 * br);

        // Solid continuous triangular spine shelf rising cleanly off the posterior curved blade (winding-independent!)
        const fin_a = bs.sdTrianglePlate(p, sg.sp0, sg.sp1, sg.sp_b_mid, 0.0052 * br);
        const fin_b = bs.sdTrianglePlate(p, sg.sp1, sg.sp2, sg.sp_b_lat, 0.0056 * br);
        const fin_c = bs.sdTrianglePlate(p, sg.sp_b_mid, sg.sp_b_lat, sg.sp1, 0.0052 * br);
        const spine_wall = bs.smin(root_tri, bs.smin(fin_a, bs.smin(fin_b, fin_c, 0.0042 * br), 0.0042 * br), 0.0056 * br);

        // Bold palpable subcutaneous CREST OF SCAPULAR SPINE (progressive flare + strong deltoid tubercle + seamless flow into acromial angle!)
        const crest_a = bs.sdFlatCapsule(p, sg.sp0, sg.sp1, Vec3.init(0, 1, 0.16), 0.0050 * br * sex_edge, 0.0096 * br * sex_edge, 0.0042 * br, 0.0066 * br);
        const crest_b = bs.sdFlatCapsule(p, sg.sp1, sg.sp2, Vec3.init(0, 1, 0.12), 0.0096 * br * sex_edge, 0.0124 * br * sex_edge, 0.0066 * br, 0.0062 * br);
        const delt_tub = bs.sdEllipsoid(p, sg.delt_c, Vec3.init(0.0140, 0.0068, 0.0060).mul(br * sex_edge));
        var spine = bs.smin(spine_wall, bs.smin(crest_a, crest_b, 0.0050 * br), 0.0052 * br);
        spine = bs.smin(spine, delt_tub, 0.0040 * br);

        // Broad, flat, smoothly arching ACROMION DOME sweeping from acromial angle forward & slightly downward over humeral head,
        // with a crisp anteromedial articular rim meeting the lateral clavicle AC facet flush (ZERO upturned wing/ski-tip!).
        const acro_angle_pt = self.p_acro_root.add(Vec3.init(0.0035 * br, -0.0006 * k, 0.0020 * br));
        const acro_a = bs.sdFlatCapsule(p, self.p_acro_root, self.p_acro_mid, Vec3.init(0, 1, 0.05), 0.0114 * br * sex_edge, 0.0126 * br * sex_edge, 0.0054 * br, 0.0047 * br);
        const acro_b = bs.sdFlatCapsule(p, self.p_acro_mid, self.p_acro_tip, Vec3.init(0, 1, 0.03), 0.0126 * br * sex_edge, 0.0112 * br * sex_edge, 0.0047 * br, 0.0044 * br);
        const acro_hood = bs.sdEllipsoid(
            p,
            vLerp(self.p_acro_mid, self.p_acro_tip, 0.46).add(Vec3.init(0.0, -0.0004 * br, -0.0008 * br)),
            Vec3.init(0.0124 * sex_edge, 0.0045 * sex_edge, 0.0144 * sex_edge).mul(br),
        );
        const acro_corner = bs.sdEllipsoid(p, acro_angle_pt, Vec3.init(0.0102, 0.0056, 0.0092).mul(br * sex_edge));
        var acromion = bs.smin(bs.smin(acro_a, acro_b, 0.0050 * br), acro_hood, 0.0048 * br);
        acromion = bs.smin(acromion, acro_corner, 0.0042 * br);
        // Subtle flat bevel on anteromedial acromial facet facing clavicle lateral end cleanly
        const ac_facet_pt = self.p_acro_tip.add(Vec3.init(-0.0088 * br, 0.0, -0.0042 * br));
        acromion = bs.smax(acromion, bs.sdPlane(p, ac_facet_pt, Vec3.init(-0.88, 0.05, -0.46)), 0.0020 * br);

        d = bs.smin(d, bs.smin(spine, acromion, 0.0054 * br), 0.0052 * br);

        // Carve clean SPINOGLENOID NOTCH arch between scapular neck and overhanging acromion root (without thinning spine bridge!)
        const sgn_a = self.p_glenoid.add(Vec3.init(-0.0125 * br, 0.001 * br, 0.0085 * br));
        const sgn_b = sgn_a.add(Vec3.init(0.0, 0.0135 * br, 0.004 * br));
        d = bs.sdSub(d, bs.sdCapsule(p, sgn_a, sgn_b, 0.0048 * br), 0.0022 * br);

        // --- 3. SCAPULAR NECK + CONCAVE PEAR-SHAPED GLENOID CAVITY (SOCKET) ---
        const neck_c = Vec3.init(self.v_neck.x, self.v_neck.y, self.bladeSurfZ(self.v_neck.x, self.v_neck.y));
        const neck_col = bs.sdRoundCone(p, neck_c, self.p_glenoid.sub(self.glen_dir.mul(0.005 * br)), 0.0114 * br, 0.0136 * br);
        const gf = bs.makeFrame(self.glen_dir, Vec3.init(0, 1, 0));
        const glen_lo = bs.sdEllipsoidFrame(p, self.p_glenoid.add(Vec3.init(0, -0.0038 * br, 0)), gf.ux, gf.uy, gf.uz, Vec3.init(0.0144, 0.0100, 0.0166).mul(br));
        const glen_hi = bs.sdEllipsoidFrame(p, self.p_glenoid.add(Vec3.init(0, 0.0070 * br, 0)), gf.ux, gf.uy, gf.uz, Vec3.init(0.0110, 0.0090, 0.0126).mul(br));
        const supra_t = bs.sdSphere(p, self.p_glenoid.add(Vec3.init(-0.002 * br, 0.0185 * br, 0)), 0.0052 * br * sex_edge);
        const infra_t = bs.sdSphere(p, self.p_glenoid.add(Vec3.init(-0.0035 * br, -0.0198 * br, 0.001 * br)), 0.0064 * br * sex_edge);
        var glenoid = bs.smin(neck_col, bs.smin(glen_lo, glen_hi, 0.005 * br), 0.0046 * br);
        glenoid = bs.smin(glenoid, bs.smin(supra_t, infra_t, 0.002 * br), 0.0036 * br);

        // Smooth deeply-carved concave oval GLENOID FOSSA facing humeral head!
        const cup_c = self.p_glenoid.add(self.glen_dir.mul(0.0134 * br));
        const cup = bs.sdEllipsoidFrame(p, cup_c, gf.ux, gf.uy, gf.uz, Vec3.init(0.0128, 0.0114, 0.0176).mul(br));
        glenoid = bs.sdSub(glenoid, cup, 0.0026 * br);
        d = bs.smin(d, glenoid, 0.0046 * br);

        // --- 4. BOLD HOOKED FINGER-LIKE CORACOID PROCESS (Crow's beak projecting anteriorly under clavicle!) ---
        const cor_stem = bs.sdRoundCone(p, self.p_cor_base, self.p_cor_knee, 0.0086 * br * sex_edge, 0.0076 * br * sex_edge);
        const cor_beak = bs.sdFlatCapsule(p, self.p_cor_knee, self.p_cor_tip, Vec3.init(0, 1, 0.2), 0.0078 * br * sex_edge, 0.0065 * br * sex_edge, 0.0060 * br * sex_edge, 0.0050 * br * sex_edge);
        const cor_tip_b = bs.sdEllipsoid(p, self.p_cor_tip, Vec3.init(0.0076, 0.0054, 0.0074).mul(br * sex_edge));
        const coracoid = bs.smin(bs.smin(cor_stem, cor_beak, 0.0036 * br), cor_tip_b, 0.0026 * br);
        d = bs.smin(d, coracoid, 0.0042 * br);

        return d;
    }
};

// =============================================================================
// 3. HUMERUS (Head, Tubercles, Crisp Bicipital Groove, Sleek Shaft, Deltoid Ridge,
//    Supracondylar Ridges, Epicondyles, Spool Trochlea, Capitulum, NON-PERFORATING Fossae!)
// =============================================================================

const HumerusCtx = struct {
    len: f32,
    k: f32,
    br: f32,
    sex: f32,
    real_w: f32,

    // +X = lateral, +Y = distal (0 = humeral head center, len = elbow axis), +Z = anterior
    fn eval(self: HumerusCtx, p: Vec3) f32 {
        const L = self.len;
        const br = self.br;
        const k = self.k;
        const rw = self.real_w;
        const sex_m = 0.90 + 0.22 * self.sex;

        // --- A. PROXIMAL EPIPHYSIS ---
        // Retroverted spherical humeral head (~25 deg medial-posterior facing glenoid cup!)
        const c_head = Vec3.init(-0.0094 * br, -0.0015 * k, -0.0028 * br);
        const head_ball = bs.sdEllipsoid(p, c_head, Vec3.init(0.0202, 0.0198, 0.0192).mul(br * (0.98 + 0.04 * rw)));
        const p_neck = Vec3.init(0.0010 * br, 0.022 * k, 0.0);
        const meta_neck = bs.sdRoundCone(p, c_head.add(Vec3.init(0.006 * br, 0.005 * k, 0.0)), p_neck, 0.0156 * br * rw, 0.0114 * br * rw);
        var prox = bs.smin(head_ball, meta_neck, 0.0044 * br);

        // Anatomical neck constriction groove separating spherical articular head from tubercles
        const neck_ax = Vec3.init(-0.72, -0.62, -0.31).norm();
        prox = bs.sdSub(prox, bs.sdTorus(p, c_head.add(neck_ax.mul(-0.0050 * br)), neck_ax, 0.0202 * br, 0.0034 * br), 0.0024 * br);

        // Bold sculpted GREATER TUBERCLE (lateral-superior-posterior) & LESSER TUBERCLE (anterior-medial)
        // + descending crests framing the intertubercular sulcus!
        const gt_a = Vec3.init(0.0128 * br, 0.0012 * k, -0.0034 * br);
        const gt_b = Vec3.init(0.0090 * br, 0.0210 * k, -0.0010 * br);
        const gt_crest = Vec3.init(0.0068 * br, 0.058 * k, 0.0048 * br);
        const greater_tub = bs.smin(
            bs.smin(
                bs.sdEllipsoid(p, gt_a, Vec3.init(0.0114, 0.0124, 0.0120).mul(br * rw)),
                bs.sdRoundCone(p, gt_a, gt_b, 0.0104 * br * rw, 0.0086 * br * rw),
                0.0042 * br,
            ),
            bs.sdRoundCone(p, gt_b, gt_crest, 0.0072 * br * rw, 0.0046 * br * rw),
            0.0052 * br,
        );
        const lt_a = Vec3.init(-0.0046 * br, 0.0082 * k, 0.0134 * br);
        const lt_crest = Vec3.init(-0.0028 * br, 0.048 * k, 0.0076 * br);
        const lesser_tub = bs.smin(
            bs.sdEllipsoid(p, lt_a, Vec3.init(0.0084, 0.0098, 0.0090).mul(br * rw)),
            bs.sdRoundCone(p, lt_a, lt_crest, 0.0064 * br * rw, 0.0040 * br * rw),
            0.0046 * br,
        );
        prox = bs.smin(prox, greater_tub, 0.0036 * br);
        prox = bs.smin(prox, lesser_tub, 0.0032 * br);

        // Crisp, unmistakable INTERTUBERCULAR (BICIPITAL) GROOVE descending between both tubercles!
        const bg_top = Vec3.init(0.0038 * br, -0.004 * k, 0.0134 * br);
        const bg_bot = Vec3.init(0.0014 * br, 0.058 * k, 0.0104 * br);
        prox = bs.sdSub(prox, bs.sdRoundCone(p, bg_top, bg_bot, 0.0058 * br, 0.0038 * br), 0.0020 * br);

        // --- B. SCULPTED CONTINUOUS SHAFT + DELTOID V-RIDGE + GRACEFUL SUPRACONDYLAR FLARE ---
        // Subtle organic physiological bow (eliminates mechanical ruler-straight tube!)
        const s0 = Vec3.init(0.0010 * br, 0.019 * k, 0.0);
        const s1 = Vec3.init(0.0014 * br, L * 0.38, -0.0014 * br);
        const s2 = Vec3.init(0.0002 * br, L * 0.72, -0.0018 * br);
        // Extend distal shaft ALL the way down to L - 0.007*k so the bony septum between olecranon & coronoid fossae is 100% solid!
        const s3 = Vec3.init(-0.0010 * br, L - 0.007 * k, 0.0004 * br);

        const sh_hi = bs.sdRoundCone(p, s0, s1, 0.0116 * br * rw, 0.0102 * br * rw);
        const sh_mid = bs.sdRoundCone(p, s1, s2, 0.0102 * br * rw, 0.0095 * br * rw);
        // Refined distal shaft flare (sleeker above L*0.72, solid AP septum ~15mm!)
        const sh_lo = bs.sdFlatCapsule(p, s2, s3, Vec3.init(0, 0, 1), 0.0096 * br * rw, 0.0160 * br, 0.0088 * br * rw, 0.0078 * br);
        var shaft = bs.smin(sh_hi, bs.smin(sh_mid, sh_lo, 0.0064 * br), 0.0064 * br);

        // Bold sculpted lateral DELTOID TUBEROSITY V-ridge (unmistakable in anterior & lateral views, zero abrupt lump!)
        const dt_a = Vec3.init(0.0056 * br * rw, L * 0.28, 0.0014 * br);
        const dt_m = Vec3.init(0.0064 * br * rw, L * 0.40, 0.0018 * br);
        const dt_b = Vec3.init(0.0042 * br * rw, L * 0.50, 0.0016 * br);
        const deltoid_hi = bs.sdFlatCapsule(p, dt_a, dt_m, Vec3.init(0, 0, 1), 0.0050 * br * sex_m * rw, 0.0058 * br * sex_m * rw, 0.0050 * br, 0.0052 * br);
        const deltoid_lo = bs.sdFlatCapsule(p, dt_m, dt_b, Vec3.init(0, 0, 1), 0.0058 * br * sex_m * rw, 0.0038 * br, 0.0052 * br, 0.0038 * br);
        shaft = bs.smin(shaft, bs.smin(deltoid_hi, deltoid_lo, 0.0050 * br), 0.0068 * br);

        // Subtle oblique posterior-lateral radial (spiral) groove
        const rg_a = Vec3.init(-0.003 * br, L * 0.38, -0.0120 * br * rw);
        const rg_b = Vec3.init(0.009 * br, L * 0.56, -0.0090 * br * rw);
        shaft = bs.sdSub(shaft, bs.sdCapsule(p, rg_a, rg_b, 0.0032 * br), 0.0042 * br);

        // Curved MEDIAL & LATERAL SUPRACONDYLAR RIDGES flaring gracefully in the distal quarter (no straight-ruler triangle!)
        const med_s_mid = Vec3.init(-0.0118 * br, L * 0.84, -0.0018 * br);
        const med_supra1 = bs.sdFlatCapsule(p, Vec3.init(-0.0062 * br, L * 0.72, -0.0012 * br), med_s_mid, Vec3.init(0, 0, 1), 0.0038 * br, 0.0046 * br, 0.0040 * br, 0.0046 * br);
        const med_supra2 = bs.sdFlatCapsule(p, med_s_mid, Vec3.init(-0.0272 * br, L - 0.0062 * k, -0.0032 * br), Vec3.init(0, 0, 1), 0.0046 * br, 0.0062 * br * sex_m, 0.0046 * br, 0.0052 * br);

        const lat_s_mid = Vec3.init(0.0118 * br, L * 0.82, -0.0010 * br);
        const lat_supra1 = bs.sdFlatCapsule(p, Vec3.init(0.0064 * br, L * 0.69, -0.0010 * br), lat_s_mid, Vec3.init(0, 0, 1), 0.0040 * br, 0.0050 * br, 0.0038 * br, 0.0044 * br);
        const lat_supra2 = bs.sdFlatCapsule(p, lat_s_mid, Vec3.init(0.0218 * br, L - 0.0072 * k, -0.0012 * br), Vec3.init(0, 0, 1), 0.0050 * br, 0.0056 * br * sex_m, 0.0044 * br, 0.0048 * br);

        const supra_ridges = bs.smin(bs.smin(med_supra1, med_supra2, 0.0042 * br), bs.smin(lat_supra1, lat_supra2, 0.0042 * br), 0.003 * br);
        shaft = bs.smin(shaft, supra_ridges, 0.0045 * br);

        var d = bs.smin(prox, shaft, 0.0055 * br);

        // --- C. DISTAL EPIPHYSIS (Prominent Medial Epicondyle, Spool Trochlea, Capitellum, Solid Fossae!) ---
        // Prominent, slightly posteriorly angled MEDIAL EPICONDYLE (common flexor origin + ulnar nerve sulcus behind!)
        const med_epi_core = bs.sdRoundCone(
            p,
            Vec3.init(-0.0175 * br, L - 0.0058 * k, -0.0015 * br),
            Vec3.init(-0.0308 * br * (0.94 + 0.09 * self.sex), L - 0.0062 * k, -0.0040 * br),
            0.0074 * br,
            0.0060 * br * sex_m,
        );
        const med_epi_tip = bs.sdEllipsoid(
            p,
            Vec3.init(-0.0302 * br * (0.94 + 0.09 * self.sex), L - 0.0064 * k, -0.0038 * br),
            Vec3.init(0.0078, 0.0072, 0.0068).mul(br * sex_m),
        );
        const med_epi = bs.smin(med_epi_core, med_epi_tip, 0.0032 * br);

        // Crisp LATERAL EPICONDYLE (common extensor origin, smaller & slightly more anterior than medial!)
        const lat_epi = bs.sdEllipsoid(
            p,
            Vec3.init(0.0226 * br, L - 0.0072 * k, -0.0008 * br),
            Vec3.init(0.0068, 0.0068, 0.0066).mul(br * sex_m),
        );

        // Solid supracondylar bridge connecting epicondyles and supporting fossae septum
        const cond_bar = bs.sdFlatCapsule(
            p,
            Vec3.init(-0.023 * br, L - 0.0055 * k, 0.0004 * br),
            Vec3.init(0.0195 * br, L - 0.0055 * k, 0.0010 * br),
            Vec3.init(0, 0, 1),
            0.0080 * br,
            0.0076 * br,
            0.0076 * br,
            0.0072 * br,
        );

        // Asymmetric hourglass/spool TROCHLEA (medial lip descends markedly lower -> true physiological carrying angle!)
        const troch_y = L + 0.0024 * k;
        const troch_z = 0.0038 * br;
        const troch_med_lip = bs.sdEllipsoid(p, Vec3.init(-0.0124 * br, troch_y + 0.0026 * k, troch_z), Vec3.init(0.0046, 0.0102, 0.0104).mul(br));
        const troch_lat_lip = bs.sdEllipsoid(p, Vec3.init(-0.0002 * br, troch_y + 0.0004 * k, troch_z), Vec3.init(0.0042, 0.0088, 0.0090).mul(br));
        const troch_core = bs.sdCapsule(p, Vec3.init(-0.0124 * br, troch_y + 0.0015 * k, troch_z), Vec3.init(-0.0002 * br, troch_y + 0.0002 * k, troch_z), 0.0068 * br);
        var trochlea = bs.smin(troch_core, bs.smin(troch_med_lip, troch_lat_lip, 0.0022 * br), 0.0024 * br);
        // Crisp oblique helical trochlear waist groove guiding the ulnar trochlear ridge!
        trochlea = bs.sdSub(trochlea, bs.sdTorus(p, Vec3.init(-0.0064 * br, troch_y + 0.0011 * k, troch_z), Vec3.init(1.0, -0.14, 0.08), 0.0104 * br, 0.0043 * br), 0.0013 * br);

        // Smooth hemispherical CAPITULUM (capitellum) on anterior-lateral distal aspect for radial head!
        const capitulum = bs.sdEllipsoid(p, Vec3.init(0.0116 * br, L + 0.0012 * k, 0.0056 * br), Vec3.init(0.0084, 0.0086, 0.0094).mul(br));

        var distal = bs.smin(cond_bar, bs.smin(med_epi, lat_epi, 0.0034 * br), 0.0040 * br);
        distal = bs.smin(distal, bs.smin(trochlea, capitulum, 0.0018 * br), 0.0030 * br);
        // Crisp CAPITELLOTROCHLEAR GROOVE separating trochlea from capitulum!
        distal = bs.sdSub(distal, bs.sdTorus(p, Vec3.init(0.0038 * br, L + 0.0012 * k, 0.0050 * br), Vec3.init(1, 0, 0), 0.0106 * br, 0.0031 * br), 0.0012 * br);
        // Subtle posterior SULCUS FOR ULNAR NERVE behind medial epicondyle
        distal = bs.sdSub(distal, bs.sdCapsule(p, Vec3.init(-0.0225 * br, L - 0.015 * k, -0.0105 * br), Vec3.init(-0.0245 * br, L + 0.002 * k, -0.0095 * br), 0.0034 * br), 0.0018 * br);

        d = bs.smin(d, distal, 0.0038 * br);

        // DEEP POSTERIOR OLECRANON FOSSA & ANTERIOR CORONOID/RADIAL FOSSAE —
        // Solid continuous shaft reaches L-7mm; posterior floor at z=-0.0016*br, anterior floor at z=+0.0048*br
        // -> >= 6.4mm intact bony septum (100% ZERO perforation, cleanly nests ulnar olecranon beak!)
        const olec_fossa = bs.sdEllipsoid(p, Vec3.init(-0.0034 * br, L - 0.0144 * k, -0.0110 * br), Vec3.init(0.0096, 0.0096, 0.0094).mul(br));
        const cor_fossa = bs.sdEllipsoid(p, Vec3.init(-0.0050 * br, L - 0.0124 * k, 0.0116 * br), Vec3.init(0.0072, 0.0068, 0.0068).mul(br));
        const rad_fossa = bs.sdEllipsoid(p, Vec3.init(0.0110 * br, L - 0.0122 * k, 0.0116 * br), Vec3.init(0.0062, 0.0060, 0.0064).mul(br));
        d = bs.sdSub(d, olec_fossa, 0.0014 * br);
        d = bs.sdSub(d, cor_fossa, 0.0013 * br);
        d = bs.sdSub(d, rad_fossa, 0.0013 * br);

        return d;
    }
};

// =============================================================================
// 4. ULNA (Crisp C-Wrench Olecranon, Trochlear Notch, Beak Coronoid, Radial Notch,
//    Triangular Shaft, Distal Ulnar Head & Dorsoulnar Styloid Process!)
// =============================================================================

const UlnaCtx = struct {
    len: f32,
    k: f32,
    br: f32,
    sex: f32,
    real_w: f32,

    // +X = lateral/dorsal-outer, +Y = distal, +Z = anterior/radial
    fn eval(self: UlnaCtx, p: Vec3) f32 {
        const L = self.len;
        const br = self.br;
        const k = self.k;
        const rw = self.real_w;
        const sex_m = 0.90 + 0.18 * self.sex;

        // --- A. PROXIMAL C-WRENCH EPIPHYSIS (Olecranon + Trochlear Notch + Coronoid + Radial Notch) ---
        // Calibrate olecranon beak anterior tip strictly behind humeral olecranon fossa floor (z_hum <= -0.0022*br)
        // so it nests snugly inside the olecranon fossa in bind extension with ZERO anterior bleed-through!
        const ol_top = Vec3.init(0.0, -0.0168 * k, -0.0118 * br);
        const ol_beak = Vec3.init(0.0, -0.0138 * k, -0.0086 * br);
        const ol_base = Vec3.init(0.0, 0.0145 * k, -0.0076 * br);
        const olec_back = bs.sdFlatCapsule(p, ol_top, ol_base, Vec3.init(1, 0, 0), 0.0086 * br * sex_m, 0.0094 * br, 0.0088 * br, 0.0080 * br);
        const olec_hood = bs.sdEllipsoid(p, vLerp(ol_top, ol_beak, 0.55), Vec3.init(0.0080, 0.0056, 0.0054).mul(br));
        const olec_tip = bs.sdSphere(p, ol_beak, 0.0032 * br);

        // Crisp anterior beak CORONOID PROCESS (snug inferior lip of trochlear C-wrench!)
        const cor_root = Vec3.init(0.0, 0.0132 * k, -0.0018 * br);
        const cor_tip = Vec3.init(0.0, 0.0114 * k, 0.0122 * br);
        const coronoid = bs.sdFlatCapsule(p, cor_root, cor_tip, Vec3.init(0, 1, 0), 0.0088 * br, 0.0058 * br, 0.0056 * br, 0.0038 * br);
        const u_tub = bs.sdEllipsoid(p, Vec3.init(-0.0005 * br, 0.0235 * k, 0.0054 * br), Vec3.init(0.0058, 0.0086, 0.0056).mul(br * sex_m * rw));

        var prox = bs.smin(olec_back, bs.smin(olec_hood, olec_tip, 0.0024 * br), 0.0028 * br);
        prox = bs.smin(prox, bs.smin(coronoid, u_tub, 0.0028 * br), 0.0034 * br);

        // Deeply carved smooth crescent TROCHLEAR NOTCH hugging humeral trochlea!
        const tn_a = Vec3.init(-0.018 * br, -0.0004 * k, 0.0048 * br);
        const tn_b = Vec3.init(0.018 * br, -0.0004 * k, 0.0048 * br);
        prox = bs.sdSub(prox, bs.sdCapsule(p, tn_a, tn_b, 0.0106 * br), 0.0018 * br);
        // Subtle guiding median trochlear ridge inside crescent notch
        const tr_ridge = bs.sdTorus(p, Vec3.init(0.0, -0.0004 * k, 0.0048 * br), Vec3.init(1, 0, 0), 0.0108 * br, 0.0018 * br);
        prox = bs.smin(prox, @max(tr_ridge, bs.sdPlane(p, Vec3.init(0, 0, 0.0025 * br), Vec3.init(0, 0, 1))), 0.0020 * br);

        // Crisp concave lateral RADIAL NOTCH cradling discoid radial head
        const rad_notch = bs.sdEllipsoid(p, Vec3.init(0.0114 * br, 0.0124 * k, 0.0046 * br), Vec3.init(0.0064, 0.0066, 0.0074).mul(br));
        prox = bs.sdSub(prox, rad_notch, 0.0018 * br);

        // --- B. TAPERING TRIANGULAR SHAFT (Subcutaneous Posterior Border + Interosseous Crest) ---
        const s0 = Vec3.init(0.0, 0.022 * k, -0.0025 * br);
        const s1 = Vec3.init(-0.0030 * br, L * 0.36, -0.0048 * br);
        const s2 = Vec3.init(-0.0018 * br, L * 0.72, -0.0028 * br);
        // Distinct slender distal ulnar neck right above ulnar head!
        const s3 = Vec3.init(0.0, L - 0.013 * k, 0.0);

        const sh0 = bs.sdRoundCone(p, s0, s1, 0.0084 * br * rw, 0.0069 * br * rw);
        const sh1 = bs.sdRoundCone(p, s1, s2, 0.0069 * br * rw, 0.0056 * br * rw);
        const sh2 = bs.sdRoundCone(p, s2, s3, 0.0056 * br * rw, 0.0046 * br * rw);
        var shaft = bs.smin(sh0, bs.smin(sh1, sh2, 0.005 * br), 0.005 * br);

        // Sharp interosseous border ridge facing the radius + palpable dorsal subcutaneous crest
        const ic_a = Vec3.init(0.0038 * br, L * 0.18, 0.0016 * br);
        const ic_b = Vec3.init(0.0020 * br, L * 0.76, 0.0016 * br);
        shaft = bs.smin(shaft, bs.sdFlatCapsule(p, ic_a, ic_b, Vec3.init(0, 0, 1), 0.0038 * br * rw, 0.0026 * br * rw, 0.0024 * br, 0.0019 * br), 0.0035 * br);

        var d = bs.smin(prox, shaft, 0.0042 * br);

        // --- C. DISTAL ULNAR HEAD + CRISP SLENDER DORSOULNAR ULNAR STYLOID PROCESS ---
        const head_c = Vec3.init(0.0, L - 0.0032 * k, 0.0);
        const u_head = bs.sdEllipsoid(p, head_c, Vec3.init(0.0068, 0.0064, 0.0072).mul(br));
        // Slight distal articular bevel facing TFCC disc
        const u_head_flat = bs.smax(u_head, bs.sdPlane(p, Vec3.init(0, L + 0.0022 * k, 0), Vec3.init(0, 1, 0)), 0.0016 * br);
        // True dorsoulnar (+X dorsal, -Z ulnar) styloid process: refined slender conical tip matching reference!
        const sty_a = Vec3.init(0.0024 * br, L - 0.0020 * k, -0.0042 * br);
        const sty_b = Vec3.init(0.0032 * br, L + 0.0082 * k, -0.0068 * br);
        const u_styloid = bs.sdRoundCone(p, sty_a, sty_b, 0.0030 * br, 0.0017 * br);
        // Crisp fovea notch separating ulnar head dome from styloid base
        var distal = bs.smin(u_head_flat, u_styloid, 0.0016 * br);
        distal = bs.sdSub(distal, bs.sdSphere(p, Vec3.init(0.0016 * br, L + 0.0048 * k, -0.0014 * br), 0.0029 * br), 0.0011 * br);
        d = bs.smin(d, distal, 0.0032 * br);

        return d;
    }
};

// =============================================================================
// 5. RADIUS (Discoid Button Radial Head + Concave Fovea, Neck, Tuberosity,
//    Laterally Bowed Shaft, Wide Cupped Wrist + Lister's Tubercle + Prominent Radial Styloid!)
// =============================================================================

const RadiusCtx = struct {
    len: f32,
    k: f32,
    br: f32,
    sex: f32,
    real_w: f32,

    // +X = dorsal (Lister's tubercle), +Y = distal, +Z = radial/thumb side (radial styloid)
    fn eval(self: RadiusCtx, p: Vec3) f32 {
        const L = self.len;
        const br = self.br;
        const k = self.k;
        const rw = self.real_w;
        const sex_m = 0.90 + 0.18 * self.sex;

        // --- A. PROXIMAL DISCOID BUTTON RADIAL HEAD + CONCAVE SUPERIOR FOVEA ---
        const head_disc = bs.sdEllipsoid(p, Vec3.init(0.0, 0.0046 * k, 0.0), Vec3.init(0.0098, 0.0049, 0.0098).mul(br));
        const head_collar = bs.sdTorus(p, Vec3.init(0.0, 0.0046 * k, 0.0), Vec3.init(0, 1, 0), 0.0070 * br, 0.0030 * br);
        var rad_head = bs.smin(head_disc, head_collar, 0.0016 * br);
        const fovea = bs.sdEllipsoid(p, Vec3.init(0.0, -0.0022 * k, 0.0), Vec3.init(0.0074, 0.0052, 0.0074).mul(br));
        rad_head = bs.sdSub(rad_head, fovea, 0.0014 * br);

        // Constricted cylindrical RADIAL NECK + smooth anatomical medial-anterior RADIAL TUBEROSITY
        const rad_neck = bs.sdRoundCone(p, Vec3.init(0.0, 0.0080 * k, 0.0), Vec3.init(0.0, 0.025 * k, 0.0), 0.0054 * br * rw, 0.0057 * br * rw);
        const rad_tub = bs.sdEllipsoid(p, Vec3.init(-0.0044 * br, 0.0275 * k, 0.0032 * br), Vec3.init(0.0052, 0.0096, 0.0056).mul(br * sex_m * rw));
        var prox = bs.smin(rad_head, rad_neck, 0.0020 * br);
        prox = bs.smin(prox, rad_tub, 0.0042 * br);

        // --- B. LATERALLY BOWED SHAFT (Crisp Open Interosseous Space!) ---
        const s0 = Vec3.init(0.0, 0.025 * k, 0.0);
        const s1 = Vec3.init(0.0056 * br, L * 0.36, 0.0034 * br);
        const s2 = Vec3.init(0.0064 * br, L * 0.65, 0.0040 * br);
        const s3 = Vec3.init(0.0008 * br, L - 0.017 * k, 0.0012 * br);

        const sh0 = bs.sdRoundCone(p, s0, s1, 0.0060 * br * rw, 0.0063 * br * rw);
        const sh1 = bs.sdRoundCone(p, s1, s2, 0.0063 * br * rw, 0.0070 * br * rw);
        const sh2 = bs.sdFlatCapsule(p, s2, s3, Vec3.init(1, 0, 0), 0.0071 * br * rw, 0.0122 * br * rw, 0.0064 * br * rw, 0.0079 * br * rw);
        var shaft = bs.smin(sh0, bs.smin(sh1, sh2, 0.006 * br), 0.006 * br);

        const ic_a = Vec3.init(0.0010 * br, L * 0.25, -0.0012 * br);
        const ic_b = Vec3.init(0.0014 * br, L * 0.78, -0.0016 * br);
        shaft = bs.smin(shaft, bs.sdFlatCapsule(p, ic_a, ic_b, Vec3.init(1, 0, 0), 0.0035 * br * rw, 0.0040 * br * rw, 0.0025 * br, 0.0030 * br), 0.0035 * br);

        var d = bs.smin(prox, shaft, 0.004 * br);

        // --- C. WIDE CUPPED DISTAL RADIUS + LISTER'S TUBERCLE + SLEEK RADIAL STYLOID ---
        const dist_flare = bs.sdEllipsoid(p, Vec3.init(0.0, L - 0.006 * k, 0.0010 * br), Vec3.init(0.0084, 0.0120, 0.0146).mul(br));
        // Sharp, iconic pyramidal RADIAL STYLOID extending ~8-10mm distal to ulnar styloid & embracing scaphoid!
        const sty_a = Vec3.init(0.0004 * br, L - 0.012 * k, 0.0098 * br);
        const sty_b = Vec3.init(0.0010 * br, L + 0.0108 * k, 0.0154 * br);
        const rad_styloid = bs.sdRoundCone(p, sty_a, sty_b, 0.0058 * br, 0.0021 * br);
        // Prominent dorsal LISTER'S TUBERCLE + subtle extensor tendon grooves on dorsal surface (+X)!
        const lister = bs.sdEllipsoid(p, Vec3.init(0.0086 * br, L - 0.0082 * k, 0.0024 * br), Vec3.init(0.0038, 0.0078, 0.0032).mul(br * sex_m));

        var distal = bs.smin(dist_flare, rad_styloid, 0.0026 * br);
        distal = bs.smin(distal, lister, 0.0020 * br);
        // Dorsal extensor tendon grooves flanking Lister's tubercle
        distal = bs.sdSub(distal, bs.sdCapsule(p, Vec3.init(0.0096 * br, L - 0.017 * k, -0.0028 * br), Vec3.init(0.0093 * br, L + 0.001 * k, -0.0024 * br), 0.0024 * br), 0.0018 * br);
        distal = bs.sdSub(distal, bs.sdCapsule(p, Vec3.init(0.0094 * br, L - 0.016 * k, 0.0076 * br), Vec3.init(0.0090 * br, L + 0.002 * k, 0.0080 * br), 0.0022 * br), 0.0018 * br);

        // Concave distal carpal articular cup (double facet cradling scaphoid & lunate!)
        const scaph_cup = bs.sdEllipsoid(p, Vec3.init(-0.0010 * br, L + 0.0082 * k, 0.0056 * br), Vec3.init(0.0072, 0.0076, 0.0080).mul(br));
        const lun_cup = bs.sdEllipsoid(p, Vec3.init(-0.0012 * br, L + 0.0068 * k, -0.0052 * br), Vec3.init(0.0072, 0.0074, 0.0074).mul(br));
        distal = bs.sdSub(distal, bs.smin(scaph_cup, lun_cup, 0.0020 * br), 0.0018 * br);
        // Medial ulnar notch articulating snugly with distal ulnar head
        const ulnar_notch = bs.sdEllipsoid(p, Vec3.init(0.0, L - 0.004 * k, -0.0154 * br), Vec3.init(0.0066, 0.0068, 0.0058).mul(br));
        distal = bs.sdSub(distal, ulnar_notch, 0.0016 * br);

        d = bs.smin(d, distal, 0.004 * br);
        return d;
    }
};

// =============================================================================
// 6. INDIVIDUAL CARPAL STONE SDF (8 Distinct Sculpted Cobblestone Carpals!)
// =============================================================================

const CarpalKind = enum {
    scaphoid,
    lunate,
    triquetrum,
    pisiform,
    trapezium,
    trapezoid,
    capitate,
    hamate,
};

const CarpalCtx = struct {
    kind: CarpalKind,
    rad: Vec3,
    scale: f32,

    // Local hand carpal frame: +X = radial (thumb), +Y = dorsal (back of hand), +Z = distal (toward fingers)
    fn eval(self: CarpalCtx, p: Vec3) f32 {
        const s = self.scale;
        const r = self.rad;
        return switch (self.kind) {
            .scaphoid => blk: {
                // Iconic oblique boat/peanut shape: convex proximal pole nesting in radial scaphoid fossa,
                // distinct waist, and bold palmar-radial scaphoid tubercle (radial wall of carpal tunnel!)
                const prox_pole = bs.sdEllipsoid(p, Vec3.init(-0.0020 * s, 0.0010 * s, -0.0026 * s), Vec3.init(0.0038, 0.0039, 0.0040).mul(s));
                const waist_bar = bs.sdRoundCone(p, Vec3.init(-0.0018 * s, 0.0008 * s, -0.0020 * s), Vec3.init(0.0024 * s, -0.0012 * s, 0.0024 * s), 0.0035 * s, 0.0036 * s);
                const tub = bs.sdEllipsoid(p, Vec3.init(0.0028 * s, -0.0040 * s, 0.0022 * s), Vec3.init(0.0028, 0.0031, 0.0028).mul(s));
                var d = bs.smin(prox_pole, waist_bar, 0.0016 * s);
                d = bs.smin(d, tub, 0.0015 * s);
                // Concave medial-distal facet cradling capitate head!
                d = bs.sdSub(d, bs.sdSphere(p, Vec3.init(-0.0062 * s, 0.0002 * s, 0.0044 * s), 0.0044 * s), 0.0010 * s);
                break :blk d;
            },
            .lunate => blk: {
                // True crescent moon wedge: smooth convex proximal dome mating radial lunate fossa,
                // deeply cupped distal concavity cradling the spherical head of the capitate!
                const body = bs.sdEllipsoid(p, Vec3.init(0, 0.0002 * s, -0.0006 * s), Vec3.init(r.x * 0.96, r.y * 0.96, r.z * 0.98));
                const dorsal_lip = bs.sdRoundBox(p, Vec3.init(0, 0.0003 * s, -0.0002 * s), r.mul(0.56), r.y * 0.34);
                const base = bs.smin(body, dorsal_lip, 0.0014 * s);
                const cap_cup = bs.sdSphere(p, Vec3.init(-0.0004 * s, 0.0, r.z * 1.18), r.z * 0.88);
                break :blk bs.sdSub(base, cap_cup, 0.0010 * s);
            },
            .triquetrum => blk: {
                // Crisp 3-sided pyramidal ulnar proximal stone tapering ulnarly & distally
                const pyr = bs.sdRoundCone(p, Vec3.init(0.0028 * s, 0.0004 * s, -0.0004 * s), Vec3.init(-0.0032 * s, -0.0004 * s, 0.0014 * s), 0.0043 * s, 0.0028 * s);
                const facet = bs.sdRoundBox(p, Vec3.init(0.0003 * s, 0.0005 * s, 0.0002 * s), Vec3.init(0.0031, 0.0028, 0.0030).mul(s), 0.0014 * s);
                break :blk bs.smin(pyr, facet, 0.0014 * s);
            },
            .pisiform => blk: {
                // Iconic ovoid pea-shaped sesamoid perched prominently on palmar aspect of triquetrum!
                break :blk bs.sdEllipsoid(p, Vec3{}, r.mul(0.92));
            },
            .trapezium => blk: {
                // Radial distal carpal with distinct saddle facet for MC1 base + bold palmar ridge (carpal tunnel wall!)
                const box = bs.sdRoundBox(p, Vec3{}, r.mul(0.58), r.y * 0.34);
                const ridge = bs.sdRoundCone(p, Vec3.init(0.0004 * s, -0.0020 * s, 0.0004 * s), Vec3.init(0.0010 * s, -0.0056 * s, 0.0012 * s), 0.0028 * s, 0.0020 * s);
                var d = bs.smin(box, ridge, 0.0014 * s);
                // Saddle groove on distolateral aspect seating 1st metacarpal!
                const saddle_cut = bs.sdCapsule(p, Vec3.init(0.0030 * s, -0.0044 * s, 0.0058 * s), Vec3.init(0.0036 * s, 0.0044 * s, 0.0058 * s), 0.0024 * s);
                d = bs.sdSub(d, saddle_cut, 0.0010 * s);
                break :blk d;
            },
            .trapezoid => blk: {
                // Compact boot/wedge stone broader dorsally, locking into V-notch of 2nd metacarpal base!
                const dorsal_b = bs.sdRoundBox(p, Vec3.init(0, 0.0005 * s, 0), r.mul(0.56), r.y * 0.34);
                const wedge = bs.sdRoundCone(p, Vec3.init(0, 0.0014 * s, 0), Vec3.init(0, -0.0020 * s, 0.0005 * s), r.x * 0.84, r.x * 0.62);
                break :blk bs.smin(dorsal_b, wedge, 0.0014 * s);
            },
            .capitate => blk: {
                // Largest central keystone carpal: spherical proximal head nesting deeply into lunate/scaphoid cup,
                // subtle waist neck, and broad boxy distal body supporting 3rd metacarpal base!
                const head = bs.sdEllipsoid(p, Vec3.init(0.0002 * s, 0.0003 * s, -0.0040 * s), Vec3.init(0.0041, 0.0041, 0.0045).mul(s));
                const neck = bs.sdRoundCone(p, Vec3.init(0, 0.0002 * s, -0.0024 * s), Vec3.init(0, 0.0002 * s, 0.0022 * s), 0.0035 * s, 0.0043 * s);
                const body = bs.sdRoundBox(p, Vec3.init(0, 0.0002 * s, 0.0028 * s), Vec3.init(0.0029, 0.0031, 0.0028).mul(s), 0.0016 * s);
                break :blk bs.smin(bs.smin(head, neck, 0.0014 * s), body, 0.0014 * s);
            },
            .hamate => blk: {
                // Wedge-shaped body supporting MC4 & MC5 + iconic curved palmar HOOK OF HAMATE (ulnar wall of carpal tunnel!)
                const wedge = bs.sdRoundCone(p, Vec3.init(0.0014 * s, 0.0006 * s, -0.0030 * s), Vec3.init(-0.0008 * s, 0.0003 * s, 0.0022 * s), 0.0035 * s, 0.0045 * s);
                const body = bs.sdRoundBox(p, Vec3.init(0, 0.0005 * s, 0.0008 * s), Vec3.init(0.0032, 0.0030, 0.0032).mul(s), 0.0016 * s);
                const hook_stem = bs.sdRoundCone(p, Vec3.init(0.0008 * s, -0.0015 * s, 0.0010 * s), Vec3.init(0.0020 * s, -0.0062 * s, 0.0018 * s), 0.0028 * s, 0.0021 * s);
                const hook_tip = bs.sdRoundCone(p, Vec3.init(0.0020 * s, -0.0062 * s, 0.0018 * s), Vec3.init(0.0042 * s, -0.0074 * s, 0.0024 * s), 0.0021 * s, 0.0018 * s);
                const hook = bs.smin(hook_stem, hook_tip, 0.0012 * s);
                break :blk bs.smin(bs.smin(wedge, body, 0.0015 * s), hook, 0.0014 * s);
            },
        };
    }
};

// =============================================================================
// 7. METACARPAL & PHALANX PARAMETRIC OSTEOLOGY PROFILES
// =============================================================================

const MetacarpalProfile = struct {
    r_shaft: f32,
    r_base: f32,
    r_head: f32,
    is_thumb: bool,
    digit_idx: u8 = 0, // 0=thumb, 1=index, 2=middle, 3=ring, 4=pinky

    fn eval(self: MetacarpalProfile, t: f32, theta: f32) [2]f32 {
        const c = @cos(theta);
        const s = @sin(theta);

        // Bold dumbbell epiphyses (broad square-cuboid interlocking base, slender prismatic shaft,
        // crisp subcapital neck waist, and sculpted bicondylar knuckle head!)
        const base_f = std.math.pow(f32, @max(0.0, 1.0 - t / 0.24), 1.65);
        const mid_waist = 1.0 - 0.14 * @sin(std.math.clamp((t - 0.14) / 0.64, 0.0, 1.0) * std.math.pi);
        const neck_pinch = 1.0 - 0.18 * @exp(-std.math.pow(f32, (t - 0.76) / 0.085, 2.0));
        const head_f = bs.smoothstep(0.76, 0.94, t);
        const tip_round = 1.0 - 0.12 * bs.smoothstep(0.92, 1.0, t);

        var ru = (self.r_shaft * mid_waist * neck_pinch) +
            (self.r_base * 1.06 - self.r_shaft * mid_waist) * base_f +
            (self.r_head * 1.02 - self.r_shaft * neck_pinch) * head_f;
        var rv = (self.r_shaft * 0.96 * mid_waist * neck_pinch) +
            (self.r_base * 1.02 - self.r_shaft * 0.96 * mid_waist) * base_f +
            (self.r_head * 1.18 - self.r_shaft * 0.96 * neck_pinch) * head_f;

        if (self.is_thumb) {
            // 1st metacarpal is notably broader & flatter dorsopalmarly with a wide saddle base & wide head!
            ru *= 1.18;
            rv *= 0.86;
        }

        // Squared cuboid base locking tightly with adjacent metacarpals & carpals;
        // subtle dorsal triangular ridge along distal half of shaft; collateral ligament pits on head flanks!
        const sq_base = 1.0 + 0.11 * base_f * @cos(4.0 * theta);
        const head_cond = 1.0 + 0.06 * head_f * @cos(2.0 * theta);
        // Subtle lateral collateral ligament tubercle on dorsal-side corners of knuckle head
        const dorsal_flat: f32 = if (s > 0.0)
            1.0 - 0.15 * (1.0 - head_f) * s * s
        else
            1.0 + 0.08 * (1.0 - head_f) * s * s;

        // Metacarpal head projects slightly palmarly so knuckle rolls smoothly in flexion;
        // subtle anatomical digit asymmetry: MC3 dorsal styloid boss & MC5 ulnar tuberosity!
        const u_shift: f32 = if (self.digit_idx == 4) -0.14 * self.r_base * base_f else if (self.digit_idx == 2) 0.08 * self.r_base * base_f else 0.0;
        const v_shift = -0.15 * self.r_head * head_f + (if (self.digit_idx == 2) 0.12 * self.r_base * base_f else 0.0);
        return .{ c * ru * sq_base * head_cond * tip_round + u_shift, s * rv * sq_base * dorsal_flat * tip_round + v_shift };
    }
};

const PhalanxKind = enum { proximal, middle, distal };

const PhalanxProfile = struct {
    r_shaft: f32,
    kind: PhalanxKind,
    is_thumb: bool,

    fn eval(self: PhalanxProfile, t: f32, theta: f32) [2]f32 {
        const c = @cos(theta);
        const s = @sin(theta);
        const c2 = c * c;
        const s2 = s * s;

        const base_f = std.math.pow(f32, @max(0.0, 1.0 - t / 0.25), 1.55);
        const head_f = bs.smoothstep(0.73, 0.93, t);
        const tip_round = 1.0 - 0.10 * bs.smoothstep(0.92, 1.0, t);

        var ru: f32 = self.r_shaft;
        var rv: f32 = self.r_shaft * 0.84;

        switch (self.kind) {
            .proximal, .middle => {
                // Iconic hourglass / dumbbell osteology matching dorsal 3D reference:
                // - Broad flared bicondylar-receiving BASE
                // - Slender waisted shaft (flat/concave palmarly for flexor tendons, rounded dorsally)
                // - Crisp subcapital neck pinch -> bold BICONDYLAR TROCHLEAR HEAD with central intercondylar groove!
                const base_w: f32 = if (self.kind == .proximal) 1.68 else 1.60;
                const base_d: f32 = if (self.kind == .proximal) 1.24 else 1.18;
                const head_w: f32 = if (self.kind == .proximal) 1.48 else 1.42;
                const head_d: f32 = if (self.kind == .proximal) 1.08 else 1.04;

                const waist = 1.0 - 0.16 * @sin(std.math.clamp((t - 0.10) / 0.72, 0.0, 1.0) * std.math.pi);
                const neck_pinch = 1.0 - 0.14 * @exp(-std.math.pow(f32, (t - 0.72) / 0.085, 2.0));
                const shaft_w = waist * neck_pinch;

                ru = self.r_shaft * (shaft_w + (base_w - shaft_w) * base_f + (head_w - shaft_w) * head_f);
                rv = self.r_shaft * (0.82 * shaft_w + (base_d - 0.82 * shaft_w) * base_f + (head_d - 0.82 * shaft_w) * head_f);

                // Sculpted bicondylar trochlea at distal head: lateral condyles bulge out while midline groove pinches in!
                const bicond_u = 1.0 + 0.15 * head_f * c2 + 0.07 * base_f * @cos(4.0 * theta);
                const troch_groove_v = 1.0 - 0.26 * head_f * s2;
                // Palmar surface of shaft is distinctly flattened/slightly scooped for flexor sheath
                const palmar_flat: f32 = if (s < 0.0) (0.72 + 0.16 * head_f) else 1.04;
                if (self.is_thumb) {
                    ru *= 1.14;
                    rv *= 0.94;
                }
                const v_shift = -0.08 * self.r_shaft * head_f;
                return .{ c * ru * bicond_u * tip_round, s * rv * troch_groove_v * palmar_flat * tip_round + v_shift };
            },
            .distal => {
                // Iconic distal phalanx: wide robust base -> sharply pinched narrow neck ->
                // unmistakable flared horseshoe spade UNGUAL TUFT (fingertip osteology)!
                const tuft_f = bs.smoothstep(0.60, 0.88, t);
                const waist = 1.0 - 0.30 * @exp(-std.math.pow(f32, (t - 0.46) / 0.16, 2.0));
                const base_w: f32 = if (self.is_thumb) 1.76 else 1.68;
                const tuft_w: f32 = if (self.is_thumb) 1.46 else 1.38;
                const tuft_round = 1.0 - 0.05 * bs.smoothstep(0.94, 1.0, t);

                ru = self.r_shaft * (waist + (base_w - waist) * base_f + (tuft_w - waist) * tuft_f);
                rv = self.r_shaft * (0.76 * waist + (1.16 - 0.76 * waist) * base_f + (0.60 - 0.76 * waist) * tuft_f);
                if (self.is_thumb) {
                    ru *= 1.16;
                    rv *= 0.90;
                }
                const spade_u = 1.0 + 0.08 * base_f * @cos(4.0 * theta);
                const palmar_flat: f32 = if (s < 0.0) 0.78 else 1.04;
                return .{ c * ru * spade_u * tuft_round, s * rv * palmar_flat * tuft_round };
            },
        }
    }
};

fn addHandBoneTube(
    mesh: *QuadMesh,
    atlas: *const LandmarkAtlas,
    b_hd: Bone,
    p0: Vec3,
    p1: Vec3,
    dors_ax: Vec3,
    bow_amt: f32,
    n_pts: usize,
    radial_segs: usize,
    ctx: anytype,
    comptime profFn: fn (@TypeOf(ctx), f32, f32) [2]f32,
) !void {
    var pts_buf: [24]Vec3 = undefined;
    std.debug.assert(n_pts <= 24);
    for (0..n_pts) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n_pts - 1));
        const bp = vLerp(p0, p1, t).add(dors_ax.mul(bow_amt * @sin(t * std.math.pi)));
        pts_buf[i] = atlas.pt(b_hd, bp);
    }
    const up_w = atlas.pt(b_hd, p0.add(dors_ax.mul(0.01))).sub(atlas.pt(b_hd, p0)).norm();
    try bs.addSculptedTube(mesh, pts_buf[0..n_pts], up_w, radial_segs, ctx, profFn, .bone);
}

// =============================================================================
// MAIN BILATERAL UPPER LIMB & PECTORAL GIRDLE BUILDER
// =============================================================================

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*anchors_mod.OsteoAnchors) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const br = k * (1.0 + 0.12 * sp.sex) * (1.0 - 0.10 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const real_w = 1.0 + 0.09 * (1.0 - sp.stylize_anime);
    const clav_c = std.math.clamp(sp.bone_params.clavicle_curve, 0.35, 1.85);
    const j = atlas.bind_joints;

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const b_cl: Bone = if (side > 0) .clavicle_l else .clavicle_r;
        const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
        const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
        const b_hd: Bone = if (side > 0) .hand_l else .hand_r;

        const sh = j[@intFromEnum(b_ua)];
        const el = j[@intFromEnum(b_fa)];
        const wr = j[@intFromEnum(b_hd)];

        // =====================================================================
        // 0. SHARED PECTORAL GIRDLE & GLENOHUMERAL MASTER ANCHORS
        //    (Locks SC notch, AC roof height, Glenoid cup, and Humeral Head into one closed kinematic assembly!)
        // =====================================================================
        // Exact sternum manubrium clavicular-notch coordinates (mirrors thorax.zig SternumCtx!)
        const st_scale = k * (1.0 + 0.14 * sp.sex) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50) * (0.88 + 0.14 * sp.sex);
        const p_clav_med = Vec3.init(
            side * (0.0204 * st_scale),
            sp.y_clavicle - 0.001 * k + (0.0004 - 0.0045 * sp.stylize_anime) * k,
            sp.sternumTopZ() + (0.0008 - 0.0045 * sp.stylize_anime) * k,
        );

        // Glenohumeral head center aligned beside Ribs 2-3 (~9-11mm subacromial clearance below calm level acromion dome!)
        const p_hum_prox = sh.add(Vec3.init(
            -side * (0.002 + 0.005 * sp.stylize_anime) * k,
            (-0.0150 + 0.0075 * sp.stylize_anime) * k,
            -0.002 * k,
        ));

        const h_vec = el.sub(p_hum_prox);
        const h_len = @max(vLen(h_vec), 0.12);
        const hy = h_vec.mul(1.0 / h_len);
        const hz = Vec3.init(0, 0, 1).sub(hy.mul(hy.z)).norm();
        const hx = hz.cross(hy).mul(side).norm();

        const hum_xform: FrameXform = .{
            .atlas = atlas,
            .bone = b_ua,
            .origin = p_hum_prox,
            .ux = hx,
            .uy = hy,
            .uz = hz,
        };
        const hum_ctx: HumerusCtx = .{ .len = h_len, .k = k, .br = br, .sex = sp.sex, .real_w = real_w };

        const hum_head_bind = p_hum_prox
            .add(hx.mul(-0.0094 * br))
            .add(hy.mul(-0.0015 * k))
            .add(hz.mul(-0.0028 * br));
        // Glenoid faces anterolaterally (~26-28 deg matching 30-35 deg scapular plane!) & cups humeral head tightly (~2mm cartilage space)!
        const glenoid_bind = hum_head_bind
            .add(hx.mul(-0.0190 * br))
            .add(Vec3.init(0.0, -0.0006 * k, -0.0090 * br));

        // Calm, settled ACROMION ROOF plane strictly ~9-11mm above top of humeral head (ZERO ski-tip upturn!)
        const hum_head_r = 0.0198 * br * (0.98 + 0.04 * real_w);
        const hum_head_top_y = hum_head_bind.y + hum_head_r;
        const y_acro_roof = hum_head_top_y + (0.0072 - 0.0018 * sp.stylize_anime) * k + 0.0044 * br;

        // =====================================================================
        // 1. S-CURVED CLAVICLE (Continuous Analytical S-Curve SDF)
        // =====================================================================
        // Seat AC joint right above medial-superior humeral head & completely level with acromion top plane!
        const p_ac_joint = Vec3.init(
            hum_head_bind.x + side * (0.0024 - 0.0035 * sp.stylize_anime) * br,
            y_acro_roof - 0.0004 * k,
            hum_head_bind.z + (0.0048 - 0.0030 * sp.stylize_anime) * br,
        );
        const cl_vec = p_ac_joint.sub(p_clav_med);
        const cl_len = @max(vLen(cl_vec), 0.05);
        const cl_ux = cl_vec.mul(1.0 / cl_len);
        const cl_uy = Vec3.init(0, 1, 0).sub(cl_ux.mul(cl_ux.y)).norm();
        var cl_uz = Vec3.init(0, 0, 1).sub(cl_ux.mul(cl_ux.z)).sub(cl_uy.mul(cl_uy.z));
        if (cl_uz.dot(cl_uz) < 1e-6) cl_uz = Vec3.init(0, 0, 1) else cl_uz = cl_uz.norm();
        if (cl_uz.z < 0.0) cl_uz = cl_uz.mul(-1.0);

        const cl_xform: FrameXform = .{
            .atlas = atlas,
            .bone = b_cl,
            .origin = p_clav_med,
            .ux = cl_ux,
            .uy = cl_uy,
            .uz = cl_uz,
        };
        const cl_ctx: ClavicleCtx = .{
            .len = cl_len,
            .k = k,
            .br = br,
            .sex = sp.sex,
            .stylize_anime = sp.stylize_anime,
            .s_amp_med = (0.023 - 0.011 * sp.stylize_anime) * k * clav_c, // bold convex-anterior medial 2/3 arch over Rib 1!
            .s_amp_lat = (0.016 - 0.007 * sp.stylize_anime) * k * clav_c, // smooth concave-anterior lateral 1/3 over coracoid!
        };
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-0.018 * br, -0.022 * br, -0.036 * k),
            Vec3.init(cl_len + 0.018 * br, 0.024 * br, 0.044 * k),
            40,
            16,
            20,
            cl_ctx,
            ClavicleCtx.eval,
            cl_xform,
            FrameXform.map,
            2,
            cl_xform.needsFlip(),
            .bone,
        );

        {
            var cl_pts: [7]Vec3 = undefined;
            var cl_ru: [7]f32 = undefined;
            var cl_rv: [7]f32 = undefined;
            for (0..7) |i| {
                const t = @as(f32, @floatFromInt(i)) / 6.0;
                cl_pts[i] = cl_xform.map(cl_ctx.centerAt(t));
                cl_ru[i] = (0.008 + 0.003 * @abs(t - 0.5)) * br;
                cl_rv[i] = 0.007 * br;
            }
            try bs.addBoneProxy(scene, "b_clavicle", &cl_pts, &cl_ru, &cl_rv, Vec3.init(0, 1, 0));
            if (anchors) |anc| {
                const si = anchors_mod.sideIdx(side);
                for (0..7) |ci| anc.clavicle_curve[si][ci] = cl_pts[ci];
            }
        }

        // =====================================================================
        // 2. CURVED TRIANGULAR SCAPULA (30-35 deg Scapular Plane Hugging Ribs 2-7!)
        // =====================================================================
        {
            // Seat superior angle flush behind Rib 2 (~T2 upper margin) and inferior angle flush behind Rib 7 (~T7),
            // conforming cleanly to thoracic kyphosis and the 30-35 deg scapular plane with ~3-5mm subscapular glide clearance!
            const v_sup_b = Vec3.init(
                side * (0.044 + 0.007 * sp.sex) * k * (1.0 - 0.06 * sp.stylize_anime),
                sp.y_clavicle + (0.013 - 0.007 * sp.stylize_anime) * k,
                -sp.chest_rz * (0.68 + 0.02 * sp.stylize_anime),
            );
            const v_inf_b = Vec3.init(
                side * (0.053 + 0.009 * sp.sex) * k * (1.0 - 0.06 * sp.stylize_anime),
                sp.y_underbust + 0.032 * k,
                -sp.chest_rz * (0.82 + 0.02 * sp.stylize_anime),
            );
            const v_neck_b = glenoid_bind.add(Vec3.init(-side * 0.014 * br, -0.003 * k, -0.010 * br));

            const sc_origin = v_sup_b.add(v_inf_b).add(v_neck_b).mul(1.0 / 3.0);
            const med_mid = vLerp(v_inf_b, v_sup_b, 0.54);
            const sc_x = v_neck_b.sub(med_mid).norm();
            const up_raw = v_sup_b.sub(v_inf_b);
            const sc_y = up_raw.sub(sc_x.mul(up_raw.dot(sc_x))).norm();
            var sc_z = sc_x.cross(sc_y).norm();
            if (sc_z.z > 0.0) sc_z = sc_z.mul(-1.0); // +sc_z = POSTERIOR (away from ribs!)

            const sc_xform: FrameXform = .{
                .atlas = atlas,
                .bone = b_cl,
                .origin = sc_origin,
                .ux = sc_x,
                .uy = sc_y,
                .uz = sc_z,
            };

            const toScLocal = struct {
                fn run(xf: FrameXform, bp: Vec3) Vec3 {
                    const d = bp.sub(xf.origin);
                    return Vec3.init(d.dot(xf.ux), d.dot(xf.uy), d.dot(xf.uz));
                }
            }.run;

            const l_sup = toScLocal(sc_xform, v_sup_b);
            const l_inf = toScLocal(sc_xform, v_inf_b);
            const l_neck = toScLocal(sc_xform, v_neck_b);
            // Root of scapular spine at T3 (~20.5% down medial border -> natural ~20 deg climb closing dorsal hollow cleanly!)
            const l_spine_med = vLerp(l_sup, l_inf, 0.205).add(Vec3.init(-0.0055 * k, 0.0, 0.0));
            const l_glen = toScLocal(sc_xform, glenoid_bind);

            // Calm, broad, gently down-cupped ACROMION DOME sweeping from scapular spine over humeral head
            // and kissing the lateral clavicle flush at AC joint (ZERO upturned ski-tip or protruding lateral ear!)
            const acro_root_b = Vec3.init(
                hum_head_bind.x - side * 0.005 * br,
                y_acro_roof - 0.0022 * k,
                hum_head_bind.z - 0.030 * br,
            );
            const acro_mid_b = Vec3.init(
                hum_head_bind.x + side * (0.0118 - 0.0045 * sp.stylize_anime) * br,
                y_acro_roof + 0.0002 * k,
                hum_head_bind.z - 0.009 * br,
            );
            const acro_tip_b = Vec3.init(
                p_ac_joint.x + side * (0.0114 - 0.0022 * sp.stylize_anime) * br,
                y_acro_roof - 0.0007 * k,
                p_ac_joint.z + 0.0006 * br,
            );

            // Bold hooked Coracoid Process projecting forward & laterally cleanly beneath lateral 1/3 clavicle concavity!
            const cor_k = 1.0 - 0.35 * sp.stylize_anime;
            const cor_base_b = glenoid_bind.add(Vec3.init(-side * 0.010 * br, 0.010 * k, 0.005 * br));
            const cor_knee_b = cor_base_b.add(Vec3.init(-side * 0.003 * br, 0.011 * k * cor_k, 0.014 * br * cor_k));
            const cor_tip_b = cor_knee_b.add(Vec3.init(side * 0.022 * br * cor_k, -0.010 * k * cor_k, 0.032 * br * cor_k));

            const glen_dir_w = hum_head_bind.sub(glenoid_bind).norm();
            const l_glen_dir = Vec3.init(glen_dir_w.dot(sc_x), glen_dir_w.dot(sc_y), glen_dir_w.dot(sc_z)).norm();

            const sc_ctx: ScapulaCtx = .{
                .v_sup_med = Vec3.init(l_sup.x, l_sup.y, 0),
                .v_spine_med = Vec3.init(l_spine_med.x, l_spine_med.y, 0),
                .v_inf = Vec3.init(l_inf.x, l_inf.y, 0),
                .v_neck = Vec3.init(l_neck.x, l_neck.y, 0),
                .p_glenoid = l_glen,
                .p_acro_root = toScLocal(sc_xform, acro_root_b),
                .p_acro_mid = toScLocal(sc_xform, acro_mid_b),
                .p_acro_tip = toScLocal(sc_xform, acro_tip_b),
                .p_cor_base = toScLocal(sc_xform, cor_base_b),
                .p_cor_knee = toScLocal(sc_xform, cor_knee_b),
                .p_cor_tip = toScLocal(sc_xform, cor_tip_b),
                .glen_dir = l_glen_dir,
                .k = k,
                .br = br,
                .sex = sp.sex,
                .curve_x = 2.15 / @max(k, 0.6),
                .curve_y = 0.88 / @max(k, 0.6),
            };

            // Include EVERY spine, deltoid-tubercle, and curved-blade surface extremum in AABB
            // so the scapular spine crest is NEVER clipped at the voxel grid boundary (ZERO dark holes!).
            const sg_bb = sc_ctx.spineGeom();
            const key_pts = [_]Vec3{
                Vec3.init(sc_ctx.v_sup_med.x, sc_ctx.v_sup_med.y, sc_ctx.bladeSurfZ(sc_ctx.v_sup_med.x, sc_ctx.v_sup_med.y)),
                Vec3.init(sc_ctx.v_spine_med.x, sc_ctx.v_spine_med.y, sc_ctx.bladeSurfZ(sc_ctx.v_spine_med.x, sc_ctx.v_spine_med.y)),
                Vec3.init(sc_ctx.v_inf.x, sc_ctx.v_inf.y, sc_ctx.bladeSurfZ(sc_ctx.v_inf.x, sc_ctx.v_inf.y)),
                Vec3.init(sc_ctx.v_neck.x, sc_ctx.v_neck.y, sc_ctx.bladeSurfZ(sc_ctx.v_neck.x, sc_ctx.v_neck.y)),
                Vec3.init(0.0, 0.0, sc_ctx.bladeSurfZ(0.0, 0.0)),
                sg_bb.sp0,
                sg_bb.sp_root_hi,
                sg_bb.sp_root_lo,
                sg_bb.sp1,
                sg_bb.sp2,
                sg_bb.sp_b_mid,
                sg_bb.sp_b_lat,
                sg_bb.delt_c,
                sc_ctx.p_glenoid,
                sc_ctx.p_acro_root,
                sc_ctx.p_acro_mid,
                sc_ctx.p_acro_tip,
                sc_ctx.p_cor_base,
                sc_ctx.p_cor_knee,
                sc_ctx.p_cor_tip,
            };
            var smin = Vec3.init(1e6, 1e6, 1e6);
            var smax = Vec3.init(-1e6, -1e6, -1e6);
            for (key_pts) |kp| {
                smin.x = @min(smin.x, kp.x);
                smin.y = @min(smin.y, kp.y);
                smin.z = @min(smin.z, kp.z);
                smax.x = @max(smax.x, kp.x);
                smax.y = @max(smax.y, kp.y);
                smax.z = @max(smax.z, kp.z);
            }
            // Generous padding + high 42x48x42 grid guarantees dz ~ 2.4mm with ZERO clipping & ZERO pinholes!
            const pad = Vec3.init(0.022 * br, 0.022 * br, 0.024 * br);
            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                smin.sub(pad),
                smax.add(pad),
                42,
                48,
                42,
                sc_ctx,
                ScapulaCtx.eval,
                sc_xform,
                FrameXform.map,
                2,
                sc_xform.needsFlip(),
                .bone,
            );

            // Skin-wrap proxies for Scapula
            {
                const p_sp_med_w = sc_xform.map(sc_ctx.v_spine_med);
                const p_sp_mid_w = sc_xform.map(sc_ctx.p_acro_root);
                const p_sp_tip_w = sc_xform.map(sc_ctx.p_acro_tip);
                const sp_pts = [_]Vec3{ p_sp_med_w, p_sp_mid_w, p_sp_tip_w };
                const sp_ru = [_]f32{ 0.008 * br, 0.011 * br, 0.013 * br };
                const sp_rv = [_]f32{ 0.006 * br, 0.007 * br, 0.006 * br };
                try bs.addBoneProxy(scene, "b_scapula_spine", &sp_pts, &sp_ru, &sp_rv, Vec3.init(0, 1, 0));

                const med_pts = [_]Vec3{ atlas.pt(b_cl, v_sup_b), p_sp_med_w, atlas.pt(b_cl, v_inf_b) };
                const med_ru = [_]f32{ 0.008 * br, 0.010 * br, 0.009 * br };
                const med_rv = [_]f32{ 0.006 * br, 0.006 * br, 0.006 * br };
                try bs.addBoneProxy(scene, "b_scapula_medial", &med_pts, &med_ru, &med_rv, Vec3.init(0, 0, -1));

                const lat_pts = [_]Vec3{ atlas.pt(b_cl, v_inf_b), atlas.pt(b_cl, v_neck_b), atlas.pt(b_cl, glenoid_bind) };
                const lat_ru = [_]f32{ 0.009 * br, 0.011 * br, 0.014 * br };
                const lat_rv = [_]f32{ 0.007 * br, 0.009 * br, 0.012 * br };
                try bs.addBoneProxy(scene, "b_scapula_lateral", &lat_pts, &lat_ru, &lat_rv, Vec3.init(0, 0, -1));

                // Export exact cortical Scapula anchors!
                if (anchors) |anc| {
                    const si = anchors_mod.sideIdx(side);
                    anc.scapula_spine[si][0] = p_sp_med_w;
                    anc.scapula_spine[si][1] = vLerp(p_sp_med_w, p_sp_mid_w, 0.55);
                    anc.scapula_spine[si][2] = p_sp_mid_w;
                    anc.scapula_spine[si][3] = sc_xform.map(sc_ctx.p_acro_mid);
                    anc.scapula_spine[si][4] = p_sp_tip_w;

                    const sup_w = atlas.pt(b_cl, v_sup_b);
                    const inf_w = atlas.pt(b_cl, v_inf_b);
                    anc.scapula_medial[si][0] = sup_w;
                    anc.scapula_medial[si][1] = p_sp_med_w;
                    anc.scapula_medial[si][2] = vLerp(p_sp_med_w, inf_w, 0.35);
                    anc.scapula_medial[si][3] = vLerp(p_sp_med_w, inf_w, 0.70);
                    anc.scapula_medial[si][4] = inf_w;

                    const gl_w = atlas.pt(b_cl, glenoid_bind);
                    const gl_sup_w = atlas.pt(b_cl, glenoid_bind.add(Vec3.init(0, 0.015 * br, 0)));
                    const gl_inf_w = atlas.pt(b_cl, glenoid_bind.add(Vec3.init(0, -0.016 * br, -0.002 * br)));
                    anc.glenoid_sup[si] = gl_sup_w;
                    anc.glenoid_inf[si] = gl_inf_w;
                    for (0..4) |li| {
                        const tf = @as(f32, @floatFromInt(li)) / 3.0;
                        anc.scapula_lateral[si][li] = vLerp(gl_inf_w, inf_w, tf);
                    }
                    anc.scapula_inf[si] = inf_w;
                    anc.acromion[si] = p_sp_tip_w;
                    anc.coracoid[si] = sc_xform.map(sc_ctx.p_cor_tip);
                    _ = gl_w;
                }
            }
        }

        // =====================================================================
        // 4. HUMERUS (High-res Local SDF: 28 x 68 x 28)
        // =====================================================================
        const v_arm_start = mesh.verts.items.len;
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-0.044 * br, -0.028 * k, -0.028 * br),
            Vec3.init(0.038 * br, h_len + 0.022 * k, 0.028 * br),
            28,
            68,
            28,
            hum_ctx,
            HumerusCtx.eval,
            hum_xform,
            FrameXform.map,
            2,
            hum_xform.needsFlip(),
            .bone,
        );

        {
            var hu_pts: [7]Vec3 = undefined;
            var hu_ru: [7]f32 = undefined;
            var hu_rv: [7]f32 = undefined;
            for (0..7) |i| {
                const t = @as(f32, @floatFromInt(i)) / 6.0;
                hu_pts[i] = hum_xform.map(Vec3.init(0, t * h_len, 0));
                const flare = @max(0.0, 1.0 - @sin(t * std.math.pi) * 1.15);
                hu_ru[i] = (0.011 + 0.013 * flare) * br;
                hu_rv[i] = (0.011 + 0.009 * flare) * br;
            }
            try bs.addBoneProxy(scene, "b_humerus", &hu_pts, &hu_ru, &hu_rv, Vec3.init(0, 0, 1));
            if (anchors) |anc| {
                const si = anchors_mod.sideIdx(side);
                anc.hum_head[si] = hum_xform.map(Vec3.init(-0.0094 * br, -0.0015 * k, -0.0028 * br));
                anc.hum_greater_tub[si] = hum_xform.map(Vec3.init(0.0155 * br, 0.004 * k, -0.004 * br));
                anc.hum_lesser_tub[si] = hum_xform.map(Vec3.init(-0.0042 * br, 0.0085 * k, 0.0165 * br));
                anc.bicipital_groove[si] = hum_xform.map(Vec3.init(0.0025 * br, 0.036 * k, 0.0125 * br));
                anc.deltoid_tub[si] = hum_xform.map(Vec3.init(0.0105 * br, h_len * 0.41, 0.002 * br));
                anc.hum_lat_supra[si] = hum_xform.map(Vec3.init(0.0155 * br, h_len * 0.78, -0.001 * br));
                anc.hum_med_epi[si] = hum_xform.map(Vec3.init(-0.0310 * br, h_len - 0.0062 * k, -0.0025 * br));
                anc.hum_lat_epi[si] = hum_xform.map(Vec3.init(0.0255 * br, h_len - 0.0075 * k, -0.0012 * br));
                for (0..5) |hi| {
                    const tf = 0.14 + 0.72 * (@as(f32, @floatFromInt(hi)) / 4.0);
                    anc.hum_shaft[si][hi] = hum_xform.map(Vec3.init(0, h_len * tf, 0));
                }
            }
        }

        // =====================================================================
        // 5. ULNA & RADIUS
        // =====================================================================
        const f_vec = wr.sub(el);
        const f_len = @max(vLen(f_vec), 0.12);
        const fy = f_vec.mul(1.0 / f_len);
        const fz = Vec3.init(0, 0, 1).sub(fy.mul(fy.z)).norm();
        const fx = fz.cross(fy).mul(side).norm();

        // --- 5A. ULNA (Snug distal radioulnar articulation + crisp C-wrench olecranon!) ---
        const ulna_prox_b = el
            .add(hx.mul(-0.0062 * br))
            .add(hy.mul(0.0025 * k))
            .add(hz.mul(0.0038 * br));
        const ulna_dist_b = wr
            .add(fx.mul(0.0012 * br))
            .add(fy.mul(-0.0048 * k))
            .add(fz.mul(-0.0114 * br));
        const u_vec = ulna_dist_b.sub(ulna_prox_b);
        const u_len = @max(vLen(u_vec), 0.12);
        const u_uy = u_vec.mul(1.0 / u_len);
        const u_uz = hz.sub(u_uy.mul(hz.dot(u_uy))).norm();
        const u_ux = u_uz.cross(u_uy).mul(side).norm();

        const ulna_xform: FrameXform = .{
            .atlas = atlas,
            .bone = b_fa,
            .origin = ulna_prox_b,
            .ux = u_ux,
            .uy = u_uy,
            .uz = u_uz,
        };
        const ulna_ctx: UlnaCtx = .{ .len = u_len, .k = k, .br = br, .sex = sp.sex, .real_w = real_w };

        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-0.018 * br, -0.027 * k, -0.024 * br),
            Vec3.init(0.019 * br, u_len + 0.017 * k, 0.022 * br),
            22,
            58,
            22,
            ulna_ctx,
            UlnaCtx.eval,
            ulna_xform,
            FrameXform.map,
            2,
            ulna_xform.needsFlip(),
            .bone,
        );

        {
            const u_pts = [_]Vec3{
                ulna_xform.map(Vec3.init(0, -0.015 * k, -0.010 * br)),
                ulna_xform.map(Vec3.init(-0.002 * br, u_len * 0.35, -0.004 * br)),
                ulna_xform.map(Vec3.init(-0.001 * br, u_len * 0.72, -0.002 * br)),
                ulna_xform.map(Vec3.init(0, u_len, 0)),
            };
            const u_ru = [_]f32{ 0.011 * br, 0.008 * br, 0.007 * br, 0.008 * br };
            try bs.addBoneProxy(scene, "b_ulna", &u_pts, &u_ru, &u_ru, Vec3.init(0, 0, 1));
            if (anchors) |anc| {
                const si = anchors_mod.sideIdx(side);
                anc.olecranon[si] = ulna_xform.map(Vec3.init(0.0, -0.0165 * k, -0.0145 * br));
                anc.ulna_coronoid[si] = ulna_xform.map(Vec3.init(-0.0005 * br, 0.0235 * k, 0.0095 * br));
                anc.ulnar_styloid[si] = ulna_xform.map(Vec3.init(0.0032 * br, u_len + 0.0072 * k, -0.0062 * br));
                for (0..5) |ui| {
                    const tf = 0.08 + 0.84 * (@as(f32, @floatFromInt(ui)) / 4.0);
                    anc.ulna_shaft[si][ui] = ulna_xform.map(Vec3.init(-0.0025 * br, u_len * tf, -0.0065 * br));
                }
            }
        }

        // --- 5B. RADIUS ---
        const rad_prox_b = el
            .add(hx.mul(0.0115 * br))
            .add(hy.mul(0.0116 * k))
            .add(hz.mul(0.0056 * br));
        const rad_dist_b = wr
            .add(fx.mul(0.0004 * br))
            .add(fy.mul(-0.0018 * k))
            .add(fz.mul(0.0068 * br));
        const r_vec = rad_dist_b.sub(rad_prox_b);
        const r_len = @max(vLen(r_vec), 0.12);
        const r_uy = r_vec.mul(1.0 / r_len);
        const r_uz = Vec3.init(0, 0, 1).sub(r_uy.mul(r_uy.z)).norm();
        const r_ux = r_uz.cross(r_uy).mul(side).norm();

        const rad_xform: FrameXform = .{
            .atlas = atlas,
            .bone = b_fa,
            .origin = rad_prox_b,
            .ux = r_ux,
            .uy = r_uy,
            .uz = r_uz,
        };
        const rad_ctx: RadiusCtx = .{ .len = r_len, .k = k, .br = br, .sex = sp.sex, .real_w = real_w };

        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-0.016 * br, -0.008 * k, -0.020 * br),
            Vec3.init(0.020 * br, r_len + 0.018 * k, 0.025 * br),
            22,
            58,
            22,
            rad_ctx,
            RadiusCtx.eval,
            rad_xform,
            FrameXform.map,
            2,
            rad_xform.needsFlip(),
            .bone,
        );

        {
            const r_pts = [_]Vec3{
                rad_xform.map(Vec3.init(0, 0.004 * k, 0)),
                rad_xform.map(Vec3.init(0.005 * br, r_len * 0.36, 0.003 * br)),
                rad_xform.map(Vec3.init(0.006 * br, r_len * 0.65, 0.004 * br)),
                rad_xform.map(Vec3.init(0, r_len, 0.004 * br)),
            };
            const r_ru = [_]f32{ 0.010 * br, 0.007 * br, 0.008 * br, 0.013 * br };
            const r_rv = [_]f32{ 0.010 * br, 0.007 * br, 0.008 * br, 0.009 * br };
            try bs.addBoneProxy(scene, "b_radius", &r_pts, &r_ru, &r_rv, Vec3.init(0, 0, 1));
            if (anchors) |anc| {
                const si = anchors_mod.sideIdx(side);
                anc.radial_tub[si] = rad_xform.map(Vec3.init(-0.0075 * br, 0.027 * k, 0.0065 * br));
                anc.radial_styloid[si] = rad_xform.map(Vec3.init(0.0010 * br, r_len + 0.0098 * k, 0.0155 * br));
                for (0..5) |ri| {
                    const tf = 0.12 + 0.78 * (@as(f32, @floatFromInt(ri)) / 4.0);
                    anc.radius_shaft[si][ri] = rad_xform.map(Vec3.init(0.0055 * br, r_len * tf, 0.0032 * br));
                }
            }
        }

        // Stamp Humerus + Ulna + Radius with exact arm_l / arm_r anatomical part ID!
        const arm_pid: u8 = @intFromEnum(if (side > 0) spec.AnatPart.arm_l else spec.AnatPart.arm_r);
        for (mesh.verts.items[v_arm_start..]) |*mv| {
            mv.bones[0] = arm_pid;
            mv.bones[1] = arm_pid;
        }

        // =====================================================================
        // 6. ARTICULATED 27-BONE HAND (Snug Radiocarpal Nesting + 8 Carpals + 5 MC + 14 Phalanges!)
        // =====================================================================
        const v_hand_start = mesh.verts.items.len;
        const h_dist = fy.add(Vec3.init(side * 0.14, -0.05, 0.08)).norm();
        const h_dors = Vec3.init(0, 0, 1).cross(h_dist).mul(side).norm();
        const h_rad = h_dist.cross(h_dors).mul(side).norm();

        // Scale hand bones cleanly inside the sculpted hand/finger skin envelope on ALL presets!
        const hsl = (sp.hand_len * (0.82 - 0.20 * sp.stylize_anime)) / 0.177;
        const hw = hsl * (0.82 - 0.18 * sp.stylize_anime + 0.08 * sp.sex);
        // Stronger bone epiphysis volume on realistic presets while keeping delicate anime hands inside skin!
        const hrob = 1.0 + 0.12 * (1.0 - sp.stylize_anime);
        const curl_k = 1.0 - 0.84 * sp.stylize_anime;

        const handPt = struct {
            fn run(origin: Vec3, ax_r: Vec3, ax_d: Vec3, ax_l: Vec3, cr: f32, cd: f32, cl: f32) Vec3 {
                return origin.add(ax_r.mul(cr)).add(ax_d.mul(cd)).add(ax_l.mul(cl));
            }
        }.run;

        // --- 6A. 8 INDIVIDUAL CARPAL STONES (Crisp Distinct Cobblestones + Clear Radiocarpal & Midcarpal Crevices!) ---
        const CarpalDef = struct {
            kind: CarpalKind,
            pos: [3]f32,
            rad: [3]f32,
            grid: usize,
        };
        const carpals = [8]CarpalDef{
            // Proximal row: Scaphoid, Lunate, Triquetrum form a crisp convex radiocarpal arch; Pisiform sits palmarly!
            .{ .kind = .scaphoid, .pos = .{ 0.0128, -0.0008, 0.0094 }, .rad = .{ 0.0060, 0.0050, 0.0062 }, .grid = 13 },
            .{ .kind = .lunate, .pos = .{ 0.0012, 0.0018, 0.0068 }, .rad = .{ 0.0054, 0.0047, 0.0048 }, .grid = 13 },
            .{ .kind = .triquetrum, .pos = .{ -0.0096, 0.0006, 0.0084 }, .rad = .{ 0.0054, 0.0047, 0.0048 }, .grid = 13 },
            .{ .kind = .pisiform, .pos = .{ -0.0118, -0.0072, 0.0090 }, .rad = .{ 0.0042, 0.0038, 0.0046 }, .grid = 11 },
            // Distal row: Trapezium, Trapezoid, Capitate (central keystone!), Hamate (with Hook of Hamate!)
            .{ .kind = .trapezium, .pos = .{ 0.0178, -0.0022, 0.0198 }, .rad = .{ 0.0056, 0.0050, 0.0054 }, .grid = 13 },
            .{ .kind = .trapezoid, .pos = .{ 0.0084, 0.0014, 0.0204 }, .rad = .{ 0.0045, 0.0044, 0.0044 }, .grid = 12 },
            .{ .kind = .capitate, .pos = .{ -0.0006, 0.0020, 0.0188 }, .rad = .{ 0.0054, 0.0052, 0.0082 }, .grid = 14 },
            .{ .kind = .hamate, .pos = .{ -0.0110, -0.0004, 0.0196 }, .rad = .{ 0.0054, 0.0050, 0.0058 }, .grid = 14 },
        };

        for (carpals) |cp| {
            const c_origin = handPt(wr, h_rad, h_dors, h_dist, cp.pos[0] * hw, cp.pos[1] * hw, cp.pos[2] * hsl);
            const c_xform: FrameXform = .{
                .atlas = atlas,
                .bone = b_hd,
                .origin = c_origin,
                .ux = h_rad,
                .uy = h_dors,
                .uz = h_dist,
            };
            const c_ctx: CarpalCtx = .{
                .kind = cp.kind,
                .rad = Vec3.init(cp.rad[0] * hw * hrob, cp.rad[1] * hw * hrob, cp.rad[2] * hsl * hrob),
                .scale = hw * hrob,
            };
            const half_ext = Vec3.init(
                cp.rad[0] * hw * hrob + 0.0042 * hw,
                cp.rad[1] * hw * hrob + (if (cp.kind == .hamate) 0.0088 * hw else 0.0044 * hw),
                cp.rad[2] * hsl * hrob + 0.0044 * hsl,
            );
            try bs.extractSdfMesh(
                mesh.gpa,
                mesh,
                Vec3.init(-half_ext.x, -half_ext.y, -half_ext.z),
                half_ext,
                cp.grid,
                cp.grid,
                cp.grid,
                c_ctx,
                CarpalCtx.eval,
                c_xform,
                FrameXform.map,
                2,
                c_xform.needsFlip(),
                .bone,
            );
        }

        // --- 6B. THUMB (Stout Saddle-Seated 1st MC + Proximal & Distal Phalanges in True Opposition!) ---
        {
            const th_base = handPt(wr, h_rad, h_dors, h_dist, 0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
            const th_mc_dir = h_rad.mul(0.50).add(h_dors.mul(-0.34 * curl_k)).add(h_dist.mul(0.796)).norm();
            const th_dors_raw = h_dors.mul(0.72).add(h_rad.mul(0.69));
            const th_dors = th_dors_raw.sub(th_mc_dir.mul(th_dors_raw.dot(th_mc_dir))).norm();
            const th_palm = th_dors.mul(-1.0);

            const l_mc1 = 0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime);
            const th_mcp = th_base.add(th_mc_dir.mul(l_mc1));
            const r_mc1 = 0.0046 * hw * hrob;
            const mc1_prof: MetacarpalProfile = .{
                .r_shaft = r_mc1,
                .r_base = r_mc1 * 1.62,
                .r_head = r_mc1 * 1.54,
                .is_thumb = true,
                .digit_idx = 0,
            };
            // Seat 1st MC saddle base snugly against trapezium with crisp ~0.8mm CMC & MCP clefts across all presets!
            const mc1_t0 = th_base.add(th_mc_dir.mul(0.0046 * hw * (1.0 - 0.65 * sp.stylize_anime)));
            const mc1_t1 = th_mcp.sub(th_mc_dir.mul(0.0024 * hw));
            try addHandBoneTube(mesh, atlas, b_hd, mc1_t0, mc1_t1, th_dors, 0.0018 * hsl, 16, 14, mc1_prof, MetacarpalProfile.eval);

            // Thumb Proximal Phalanx (tight ~0.8mm anatomical MCP & IP clefts!)
            const th_p_dir = th_mc_dir.mul(0.95).add(th_palm.mul(0.20 * curl_k)).add(h_rad.mul(-0.14)).norm();
            const th_p_joint0 = th_mcp.add(th_p_dir.mul(0.0038 * hsl));
            const th_p_joint1 = th_p_joint0.add(th_p_dir.mul(0.0275 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
            const th_p_dors = th_dors.sub(th_p_dir.mul(th_dors.dot(th_p_dir))).norm();
            const r_th_p = 0.0038 * hw * hrob;
            const th_p0 = th_mcp.add(th_p_dir.mul(0.0050 * hw));
            const th_p1 = th_p_joint1.sub(th_p_dir.mul(0.0016 * hw));
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                th_p0,
                th_p1,
                th_p_dors,
                0.0011 * hsl,
                14,
                12,
                PhalanxProfile{ .r_shaft = r_th_p, .kind = .proximal, .is_thumb = true },
                PhalanxProfile.eval,
            );

            // Thumb Distal Phalanx (iconic wide spade ungual tuft!)
            const th_d_dir = th_p_dir.mul(0.95).add(th_palm.mul(0.28 * curl_k)).norm();
            const th_d_joint0 = th_p_joint1.add(th_d_dir.mul(0.0032 * hsl));
            const th_d_joint1 = th_d_joint0.add(th_d_dir.mul(0.0195 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
            const th_d_dors = th_dors.sub(th_d_dir.mul(th_dors.dot(th_d_dir))).norm();
            const r_th_d = 0.0034 * hw * hrob;
            const th_d0 = th_p_joint1.add(th_d_dir.mul(0.0041 * hw));
            const th_d1 = th_d_joint1.sub(th_d_dir.mul(0.0012 * hw));
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                th_d0,
                th_d1,
                th_d_dors,
                0.0005 * hsl,
                12,
                12,
                PhalanxProfile{ .r_shaft = r_th_d, .kind = .distal, .is_thumb = true },
                PhalanxProfile.eval,
            );

            const th_proxy = [_]Vec3{
                atlas.pt(b_hd, th_base),
                atlas.pt(b_hd, th_mcp),
                atlas.pt(b_hd, th_p_joint1),
                atlas.pt(b_hd, th_d_joint1),
            };
            const th_r = [_]f32{ 0.008 * hw, 0.007 * hw, 0.006 * hw, 0.005 * hw };
            try bs.addBoneProxy(scene, "b_hand_ray", &th_proxy, &th_r, &th_r, Vec3.init(0, 0, 1));
        }

        // --- 6C. DIGITS 2–5 (Index, Middle, Ring, Pinky — Interlocking Bases & Crisp Bicondylar Joints!) ---
        const FingerSpec = struct {
            mc_base: [3]f32,
            mc_head: [3]f32,
            r_mc: f32,
            len_p: f32,
            len_m: f32,
            len_d: f32,
            r_p: f32,
            splay: f32,
            flex_mcp: f32,
            flex_pip: f32,
            flex_dip: f32,
        };
        const fingers = [4]FingerSpec{
            .{
                .mc_base = .{ 0.0092, 0.0006, 0.0258 },
                .mc_head = .{ 0.0182, 0.0004, 0.0865 },
                .r_mc = 0.0036,
                .len_p = 0.0365,
                .len_m = 0.0220,
                .len_d = 0.0155,
                .r_p = 0.0033,
                .splay = 0.07,
                .flex_mcp = 0.16,
                .flex_pip = 0.24,
                .flex_dip = 0.14,
            },
            .{
                .mc_base = .{ -0.0002, 0.0020, 0.0262 },
                .mc_head = .{ 0.0042, 0.0024, 0.0888 },
                .r_mc = 0.0037,
                .len_p = 0.0410,
                .len_m = 0.0255,
                .len_d = 0.0165,
                .r_p = 0.0034,
                .splay = 0.01,
                .flex_mcp = 0.21,
                .flex_pip = 0.28,
                .flex_dip = 0.17,
            },
            .{
                .mc_base = .{ -0.0082, 0.0008, 0.0260 },
                .mc_head = .{ -0.0090, 0.0004, 0.0820 },
                .r_mc = 0.0034,
                .len_p = 0.0375,
                .len_m = 0.0235,
                .len_d = 0.0160,
                .r_p = 0.0031,
                .splay = -0.05,
                .flex_mcp = 0.26,
                .flex_pip = 0.33,
                .flex_dip = 0.20,
            },
            .{
                .mc_base = .{ -0.0150, -0.0014, 0.0252 },
                .mc_head = .{ -0.0208, -0.0026, 0.0758 },
                .r_mc = 0.0032,
                .len_p = 0.0295,
                .len_m = 0.0176,
                .len_d = 0.0148,
                .r_p = 0.0028,
                .splay = -0.11,
                .flex_mcp = 0.31,
                .flex_pip = 0.38,
                .flex_dip = 0.23,
            },
        };

        for (fingers, 0..) |f, fi| {
            const mc0 = handPt(wr, h_rad, h_dors, h_dist, f.mc_base[0] * hw, f.mc_base[1] * hw, f.mc_base[2] * hsl);
            const mc1 = handPt(wr, h_rad, h_dors, h_dist, f.mc_head[0] * hw, f.mc_head[1] * hw, f.mc_head[2] * hsl);
            const mc_dir = mc1.sub(mc0).norm();
            const mc_dors = h_dors.sub(mc_dir.mul(h_dors.dot(mc_dir))).norm();

            const r_mc_s = f.r_mc * hw * hrob;
            const r_mc_b = r_mc_s * 1.76;
            const r_mc_h = r_mc_s * 1.80;
            const mc_prof: MetacarpalProfile = .{
                .r_shaft = r_mc_s,
                .r_base = r_mc_b,
                .r_head = r_mc_h,
                .is_thumb = false,
                .digit_idx = @intCast(fi + 1),
            };
            // Seat cuboid base cleanly against distal carpal row (~0.8mm CMC cleft) & crisp MCP cleft!
            const mc_t0 = mc0.add(mc_dir.mul(0.76 * r_mc_b));
            const mc_t1 = mc1.sub(mc_dir.mul(0.42 * r_mc_h));
            try addHandBoneTube(mesh, atlas, b_hd, mc_t0, mc_t1, mc_dors, 0.0025 * hsl, 16, 14, mc_prof, MetacarpalProfile.eval);

            const f_base_dir = h_dist.add(h_rad.mul(f.splay)).norm();
            const f_dors0 = h_dors.sub(f_base_dir.mul(h_dors.dot(f_base_dir))).norm();

            const rotPalmar = struct {
                fn run(fwd: Vec3, dors: Vec3, ang: f32) Vec3 {
                    return fwd.mul(@cos(ang)).add(dors.mul(-@sin(ang))).norm();
                }
            }.run;

            // Exact joint center chain (preserves overall finger lengths 1:1 while keeping snug ~0.8mm joint clefts!)
            const a1 = f.flex_mcp * curl_k;
            const p_dir = rotPalmar(f_base_dir, f_dors0, a1);
            const p_dors = f_dors0.sub(p_dir.mul(f_dors0.dot(p_dir))).norm();
            const j_pip = mc1.add(p_dir.mul((f.len_p + 0.0044) * hsl));
            const r_p_s = f.r_p * hw * hrob;
            const p0 = mc1.add(p_dir.mul(0.22 * r_mc_h + 0.88 * r_p_s + 0.0005 * hw));
            const p1 = j_pip.sub(p_dir.mul(0.76 * r_p_s + 0.0003 * hw));
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                p0,
                p1,
                p_dors,
                0.0013 * hsl,
                14,
                12,
                PhalanxProfile{ .r_shaft = r_p_s, .kind = .proximal, .is_thumb = false },
                PhalanxProfile.eval,
            );

            const a2 = a1 + f.flex_pip * curl_k;
            const m_dir = rotPalmar(f_base_dir, f_dors0, a2);
            const m_dors = f_dors0.sub(m_dir.mul(f_dors0.dot(m_dir))).norm();
            const j_dip = j_pip.add(m_dir.mul((f.len_m + 0.0034) * hsl));
            const r_m_s = f.r_p * 0.86 * hw * hrob;
            const m0 = j_pip.add(m_dir.mul(0.88 * r_m_s + 0.0004 * hw));
            const m1 = j_dip.sub(m_dir.mul(0.74 * r_m_s + 0.0003 * hw));
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                m0,
                m1,
                m_dors,
                0.0009 * hsl,
                14,
                12,
                PhalanxProfile{ .r_shaft = r_m_s, .kind = .middle, .is_thumb = false },
                PhalanxProfile.eval,
            );

            const a3 = a2 + f.flex_dip * curl_k;
            const d_dir = rotPalmar(f_base_dir, f_dors0, a3);
            const d_dors = f_dors0.sub(d_dir.mul(f_dors0.dot(d_dir))).norm();
            const j_tip = j_dip.add(d_dir.mul((f.len_d + 0.0029) * hsl));
            const r_d_s = f.r_p * 0.74 * hw * hrob;
            const d0 = j_dip.add(d_dir.mul(0.86 * r_d_s + 0.0004 * hw));
            const d1 = j_tip.sub(d_dir.mul(0.62 * r_d_s));
            try addHandBoneTube(
                mesh,
                atlas,
                b_hd,
                d0,
                d1,
                d_dors,
                0.0004 * hsl,
                12,
                12,
                PhalanxProfile{ .r_shaft = r_d_s, .kind = .distal, .is_thumb = false },
                PhalanxProfile.eval,
            );

            const ray_pts = [_]Vec3{
                atlas.pt(b_hd, mc0),
                atlas.pt(b_hd, mc1),
                atlas.pt(b_hd, j_pip),
                atlas.pt(b_hd, j_dip),
                atlas.pt(b_hd, j_tip),
            };
            const ray_r = [_]f32{ 0.007 * hw, 0.007 * hw, 0.0055 * hw, 0.0045 * hw, 0.0038 * hw };
            try bs.addBoneProxy(scene, "b_hand_ray", &ray_pts, &ray_r, &ray_r, Vec3.init(0, 0, 1));
        }
        const hand_pid: u8 = @intFromEnum(if (side > 0) spec.AnatPart.hand_l else spec.AnatPart.hand_r);
        for (mesh.verts.items[v_hand_start..]) |*mv| {
            mv.bones[0] = hand_pid;
            mv.bones[1] = hand_pid;
        }
        // Export exact wrist/carpal/metacarpal anchors for forearm tendons, retinacula & thenar/hypothenar!
        if (anchors) |anc| {
            const si = anchors_mod.sideIdx(side);
            anc.carpal_volar[si] = atlas.pt(b_hd, handPt(wr, h_rad, h_dors, h_dist, 0.001 * hw, -0.0075 * hw, 0.014 * hsl));
            anc.carpal_dorsal[si] = atlas.pt(b_hd, handPt(wr, h_rad, h_dors, h_dist, 0.001 * hw, 0.0085 * hw, 0.014 * hsl));
            anc.pisiform[si] = atlas.pt(b_hd, handPt(wr, h_rad, h_dors, h_dist, -0.0118 * hw, -0.0078 * hw, 0.0082 * hsl));
            const th_b = handPt(wr, h_rad, h_dors, h_dist, 0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
            const th_d = h_rad.mul(0.50).add(h_dors.mul(-0.34 * curl_k)).add(h_dist.mul(0.796)).norm();
            const th_l = 0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime);
            anc.thumb_mc_base[si] = atlas.pt(b_hd, th_b);
            anc.thumb_mcp[si] = atlas.pt(b_hd, th_b.add(th_d.mul(th_l)));
            const pk_b = handPt(wr, h_rad, h_dors, h_dist, -0.0150 * hw, -0.0025 * hw, 0.0252 * hsl);
            const pk_h = handPt(wr, h_rad, h_dors, h_dist, -0.0208 * hw, -0.0035 * hw, 0.0758 * hsl);
            anc.pinky_mc_base[si] = atlas.pt(b_hd, pk_b);
            anc.pinky_mcp[si] = atlas.pt(b_hd, pk_h);
            for (fingers, 0..) |f, fi| {
                const mc0 = handPt(wr, h_rad, h_dors, h_dist, f.mc_base[0] * hw, f.mc_base[1] * hw, f.mc_base[2] * hsl);
                const mc1 = handPt(wr, h_rad, h_dors, h_dist, f.mc_head[0] * hw, f.mc_head[1] * hw, f.mc_head[2] * hsl);
                const mid = vLerp(mc0, mc1, 0.45);
                anc.mc_dorsal_mid[si][fi] = atlas.pt(b_hd, mid.add(h_dors.mul(0.0045 * hw)));
                anc.mc_volar_mid[si][fi] = atlas.pt(b_hd, mid.sub(h_dors.mul(0.0045 * hw)));
            }
        }
    }
}
