const std = @import("std");
const builtin = @import("builtin");
const c = @import("c");
const ui_kit = @import("ui_kit");
const spec = @import("../core/spec.zig");
const anat_bones = @import("../anatomy/bones/mod.zig");
const anat_muscles = @import("../anatomy/muscles/mod.zig");
const compiler = @import("../pipeline/compiler.zig");
const overlay_gen = @import("../pipeline/overlay_gen.zig");
const trace_mod = @import("../anatomy/trace.zig");
const stage3d = @import("stage3d.zig");
const ui_overlay = @import("ui_overlay.zig");
const win_vk = if (builtin.os.tag == .windows) @import("win_vk") else struct {};
comptime {
    _ = win_vk;
}

const math = ui_kit.math;
const png = ui_kit.png;
const vk = ui_kit.vk;
const sync = ui_kit.sync;

pub const Vec3 = math.Vec3;
pub const Mat4 = math.Mat4;
pub const StudioVertex = compiler.StudioVertex;
pub const IndexRange = compiler.IndexRange;
pub const StudioUBO = stage3d.StudioUBO;
pub const ViewMode = stage3d.ViewMode;
pub const SkinMode = stage3d.SkinMode;
pub const LayerFlags = stage3d.LayerFlags;
pub const ProcessView = stage3d.ProcessView;
pub const check = vk.check;

pub const Panel = struct { x: u32, y: u32, w: u32, h: u32, eye: Vec3, at: Vec3, fov_deg: f32 = 30.0, light_dir: Vec3 = Vec3.init(0.45, 0.55, 0.70), mode: ViewMode = .toon, layers: LayerFlags = .{}, process: ProcessView = .{}, outline_scale: f32 = 1.0, draw_stage: bool = true };
pub const CamSpec = struct { at: Vec3, yaw: f32, pitch: f32, dist: f32, fov: f32, mode: ViewMode = .toon, layers: LayerFlags = .{ .bone = true, .muscle = true, .skin = .none }, outline: f32 = 0.30, draw_stage: bool = false, light_dir: ?Vec3 = null };

pub fn mkEye(at: Vec3, yaw_deg: f32, pitch_deg: f32, dist: f32) Vec3 {
    const yr = yaw_deg * std.math.pi / 180.0;
    const pr = pitch_deg * std.math.pi / 180.0;
    return at.add(Vec3.init(@sin(yr) * @cos(pr) * dist, @sin(pr) * dist, @cos(yr) * @cos(pr) * dist));
}

pub fn camToPanel(cm: CamSpec, px: u32, py: u32, w: u32, h: u32) Panel {
    const ly = (cm.yaw + 34.0) * std.math.pi / 180.0;
    return .{ .x = px, .y = py, .w = w, .h = h, .eye = mkEye(cm.at, cm.yaw, cm.pitch, cm.dist), .at = cm.at, .fov_deg = cm.fov, .light_dir = cm.light_dir orelse Vec3.init(@sin(ly) * 0.82, 0.52, @cos(ly) * 0.82).norm(), .mode = cm.mode, .layers = cm.layers, .outline_scale = cm.outline, .draw_stage = cm.draw_stage };
}

pub fn drawHLine(rgb: []u8, w: u32, h: u32, x0: u32, x1: u32, y: u32, col: [3]u8) void {
    if (y >= h) return;
    for (@min(x0, w)..@min(x1, w)) |x| rgb[(y * w + x) * 3 ..][0..3].* = col;
}

pub fn drawVLine(rgb: []u8, w: u32, h: u32, x: u32, y0: u32, y1: u32, col: [3]u8) void {
    if (x >= w) return;
    for (@min(y0, h)..@min(y1, h)) |y| rgb[(y * w + x) * 3 ..][0..3].* = col;
}

pub fn drawGridLines(rgb: []u8, w: u32, h: u32, cols: u32, rows: u32, col: [3]u8) void {
    const pw = w / cols;
    const ph = h / rows;
    for (1..cols) |ci| drawVLine(rgb, w, h, @intCast(ci * pw), 0, h, col);
    for (1..rows) |ri| drawHLine(rgb, w, h, 0, w, @intCast(ri * ph), col);
}

