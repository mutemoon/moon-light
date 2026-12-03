//! Agent Diagnostic Observatory (`zig build studio-look`):
//! Modes:
//!   - Default: Full 5-layer diagnostics (`bone_atlas.png`, `anatomy_layers.png`, `anatomy_closeup.png`,
//!              `real_vs_anime.png`, `turnaround.png`, `face_sheet.png`, `metrics.json`)
//!   - Fast Osteology Inspector: `--bone=skull|thorax|pelvis|arm|leg|all [--out=path/to/img.png] [male|female|anime]`
//!     Builds ONLY the requested bone module in <0.2s and renders a 6-angle 1800x1200 museum close-up sheet!
//!   - Fast Myology Inspector: `--muscle=head_neck|torso_front|torso_back|arm|leg|all [--out=path/to/img.png] [male|female|anime] [--mass=0.95]`
//!     Builds Bones + selected Muscle region in <0.35s and renders a 6-panel 1800x1200 sheet (4 angles + Atrophy 0.55 vs Hypertrophy 1.55)!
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

fn drawHLine(rgb: []u8, w: u32, h: u32, x0: u32, x1: u32, y: u32, col: [3]u8) void {
    if (y >= h) return;
    for (@min(x0, w)..@min(x1, w)) |x| {
        const i = (y * w + x) * 3;
        rgb[i + 0] = col[0];
        rgb[i + 1] = col[1];
        rgb[i + 2] = col[2];
    }
}

fn drawVLine(rgb: []u8, w: u32, h: u32, x: u32, y0: u32, y1: u32, col: [3]u8) void {
    if (x >= w) return;
    for (@min(y0, h)..@min(y1, h)) |y| {
        const i = (y * w + x) * 3;
        rgb[i + 0] = col[0];
        rgb[i + 1] = col[1];
        rgb[i + 2] = col[2];
    }
}

fn blitSubImage(dst: []u8, dst_w: u32, src: []const u8, src_w: u32, src_h: u32, ox: u32, oy: u32) void {
    for (0..src_h) |y| {
        const dst_off = ((oy + y) * dst_w + ox) * 3;
        const src_off = (y * src_w) * 3;
        @memcpy(dst[dst_off .. dst_off + src_w * 3], src[src_off .. src_off + src_w * 3]);
    }
}

fn renderBoneInspection(
    gpa: std.mem.Allocator,
    io: std.Io,
    sp: spec.CharSpec,
    region: anat_bones.BoneRegion,
    out_path: []const u8,
) !void {
    var b = try character.buildBonesOnly(gpa, sp, .a_pose, region);
    defer b.compiled.deinit();

    const W: u32 = 1800;
    const H: u32 = 1200;
    const pw: u32 = W / 3;
    const ph: u32 = H / 2;

    var stage = try vk_stage.OffscreenStage.init(gpa, &b.compiled, W, H);
    defer stage.deinit();

    // Ensure parent directory exists
    if (std.mem.lastIndexOfAny(u8, out_path, "/\\")) |slash| {
        std.Io.Dir.cwd().createDirPath(io, out_path[0..slash]) catch {};
    }

    const CamSpec = struct { at: Vec3, yaw: f32, pitch: f32, dist: f32, fov: f32 };
    const js = sp.joints();
    const sh_l = js[@intFromEnum(spec.Bone.upper_arm_l)];
    const el_l = js[@intFromEnum(spec.Bone.forearm_l)];
    const wr_l = js[@intFromEnum(spec.Bone.hand_l)];
    const kn_l = js[@intFromEnum(spec.Bone.shin_l)];
    const an_l = js[@intFromEnum(spec.Bone.foot_l)];

    const cams: [6]CamSpec = switch (region) {
        .skull => .{
            .{ .at = Vec3.init(0, sp.headCenterY() - 0.005, 0.008), .yaw = 0, .pitch = 2, .dist = 0.56, .fov = 26 },
            .{ .at = Vec3.init(0, sp.headCenterY() - 0.005, 0.008), .yaw = 36, .pitch = 6, .dist = 0.56, .fov = 26 },
            .{ .at = Vec3.init(0, sp.headCenterY() - 0.005, 0.008), .yaw = 90, .pitch = 0, .dist = 0.58, .fov = 26 },
            .{ .at = Vec3.init(0, sp.headCenterY() - 0.005, 0.008), .yaw = 180, .pitch = 4, .dist = 0.58, .fov = 26 },
            .{ .at = Vec3.init(0, sp.headCenterY() - 0.015, 0.020), .yaw = -32, .pitch = -22, .dist = 0.56, .fov = 26 },
            .{ .at = Vec3.init(0, sp.yNose() - 0.008, 0.045), .yaw = 20, .pitch = 24, .dist = 0.48, .fov = 25 },
        },
        .thorax => .{
            .{ .at = Vec3.init(0, sp.y_bust - 0.04, 0), .yaw = 0, .pitch = 4, .dist = 1.38, .fov = 28 },
            .{ .at = Vec3.init(0, sp.y_bust - 0.04, 0), .yaw = 38, .pitch = 6, .dist = 1.38, .fov = 28 },
            .{ .at = Vec3.init(0, sp.y_bust - 0.06, -0.02), .yaw = 90, .pitch = 0, .dist = 1.48, .fov = 28 },
            .{ .at = Vec3.init(0, sp.y_bust - 0.06, -0.02), .yaw = 180, .pitch = 4, .dist = 1.42, .fov = 28 },
            .{ .at = Vec3.init(0, sp.y_bust + 0.04, 0.06), .yaw = 26, .pitch = 16, .dist = 0.92, .fov = 26 },
            .{ .at = Vec3.init(0, sp.y_waist - 0.04, -0.04), .yaw = 148, .pitch = 10, .dist = 0.88, .fov = 26 },
        },
        .pelvis => .{
            .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 0, .pitch = 8, .dist = 0.82, .fov = 27 },
            .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 42, .pitch = 12, .dist = 0.82, .fov = 27 },
            .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 90, .pitch = 4, .dist = 0.80, .fov = 27 },
            .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 180, .pitch = 8, .dist = 0.82, .fov = 27 },
            .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 142, .pitch = 16, .dist = 0.82, .fov = 27 },
            .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 0, .pitch = 68, .dist = 0.78, .fov = 28 },
        },
        .arm => .{
            .{ .at = Vec3.init(sh_l.x * 0.75, (sh_l.y + wr_l.y) * 0.5 + 0.04, 0), .yaw = 0, .pitch = 4, .dist = 1.65, .fov = 28 },
            .{ .at = Vec3.init(sh_l.x * 0.65, sh_l.y - 0.04, -0.02), .yaw = 152, .pitch = 8, .dist = 0.92, .fov = 27 },
            .{ .at = Vec3.init(sh_l.x * 0.85, sh_l.y - 0.02, 0.01), .yaw = 38, .pitch = 18, .dist = 0.88, .fov = 27 },
            .{ .at = el_l, .yaw = 42, .pitch = 6, .dist = 0.65, .fov = 26 },
            .{ .at = wr_l.add(Vec3.init(0.03, -0.05, 0.01)), .yaw = 18, .pitch = 12, .dist = 0.44, .fov = 26 },
            .{ .at = wr_l.add(Vec3.init(0.03, -0.05, 0.01)), .yaw = 120, .pitch = 10, .dist = 0.44, .fov = 26 },
        },
        .leg => .{
            .{ .at = Vec3.init(0, sp.y_knee + 0.04, 0), .yaw = 0, .pitch = 2, .dist = 2.10, .fov = 28 },
            .{ .at = Vec3.init(0, sp.y_knee + 0.04, 0), .yaw = 42, .pitch = 4, .dist = 2.10, .fov = 28 },
            .{ .at = Vec3.init(0, sp.y_knee + 0.04, 0), .yaw = 155, .pitch = 4, .dist = 2.10, .fov = 28 },
            .{ .at = Vec3.init(kn_l.x, sp.y_hip_joint - 0.02, 0), .yaw = 32, .pitch = 8, .dist = 0.72, .fov = 26 },
            .{ .at = kn_l, .yaw = 38, .pitch = 6, .dist = 0.58, .fov = 26 },
            .{ .at = an_l.add(Vec3.init(0, -0.02, 0.05)), .yaw = 52, .pitch = 24, .dist = 0.54, .fov = 26 },
        },
        .all => .{
            .{ .at = Vec3.init(0, sp.height * 0.51, 0), .yaw = 0, .pitch = 2, .dist = 3.50, .fov = 28 },
            .{ .at = Vec3.init(0, sp.height * 0.51, 0), .yaw = 35, .pitch = 4, .dist = 3.50, .fov = 28 },
            .{ .at = Vec3.init(0, sp.height * 0.51, 0), .yaw = 90, .pitch = 0, .dist = 3.50, .fov = 28 },
            .{ .at = Vec3.init(0, sp.height * 0.51, 0), .yaw = 180, .pitch = 2, .dist = 3.50, .fov = 28 },
            .{ .at = Vec3.init(0, sp.headCenterY() - 0.01, 0.01), .yaw = 32, .pitch = 5, .dist = 0.62, .fov = 26 },
            .{ .at = Vec3.init(0, sp.y_waist + 0.04, 0), .yaw = 32, .pitch = 8, .dist = 1.45, .fov = 28 },
        },
    };

    var panels: [6]Panel = undefined;
    for (cams, 0..) |cm, i| {
        const yr = cm.yaw * std.math.pi / 180.0;
        const pr = cm.pitch * std.math.pi / 180.0;
        const eye = cm.at.add(Vec3.init(@sin(yr) * @cos(pr) * cm.dist, @sin(pr) * cm.dist, @cos(yr) * @cos(pr) * cm.dist));
        // Key light tracks camera azimuth +32 deg so every angle (even back & profile!) has crisp sculptural form!
        const ly = (cm.yaw + 34.0) * std.math.pi / 180.0;
        const light_dir = Vec3.init(@sin(ly) * 0.82, 0.52, @cos(ly) * 0.82).norm();
        panels[i] = .{
            .x = @intCast((i % 3) * pw),
            .y = @intCast((i / 3) * ph),
            .w = pw,
            .h = ph,
            .eye = eye,
            .at = cm.at,
            .fov_deg = cm.fov,
            .light_dir = light_dir,
            .mode = .toon,
            .layers = .{ .bone = true, .skin = .none },
            .outline_scale = 0.35,
            .draw_stage = false,
        };
    }

    const rgb = try stage.renderSheet(W, H, &panels, b.pose.head_fwd, b.pose.head_right, b.pose.head_up, .{ 0.11, 0.13, 0.16 });
    defer gpa.free(rgb);
    drawVLine(rgb, W, H, pw, 0, H, .{ 70, 78, 92 });
    drawVLine(rgb, W, H, pw * 2, 0, H, .{ 70, 78, 92 });
    drawHLine(rgb, W, H, 0, W, ph, .{ 70, 78, 92 });
    try stage.saveRgbPng(io, out_path, rgb, W, H);

    std.debug.print("{{\"bone_region\":\"{s}\",\"preset\":\"{s}\",\"bone_verts\":{d},\"bone_quads\":{d},\"proxies\":{d},\"out\":\"{s}\"}}\n", .{
        @tagName(region), sp.name, b.bone_verts, b.bone_quads, b.proxy_count, out_path,
    });
}

fn makeExtremeBoneSpec() spec.CharSpec {
    var sp = ansur.deriveSpec("extreme_morph_test", 0.75, 0.0, 1.15, 0.14, .anatomy_pure, false);
    const scale_h = 1.90 / sp.height;
    sp.height = 1.90;
    sp.head_h *= scale_h;
    sp.head_w *= scale_h;
    sp.head_d *= scale_h;
    sp.y_ankle *= scale_h;
    sp.y_calf_peak *= scale_h;
    sp.y_knee *= scale_h;
    sp.y_crotch *= scale_h;
    sp.y_hip_joint *= scale_h;
    sp.y_hip_wide *= scale_h;
    sp.y_iliac *= scale_h;
    sp.y_waist *= scale_h;
    sp.y_underbust *= scale_h;
    sp.y_bust *= scale_h;
    sp.y_axilla *= scale_h;
    sp.y_shoulder *= scale_h;
    sp.y_clavicle *= scale_h;
    sp.y_neck_base *= scale_h;
    sp.y_chin *= scale_h;
    sp.upper_arm_len *= scale_h;
    sp.forearm_len *= scale_h;
    sp.hand_len *= scale_h;
    sp.foot_len *= scale_h;
    // Extreme skeletal distortion: +18% shoulders, -12% pelvis/hips!
    sp.shoulder_x *= 1.18 * scale_h;
    sp.chest_rx *= 1.14 * scale_h;
    sp.chest_rz *= scale_h;
    sp.waist_rx *= 0.94 * scale_h;
    sp.waist_rz *= scale_h;
    sp.hip_rx *= 0.88 * scale_h;
    sp.hip_x *= 0.88 * scale_h;
    sp.hip_rz_front *= scale_h;
    sp.hip_rz_back *= scale_h;
    sp.thigh_rx *= scale_h;
    sp.thigh_rz *= scale_h;
    sp.knee_r *= scale_h;
    sp.calf_rx *= scale_h;
    sp.calf_rz *= scale_h;
    sp.ankle_rx *= scale_h;
    sp.ankle_rz *= scale_h;
    return sp;
}

