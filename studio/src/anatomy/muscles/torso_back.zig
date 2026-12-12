const std = @import("std");
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = ms.Vec3;
const v3 = ms.v3;
const dir3 = ms.dir3;
const offK = ms.offK;
const lerpV = ms.lerpV;
const wp = ms.wp;
const crv = ms.crv;

pub fn build(mb: *ms.MuscleBuilder) !void {
    const sp = mb.atlas.sp;
    const anc = mb.anchors;
    const k = sp.height / 1.629;

    const torso_mask = spec.partBit(.torso);
    const axis_mask = torso_mask | spec.partBit(.head_neck);

    const erector_bio: ms.MuscleBioProfile = .{ .pcsa_gain = 0.94, .sex_gain = 0.18, .concave_factor = 0.10, .anime_soften = 0.16 };
    const rhomb_bio: ms.MuscleBioProfile = .{ .pcsa_gain = 0.86, .sex_gain = 0.14, .concave_factor = 0.10, .anime_soften = 0.16 };
    const lat_bio: ms.MuscleBioProfile = .{ .pcsa_gain = 1.20, .sex_gain = 0.18, .concave_factor = 0.22, .anime_soften = 0.16 };
    const trap_bio: ms.MuscleBioProfile = .{ .pcsa_gain = 1.12, .sex_gain = 0.18, .concave_factor = 0.14, .anime_soften = 0.22 };

    const s_axis = mb.scope(.{ .origin_part = axis_mask, .insert_part = axis_mask, .wrap_part = axis_mask, .part0 = .head_neck, .part1 = .torso }).withOutward(0.21, 0.21);
    const s_torso = mb.scope(.{ .origin_part = torso_mask, .insert_part = torso_mask, .wrap_part = torso_mask, .part0 = .torso }).withOutward(0.21, 0.21);

    {
        const nuch_nodes = [_]struct { pt: Vec3, dx: f32, dz: f32 }{
            .{ .pt = anc.inion, .dx = 0.0016, .dz = 0.0 },
            .{ .pt = anc.spinous[2], .dx = 0.0016, .dz = -0.0006 },
            .{ .pt = anc.spinous[5], .dx = 0.0018, .dz = -0.0005 },
            .{ .pt = anc.spinous[6], .dx = 0.0018, .dz = -0.0005 },
            .{ .pt = anc.spinous[8], .dx = 0.0016, .dz = -0.0005 },
            .{ .pt = anc.spinous[11], .dx = 0.0015, .dz = -0.0005 },
            .{ .pt = anc.spinous[14], .dx = 0.0015, .dz = -0.0005 },
            .{ .pt = anc.spinous[17], .dx = 0.0015, .dz = -0.0005 },
            .{ .pt = anc.spinous[20], .dx = 0.0015, .dz = -0.0004 },
            .{ .pt = anc.spinous[23], .dx = 0.0015, .dz = -0.0004 },
            .{ .pt = anc.sacrum_crest[1], .dx = 0.0015, .dz = -0.0004 },
        };
        var nuch_orig: [nuch_nodes.len]Vec3 = undefined;
        var nuch_ins: [nuch_nodes.len]Vec3 = undefined;
        for (nuch_nodes, 0..) |nd, i| {
            nuch_orig[i] = offK(nd.pt, k, nd.dx, 0.0, nd.dz);
            nuch_ins[i] = offK(nd.pt, k, -nd.dx, 0.0, nd.dz);
        }
        try s_axis.addApo(.{ .name = "ligamentum_nuchae", .origin_curve = crv(&nuch_orig), .insert_curve = crv(&nuch_ins), .outward_hint = v3(0.0, 0.02, -1.0), .bone_clearance_mm = 1.2, .thickness = 0.0016, .nu = 26, .nv = 4 });
    }

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const arm_mask = ba.armMask(side);
        const s_arm = mb.scope(.{ .origin_part = torso_mask, .insert_part = arm_mask, .wrap_part = torso_mask | arm_mask, .part0 = .torso, .part1 = ba.armPart(side) }).withOutward(0.21, 0.21);

        const hum_down = ms.safeNorm(anc.hum_shaft[si][1].sub(anc.hum_shaft[si][0]), v3(0, -1, 0));
        const hum_med = ms.safeNorm(anc.hum_head[si].sub(anc.hum_greater_tub[si]), v3(-side, 0, 0));

        const deep_torso_sculpted = [_]ms.SculptedSpec{
            .{
                .name = "erector_longissimus",
                .origin = lerpV(anc.sacrum_crest[2], anc.sacrum_lat[si][2], 0.56),
                .insert = anc.transverse[si][8],
                .waypoints = wp(.{
                    offK(lerpV(anc.sacrum_crest[0], anc.psis[si], 0.46), k, 0, 0, -0.0070),
                    offK(anc.transverse[si][22], k, -side * 0.0025, 0, -0.0115),
                    offK(anc.transverse[si][20], k, -side * 0.0025, 0, -0.0128),
                    offK(anc.transverse[si][17], k, -side * 0.0015, 0, -0.0075),
                    offK(anc.transverse[si][14], k, 0, 0, -0.0020),
                    offK(anc.transverse[si][11], k, 0, 0, 0.0020),
                }),
                .outward_hint = v3(side * 0.14, 0.0, -0.99),
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0165,
                .tendon_r1 = 0.0048,
                .tendon_flat0 = 0.45,
                .tendon_flat1 = 0.46,
                .belly_w = 0.0238,
                .belly_h_out = 0.0180,
                .belly_h_in = 0.0062,
                .t_mtj0 = 0.24,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.12,
                .mtj_v_skew = 0.03,
                .peak_t = 0.26,
                .pennation = .multipennate,
                .lobe_grooves = 1,
                .n_stations = 30,
                .n_radial = 16,
                .color_tone = 0.22,
                .epimysium = 0.20,
                .bio = erector_bio,
            },
            .{
                .name = "erector_iliocostalis",
                .origin = lerpV(anc.psis[si], anc.iliac_crest[si][6], 0.48),
                .insert = anc.rib_post_angle[si][2],
                .waypoints = wp(.{
                    offK(anc.transverse[si][22], k, side * 0.010, 0, -0.0085),
                    offK(anc.transverse[si][20], k, side * 0.011, 0, -0.0090),
                    offK(anc.rib_post_angle[si][11], k, -side * 0.002, 0, -0.0032),
                    offK(anc.rib_post_angle[si][8], k, -side * 0.003, 0, 0.0020),
                    offK(anc.rib_post_angle[si][5], k, -side * 0.003, 0, 0.0045),
                }),
                .outward_hint = v3(side * 0.26, 0.0, -0.965),
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0140,
                .tendon_r1 = 0.0044,
                .tendon_flat0 = 0.42,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0190,
                .belly_h_out = 0.0124,
                .belly_h_in = 0.0048,
                .t_mtj0 = 0.30,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.11,
                .peak_t = 0.24,
                .pennation = .unipennate,
                .n_stations = 28,
                .n_radial = 14,
                .color_tone = 0.26,
                .epimysium = 0.18,
                .bio = erector_bio,
            },
            .{
                .name = "erector_spinalis",
                .origin = offK(anc.spinous[20], k, side * 0.008, 0, 0.005),
                .insert = offK(anc.spinous[10], k, side * 0.007, 0, 0.005),
                .waypoints = wp(.{
                    offK(lerpV(anc.spinous[18], anc.transverse[si][18], 0.44), k, 0, 0, 0.003),
                    offK(lerpV(anc.spinous[15], anc.transverse[si][15], 0.44), k, 0, 0, 0.003),
                    offK(lerpV(anc.spinous[12], anc.transverse[si][12], 0.44), k, 0, 0, 0.003),
                }),
                .outward_hint = v3(side * 0.10, 0.0, -0.99),
                .bone_clearance_mm = 1.0,
                .tendon_r0 = 0.0052,
                .tendon_r1 = 0.0042,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0096,
                .belly_h_out = 0.0062,
                .belly_h_in = 0.0038,
                .t_mtj0 = 0.20,
                .t_mtj1 = 0.86,
                .peak_t = 0.46,
                .n_stations = 20,
                .n_radial = 12,
                .color_tone = 0.20,
                .epimysium = 0.16,
                .bio = .{ .pcsa_gain = 0.72, .sex_gain = 0.12, .anime_soften = 0.18 },
            },
        };
        try s_torso.addSculptedList(&deep_torso_sculpted);

        const deep_torso_sheets = [_]ms.SheetSpec{
            .{
                .name = "rhomboid_minor",
                .origin_curve = crv(.{ offK(anc.spinous[6], k, side * 0.006, 0, 0.008), offK(anc.spinous[7], k, side * 0.006, 0, 0.008) }),
                .insert_curve = crv(.{ lerpV(anc.scapula_medial[si][0], anc.scapula_medial[si][1], 0.55), anc.scapula_medial[si][1] }),
                .mid_bias = v3(0.0, 0.0, 0.005 * k),
                .outward_hint = v3(side * 0.12, 0.05, -0.99),
                .origin_part = axis_mask,
                .wrap_part = axis_mask,
                .bone_clearance_mm = 0.7,
                .thickness_out = 0.0030,
                .thickness_in = 0.0016,
                .edge_thick = 0.0008,
                .t_mtj0 = 0.34,
                .t_mtj1 = 0.92,
                .mtj_feather = 0.06,
                .peak_v = 0.60,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 10,
                .color_tone = 0.28,
                .epimysium = 0.16,
                .bio = rhomb_bio,
            },
            .{
                .name = "rhomboid_major",
                .origin_curve = crv(.{ offK(anc.spinous[8], k, side * 0.004, 0, 0.005), offK(anc.spinous[9], k, side * 0.004, 0, 0.005), offK(anc.spinous[10], k, side * 0.004, 0, 0.005), offK(anc.spinous[11], k, side * 0.004, 0, 0.005) }),
                .insert_curve = crv(.{ offK(anc.scapula_medial[si][1], k, -side * 0.002, 0.0, 0.0), offK(anc.scapula_medial[si][2], k, -side * 0.0055, 0.0, -0.002), offK(anc.scapula_medial[si][3], k, -side * 0.0045, 0.0, -0.002), offK(anc.scapula_medial[si][4], k, -side * 0.0015, 0.003, -0.001) }),
                .mid_bias = v3(0.0, 0.0, -0.0018 * k),
                .outward_hint = v3(side * 0.14, 0.0, -0.99),
                .bone_clearance_mm = 1.8,
                .thickness_out = 0.0066,
                .thickness_in = 0.0024,
                .edge_thick = 0.0012,
                .t_mtj0 = 0.14,
                .t_mtj1 = 0.96,
                .mtj_feather = 0.05,
                .peak_v = 0.54,
                .fascicle_grooves = 3,
                .nu = 14,
                .nv = 14,
                .color_tone = 0.34,
                .epimysium = 0.14,
                .bio = rhomb_bio,
            },
            .{
                .name = "serratus_posterior_inf",
                .origin_curve = crv(anc.spinous[17..21]),
                .insert_curve = crv(.{ offK(anc.rib_post_angle[si][8], k, side * 0.008, -0.002, 0.006), offK(anc.rib_post_angle[si][9], k, side * 0.008, -0.002, 0.006), offK(anc.rib_post_angle[si][10], k, side * 0.006, -0.002, 0.005), offK(anc.rib_post_angle[si][11], k, side * 0.005, -0.001, 0.005) }),
                .mid_bias = v3(0.0, 0.0, 0.004 * k),
                .outward_hint = v3(side * 0.34, 0.0, -0.94),
                .bone_clearance_mm = 0.7,
                .thickness_out = 0.0024,
                .thickness_in = 0.0014,
                .edge_thick = 0.0007,
                .t_mtj0 = 0.38,
                .t_mtj1 = 0.88,
                .peak_v = 0.64,
                .fascicle_grooves = 3,
                .nu = 10,
                .nv = 10,
                .color_tone = 0.24,
                .epimysium = 0.16,
                .bio = .{ .pcsa_gain = 0.42, .sex_gain = 0.10, .anime_soften = 0.18 },
                .emit_proxy = false,
            },
        };
        try s_torso.addSheetList(&deep_torso_sheets);

        const sup_st = 1.0 - 0.56 * sp.stylize_anime;
        const sup_orig = offK(lerpV(anc.scapula_medial[si][0], anc.scapula_medial[si][1], 0.48), k, side * 0.003, 0.001, -0.001);
        const sup_ins = offK(anc.hum_greater_tub[si], k, 0, 0.0075 * sup_st, 0.0015);
        const tmin_orig = offK(lerpV(anc.scapula_lateral[si][1], anc.scapula_lateral[si][2], 0.36), k, -side * 0.002, 0.002, -0.0025);
        const tmin_ins = offK(anc.hum_greater_tub[si].add(hum_down.mul(0.011 * k)), k, 0, 0, -0.004);
        const tmaj_orig = offK(lerpV(anc.scapula_inf[si], anc.scapula_lateral[si][2], 0.22), k, -side * 0.001, 0.0065, -0.003);
        const tmaj_ins = anc.bicipital_groove[si].add(hum_med.mul(0.006 * k)).add(hum_down.mul(0.006 * k));
        const ax_entry = offK(anc.hum_shaft[si][0].add(hum_med.mul(0.012 * k)).add(hum_down.mul(0.006 * k)), k, 0, 0, -0.0070);

        const cuff_sculpted = [_]ms.SculptedSpec{
            .{
                .name = "supraspinatus",
                .origin = sup_orig,
                .insert = sup_ins,
                .waypoints = wp(.{ offK(lerpV(anc.scapula_medial[si][0], anc.scapula_spine[si][2], 0.46), k, 0, 0.0065 * sup_st, -0.003), offK(lerpV(anc.scapula_spine[si][1], anc.scapula_spine[si][2], 0.78), k, side * 0.004, 0.0055 * sup_st, 0.008) }),
                .outward_hint = v3(side * 0.08, 0.80, -0.59),
                .bone_clearance_mm = 1.8 * (0.60 + 0.40 * sup_st),
                .tendon_r0 = 0.0092,
                .tendon_r1 = 0.0068,
                .tendon_flat0 = 0.48,
                .tendon_flat1 = 0.46,
                .belly_w = 0.0132 * (0.65 + 0.35 * sup_st),
                .belly_h_out = 0.0096 * (0.45 + 0.55 * sup_st),
                .belly_h_in = 0.0048,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.72,
                .peak_t = 0.36,
                .pennation = .bipennate,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.38,
                .epimysium = 0.20,
                .bio = .{ .pcsa_gain = 0.80, .sex_gain = 0.14, .anime_soften = 0.16 },
            },
            .{
                .name = "teres_minor",
                .origin = tmin_orig,
                .insert = tmin_ins,
                .waypoints = wp(.{offK(lerpV(tmin_orig, tmin_ins, 0.48), k, side * 0.006, 0.0, -0.0075)}),
                .outward_hint = v3(side * 0.42, -0.04, -0.905),
                .bone_clearance_mm = 2.4,
                .tendon_r0 = 0.0072,
                .tendon_r1 = 0.0060,
                .tendon_flat0 = 0.54,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0112,
                .belly_h_out = 0.0102,
                .belly_h_in = 0.0052,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.78,
                .mtj_feather = 0.08,
                .peak_t = 0.44,
                .flatten_left = 0.24,
                .flatten_right = 0.24,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.42,
                .epimysium = 0.14,
                .bio = .{ .pcsa_gain = 0.92, .sex_gain = 0.14, .anime_soften = 0.16 },
            },
            .{
                .name = "teres_major",
                .origin = tmaj_orig,
                .insert = tmaj_ins,
                .waypoints = wp(.{ offK(lerpV(anc.scapula_lateral[si][2], anc.hum_shaft[si][0], 0.44), k, side * 0.012, 0.0020, -0.0102), ax_entry }),
                .outward_hint = v3(side * 0.54, -0.06, -0.84),
                .bone_clearance_mm = 2.8,
                .tendon_r0 = 0.0116,
                .tendon_r1 = 0.0080,
                .tendon_flat0 = 0.48,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0182,
                .belly_h_out = 0.0128,
                .belly_h_in = 0.0068,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.80,
                .mtj_feather = 0.08,
                .peak_t = 0.38,
                .flatten_left = 0.18,
                .flatten_right = 0.18,
                .lobe_grooves = 1,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.54,
                .epimysium = 0.14,
                .bio = .{ .pcsa_gain = 1.02, .sex_gain = 0.14, .concave_factor = 0.10, .anime_soften = 0.16 },
            },
        };
        try s_arm.addSculptedList(&cuff_sculpted);

        {
            const gt_post = offK(anc.hum_greater_tub[si], k, 0, 0.0, -0.0042);
            try s_arm.addSheet(.{
                .name = "infraspinatus",
                .origin_curve = crv(.{
                    offK(lerpV(anc.scapula_spine[si][1], anc.scapula_spine[si][2], 0.94), k, 0, -0.0052, 0.0010),
                    offK(lerpV(anc.scapula_spine[si][1], anc.scapula_spine[si][2], 0.44), k, 0, -0.0048, 0.0005),
                    offK(anc.scapula_spine[si][1], k, 0, -0.0048, 0.0),
                    offK(lerpV(anc.scapula_spine[si][0], anc.scapula_spine[si][1], 0.44), k, 0, -0.0042, -0.0005),
                    offK(anc.scapula_medial[si][1], k, -side * 0.0022, -0.0024, -0.0022),
                    offK(anc.scapula_medial[si][2], k, -side * 0.0056, 0.0, -0.0032),
                    offK(anc.scapula_medial[si][3], k, -side * 0.0046, 0.0, -0.0030),
                    offK(lerpV(anc.scapula_medial[si][3], anc.scapula_medial[si][4], 0.90), k, -side * 0.0012, 0.0020, -0.0026),
                }),
                .insert_curve = crv(.{ offK(gt_post, k, 0, 0.0072, 0.0), offK(gt_post, k, 0, 0.0032, -0.001), offK(gt_post, k, 0, -0.0008, -0.0018), offK(gt_post, k, 0, -0.0046, -0.0020), offK(gt_post, k, 0, -0.0080, -0.0020) }),
                .mid_bias = v3(side * 0.002 * k, 0.0, -0.0102 * k),
                .outward_hint = v3(side * 0.25, 0.02, -0.968),
                .bone_clearance_mm = 2.8,
                .thickness_out = 0.0158,
                .thickness_in = 0.0052,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.032,
                .t_mtj1 = 0.78,
                .mtj_feather = 0.065,
                .mtj0_u_curve = &.{ 0.025, 0.025, 0.030, 0.035, 0.038, 0.038, 0.032, 0.028 },
                .thick_u_curve = &.{ 0.86, 1.04, 1.12, 1.15, 1.14, 1.06, 0.96, 0.80 },
                .peak_v = 0.42,
                .fascicle_grooves = 5,
                .nu = 24,
                .nv = 20,
                .color_tone = 0.48,
                .epimysium = 0.18,
                .shader_pennation = 0.66,
                .bio = .{ .pcsa_gain = 1.06, .sex_gain = 0.12, .concave_factor = 0.12, .anime_soften = 0.14 },
            });
        }
    }

    var deep_surf = try mb.captureLayerSurface();
    defer deep_surf.deinit();

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const arm_mask = ba.armMask(side);
        const s_arm = mb.scope(.{ .origin_part = torso_mask, .insert_part = arm_mask, .wrap_part = torso_mask | arm_mask, .part0 = .torso, .part1 = ba.armPart(side) }).withOutward(0.21, 0.21);
        const hum_down = ms.safeNorm(anc.hum_shaft[si][1].sub(anc.hum_shaft[si][0]), v3(0, -1, 0));
        const bg = anc.bicipital_groove[si];

        try s_torso.withDrape(&deep_surf, 0.45).addApo(.{
            .name = "thoracolumbar_sacral_fascia",
            .origin_curve = crv(.{ offK(anc.sacrum_crest[0], k, 0, 0, -0.0010), offK(anc.sacrum_crest[1], k, 0, 0, -0.0010), offK(lerpV(anc.sacrum_crest[1], anc.sacrum_crest[2], 0.55), k, 0, 0, -0.0008) }),
            .insert_curve = crv(.{ anc.psis[si], anc.sacrum_lat[si][1], lerpV(anc.sacrum_lat[si][1], anc.sacrum_lat[si][2], 0.55) }),
            .mid_bias = v3(0.0, 0.0, -0.0018 * k),
            .outward_hint = ms.safeNorm(v3(side * 0.14, -0.02, -0.99), v3(0, 0, -1)),
            .bone_clearance_mm = 1.6,
            .thickness = 0.0016,
            .nu = 10,
            .nv = 10,
        });

        {
            const lat_orig_raw = [_]Vec3{
                offK(lerpV(anc.spinous[12], anc.spinous[11], 0.35), k, 0, 0, -0.0018),
                offK(anc.spinous[13], k, 0, 0, -0.0018),
                offK(anc.spinous[15], k, 0, 0, -0.0018),
                offK(anc.spinous[17], k, 0, 0, -0.0018),
                offK(anc.spinous[19], k, 0, 0, -0.0018),
                offK(anc.spinous[21], k, 0, 0, -0.0018),
                offK(anc.spinous[23], k, 0, 0, -0.0018),
                offK(anc.sacrum_crest[0], k, 0, 0, -0.0018),
                lerpV(anc.sacrum_crest[1], anc.sacrum_lat[si][1], 0.56),
                anc.psis[si],
                anc.iliac_crest[si][7],
                anc.iliac_crest[si][6],
                anc.iliac_crest[si][5],
                anc.iliac_crest[si][4],
            };
            const lat_ins_raw = [_]Vec3{
                bg.sub(hum_down.mul(0.008 * k)),
                bg.sub(hum_down.mul(0.002 * k)),
                bg.add(hum_down.mul(0.004 * k)),
                bg.add(hum_down.mul(0.010 * k)),
                bg.add(hum_down.mul(0.016 * k)),
            };
            const M: usize = 17;
            var orig_eq: [M]Vec3 = undefined;
            var ins_eq: [M]Vec3 = undefined;
            ms.resampleCurve(&lat_orig_raw, &orig_eq);
            ms.resampleCurve(&lat_ins_raw, &ins_eq);

            const rib_guide_raw = [_]Vec3{
                offK(lerpV(anc.scapula_inf[si], anc.hum_shaft[si][0], 0.30), k, side * 0.010, 0.005, -0.0115),
                offK(lerpV(anc.scapula_inf[si], anc.rib_lat[si][5], 0.44), k, side * 0.012, -0.002, -0.0120),
                offK(lerpV(anc.rib_post_angle[si][7], anc.rib_lat[si][6], 0.52), k, side * 0.012, -0.001, -0.0125),
                offK(lerpV(anc.rib_post_angle[si][9], anc.rib_lat[si][7], 0.56), k, side * 0.012, 0.0, -0.0120),
                offK(lerpV(anc.rib_post_angle[si][11], anc.rib_10_12_tip[si][0], 0.58), k, side * 0.012, 0.002, -0.0115),
                offK(anc.rib_10_12_tip[si][0], k, side * 0.011, -0.004, -0.0105),
                offK(anc.rib_10_12_tip[si][0], k, side * 0.014, -0.011, -0.0070),
                offK(anc.rib_lat[si][7], k, side * 0.014, -0.012, -0.0015),
                offK(anc.rib_lat[si][6], k, side * 0.013, -0.010, 0.0038),
            };
            var guide_eq: [M]Vec3 = undefined;
            ms.resampleCurve(&rib_guide_raw, &guide_eq);

            var lat_mid: [M]Vec3 = undefined;
            for (0..M) |i| {
                const uf = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(M - 1));
                const chord = lerpV(orig_eq[i], ins_eq[i], 0.50);
                lat_mid[i] = chord.add(guide_eq[i].sub(chord).mul(ms.lerp(1.12, 1.07, ms.smoothstep(0.65, 1.0, uf))));
            }
            try s_arm.withDrape(&deep_surf, 1.45).withBio(lat_bio).addSheet(.{
                .name = "latissimus_dorsi_main",
                .origin_curve = crv(&orig_eq),
                .insert_curve = crv(&ins_eq),
                .mid_curve = crv(&lat_mid),
                .outward_hint = dir3(side * 0.44, -0.02, -0.898),
                .bone_clearance_mm = 3.0,
                .thickness_out = 0.0138,
                .thickness_in = 0.0042,
                .edge_thick = 0.0019,
                .t_mtj0 = 0.16,
                .t_mtj1 = 0.85,
                .mtj_feather = 0.14,
                .mtj0_u_curve = &.{ 0.04, 0.045, 0.09, 0.24, 0.44, 0.49, 0.25, 0.10, 0.06 },
                .thick_u_curve = &.{ 1.10, 1.18, 1.14, 1.00, 0.92, 0.94, 1.12, 1.08, 0.86 },
                .peak_v = 0.56,
                .fascicle_grooves = 7,
                .nu = 32,
                .nv = 26,
                .color_tone = 0.44,
                .epimysium = 0.22,
                .shader_pennation = 0.33,
            });
        }
    }

    var mid_surf = try mb.captureLayerSurface();
    defer mid_surf.deinit();

    const s_trap = mb.scope(.{ .origin_part = axis_mask, .insert_part = torso_mask, .wrap_part = axis_mask, .part0 = .torso, .part1 = .head_neck }).withOutward(0.21, 0.21).withDrape(&mid_surf, 2.05).withBio(trap_bio);
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const st_drop = 0.84 * sp.stylize_anime;
        const trap_st = 1.0 - 0.68 * sp.stylize_anime;
        const mid_st = 1.0 - 0.42 * sp.stylize_anime;

        const trap_orig_raw = [_]Vec3{
            lerpV(lerpV(anc.superior_nuchal_line[si][0], anc.superior_nuchal_line[si][2], 0.32), anc.spinous[4], st_drop),
            lerpV(lerpV(anc.superior_nuchal_line[si][0], anc.superior_nuchal_line[si][1], 0.34), anc.spinous[4], st_drop),
            lerpV(offK(anc.inion, k, 0, 0, -0.0012), anc.spinous[4], st_drop),
            offK(lerpV(anc.spinous[2], anc.spinous[5], st_drop * 0.85), k, 0, 0, -0.0018),
            offK(lerpV(anc.spinous[4], anc.spinous[5], st_drop * 0.42), k, 0, 0, -0.0018),
            offK(anc.spinous[5], k, 0, 0, -0.0020),
            offK(anc.spinous[6], k, 0, 0, -0.0022),
            offK(anc.spinous[7], k, 0, 0, -0.0022),
            offK(anc.spinous[8], k, 0, 0, -0.0020),
            offK(anc.spinous[10], k, 0, 0, -0.0020),
            offK(anc.spinous[12], k, 0, 0, -0.0020),
            offK(anc.spinous[14], k, 0, 0, -0.0020),
            offK(anc.spinous[16], k, 0, 0, -0.0020),
            offK(anc.spinous[17], k, 0, 0, -0.0020),
            offK(anc.spinous[18], k, 0, 0, -0.0020),
        };

        const sp_root = anc.scapula_spine[si][0];
        const sp_m1 = anc.scapula_spine[si][1];
        const sp_m2 = anc.scapula_spine[si][2];
        const sp_m3 = anc.scapula_spine[si][3];
        const trap_ins_raw = [_]Vec3{
            offK(lerpV(anc.clavicle_curve[si][4], anc.clavicle_curve[si][5], 0.55), k, 0, 0.0018, -0.0038),
            offK(anc.clavicle_curve[si][5], k, 0, 0.0020, -0.0034),
            offK(anc.clavicle_curve[si][6], k, 0, 0.0026, -0.0024),
            offK(anc.acromion[si], k, 0, 0.0030, -0.0018),
            offK(sp_m3, k, 0, 0.0034, -0.0012),
            offK(sp_m2, k, 0, 0.0034, -0.0010),
            offK(lerpV(sp_m2, sp_m1, 0.52), k, 0, 0.0032, -0.0012),
            offK(sp_m1, k, 0, 0.0026, -0.0014),
            offK(lerpV(sp_m1, sp_root, 0.35), k, 0, 0.0016, -0.0018),
            offK(lerpV(sp_m1, sp_root, 0.70), k, 0, 0.0002, -0.0020),
            offK(sp_root, k, -side * 0.0012, -0.0016, -0.0022),
        };

        const MT: usize = 17;
        var t_orig: [MT]Vec3 = undefined;
        var t_ins: [MT]Vec3 = undefined;
        ms.resampleCurve(&trap_orig_raw, &t_orig);
        ms.resampleCurve(&trap_ins_raw, &t_ins);

        var t_mid: [MT]Vec3 = undefined;
        const bez_gain: f32 = 1.05 + 0.70 * sp.stylize_anime;
        for (0..MT) |i| {
            const uf = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(MT - 1));
            const chord = lerpV(t_orig[i], t_ins[i], 0.50);
            const upper_w = 1.0 - ms.smoothstep(0.0, 0.30, uf);
            const lower_taut = 1.0 - 0.45 * ms.smoothstep(0.55, 1.0, uf);
            const dorsal_guide = chord.add(v3(
                side * 0.0010 * k * ms.smoothstep(0.60, 1.0, uf),
                0.0024 * k * (1.0 - uf) * mid_st,
                -(0.0088 * k * mid_st * lower_taut + 0.0042 * k * @sin(uf * std.math.pi)),
            ));
            const collar_corner = v3(
                side * (sp.neck_rx * (0.86 + 0.13 * sp.sex) + 0.019 * (uf / 0.30) * k),
                sp.y_clavicle + (0.0060 + 0.0190 * (1.0 - sp.stylize_anime) * (0.58 + 0.42 * sp.sex)) * k,
                lerpV(t_orig[i], t_ins[i], 0.42).z - 0.0066 * k * (0.55 + 0.45 * trap_st),
            );
            const guide_pt = lerpV(dorsal_guide, collar_corner, upper_w * upper_w);
            t_mid[i] = chord.add(guide_pt.sub(chord).mul(ms.lerp(1.06, bez_gain, upper_w)));
        }

        const up_th = 0.52 + 0.48 * trap_st;
        const trap_thick_curve = [_]f32{ 0.60 * up_th, 0.82 * up_th, 0.98 * (0.65 + 0.35 * trap_st), 1.12, 1.08, 0.96, 0.84, 0.66, 0.36 };
        try s_trap.addSheet(.{
            .name = "trapezius",
            .origin_curve = crv(&t_orig),
            .insert_curve = crv(&t_ins),
            .mid_curve = crv(&t_mid),
            .outward_hint = dir3(side * 0.14, 0.12, -0.983),
            .bone_clearance_mm = 5.4 * (1.0 - 0.56 * sp.stylize_anime),
            .thickness_out = 0.0110,
            .thickness_in = 0.0022,
            .edge_thick = 0.0019,
            .t_mtj0 = 0.055,
            .t_mtj1 = 0.86,
            .mtj_feather = 0.075,
            .mtj0_u_curve = &.{ 0.05, 0.04, 0.065, 0.145, 0.095, 0.042, 0.038, 0.058, 0.18 },
            .mtj1_u_curve = &.{ 0.89, 0.89, 0.88, 0.87, 0.86, 0.83, 0.78, 0.77, 0.80 },
            .thick_u_curve = &trap_thick_curve,
            .peak_v = 0.50,
            .fascicle_grooves = 8,
            .nu = 32,
            .nv = 26,
            .color_tone = 0.60,
            .epimysium = 0.16,
            .shader_pennation = 0.33,
        });
    }
}
