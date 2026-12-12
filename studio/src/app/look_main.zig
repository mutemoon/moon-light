const std = @import("std");
const builtin = @import("builtin");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const params_mod = @import("../core/params.zig");
const ansur = @import("../core/ansur2.zig");
const jobs = @import("../core/jobs.zig");
const anat_bones = @import("../anatomy/bones/mod.zig");
const anat_muscles = @import("../anatomy/muscles/mod.zig");
const trace_mod = @import("../anatomy/trace.zig");
const character = @import("../pipeline/character.zig");
const overlay_gen = @import("../pipeline/overlay_gen.zig");
const pose_mod = @import("../anatomy/pose.zig");
const vk_stage = @import("../render/offscreen.zig");
const gpu_wrap = @import("../render/gpu_wrap.zig");
const widgets = @import("../ui/widgets.zig");
const state_mod = @import("../ui/state.zig");
const panel_ui = @import("../ui/panel.zig");
const win_vk = if (builtin.os.tag == .windows) @import("win_vk") else struct {
    pub fn load() bool {
        return true;
    }
};

const Vec3 = math.Vec3;
const Panel = vk_stage.Panel;
const CamSpec = vk_stage.CamSpec;

fn v3(x: f32, y: f32, z: f32) Vec3 {
    return Vec3.init(x, y, z);
}
fn n3(x: f32, y: f32, z: f32) Vec3 {
    return Vec3.init(x, y, z).norm();
}
fn bumpAudit(max_g: *f32, worst: *[]const u8, sum: *f32, a: anytype) void {
    if (a.max_gap_mm > max_g.*) {
        max_g.* = a.max_gap_mm;
        worst.* = a.worst_muscle;
    }
    sum.* += a.meanGapMm();
}

fn renderBoneInspection(gpa: std.mem.Allocator, io: std.Io, sp: spec.CharSpec, region: anat_bones.BoneRegion, out_path: []const u8) !void {
    var b = try character.buildBonesOnly(gpa, sp, .a_pose, region);
    defer b.compiled.deinit();
    var stage = try vk_stage.OffscreenStage.init(gpa, &b.compiled, 1800, 1200);
    defer stage.deinit();
    const cams = vk_stage.boneInspectCams(sp, region, .{ .bone = true, .skin = .none }, 0.35);
    try stage.renderGridSheet(io, out_path, 1800, 1200, 3, 2, &cams, b.pose.head_fwd, b.pose.head_right, b.pose.head_up, .{ 0.11, 0.13, 0.16 }, .{ 70, 78, 92 });
    std.debug.print("{{\"bone_region\":\"{s}\",\"preset\":\"{s}\",\"bone_verts\":{d},\"bone_quads\":{d},\"proxies\":{d},\"out\":\"{s}\"}}\n", .{ @tagName(region), sp.name, b.bone_verts, b.bone_quads, b.proxy_count, out_path });
}

fn makeScaledSpec(name: []const u8, sex: f32, muscle: f32, fat: f32, target_h: f32, sh_mul: f32, ch_mul: f32, wa_mul: f32, hp_mul: f32) spec.CharSpec {
    var sp = ansur.deriveSpec(name, sex, 0.0, muscle, fat, .anatomy_pure, false);
    const scale_h = target_h / sp.height;
    sp.height = target_h;
    inline for (.{ "head_h", "head_w", "head_d", "y_ankle", "y_calf_peak", "y_knee", "y_crotch", "y_hip_joint", "y_hip_wide", "y_iliac", "y_waist", "y_underbust", "y_bust", "y_axilla", "y_shoulder", "y_clavicle", "y_neck_base", "y_chin", "upper_arm_len", "forearm_len", "hand_len", "foot_len", "chest_rz", "waist_rz", "hip_rz_front", "hip_rz_back", "thigh_rx", "thigh_rz", "knee_r", "calf_rx", "calf_rz", "ankle_rx", "ankle_rz" }) |f| @field(sp, f) *= scale_h;
    sp.shoulder_x *= sh_mul * scale_h;
    sp.chest_rx *= ch_mul * scale_h;
    sp.waist_rx *= wa_mul * scale_h;
    sp.hip_rx *= hp_mul * scale_h;
    sp.hip_x *= hp_mul * scale_h;
    return sp;
}

fn withMass(base: spec.CharSpec, name: []const u8, mass: f32) spec.CharSpec {
    var sp = base;
    sp.name = name;
    sp.muscle_mass = mass;
    return sp;
}

fn renderMuscleInspection(gpa: std.mem.Allocator, io: std.Io, sp_in: spec.CharSpec, region: anat_muscles.MuscleRegion, out_path: []const u8) !void {
    vk_stage.ensureParentDir(io, out_path);
    var bone_base = try character.BoneBaseCache.init(gpa, sp_in, .a_pose);
    defer bone_base.deinit();
    const masses = [3]f32{ sp_in.muscle_mass, 0.55, 1.55 };
    var ms: [3]character.MuscleInspectResult = undefined;
    for (masses, 0..) |m, mi| {
        errdefer for (ms[0..mi]) |*x| x.compiled.deinit();
        ms[mi] = try character.buildMusclesOnBase(gpa, &bone_base, withMass(sp_in, sp_in.name, m), region);
    }
    defer for (&ms) |*x| x.compiled.deinit();

    var stage = try vk_stage.OffscreenStage.init(gpa, &ms[0].compiled, 1800, 1200);
    defer stage.deinit();
    const cams = vk_stage.muscleInspectCams(sp_in, region, .{ .bone = true, .muscle = true, .skin = .none }, 0.28);
    const out_rgb = try stage.renderVariantGrid6(1800, 1200, cams, .{ .{ 0.11, 0.13, 0.16 }, .{ 0.10, 0.12, 0.16 }, .{ 0.12, 0.13, 0.16 } }, ms[0].pose.head_fwd, ms[0].pose.head_right, ms[0].pose.head_up, &ms[1].compiled, &ms[2].compiled);
    defer gpa.free(out_rgb);
    try stage.saveRgbPng(io, out_path, out_rgb, 1800, 1200);
    std.debug.print("{{\"muscle_region\":\"{s}\",\"preset\":\"{s}\",\"muscles\":{d},\"muscle_verts\":{d},\"muscle_quads\":{d},\"attach_samples\":{d},\"mean_gap_mm\":{d:.3},\"max_gap_mm\":{d:.3},\"worst_muscle\":\"{s}\",\"atr_max_gap_mm\":{d:.3},\"hyp_max_gap_mm\":{d:.3},\"out\":\"{s}\"}}\n", .{ @tagName(region), sp_in.name, ms[0].muscle_count, ms[0].muscle_verts, ms[0].muscle_quads, ms[0].audit.sample_count, ms[0].audit.meanGapMm(), ms[0].audit.max_gap_mm, ms[0].audit.worst_muscle, ms[1].audit.max_gap_mm, ms[2].audit.max_gap_mm, out_path });
}