fn makeTallNarrowSpec() spec.CharSpec {
    var sp = ansur.deriveSpec("tall_narrow_atrophy", 0.25, 0.0, 0.55, 0.12, .anatomy_pure, false);
    const scale_h = 1.85 / sp.height;
    sp.height = 1.85;
    sp.head_h *= scale_h;
    sp.head_w *= scale_h;
    sp.head_d *= scale_h;
    sp.y_ankle *= scale_h;
    sp.y_calf_peak *= scale_h;
    sp.y_knee *= scale_h;
    sp.y_crotch *= scale_h;
    sp.y_hip_joint *= scale_h;
    sp.y_hip_wide *= scale_h;
    sp.y_iliac *= scale_h;
    sp.y_waist *= scale_h;
    sp.y_underbust *= scale_h;
    sp.y_bust *= scale_h;
    sp.y_axilla *= scale_h;
    sp.y_shoulder *= scale_h;
    sp.y_clavicle *= scale_h;
    sp.y_neck_base *= scale_h;
    sp.y_chin *= scale_h;
    sp.upper_arm_len *= scale_h;
    sp.forearm_len *= scale_h;
    sp.hand_len *= scale_h;
    sp.foot_len *= scale_h;
    sp.shoulder_x *= 0.88 * scale_h;
    sp.chest_rx *= 0.90 * scale_h;
    sp.chest_rz *= scale_h;
    sp.waist_rx *= 0.90 * scale_h;
    sp.waist_rz *= scale_h;
    sp.hip_rx *= 0.94 * scale_h;
    sp.hip_x *= 0.94 * scale_h;
    sp.hip_rz_front *= scale_h;
    sp.hip_rz_back *= scale_h;
    sp.thigh_rx *= scale_h;
    sp.thigh_rz *= scale_h;
    sp.knee_r *= scale_h;
    sp.calf_rx *= scale_h;
    sp.calf_rz *= scale_h;
    sp.ankle_rx *= scale_h;
    sp.ankle_rz *= scale_h;
    return sp;
}

fn renderMuscleInspection(
    gpa: std.mem.Allocator,
    io: std.Io,
    sp_in: spec.CharSpec,
    region: anat_muscles.MuscleRegion,
    out_path: []const u8,
) !void {
    const W: u32 = 1800;
    const H: u32 = 1200;
    const pw: u32 = W / 3;
    const ph: u32 = H / 2;

    if (std.mem.lastIndexOfAny(u8, out_path, "/\\")) |slash| {
        std.Io.Dir.cwd().createDirPath(io, out_path[0..slash]) catch {};
    }

    // Build ONE shared L1 Skeleton + Bone BVH, then reuse across Base / Atrophy 0.55 / Hypertrophy 1.55 (3x faster!)
    var bone_base = try character.BoneBaseCache.init(gpa, sp_in, .a_pose);
    defer bone_base.deinit();

    var m_base = try character.buildMusclesOnBase(gpa, &bone_base, sp_in, region);
    defer m_base.compiled.deinit();

    var sp_atr = sp_in;
    sp_atr.muscle_mass = 0.55;
    var m_atr = try character.buildMusclesOnBase(gpa, &bone_base, sp_atr, region);
    defer m_atr.compiled.deinit();

    var sp_hyp = sp_in;
    sp_hyp.muscle_mass = 1.55;
    var m_hyp = try character.buildMusclesOnBase(gpa, &bone_base, sp_hyp, region);
    defer m_hyp.compiled.deinit();

    var stage = try vk_stage.OffscreenStage.init(gpa, &m_base.compiled, W, H);
    defer stage.deinit();

    const CamSpec = struct { at: Vec3, yaw: f32, pitch: f32, dist: f32, fov: f32 };
    const js = sp_in.joints();
    const sh_l = js[@intFromEnum(spec.Bone.upper_arm_l)];
    const el_l = js[@intFromEnum(spec.Bone.forearm_l)];
    const wr_l = js[@intFromEnum(spec.Bone.hand_l)];
    const an_l = js[@intFromEnum(spec.Bone.foot_l)];

    // Panels 0..3: 4 views of base preset | Panel 4: Atrophy 0.55 | Panel 5: Hypertrophy 1.55
    const cams: [6]CamSpec = switch (region) {
        .head_neck => .{
            .{ .at = Vec3.init(0, sp_in.y_chin - 0.01, 0.01), .yaw = 0, .pitch = 2, .dist = 0.78, .fov = 26 },
            .{ .at = Vec3.init(0, sp_in.y_chin - 0.01, 0.01), .yaw = 42, .pitch = 4, .dist = 0.78, .fov = 26 },
            .{ .at = Vec3.init(0, sp_in.y_chin - 0.01, 0.00), .yaw = 90, .pitch = 2, .dist = 0.78, .fov = 26 },
            .{ .at = Vec3.init(0, sp_in.y_chin - 0.02, -0.01), .yaw = 152, .pitch = 6, .dist = 0.80, .fov = 26 },
            .{ .at = Vec3.init(0, sp_in.y_chin - 0.01, 0.01), .yaw = 36, .pitch = 4, .dist = 0.76, .fov = 26 },
            .{ .at = Vec3.init(0, sp_in.y_chin - 0.01, 0.01), .yaw = 36, .pitch = 4, .dist = 0.76, .fov = 26 },
        },
        .torso_front => .{
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.07, 0.02), .yaw = 0, .pitch = 4, .dist = 1.48, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.07, 0.02), .yaw = 36, .pitch = 5, .dist = 1.46, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.07, 0.02), .yaw = 76, .pitch = 4, .dist = 1.44, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_bust + 0.02, 0.03), .yaw = 28, .pitch = 8, .dist = 0.98, .fov = 26 },
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.07, 0.02), .yaw = 30, .pitch = 5, .dist = 1.42, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.07, 0.02), .yaw = 30, .pitch = 5, .dist = 1.42, .fov = 27 },
        },
        .torso_back => .{
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.09, -0.02), .yaw = 180, .pitch = 4, .dist = 1.50, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.09, -0.02), .yaw = 144, .pitch = 6, .dist = 1.48, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.09, -0.02), .yaw = 104, .pitch = 4, .dist = 1.48, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_bust + 0.04, -0.03), .yaw = 155, .pitch = 10, .dist = 1.02, .fov = 26 },
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.09, -0.02), .yaw = 152, .pitch = 5, .dist = 1.46, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_waist + 0.09, -0.02), .yaw = 152, .pitch = 5, .dist = 1.46, .fov = 27 },
        },
        .arm => .{
            .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 18, .pitch = 4, .dist = 1.68, .fov = 27 },
            .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 92, .pitch = 4, .dist = 1.62, .fov = 27 },
            .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 160, .pitch = 6, .dist = 1.62, .fov = 27 },
            .{ .at = el_l.mul(0.55).add(wr_l.mul(0.45)), .yaw = 34, .pitch = 6, .dist = 0.88, .fov = 26 },
            .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 62, .pitch = 4, .dist = 1.62, .fov = 27 },
            .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 62, .pitch = 4, .dist = 1.62, .fov = 27 },
        },
        .leg => .{
            .{ .at = Vec3.init(0, sp_in.y_knee - 0.02, 0.02), .yaw = 0, .pitch = 3, .dist = 2.28, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_knee - 0.02, 0.02), .yaw = 52, .pitch = 5, .dist = 2.28, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_knee - 0.02, 0.00), .yaw = 180, .pitch = 3, .dist = 2.28, .fov = 27 },
            .{ .at = an_l.add(Vec3.init(0, 0.02, 0.055)), .yaw = -58, .pitch = 16, .dist = 0.56, .fov = 26 },
            .{ .at = Vec3.init(0, sp_in.y_knee - 0.02, 0.02), .yaw = 36, .pitch = 4, .dist = 2.26, .fov = 27 },
            .{ .at = Vec3.init(0, sp_in.y_knee - 0.02, 0.02), .yaw = 36, .pitch = 4, .dist = 2.26, .fov = 27 },
        },
        .all => .{
            .{ .at = Vec3.init(0, sp_in.height * 0.51, 0), .yaw = 0, .pitch = 2, .dist = 3.55, .fov = 28 },
            .{ .at = Vec3.init(0, sp_in.height * 0.51, 0), .yaw = 38, .pitch = 4, .dist = 3.55, .fov = 28 },
            .{ .at = Vec3.init(0, sp_in.height * 0.51, 0), .yaw = 90, .pitch = 2, .dist = 3.55, .fov = 28 },
            .{ .at = Vec3.init(0, sp_in.height * 0.51, 0), .yaw = 180, .pitch = 2, .dist = 3.55, .fov = 28 },
            .{ .at = Vec3.init(0, sp_in.height * 0.51, 0), .yaw = 32, .pitch = 3, .dist = 3.55, .fov = 28 },
            .{ .at = Vec3.init(0, sp_in.height * 0.51, 0), .yaw = 32, .pitch = 3, .dist = 3.55, .fov = 28 },
        },
    };

    const makePanel = struct {
        fn run(cm: CamSpec, px: u32, py: u32, w: u32, h: u32) Panel {
            const yr = cm.yaw * std.math.pi / 180.0;
            const pr = cm.pitch * std.math.pi / 180.0;
            const eye = cm.at.add(Vec3.init(@sin(yr) * @cos(pr) * cm.dist, @sin(pr) * cm.dist, @cos(yr) * @cos(pr) * cm.dist));
            const ly = (cm.yaw + 34.0) * std.math.pi / 180.0;
            return .{
                .x = px,
                .y = py,
                .w = w,
                .h = h,
                .eye = eye,
                .at = cm.at,
                .fov_deg = cm.fov,
                .light_dir = Vec3.init(@sin(ly) * 0.82, 0.52, @cos(ly) * 0.82).norm(),
                .mode = .toon,
                .layers = .{ .bone = true, .muscle = true, .skin = .none },
                .outline_scale = 0.28,
                .draw_stage = false,
            };
        }
    }.run;

    const out_rgb = try gpa.alloc(u8, @as(usize, W) * H * 3);
    defer gpa.free(out_rgb);
    @memset(out_rgb, 28);

    // Render base panels 0..3
    {
        stage.uploadMesh(&m_base.compiled);
        var p4: [4]Panel = undefined;
        for (0..4) |i| p4[i] = makePanel(cams[i], @intCast((i % 3) * pw), @intCast((i / 3) * ph), pw, ph);
        const rgb = try stage.renderSheet(W, H, &p4, m_base.pose.head_fwd, m_base.pose.head_right, m_base.pose.head_up, .{ 0.11, 0.13, 0.16 });
        defer gpa.free(rgb);
        @memcpy(out_rgb, rgb);
    }
    // Render Atrophy (0.55) into bottom-center panel (col 1, row 1)
    {
        stage.uploadMesh(&m_atr.compiled);
        const p1 = [1]Panel{makePanel(cams[4], 0, 0, pw, ph)};
        const rgb = try stage.renderSheet(pw, ph, &p1, m_atr.pose.head_fwd, m_atr.pose.head_right, m_atr.pose.head_up, .{ 0.10, 0.12, 0.16 });
        defer gpa.free(rgb);
        blitSubImage(out_rgb, W, rgb, pw, ph, pw, ph);
    }
    // Render Hypertrophy (1.55) into bottom-right panel (col 2, row 1)
    {
        stage.uploadMesh(&m_hyp.compiled);
        const p1 = [1]Panel{makePanel(cams[5], 0, 0, pw, ph)};
        const rgb = try stage.renderSheet(pw, ph, &p1, m_hyp.pose.head_fwd, m_hyp.pose.head_right, m_hyp.pose.head_up, .{ 0.12, 0.13, 0.16 });
        defer gpa.free(rgb);
        blitSubImage(out_rgb, W, rgb, pw, ph, pw * 2, ph);
    }

    drawVLine(out_rgb, W, H, pw, 0, H, .{ 75, 84, 98 });
    drawVLine(out_rgb, W, H, pw * 2, 0, H, .{ 75, 84, 98 });
    drawHLine(out_rgb, W, H, 0, W, ph, .{ 75, 84, 98 });
    try stage.saveRgbPng(io, out_path, out_rgb, W, H);

    std.debug.print(
        "{{\"muscle_region\":\"{s}\",\"preset\":\"{s}\",\"muscles\":{d},\"muscle_verts\":{d},\"muscle_quads\":{d},\"attach_samples\":{d},\"mean_gap_mm\":{d:.3},\"max_gap_mm\":{d:.3},\"worst_muscle\":\"{s}\",\"atr_max_gap_mm\":{d:.3},\"hyp_max_gap_mm\":{d:.3},\"out\":\"{s}\"}}\n",
        .{
            @tagName(region),
            sp_in.name,
            m_base.muscle_count,
            m_base.muscle_verts,
            m_base.muscle_quads,
            m_base.audit.sample_count,
            m_base.audit.meanGapMm(),
            m_base.audit.max_gap_mm,
            m_base.audit.worst_muscle,
            m_atr.audit.max_gap_mm,
            m_hyp.audit.max_gap_mm,
            out_path,
        },
    );
}

fn mkEye(at: Vec3, yaw_deg: f32, pitch_deg: f32, dist: f32) Vec3 {
    const yr = yaw_deg * std.math.pi / 180.0;
    const pr = pitch_deg * std.math.pi / 180.0;
    return at.add(Vec3.init(@sin(yr) * @cos(pr) * dist, @sin(pr) * dist, @cos(yr) * @cos(pr) * dist));
}