pub fn blitSubImage(dst: []u8, dst_w: u32, src: []const u8, src_w: u32, src_h: u32, ox: u32, oy: u32) void {
    for (0..src_h) |y| @memcpy(dst[((oy + y) * dst_w + ox) * 3 ..][0 .. src_w * 3], src[y * src_w * 3 ..][0 .. src_w * 3]);
}

pub fn ensureParentDir(io: std.Io, path: []const u8) void {
    if (std.mem.lastIndexOfAny(u8, path, "/\\")) |slash| std.Io.Dir.cwd().createDirPath(io, path[0..slash]) catch {};
}

pub const CamRow = struct { at: Vec3, y: f32, p: f32, d: f32, f: f32 };
pub fn packCams(comptime N: usize, rows: [N]CamRow, l: LayerFlags, ol: f32) [N]CamSpec {
    var out: [N]CamSpec = undefined;
    for (rows, 0..) |r, i| out[i] = .{ .at = r.at, .yaw = r.y, .pitch = r.p, .dist = r.d, .fov = r.f, .layers = l, .outline = ol };
    return out;
}

pub fn boneInspectCams(sp: spec.CharSpec, region: anat_bones.BoneRegion, lay: LayerFlags, outline: f32) [6]CamSpec {
    const js = sp.joints();
    const sh_l = js[@backingInt(spec.Bone.upper_arm_l)];
    const el_l = js[@backingInt(spec.Bone.forearm_l)];
    const wr_l = js[@backingInt(spec.Bone.hand_l)];
    const kn_l = js[@backingInt(spec.Bone.shin_l)];
    const an_l = js[@backingInt(spec.Bone.foot_l)];
    const sk_c = Vec3.init(0, sp.headCenterY() - 0.005, 0.008);
    const th_c = Vec3.init(0, sp.y_bust - 0.04, 0);
    const pv_c = Vec3.init(0, sp.y_hip_joint + 0.02, 0);
    const wr_c = wr_l.add(Vec3.init(0.03, -0.05, 0.01));
    const lg_c = Vec3.init(0, sp.y_knee + 0.04, 0);
    const all_c = Vec3.init(0, sp.height * 0.51, 0);
    const rows: [6]CamRow = switch (region) {
        .skull => .{ .{ .at = sk_c, .y = 0, .p = 2, .d = 0.56, .f = 26 }, .{ .at = sk_c, .y = 36, .p = 6, .d = 0.56, .f = 26 }, .{ .at = sk_c, .y = 90, .p = 0, .d = 0.58, .f = 26 }, .{ .at = sk_c, .y = 180, .p = 4, .d = 0.58, .f = 26 }, .{ .at = Vec3.init(0, sp.headCenterY() - 0.015, 0.020), .y = -32, .p = -22, .d = 0.56, .f = 26 }, .{ .at = Vec3.init(0, sp.yNose() - 0.008, 0.045), .y = 20, .p = 24, .d = 0.48, .f = 25 } },
        .thorax => .{ .{ .at = th_c, .y = 0, .p = 4, .d = 1.38, .f = 28 }, .{ .at = th_c, .y = 38, .p = 6, .d = 1.38, .f = 28 }, .{ .at = Vec3.init(0, sp.y_bust - 0.06, -0.02), .y = 90, .p = 0, .d = 1.48, .f = 28 }, .{ .at = Vec3.init(0, sp.y_bust - 0.06, -0.02), .y = 180, .p = 4, .d = 1.42, .f = 28 }, .{ .at = Vec3.init(0, sp.y_bust + 0.04, 0.06), .y = 26, .p = 16, .d = 0.92, .f = 26 }, .{ .at = Vec3.init(0, sp.y_waist - 0.04, -0.04), .y = 148, .p = 10, .d = 0.88, .f = 26 } },
        .pelvis => .{ .{ .at = pv_c, .y = 0, .p = 8, .d = 0.82, .f = 27 }, .{ .at = pv_c, .y = 42, .p = 12, .d = 0.82, .f = 27 }, .{ .at = pv_c, .y = 90, .p = 4, .d = 0.80, .f = 27 }, .{ .at = pv_c, .y = 180, .p = 8, .d = 0.82, .f = 27 }, .{ .at = pv_c, .y = 142, .p = 16, .d = 0.82, .f = 27 }, .{ .at = pv_c, .y = 0, .p = 68, .d = 0.78, .f = 28 } },
        .arm => .{ .{ .at = Vec3.init(sh_l.x * 0.75, (sh_l.y + wr_l.y) * 0.5 + 0.04, 0), .y = 0, .p = 4, .d = 1.65, .f = 28 }, .{ .at = Vec3.init(sh_l.x * 0.65, sh_l.y - 0.04, -0.02), .y = 152, .p = 8, .d = 0.92, .f = 27 }, .{ .at = Vec3.init(sh_l.x * 0.85, sh_l.y - 0.02, 0.01), .y = 38, .p = 18, .d = 0.88, .f = 27 }, .{ .at = el_l, .y = 42, .p = 6, .d = 0.65, .f = 26 }, .{ .at = wr_c, .y = 18, .p = 12, .d = 0.44, .f = 26 }, .{ .at = wr_c, .y = 120, .p = 10, .d = 0.44, .f = 26 } },
        .leg => .{ .{ .at = lg_c, .y = 0, .p = 2, .d = 2.10, .f = 28 }, .{ .at = lg_c, .y = 42, .p = 4, .d = 2.10, .f = 28 }, .{ .at = lg_c, .y = 155, .p = 4, .d = 2.10, .f = 28 }, .{ .at = Vec3.init(kn_l.x, sp.y_hip_joint - 0.02, 0), .y = 32, .p = 8, .d = 0.72, .f = 26 }, .{ .at = kn_l, .y = 38, .p = 6, .d = 0.58, .f = 26 }, .{ .at = an_l.add(Vec3.init(0, -0.02, 0.05)), .y = 52, .p = 24, .d = 0.54, .f = 26 } },
        .all => .{ .{ .at = all_c, .y = 0, .p = 2, .d = 3.50, .f = 28 }, .{ .at = all_c, .y = 35, .p = 4, .d = 3.50, .f = 28 }, .{ .at = all_c, .y = 90, .p = 0, .d = 3.50, .f = 28 }, .{ .at = all_c, .y = 180, .p = 2, .d = 3.50, .f = 28 }, .{ .at = Vec3.init(0, sp.headCenterY() - 0.01, 0.01), .y = 32, .p = 5, .d = 0.62, .f = 26 }, .{ .at = Vec3.init(0, sp.y_waist + 0.04, 0), .y = 32, .p = 8, .d = 1.45, .f = 28 } },
    };
    return packCams(6, rows, lay, outline);
}