fn renderDetailSheet(gpa: std.mem.Allocator, io: std.Io, stage: *vk_stage.OffscreenStage, sp_in: spec.CharSpec, out_path: []const u8, json_key: []const u8, cams_in: [8]CamSpec, bg: [3]f32, div_col: [3]u8, print_foot_diff: bool, add_y_shift: bool) !void {
    var sp = sp_in;
    sp.include_hair = false;
    var ch = try character.build(gpa, sp, .a_pose, 2, false);
    defer ch.compiled.deinit();
    var cams = cams_in;
    if (add_y_shift) for (&cams) |*c| {
        c.at.y += ch.pose.y_shift;
    };
    stage.uploadMesh(&ch.compiled);
    try stage.renderGridSheet(io, out_path, 2400, 1440, 4, 2, &cams, ch.pose.head_fwd, ch.pose.head_right, ch.pose.head_up, bg, div_col);
    std.debug.print("{{\"{s}\":\"{s}\",\"preset\":\"{s}\",\"cage_quads\":{d},\"non_manifold_edges\":{d},\"degenerate_quads\":{d},\"max_penetration_mm\":{d:.3},\"exposed_bone_verts\":{d},\"exposed_muscle_verts\":{d}", .{ json_key, out_path, sp.name, ch.manifold.quads, ch.manifold.non_manifold_edges, ch.manifold.degenerate_quads, ch.wrap.max_penetration_mm, ch.wrap.exposed_bone_verts, ch.wrap.exposed_muscle_verts });
    if (print_foot_diff) std.debug.print(",\"foot_height_diff_mm\":{d:.3}", .{ch.pose.foot_height_diff_mm});
    std.debug.print("}}\n", .{});
}

fn renderFootSheet(gpa: std.mem.Allocator, io: std.Io, stage: *vk_stage.OffscreenStage, sp: spec.CharSpec, out_path: []const u8) !void {
    const an_l = sp.joints()[@backingInt(spec.Bone.foot_l)];
    const smy = (sp.y_knee + 0.04) * 0.50;
    const at_ll = v3(sp.joints()[@backingInt(spec.Bone.foot_r)].x, sp.y_knee * 0.50, 0.015);
    const bm: vk_stage.LayerFlags = .{ .bone = true, .muscle = true, .skin = .none };
    const sk: vk_stage.LayerFlags = .{ .skin = .opaque_skin };
    const cams = [8]CamSpec{
        .{ .at = at_ll, .yaw = -90, .pitch = 0, .dist = 2.86, .fov = 10.6, .layers = bm, .outline = 0.30, .light_dir = n3(-0.76, 0.50, 0.41) },
        .{ .at = v3(an_l.x, 0.056, 0.040), .yaw = -48, .pitch = 12, .dist = 0.46, .fov = 25, .layers = bm, .outline = 0.32, .light_dir = n3(-0.58, 0.52, 0.62) },
        .{ .at = v3(0, smy - 0.015, -0.018), .yaw = 180, .pitch = 4, .dist = 1.18, .fov = 25, .layers = bm, .outline = 0.30, .light_dir = n3(0.38, 0.46, -0.80) },
        .{ .at = v3(an_l.x, 0.028, 0.058), .yaw = 24, .pitch = 32, .dist = 0.40, .fov = 25, .mode = .wire_clay, .layers = sk, .outline = 0, .light_dir = n3(0.42, 0.68, 0.60) },
        .{ .at = at_ll, .yaw = -90, .pitch = 0, .dist = 2.86, .fov = 10.6, .mode = .clay, .layers = sk, .outline = 0, .light_dir = n3(-0.74, 0.52, 0.42) },
        .{ .at = v3(0, 0.045, 0.028), .yaw = 166, .pitch = -38, .dist = 0.68, .fov = 26, .mode = .clay, .layers = sk, .outline = 0, .light_dir = n3(-0.46, -0.58, -0.67) },
        .{ .at = v3(0, smy - 0.010, 0.015), .yaw = 0, .pitch = 8, .dist = 1.38, .fov = 26, .mode = .clay, .layers = sk, .outline = 0, .light_dir = n3(0.45, 0.52, 0.72) },
        .{ .at = v3(0, smy - 0.010, -0.014), .yaw = 180, .pitch = 4, .dist = 1.38, .fov = 26, .mode = .clay, .layers = sk, .outline = 0, .light_dir = n3(0.42, 0.45, -0.79) },
    };
    try renderDetailSheet(gpa, io, stage, sp, out_path, "foot_sheet", cams, .{ 0.08, 0.09, 0.11 }, .{ 64, 70, 82 }, true, false);
}

fn styleBg(sp: spec.CharSpec) [3]f32 {
    return if (sp.stylize_anime > 0.5) .{ 0.14, 0.16, 0.20 } else .{ 0.09, 0.10, 0.13 };
}
fn renderNeckSheet(gpa: std.mem.Allocator, io: std.Io, stage: *vk_stage.OffscreenStage, sp: spec.CharSpec, out_path: []const u8) !void {
    const k = sp.height / 1.629;
    const y_mid = (sp.y_clavicle + sp.y_chin) * 0.5 + 0.008 * k;
    const bm: vk_stage.LayerFlags = .{ .bone = true, .muscle = true, .skin = .none };
    const sk: vk_stage.LayerFlags = .{ .skin = .opaque_skin };
    var cams: [8]CamSpec = undefined;
    cams[0..4].* = .{
        .{ .at = v3(0, y_mid, 0.005 * k), .yaw = 0, .pitch = 2, .dist = 0.86 * k, .fov = 25, .layers = bm, .outline = 0.30, .light_dir = n3(0.44, 0.52, 0.73) },
        .{ .at = v3(0, y_mid + 0.010 * k, -0.005 * k), .yaw = 90, .pitch = 0, .dist = 1.56 * k, .fov = 13.5, .layers = bm, .outline = 0.28, .light_dir = n3(0.76, 0.48, 0.44) },
        .{ .at = v3(0, y_mid + 0.006 * k, -0.012 * k), .yaw = 180, .pitch = 3, .dist = 0.88 * k, .fov = 25, .layers = bm, .outline = 0.30, .light_dir = n3(0.42, 0.50, -0.76) },
        .{ .at = v3(0, y_mid + 0.012 * k, 0.006 * k), .yaw = 32, .pitch = -6, .dist = 0.78 * k, .fov = 25, .mode = .wire_clay, .layers = sk, .outline = 0, .light_dir = n3(0.48, 0.56, 0.67) },
    };
    for (0..3) |i| {
        cams[4 + i] = cams[i];
        cams[4 + i].mode = .clay;
        cams[4 + i].layers = sk;
        cams[4 + i].outline = 0;
    }
    cams[4].light_dir = n3(0.46, 0.54, 0.70);
    cams[5].light_dir = n3(0.74, 0.50, 0.45);
    cams[7] = .{ .at = cams[3].at, .yaw = 30, .pitch = 2, .dist = 0.82 * k, .fov = 25, .mode = .toon, .layers = sk, .outline = 0.90, .light_dir = n3(0.45, 0.50, 0.74) };
    try renderDetailSheet(gpa, io, stage, sp, out_path, "neck_sheet", cams, styleBg(sp), .{ 68, 75, 88 }, false, true);
}

fn renderGluteSheet(gpa: std.mem.Allocator, io: std.Io, stage: *vk_stage.OffscreenStage, sp: spec.CharSpec, out_path: []const u8) !void {
    const k = sp.height / 1.629;
    const at = v3(0, sp.y_crotch + 0.030 * k, -0.020 * k);
    const base = [4]struct { y: f32, p: f32, d: f32, f: f32, l: Vec3 }{ .{ .y = 180, .p = 3, .d = 1.25 * k, .f = 25, .l = n3(0.42, 0.55, -0.72) }, .{ .y = 90, .p = 0, .d = 2.30 * k, .f = 13.5, .l = n3(0.74, 0.50, -0.45) }, .{ .y = 145, .p = 6, .d = 1.20 * k, .f = 25, .l = n3(0.50, 0.55, -0.66) }, .{ .y = 160, .p = -14, .d = 1.15 * k, .f = 25, .l = n3(0.40, 0.60, -0.70) } };
    var cams: [8]CamSpec = undefined;
    for (0..8) |i| {
        const b = base[i % 4];
        cams[i] = .{ .at = at, .yaw = b.y, .pitch = b.p, .dist = b.d, .fov = b.f, .mode = if (i < 4) .toon else .clay, .layers = .{ .skin = .opaque_skin }, .outline = if (i < 4) 0.90 else 0, .light_dir = b.l };
    }
    try renderDetailSheet(gpa, io, stage, sp, out_path, "glute_sheet", cams, styleBg(sp), .{ 68, 75, 88 }, false, true);
}