fn renderFootSheet(
    gpa: std.mem.Allocator,
    io: std.Io,
    stage: *vk_stage.OffscreenStage,
    sp_in: spec.CharSpec,
    out_path: []const u8,
) !void {
    // Build symmetrical A-Pose character (without stage floor so plantar sole/arch/pulps are 100% visible from below!)
    var sp = sp_in;
    sp.include_hair = false;
    var ch = try character.build(gpa, sp, .a_pose, 2, false);
    defer ch.deinit();
    stage.uploadMesh(&ch.compiled);

    if (std.mem.lastIndexOfAny(u8, out_path, "/\\")) |slash| {
        std.Io.Dir.cwd().createDirPath(io, out_path[0..slash]) catch {};
    }

    const W: u32 = 2400;
    const H: u32 = 1440;
    const pw: u32 = W / 4;
    const ph: u32 = H / 2;
    const js = sp.joints();
    const an_l = js[@intFromEnum(spec.Bone.foot_l)];
    const an_r = js[@intFromEnum(spec.Bone.foot_r)];
    const shin_mid_y = (sp.y_knee + 0.04) * 0.50;

    // Top Row: 1:1 Anatomical Osteology/Myology/Wireframe Verification (Lateral Ref + Medial Ref + Posterior + Wireframe!)
    // Bot Row: 1:1 Pure Clay Sculpture Verification (Lateral Profile + Plantar Heel/Arch + Anterior + Posterior!)
    const at_lat_leg = Vec3.init(an_r.x, sp.y_knee * 0.50, 0.015);
    const at_med = Vec3.init(an_l.x, 0.056, 0.040);
    const at_post_ank = Vec3.init(0.0, shin_mid_y - 0.015, -0.018);
    const at_toes = Vec3.init(an_l.x, 0.028, 0.058);
    const at_legs = Vec3.init(0.0, shin_mid_y - 0.010, 0.015);
    const at_soles = Vec3.init(0.0, 0.045, 0.028);
    const at_back_legs = Vec3.init(0.0, shin_mid_y - 0.010, -0.014);

    const panels = [8]Panel{
        // 0. Full Lateral Knee-to-Foot Écorché (telephoto studio lens, heel left -> toes right, 1:1 match to `02_muscles/leg_foot/calf_foot_lateral_profile.jpg`!)
        .{
            .x = 0,
            .y = 0,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_lat_leg, -90.0, 0.0, 2.86),
            .at = at_lat_leg,
            .fov_deg = 10.6,
            .light_dir = Vec3.init(-0.76, 0.50, 0.41).norm(),
            .mode = .toon,
            .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = false, .skin = .none },
            .outline_scale = 0.30,
            .draw_stage = false,
        },
        // 1. Medial Ankle & Foot Écorché (heel left -> toes right, 1:1 match to medial medical anatomy ref!)
        .{
            .x = pw,
            .y = 0,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_med, -48.0, 12.0, 0.46),
            .at = at_med,
            .fov_deg = 25.0,
            .light_dir = Vec3.init(-0.58, 0.52, 0.62).norm(),
            .mode = .toon,
            .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = false, .skin = .none },
            .outline_scale = 0.32,
            .draw_stage = false,
        },
        // 2. Posterior Calf, Tight Raphe, Curved Achilles & Protruding Calcaneus Écorché!
        .{
            .x = pw * 2,
            .y = 0,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_post_ank, 180.0, 4.0, 1.18),
            .at = at_post_ank,
            .fov_deg = 25.0,
            .light_dir = Vec3.init(0.38, 0.46, -0.80).norm(),
            .mode = .toon,
            .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = false, .skin = .none },
            .outline_scale = 0.30,
            .draw_stage = false,
        },
        // 3. Pure-Quad Manifold Wireframe over 5-Toe Foot & Malleoli (`mode = .wire_clay`)!
        .{
            .x = pw * 3,
            .y = 0,
            .w = W - pw * 3,
            .h = ph,
            .eye = mkEye(at_toes, 24.0, 32.0, 0.40),
            .at = at_toes,
            .fov_deg = 25.0,
            .light_dir = Vec3.init(0.42, 0.68, 0.60).norm(),
            .mode = .wire_clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.0,
            .draw_stage = false,
        },
        // 4. Full Lateral Knee-to-Foot Pure Clay Sculpture (`mode = .clay`, proves S-curved calf -> concave Achilles -> rounded heel!)
        .{
            .x = 0,
            .y = ph,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_lat_leg, -90.0, 0.0, 2.86),
            .at = at_lat_leg,
            .fov_deg = 10.6,
            .light_dir = Vec3.init(-0.74, 0.52, 0.42).norm(),
            .mode = .clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.0,
            .draw_stage = false,
        },
        // 5. Plantar/Posterior Heel Pad -> High Carved-In Medial Arch -> Forefoot Ball -> 5 Toe Pulps (Ref 2 Right!)
        .{
            .x = pw,
            .y = ph,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_soles, 166.0, -38.0, 0.68),
            .at = at_soles,
            .fov_deg = 26.0,
            .light_dir = Vec3.init(-0.46, -0.58, -0.67).norm(),
            .mode = .clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.0,
            .draw_stage = false,
        },
        // 6. Anterior Knees-to-Toes Pure Clay Sculpture (`mode = .clay`, Iron Law 4 Geometry Proof!)
        .{
            .x = pw * 2,
            .y = ph,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_legs, 0.0, 8.0, 1.38),
            .at = at_legs,
            .fov_deg = 26.0,
            .light_dir = Vec3.init(0.45, 0.52, 0.72).norm(),
            .mode = .clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.0,
            .draw_stage = false,
        },
        // 7. Standing Posterior Calves, Achilles Sulci, Malleoli & Heel Pure Clay Sculpture (`mode = .clay`, Ref 1 Right!)
        .{
            .x = pw * 3,
            .y = ph,
            .w = W - pw * 3,
            .h = ph,
            .eye = mkEye(at_back_legs, 180.0, 4.0, 1.38),
            .at = at_back_legs,
            .fov_deg = 26.0,
            .light_dir = Vec3.init(0.42, 0.45, -0.79).norm(),
            .mode = .clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.0,
            .draw_stage = false,
        },
    };

    const rgb = try stage.renderSheet(W, H, &panels, ch.pose.head_fwd, ch.pose.head_right, ch.pose.head_up, .{ 0.08, 0.09, 0.11 });
    defer gpa.free(rgb);
    for (1..4) |i| drawVLine(rgb, W, H, @intCast(i * pw), 0, H, .{ 64, 70, 82 });
    drawHLine(rgb, W, H, 0, W, ph, .{ 64, 70, 82 });
    try stage.saveRgbPng(io, out_path, rgb, W, H);

    std.debug.print(
        "{{\"foot_sheet\":\"{s}\",\"preset\":\"{s}\",\"cage_quads\":{d},\"non_manifold_edges\":{d},\"degenerate_quads\":{d},\"max_penetration_mm\":{d:.3},\"exposed_bone_verts\":{d},\"exposed_muscle_verts\":{d},\"foot_height_diff_mm\":{d:.3}}}\n",
        .{
            out_path,
            sp.name,
            ch.manifold.quads,
            ch.manifold.non_manifold_edges,
            ch.manifold.degenerate_quads,
            ch.wrap.max_penetration_mm,
            ch.wrap.exposed_bone_verts,
            ch.wrap.exposed_muscle_verts,
            ch.pose.foot_height_diff_mm,
        },
    );
}

/// Head-neck-girdle landmark audit (`--landmarks [preset]`): bind A-pose, +Z front, cm / degrees / head units.
fn printNeckLandmarks(gpa: std.mem.Allocator, sp: spec.CharSpec) !void {
    var base = try character.BoneBaseCache.init(gpa, sp, .a_pose);
    defer base.deinit();
    const a = &base.anchors;
    const cm = struct {
        fn f(v: f32) f32 {
            return v * 100.0;
        }
    }.f;
    const deg = 180.0 / std.math.pi;
    const notch = a.sternum_line[0];
    const med = a.clavicle_curve[0][0];
    const ac = a.clavicle_curve[0][6];
    const mast = a.mastoid[0];
    const chin = a.chin_menton;
    const lat = ac.x - med.x;
    const clav_d = ac.sub(med);
    const clav_len = @sqrt(clav_d.dot(clav_d));
    const out = std.debug.print;
    out("{{\"preset\":\"{s}\",\"head_h\":{d:.2},\"neck_len_hu\":{d:.3},\n", .{ sp.name, cm(sp.head_h), (chin.y - notch.y) / sp.head_h });
    out(" \"clav_len\":{d:.2},\"clav_retro_deg\":{d:.1},\"clav_elev_deg\":{d:.1},\"clav_med_x\":{d:.2},\n", .{ cm(clav_len), std.math.atan2(med.z - ac.z, lat) * deg, std.math.atan2(ac.y - med.y, @sqrt(lat * lat + (med.z - ac.z) * (med.z - ac.z))) * deg, cm(med.x) });
    out(" \"notch\":[{d:.2},{d:.2}],\"chin\":[{d:.2},{d:.2}],\"mastoid\":[{d:.2},{d:.2},{d:.2}],\"acromion\":[{d:.2},{d:.2},{d:.2}],\n", .{ cm(notch.y), cm(notch.z), cm(chin.y), cm(chin.z), cm(mast.x), cm(mast.y), cm(mast.z), cm(ac.x), cm(ac.y), cm(ac.z) });
    out(" \"notch_ahead_chin\":{d:.2},\"clavmed_ahead_notch\":{d:.2},\"acromion_behind_mastoid\":{d:.2},\"scm_side_deg\":{d:.1},\"scm_front_deg\":{d:.1},\n", .{ cm(notch.z - chin.z), cm(med.z - notch.z), cm(mast.z - ac.z), std.math.atan2(mast.y - notch.y, notch.z - mast.z) * deg, std.math.atan2(mast.y - notch.y, mast.x) * deg });
    out(" \"hyoid\":[{d:.2},{d:.2}],\"c7_spin\":[{d:.2},{d:.2}],\"inlet_depth\":{d:.2},\n", .{ cm(a.hyoid.y), cm(a.hyoid.z), cm(a.spinous[6].y), cm(a.spinous[6].z), cm(notch.z - a.vert_body[7].z) });
    out(" \"cerv_body_z\":[", .{});
    for (0..8) |i| out("{d:.2}{s}", .{ cm(a.vert_body[i].z), if (i < 7) "," else "" });
    out("],\"cerv_body_y\":[", .{});
    for (0..8) |i| out("{d:.2}{s}", .{ cm(a.vert_body[i].y), if (i < 7) "," else "" });
    out("]}}\n", .{});
}

/// 8-Panel Reference-Matched Jaw, Neck & Clavicle/Trapezius Master Sheet (`neck_sheet.png` / `--neck`):
///   Top Row: 0. Front Bone+Muscle Écorché | 1. 90° Telephoto Lateral Écorché | 2. Posterior Nuchal+Trapezius Écorché | 3. 3/4 Submental & Neck Quad Wireframe
///   Bot Row: 4. Front Jaw-Neck-Clavicle Clay | 5. 90° Telephoto Lateral Clay | 6. Posterior Occiput-Neck-C7 Clay | 7. 3/4 Toon + Outline Close-Up
fn renderNeckSheet(
    gpa: std.mem.Allocator,
    io: std.Io,
    stage: *vk_stage.OffscreenStage,
    sp_in: spec.CharSpec,
    out_path: []const u8,
) !void {
    var sp = sp_in;
    // Disable hair on neck diagnostic views so occiput, mastoid, nuchal line, and lateral neck column are 100% unobstructed!
    sp.include_hair = false;
    var ch = try character.build(gpa, sp, .a_pose, 2, false);
    defer ch.deinit();
    stage.uploadMesh(&ch.compiled);

    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};

    const W: u32 = 2400;
    const H: u32 = 1440;
    const pw: u32 = W / 4;
    const ph: u32 = H / 2;

    const k = sp.height / 1.629;
    const y_mid = (sp.y_clavicle + sp.y_chin) * 0.5 + 0.008 * k + ch.pose.y_shift;
    const at_front = Vec3.init(0.0, y_mid, 0.005 * k);
    const at_lat = Vec3.init(0.0, y_mid + 0.010 * k, -0.005 * k);
    const at_back = Vec3.init(0.0, y_mid + 0.006 * k, -0.012 * k);
    const at_34 = Vec3.init(0.0, y_mid + 0.012 * k, 0.006 * k);

    const panels = [8]Panel{
        // 0. Front Jaw, Hyoid, SCM V, Clavicles & Upper Trapezius Écorché
        .{
            .x = 0,
            .y = 0,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_front, 0.0, 2.0, 0.86 * k),
            .at = at_front,
            .fov_deg = 25.0,
            .light_dir = Vec3.init(0.44, 0.52, 0.73).norm(),
            .mode = .toon,
            .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = false, .skin = .none },
            .outline_scale = 0.30,
            .draw_stage = false,
        },
        // 1. Pure 90° Telephoto Lateral Skull-Cervical-Shoulder Écorché (matches profile anatomy refs!)
        .{
            .x = pw,
            .y = 0,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_lat, 90.0, 0.0, 1.56 * k),
            .at = at_lat,
            .fov_deg = 13.5,
            .light_dir = Vec3.init(0.76, 0.48, 0.44).norm(),
            .mode = .toon,
            .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = false, .skin = .none },
            .outline_scale = 0.28,
            .draw_stage = false,
        },
        // 2. Posterior Occiput, Ligamentum Nuchae, Semispinalis/Splenius & Concave Trapezius Écorché
        .{
            .x = pw * 2,
            .y = 0,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_back, 180.0, 3.0, 0.88 * k),
            .at = at_back,
            .fov_deg = 25.0,
            .light_dir = Vec3.init(0.42, 0.50, -0.76).norm(),
            .mode = .toon,
            .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = false, .skin = .none },
            .outline_scale = 0.30,
            .draw_stage = false,
        },
        // 3. 3/4 Submental Jaw & Neck Manifold Pure-Quad Wireframe (`mode = .wire_clay`)
        .{
            .x = pw * 3,
            .y = 0,
            .w = W - pw * 3,
            .h = ph,
            .eye = mkEye(at_34, 32.0, -6.0, 0.78 * k),
            .at = at_34,
            .fov_deg = 25.0,
            .light_dir = Vec3.init(0.48, 0.56, 0.67).norm(),
            .mode = .wire_clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.0,
            .draw_stage = false,
        },
        // 4. Front Jaw-Neck-Collarbone Pure Clay Sculpture (`mode = .clay`, Iron Law 4!)
        .{
            .x = 0,
            .y = ph,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_front, 0.0, 2.0, 0.86 * k),
            .at = at_front,
            .fov_deg = 25.0,
            .light_dir = Vec3.init(0.46, 0.54, 0.70).norm(),
            .mode = .clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.0,
            .draw_stage = false,
        },
        // 5. Pure 90° Telephoto Lateral Jaw-Throat-Nuchal Clay Sculpture (`mode = .clay`, 1:1 with Panel 1!)
        .{
            .x = pw,
            .y = ph,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_lat, 90.0, 0.0, 1.56 * k),
            .at = at_lat,
            .fov_deg = 13.5,
            .light_dir = Vec3.init(0.74, 0.50, 0.45).norm(),
            .mode = .clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.0,
            .draw_stage = false,
        },
        // 6. Posterior Occiput-Neck-C7-Trapezius Pure Clay Sculpture (`mode = .clay`, matches back bare-skin ref!)
        .{
            .x = pw * 2,
            .y = ph,
            .w = pw,
            .h = ph,
            .eye = mkEye(at_back, 180.0, 3.0, 0.88 * k),
            .at = at_back,
            .fov_deg = 25.0,
            .light_dir = Vec3.init(0.42, 0.50, -0.76).norm(),
            .mode = .clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.0,
            .draw_stage = false,
        },
        // 7. 3/4 Toon + Outline Close-Up (`mode = .toon`, verifies crisp silhouette & zero interior neck squiggles!)
        .{
            .x = pw * 3,
            .y = ph,
            .w = W - pw * 3,
            .h = ph,
            .eye = mkEye(at_34, 30.0, 2.0, 0.82 * k),
            .at = at_34,
            .fov_deg = 25.0,
            .light_dir = Vec3.init(0.45, 0.50, 0.74).norm(),
            .mode = .toon,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = 0.90,
            .draw_stage = false,
        },
    };

    const bg = if (sp.stylize_anime > 0.5) [3]f32{ 0.14, 0.16, 0.20 } else [3]f32{ 0.09, 0.10, 0.13 };
    const rgb = try stage.renderSheet(W, H, &panels, ch.pose.head_fwd, ch.pose.head_right, ch.pose.head_up, bg);
    defer gpa.free(rgb);
    for (1..4) |i| drawVLine(rgb, W, H, @intCast(i * pw), 0, H, .{ 68, 75, 88 });
    drawHLine(rgb, W, H, 0, W, ph, .{ 68, 75, 88 });
    try stage.saveRgbPng(io, out_path, rgb, W, H);

    std.debug.print(
        "{{\"neck_sheet\":\"{s}\",\"preset\":\"{s}\",\"cage_quads\":{d},\"non_manifold_edges\":{d},\"degenerate_quads\":{d},\"max_penetration_mm\":{d:.3},\"exposed_bone_verts\":{d},\"exposed_muscle_verts\":{d}}}\n",
        .{
            out_path,
            sp.name,
            ch.manifold.quads,
            ch.manifold.non_manifold_edges,
            ch.manifold.degenerate_quads,
            ch.wrap.max_penetration_mm,
            ch.wrap.exposed_bone_verts,
            ch.wrap.exposed_muscle_verts,
        },
    );
}

