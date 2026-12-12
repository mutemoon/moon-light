const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const ansur = @import("../core/ansur2.zig");
const qm = @import("../core/quadmesh.zig");
const bvh_host = @import("../core/bvh_host.zig");
const bvh_mod = @import("bvh.zig");
const sys = @import("system.zig");

pub const Vec3 = math.Vec3;
pub const AnatPart = spec.AnatPart;
pub const QuadMesh = qm.QuadMesh;
pub const LandmarkAtlas = ansur.LandmarkAtlas;

pub inline fn sideIdx(side: f32) usize {
    return if (side >= 0.0) 0 else 1;
}
pub inline fn sideSign(si: usize) f32 {
    return if (si == 0) 1.0 else -1.0;
}
pub inline fn armPart(side: f32) AnatPart {
    return if (side >= 0.0) .arm_l else .arm_r;
}
pub inline fn handPart(side: f32) AnatPart {
    return if (side >= 0.0) .hand_l else .hand_r;
}
pub inline fn legPart(side: f32) AnatPart {
    return if (side >= 0.0) .leg_l else .leg_r;
}
pub inline fn footPart(side: f32) AnatPart {
    return if (side >= 0.0) .foot_l else .foot_r;
}
pub inline fn armMask(side: f32) u16 {
    return spec.partBit(armPart(side));
}
pub inline fn handMask(side: f32) u16 {
    return spec.partBit(handPart(side));
}
pub inline fn legMask(side: f32) u16 {
    return spec.partBit(legPart(side));
}
pub inline fn footMask(side: f32) u16 {
    return spec.partBit(footPart(side));
}