fn printNeckLandmarks(gpa: std.mem.Allocator, sp: spec.CharSpec) !void {
    var base = try character.BoneBaseCache.init(gpa, sp, .a_pose);
    defer base.deinit();
    const a = &base.anchors;
    const deg = 180.0 / std.math.pi;
    const notch = a.sternum_line[0];
    const med = a.clavicle_curve[0][0];
    const ac = a.clavicle_curve[0][6];
    const mast = a.mastoid[0];
    const chin = a.chin_menton;
    const lat = ac.x - med.x;
    const clav_d = ac.sub(med);
    const out = std.debug.print;
    out("{{\"preset\":\"{s}\",\"head_h\":{d:.2},\"neck_len_hu\":{d:.3},\n \"clav_len\":{d:.2},\"clav_retro_deg\":{d:.1},\"clav_elev_deg\":{d:.1},\"clav_med_x\":{d:.2},\n \"notch\":[{d:.2},{d:.2}],\"chin\":[{d:.2},{d:.2}],\"mastoid\":[{d:.2},{d:.2},{d:.2}],\"acromion\":[{d:.2},{d:.2},{d:.2}],\n \"notch_ahead_chin\":{d:.2},\"clavmed_ahead_notch\":{d:.2},\"acromion_behind_mastoid\":{d:.2},\"scm_side_deg\":{d:.1},\"scm_front_deg\":{d:.1},\n \"hyoid\":[{d:.2},{d:.2}],\"c7_spin\":[{d:.2},{d:.2}],\"inlet_depth\":{d:.2},\n \"cerv_body_z\":[", .{ sp.name, sp.head_h * 100, (chin.y - notch.y) / sp.head_h, @sqrt(clav_d.dot(clav_d)) * 100, std.math.atan2(med.z - ac.z, lat) * deg, std.math.atan2(ac.y - med.y, @sqrt(lat * lat + (med.z - ac.z) * (med.z - ac.z))) * deg, med.x * 100, notch.y * 100, notch.z * 100, chin.y * 100, chin.z * 100, mast.x * 100, mast.y * 100, mast.z * 100, ac.x * 100, ac.y * 100, ac.z * 100, (notch.z - chin.z) * 100, (med.z - notch.z) * 100, (mast.z - ac.z) * 100, std.math.atan2(mast.y - notch.y, notch.z - mast.z) * deg, std.math.atan2(mast.y - notch.y, mast.x) * deg, a.hyoid.y * 100, a.hyoid.z * 100, a.spinous[6].y * 100, a.spinous[6].z * 100, (notch.z - a.vert_body[7].z) * 100 });
    for (0..8) |i| out("{d:.2}{s}", .{ a.vert_body[i].z * 100, if (i < 7) "," else "" });
    out("],\"cerv_body_y\":[", .{});
    for (0..8) |i| out("{d:.2}{s}", .{ a.vert_body[i].y * 100, if (i < 7) "," else "" });
    out("]}}\n", .{});
}

fn pickPreset(name: []const u8, anime_fb: spec.CharSpec) spec.CharSpec {
    if (std.mem.eql(u8, name, "male")) return ansur.presetRealMale();
    if (std.mem.eql(u8, name, "female")) return ansur.presetRealFemale();
    return anime_fb;
}