/// 8-Panel Buttock & Hip Sheet (`glute_sheet.png` / `--glute`): same cameras on both rows.
///   Top Row (toon + outline): back | 90° telephoto profile | 3/4 back | 3/4 back from below
///   Bot Row (clay):           back | 90° telephoto profile | 3/4 back | 3/4 back from below
fn renderGluteSheet(
    gpa: std.mem.Allocator,
    io: std.Io,
    stage: *vk_stage.OffscreenStage,
    sp_in: spec.CharSpec,
    out_path: []const u8,
) !void {
    var sp = sp_in;
    sp.include_hair = false;
    var ch = try character.build(gpa, sp, .a_pose, 2, false);
    defer ch.deinit();
    stage.uploadMesh(&ch.compiled);

    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};

    const W: u32 = 2400;
    const H: u32 = 1440;
    const pw: u32 = W / 4;
    const ph: u32 = H / 2;

    const k = sp.height / 1.629;
    const at = Vec3.init(0.0, sp.y_crotch + 0.030 * k + ch.pose.y_shift, -0.020 * k);
    const Cam = struct { yaw: f32, pitch: f32, dist: f32, fov: f32, light: Vec3 };
    const cams = [4]Cam{
        .{ .yaw = 180.0, .pitch = 3.0, .dist = 1.25 * k, .fov = 25.0, .light = Vec3.init(0.42, 0.55, -0.72) },
        .{ .yaw = 90.0, .pitch = 0.0, .dist = 2.30 * k, .fov = 13.5, .light = Vec3.init(0.74, 0.50, -0.45) },
        .{ .yaw = 145.0, .pitch = 6.0, .dist = 1.20 * k, .fov = 25.0, .light = Vec3.init(0.50, 0.55, -0.66) },
        .{ .yaw = 160.0, .pitch = -14.0, .dist = 1.15 * k, .fov = 25.0, .light = Vec3.init(0.40, 0.60, -0.70) },
    };
    var panels: [8]Panel = undefined;
    for (0..8) |i| {
        const cm = cams[i % 4];
        const row: u32 = @intCast(i / 4);
        const col: u32 = @intCast(i % 4);
        panels[i] = .{
            .x = pw * col,
            .y = ph * row,
            .w = if (col == 3) W - pw * 3 else pw,
            .h = ph,
            .eye = mkEye(at, cm.yaw, cm.pitch, cm.dist),
            .at = at,
            .fov_deg = cm.fov,
            .light_dir = cm.light.norm(),
            .mode = if (row == 0) .toon else .clay,
            .layers = .{ .skin = .opaque_skin },
            .outline_scale = if (row == 0) 0.90 else 0.0,
            .draw_stage = false,
        };
    }

    const bg = if (sp.stylize_anime > 0.5) [3]f32{ 0.14, 0.16, 0.20 } else [3]f32{ 0.09, 0.10, 0.13 };
    const rgb = try stage.renderSheet(W, H, &panels, ch.pose.head_fwd, ch.pose.head_right, ch.pose.head_up, bg);
    defer gpa.free(rgb);
    for (1..4) |i| drawVLine(rgb, W, H, @intCast(i * pw), 0, H, .{ 68, 75, 88 });
    drawHLine(rgb, W, H, 0, W, ph, .{ 68, 75, 88 });
    try stage.saveRgbPng(io, out_path, rgb, W, H);

    std.debug.print(
        "{{\"glute_sheet\":\"{s}\",\"preset\":\"{s}\",\"cage_quads\":{d},\"non_manifold_edges\":{d},\"degenerate_quads\":{d},\"max_penetration_mm\":{d:.3},\"exposed_bone_verts\":{d},\"exposed_muscle_verts\":{d}}}\n",
        .{ out_path, sp.name, ch.manifold.quads, ch.manifold.non_manifold_edges, ch.manifold.degenerate_quads, ch.wrap.max_penetration_mm, ch.wrap.exposed_bone_verts, ch.wrap.exposed_muscle_verts },
    );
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
    var foot_only: bool = false;
    var neck_only: bool = false;
    var glute_only: bool = false;
    var landmarks_only: bool = false;
    var process_only: bool = false;
    var ui_preview: bool = false;
    var vfxtex_preview: bool = false;
    var bench_only: bool = false;
    var dump_snap: ?[]const u8 = null;
    var snap_out: ?[]const u8 = null;
    var mass_override: ?f32 = null;
    var fat_override: ?f32 = null;
    var sex_override: ?f32 = null;
    var anime_override: ?f32 = null;
    var height_override: ?f32 = null;
    var head_override: ?f32 = null;
    var lax_override: ?f32 = null;
    var out_override: ?[]const u8 = null;

    var args = try init.minimal.args.iterateAllocator(gpa);
    defer args.deinit();
    _ = args.next();
    while (args.next()) |a| {
        if (std.mem.eql(u8, a, "apose")) pose_kind = .a_pose;
        if (std.mem.eql(u8, a, "contrapposto")) pose_kind = .contrapposto;
        if (std.mem.eql(u8, a, "female")) preset_name = "female";
        if (std.mem.eql(u8, a, "male")) preset_name = "male";
        if (std.mem.eql(u8, a, "anime") or std.mem.eql(u8, a, "genshin")) preset_name = "anime";
        if (params_mod.PresetId.parseCli(a)) |pid| preset_override = pid;
        if (std.mem.eql(u8, a, "--foot")) {
            foot_only = true;
        } else if (std.mem.eql(u8, a, "--neck")) {
            neck_only = true;
        } else if (std.mem.eql(u8, a, "--glute")) {
            glute_only = true;
        } else if (std.mem.eql(u8, a, "--landmarks")) {
            landmarks_only = true;
        } else if (std.mem.eql(u8, a, "--process")) {
            process_only = true;
        } else if (std.mem.eql(u8, a, "--ui-preview")) {
            ui_preview = true;
        } else if (std.mem.eql(u8, a, "--vfxtex")) {
            vfxtex_preview = true;
        } else if (std.mem.eql(u8, a, "--bench")) {
            bench_only = true;
        } else if (std.mem.startsWith(u8, a, "--dump-snap=")) {
            dump_snap = a["--dump-snap=".len..];
        } else if (std.mem.startsWith(u8, a, "--snap-out=")) {
            snap_out = a["--snap-out=".len..];
        } else if (std.mem.startsWith(u8, a, "--preset=")) {
            preset_override = params_mod.PresetId.parseCli(a["--preset=".len..]);
        } else if (std.mem.startsWith(u8, a, "--bone=")) {
            const val = a["--bone=".len..];
            if (std.mem.eql(u8, val, "skull")) bone_only = .skull else if (std.mem.eql(u8, val, "thorax")) bone_only = .thorax else if (std.mem.eql(u8, val, "pelvis")) bone_only = .pelvis else if (std.mem.eql(u8, val, "arm")) bone_only = .arm else if (std.mem.eql(u8, val, "leg")) bone_only = .leg else bone_only = .all;
        } else if (std.mem.startsWith(u8, a, "--muscle=")) {
            const val = a["--muscle=".len..];
            if (std.mem.eql(u8, val, "head_neck")) muscle_only = .head_neck else if (std.mem.eql(u8, val, "torso_front")) muscle_only = .torso_front else if (std.mem.eql(u8, val, "torso_back")) muscle_only = .torso_back else if (std.mem.eql(u8, val, "arm")) muscle_only = .arm else if (std.mem.eql(u8, val, "leg")) muscle_only = .leg else muscle_only = .all;
        } else if (std.mem.startsWith(u8, a, "--mass=")) {
            mass_override = std.fmt.parseFloat(f32, a["--mass=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--fat=")) {
            fat_override = std.fmt.parseFloat(f32, a["--fat=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--sex=")) {
            sex_override = std.fmt.parseFloat(f32, a["--sex=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--anime=")) {
            anime_override = std.fmt.parseFloat(f32, a["--anime=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--height=")) {
            height_override = std.fmt.parseFloat(f32, a["--height=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--head=")) {
            head_override = std.fmt.parseFloat(f32, a["--head=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--laxity=")) {
            lax_override = std.fmt.parseFloat(f32, a["--laxity=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--out=")) {
            out_override = a["--out=".len..];
        }
    }

    if (dump_snap) |skind| {
        var sp_p = params_mod.AnatomyParams.fromPreset(preset_override orelse .real_male);
        if (mass_override) |v| sp_p.muscle.mass = std.math.clamp(v, 0.45, 1.80);
        if (fat_override) |v| sp_p.fat.body_fat_pct = std.math.clamp(v, 0.06, 0.45);
        if (sex_override) |v| sp_p.global.sex = std.math.clamp(v, 0.0, 1.0);
        if (anime_override) |v| sp_p.global.stylize_anime = std.math.clamp(v, 0.0, 1.0);
        if (height_override) |v| sp_p.global.height_scale = std.math.clamp(v, 0.62, 1.25);
        if (head_override) |v| sp_p.global.head_scale = std.math.clamp(v, 0.80, 1.45);
        if (lax_override) |v| sp_p.skin.laxity = std.math.clamp(v, 0.0, 1.0);
        const out_p = snap_out orelse return error.MissingSnapOut;
        if (std.mem.eql(u8, skind, "bones")) {
            try character.dumpBonesSnapshot(gpa, io, sp_p, pose_kind, out_p);
        } else if (std.mem.eql(u8, skind, "anatomy")) {
            try character.dumpAnatomySnapshot(gpa, io, sp_p, pose_kind, out_p);
        } else return error.InvalidSnapKind;
        return;
    }

    if (muscle_only) |mreg| {
        var m_sp = if (std.mem.eql(u8, preset_name, "male"))
            ansur.presetRealMale()
        else if (std.mem.eql(u8, preset_name, "female"))
            ansur.presetRealFemale()
        else
            ansur.presetRealMale(); // Default muscle inspection shows real medical male écorché (high definition!)
        if (mass_override) |mo| m_sp.muscle_mass = std.math.clamp(mo, 0.45, 1.80);
        var path_buf: [256]u8 = undefined;
        const out_p = out_override orelse try std.fmt.bufPrint(&path_buf, "zig-out/studio/muscle_{s}.png", .{@tagName(mreg)});
        try renderMuscleInspection(gpa, io, m_sp, mreg, out_p);
        return;
    }

    if (bone_only) |reg| {
        // Default bone inspection uses real medical ANSUR II Female proportions (unless male/anime explicitly chosen)
        const b_sp = if (std.mem.eql(u8, preset_name, "male"))
            ansur.presetRealMale()
        else if (std.mem.eql(u8, preset_name, "anime") and out_override == null)
            ansur.presetRealFemale()
        else if (std.mem.eql(u8, preset_name, "female"))
            ansur.presetRealFemale()
        else
            ansur.presetRealFemale();
        var path_buf: [256]u8 = undefined;
        const out_p = out_override orelse try std.fmt.bufPrint(&path_buf, "zig-out/studio/bone_{s}.png", .{@tagName(reg)});
        try renderBoneInspection(gpa, io, b_sp, reg, out_p);
        return;
    }

    if (foot_only) {
        var f_sp = if (std.mem.eql(u8, preset_name, "male"))
            ansur.presetRealMale()
        else if (std.mem.eql(u8, preset_name, "anime") and out_override != null)
            ansur.presetAnimeTeen()
        else
            ansur.presetRealFemale();
        if (mass_override) |mo| f_sp.muscle_mass = std.math.clamp(mo, 0.45, 1.80);
        const out_p = out_override orelse "zig-out/studio/foot_sheet.png";
        var dummy = try character.buildBonesOnly(gpa, f_sp, .a_pose, .leg);
        defer dummy.compiled.deinit();
        var stage = try vk_stage.OffscreenStage.init(gpa, &dummy.compiled, 2400, 1440);
        defer stage.deinit();
        try renderFootSheet(gpa, io, &stage, f_sp, out_p);
        return;
    }

    if (glute_only) {
        const g_sp = if (std.mem.eql(u8, preset_name, "male"))
            ansur.presetRealMale()
        else if (std.mem.eql(u8, preset_name, "female"))
            ansur.presetRealFemale()
        else
            ansur.presetAnimeTeen();
        const out_p = out_override orelse "zig-out/studio/glute_sheet.png";
        var dummy = try character.buildBonesOnly(gpa, g_sp, .a_pose, .pelvis);
        defer dummy.compiled.deinit();
        var stage = try vk_stage.OffscreenStage.init(gpa, &dummy.compiled, 2400, 1440);
        defer stage.deinit();
        try renderGluteSheet(gpa, io, &stage, g_sp, out_p);
        return;
    }

    if (neck_only) {
        var n_sp = if (std.mem.eql(u8, preset_name, "male"))
            ansur.presetRealMale()
        else if (std.mem.eql(u8, preset_name, "female"))
            ansur.presetRealFemale()
        else
            ansur.presetAnimeTeen();
        if (mass_override) |mo| n_sp.muscle_mass = std.math.clamp(mo, 0.45, 1.80);
        const out_p = out_override orelse "zig-out/studio/neck_sheet.png";
        var dummy = try character.buildBonesOnly(gpa, n_sp, .a_pose, .skull);
        defer dummy.compiled.deinit();
        var stage = try vk_stage.OffscreenStage.init(gpa, &dummy.compiled, 2400, 1440);
        defer stage.deinit();
        try renderNeckSheet(gpa, io, &stage, n_sp, out_p);
        return;
    }

    if (landmarks_only) {
        const l_sp = ansur.deriveFromParams(params_mod.AnatomyParams.fromPreset(preset_override orelse .anime_teen));
        try printNeckLandmarks(gpa, l_sp);
        anat_bones.bone_skull.printCraniometry(l_sp);
        return;
    }

    if (process_only) {
        try renderSculptProcessSheet(gpa, io, out_override orelse "zig-out/studio/sculpt_process.png");
        return;
    }

    if (ui_preview) {
        try renderStudioUiPreview(gpa, io);
        return;
    }
    if (vfxtex_preview) {
        try renderVfxTexPages(gpa, io);
        return;
    }

    if (bench_only) {
        try runPipelineBench(gpa, io);
        return;
    }

    const sp = if (std.mem.eql(u8, preset_name, "female"))
        ansur.presetRealFemale()
    else if (std.mem.eql(u8, preset_name, "male"))
        ansur.presetRealMale()
    else
        ansur.presetAnimeTeen();

    var ch = try character.build(gpa, sp, pose_kind, 2, true);
    defer ch.deinit();

    var stage = try vk_stage.OffscreenStage.init(gpa, &ch.compiled, 2400, 1600);
    defer stage.deinit();

    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};

    const hc = ch.pose.head_center;
    const hf = ch.pose.head_fwd;
    const hr = ch.pose.head_right;
    const hu = ch.pose.head_up;
    const body_mid = Vec3.init(0, sp.height * 0.51, 0);
    const key_light = Vec3.init(0.45, 0.50, 0.74).norm();

    // =========================================================================
    // 0. bone_atlas.png (2400 x 1600): 8-Panel Full Museum Osteology Master Sheet!
    //    Top Row: Full Front | Full 3/4 | Full Back | Skull 3/4 Close-Up
    //    Bot Row: Thorax+Spine | Pelvis+Sacrum | Shoulder+Arm+Hand | Leg+Knee+Foot
    // =========================================================================
    {
        var real_fem = try character.buildBonesOnly(gpa, ansur.presetRealFemale(), .a_pose, .all);
        defer real_fem.compiled.deinit();
        stage.uploadMesh(&real_fem.compiled);

        const rf = ansur.presetRealFemale();
        const rjs = rf.joints();
        const rsh = rjs[@intFromEnum(spec.Bone.upper_arm_l)];
        const rwr = rjs[@intFromEnum(spec.Bone.hand_l)];
        const W: u32 = 2400;
        const H: u32 = 1600;
        const pw: u32 = W / 4;
        const ph: u32 = H / 2;

        const AtlasCam = struct { at: Vec3, yaw: f32, pitch: f32, dist: f32, fov: f32 };
        const cams = [8]AtlasCam{
            .{ .at = Vec3.init(0, rf.height * 0.51, 0), .yaw = 0, .pitch = 2, .dist = 3.45, .fov = 28 },
            .{ .at = Vec3.init(0, rf.height * 0.51, 0), .yaw = 34, .pitch = 4, .dist = 3.45, .fov = 28 },
            .{ .at = Vec3.init(0, rf.height * 0.51, 0), .yaw = 180, .pitch = 2, .dist = 3.45, .fov = 28 },
            .{ .at = Vec3.init(0, rf.headCenterY() - 0.008, 0.01), .yaw = 32, .pitch = 5, .dist = 0.56, .fov = 26 },
            .{ .at = Vec3.init(0, rf.y_bust - 0.04, 0), .yaw = 34, .pitch = 6, .dist = 1.28, .fov = 28 },
            .{ .at = Vec3.init(0, rf.y_hip_joint + 0.02, 0), .yaw = 34, .pitch = 14, .dist = 0.78, .fov = 27 },
            .{ .at = Vec3.init(rsh.x * 0.78, (rsh.y + rwr.y) * 0.5 + 0.05, 0), .yaw = 152, .pitch = 8, .dist = 1.38, .fov = 28 },
            .{ .at = Vec3.init(0, rf.y_knee + 0.04, 0), .yaw = 36, .pitch = 6, .dist = 1.98, .fov = 28 },
        };
        var panels: [8]Panel = undefined;
        for (cams, 0..) |cm, i| {
            const yr = cm.yaw * std.math.pi / 180.0;
            const pr = cm.pitch * std.math.pi / 180.0;
            const eye = cm.at.add(Vec3.init(@sin(yr) * @cos(pr) * cm.dist, @sin(pr) * cm.dist, @cos(yr) * @cos(pr) * cm.dist));
            const ly = (cm.yaw + 34.0) * std.math.pi / 180.0;
            panels[i] = .{
                .x = @intCast((i % 4) * pw),
                .y = @intCast((i / 4) * ph),
                .w = pw,
                .h = ph,
                .eye = eye,
                .at = cm.at,
                .fov_deg = cm.fov,
                .light_dir = Vec3.init(@sin(ly) * 0.82, 0.52, @cos(ly) * 0.82).norm(),
                .mode = .toon,
                .layers = .{ .bone = true, .skin = .none },
                .outline_scale = 0.35,
                .draw_stage = false,
            };
        }
        const rgb = try stage.renderSheet(W, H, &panels, real_fem.pose.head_fwd, real_fem.pose.head_right, real_fem.pose.head_up, .{ 0.11, 0.13, 0.16 });
        defer gpa.free(rgb);
        for (1..4) |i| drawVLine(rgb, W, H, @intCast(i * pw), 0, H, .{ 75, 82, 95 });
        drawHLine(rgb, W, H, 0, W, ph, .{ 75, 82, 95 });
        try stage.saveRgbPng(io, "zig-out/studio/bone_atlas.png", rgb, W, H);

        // Restore main character mesh onto GPU for the remaining full-character sheets
        stage.uploadMesh(&ch.compiled);
    }

    // =========================================================================
    // 0B. muscle_atlas.png (2400 x 1600): 8-Panel Classical Écorché Master Sheet!
    //     Top Row: Full Front | Full 3/4 | Full Back | Head/Neck/Chest Close-Up
    //     Bot Row: Anterior Torso+Abs | Back Trapezius+Lats+TLF | Arm+Horseshoe+Wrist | Leg+Quads+Calves+Achilles
    // =========================================================================
    {
        const rm = ansur.presetRealMale();
        var m_atlas = try character.buildMusclesOnly(gpa, rm, .a_pose, .all);
        defer m_atlas.compiled.deinit();
        stage.uploadMesh(&m_atlas.compiled);

        const rjs = rm.joints();
        const rsh = rjs[@intFromEnum(spec.Bone.upper_arm_l)];
        const rwr = rjs[@intFromEnum(spec.Bone.hand_l)];
        const W: u32 = 2400;
        const H: u32 = 1600;
        const pw: u32 = W / 4;
        const ph: u32 = H / 2;

        const AtlasCam = struct { at: Vec3, yaw: f32, pitch: f32, dist: f32, fov: f32 };
        const cams = [8]AtlasCam{
            .{ .at = Vec3.init(0, rm.height * 0.51, 0), .yaw = 0, .pitch = 2, .dist = 3.70, .fov = 28 },
            .{ .at = Vec3.init(0, rm.height * 0.51, 0), .yaw = 34, .pitch = 4, .dist = 3.70, .fov = 28 },
            .{ .at = Vec3.init(0, rm.height * 0.51, 0), .yaw = 180, .pitch = 2, .dist = 3.70, .fov = 28 },
            .{ .at = Vec3.init(0, rm.y_clavicle + 0.04, 0.02), .yaw = 30, .pitch = 5, .dist = 1.05, .fov = 26 },
            .{ .at = Vec3.init(0, rm.y_waist + 0.07, 0.02), .yaw = 26, .pitch = 5, .dist = 1.48, .fov = 27 },
            .{ .at = Vec3.init(0, rm.y_waist + 0.10, -0.02), .yaw = 156, .pitch = 6, .dist = 1.52, .fov = 27 },
            .{ .at = Vec3.init(rsh.x * 0.90, (rsh.y + rwr.y) * 0.5 + 0.02, 0), .yaw = 62, .pitch = 4, .dist = 1.58, .fov = 27 },
            .{ .at = Vec3.init(0, rm.y_knee + 0.05, 0), .yaw = 148, .pitch = 4, .dist = 2.15, .fov = 27 },
        };
        var panels: [8]Panel = undefined;
        for (cams, 0..) |cm, i| {
            const yr = cm.yaw * std.math.pi / 180.0;
            const pr = cm.pitch * std.math.pi / 180.0;
            const eye = cm.at.add(Vec3.init(@sin(yr) * @cos(pr) * cm.dist, @sin(pr) * cm.dist, @cos(yr) * @cos(pr) * cm.dist));
            const ly = (cm.yaw + 34.0) * std.math.pi / 180.0;
            panels[i] = .{
                .x = @intCast((i % 4) * pw),
                .y = @intCast((i / 4) * ph),
                .w = pw,
                .h = ph,
                .eye = eye,
                .at = cm.at,
                .fov_deg = cm.fov,
                .light_dir = Vec3.init(@sin(ly) * 0.82, 0.52, @cos(ly) * 0.82).norm(),
                .mode = .toon,
                .layers = .{ .bone = true, .muscle = true, .skin = .none },
                .outline_scale = 0.28,
                .draw_stage = false,
            };
        }
        const rgb = try stage.renderSheet(W, H, &panels, m_atlas.pose.head_fwd, m_atlas.pose.head_right, m_atlas.pose.head_up, .{ 0.11, 0.13, 0.16 });
        defer gpa.free(rgb);
        for (1..4) |i| drawVLine(rgb, W, H, @intCast(i * pw), 0, H, .{ 75, 82, 95 });
        drawHLine(rgb, W, H, 0, W, ph, .{ 75, 82, 95 });
        try stage.saveRgbPng(io, "zig-out/studio/muscle_atlas.png", rgb, W, H);
    }

    // =========================================================================
    // 0C. muscle_morph.png (2400 x 1440): 4-Column Biomechanical Morph & Skeleton-Drift Proof!
    //     Col 0: Sarcopenic Atrophy (0.55) | Col 1: Normal Female (0.95)
    //     Col 2: Athletic Hypertrophy (1.55) | Col 3: Extreme Skeleton (+18% shoulder, -12% hip, 1.90m)
    //     Top: Front-3/4 | Bot: Back-3/4 (Also runs 5-preset cortical attachment & tendon invariance audit!)
    // =========================================================================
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

        var sp_atrophy = ansur.presetRealFemale();
        sp_atrophy.name = "sarcopenic_atrophy_055";
        sp_atrophy.muscle_mass = 0.55;
        const sp_normal = ansur.presetRealFemale();
        var sp_hyper = ansur.presetRealMale();
        sp_hyper.name = "hypertrophy_155";
        sp_hyper.muscle_mass = 1.55;
        const sp_extreme = makeExtremeBoneSpec();

        // Same-skeleton tendon invariance check: compare same male skeleton at muscle_mass 0.55 vs 1.55!
        var sp_m_low = ansur.presetRealMale();
        sp_m_low.muscle_mass = 0.55;
        var m_low = try character.buildMusclesOnly(gpa, sp_m_low, .a_pose, .all);
        defer m_low.compiled.deinit();

        const morph_specs = [4]spec.CharSpec{ sp_atrophy, sp_normal, sp_hyper, sp_extreme };
        for (morph_specs, 0..) |msp, ci| {
            var m_inst = try character.buildMusclesOnly(gpa, msp, .a_pose, .all);
            defer m_inst.compiled.deinit();
            stage.uploadMesh(&m_inst.compiled);

            if (m_inst.audit.max_gap_mm > audit_max_gap_mm) {
                audit_max_gap_mm = m_inst.audit.max_gap_mm;
                audit_worst_muscle = m_inst.audit.worst_muscle;
            }
            audit_sum_mean_mm += m_inst.audit.meanGapMm();

            if (ci == 2) {
                // Compare tendon widths between male 0.55 (`m_low`) and male 1.55 (`m_inst`)!
                const t_lo = m_low.audit.tendons;
                const t_hi = m_inst.audit.tendons;
                const pairs = [4][2]f32{
                    .{ t_lo.achilles_w_mm, t_hi.achilles_w_mm },
                    .{ t_lo.patellar_w_mm, t_hi.patellar_w_mm },
                    .{ t_lo.biceps_distal_w_mm, t_hi.biceps_distal_w_mm },
                    .{ t_lo.wrist_flexor_w_mm, t_hi.wrist_flexor_w_mm },
                };
                for (pairs) |pr_w| {
                    if (pr_w[0] > 0.1) {
                        const pct = @abs(pr_w[1] - pr_w[0]) / pr_w[0] * 100.0;
                        if (pct > max_tendon_drift_pct) max_tendon_drift_pct = pct;
                    }
                }
            }

            const mid = Vec3.init(0, msp.height * 0.51, 0);
            const dist = msp.height * 2.15;
            const sub_panels = [2]Panel{
                .{
                    .x = 0,
                    .y = 0,
                    .w = pw,
                    .h = ph,
                    .eye = mid.add(Vec3.init(dist * 0.42, 0.10, dist * 0.90)),
                    .at = mid,
                    .fov_deg = 27.5,
                    .light_dir = Vec3.init(0.55, 0.46, 0.70).norm(),
                    .mode = .toon,
                    .layers = .{ .bone = true, .muscle = true, .skin = .none },
                    .outline_scale = 0.26,
                    .draw_stage = false,
                },
                .{
                    .x = 0,
                    .y = ph,
                    .w = pw,
                    .h = ph,
                    .eye = mid.add(Vec3.init(dist * 0.42, 0.10, -dist * 0.90)),
                    .at = mid,
                    .fov_deg = 27.5,
                    .light_dir = Vec3.init(0.50, 0.46, -0.74).norm(),
                    .mode = .toon,
                    .layers = .{ .bone = true, .muscle = true, .skin = .none },
                    .outline_scale = 0.26,
                    .draw_stage = false,
                },
            };
            const col_rgb = try stage.renderSheet(pw, H, &sub_panels, m_inst.pose.head_fwd, m_inst.pose.head_right, m_inst.pose.head_up, .{ 0.11, 0.13, 0.17 });
            defer gpa.free(col_rgb);
            blitSubImage(out_rgb, W, col_rgb, pw, H, @intCast(ci * pw), 0);
        }
        // 5th perturbation preset: Tall Narrow Atrophy (1.85m, narrow shoulders)
        {
            var m_tn = try character.buildMusclesOnly(gpa, makeTallNarrowSpec(), .a_pose, .all);
            defer m_tn.compiled.deinit();
            if (m_tn.audit.max_gap_mm > audit_max_gap_mm) {
                audit_max_gap_mm = m_tn.audit.max_gap_mm;
                audit_worst_muscle = m_tn.audit.worst_muscle;
            }
            audit_sum_mean_mm += m_tn.audit.meanGapMm();
        }
        // Also fold in current main preset (Stylized Anime) audit!
        if (ch.attach_audit.max_gap_mm > audit_max_gap_mm) {
            audit_max_gap_mm = ch.attach_audit.max_gap_mm;
            audit_worst_muscle = ch.attach_audit.worst_muscle;
        }
        audit_sum_mean_mm = (audit_sum_mean_mm + ch.attach_audit.meanGapMm()) / 6.0;

        for (1..4) |i| drawVLine(out_rgb, W, H, @intCast(i * pw), 0, H, .{ 105, 115, 132 });
        drawHLine(out_rgb, W, H, 0, W, ph, .{ 105, 115, 132 });
        try stage.saveRgbPng(io, "zig-out/studio/muscle_morph.png", out_rgb, W, H);

        // Restore main character mesh onto GPU for the remaining full-character sheets
        stage.uploadMesh(&ch.compiled);
    }

    // =========================================================================
    // 1. anatomy_layers.png (2400 x 1000): 6-Column First-Principles Layer Peel!
    // =========================================================================
    {
        const W: u32 = 2400;
        const H: u32 = 1000;
        const pw: u32 = W / 6;
        const eye = body_mid.add(Vec3.init(0.75, 0.08, 3.35));
        const col_layers = [6]vk_stage.LayerFlags{
            .{ .bone = true, .skin = .none },
            .{ .bone = true, .muscle = true, .skin = .none },
            .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .none },
            .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .xray_glass, .xray_alpha = 0.72 },
            .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .split_ecorche },
            .{ .skin = .opaque_skin },
        };
        var panels: [6]Panel = undefined;
        for (0..6) |i| {
            panels[i] = .{
                .x = @intCast(i * pw),
                .y = 0,
                .w = pw,
                .h = H,
                .eye = eye,
                .at = body_mid,
                .fov_deg = 27.5,
                .light_dir = key_light,
                .mode = .toon,
                .layers = col_layers[i],
                .outline_scale = if (i < 3) 0.42 else 0.95,
                .draw_stage = true,
            };
        }
        const rgb = try stage.renderSheet(W, H, &panels, hf, hr, hu, .{ 0.14, 0.16, 0.20 });
        defer gpa.free(rgb);
        for (1..6) |i| drawVLine(rgb, W, H, @intCast(i * pw), 0, H, .{ 75, 82, 95 });
        try stage.saveRgbPng(io, "zig-out/studio/anatomy_layers.png", rgb, W, H);
    }

    // =========================================================================
    // 1B. containment_check.png (2400 x 1200): 6-PANEL UNCHEATABLE CONTAINMENT STRESS TEST!
    //     Top: Front (0) | Back (180) | Left Profile (+90)
    //     Bot: Right Profile (-90) | FOOT SOLES FROM BELOW (pitch -62, no floor!) | WRISTS & HANDS CLOSE-UP!
    //     Renders Opaque Skin + ALL Real Bones (234k tris) + Muscles + Fat + Veins SIMULTANEOUSLY!
    // =========================================================================
    {
        const W: u32 = 2400;
        const H: u32 = 1200;
        const pw: u32 = W / 3;
        const ph: u32 = H / 2;
        const dist: f32 = 3.45;
        const js = sp.joints();
        const wr_l_w = ch.pose.skin_mats[@intFromEnum(spec.Bone.hand_l)].apply(js[@intFromEnum(spec.Bone.hand_l)]);
        const wr_r_w = ch.pose.skin_mats[@intFromEnum(spec.Bone.hand_r)].apply(js[@intFromEnum(spec.Bone.hand_r)]);
        const hands_mid = Vec3.init(
            (wr_l_w[0] + wr_r_w[0]) * 0.5,
            (wr_l_w[1] + wr_r_w[1]) * 0.5 + ch.pose.y_shift - 0.035,
            (wr_l_w[2] + wr_r_w[2]) * 0.5 + 0.02,
        );
        const ft_l_w = ch.pose.skin_mats[@intFromEnum(spec.Bone.foot_l)].apply(js[@intFromEnum(spec.Bone.foot_l)]);
        const ft_r_w = ch.pose.skin_mats[@intFromEnum(spec.Bone.foot_r)].apply(js[@intFromEnum(spec.Bone.foot_r)]);
        const soles_mid = Vec3.init(
            (ft_l_w[0] + ft_r_w[0]) * 0.5,
            0.025,
            (ft_l_w[2] + ft_r_w[2]) * 0.5 + 0.045,
        );

        const ContCam = struct { at: Vec3, eye: Vec3, fov: f32, light: Vec3, stage: bool };
        const cams = [6]ContCam{
            // 0: Front
            .{ .at = body_mid, .eye = body_mid.add(Vec3.init(0, 0.06, dist)), .fov = 27.5, .light = Vec3.init(0.38, 0.50, 0.78).norm(), .stage = true },
            // 1: Back
            .{ .at = body_mid, .eye = body_mid.add(Vec3.init(0, 0.06, -dist)), .fov = 27.5, .light = Vec3.init(-0.38, 0.50, -0.78).norm(), .stage = true },
            // 2: Left Profile
            .{ .at = body_mid, .eye = body_mid.add(Vec3.init(dist, 0.06, 0)), .fov = 27.5, .light = Vec3.init(0.78, 0.50, -0.38).norm(), .stage = true },
            // 3: Right Profile
            .{ .at = body_mid, .eye = body_mid.add(Vec3.init(-dist, 0.06, 0)), .fov = 27.5, .light = Vec3.init(-0.78, 0.50, 0.38).norm(), .stage = true },
            // 4: FOOT SOLES & HEELS FROM BELOW (anti-blind-spot audit!)
            .{ .at = soles_mid, .eye = soles_mid.add(Vec3.init(0.14, -0.52, -0.26)), .fov = 28.0, .light = Vec3.init(0.30, -0.82, -0.48).norm(), .stage = false },
            // 5: BOTH WRISTS & HANDS CLOSE-UP (front-oblique, 100% unoccluded!)
            .{ .at = hands_mid, .eye = hands_mid.add(Vec3.init(0.08, 0.14, 1.15)), .fov = 28.0, .light = Vec3.init(0.35, 0.50, 0.80).norm(), .stage = false },
        };
        var panels: [6]Panel = undefined;
        for (cams, 0..) |cm, i| {
            panels[i] = .{
                .x = @intCast((i % 3) * pw),
                .y = @intCast((i / 3) * ph),
                .w = pw,
                .h = ph,
                .eye = cm.eye,
                .at = cm.at,
                .fov_deg = cm.fov,
                .light_dir = cm.light,
                .mode = .toon,
                .layers = .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .opaque_skin },
                .outline_scale = 0.85,
                .draw_stage = cm.stage,
            };
        }
        const rgb = try stage.renderSheet(W, H, &panels, hf, hr, hu, .{ 0.14, 0.16, 0.20 });
        defer gpa.free(rgb);
        drawVLine(rgb, W, H, pw, 0, H, .{ 75, 82, 95 });
        drawVLine(rgb, W, H, pw * 2, 0, H, .{ 75, 82, 95 });
        drawHLine(rgb, W, H, 0, W, ph, .{ 75, 82, 95 });
        try stage.saveRgbPng(io, "zig-out/studio/containment_check.png", rgb, W, H);
    }

    // =========================================================================
    // 2. anatomy_closeup.png (2048 x 1024): 4 High-Resolution Anatomical Close-Ups!
    // =========================================================================
    {
        const W: u32 = 2048;
        const H: u32 = 1024;
        const pw: u32 = W / 2;
        const ph: u32 = H / 2;
        const panels = [4]Panel{
            .{
                .x = 0,
                .y = 0,
                .w = pw,
                .h = ph,
                .eye = Vec3.init(0.38, sp.y_clavicle + 0.12, 0.96),
                .at = Vec3.init(0, sp.y_clavicle + 0.08, 0.0),
                .fov_deg = 26.0,
                .light_dir = Vec3.init(0.50, 0.45, 0.74).norm(),
                .mode = .toon,
                .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = true, .skin = .none },
                .outline_scale = 0.40,
                .draw_stage = false,
            },
            .{
                .x = pw,
                .y = 0,
                .w = pw,
                .h = ph,
                .eye = Vec3.init(-0.42, sp.y_waist + 0.08, 1.18),
                .at = Vec3.init(0, sp.y_waist + 0.04, 0.0),
                .fov_deg = 28.0,
                .light_dir = Vec3.init(-0.40, 0.48, 0.78).norm(),
                .mode = .toon,
                .layers = .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .xray_glass, .xray_alpha = 0.65 },
                .outline_scale = 0.40,
                .draw_stage = false,
            },
            .{
                .x = 0,
                .y = ph,
                .w = pw,
                .h = ph,
                .eye = Vec3.init(0.45, sp.y_bust + 0.02, -1.22),
                .at = Vec3.init(0, sp.y_bust - 0.02, 0.0),
                .fov_deg = 28.0,
                .light_dir = Vec3.init(0.42, 0.48, -0.76).norm(),
                .mode = .toon,
                .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = true, .skin = .none },
                .outline_scale = 0.40,
                .draw_stage = false,
            },
            .{
                .x = pw,
                .y = ph,
                .w = pw,
                .h = ph,
                .eye = Vec3.init(0.76, sp.y_knee - 0.02, -1.10),
                .at = Vec3.init(0, sp.y_knee - 0.04, 0.0),
                .fov_deg = 30.0,
                .light_dir = Vec3.init(0.55, 0.42, -0.72).norm(),
                .mode = .toon,
                .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = true, .skin = .none },
                .outline_scale = 0.40,
                .draw_stage = false,
            },
        };
        const rgb = try stage.renderSheet(W, H, &panels, hf, hr, hu, .{ 0.12, 0.14, 0.18 });
        defer gpa.free(rgb);
        drawVLine(rgb, W, H, pw, 0, H, .{ 75, 82, 95 });
        drawHLine(rgb, W, H, 0, W, ph, .{ 75, 82, 95 });
        try stage.saveRgbPng(io, "zig-out/studio/anatomy_closeup.png", rgb, W, H);
    }

    // =========================================================================
    // 3. turnaround.png (2048 x 1024): 5-view Stylized Anime 3-Render-2 Full-Body Contact Sheet
    // =========================================================================
    {
        const W: u32 = 2048;
        const H: u32 = 1024;
        const pw: u32 = W / 5;
        const dist: f32 = 3.55;
        const angles_deg = [5]f32{ 0, 28, 90, 145, 180 };
        var panels: [5]Panel = undefined;
        for (angles_deg, 0..) |deg, i| {
            const rad = deg * std.math.pi / 180.0;
            panels[i] = .{
                .x = @intCast(i * pw),
                .y = 0,
                .w = if (i == 4) W - pw * 4 else pw,
                .h = H,
                .eye = body_mid.add(Vec3.init(@sin(rad) * dist, 0.06, @cos(rad) * dist)),
                .at = body_mid,
                .fov_deg = 28.0,
                .light_dir = key_light,
                .mode = .toon,
                .layers = .{ .skin = .opaque_skin },
                .outline_scale = 1.0,
                .draw_stage = true,
            };
        }
        const rgb = try stage.renderSheet(W, H, &panels, hf, hr, hu, .{ 0.87, 0.89, 0.93 });
        defer gpa.free(rgb);
        for (1..5) |i| drawVLine(rgb, W, H, @intCast(i * pw), 0, H, .{ 195, 200, 210 });
        try stage.saveRgbPng(io, "zig-out/studio/turnaround.png", rgb, W, H);
    }

    // =========================================================================
    // 4. face_sheet.png (2048 x 1024): 6-View Close-Up Head & Face Master Sheet
    // =========================================================================
    {
        const W: u32 = 2048;
        const H: u32 = 1024;
        const pw: u32 = W / 3;
        const ph: u32 = H / 2;
        const fd: f32 = 0.82;
        const look_at = hc.add(Vec3.init(0, -0.008, 0.01));
        const views = [6]struct { yaw: f32, pitch: f32 }{
            .{ .yaw = 0, .pitch = 2 },
            .{ .yaw = 30, .pitch = 3 },
            .{ .yaw = 90, .pitch = 0 },
            .{ .yaw = -30, .pitch = 3 },
            .{ .yaw = 22, .pitch = 32 },
            .{ .yaw = -18, .pitch = -14 },
        };
        var panels: [6]Panel = undefined;
        for (views, 0..) |vw, i| {
            const yr = vw.yaw * std.math.pi / 180.0;
            const pr = vw.pitch * std.math.pi / 180.0;
            panels[i] = .{
                .x = @intCast((i % 3) * pw),
                .y = @intCast((i / 3) * ph),
                .w = if (i % 3 == 2) W - pw * 2 else pw,
                .h = ph,
                .eye = look_at.add(Vec3.init(@sin(yr) * @cos(pr) * fd, @sin(pr) * fd, @cos(yr) * @cos(pr) * fd)),
                .at = look_at,
                .fov_deg = 25.0,
                .light_dir = key_light,
                .mode = .toon,
                .layers = .{ .skin = .opaque_skin },
                .outline_scale = 0.85,
                .draw_stage = false,
            };
        }
        const rgb = try stage.renderSheet(W, H, &panels, hf, hr, hu, .{ 0.89, 0.91, 0.95 });
        defer gpa.free(rgb);
        for (1..3) |i| drawVLine(rgb, W, H, @intCast(i * pw), 0, H, .{ 195, 200, 210 });
        drawHLine(rgb, W, H, 0, W, ph, .{ 195, 200, 210 });
        try stage.saveRgbPng(io, "zig-out/studio/face_sheet.png", rgb, W, H);
    }

    // =========================================================================
    // 5. real_vs_anime.png (2100 x 960): ANSUR II Real Male -> Real Female -> Stylized Anime!
    // =========================================================================
    {
        const W: u32 = 2100;
        const H: u32 = 960;
        const pw: u32 = W / 6;
        const out_rgb = try gpa.alloc(u8, @as(usize, W) * H * 3);
        defer gpa.free(out_rgb);

        const specs = [3]spec.CharSpec{
            ansur.presetRealMale(),
            ansur.presetRealFemale(),
            ansur.presetAnimeTeen(),
        };
        for (specs, 0..) |csp, si| {
            var c_inst = try character.build(gpa, csp, pose_kind, 2, true);
            defer c_inst.deinit();
            stage.uploadMesh(&c_inst.compiled);
            const mid = Vec3.init(0, 0.88, 0);
            const eye = mid.add(Vec3.init(0.75, 0.08, 3.65));
            const sub_panels = [2]Panel{
                .{
                    .x = 0,
                    .y = 0,
                    .w = pw,
                    .h = H,
                    .eye = eye,
                    .at = mid,
                    .fov_deg = 28.0,
                    .light_dir = key_light,
                    .mode = .toon,
                    .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = true, .skin = .none },
                    .outline_scale = 0.42,
                    .draw_stage = true,
                },
                .{
                    .x = pw,
                    .y = 0,
                    .w = pw,
                    .h = H,
                    .eye = eye,
                    .at = mid,
                    .fov_deg = 28.0,
                    .light_dir = key_light,
                    .mode = if (si < 2) .clay else .toon,
                    .layers = .{ .skin = .opaque_skin },
                    .outline_scale = 0.95,
                    .draw_stage = true,
                },
            };
            const pair_rgb = try stage.renderSheet(pw * 2, H, &sub_panels, c_inst.pose.head_fwd, c_inst.pose.head_right, c_inst.pose.head_up, .{ 0.16, 0.18, 0.22 });
            defer gpa.free(pair_rgb);
            blitSubImage(out_rgb, W, pair_rgb, pw * 2, H, @intCast(si * pw * 2), 0);
        }
        for (1..6) |i| drawVLine(out_rgb, W, H, @intCast(i * pw), 0, H, if (i % 2 == 0) .{ 130, 140, 160 } else .{ 65, 70, 82 });
        try stage.saveRgbPng(io, "zig-out/studio/real_vs_anime.png", out_rgb, W, H);
    }

    // =========================================================================
    // 6. skin_physics.png (2400 x 1440): 4-Phenotype Biomechanical XPBD Skin Proof!
    //    Cols: Lean Athletic (9% fat, taut) | Healthy Young (21% fat) | High Body Fat (36% fat) | Elder Lax (92% gravity drape)
    //    Top Row: Front-3/4 Clay Sculpture   | Bot Row: Back-3/4 Clay + ALL Bones/Muscles Containment Proof!
    // =========================================================================
    {
        const W: u32 = 2400;
        const H: u32 = 1440;
        const pw: u32 = W / 4;
        const ph: u32 = H / 2;
        const out_rgb = try gpa.alloc(u8, @as(usize, W) * H * 3);
        defer gpa.free(out_rgb);

        const phenos = [4]spec.CharSpec{
            ansur.presetRealMale(),
            ansur.presetRealFemale(),
            ansur.presetHighFat(),
            ansur.presetElderLax(),
        };
        for (phenos, 0..) |psp, pi| {
            var p_inst = try character.build(gpa, psp, pose_kind, 2, true);
            defer p_inst.deinit();
            stage.uploadMesh(&p_inst.compiled);
            const mid = Vec3.init(0, psp.height * 0.51, 0);
            const sub_panels = [2]Panel{
                // Top: Front-3/4 Clay (shows muscle relief vs fat roundness vs gravity laxity folds!)
                .{
                    .x = 0,
                    .y = 0,
                    .w = pw,
                    .h = ph,
                    .eye = mid.add(Vec3.init(1.25, 0.12, 3.30)),
                    .at = mid,
                    .fov_deg = 27.5,
                    .light_dir = Vec3.init(0.55, 0.45, 0.70).norm(),
                    .mode = .clay,
                    .layers = .{ .skin = .opaque_skin },
                    .outline_scale = 0.0,
                    .draw_stage = true,
                },
                // Bot: Back-3/4 Containment Mode (Clay Skin + ALL Bones & Muscles -> proves 0 poke on ALL phenotypes!)
                .{
                    .x = 0,
                    .y = ph,
                    .w = pw,
                    .h = ph,
                    .eye = mid.add(Vec3.init(1.30, 0.10, -3.28)),
                    .at = mid,
                    .fov_deg = 27.5,
                    .light_dir = Vec3.init(0.50, 0.45, -0.74).norm(),
                    .mode = .clay,
                    .layers = .{ .bone = true, .muscle = true, .fat = false, .vessel = true, .skin = .opaque_skin },
                    .outline_scale = 0.0,
                    .draw_stage = true,
                },
            };
            const col_rgb = try stage.renderSheet(pw, H, &sub_panels, p_inst.pose.head_fwd, p_inst.pose.head_right, p_inst.pose.head_up, .{ 0.15, 0.17, 0.21 });
            defer gpa.free(col_rgb);
            blitSubImage(out_rgb, W, col_rgb, pw, H, @intCast(pi * pw), 0);
        }
        for (1..4) |i| drawVLine(out_rgb, W, H, @intCast(i * pw), 0, H, .{ 110, 120, 138 });
        drawHLine(out_rgb, W, H, 0, W, ph, .{ 110, 120, 138 });
        try stage.saveRgbPng(io, "zig-out/studio/skin_physics.png", out_rgb, W, H);
    }

    // 7. foot_sheet.png (2400 x 1440): 8-Panel Reference-Matched Lower-Leg & 5-Toe Foot Master Sheet!
    try renderFootSheet(gpa, io, &stage, sp, "zig-out/studio/foot_sheet.png");

    // 8. neck_sheet.png (2400 x 1440): 8-Panel Reference-Matched Jaw, Neck & Clavicle/Trapezius Master Sheet!
    try renderNeckSheet(gpa, io, &stage, sp, "zig-out/studio/neck_sheet.png");

    // 9. glute_sheet.png (2400 x 1440): 8-Panel Buttock & Hip Sheet (toon over clay, same cameras)
    try renderGluteSheet(gpa, io, &stage, sp, "zig-out/studio/glute_sheet.png");

    // Print & save structured JSON telemetry (split into two bufPrints to respect Zig's 32-arg fmt limit)
    var json_buf: [2048]u8 = undefined;
    const part1 = try std.fmt.bufPrint(&json_buf,
        \\{{
        \\  "character": "{s}",
        \\  "data_source": "ANSUR II (Gordon et al. 2014, Public Domain) + Holzbaur 2007 / Ward 2009 / Narici 2010",
        \\  "bio": {{ "sex": {d:.2}, "stylize_anime": {d:.2}, "muscle_mass": {d:.2}, "body_fat_pct": {d:.2}, "skin_tightness": {d:.2}, "skin_laxity": {d:.2}, "skin_bend": {d:.2} }},
        \\  "layers": {{ "bones_proxies": {d}, "bone_tris": {d}, "muscles_with_tendons": {d}, "muscle_quads": {d}, "fat_pads": {d}, "superficial_veins": {d} }},
        \\  "myology_audit": {{ "presets_tested": 6, "mean_attachment_gap_mm": {d:.3}, "max_attachment_gap_mm": {d:.3}, "worst_muscle": "{s}", "max_tendon_drift_pct": {d:.2} }},
        \\
    , .{
        sp.name,
        sp.sex,
        sp.stylize_anime,
        sp.muscle_mass,
        sp.body_fat_pct,
        sp.skin_tightness,
        sp.skin_laxity,
        sp.skin_bend_stiffness,
        ch.bone_strands,
        ch.compiled.bone_range.count / 3,
        ch.muscle_strands,
        ch.muscle_quads,
        ch.fat_strands,
        ch.vessel_strands,
        audit_sum_mean_mm,
        audit_max_gap_mm,
        audit_worst_muscle,
        max_tendon_drift_pct,
    });
    const part2 = try std.fmt.bufPrint(json_buf[part1.len..],
        \\  "pose": {{ "kind": "{s}", "foot_height_diff_mm": {d:.3} }},
        \\  "skin_wrap": {{ "wrapped_verts": {d}, "bone_supported_verts": {d}, "mean_tissue_gap_mm": {d:.2}, "max_penetration_mm": {d:.3}, "exposed_bone_verts": {d}, "max_bone_poke_mm": {d:.2}, "worst_poke_y": {d:.3}, "exposed_muscle_verts": {d}, "max_muscle_poke_mm": {d:.2} }},
        \\  "manifold": {{ "cage_verts": {d}, "cage_quads": {d}, "non_manifold_edges": {d}, "degenerate_quads": {d} }},
        \\  "anatomy": {{ "stature_m": {d:.3}, "head_to_body": {d:.2}, "leg_to_height": {d:.3}, "waist_to_hip": {d:.3}, "shoulder_to_hip": {d:.3} }}
        \\}}
        \\
    , .{
        @tagName(pose_kind),
        ch.pose.foot_height_diff_mm,
        ch.wrap.wrapped_verts,
        ch.wrap.bone_supported_verts,
        ch.wrap.mean_tissue_gap_mm,
        ch.wrap.max_penetration_mm,
        ch.wrap.exposed_bone_verts,
        ch.wrap.max_bone_poke_mm,
        ch.wrap.worst_poke_y,
        ch.wrap.exposed_muscle_verts,
        ch.wrap.max_muscle_poke_mm,
        ch.manifold.verts,
        ch.manifold.quads,
        ch.manifold.non_manifold_edges,
        ch.manifold.degenerate_quads,
        sp.height,
        ch.head_to_body_ratio,
        ch.leg_to_height_ratio,
        ch.waist_to_hip_ratio,
        ch.shoulder_to_hip_ratio,
    });
    const json = json_buf[0 .. part1.len + part2.len];
    std.debug.print("{s}", .{json});
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = "zig-out/studio/metrics.json", .data = json });
}