pub const OsteoAnchors = struct {
    mastoid: [2]Vec3,
    inion: Vec3,
    superior_nuchal_line: [2][5]Vec3,
    zygomatic_arch: [2][4]Vec3,
    temporal_line: [2][5]Vec3,
    coronoid_mandible: [2]Vec3,
    gonial_angle: [2]Vec3,
    mandible_body_lat: [2]Vec3,
    chin_menton: Vec3,
    hyoid: Vec3,
    spinous: [24]Vec3,
    vert_body: [24]Vec3,
    transverse: [2][24]Vec3,
    sacrum_crest: [4]Vec3,
    sacrum_lat: [2][4]Vec3,
    sternum_line: [6]Vec3,
    sternum_edge: [2][6]Vec3,
    costal_arch: [2][5]Vec3,
    rib_lat: [2][8]Vec3,
    rib_ant_mid: [2][6]Vec3,
    rib_post_angle: [2][12]Vec3,
    rib_10_12_tip: [2][3]Vec3,
    iliac_crest: [2][9]Vec3,
    asis: [2]Vec3,
    psis: [2]Vec3,
    aiis: [2]Vec3,
    ischial_tub: [2]Vec3,
    pubic_crest: [2]Vec3,
    pubic_symphysis: Vec3,
    pubic_ramus_inf: [2]Vec3,
    gluteal_ilium_arc: [2][5]Vec3,
    acetabulum_sup: [2]Vec3,
    clavicle_curve: [2][7]Vec3,
    scapula_spine: [2][5]Vec3,
    scapula_medial: [2][5]Vec3,
    scapula_lateral: [2][4]Vec3,
    scapula_inf: [2]Vec3,
    acromion: [2]Vec3,
    coracoid: [2]Vec3,
    glenoid_sup: [2]Vec3,
    glenoid_inf: [2]Vec3,
    hum_head: [2]Vec3,
    hum_greater_tub: [2]Vec3,
    hum_lesser_tub: [2]Vec3,
    bicipital_groove: [2]Vec3,
    deltoid_tub: [2]Vec3,
    hum_shaft: [2][5]Vec3,
    hum_lat_supra: [2]Vec3,
    hum_med_epi: [2]Vec3,
    hum_lat_epi: [2]Vec3,
    olecranon: [2]Vec3,
    ulna_coronoid: [2]Vec3,
    radial_tub: [2]Vec3,
    ulna_shaft: [2][5]Vec3,
    radius_shaft: [2][5]Vec3,
    radial_styloid: [2]Vec3,
    ulnar_styloid: [2]Vec3,
    carpal_volar: [2]Vec3,
    carpal_dorsal: [2]Vec3,
    pisiform: [2]Vec3,
    thumb_mc_base: [2]Vec3,
    thumb_mcp: [2]Vec3,
    pinky_mc_base: [2]Vec3,
    pinky_mcp: [2]Vec3,
    mc_dorsal_mid: [2][4]Vec3,
    mc_volar_mid: [2][4]Vec3,
    fem_head: [2]Vec3,
    greater_troch: [2]Vec3,
    lesser_troch: [2]Vec3,
    gluteal_tub: [2]Vec3,
    linea_aspera: [2][6]Vec3,
    fem_shaft: [2][6]Vec3,
    fem_med_condyle: [2]Vec3,
    fem_lat_condyle: [2]Vec3,
    fem_med_epi: [2]Vec3,
    fem_lat_epi: [2]Vec3,
    patella_center: [2]Vec3,
    patella_sup: [2]Vec3,
    patella_inf: [2]Vec3,
    patella_med: [2]Vec3,
    patella_lat: [2]Vec3,
    tibial_tub: [2]Vec3,
    gerdy_tub: [2]Vec3,
    pes_anserinus: [2]Vec3,
    tibial_med_condyle_post: [2]Vec3,
    soleal_line: [2][3]Vec3,
    fibular_head: [2]Vec3,
    fibula_shaft: [2][5]Vec3,
    tibia_crest: [2][5]Vec3,
    tibia_lat_face: [2][5]Vec3,
    med_malleolus: [2]Vec3,
    lat_malleolus: [2]Vec3,
    malleolar_sulcus_med: [2]Vec3,
    sustentaculum_inf: [2]Vec3,
    retromalleolar_lat: [2]Vec3,
    ankle_ant: [2]Vec3,
    sinus_tarsi: [2]Vec3,
    calcaneal_tub: [2]Vec3,
    calcaneal_med_proc: [2]Vec3,
    calcaneal_lat_proc: [2]Vec3,
    navicular_arch: [2]Vec3,
    cuneiform1_med: [2]Vec3,
    mt1_base_plantar: [2]Vec3,
    metatarsal5_base: [2]Vec3,
    dorsal_foot_mid: [2]Vec3,
    mt_base_dorsal: [2][5]Vec3,
    mt_head_dorsal: [2][5]Vec3,
    mt_head_plantar: [2][5]Vec3,
    toe_distal_dorsal: [2][5]Vec3,
    toe_prox_med_hallux: [2]Vec3,
    toe_prox_lat_minimi: [2]Vec3,
    hallux_distal_plantar: [2]Vec3,
    fn fillLine(dst: []Vec3, p0: Vec3, p1: Vec3) void {
        for (dst, 0..) |*p, i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(dst.len - 1));
            p.* = p0.mul(1.0 - t).add(p1.mul(t));
        }
    }
    pub fn initFallback(atlas: *const LandmarkAtlas) OsteoAnchors {
        var a: OsteoAnchors = std.mem.zeroes(OsteoAnchors);
        const sp = atlas.sp;
        const k = sp.height / 1.629;
        const off = struct {
            fn f(base: Vec3, x: f32, y: f32, z: f32, sc: f32) Vec3 {
                return base.add(Vec3.init(x * sc, y * sc, z * sc));
            }
        }.f;
        a.inion = atlas.lm(.occiput, 1.0);
        a.chin_menton = atlas.lm(.menton, 1.0);
        a.hyoid = atlas.pt(.neck, Vec3.init(0, sp.y_chin - 0.020 * k, sp.neck_rz * 0.65));
        a.pubic_symphysis = atlas.lm(.pubic_symphysis, 1.0);
        for (0..24) |i| {
            const t = @as(f32, @floatFromInt(i)) / 23.0;
            const y = (sp.y_chin + 0.025) * (1.0 - t) + sp.y_iliac * t;
            a.vert_body[i] = atlas.pt(.chest, Vec3.init(0, y, -0.02 * k));
            a.spinous[i] = atlas.pt(.chest, Vec3.init(0, y, -0.05 * k));
            a.transverse[0][i] = atlas.pt(.chest, Vec3.init(0.028 * k, y, -0.035 * k));
            a.transverse[1][i] = atlas.pt(.chest, Vec3.init(-0.028 * k, y, -0.035 * k));
        }
        for (0..4) |i| {
            const t = @as(f32, @floatFromInt(i)) / 3.0;
            const y = sp.y_iliac * (1.0 - t) + (sp.y_crotch + 0.025) * t;
            a.sacrum_crest[i] = atlas.pt(.pelvis, Vec3.init(0, y, -sp.hip_rz_back * 0.52));
            a.sacrum_lat[0][i] = atlas.pt(.pelvis, Vec3.init(0.035 * k * (1.0 - 0.5 * t), y, -sp.hip_rz_back * 0.48));
            a.sacrum_lat[1][i] = atlas.pt(.pelvis, Vec3.init(-0.035 * k * (1.0 - 0.5 * t), y, -sp.hip_rz_back * 0.48));
        }
        for (0..6) |i| {
            const y = sp.y_clavicle * (1.0 - @as(f32, @floatFromInt(i)) / 5.0) + sp.y_underbust * (@as(f32, @floatFromInt(i)) / 5.0);
            a.sternum_line[i] = atlas.pt(.chest, Vec3.init(0, y, sp.chest_rz * 0.80));
            a.sternum_edge[0][i] = atlas.pt(.chest, Vec3.init(0.015 * k, y, sp.chest_rz * 0.80));
            a.sternum_edge[1][i] = atlas.pt(.chest, Vec3.init(-0.015 * k, y, sp.chest_rz * 0.80));
        }
        const lm_rows = .{ .{ "mastoid", .mastoid }, .{ "gonial_angle", .gonion }, .{ "asis", .asis }, .{ "psis", .psis }, .{ "ischial_tub", .ischial_tub }, .{ "acromion", .acromion }, .{ "scapula_inf", .scapula_inf }, .{ "hum_head", .humerus_head }, .{ "bicipital_groove", .bicipital_groove }, .{ "deltoid_tub", .deltoid_tub }, .{ "hum_med_epi", .med_epicondyle }, .{ "hum_lat_epi", .lat_epicondyle }, .{ "olecranon", .olecranon }, .{ "radial_tub", .radial_tub }, .{ "radial_styloid", .radial_styloid }, .{ "ulnar_styloid", .ulnar_styloid }, .{ "greater_troch", .greater_troch }, .{ "fem_med_condyle", .femur_med_condyle }, .{ "fem_lat_condyle", .femur_lat_condyle }, .{ "patella_center", .patella }, .{ "tibial_tub", .tibial_tub }, .{ "fibular_head", .fibula_head }, .{ "med_malleolus", .med_malleolus }, .{ "lat_malleolus", .lat_malleolus }, .{ "calcaneal_tub", .calcaneus } };
        const off_rows = .{ .{ "aiis", "asis", -0.010, -0.032, -0.008 }, .{ "coracoid", "acromion", -0.032, -0.024, 0.026 }, .{ "glenoid_sup", "hum_head", -0.018, 0.016, 0.0 }, .{ "glenoid_inf", "hum_head", -0.018, -0.018, -0.004 }, .{ "hum_greater_tub", "hum_head", 0.014, 0.0, -0.003 }, .{ "hum_lesser_tub", "hum_head", -0.004, -0.008, 0.013 }, .{ "hum_lat_supra", "hum_lat_epi", 0.0, 0.038, 0.0 }, .{ "ulna_coronoid", "olecranon", 0.0, -0.016, 0.024 }, .{ "pisiform", "ulnar_styloid", -0.006, -0.012, 0.0 }, .{ "thumb_mc_base", "radial_styloid", 0.0, -0.018, 0.006 }, .{ "thumb_mcp", "thumb_mc_base", 0.0, -0.038, 0.014 }, .{ "pinky_mc_base", "ulnar_styloid", 0.0, -0.018, -0.004 }, .{ "pinky_mcp", "pinky_mc_base", 0.0, -0.044, -0.006 }, .{ "lesser_troch", "fem_head", 0.010, -0.042, -0.012 }, .{ "gluteal_tub", "greater_troch", -0.012, -0.068, -0.010 }, .{ "patella_sup", "patella_center", 0.0, 0.018, 0.0 }, .{ "patella_inf", "patella_center", 0.0, -0.018, 0.0 }, .{ "patella_med", "patella_center", -0.018, 0.0, 0.0 }, .{ "patella_lat", "patella_center", 0.018, 0.0, 0.0 }, .{ "gerdy_tub", "tibial_tub", 0.026, 0.016, -0.008 }, .{ "pes_anserinus", "tibial_tub", -0.022, -0.008, -0.006 }, .{ "tibial_med_condyle_post", "fem_med_condyle", 0.0, -0.028, -0.012 }, .{ "malleolar_sulcus_med", "med_malleolus", 0.002, 0.002, -0.009 }, .{ "sustentaculum_inf", "med_malleolus", 0.004, -0.022, 0.004 }, .{ "retromalleolar_lat", "lat_malleolus", -0.002, 0.002, -0.008 }, .{ "sinus_tarsi", "lat_malleolus", -0.008, -0.014, 0.024 }, .{ "calcaneal_med_proc", "calcaneal_tub", -0.012, -0.014, 0.012 }, .{ "calcaneal_lat_proc", "calcaneal_tub", 0.012, -0.014, 0.012 }, .{ "navicular_arch", "med_malleolus", 0.0, -0.024, 0.044 }, .{ "cuneiform1_med", "med_malleolus", -0.002, -0.028, 0.068 }, .{ "mt1_base_plantar", "cuneiform1_med", 0.006, -0.008, 0.012 }, .{ "metatarsal5_base", "lat_malleolus", 0.010, -0.032, 0.056 }, .{ "dorsal_foot_mid", "ankle_ant", 0.0, -0.024, 0.068 } };
        const line_rows = .{ .{ "iliac_crest", "asis", "psis" }, .{ "hum_shaft", "hum_head", "olecranon" }, .{ "ulna_shaft", "olecranon", "ulnar_styloid" }, .{ "radius_shaft", "radial_tub", "radial_styloid" }, .{ "scapula_lateral", "glenoid_inf", "scapula_inf" }, .{ "fem_shaft", "greater_troch", "patella_center" }, .{ "tibia_crest", "tibial_tub", "med_malleolus" }, .{ "fibula_shaft", "fibular_head", "lat_malleolus" } };
        for (0..2) |si| {
            const s = sideSign(si);
            inline for (lm_rows) |r| @field(a, r[0])[si] = atlas.lm(r[1], s);
            a.fem_head[si] = atlas.pt(if (s > 0) .thigh_l else .thigh_r, atlas.bind_joints[@backingInt(if (s > 0) spec.Bone.thigh_l else spec.Bone.thigh_r)]);
            const wrist_mid = a.radial_styloid[si].mul(0.5).add(a.ulnar_styloid[si].mul(0.5));
            a.carpal_volar[si] = off(wrist_mid, -s * 0.006, -0.010, 0, k);
            a.carpal_dorsal[si] = off(wrist_mid, s * 0.008, -0.010, 0, k);
            a.ankle_ant[si] = off(a.med_malleolus[si].mul(0.5).add(a.lat_malleolus[si].mul(0.5)), 0, 0.006, 0.022, k);
            inline for (off_rows) |r| @field(a, r[0])[si] = off(@field(a, r[1])[si], s * r[2], r[3], r[4], k);
            a.mandible_body_lat[si] = a.gonial_angle[si].mul(0.6).add(a.chin_menton.mul(0.4));
            a.coronoid_mandible[si] = off(atlas.lm(.zygoma, s), -s * 0.010, -0.004, -0.012, k);
            a.pubic_crest[si] = off(a.pubic_symphysis, s * 0.018, 0.010, 0.004, k);
            a.pubic_ramus_inf[si] = off(a.pubic_symphysis, s * 0.025, -0.012, -0.006, k);
            a.acetabulum_sup[si] = atlas.pt(.pelvis, Vec3.init(s * sp.hip_x, sp.y_hip_joint + 0.026 * k, 0.0));
            a.fem_med_epi[si] = a.fem_med_condyle[si];
            a.fem_lat_epi[si] = a.fem_lat_condyle[si];
            fillLine(&a.superior_nuchal_line[si], a.inion, a.mastoid[si]);
            fillLine(&a.clavicle_curve[si], atlas.lm(.clavicle_med, s), a.acromion[si]);
            fillLine(&a.scapula_spine[si], atlas.lm(.scapula_med_top, s), a.acromion[si]);
            fillLine(&a.scapula_medial[si], atlas.lm(.scapula_med_top, s), a.scapula_inf[si]);
            inline for (line_rows) |r| fillLine(&@field(a, r[0])[si], @field(a, r[1])[si], @field(a, r[2])[si]);
            for (0..5) |i| {
                const t = @as(f32, @floatFromInt(i)) / 4.0;
                a.temporal_line[si][i] = atlas.pt(.head, Vec3.init(s * sp.head_w * 0.42, sp.yEye() + 0.035 * k, (0.035 - 0.070 * t) * k));
                a.gluteal_ilium_arc[si][i] = a.asis[si].mul(1.0 - t).add(a.psis[si].mul(t)).add(Vec3.init(0, -0.028 * k, 0));
                a.costal_arch[si][i] = atlas.pt(.spine_mid, Vec3.init(s * (0.020 + 0.065 * t) * k, sp.y_underbust - 0.045 * t * k, sp.chest_rz * (0.80 - 0.45 * t)));
                a.tibia_lat_face[si][i] = off(a.tibia_crest[si][i], s * 0.010, 0, -0.008, k);
            }
            for (0..4) |i| {
                a.zygomatic_arch[si][i] = off(atlas.lm(.zygoma, s), 0, 0, -0.038 * (@as(f32, @floatFromInt(i)) / 3.0), k);
                const z_mc = (0.014 - 0.010 * @as(f32, @floatFromInt(i)));
                a.mc_dorsal_mid[si][i] = off(a.carpal_dorsal[si], 0, -0.042, z_mc, k);
                a.mc_volar_mid[si][i] = off(a.carpal_volar[si], 0, -0.042, z_mc, k);
            }
            for (0..8) |i| a.rib_lat[si][i] = atlas.pt(.chest, Vec3.init(s * sp.chest_rx * 0.85, (sp.y_clavicle - 0.04 * k) * (1.0 - @as(f32, @floatFromInt(i)) / 7.0) + (sp.y_waist + 0.03 * k) * (@as(f32, @floatFromInt(i)) / 7.0), 0.0));
            for (0..6) |i| {
                const t = @as(f32, @floatFromInt(i)) / 5.0;
                a.rib_ant_mid[si][i] = atlas.pt(.chest, Vec3.init(s * 0.038 * k, sp.y_clavicle * (1.0 - t) + sp.y_underbust * t, sp.chest_rz * 0.85));
                a.linea_aspera[si][i] = off(a.fem_shaft[si][i], 0, 0, -0.018, k);
            }
            for (0..12) |i| {
                const t = @as(f32, @floatFromInt(i)) / 11.0;
                a.rib_post_angle[si][i] = atlas.pt(.chest, Vec3.init(s * 0.045 * k, sp.y_clavicle * (1.0 - t) + sp.y_waist * t, -sp.chest_rz * 0.62));
            }
            for (0..3) |i| {
                const t = @as(f32, @floatFromInt(i)) / 2.0;
                a.rib_10_12_tip[si][i] = atlas.pt(.spine_mid, Vec3.init(s * sp.waist_rx * (0.80 - 0.25 * t), sp.y_waist + 0.025 * k, -0.02 * t * k));
                a.soleal_line[si][i] = off(a.fibular_head[si].mul(1.0 - t).add(a.tibia_crest[si][2].mul(t)), 0, 0, -0.014, k);
            }
            for (0..5) |di| {
                const df = (@as(f32, @floatFromInt(di)) - 1.8) * 0.014;
                a.mt_base_dorsal[si][di] = off(a.ankle_ant[si], s * df, -0.022, 0.062, k);
                a.mt_head_dorsal[si][di] = off(a.ankle_ant[si], s * df * 1.15, -0.042, 0.118, k);
                a.mt_head_plantar[si][di] = off(a.mt_head_dorsal[si][di], 0, -0.012, 0, k);
                a.toe_distal_dorsal[si][di] = off(a.mt_head_dorsal[si][di], 0, -0.004, 0.036, k);
            }
            a.toe_prox_med_hallux[si] = off(a.mt_head_dorsal[si][0], -s * 0.008, -0.005, 0.012, k);
            a.toe_prox_lat_minimi[si] = off(a.mt_head_dorsal[si][4], s * 0.006, -0.004, 0.010, k);
            a.hallux_distal_plantar[si] = off(a.toe_distal_dorsal[si][0], 0, -0.007, 0, k);
        }
        return a;
    }
};