fn drawAndSaveUiFrame(gpa: std.mem.Allocator, io: std.Io, stage: *vk_stage.OffscreenStage, pipe: *const character.CharacterPipeline, st: *state_mod.StudioState, panel_cfg: Panel, path: []const u8) !void {
    var base_ui = stage.ui_ov.beginFrame(1440, 860, 720.0, 1.0, 0, 0, false, false);
    var ui_in: widgets.InputState = .{};
    var su: widgets.StudioUi = .{ .u = &base_ui, .in = &ui_in };
    const tel = panel_ui.telemetryFromPipeline(pipe);
    panel_ui.draw(&su, st, &tel);
    const ch = &pipe.built.?;
    const rgb = try stage.renderSheetEx(1440, 860, &.{panel_cfg}, ch.pose.head_fwd, ch.pose.head_right, ch.pose.head_up, .{ 0.12, 0.14, 0.18 }, &pipe.trace, true);
    defer gpa.free(rgb);
    try stage.saveRgbPng(io, path, rgb, 1440, 860);
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    jobs.initGlobal(io);
    defer jobs.deinitGlobal();

    var pose_kind: pose_mod.PoseKind = .contrapposto;
    var preset_name: []const u8 = "anime";
    var preset_override: ?params_mod.PresetId = null;
    var bone_only: ?anat_bones.BoneRegion = null;
    var muscle_only: ?anat_muscles.MuscleRegion = null;
    const Mode = enum { full, foot, neck, glute, landmarks, process, ui_preview, vfxtex, bench };
    var mode_flag: Mode = .full;
    var dump_snap: ?[]const u8 = null;
    var snap_out: ?[]const u8 = null;
    var out_override: ?[]const u8 = null;
    var ov: params_mod.CliOverrides = .{};

    var args = try init.minimal.args.iterateAllocator(gpa);
    defer args.deinit();
    _ = args.next();
    while (args.next()) |a| {
        if (std.mem.eql(u8, a, "apose")) pose_kind = .a_pose else if (std.mem.eql(u8, a, "contrapposto")) pose_kind = .contrapposto else if (std.mem.eql(u8, a, "female") or std.mem.eql(u8, a, "male")) preset_name = a else if (std.mem.eql(u8, a, "anime") or std.mem.eql(u8, a, "genshin")) preset_name = "anime";
        if (params_mod.PresetId.parseCli(a)) |pid| preset_override = pid;
        inline for (.{ .{ "--foot", .foot }, .{ "--neck", .neck }, .{ "--glute", .glute }, .{ "--landmarks", .landmarks }, .{ "--process", .process }, .{ "--ui-preview", .ui_preview }, .{ "--vfxtex", .vfxtex }, .{ "--bench", .bench } }) |fm| if (std.mem.eql(u8, a, fm[0])) {
            mode_flag = fm[1];
        };
        if (jobs.argVal(a, "--dump-snap=")) |v| dump_snap = v else if (jobs.argVal(a, "--snap-out=")) |v| snap_out = v else if (jobs.argVal(a, "--preset=")) |v| preset_override = params_mod.PresetId.parseCli(v) else if (jobs.argVal(a, "--out=")) |v| out_override = v else if (jobs.argVal(a, "--bone=")) |v| {
            bone_only = std.meta.stringToEnum(anat_bones.BoneRegion, v) orelse .all;
        } else if (jobs.argVal(a, "--muscle=")) |v| {
            muscle_only = std.meta.stringToEnum(anat_muscles.MuscleRegion, v) orelse .all;
        } else _ = ov.parseFlag(a);
    }

    var path_buf: [256]u8 = undefined;
    if (dump_snap) |skind| {
        var sp_p = params_mod.AnatomyParams.fromPreset(preset_override orelse .real_male);
        ov.apply(&sp_p);
        const out_p = snap_out orelse return error.MissingSnapOut;
        return if (std.mem.eql(u8, skind, "bones")) character.dumpBonesSnapshot(gpa, io, sp_p, pose_kind, out_p) else if (std.mem.eql(u8, skind, "anatomy")) character.dumpAnatomySnapshot(gpa, io, sp_p, pose_kind, out_p) else error.InvalidSnapKind;
    }
    if (muscle_only) |mreg| {
        var m_sp = pickPreset(preset_name, ansur.presetRealMale());
        if (ov.mass) |mo| m_sp.muscle_mass = std.math.clamp(mo, 0.45, 1.80);
        return renderMuscleInspection(gpa, io, m_sp, mreg, out_override orelse try std.fmt.bufPrint(&path_buf, "zig-out/studio/muscle_{s}.png", .{@tagName(mreg)}));
    }
    if (bone_only) |reg| return renderBoneInspection(gpa, io, pickPreset(preset_name, ansur.presetRealFemale()), reg, out_override orelse try std.fmt.bufPrint(&path_buf, "zig-out/studio/bone_{s}.png", .{@tagName(reg)}));
    switch (mode_flag) {
        .foot, .glute, .neck => {
            var x_sp = pickPreset(preset_name, if (mode_flag == .foot and out_override == null) ansur.presetRealFemale() else ansur.presetAnimeTeen());
            if (mode_flag != .glute) if (ov.mass) |mo| {
                x_sp.muscle_mass = std.math.clamp(mo, 0.45, 1.80);
            };
            var dummy = try character.buildBonesOnly(gpa, x_sp, .a_pose, if (mode_flag == .foot) .leg else if (mode_flag == .glute) .pelvis else .skull);
            defer dummy.compiled.deinit();
            var stage = try vk_stage.OffscreenStage.init(gpa, &dummy.compiled, 2400, 1440);
            defer stage.deinit();
            const op = out_override orelse try std.fmt.bufPrint(&path_buf, "zig-out/studio/{s}_sheet.png", .{@tagName(mode_flag)});
            return switch (mode_flag) {
                .foot => renderFootSheet(gpa, io, &stage, x_sp, op),
                .glute => renderGluteSheet(gpa, io, &stage, x_sp, op),
                else => renderNeckSheet(gpa, io, &stage, x_sp, op),
            };
        },
        .landmarks => {
            const l_sp = ansur.deriveFromParams(params_mod.AnatomyParams.fromPreset(preset_override orelse .anime_teen));
            try printNeckLandmarks(gpa, l_sp);
            anat_bones.bone_skull.printCraniometry(l_sp);
            return;
        },
        .process => return renderSculptProcessSheet(gpa, io, out_override orelse "zig-out/studio/sculpt_process.png"),
        .ui_preview => return renderStudioUiPreview(gpa, io),
        .vfxtex => return renderVfxTexPages(gpa, io),
        .bench => return runPipelineBench(gpa, io),
        .full => {},
    }

    const sp = pickPreset(preset_name, ansur.presetAnimeTeen());
    var ch = try character.build(gpa, sp, pose_kind, 2, true);
    defer ch.compiled.deinit();
    var stage = try vk_stage.OffscreenStage.init(gpa, &ch.compiled, 2400, 1600);
    defer stage.deinit();
    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};

    const hc = ch.pose.head_center;
    const hf = ch.pose.head_fwd;
    const hr = ch.pose.head_right;
    const hu = ch.pose.head_up;
    const body_mid = v3(0, sp.height * 0.51, 0);
    const key_light = n3(0.45, 0.50, 0.74);

    inline for (.{ .{ true, ansur.presetRealFemale(), "zig-out/studio/bone_atlas.png" }, .{ false, ansur.presetRealMale(), "zig-out/studio/muscle_atlas.png" } }) |it| {
        const is_b = it[0];
        const asp = it[1];
        var ab = if (is_b) try character.buildBonesOnly(gpa, asp, .a_pose, .all) else try character.buildMusclesOnly(gpa, asp, .a_pose, .all);
        defer ab.compiled.deinit();
        stage.uploadMesh(&ab.compiled);
        const rjs = asp.joints();
        const rsh = rjs[@backingInt(spec.Bone.upper_arm_l)];
        const rwr = rjs[@backingInt(spec.Bone.hand_l)];
        const bm = v3(0, asp.height * 0.51, 0);
        const arm_at = v3(rsh.x * (if (is_b) @as(f32, 0.78) else 0.90), (rsh.y + rwr.y) * 0.5 + (if (is_b) @as(f32, 0.05) else 0.02), 0);
        const rows = if (is_b) [8]vk_stage.CamRow{
            .{ .at = bm, .y = 0, .p = 2, .d = 3.45, .f = 28 },                           .{ .at = bm, .y = 34, .p = 4, .d = 3.45, .f = 28 },                                .{ .at = bm, .y = 180, .p = 2, .d = 3.45, .f = 28 },     .{ .at = v3(0, asp.headCenterY() - 0.008, 0.01), .y = 32, .p = 5, .d = 0.56, .f = 26 },
            .{ .at = v3(0, asp.y_bust - 0.04, 0), .y = 34, .p = 6, .d = 1.28, .f = 28 }, .{ .at = v3(0, asp.y_hip_joint + 0.02, 0), .y = 34, .p = 14, .d = 0.78, .f = 27 }, .{ .at = arm_at, .y = 152, .p = 8, .d = 1.38, .f = 28 }, .{ .at = v3(0, asp.y_knee + 0.04, 0), .y = 36, .p = 6, .d = 1.98, .f = 28 },
        } else [8]vk_stage.CamRow{
            .{ .at = bm, .y = 0, .p = 2, .d = 3.70, .f = 28 },                               .{ .at = bm, .y = 34, .p = 4, .d = 3.70, .f = 28 },                                .{ .at = bm, .y = 180, .p = 2, .d = 3.70, .f = 28 },    .{ .at = v3(0, asp.y_clavicle + 0.04, 0.02), .y = 30, .p = 5, .d = 1.05, .f = 26 },
            .{ .at = v3(0, asp.y_waist + 0.07, 0.02), .y = 26, .p = 5, .d = 1.48, .f = 27 }, .{ .at = v3(0, asp.y_waist + 0.10, -0.02), .y = 156, .p = 6, .d = 1.52, .f = 27 }, .{ .at = arm_at, .y = 62, .p = 4, .d = 1.58, .f = 27 }, .{ .at = v3(0, asp.y_knee + 0.05, 0), .y = 148, .p = 4, .d = 2.15, .f = 27 },
        };
        const cams = vk_stage.packCams(8, rows, .{ .bone = true, .muscle = !is_b, .skin = .none }, if (is_b) 0.35 else 0.28);
        try stage.renderGridSheet(io, it[2], 2400, 1600, 4, 2, &cams, ab.pose.head_fwd, ab.pose.head_right, ab.pose.head_up, .{ 0.11, 0.13, 0.16 }, .{ 75, 82, 95 });
        if (is_b) stage.uploadMesh(&ch.compiled);
    }

    var audit_max_gap_mm: f32 = 0.0;
    var audit_sum_mean_mm: f32 = 0.0;
    var audit_worst_muscle: []const u8 = "none";
    var max_tendon_drift_pct: f32 = 0.0;
    {
        const W: u32 = 2400;
        const H: u32 = 1440;
        const pw: u32 = W / 4;
        const ph: u32 = H / 2;
        const out_rgb = try gpa.alloc(u8, @as(usize, W) * H * 3);
        defer gpa.free(out_rgb);
        var sp_m_low = ansur.presetRealMale();
        sp_m_low.muscle_mass = 0.55;
        var m_low = try character.buildMusclesOnly(gpa, sp_m_low, .a_pose, .all);
        defer m_low.compiled.deinit();

        const ml: vk_stage.LayerFlags = .{ .bone = true, .muscle = true, .skin = .none };
        for ([4]spec.CharSpec{ withMass(ansur.presetRealFemale(), "sarcopenic_atrophy_055", 0.55), ansur.presetRealFemale(), withMass(ansur.presetRealMale(), "hypertrophy_155", 1.55), makeScaledSpec("extreme_morph_test", 0.75, 1.15, 0.14, 1.90, 1.18, 1.14, 0.94, 0.88) }, 0..) |msp, ci| {
            var m_inst = try character.buildMusclesOnly(gpa, msp, .a_pose, .all);
            defer m_inst.compiled.deinit();
            stage.uploadMesh(&m_inst.compiled);
            bumpAudit(&audit_max_gap_mm, &audit_worst_muscle, &audit_sum_mean_mm, &m_inst.audit);
            if (ci == 2) {
                const t_lo = m_low.audit.tendons;
                const t_hi = m_inst.audit.tendons;
                for ([4][2]f32{ .{ t_lo.achilles_w_mm, t_hi.achilles_w_mm }, .{ t_lo.patellar_w_mm, t_hi.patellar_w_mm }, .{ t_lo.biceps_distal_w_mm, t_hi.biceps_distal_w_mm }, .{ t_lo.wrist_flexor_w_mm, t_hi.wrist_flexor_w_mm } }) |pr_w| {
                    if (pr_w[0] > 0.1) max_tendon_drift_pct = @max(max_tendon_drift_pct, @abs(pr_w[1] - pr_w[0]) / pr_w[0] * 100.0);
                }
            }
            const mid = v3(0, msp.height * 0.51, 0);
            const dist = msp.height * 2.15;
            const sub = [2]Panel{ .{ .x = 0, .y = 0, .w = pw, .h = ph, .eye = mid.add(v3(dist * 0.42, 0.10, dist * 0.90)), .at = mid, .fov_deg = 27.5, .light_dir = n3(0.55, 0.46, 0.70), .layers = ml, .outline_scale = 0.26, .draw_stage = false }, .{ .x = 0, .y = ph, .w = pw, .h = ph, .eye = mid.add(v3(dist * 0.42, 0.10, -dist * 0.90)), .at = mid, .fov_deg = 27.5, .light_dir = n3(0.50, 0.46, -0.74), .layers = ml, .outline_scale = 0.26, .draw_stage = false } };
            const col_rgb = try stage.renderSheet(pw, H, &sub, m_inst.pose.head_fwd, m_inst.pose.head_right, m_inst.pose.head_up, .{ 0.11, 0.13, 0.17 });
            defer gpa.free(col_rgb);
            vk_stage.blitSubImage(out_rgb, W, col_rgb, pw, H, @intCast(ci * pw), 0);
        }
        var m_tn = try character.buildMusclesOnly(gpa, makeScaledSpec("tall_narrow_atrophy", 0.25, 0.55, 0.12, 1.85, 0.88, 0.90, 0.90, 0.94), .a_pose, .all);
        defer m_tn.compiled.deinit();
        bumpAudit(&audit_max_gap_mm, &audit_worst_muscle, &audit_sum_mean_mm, &m_tn.audit);
        bumpAudit(&audit_max_gap_mm, &audit_worst_muscle, &audit_sum_mean_mm, &ch.attach_audit);
        audit_sum_mean_mm /= 6.0;
        vk_stage.drawGridLines(out_rgb, W, H, 4, 2, .{ 105, 115, 132 });
        try stage.saveRgbPng(io, "zig-out/studio/muscle_morph.png", out_rgb, W, H);
        stage.uploadMesh(&ch.compiled);
    }

    {
        const eye = body_mid.add(v3(0.75, 0.08, 3.35));
        const col_layers = [6]vk_stage.LayerFlags{ .{ .bone = true, .skin = .none }, .{ .bone = true, .muscle = true, .skin = .none }, .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .none }, .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .xray_glass, .xray_alpha = 0.72 }, .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .split_ecorche }, .{ .skin = .opaque_skin } };
        var panels: [6]Panel = undefined;
        for (0..6) |i| panels[i] = .{ .x = @intCast(i * 400), .y = 0, .w = 400, .h = 1000, .eye = eye, .at = body_mid, .fov_deg = 27.5, .light_dir = key_light, .layers = col_layers[i], .outline_scale = if (i < 3) 0.42 else 0.95, .draw_stage = true };
        try stage.renderPanelsSheet(io, "zig-out/studio/anatomy_layers.png", 2400, 1000, 6, 1, &panels, hf, hr, hu, .{ 0.14, 0.16, 0.20 }, .{ 75, 82, 95 });
    }

    {
        const js = sp.joints();
        var jp: [4][3]f32 = undefined;
        for ([4]spec.Bone{ .hand_l, .hand_r, .foot_l, .foot_r }, 0..) |b, bi| jp[bi] = ch.pose.skin_mats[@backingInt(b)].apply(js[@backingInt(b)]);
        const hands_mid = v3((jp[0][0] + jp[1][0]) * 0.5, (jp[0][1] + jp[1][1]) * 0.5 + ch.pose.y_shift - 0.035, (jp[0][2] + jp[1][2]) * 0.5 + 0.02);
        const soles_mid = v3((jp[2][0] + jp[3][0]) * 0.5, 0.025, (jp[2][2] + jp[3][2]) * 0.5 + 0.045);
        const all_l: vk_stage.LayerFlags = .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .opaque_skin };
        var cams: [6]CamSpec = undefined;
        for ([4]struct { y: f32, l: Vec3 }{ .{ .y = 0, .l = n3(0.38, 0.50, 0.78) }, .{ .y = 180, .l = n3(-0.38, 0.50, -0.78) }, .{ .y = 90, .l = n3(0.78, 0.50, -0.38) }, .{ .y = -90, .l = n3(-0.78, 0.50, 0.38) } }, 0..) |it, i| cams[i] = .{ .at = body_mid, .yaw = it.y, .pitch = 1, .dist = 3.45, .fov = 27.5, .layers = all_l, .outline = 0.85, .draw_stage = true, .light_dir = it.l };
        cams[4] = .{ .at = soles_mid, .yaw = 151.7, .pitch = -60.3, .dist = 0.60, .fov = 28, .layers = all_l, .outline = 0.85, .light_dir = n3(0.30, -0.82, -0.48) };
        cams[5] = .{ .at = hands_mid, .yaw = 4.0, .pitch = 6.9, .dist = 1.16, .fov = 28, .layers = all_l, .outline = 0.85, .light_dir = n3(0.35, 0.50, 0.80) };
        try stage.renderGridSheet(io, "zig-out/studio/containment_check.png", 2400, 1200, 3, 2, &cams, hf, hr, hu, .{ 0.14, 0.16, 0.20 }, .{ 75, 82, 95 });
    }

    {
        const bmv: vk_stage.LayerFlags = .{ .bone = true, .muscle = true, .vessel = true, .skin = .none };
        const xr: vk_stage.LayerFlags = .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .xray_glass, .xray_alpha = 0.65 };
        const panels = [4]Panel{
            .{ .x = 0, .y = 0, .w = 1024, .h = 512, .eye = v3(0.38, sp.y_clavicle + 0.12, 0.96), .at = v3(0, sp.y_clavicle + 0.08, 0), .fov_deg = 26, .light_dir = n3(0.50, 0.45, 0.74), .layers = bmv, .outline_scale = 0.40, .draw_stage = false },
            .{ .x = 1024, .y = 0, .w = 1024, .h = 512, .eye = v3(-0.42, sp.y_waist + 0.08, 1.18), .at = v3(0, sp.y_waist + 0.04, 0), .fov_deg = 28, .light_dir = n3(-0.40, 0.48, 0.78), .layers = xr, .outline_scale = 0.40, .draw_stage = false },
            .{ .x = 0, .y = 512, .w = 1024, .h = 512, .eye = v3(0.45, sp.y_bust + 0.02, -1.22), .at = v3(0, sp.y_bust - 0.02, 0), .fov_deg = 28, .light_dir = n3(0.42, 0.48, -0.76), .layers = bmv, .outline_scale = 0.40, .draw_stage = false },
            .{ .x = 1024, .y = 512, .w = 1024, .h = 512, .eye = v3(0.76, sp.y_knee - 0.02, -1.10), .at = v3(0, sp.y_knee - 0.04, 0), .fov_deg = 30, .light_dir = n3(0.55, 0.42, -0.72), .layers = bmv, .outline_scale = 0.40, .draw_stage = false },
        };
        try stage.renderPanelsSheet(io, "zig-out/studio/anatomy_closeup.png", 2048, 1024, 2, 2, &panels, hf, hr, hu, .{ 0.12, 0.14, 0.18 }, .{ 75, 82, 95 });
    }

    var t_cams: [5]CamSpec = undefined;
    for ([5]f32{ 0, 28, 90, 145, 180 }, 0..) |deg, i| t_cams[i] = .{ .at = body_mid, .yaw = deg, .pitch = 1, .dist = 3.55, .fov = 28, .layers = .{ .skin = .opaque_skin }, .outline = 1.0, .draw_stage = true, .light_dir = key_light };
    try stage.renderGridSheet(io, "zig-out/studio/turnaround.png", 2048, 1024, 5, 1, &t_cams, hf, hr, hu, .{ 0.87, 0.89, 0.93 }, .{ 195, 200, 210 });

    var f_cams: [6]CamSpec = undefined;
    for ([6][2]f32{ .{ 0, 2 }, .{ 30, 3 }, .{ 90, 0 }, .{ -30, 3 }, .{ 22, 32 }, .{ -18, -14 } }, 0..) |vw, i| f_cams[i] = .{ .at = hc.add(v3(0, -0.008, 0.01)), .yaw = vw[0], .pitch = vw[1], .dist = 0.82, .fov = 25, .layers = .{ .skin = .opaque_skin }, .outline = 0.85, .light_dir = key_light };
    try stage.renderGridSheet(io, "zig-out/studio/face_sheet.png", 2048, 1024, 3, 2, &f_cams, hf, hr, hu, .{ 0.89, 0.91, 0.95 }, .{ 195, 200, 210 });

    for ([2]bool{ true, false }) |is_rva| {
        const W: u32 = if (is_rva) 2100 else 2400;
        const H: u32 = if (is_rva) 960 else 1440;
        const pw: u32 = if (is_rva) W / 6 else W / 4;
        const ph: u32 = H / 2;
        const out_rgb = try gpa.alloc(u8, @as(usize, W) * H * 3);
        defer gpa.free(out_rgb);
        const specs = if (is_rva) &[3]spec.CharSpec{ ansur.presetRealMale(), ansur.presetRealFemale(), ansur.presetAnimeTeen() } else &[4]spec.CharSpec{ ansur.presetRealMale(), ansur.presetRealFemale(), ansur.presetHighFat(), ansur.presetElderLax() };
        for (specs, 0..) |csp, si| {
            var ci = try character.build(gpa, csp, pose_kind, 2, true);
            defer ci.compiled.deinit();
            stage.uploadMesh(&ci.compiled);
            const mid = v3(0, if (is_rva) 0.88 else csp.height * 0.51, 0);
            const sub: [2]Panel = if (is_rva) .{
                .{ .x = 0, .y = 0, .w = pw, .h = H, .eye = mid.add(v3(0.75, 0.08, 3.65)), .at = mid, .fov_deg = 28, .light_dir = key_light, .layers = .{ .bone = true, .muscle = true, .vessel = true, .skin = .none }, .outline_scale = 0.42 },
                .{ .x = pw, .y = 0, .w = pw, .h = H, .eye = mid.add(v3(0.75, 0.08, 3.65)), .at = mid, .fov_deg = 28, .light_dir = key_light, .mode = if (si < 2) .clay else .toon, .layers = .{ .skin = .opaque_skin }, .outline_scale = 0.95 },
            } else .{
                .{ .x = 0, .y = 0, .w = pw, .h = ph, .eye = mid.add(v3(1.25, 0.12, 3.30)), .at = mid, .fov_deg = 27.5, .light_dir = n3(0.55, 0.45, 0.70), .mode = .clay, .outline_scale = 0 },
                .{ .x = 0, .y = ph, .w = pw, .h = ph, .eye = mid.add(v3(1.30, 0.10, -3.28)), .at = mid, .fov_deg = 27.5, .light_dir = n3(0.50, 0.45, -0.74), .mode = .clay, .layers = .{ .bone = true, .muscle = true, .vessel = true, .skin = .opaque_skin }, .outline_scale = 0 },
            };
            const col_w = if (is_rva) pw * 2 else pw;
            const col_rgb = try stage.renderSheet(col_w, H, &sub, ci.pose.head_fwd, ci.pose.head_right, ci.pose.head_up, if (is_rva) .{ 0.16, 0.18, 0.22 } else .{ 0.15, 0.17, 0.21 });
            defer gpa.free(col_rgb);
            vk_stage.blitSubImage(out_rgb, W, col_rgb, col_w, H, @intCast(si * col_w), 0);
        }
        if (is_rva) {
            for (1..6) |i| vk_stage.drawVLine(out_rgb, W, H, @intCast(i * pw), 0, H, if (i % 2 == 0) .{ 130, 140, 160 } else .{ 65, 70, 82 });
        } else vk_stage.drawGridLines(out_rgb, W, H, 4, 2, .{ 110, 120, 138 });
        try stage.saveRgbPng(io, if (is_rva) "zig-out/studio/real_vs_anime.png" else "zig-out/studio/skin_physics.png", out_rgb, W, H);
    }

    try renderFootSheet(gpa, io, &stage, sp, "zig-out/studio/foot_sheet.png");
    try renderNeckSheet(gpa, io, &stage, sp, "zig-out/studio/neck_sheet.png");
    try renderGluteSheet(gpa, io, &stage, sp, "zig-out/studio/glute_sheet.png");

    var json_buf: [2048]u8 = undefined;
    const json = try std.fmt.bufPrint(&json_buf, "{{\n  \"character\": \"{s}\",\n  \"data_source\": \"ANSUR II (Gordon et al. 2014, Public Domain) + Holzbaur 2007 / Ward 2009 / Narici 2010\",\n  \"bio\": {{ \"sex\": {d:.2}, \"stylize_anime\": {d:.2}, \"muscle_mass\": {d:.2}, \"body_fat_pct\": {d:.2}, \"skin_tightness\": {d:.2}, \"skin_laxity\": {d:.2}, \"skin_bend\": {d:.2} }},\n  \"layers\": {{ \"bones_proxies\": {d}, \"bone_tris\": {d}, \"muscles_with_tendons\": {d}, \"muscle_quads\": {d}, \"fat_pads\": {d}, \"superficial_veins\": {d} }},\n  \"myology_audit\": {{ \"presets_tested\": 6, \"mean_attachment_gap_mm\": {d:.3}, \"max_attachment_gap_mm\": {d:.3}, \"worst_muscle\": \"{s}\", \"max_tendon_drift_pct\": {d:.2} }},\n  \"pose\": {{ \"kind\": \"{s}\", \"foot_height_diff_mm\": {d:.3} }},\n  \"skin_wrap\": {{ \"wrapped_verts\": {d}, \"bone_supported_verts\": {d}, \"mean_tissue_gap_mm\": {d:.2}, \"max_penetration_mm\": {d:.3}, \"exposed_bone_verts\": {d}, \"max_bone_poke_mm\": {d:.2}, \"worst_poke_y\": {d:.3}, \"exposed_muscle_verts\": {d}, \"max_muscle_poke_mm\": {d:.2} }},\n  \"manifold\": {{ \"cage_verts\": {d}, \"cage_quads\": {d}, \"non_manifold_edges\": {d}, \"degenerate_quads\": {d} }},\n  \"anatomy\": {{ \"stature_m\": {d:.3}, \"head_to_body\": {d:.2}, \"leg_to_height\": {d:.3}, \"waist_to_hip\": {d:.3}, \"shoulder_to_hip\": {d:.3} }}\n}}\n", .{ sp.name, sp.sex, sp.stylize_anime, sp.muscle_mass, sp.body_fat_pct, sp.skin_tightness, sp.skin_laxity, sp.skin_bend_stiffness, ch.bone_strands, ch.compiled.bone_range.count / 3, ch.muscle_strands, ch.muscle_quads, ch.fat_strands, ch.vessel_strands, audit_sum_mean_mm, audit_max_gap_mm, audit_worst_muscle, max_tendon_drift_pct, @tagName(pose_kind), ch.pose.foot_height_diff_mm, ch.wrap.wrapped_verts, ch.wrap.bone_supported_verts, ch.wrap.mean_tissue_gap_mm, ch.wrap.max_penetration_mm, ch.wrap.exposed_bone_verts, ch.wrap.max_bone_poke_mm, ch.wrap.worst_poke_y, ch.wrap.exposed_muscle_verts, ch.wrap.max_muscle_poke_mm, ch.manifold.verts, ch.manifold.quads, ch.manifold.non_manifold_edges, ch.manifold.degenerate_quads, sp.height, ch.head_to_body_ratio, ch.leg_to_height_ratio, ch.waist_to_hip_ratio, ch.shoulder_to_hip_ratio });
    std.debug.print("{s}", .{json});
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = "zig-out/studio/metrics.json", .data = json });
}