/// Renders an 8-stage 2400x1200 Causal Sculpt Process Sheet proving step-by-step provenance after parameter edits!
fn renderSculptProcessSheet(gpa: std.mem.Allocator, io: std.Io, out_path: []const u8) !void {
    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};
    var pipe = character.CharacterPipeline.init(gpa);
    defer pipe.deinit();

    // 1. Build preset baseline first so parameter-driven bone displacement arrows are real!
    var p = params_mod.AnatomyParams.fromPreset(.real_female);
    _ = try pipe.rebuild(io, p, .contrapposto, 2, true);

    // 2. Re-sculpt with visibly altered skeletal, muscular, and adipose parameters!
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

    const steps = [_]struct { st: trace_mod.SculptStage, prog: f32 }{
        .{ .st = .blueprint, .prog = 1.0 },
        .{ .st = .bones, .prog = 0.86 },
        .{ .st = .bone_anchors, .prog = 1.0 },
        .{ .st = .muscle_paths, .prog = 1.0 },
        .{ .st = .muscles, .prog = 0.78 },
        .{ .st = .fat_attach, .prog = 1.0 },
        .{ .st = .skin_wrap, .prog = 0.55 },
        .{ .st = .styled_final, .prog = 1.0 },
    };

    for (steps, 0..) |step, si| {
        try overlay_gen.buildOverlay(&ov_bufs, &pipe.trace, step.st, step.prog, true);
        stage.uploadOverlay(&ov_bufs);

        var ui = stage.ui_ov.beginFrame(pw, ph, 600.0, 0.0, 0, 0, false, false);
        ui.panel(.{ .x = 8, .y = 8, .w = ui.w - 16, .h = 34 });
        ui.label(18, 25, 14.0, .left, widgets.col_honey, step.st.shortLabel());

        const single = [_]Panel{.{
            .x = 0,
            .y = 0,
            .w = pw,
            .h = ph,
            .eye = eye,
            .at = mid,
            .fov_deg = 27.0,
            .light_dir = key_light,
            .mode = .toon,
            .layers = .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .split_ecorche, .xray_alpha = 0.65 },
            .process = .{ .active = true, .stage = step.st, .progress = step.prog, .show_guides = true, .xray_guides = true },
            .outline_scale = 0.40,
            .draw_stage = true,
        }};
        const cell_rgb = try stage.renderSheetEx(pw, ph, &single, ch.pose.head_fwd, ch.pose.head_right, ch.pose.head_up, .{ 0.12, 0.14, 0.18 }, &pipe.trace, true);
        defer gpa.free(cell_rgb);
        blitSubImage(out_rgb, W, cell_rgb, pw, ph, @intCast((si % 4) * pw), @intCast((si / 4) * ph));
    }

    for (1..4) |i| drawVLine(out_rgb, W, H, @intCast(i * pw), 0, H, .{ 95, 108, 120 });
    drawHLine(out_rgb, W, H, 0, W, ph, .{ 95, 108, 120 });
    try stage.saveRgbPng(io, out_path, out_rgb, W, H);
    std.debug.print(
        "{{\"out\":\"{s}\",\"rebuild_ms\":{d:.1},\"anchor_shift_mean_mm\":{d:.2},\"anchor_shift_max_mm\":{d:.2},\"muscle_gap_mean_mm\":{d:.3},\"muscle_gap_max_mm\":{d:.3},\"fat_muscle_supported\":{d},\"fat_bone_supported\":{d},\"fat_shift_mm\":{d:.2},\"skin_pen_mm\":{d:.3}}}\n",
        .{
            out_path,
            timing.total_ms,
            pipe.trace.stats.mean_anchor_shift_mm,
            pipe.trace.stats.max_anchor_shift_mm,
            ch.attach_audit.meanGapMm(),
            ch.attach_audit.max_gap_mm,
            pipe.trace.stats.fat_muscle_supported,
            pipe.trace.stats.fat_bone_supported,
            pipe.trace.stats.mean_fat_shift_mm,
            ch.wrap.max_penetration_mm,
        },
    );
}