pub const BoneCortexSnapper = struct {
    bvh: bvh_mod.PartBarrierBvh,
    host_api: ?*const bvh_host.HostBvhApi = null,
    host_ctx: ?*anyopaque = null,
    pub fn init(gpa: std.mem.Allocator, bones_mesh: *const QuadMesh) !BoneCortexSnapper {
        var empty = QuadMesh.init(gpa);
        defer empty.deinit();
        return .{ .bvh = try bvh_mod.PartBarrierBvh.build(gpa, bones_mesh, &empty, null) };
    }
    pub fn initHost(gpa: std.mem.Allocator, api: *const bvh_host.HostBvhApi, ctx: ?*anyopaque) BoneCortexSnapper {
        return .{ .bvh = .{ .gpa = gpa, .bone_parts = @splat(.{}), .soft_parts = @splat(.{}) }, .host_api = api, .host_ctx = ctx };
    }
    pub fn deinit(self: *BoneCortexSnapper) void {
        if (self.host_api == null) self.bvh.deinit();
    }
    fn abiHint(h_opt: ?Vec3) bvh_host.AbiVec3 {
        return if (h_opt) |h| bvh_host.AbiVec3.from(h) else bvh_host.AbiVec3{};
    }
    pub fn snapToCortex(self: *const BoneCortexSnapper, p: Vec3, part_mask: u16, outward_mm: f32, hint_dir: ?Vec3) Vec3 {
        if (self.host_api) |api| return api.bone_snap_to_cortex(self.host_ctx, bvh_host.AbiVec3.from(p), part_mask, outward_mm, @intFromBool(hint_dir != null), abiHint(hint_dir)).to();
        const hit = self.bvh.queryBoneNearest(part_mask, p, hint_dir, 0.085);
        return if (!hit.found) p else hit.closest.add(hit.normal.mul(outward_mm * 0.001));
    }
    pub fn pushOutsideBone(self: *const BoneCortexSnapper, p: Vec3, part_mask: u16, clearance_mm: f32, hint_dir: ?Vec3) Vec3 {
        if (self.host_api) |api| return api.bone_push_outside(self.host_ctx, bvh_host.AbiVec3.from(p), part_mask, clearance_mm, @intFromBool(hint_dir != null), abiHint(hint_dir)).to();
        const clr = clearance_mm * 0.001;
        const hit = self.bvh.queryBoneNearest(part_mask, p, hint_dir, 0.055);
        return if (hit.found and hit.signed_dist < clr) hit.closest.add(hit.normal.mul(clr)) else p;
    }
    pub fn wrapCurveOverBone(self: *const BoneCortexSnapper, pts: []Vec3, part_mask: u16, clearance_mm: f32, hint_dir: ?Vec3, iters: usize) void {
        if (pts.len < 3) return;
        if (self.host_api) |api| {
            var stack_buf: [64]bvh_host.AbiVec3 = undefined;
            if (pts.len <= stack_buf.len) {
                for (pts, 0..) |pt, i| stack_buf[i] = bvh_host.AbiVec3.from(pt);
                api.bone_wrap_curve(self.host_ctx, &stack_buf, pts.len, part_mask, clearance_mm, @intFromBool(hint_dir != null), abiHint(hint_dir), iters);
                for (pts, 0..) |*pt, i| pt.* = stack_buf[i].to();
                return;
            }
        }
        const n = pts.len;
        const clr = clearance_mm * 0.001;
        for (0..iters) |iter| {
            for (1..n - 1) |i| {
                const hit = self.bvh.queryBoneNearest(part_mask, pts[i], hint_dir, 0.050);
                if (hit.found and hit.signed_dist < clr) pts[i] = hit.closest.add(hit.normal.mul(clr));
            }
            if (iter + 1 < iters) {
                var prev = pts[0];
                for (1..n - 1) |i| {
                    const cur = pts[i];
                    pts[i] = cur.mul(0.68).add(prev.add(pts[i + 1]).mul(0.5 * 0.32));
                    prev = cur;
                }
            }
        }
    }
    pub fn measureGapMm(self: *const BoneCortexSnapper, p: Vec3, part_mask: u16) f32 {
        if (self.host_api) |api| return api.bone_measure_gap_mm(self.host_ctx, bvh_host.AbiVec3.from(p), part_mask);
        const hit = self.bvh.queryBoneNearest(part_mask, p, null, 0.15);
        return if (!hit.found) 150.0 else @abs(hit.signed_dist) * 1000.0;
    }
};