fn renderSculptProcessSheet(gpa: std.mem.Allocator, io: std.Io, out_path: []const u8) !void {
    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};
    var pipe = character.CharacterPipeline.init(gpa);
    defer pipe.deinit();
    var p = params_mod.AnatomyParams.fromPreset(.real_female);
    _ = try pipe.rebuild(io, p, .contrapposto, 2, true);
    p.bone.shoulder_width = 1.22;
    p.bone.pelvis_width = 1.15;
    p.bone.robustness = 1.24;
    p.muscle.mass = 1.28;
    p.muscle.belly_bulge = 1.18;
    p.fat.body_fat_pct = 0.27;
    p.fat.surface_offset_mm = 3.2;
    const timing = try pipe.rebuild(io, p, .contrapposto, 2, true);

    const ch = &pipe.built.?;
    const W: u32 = 2400;
    const H: u32 = 1200;
    const pw: u32 = W / 4;
    const ph: u32 = H / 2;
    var stage = try vk_stage.OffscreenStage.init(gpa, &ch.compiled, W, H);
    defer stage.deinit();
    var ov_bufs = overlay_gen.OverlayBuffers.init(gpa);
    defer ov_bufs.deinit();
    const out_rgb = try gpa.alloc(u8, @as(usize, W) * H * 3);
    defer gpa.free(out_rgb);
    const mid = Vec3.init(0, pipe.cur_spec.height * 0.52, 0);
    const eye = mid.add(Vec3.init(1.30, 0.16, 3.65));
    const key_light = Vec3.init(0.50, 0.52, 0.70).norm();

    for ([_]struct { st: trace_mod.SculptStage, prog: f32 }{ .{ .st = .blueprint, .prog = 1.0 }, .{ .st = .bones, .prog = 0.86 }, .{ .st = .bone_anchors, .prog = 1.0 }, .{ .st = .muscle_paths, .prog = 1.0 }, .{ .st = .muscles, .prog = 0.78 }, .{ .st = .fat_attach, .prog = 1.0 }, .{ .st = .skin_wrap, .prog = 0.55 }, .{ .st = .styled_final, .prog = 1.0 } }, 0..) |step, si| {
        try overlay_gen.buildOverlay(&ov_bufs, &pipe.trace, step.st, step.prog, true);
        stage.uploadOverlay(&ov_bufs);
        var ui = stage.ui_ov.beginFrame(pw, ph, 600.0, 0.0, 0, 0, false, false);
        ui.panel(.{ .x = 8, .y = 8, .w = ui.w - 16, .h = 34 });
        ui.label(18, 25, 14.0, .left, widgets.col_honey, step.st.shortLabel());
        const single = [_]Panel{.{ .x = 0, .y = 0, .w = pw, .h = ph, .eye = eye, .at = mid, .fov_deg = 27.0, .light_dir = key_light, .layers = .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .split_ecorche, .xray_alpha = 0.65 }, .process = .{ .active = true, .stage = step.st, .progress = step.prog, .show_guides = true, .xray_guides = true }, .outline_scale = 0.40 }};
        const cell_rgb = try stage.renderSheetEx(pw, ph, &single, ch.pose.head_fwd, ch.pose.head_right, ch.pose.head_up, .{ 0.12, 0.14, 0.18 }, &pipe.trace, true);
        defer gpa.free(cell_rgb);
        vk_stage.blitSubImage(out_rgb, W, cell_rgb, pw, ph, @intCast((si % 4) * pw), @intCast((si / 4) * ph));
    }
    vk_stage.drawGridLines(out_rgb, W, H, 4, 2, .{ 95, 108, 120 });
    try stage.saveRgbPng(io, out_path, out_rgb, W, H);
    std.debug.print("{{\"out\":\"{s}\",\"rebuild_ms\":{d:.1},\"anchor_shift_mean_mm\":{d:.2},\"anchor_shift_max_mm\":{d:.2},\"muscle_gap_mean_mm\":{d:.3},\"muscle_gap_max_mm\":{d:.3},\"fat_muscle_supported\":{d},\"fat_bone_supported\":{d},\"fat_shift_mm\":{d:.2},\"skin_pen_mm\":{d:.3}}}\n", .{ out_path, timing.total_ms, pipe.trace.stats.mean_anchor_shift_mm, pipe.trace.stats.max_anchor_shift_mm, ch.attach_audit.meanGapMm(), ch.attach_audit.max_gap_mm, pipe.trace.stats.fat_muscle_supported, pipe.trace.stats.fat_bone_supported, pipe.trace.stats.mean_fat_shift_mm, ch.wrap.max_penetration_mm });
}