/// The effect-texture browser page for every set -> zig-out/studio/vfxtex_<set>.png (view cycles per set).
fn renderVfxTexPages(gpa: std.mem.Allocator, io: std.Io) !void {
    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};
    var pipe = character.CharacterPipeline.init(gpa);
    defer pipe.deinit();
    var st: state_mod.StudioState = .{};
    _ = try pipe.rebuild(io, st.params, st.pose, 1, false);
    const ch = &pipe.built.?;
    const W: u32 = 1440;
    const H: u32 = 860;
    var stage = try vk_stage.OffscreenStage.init(gpa, &ch.compiled, W, H);
    defer stage.deinit();
    const vt = @import("ui_kit").vfxtex;
    st.page = .vfx;
    for (vt.sets, 0..) |set, si| {
        st.vfx.set = si;
        st.vfx.sel = (si * 3) % set.entries.len;
        st.vfx.view = @intCast(si % 5);
        var base_ui = stage.ui_ov.beginFrame(W, H, 720.0, 1.0, 0, 0, false, false);
        var ui_in: widgets.InputState = .{};
        var su: widgets.StudioUi = .{ .u = &base_ui, .in = &ui_in };
        const tel = panel_ui.TelemetryView.fromPipeline(&pipe);
        panel_ui.draw(&su, &st, &tel);
        const single = [_]Panel{.{ .x = 0, .y = 0, .w = W, .h = H, .eye = Vec3.init(0, 1, 4), .at = Vec3.init(0, 1, 0), .fov_deg = 28.0, .light_dir = Vec3.init(0.3, 0.8, 0.5).norm(), .mode = st.mode, .layers = st.layers, .process = st.process, .outline_scale = 0.5, .draw_stage = false }};
        const rgb = try stage.renderSheetEx(W, H, &single, ch.pose.head_fwd, ch.pose.head_right, ch.pose.head_up, .{ 0.12, 0.14, 0.18 }, &pipe.trace, true);
        defer gpa.free(rgb);
        var buf: [96]u8 = undefined;
        const path = try std.fmt.bufPrint(&buf, "zig-out/studio/vfxtex_{s}.png", .{set.id});
        try stage.saveRgbPng(io, path, rgb, W, H);
        std.debug.print("{s}\n", .{path});
    }
}