pub fn muscleInspectCams(sp: spec.CharSpec, region: anat_muscles.MuscleRegion, lay: LayerFlags, outline: f32) [6]CamSpec {
    const js = sp.joints();
    const sh_l = js[@backingInt(spec.Bone.upper_arm_l)];
    const el_l = js[@backingInt(spec.Bone.forearm_l)];
    const wr_l = js[@backingInt(spec.Bone.hand_l)];
    const an_l = js[@backingInt(spec.Bone.foot_l)];
    const hn_c = Vec3.init(0, sp.y_chin - 0.01, 0.01);
    const tf_c = Vec3.init(0, sp.y_waist + 0.07, 0.02);
    const tb_c = Vec3.init(0, sp.y_waist + 0.09, -0.02);
    const arm_c = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0);
    const lg_c = Vec3.init(0, sp.y_knee - 0.02, 0.02);
    const all_c = Vec3.init(0, sp.height * 0.51, 0);
    const rows: [6]CamRow = switch (region) {
        .head_neck => .{ .{ .at = hn_c, .y = 0, .p = 2, .d = 0.78, .f = 26 }, .{ .at = hn_c, .y = 42, .p = 4, .d = 0.78, .f = 26 }, .{ .at = Vec3.init(0, sp.y_chin - 0.01, 0.00), .y = 90, .p = 2, .d = 0.78, .f = 26 }, .{ .at = Vec3.init(0, sp.y_chin - 0.02, -0.01), .y = 152, .p = 6, .d = 0.80, .f = 26 }, .{ .at = hn_c, .y = 36, .p = 4, .d = 0.76, .f = 26 }, .{ .at = hn_c, .y = 36, .p = 4, .d = 0.76, .f = 26 } },
        .torso_front => .{ .{ .at = tf_c, .y = 0, .p = 4, .d = 1.48, .f = 27 }, .{ .at = tf_c, .y = 36, .p = 5, .d = 1.46, .f = 27 }, .{ .at = tf_c, .y = 76, .p = 4, .d = 1.44, .f = 27 }, .{ .at = Vec3.init(0, sp.y_bust + 0.02, 0.03), .y = 28, .p = 8, .d = 0.98, .f = 26 }, .{ .at = tf_c, .y = 30, .p = 5, .d = 1.42, .f = 27 }, .{ .at = tf_c, .y = 30, .p = 5, .d = 1.42, .f = 27 } },
        .torso_back => .{ .{ .at = tb_c, .y = 180, .p = 4, .d = 1.50, .f = 27 }, .{ .at = tb_c, .y = 144, .p = 6, .d = 1.48, .f = 27 }, .{ .at = tb_c, .y = 104, .p = 4, .d = 1.48, .f = 27 }, .{ .at = Vec3.init(0, sp.y_bust + 0.04, -0.03), .y = 155, .p = 10, .d = 1.02, .f = 26 }, .{ .at = tb_c, .y = 152, .p = 5, .d = 1.46, .f = 27 }, .{ .at = tb_c, .y = 152, .p = 5, .d = 1.46, .f = 27 } },
        .arm => .{ .{ .at = arm_c, .y = 18, .p = 4, .d = 1.68, .f = 27 }, .{ .at = arm_c, .y = 92, .p = 4, .d = 1.62, .f = 27 }, .{ .at = arm_c, .y = 160, .p = 6, .d = 1.62, .f = 27 }, .{ .at = el_l.mul(0.55).add(wr_l.mul(0.45)), .y = 34, .p = 6, .d = 0.88, .f = 26 }, .{ .at = arm_c, .y = 62, .p = 4, .d = 1.62, .f = 27 }, .{ .at = arm_c, .y = 62, .p = 4, .d = 1.62, .f = 27 } },
        .leg => .{ .{ .at = lg_c, .y = 0, .p = 3, .d = 2.28, .f = 27 }, .{ .at = lg_c, .y = 52, .p = 5, .d = 2.28, .f = 27 }, .{ .at = Vec3.init(0, sp.y_knee - 0.02, 0.00), .y = 180, .p = 3, .d = 2.28, .f = 27 }, .{ .at = an_l.add(Vec3.init(0, 0.02, 0.055)), .y = -58, .p = 16, .d = 0.56, .f = 26 }, .{ .at = lg_c, .y = 36, .p = 4, .d = 2.26, .f = 27 }, .{ .at = lg_c, .y = 36, .p = 4, .d = 2.26, .f = 27 } },
        .all => .{ .{ .at = all_c, .y = 0, .p = 2, .d = 3.55, .f = 28 }, .{ .at = all_c, .y = 38, .p = 4, .d = 3.55, .f = 28 }, .{ .at = all_c, .y = 90, .p = 2, .d = 3.55, .f = 28 }, .{ .at = all_c, .y = 180, .p = 2, .d = 3.55, .f = 28 }, .{ .at = all_c, .y = 32, .p = 3, .d = 3.55, .f = 28 }, .{ .at = all_c, .y = 32, .p = 3, .d = 3.55, .f = 28 } },
    };
    return packCams(6, rows, lay, outline);
}