fn renderVfxTexPages(gpa: std.mem.Allocator, io: std.Io) !void {
    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};
    var pipe = character.CharacterPipeline.init(gpa);
    defer pipe.deinit();
    var st: state_mod.StudioState = .{ .page = .vfx };
    _ = try pipe.rebuild(io, st.params, st.pose, 1, false);
    var stage = try vk_stage.OffscreenStage.init(gpa, &pipe.built.?.compiled, 1440, 860);
    defer stage.deinit();
    for (@import("ui_kit").vfxtex.sets, 0..) |set, si| {
        st.vfx.set = si;
        st.vfx.sel = (si * 3) % set.entries.len;
        st.vfx.view = @intCast(si % 5);
        var buf: [96]u8 = undefined;
        const path = try std.fmt.bufPrint(&buf, "zig-out/studio/vfxtex_{s}.png", .{set.id});
        try drawAndSaveUiFrame(gpa, io, &stage, &pipe, &st, .{ .x = 0, .y = 0, .w = 1440, .h = 860, .eye = Vec3.init(0, 1, 4), .at = Vec3.init(0, 1, 0), .fov_deg = 28, .light_dir = Vec3.init(0.3, 0.8, 0.5).norm(), .mode = st.mode, .layers = st.layers, .process = st.process, .outline_scale = 0.5, .draw_stage = false }, path);
        std.debug.print("{s}\n", .{path});
    }
}