/// Renders full interactive director UI frames offscreen (reusing main game UI!) for pixel-level visual verification.
fn renderStudioUiPreview(gpa: std.mem.Allocator, io: std.Io) !void {
    std.Io.Dir.cwd().createDirPath(io, "zig-out/studio") catch {};
    var pipe = character.CharacterPipeline.init(gpa);
    defer pipe.deinit();

    var st: state_mod.StudioState = .{};
    st.selectPreset(.real_female);
    _ = try pipe.rebuild(io, st.params, st.pose, 2, true);

    // Edit bone + muscle + fat params to prove live causal tracking & incremental rebuild!
    st.params.bone.shoulder_width = 1.20;
    st.params.bone.robustness = 1.22;
    st.params.muscle.mass = 1.22;
    st.params.fat.body_fat_pct = 0.27;
    st.params.fat.surface_offset_mm = 3.0;
    _ = try pipe.rebuild(io, st.params, st.pose, 2, true);

    // Test incremental fat-only lazy rebuild speed (interactive L1-L3 sculpt mode skips 12s L5 skin!)
    st.params.fat.gluteal = 1.30;
    const t_fat = try pipe.rebuildEx(io, st.params, st.pose, 2, true, false);

    const ch = &pipe.built.?;
    const W: u32 = 1440;
    const H: u32 = 860;
    var stage = try vk_stage.OffscreenStage.init(gpa, &ch.compiled, W, H);
    defer stage.deinit();
    var ov_bufs = overlay_gen.OverlayBuffers.init(gpa);
    defer ov_bufs.deinit();

    const views = [_]struct { path: []const u8, tab: state_mod.ParamTab, stage: trace_mod.SculptStage, prog: f32, yaw: f32, dist: f32, ty: f32 }{
        .{ .path = "zig-out/studio/studio_ui.png", .tab = .bone, .stage = .muscle_paths, .prog = 1.0, .yaw = 0.36, .dist = 4.02, .ty = 0.75 },
        .{ .path = "zig-out/studio/studio_ui_fat.png", .tab = .fat, .stage = .fat_attach, .prog = 1.0, .yaw = 0.48, .dist = 3.25, .ty = 0.88 },
    };

    for (views) |vw| {
        st.active_tab = vw.tab;
        st.process.active = true;
        st.process.stage = vw.stage;
        st.process.progress = vw.prog;
        st.process.show_guides = true;
        st.process.xray_guides = true;
        st.yaw = vw.yaw;
        st.dist = vw.dist;
        st.target_y = vw.ty;

        try overlay_gen.buildOverlay(&ov_bufs, &pipe.trace, st.process.stage, st.process.progress, st.process.show_guides);
        stage.uploadOverlay(&ov_bufs);

        var base_ui = stage.ui_ov.beginFrame(W, H, 720.0, 1.0, 0, 0, false, false);
        var ui_in: widgets.InputState = .{};
        var su: widgets.StudioUi = .{ .u = &base_ui, .in = &ui_in };
        const tel = panel_ui.TelemetryView.fromPipeline(&pipe);
        panel_ui.draw(&su, &st, &tel);

        const at = Vec3.init(0, st.target_y, 0);
        const eye = at.add(Vec3.init(@sin(st.yaw) * @cos(st.pitch) * st.dist, @sin(st.pitch) * st.dist, @cos(st.yaw) * @cos(st.pitch) * st.dist));
        const light_dir = Vec3.init(@sin(st.light_yaw) * @cos(st.light_elev), @sin(st.light_elev), @cos(st.light_yaw) * @cos(st.light_elev)).norm();

        const single = [_]Panel{.{
            .x = 0,
            .y = 0,
            .w = W,
            .h = H,
            .eye = eye,
            .at = at,
            .fov_deg = 28.0,
            .light_dir = light_dir,
            .mode = st.mode,
            .layers = st.layers,
            .process = st.process,
            .outline_scale = 0.50,
            .draw_stage = true,
        }};
        const rgb = try stage.renderSheetEx(W, H, &single, ch.pose.head_fwd, ch.pose.head_right, ch.pose.head_up, .{ 0.12, 0.14, 0.18 }, &pipe.trace, true);
        defer gpa.free(rgb);
        try stage.saveRgbPng(io, vw.path, rgb, W, H);
    }

    std.debug.print(
        "{{\"ui_preview\":\"ok\",\"fat_incremental_stage\":\"{s}\",\"fat_incremental_ms\":{d:.1},\"bone_ms\":{d:.1},\"muscle_ms\":{d:.1},\"fat_ms\":{d:.1},\"skin_ms\":{d:.1}}}\n",
        .{ @tagName(t_fat.stage_rebuilt), t_fat.total_ms, t_fat.bone_ms, t_fat.muscle_ms, t_fat.fat_ms, t_fat.skin_ms },
    );
}