pub const SurfaceSnapResult = struct { found: bool = false, surface_pos: Vec3 = .{}, lifted_pos: Vec3 = .{}, normal: Vec3 = Vec3.init(0, 0, 1), kind: u8 = 1, shift_mm: f32 = 0.0, gap_mm: f32 = 0.0 };

pub const TissueSurfaceSnapper = struct {
    bvh: bvh_mod.PartBarrierBvh,
    host_api: ?*const bvh_host.HostBvhApi = null,
    host_ctx: ?*anyopaque = null,
    pub fn init(gpa: std.mem.Allocator, bones_mesh: *const QuadMesh, muscles_mesh: *const QuadMesh) !TissueSurfaceSnapper {
        return .{ .bvh = try bvh_mod.PartBarrierBvh.build(gpa, bones_mesh, muscles_mesh, null) };
    }
    pub fn initHost(gpa: std.mem.Allocator, api: *const bvh_host.HostBvhApi, ctx: ?*anyopaque) TissueSurfaceSnapper {
        return .{ .bvh = .{ .gpa = gpa, .bone_parts = @splat(.{}), .soft_parts = @splat(.{}) }, .host_api = api, .host_ctx = ctx };
    }
    pub fn deinit(self: *TissueSurfaceSnapper) void {
        if (self.host_api == null) self.bvh.deinit();
    }
    fn finishSnap(p: Vec3, surf: Vec3, n_in: Vec3, out_dir: Vec3, dot_min: f32, lift_mm: f32, kind: u8) SurfaceSnapResult {
        var n = if (n_in.dot(out_dir) < dot_min) out_dir else n_in;
        const nl2 = n.dot(n);
        n = if (nl2 > 1e-10) n.mul(1.0 / @sqrt(nl2)) else out_dir;
        const lifted = surf.add(n.mul(lift_mm * 0.001));
        const dv = lifted.sub(p);
        return .{ .found = true, .surface_pos = surf, .lifted_pos = lifted, .normal = n, .kind = kind, .shift_mm = @sqrt(dv.dot(dv)) * 1000.0, .gap_mm = @abs(lift_mm) };
    }
    pub fn snapToOuterSurface(self: *const TissueSurfaceSnapper, p: Vec3, part_mask: u16, lift_mm: f32, outward_hint: Vec3) SurfaceSnapResult {
        if (self.host_api) |api| {
            const r = api.surface_snap_outer(self.host_ctx, bvh_host.AbiVec3.from(p), part_mask, lift_mm, bvh_host.AbiVec3.from(outward_hint));
            return .{ .found = (r.found != 0), .surface_pos = r.surface_pos.to(), .lifted_pos = r.lifted_pos.to(), .normal = r.normal.to(), .kind = r.kind, .shift_mm = r.shift_mm, .gap_mm = r.gap_mm };
        }
        const hl2 = outward_hint.dot(outward_hint);
        const out_dir = if (hl2 > 1e-10) outward_hint.mul(1.0 / @sqrt(hl2)) else Vec3.init(0, 0, 1);
        const probe_origin = p.sub(out_dir.mul(0.020));
        const ray = self.bvh.queryOutwardRay(part_mask, probe_origin, out_dir, 0.130);
        if (ray.soft_hit or ray.bone_hit) {
            const use_soft = ray.soft_hit and (!ray.bone_hit or ray.soft_t >= ray.bone_t - 0.002);
            const t = if (use_soft) ray.soft_t else ray.bone_t;
            return finishSnap(p, probe_origin.add(out_dir.mul(t)), if (use_soft) ray.soft_n else ray.bone_n, out_dir, 0.15, lift_mm, if (use_soft) 1 else 0);
        }
        const hit = self.bvh.querySurfaceNearest(part_mask, p, out_dir, 0.120);
        if (!hit.found) return .{ .found = false, .surface_pos = p, .lifted_pos = p.add(out_dir.mul(lift_mm * 0.001)), .normal = out_dir, .kind = 1, .shift_mm = @abs(lift_mm), .gap_mm = @abs(lift_mm) };
        return finishSnap(p, hit.closest, hit.normal, out_dir, 0.0, lift_mm, if (hit.kind == .bone) 0 else 1);
    }
};