fn renderStudioUiPreview(gpa: std.mem.Allocator, io: std.Io) !void {
    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};
    var pipe = character.CharacterPipeline.init(gpa);
    defer pipe.deinit();
    var st: state_mod.StudioState = .{};
    st.selectPreset(.real_female);
    _ = try pipe.rebuild(io, st.params, st.pose, 2, true);
    st.params.bone.shoulder_width = 1.20;
    st.params.bone.robustness = 1.22;
    st.params.muscle.mass = 1.22;
    st.params.fat.body_fat_pct = 0.27;
    st.params.fat.surface_offset_mm = 3.0;
    _ = try pipe.rebuild(io, st.params, st.pose, 2, true);
    st.params.fat.gluteal = 1.30;
    const t_fat = try pipe.rebuildEx(io, st.params, st.pose, 2, true, false);

    var stage = try vk_stage.OffscreenStage.init(gpa, &pipe.built.?.compiled, 1440, 860);
    defer stage.deinit();
    var ov_bufs = overlay_gen.OverlayBuffers.init(gpa);
    defer ov_bufs.deinit();

    for ([_]struct { path: []const u8, tab: state_mod.ParamTab, stage: trace_mod.SculptStage, prog: f32, yaw: f32, dist: f32, ty: f32 }{ .{ .path = "zig-out/studio/studio_ui.png", .tab = .bone, .stage = .muscle_paths, .prog = 1.0, .yaw = 0.36, .dist = 4.02, .ty = 0.75 }, .{ .path = "zig-out/studio/studio_ui_fat.png", .tab = .fat, .stage = .fat_attach, .prog = 1.0, .yaw = 0.48, .dist = 3.25, .ty = 0.88 } }) |vw| {
        st.active_tab = vw.tab;
        st.process = .{ .active = true, .stage = vw.stage, .progress = vw.prog, .show_guides = true, .xray_guides = true };
        st.yaw = vw.yaw;
        st.dist = vw.dist;
        st.target_y = vw.ty;
        try overlay_gen.buildOverlay(&ov_bufs, &pipe.trace, st.process.stage, st.process.progress, st.process.show_guides);
        stage.uploadOverlay(&ov_bufs);
        const cam = st.cameraVectors();
        try drawAndSaveUiFrame(gpa, io, &stage, &pipe, &st, .{ .x = 0, .y = 0, .w = 1440, .h = 860, .eye = cam.eye, .at = cam.at, .fov_deg = 28, .light_dir = cam.light_dir, .mode = st.mode, .layers = st.layers, .process = st.process, .outline_scale = 0.50 }, vw.path);
    }
    std.debug.print("{{\"ui_preview\":\"ok\",\"fat_incremental_stage\":\"{s}\",\"fat_incremental_ms\":{d:.1},\"bone_ms\":{d:.1},\"muscle_ms\":{d:.1},\"fat_ms\":{d:.1},\"skin_ms\":{d:.1}}}\n", .{ @tagName(t_fat.stage_rebuilt), t_fat.total_ms, t_fat.bone_ms, t_fat.muscle_ms, t_fat.fat_ms, t_fat.skin_ms });
}