fn printBenchRow(label: []const u8, t: character.RebuildTiming) void {
    std.debug.print(
        "  {s: <12}: total={d:7.1}ms (bone={d:6.1} musc={d:6.1} fat={d:5.1} skin={d:7.1} comp={d:5.1})\n",
        .{ label, t.total_ms, t.bone_ms, t.muscle_ms, t.fat_ms, t.skin_ms, t.compile_ms },
    );
}

fn runPipelineBench(gpa: std.mem.Allocator, io: std.Io) !void {
    _ = win_vk.load();
    var gpu_solver: ?gpu_wrap.GpuSkinSolver = gpu_wrap.GpuSkinSolver.initStandalone(gpa) catch null;
    defer if (gpu_solver) |*gs| gs.deinit();

    // Benchmark BOTH 24-thread CPU AND Vulkan 1.3 GPU Compute head-to-head!
    var pipe = character.CharacterPipeline.init(gpa);
    defer pipe.deinit();
    pipe.full_audit = false;
    pipe.pack_merged = false; // interactive zero-repack 6-slot GPU mode!
    pipe.debug_profile = false;

    var p = params_mod.AnatomyParams.fromPreset(.anime_teen);
    const t_full_cpu = try pipe.rebuildEx(io, p, .contrapposto, 2, true, true);
    p.bone.shoulder_width = 1.16;
    const t_bone_cpu = try pipe.rebuildEx(io, p, .contrapposto, 2, true, false);
    p.muscle.mass = 1.24;
    const t_musc_cpu = try pipe.rebuildEx(io, p, .contrapposto, 2, true, false);
    p.fat.gluteal = 1.28;
    const t_fat_cpu = try pipe.rebuildEx(io, p, .contrapposto, 2, true, false);
    p.skin.tightness = 0.72;
    const t_skin_cpu = try pipe.rebuildEx(io, p, .contrapposto, 2, true, true);
    p.skin.tightness = 0.60;
    const t_lod1_cpu = try pipe.rebuildEx(io, p, .contrapposto, 1, true, true);
    pipe.full_audit = true;
    p.skin.tightness = 0.65;
    const t_cpu_audit = try pipe.rebuildEx(io, p, .contrapposto, 2, true, true);
    const cpu_pen = pipe.built.?.wrap.max_penetration_mm;
    const mgap = pipe.built.?.attach_audit.meanGapMm();
    pipe.full_audit = false;

    std.debug.print("=== [1] 24-Thread CPU + 6-Slot Zero-Repack Pipeline ===\n", .{});
    printBenchRow("full_cold", t_full_cpu);
    printBenchRow("bone_lazy", t_bone_cpu);
    printBenchRow("musc_lazy", t_musc_cpu);
    printBenchRow("fat_lazy", t_fat_cpu);
    printBenchRow("skin_lod2", t_skin_cpu);
    printBenchRow("skin_lod1", t_lod1_cpu);
    printBenchRow("cpu+audit", t_cpu_audit);
    std.debug.print("  cpu_audit   : max_pen_mm={d:.3} muscle_gap_mm={d:.3}\n", .{ cpu_pen, mgap });

    if (gpu_solver) |*gs| {
        pipe.gpu_hook = gs.hook();
        p.skin.tightness = 0.75;
        const t_gpu_cold = try pipe.rebuildEx(io, p, .contrapposto, 2, true, true);
        p.skin.tightness = 0.68;
        const t_gpu_hot = try pipe.rebuildEx(io, p, .contrapposto, 2, true, true);
        p.skin.tightness = 0.62;
        const t_gpu_lod1 = try pipe.rebuildEx(io, p, .contrapposto, 1, true, true);
        pipe.full_audit = true;
        p.skin.tightness = 0.65;
        const t_gpu_audit = try pipe.rebuildEx(io, p, .contrapposto, 2, true, true);
        const gpu_pen = pipe.built.?.wrap.max_penetration_mm;
        pipe.full_audit = false;
        std.debug.print("=== [2] Vulkan 1.3 GPU Compute (GTX 1080 VRAM BVH) ===\n", .{});
        printBenchRow("gpu_bvh_up", t_gpu_cold);
        printBenchRow("gpu_lod2", t_gpu_hot);
        printBenchRow("gpu_lod1", t_gpu_lod1);
        printBenchRow("gpu+audit", t_gpu_audit);
        std.debug.print("  gpu_audit   : max_pen_mm={d:.3}\n", .{gpu_pen});
    }
}