pub const OffscreenStage = struct {
    gpa: std.mem.Allocator,
    inst: c.VkInstance,
    phys: c.VkPhysicalDevice,
    mp: c.VkPhysicalDeviceMemoryProperties,
    dev: c.VkDevice,
    queue: c.VkQueue,
    cpool: c.VkCommandPool,
    cmd: c.VkCommandBuffer,
    fence: c.VkFence,
    stage: stage3d.Stage3D,
    ui_ov: ui_overlay.UiOverlay,
    msaa_img: vk.Image,
    depth_img: vk.Image,
    resolve_img: vk.Image,
    readback: vk.Buffer,
    max_w: u32,
    max_h: u32,

    pub fn init(gpa: std.mem.Allocator, comp: *const compiler.CompiledMesh, max_w: u32, max_h: u32) !OffscreenStage {
        if (builtin.os.tag == .windows and !win_vk.load()) return error.Vulkan;
        const inst = try vk.createInstance("moon-studio", &.{});
        const gp = try stage3d.pickGpu(inst, c.VK_QUEUE_GRAPHICS_BIT, null);
        const dq = try stage3d.createDevice(gp.phys, gp.qf, false, true);
        const cf = try stage3d.createCmdFence(dq.dev, gp.qf, true);

        const col_fmt = c.VK_FORMAT_B8G8R8A8_UNORM;
        const dep_fmt = c.VK_FORMAT_D32_SFLOAT;
        const smp_cnt = c.VK_SAMPLE_COUNT_4_BIT;
        var stage = try stage3d.Stage3D.init(gpa, gp.phys, dq.dev, gp.mp, col_fmt, dep_fmt, smp_cnt, 16, cf.cmd, dq.queue, cf.fence);
        stage.uploadMesh(comp);
        const ui_ov = try ui_overlay.UiOverlay.init(gpa, dq.dev, gp.mp, col_fmt);

        const col_a = c.VK_IMAGE_ASPECT_COLOR_BIT;
        return .{ .gpa = gpa, .inst = inst, .phys = gp.phys, .mp = gp.mp, .dev = dq.dev, .queue = dq.queue, .cpool = cf.cpool, .cmd = cf.cmd, .fence = cf.fence, .stage = stage, .ui_ov = ui_ov, .msaa_img = try vk.createImage(dq.dev, gp.mp, max_w, max_h, col_fmt, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, smp_cnt, col_a), .depth_img = try vk.createImage(dq.dev, gp.mp, max_w, max_h, dep_fmt, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT, smp_cnt, c.VK_IMAGE_ASPECT_DEPTH_BIT), .resolve_img = try vk.createImage(dq.dev, gp.mp, max_w, max_h, col_fmt, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSFER_SRC_BIT, 1, col_a), .readback = try vk.createBuffer(dq.dev, gp.mp, @as(usize, max_w) * max_h * 4, c.VK_BUFFER_USAGE_TRANSFER_DST_BIT), .max_w = max_w, .max_h = max_h };
    }

    pub fn uploadMesh(st: *OffscreenStage, comp: *const compiler.CompiledMesh) void {
        st.stage.uploadMesh(comp);
    }
    pub fn uploadOverlay(st: *OffscreenStage, ov: *const overlay_gen.OverlayBuffers) void {
        st.stage.uploadOverlay(ov);
    }

    pub fn deinit(st: *OffscreenStage) void {
        _ = c.vkDeviceWaitIdle(st.dev);
        vk.destroyBuffer(st.dev, st.readback);
        for ([3]vk.Image{ st.resolve_img, st.depth_img, st.msaa_img }) |im| vk.destroyImage(st.dev, im);
        st.ui_ov.deinit();
        st.stage.deinit();
        c.vkDestroyFence(st.dev, st.fence, null);
        c.vkDestroyCommandPool(st.dev, st.cpool, null);
        c.vkDestroyDevice(st.dev, null);
        c.vkDestroyInstance(st.inst, null);
    }

    pub fn renderSheet(st: *OffscreenStage, w: u32, h: u32, panels: []const Panel, head_fwd: Vec3, head_right: Vec3, head_up: Vec3, clear_col: [3]f32) ![]u8 {
        return st.renderSheetEx(w, h, panels, head_fwd, head_right, head_up, clear_col, null, false);
    }

    pub fn renderSheetEx(st: *OffscreenStage, w: u32, h: u32, panels: []const Panel, head_fwd: Vec3, head_right: Vec3, head_up: Vec3, clear_col: [3]f32, trace: ?*const trace_mod.SculptTrace, draw_ui: bool) ![]u8 {
        std.debug.assert(w <= st.max_w and h <= st.max_h and panels.len <= st.stage.max_panels);
        for (panels, 0..) |p, pi| {
            const es = stage3d.effectiveSkin(p.process, p.layers);
            const dark_stage = p.process.active or (p.layers.skin != .opaque_skin) or (p.mode != .toon);
            st.stage.writePanelUbo(pi, p.w, p.h, .{ .eye = p.eye, .at = p.at, .fov_deg = p.fov_deg, .light_dir = p.light_dir, .outline_scale = p.outline_scale }, p.mode, es.skin, es.xray, dark_stage, head_fwd, head_right, head_up);
        }

        try stage3d.beginCmd(st.dev, st.cpool, st.cmd, st.fence);
        const col_a = c.VK_IMAGE_ASPECT_COLOR_BIT;
        sync.barrier(st.cmd, st.msaa_img.img, col_a, sync.undef(sync.s_color), sync.s_color);
        sync.barrier(st.cmd, st.resolve_img.img, col_a, sync.undef(sync.s_color), sync.s_color);
        sync.barrier(st.cmd, st.depth_img.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, sync.undef(sync.s_depth), sync.s_depth);

        stage3d.beginRenderPass(st.cmd, st.msaa_img.view, st.resolve_img.view, st.depth_img.view, .{ .width = w, .height = h }, .{ clear_col[0], clear_col[1], clear_col[2], 1.0 });
        for (panels, 0..) |p, pi| {
            const vp: c.VkViewport = .{ .x = @floatFromInt(p.x), .y = @floatFromInt(p.y), .width = @floatFromInt(p.w), .height = @floatFromInt(p.h), .minDepth = 0, .maxDepth = 1 };
            const sc: c.VkRect2D = .{ .offset = .{ .x = @intCast(p.x), .y = @intCast(p.y) }, .extent = .{ .width = p.w, .height = p.h } };
            c.vkCmdSetViewport(st.cmd, 0, 1, &vp);
            c.vkCmdSetScissor(st.cmd, 0, 1, &sc);
            st.stage.recordPanel(st.cmd, pi, p.mode, p.layers, p.process, trace, p.draw_stage);
        }
        c.vkCmdEndRendering(st.cmd);

        if (draw_ui) {
            sync.barrier(st.cmd, st.resolve_img.img, col_a, sync.s_color, sync.s_blend);
            st.ui_ov.record(st.cmd, w, h, st.resolve_img.view);
            sync.barrier(st.cmd, st.resolve_img.img, col_a, sync.s_blend, sync.s_copy_src);
        } else sync.barrier(st.cmd, st.resolve_img.img, col_a, sync.s_color, sync.s_copy_src);

        c.vkCmdCopyImageToBuffer(st.cmd, st.resolve_img.img, c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, st.readback.buf, 1, &.{ .imageSubresource = .{ .aspectMask = col_a, .layerCount = 1 }, .imageExtent = .{ .width = w, .height = h, .depth = 1 } });
        try stage3d.submitCmd(st.dev, st.queue, st.cmd, st.fence, false);

        const n = @as(usize, w) * h;
        const rgb = try st.gpa.alloc(u8, n * 3);
        const src = st.readback.ptr;
        for (0..n) |i| rgb[i * 3 ..][0..3].* = .{ src[i * 4 + 2], src[i * 4 + 1], src[i * 4] };
        return rgb;
    }

    pub fn renderPanelsSheet(st: *OffscreenStage, io: std.Io, path: []const u8, w: u32, h: u32, cols: u32, rows: u32, panels: []const Panel, head_fwd: Vec3, head_right: Vec3, head_up: Vec3, bg: [3]f32, div_col: [3]u8) !void {
        const rgb = try st.renderSheet(w, h, panels, head_fwd, head_right, head_up, bg);
        defer st.gpa.free(rgb);
        drawGridLines(rgb, w, h, cols, rows, div_col);
        ensureParentDir(io, path);
        try st.saveRgbPng(io, path, rgb, w, h);
    }

    fn fillGridPanels(dst: []Panel, w: u32, h: u32, cols: u32, rows: u32, cams: []const CamSpec) void {
        const pw = w / cols;
        const ph = h / rows;
        for (cams, 0..) |cm, i| {
            const col: u32 = @intCast(i % cols);
            const row: u32 = @intCast(i / cols);
            dst[i] = camToPanel(cm, col * pw, row * ph, if (col + 1 == cols) w - pw * col else pw, if (row + 1 == rows) h - ph * row else ph);
        }
    }

    pub fn gridPanels(comptime N: usize, w: u32, h: u32, cols: u32, rows: u32, cams: [N]CamSpec) [N]Panel {
        var panels: [N]Panel = undefined;
        fillGridPanels(&panels, w, h, cols, rows, &cams);
        return panels;
    }

    pub fn renderGridSheet(st: *OffscreenStage, io: std.Io, path: []const u8, w: u32, h: u32, cols: u32, rows: u32, cams: []const CamSpec, head_fwd: Vec3, head_right: Vec3, head_up: Vec3, bg: [3]f32, div_col: [3]u8) !void {
        var panels: [16]Panel = undefined;
        fillGridPanels(&panels, w, h, cols, rows, cams);
        try st.renderPanelsSheet(io, path, w, h, cols, rows, panels[0..cams.len], head_fwd, head_right, head_up, bg, div_col);
    }

    pub fn renderVariantGrid6(st: *OffscreenStage, w: u32, h: u32, cams: [6]CamSpec, bgs: [3][3]f32, head_fwd: Vec3, head_right: Vec3, head_up: Vec3, var4: *const compiler.CompiledMesh, var5: *const compiler.CompiledMesh) ![]u8 {
        const pw = w / 3;
        const ph = h / 2;
        const out_rgb = try st.gpa.alloc(u8, @as(usize, w) * h * 3);
        errdefer st.gpa.free(out_rgb);
        @memset(out_rgb, 28);
        const p6 = gridPanels(6, w, h, 3, 2, cams);
        const rgb0 = try st.renderSheet(w, h, p6[0..4], head_fwd, head_right, head_up, bgs[0]);
        defer st.gpa.free(rgb0);
        @memcpy(out_rgb, rgb0);
        for ([2]struct { m: *const compiler.CompiledMesh, cam: CamSpec, bg: [3]f32, ox: u32 }{ .{ .m = var4, .cam = cams[4], .bg = bgs[1], .ox = pw }, .{ .m = var5, .cam = cams[5], .bg = bgs[2], .ox = pw * 2 } }) |v| {
            st.uploadMesh(v.m);
            const rgb_s = try st.renderSheet(pw, ph, &.{camToPanel(v.cam, 0, 0, pw, ph)}, head_fwd, head_right, head_up, v.bg);
            defer st.gpa.free(rgb_s);
            blitSubImage(out_rgb, w, rgb_s, pw, ph, v.ox, ph);
        }
        drawGridLines(out_rgb, w, h, 3, 2, .{ 75, 84, 98 });
        return out_rgb;
    }

    pub fn saveRgbPng(st: *OffscreenStage, io: std.Io, path: []const u8, rgb: []const u8, w: u32, h: u32) !void {
        try png.write(st.gpa, io, path, rgb, w, h);
    }
};