fn runPipelineBench(gpa: std.mem.Allocator, io: std.Io) !void {
    _ = win_vk.load();
    var gpu_solver: ?gpu_wrap.GpuSkinSolver = gpu_wrap.GpuSkinSolver.initStandalone(gpa) catch null;
    defer if (gpu_solver) |*gs| gs.deinit();
    var pipe = character.CharacterPipeline.init(gpa);
    defer pipe.deinit();
    pipe.pack_merged = false;
    var p = params_mod.AnatomyParams.fromPreset(.anime_teen);
    const Step = struct { []const u8, enum { init, sh, ma, gl, ti }, f32, u32, bool, bool };
    const sets = [2]struct { t: []const u8, g: bool, s: []const Step }{
        .{ .t = "[1] 24-Thread CPU + 6-Slot Zero-Repack Pipeline", .g = true, .s = &.{ .{ "full_cold", .init, 0, 2, true, false }, .{ "bone_lazy", .sh, 1.16, 2, false, false }, .{ "musc_lazy", .ma, 1.24, 2, false, false }, .{ "fat_lazy", .gl, 1.28, 2, false, false }, .{ "skin_lod2", .ti, 0.72, 2, true, false }, .{ "skin_lod1", .ti, 0.60, 1, true, false }, .{ "cpu+audit", .ti, 0.65, 2, true, true } } },
        .{ .t = "[2] Vulkan 1.3 GPU Compute (GTX 1080 VRAM BVH)", .g = false, .s = &.{ .{ "gpu_bvh_up", .ti, 0.75, 2, true, false }, .{ "gpu_lod2", .ti, 0.68, 2, true, false }, .{ "gpu_lod1", .ti, 0.62, 1, true, false }, .{ "gpu+audit", .ti, 0.65, 2, true, true } } },
    };
    for (sets, 0..) |st, si| {
        if (si == 1) {
            if (gpu_solver) |*gs| pipe.gpu_hook = gs.hook() else break;
        }
        std.debug.print("=== {s} ===\n", .{st.t});
        var pen: f32 = 0;
        var gap: f32 = 0;
        for (st.s) |s| {
            switch (s[1]) {
                .init => {},
                .sh => p.bone.shoulder_width = s[2],
                .ma => p.muscle.mass = s[2],
                .gl => p.fat.gluteal = s[2],
                .ti => p.skin.tightness = s[2],
            }
            pipe.full_audit = s[5];
            const t = try pipe.rebuildEx(io, p, .contrapposto, s[3], true, s[4]);
            std.debug.print("  {s: <12}: total={d:7.1}ms (bone={d:6.1} musc={d:6.1} fat={d:5.1} skin={d:7.1} comp={d:5.1})\n", .{ s[0], t.total_ms, t.bone_ms, t.muscle_ms, t.fat_ms, t.skin_ms, t.compile_ms });
            if (s[5]) {
                pen = pipe.built.?.wrap.max_penetration_mm;
                gap = pipe.built.?.attach_audit.meanGapMm();
            }
        }
        pipe.full_audit = false;
        if (st.g) std.debug.print("  cpu_audit   : max_pen_mm={d:.3} muscle_gap_mm={d:.3}\n", .{ pen, gap }) else std.debug.print("  gpu_audit   : max_pen_mm={d:.3}\n", .{pen});
    }
}