pub const TendonKind = enum { achilles, patellar, biceps_distal, wrist_flexor };
pub const TendonMetrics = struct { achilles_w_mm: f32 = 0.0, patellar_w_mm: f32 = 0.0, biceps_distal_w_mm: f32 = 0.0, wrist_flexor_w_mm: f32 = 0.0 };

pub const AttachmentAudit = struct {
    sample_count: usize = 0,
    sum_gap_mm: f64 = 0.0,
    max_gap_mm: f32 = 0.0,
    worst_muscle: []const u8 = "none",
    tendons: TendonMetrics = .{},
    pub fn recordPoint(self: *AttachmentAudit, snapper: *const BoneCortexSnapper, muscle_name: []const u8, p: Vec3, part_mask: u16) void {
        const gap = snapper.measureGapMm(p, part_mask);
        self.sample_count += 1;
        self.sum_gap_mm += @as(f64, gap);
        if (gap > self.max_gap_mm) {
            self.max_gap_mm = gap;
            self.worst_muscle = muscle_name;
        }
    }
    pub fn recordTendonWidth(self: *AttachmentAudit, kind: TendonKind, width_mm: f32) void {
        const dsts = [4]*f32{ &self.tendons.achilles_w_mm, &self.tendons.patellar_w_mm, &self.tendons.biceps_distal_w_mm, &self.tendons.wrist_flexor_w_mm };
        const dst = dsts[@backingInt(kind)];
        if (dst.* == 0.0) dst.* = width_mm;
    }
    pub fn meanGapMm(self: *const AttachmentAudit) f32 {
        return if (self.sample_count == 0) 0.0 else @floatCast(self.sum_gap_mm / @as(f64, @floatFromInt(self.sample_count)));
    }
};
