//! ReleaseFast Resident Plugin Host & Multi-Agent Fast Inspector (`studio/src/app/runner_main.zig`).
//!
//! ZERO imports of ANY editable anatomy/skin part module (`bones/*`, `muscles/*`, `tissues/*`, `skin/{body,head,hair}.zig`)!
//! Therefore editing any part file NEVER recompiles `studio-runner.exe` (0.00s host compile!).
//!
//! Workflow executed per agent iteration:
//!   1. Loads upstream L1/L2 binary snapshot from `.zig-cache/studio_snap/` in ~15-35ms (auto-spawns `studio-look --dump-snap` on first cold miss).
//!   2. Dynamically loads the freshly-built micro-DLL (`part_<name>.dll`, compiled in ~1.0s) and invokes `studio_part_build`.
//!   3. All BVH builds & queries from the Debug DLL transparently execute inside THIS ReleaseFast host via `HostBvhApi`.
//!   4. Compiles layered mesh (24-thread ReleaseFast), runs Vulkan GPU Compute skin wrap (if `skin`), renders multi-view sheet,
//!      optionally stitches `--ref=<image>` side-by-side (`[REF | RENDER]`), saves fast PNG, and emits exact JSON telemetry!
const std = @import("std");
const builtin = @import("builtin");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const params_mod = @import("../core/params.zig");
const ansur = @import("../core/ansur2.zig");
const qm = @import("../core/quadmesh.zig");
const subdiv = @import("../core/subdiv.zig");
const jobs = @import("../core/jobs.zig");
const bvh_host = @import("../core/bvh_host.zig");
const pose_mod = @import("../anatomy/pose.zig");
const sys = @import("../anatomy/system.zig");
const bvh_mod = @import("../anatomy/bvh.zig");
const ba = @import("../anatomy/anchors.zig");
const skin_wrap = @import("../skin/wrap.zig");
const compiler = @import("../pipeline/compiler.zig");
const abi = @import("../pipeline/plugin_abi.zig");
const snap_cache = @import("../pipeline/snap_cache.zig");
const vk_stage = @import("../render/offscreen.zig");
const ref_stitch = @import("../render/ref_stitch.zig");
const win_vk = if (builtin.os.tag == .windows) @import("win_vk") else struct {
    pub fn load() bool {
        return true;
    }
};

const Vec3 = math.Vec3;
const Panel = vk_stage.Panel;
const PartKind = abi.PartKind;

fn nowTime(io: std.Io) std.Io.Timestamp {
    return std.Io.Clock.awake.now(io);
}

fn elapsedMs(io: std.Io, t0: std.Io.Timestamp) f32 {
    const dt = t0.durationTo(std.Io.Clock.awake.now(io)).nanoseconds;
    return @as(f32, @floatFromInt(@max(dt, 0))) / 1_000_000.0;
}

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

// =============================================================================
// Host BVH Acceleration Callbacks (called from Debug DLL -> executed in ReleaseFast Host!)
// =============================================================================
const HostBvhCtx = struct {
    gpa: std.mem.Allocator,
    bone_snapper: ?*const ba.BoneCortexSnapper = null,
    surface_snapper: ?*const ba.TissueSurfaceSnapper = null,
};

fn cbBoneSnap(ctx_raw: ?*anyopaque, p: bvh_host.AbiVec3, mask: u16, out_mm: f32, has_hint: u8, hint: bvh_host.AbiVec3) callconv(.c) bvh_host.AbiVec3 {
    const ctx: *const HostBvhCtx = @ptrCast(@alignCast(ctx_raw orelse return p));
    const bs = ctx.bone_snapper orelse return p;
    return bvh_host.AbiVec3.from(bs.snapToCortex(p.to(), mask, out_mm, if (has_hint != 0) hint.to() else null));
}

fn cbBonePush(ctx_raw: ?*anyopaque, p: bvh_host.AbiVec3, mask: u16, clr_mm: f32, has_hint: u8, hint: bvh_host.AbiVec3) callconv(.c) bvh_host.AbiVec3 {
    const ctx: *const HostBvhCtx = @ptrCast(@alignCast(ctx_raw orelse return p));
    const bs = ctx.bone_snapper orelse return p;
    return bvh_host.AbiVec3.from(bs.pushOutsideBone(p.to(), mask, clr_mm, if (has_hint != 0) hint.to() else null));
}

fn cbBoneWrapCurve(ctx_raw: ?*anyopaque, pts_ptr: [*]bvh_host.AbiVec3, len: usize, mask: u16, clr_mm: f32, has_hint: u8, hint: bvh_host.AbiVec3, iters: usize) callconv(.c) void {
    const ctx: *const HostBvhCtx = @ptrCast(@alignCast(ctx_raw orelse return));
    const bs = ctx.bone_snapper orelse return;
    var tmp: [64]Vec3 = undefined;
    if (len > tmp.len) return;
    for (0..len) |i| tmp[i] = pts_ptr[i].to();
    bs.wrapCurveOverBone(tmp[0..len], mask, clr_mm, if (has_hint != 0) hint.to() else null, iters);
    for (0..len) |i| pts_ptr[i] = bvh_host.AbiVec3.from(tmp[i]);
}

fn cbBoneGap(ctx_raw: ?*anyopaque, p: bvh_host.AbiVec3, mask: u16) callconv(.c) f32 {
    const ctx: *const HostBvhCtx = @ptrCast(@alignCast(ctx_raw orelse return 150.0));
    const bs = ctx.bone_snapper orelse return 150.0;
    return bs.measureGapMm(p.to(), mask);
}

fn cbSurfaceSnap(ctx_raw: ?*anyopaque, p: bvh_host.AbiVec3, mask: u16, lift_mm: f32, out_hint: bvh_host.AbiVec3) callconv(.c) bvh_host.AbiSurfaceSnap {
    const ctx: *const HostBvhCtx = @ptrCast(@alignCast(ctx_raw orelse return .{}));
    const ss = ctx.surface_snapper orelse return .{};
    const r = ss.snapToOuterSurface(p.to(), mask, lift_mm, out_hint.to());
    return .{
        .found = if (r.found) 1 else 0,
        .kind = r.kind,
        .surface_pos = bvh_host.AbiVec3.from(r.surface_pos),
        .lifted_pos = bvh_host.AbiVec3.from(r.lifted_pos),
        .normal = bvh_host.AbiVec3.from(r.normal),
        .shift_mm = r.shift_mm,
        .gap_mm = r.gap_mm,
    };
}

fn cbLayerBvhCreate(ctx_raw: ?*anyopaque, vp: [*]const bvh_host.AbiVertex, vn: usize, qp: [*]const bvh_host.AbiQuad, qn: usize, kind_u8: u8) callconv(.c) ?*anyopaque {
    const ctx: *const HostBvhCtx = @ptrCast(@alignCast(ctx_raw orelse return null));
    var mesh = qm.QuadMesh.init(ctx.gpa);
    defer mesh.deinit();
    mesh.verts.ensureTotalCapacity(ctx.gpa, vn) catch return null;
    for (0..vn) |i| mesh.verts.appendAssumeCapacity(vp[i].to());
    mesh.quads.ensureTotalCapacity(ctx.gpa, qn) catch return null;
    for (0..qn) |i| mesh.quads.appendAssumeCapacity(qp[i].to());
    const bvh_ptr = ctx.gpa.create(bvh_mod.PartBarrierBvh) catch return null;
    bvh_ptr.* = bvh_mod.PartBarrierBvh.buildSingle(ctx.gpa, &mesh, @enumFromInt(kind_u8)) catch {
        ctx.gpa.destroy(bvh_ptr);
        return null;
    };
    return @ptrCast(bvh_ptr);
}

fn cbLayerBvhDestroy(ctx_raw: ?*anyopaque, handle_raw: ?*anyopaque) callconv(.c) void {
    const ctx: *const HostBvhCtx = @ptrCast(@alignCast(ctx_raw orelse return));
    const bvh_ptr: *bvh_mod.PartBarrierBvh = @ptrCast(@alignCast(handle_raw orelse return));
    bvh_ptr.deinit();
    ctx.gpa.destroy(bvh_ptr);
}

fn cbLayerBvhOutermost(_: ?*anyopaque, handle_raw: ?*anyopaque, mask: u16, p: bvh_host.AbiVec3, out_dir: bvh_host.AbiVec3, t_back: f32, t_fwd: f32) callconv(.c) bvh_host.AbiSurfaceHit {
    const bvh_ptr: *const bvh_mod.PartBarrierBvh = @ptrCast(@alignCast(handle_raw orelse return .{}));
    const h = bvh_ptr.queryOutermostSurfaceHit(mask, p.to(), out_dir.to(), t_back, t_fwd);
    return .{
        .found = if (h.found) 1 else 0,
        .signed_t = h.signed_t,
        .normal = bvh_host.AbiVec3.from(h.normal),
    };
}

fn cbLayerBvhPartsSoft(_: ?*anyopaque, handle_raw: ?*anyopaque, mask: u16, p: bvh_host.AbiVec3, n_skin: bvh_host.AbiVec3, max_r: f32) callconv(.c) bvh_host.AbiTriHit {
    const bvh_ptr: *const bvh_mod.PartBarrierBvh = @ptrCast(@alignCast(handle_raw orelse return .{}));
    const h = bvh_ptr.queryParts(mask, p.to(), n_skin.to(), max_r).soft;
    return .{
        .found = if (h.found) 1 else 0,
        .kind = @intFromEnum(h.kind),
        .signed_dist = h.signed_dist,
        .abs_dist2 = h.abs_dist2,
        .closest = bvh_host.AbiVec3.from(h.closest),
        .normal = bvh_host.AbiVec3.from(h.normal),
    };
}

fn cbLayerBvhNearest(_: ?*anyopaque, handle_raw: ?*anyopaque, mask: u16, p: bvh_host.AbiVec3, has_hint: u8, hint: bvh_host.AbiVec3, max_r: f32) callconv(.c) bvh_host.AbiTriHit {
    const bvh_ptr: *const bvh_mod.PartBarrierBvh = @ptrCast(@alignCast(handle_raw orelse return .{}));
    const h = bvh_ptr.querySurfaceNearest(mask, p.to(), if (has_hint != 0) hint.to() else null, max_r);
    return .{
        .found = if (h.found) 1 else 0,
        .kind = @intFromEnum(h.kind),
        .signed_dist = h.signed_dist,
        .abs_dist2 = h.abs_dist2,
        .closest = bvh_host.AbiVec3.from(h.closest),
        .normal = bvh_host.AbiVec3.from(h.normal),
    };
}

const HOST_BVH_API: bvh_host.HostBvhApi = .{
    .bone_snap_to_cortex = &cbBoneSnap,
    .bone_push_outside = &cbBonePush,
    .bone_wrap_curve = &cbBoneWrapCurve,
    .bone_measure_gap_mm = &cbBoneGap,
    .surface_snap_outer = &cbSurfaceSnap,
    .layer_bvh_create = &cbLayerBvhCreate,
    .layer_bvh_destroy = &cbLayerBvhDestroy,
    .layer_bvh_query_outermost = &cbLayerBvhOutermost,
    .layer_bvh_query_parts_soft = &cbLayerBvhPartsSoft,
    .layer_bvh_query_nearest = &cbLayerBvhNearest,
};

// =============================================================================
// Host Emit Receiver (Host owns 100% of returned buffers -> ZERO cross-DLL frees!)
// =============================================================================
const EmitCtx = struct {
    gpa: std.mem.Allocator,
    mesh: qm.QuadMesh,
    scene: sys.AnatomyScene,

    fn init(gpa: std.mem.Allocator) EmitCtx {
        return .{ .gpa = gpa, .mesh = qm.QuadMesh.init(gpa), .scene = sys.AnatomyScene.init(gpa) };
    }

    fn deinit(self: *EmitCtx) void {
        self.mesh.deinit();
        self.scene.deinit();
    }
};

fn cbEmitMesh(ctx_raw: ?*anyopaque, vp: [*]const abi.AbiVertex, vn: usize, qp: [*]const abi.AbiQuad, qn: usize) callconv(.c) i32 {
    const ctx: *EmitCtx = @ptrCast(@alignCast(ctx_raw orelse return -1));
    ctx.mesh.verts.ensureUnusedCapacity(ctx.gpa, vn) catch return -1;
    for (0..vn) |i| ctx.mesh.verts.appendAssumeCapacity(vp[i].to());
    ctx.mesh.quads.ensureUnusedCapacity(ctx.gpa, qn) catch return -1;
    for (0..qn) |i| ctx.mesh.quads.appendAssumeCapacity(qp[i].to());
    return 0;
}

fn cbEmitStrands(ctx_raw: ?*anyopaque, sp: [*]const abi.AbiStrand, sn: usize) callconv(.c) i32 {
    const ctx: *EmitCtx = @ptrCast(@alignCast(ctx_raw orelse return -1));
    ctx.scene.strands.ensureUnusedCapacity(ctx.gpa, sn) catch return -1;
    for (0..sn) |i| ctx.scene.strands.appendAssumeCapacity(sp[i].to());
    return 0;
}

const HOST_EMIT_API: abi.HostEmitApi = .{
    .emit_mesh = &cbEmitMesh,
    .emit_strands = &cbEmitStrands,
};

// =============================================================================
// Auto-Snapshot Loader (spawns `studio-look --dump-snap` ONCE on cache miss!)
// =============================================================================
fn ensureSnapExists(
    gpa: std.mem.Allocator,
    io: std.Io,
    snap_path: []const u8,
    kind_str: []const u8,
    p: params_mod.AnatomyParams,
    pose_kind: pose_mod.PoseKind,
    force_rebuild: bool,
) !bool {
    if (!force_rebuild) {
        if (std.Io.Dir.cwd().statFile(io, snap_path, .{})) |_| {
            return true; // Cache HIT!
        } else |_| {}
    }

    // Locate studio-look executable installed alongside studio-runner
    const look_exe = if (builtin.os.tag == .windows) "zig-out/bin/studio-look.exe" else "zig-out/bin/studio-look";
    var arg_dump: [64]u8 = undefined;
    var arg_out: [320]u8 = undefined;
    var arg_preset: [64]u8 = undefined;
    var arg_mass: [48]u8 = undefined;
    var arg_fat: [48]u8 = undefined;
    var arg_sex: [48]u8 = undefined;
    var arg_anime: [48]u8 = undefined;
    var arg_height: [48]u8 = undefined;
    var arg_head: [48]u8 = undefined;
    var arg_lax: [48]u8 = undefined;

    const argv = [_][]const u8{
        look_exe,
        try std.fmt.bufPrint(&arg_dump, "--dump-snap={s}", .{kind_str}),
        try std.fmt.bufPrint(&arg_out, "--snap-out={s}", .{snap_path}),
        try std.fmt.bufPrint(&arg_preset, "--preset={s}", .{@tagName(p.preset)}),
        if (pose_kind == .a_pose) "apose" else "contrapposto",
        try std.fmt.bufPrint(&arg_mass, "--mass={d:.4}", .{p.muscle.mass}),
        try std.fmt.bufPrint(&arg_fat, "--fat={d:.4}", .{p.fat.body_fat_pct}),
        try std.fmt.bufPrint(&arg_sex, "--sex={d:.4}", .{p.global.sex}),
        try std.fmt.bufPrint(&arg_anime, "--anime={d:.4}", .{p.global.stylize_anime}),
        try std.fmt.bufPrint(&arg_height, "--height={d:.4}", .{p.global.height_scale}),
        try std.fmt.bufPrint(&arg_head, "--head={d:.4}", .{p.global.head_scale}),
        try std.fmt.bufPrint(&arg_lax, "--laxity={d:.4}", .{p.skin.laxity}),
    };

    var child = try std.process.spawn(io, .{ .argv = &argv });
    const term = try child.wait(io);
    switch (term) {
        .exited => |code| if (code != 0) return error.SnapshotGeneratorFailed,
        else => return error.SnapshotGeneratorFailed,
    }
    _ = gpa;
    return false;
}

fn invokePlugin(
    build_fn: abi.BuildPartFn,
    kind: PartKind,
    p: params_mod.AnatomyParams,
    pose_kind: pose_mod.PoseKind,
    pose_opt: ?pose_mod.PoseResult,
    anchors_opt: ?*const ba.OsteoAnchors,
    bvh_ctx: ?*HostBvhCtx,
    emit_ctx: *EmitCtx,
) !abi.AbiPartResult {
    var anc_buf: [snap_cache.ANCHOR_FLOATS]f32 = undefined;
    var req: abi.AbiPartRequest = .{
        .part_kind = @intFromEnum(kind),
        .params = abi.AbiParams.from(p, @intFromEnum(pose_kind)),
        .bvh_api = if (bvh_ctx != null) &HOST_BVH_API else null,
        .bvh_ctx = if (bvh_ctx) |c| @ptrCast(c) else null,
        .emit_api = &HOST_EMIT_API,
        .emit_ctx = @ptrCast(emit_ctx),
    };
    if (anchors_opt) |anc| {
        var cur: usize = 0;
        abi.packVec3Struct(ba.OsteoAnchors, anc, &anc_buf, &cur);
        req.anchors_ptr = &anc_buf;
        req.anchors_len = anc_buf.len;
    }
    if (pose_opt) |pr| {
        req.has_pose_mats = 1;
        req.pose_y_shift = pr.y_shift;
        for (0..spec.bone_count) |bi| req.pose_mats[bi] = pr.skin_mats[bi].m;
    }
    var res: abi.AbiPartResult = .{};
    const rc = build_fn(&req, &res);
    if (rc != 0) return error.PluginBuildFailed;
    return res;
}

/// 16 fine-grained anatomical inspection lenses (`--focus=<region>`) usable across ANY layer (bones/muscles/fat/veins/skin/hair)!
const FocusRegion = enum(u8) {
    head,
    neck_shoulder,
    arm,
    elbow,
    wrist,
    hand,
    back,
    chest,
    abs,
    waist,
    pelvis,
    thigh,
    knee,
    calf,
    ankle,
    foot,

    fn parse(s: []const u8) ?FocusRegion {
        inline for (std.enums.values(FocusRegion)) |v| {
            if (std.mem.eql(u8, s, @tagName(v))) return v;
        }
        if (std.mem.eql(u8, s, "neck") or std.mem.eql(u8, s, "shoulder")) return .neck_shoulder;
        if (std.mem.eql(u8, s, "face")) return .head;
        return null;
    }
};

fn posedJoint(sp: spec.CharSpec, pr: pose_mod.PoseResult, b: spec.Bone) Vec3 {
    const js = sp.joints();
    const h = pr.skin_mats[@intFromEnum(b)].apply(js[@intFromEnum(b)]);
    return Vec3.init(h[0], h[1] + pr.y_shift, h[2]);
}

/// Generates a tailored 6-panel close-up camera rig for any of the 16 fine anatomical focus regions!
fn buildFocusCams(
    focus: FocusRegion,
    sp: spec.CharSpec,
    pr: pose_mod.PoseResult,
    layers: vk_stage.LayerFlags,
    outline: f32,
    is_skin: bool,
) [6]CamSpec {
    const k = sp.height / 1.629;
    const sh_l = posedJoint(sp, pr, .upper_arm_l);
    const el_l = posedJoint(sp, pr, .forearm_l);
    const wr_l = posedJoint(sp, pr, .hand_l);
    const hip_l = posedJoint(sp, pr, .thigh_l);
    const kn_l = posedJoint(sp, pr, .shin_l);
    const an_l = posedJoint(sp, pr, .foot_l);
    const hc = pr.head_center;
    const hand_c = wr_l.add(wr_l.sub(el_l).norm().mul(0.068 * k));
    const foot_c = an_l.add(Vec3.init(0, -0.025 * k, 0.065 * k));

    const mk = struct {
        fn c(at: Vec3, yaw: f32, pitch: f32, dist: f32, fov: f32, m: vk_stage.ViewMode, lay: vk_stage.LayerFlags, ol: f32) CamSpec {
            return .{ .at = at, .yaw = yaw, .pitch = pitch, .dist = dist, .fov = fov, .mode = m, .layers = lay, .outline = if (m == .toon) ol else 0.0 };
        }
    }.c;

    const skin_only: vk_stage.LayerFlags = if (is_skin) .{ .skin = .opaque_skin } else layers;
    return switch (focus) {
        .head => .{
            mk(hc.add(Vec3.init(0, -0.010 * k, 0)), 0, 2, 0.66 * k, 25, .toon, layers, outline),
            mk(hc.add(Vec3.init(0, -0.010 * k, 0)), 34, 4, 0.66 * k, 25, .toon, layers, outline),
            mk(hc.add(Vec3.init(0, -0.010 * k, 0)), 90, 0, 0.68 * k, 25, .toon, layers, outline),
            mk(hc.add(Vec3.init(0, -0.010 * k, 0)), 26, 3, 0.66 * k, 25, .clay, skin_only, 0),
            mk(hc.add(Vec3.init(0, -0.010 * k, 0)), 34, 4, 0.66 * k, 25, .wire_clay, skin_only, 0),
            mk(hc.add(Vec3.init(0, -0.010 * k, 0)), 34, 4, 0.66 * k, 25, if (is_skin) .zebra else .toon, skin_only, outline),
        },
        .neck_shoulder => .{
            mk(Vec3.init(0, sp.y_clavicle + 0.05 * k, 0.01), 0, 4, 0.88 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_clavicle + 0.05 * k, 0.01), 38, 8, 0.88 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_clavicle + 0.05 * k, 0.0), 90, 4, 0.88 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_clavicle + 0.04 * k, -0.02), 180, 6, 0.90 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_clavicle + 0.05 * k, 0.01), 32, 22, 0.88 * k, 26, .clay, skin_only, 0),
            mk(Vec3.init(0, sp.y_clavicle + 0.05 * k, 0.01), 146, 10, 0.90 * k, 26, .wire_clay, skin_only, 0),
        },
        .arm => .{
            mk(sh_l.mul(0.45).add(wr_l.mul(0.55)), 18, 4, 1.48 * k, 27, .toon, layers, outline),
            mk(sh_l.mul(0.45).add(wr_l.mul(0.55)), 90, 4, 1.45 * k, 27, .toon, layers, outline),
            mk(sh_l.mul(0.45).add(wr_l.mul(0.55)), 162, 6, 1.45 * k, 27, .toon, layers, outline),
            mk(el_l.mul(0.50).add(wr_l.mul(0.50)), 34, 6, 0.84 * k, 26, .toon, layers, outline),
            mk(sh_l.mul(0.45).add(wr_l.mul(0.55)), 56, 4, 1.45 * k, 27, .clay, skin_only, 0),
            mk(sh_l.mul(0.45).add(wr_l.mul(0.55)), 56, 4, 1.45 * k, 27, .wire_clay, skin_only, 0),
        },
        .elbow => .{
            mk(el_l, 14, 4, 0.56 * k, 26, .toon, layers, outline),
            mk(el_l, 88, 4, 0.56 * k, 26, .toon, layers, outline),
            mk(el_l, 168, 6, 0.56 * k, 26, .toon, layers, outline),
            mk(el_l, -54, 4, 0.56 * k, 26, .toon, layers, outline),
            mk(el_l, 140, 8, 0.56 * k, 26, .clay, skin_only, 0),
            mk(el_l, 42, 6, 0.56 * k, 26, .wire_clay, skin_only, 0),
        },
        .wrist => .{
            mk(wr_l, 22, 10, 0.42 * k, 25, .toon, layers, outline),
            mk(wr_l, 110, 8, 0.42 * k, 25, .toon, layers, outline),
            mk(wr_l, -65, 8, 0.42 * k, 25, .toon, layers, outline),
            mk(wr_l, 175, 10, 0.42 * k, 25, .toon, layers, outline),
            mk(wr_l, 52, 12, 0.42 * k, 25, .clay, skin_only, 0),
            mk(wr_l, 52, 12, 0.42 * k, 25, .wire_clay, skin_only, 0),
        },
        .hand => .{
            mk(hand_c, 22, 14, 0.46 * k, 25, .toon, layers, outline),
            mk(hand_c, 118, 12, 0.46 * k, 25, .toon, layers, outline),
            mk(hand_c, -62, 10, 0.46 * k, 25, .toon, layers, outline),
            mk(hand_c, 168, 14, 0.46 * k, 25, .toon, layers, outline),
            mk(hand_c, 45, 16, 0.46 * k, 25, .clay, skin_only, 0),
            mk(hand_c, 45, 16, 0.46 * k, 25, .wire_clay, skin_only, 0),
        },
        .back => .{
            mk(Vec3.init(0, sp.y_bust - 0.04 * k, -0.02), 180, 4, 1.38 * k, 27, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_bust - 0.04 * k, -0.02), 146, 6, 1.38 * k, 27, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_bust - 0.04 * k, -0.02), -146, 6, 1.38 * k, 27, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_bust + 0.04 * k, -0.03), 156, 12, 0.96 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_bust - 0.04 * k, -0.02), 152, 5, 1.38 * k, 27, .clay, skin_only, 0),
            mk(Vec3.init(0, sp.y_bust - 0.04 * k, -0.02), 152, 5, 1.38 * k, 27, .wire_clay, skin_only, 0),
        },
        .chest => .{
            mk(Vec3.init(0, sp.y_bust + 0.02 * k, 0.02), 0, 4, 1.08 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_bust + 0.02 * k, 0.02), 36, 6, 1.08 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_bust + 0.02 * k, 0.02), 82, 4, 1.08 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_bust + 0.02 * k, 0.02), -36, 6, 1.08 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_bust + 0.02 * k, 0.02), 28, 8, 1.08 * k, 26, .clay, skin_only, 0),
            mk(Vec3.init(0, sp.y_bust + 0.02 * k, 0.02), 28, 8, 1.08 * k, 26, .wire_clay, skin_only, 0),
        },
        .abs => .{
            mk(Vec3.init(0, sp.y_waist + 0.02 * k, 0.02), 0, 3, 1.06 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_waist + 0.02 * k, 0.02), 34, 4, 1.06 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_waist + 0.02 * k, 0.02), 78, 3, 1.06 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_waist + 0.02 * k, 0.02), -34, 4, 1.06 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_waist + 0.02 * k, 0.02), 26, 4, 1.06 * k, 26, .clay, skin_only, 0),
            mk(Vec3.init(0, sp.y_waist + 0.02 * k, 0.02), 26, 4, 1.06 * k, 26, .wire_clay, skin_only, 0),
        },
        .waist => .{
            mk(Vec3.init(0, sp.y_waist, 0.0), 0, 4, 1.12 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_waist, 0.0), 90, 4, 1.12 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_waist, 0.0), 180, 4, 1.12 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_waist, 0.0), 135, 6, 1.12 * k, 26, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_waist, 0.0), 42, 6, 1.12 * k, 26, .clay, skin_only, 0),
            mk(Vec3.init(0, sp.y_waist, 0.0), 42, 6, 1.12 * k, 26, .wire_clay, skin_only, 0),
        },
        .pelvis => .{
            // Buttock check: back / profile / 3-4 back, toon on top, clay underneath (same cameras).
            mk(Vec3.init(0, sp.y_hip_joint - 0.02 * k, 0.0), 0, 4, 1.10 * k, 27, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_hip_joint - 0.02 * k, 0.0), 90, 2, 1.10 * k, 27, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_hip_joint - 0.02 * k, 0.0), 144, 8, 1.10 * k, 27, .toon, layers, outline),
            mk(Vec3.init(0, sp.y_hip_joint - 0.02 * k, 0.0), 0, 4, 1.10 * k, 27, .clay, skin_only, 0),
            mk(Vec3.init(0, sp.y_hip_joint - 0.02 * k, 0.0), 90, 2, 1.10 * k, 27, .clay, skin_only, 0),
            mk(Vec3.init(0, sp.y_hip_joint - 0.02 * k, 0.0), 144, 8, 1.10 * k, 27, .clay, skin_only, 0),
        },
        .thigh => .{
            mk(hip_l.mul(0.52).add(kn_l.mul(0.48)), 0, 3, 1.28 * k, 27, .toon, layers, outline),
            mk(hip_l.mul(0.52).add(kn_l.mul(0.48)), 84, 3, 1.28 * k, 27, .toon, layers, outline),
            mk(hip_l.mul(0.52).add(kn_l.mul(0.48)), -60, 3, 1.28 * k, 27, .toon, layers, outline),
            mk(hip_l.mul(0.52).add(kn_l.mul(0.48)), 180, 3, 1.28 * k, 27, .toon, layers, outline),
            mk(hip_l.mul(0.52).add(kn_l.mul(0.48)), 38, 4, 1.28 * k, 27, .clay, skin_only, 0),
            mk(hip_l.mul(0.52).add(kn_l.mul(0.48)), 38, 4, 1.28 * k, 27, .wire_clay, skin_only, 0),
        },
        .knee => .{
            mk(kn_l, 0, 4, 0.68 * k, 26, .toon, layers, outline),
            mk(kn_l, 86, 4, 0.68 * k, 26, .toon, layers, outline),
            mk(kn_l, -68, 4, 0.68 * k, 26, .toon, layers, outline),
            mk(kn_l, 180, 4, 0.68 * k, 26, .toon, layers, outline),
            mk(kn_l, 38, 6, 0.68 * k, 26, .clay, skin_only, 0),
            mk(kn_l, 38, 6, 0.68 * k, 26, .wire_clay, skin_only, 0),
        },
        .calf => .{
            mk(kn_l.mul(0.52).add(an_l.mul(0.48)), 0, 3, 1.18 * k, 27, .toon, layers, outline),
            mk(kn_l.mul(0.52).add(an_l.mul(0.48)), 88, 3, 1.18 * k, 27, .toon, layers, outline),
            mk(kn_l.mul(0.52).add(an_l.mul(0.48)), 180, 3, 1.18 * k, 27, .toon, layers, outline),
            mk(kn_l.mul(0.52).add(an_l.mul(0.48)), -62, 3, 1.18 * k, 27, .toon, layers, outline),
            mk(kn_l.mul(0.52).add(an_l.mul(0.48)), 148, 4, 1.18 * k, 27, .clay, skin_only, 0),
            mk(kn_l.mul(0.52).add(an_l.mul(0.48)), 148, 4, 1.18 * k, 27, .wire_clay, skin_only, 0),
        },
        .ankle => .{
            mk(an_l.add(Vec3.init(0, 0.02 * k, 0.01)), 86, 8, 0.50 * k, 26, .toon, layers, outline),
            mk(an_l.add(Vec3.init(0, 0.02 * k, 0.01)), -82, 8, 0.50 * k, 26, .toon, layers, outline),
            mk(an_l.add(Vec3.init(0, 0.03 * k, -0.01)), 180, 6, 0.52 * k, 26, .toon, layers, outline),
            mk(an_l.add(Vec3.init(0, 0.02 * k, 0.03)), 18, 12, 0.50 * k, 26, .toon, layers, outline),
            mk(an_l.add(Vec3.init(0, 0.02 * k, 0.01)), 135, 10, 0.50 * k, 26, .clay, skin_only, 0),
            mk(an_l.add(Vec3.init(0, 0.02 * k, 0.01)), 52, 12, 0.50 * k, 26, .wire_clay, skin_only, 0),
        },
        .foot => .{
            mk(foot_c, 90, 8, 0.65 * k, 26, .toon, layers, outline),
            mk(foot_c, -86, 8, 0.65 * k, 26, .toon, layers, outline),
            mk(foot_c, 22, 34, 0.64 * k, 26, .toon, layers, outline),
            mk(foot_c, 18, -64, 0.64 * k, 26, .toon, layers, outline),
            mk(foot_c, 52, 18, 0.64 * k, 26, .clay, skin_only, 0),
            mk(foot_c, 52, 18, 0.64 * k, 26, .wire_clay, skin_only, 0),
        },
    };
}

const CamSpec = struct {
    at: Vec3,
    yaw: f32,
    pitch: f32,
    dist: f32,
    fov: f32,
    mode: vk_stage.ViewMode = .toon,
    layers: vk_stage.LayerFlags = .{ .bone = true, .muscle = true, .skin = .none },
    outline: f32 = 0.30,
};

fn buildPanel(cm: CamSpec, px: u32, py: u32, w: u32, h: u32) Panel {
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
        .mode = cm.mode,
        .layers = cm.layers,
        .outline_scale = cm.outline,
        .draw_stage = false,
    };
}

fn saveFinalImage(
    gpa: std.mem.Allocator,
    io: std.Io,
    stage: *vk_stage.OffscreenStage,
    out_path: []const u8,
    rgb: []const u8,
    w: u32,
    h: u32,
    ref_path: ?[]const u8,
    fast_img: bool,
) !bool {
    if (std.mem.lastIndexOfAny(u8, out_path, "/\\")) |slash| {
        std.Io.Dir.cwd().createDirPath(io, out_path[0..slash]) catch {};
    }
    var stitched = false;
    if (ref_path) |rp| {
        if (ref_stitch.loadImageRgb(gpa, rp)) |ref_img_val| {
            var ref_img = ref_img_val;
            defer ref_img.deinit();
            var combined = try ref_stitch.stitchSideBySide(gpa, &ref_img, rgb, w, h);
            defer combined.deinit();
            if (fast_img) {
                try ref_stitch.writeFastPng(gpa, io, out_path, combined.rgb, combined.w, combined.h);
            } else {
                try stage.saveRgbPng(io, out_path, combined.rgb, combined.w, combined.h);
            }
            stitched = true;
            return stitched;
        }
    }
    if (fast_img) {
        try ref_stitch.writeFastPng(gpa, io, out_path, rgb, w, h);
    } else {
        try stage.saveRgbPng(io, out_path, rgb, w, h);
    }
    return stitched;
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    const t_all = nowTime(io);
    jobs.initGlobal(io);
    defer jobs.deinitGlobal();
    _ = win_vk.load();

    var dll_path: ?[]const u8 = null;
    var part_str: ?[]const u8 = null;
    var focus_region: ?FocusRegion = null;
    var preset_id: ?params_mod.PresetId = null;
    var pose_kind: ?pose_mod.PoseKind = null;
    var out_override: ?[]const u8 = null;
    var ref_path: ?[]const u8 = null;
    var snap_dir: []const u8 = ".zig-cache/studio_snap";
    var quick: bool = false;
    var fast_img: bool = false;
    var rebuild_snap: bool = false;
    var lod: u32 = 1; // Fast LOD1 default for skin iteration (66ms GPU!); pass `--lod=2` for final check!

    var mass_ov: ?f32 = null;
    var fat_ov: ?f32 = null;
    var sex_ov: ?f32 = null;
    var anime_ov: ?f32 = null;
    var height_ov: ?f32 = null;
    var head_ov: ?f32 = null;
    var lax_ov: ?f32 = null;

    var args = try init.minimal.args.iterateAllocator(gpa);
    defer args.deinit();
    _ = args.next();
    while (args.next()) |a| {
        if (std.mem.startsWith(u8, a, "--dll=")) {
            dll_path = a["--dll=".len..];
        } else if (std.mem.startsWith(u8, a, "--part=")) {
            part_str = a["--part=".len..];
        } else if (std.mem.startsWith(u8, a, "--focus=")) {
            focus_region = FocusRegion.parse(a["--focus=".len..]);
        } else if (std.mem.startsWith(u8, a, "--preset=")) {
            preset_id = params_mod.PresetId.parseCli(a["--preset=".len..]);
        } else if (std.mem.startsWith(u8, a, "--out=")) {
            out_override = a["--out=".len..];
        } else if (std.mem.startsWith(u8, a, "--ref=")) {
            ref_path = a["--ref=".len..];
        } else if (std.mem.startsWith(u8, a, "--snap-dir=")) {
            snap_dir = a["--snap-dir=".len..];
        } else if (std.mem.eql(u8, a, "--quick")) {
            quick = true;
        } else if (std.mem.eql(u8, a, "--fast-img")) {
            fast_img = true;
        } else if (std.mem.eql(u8, a, "--rebuild-snap")) {
            rebuild_snap = true;
        } else if (std.mem.startsWith(u8, a, "--lod=")) {
            lod = std.fmt.parseInt(u32, a["--lod=".len..], 10) catch 1;
        } else if (std.mem.startsWith(u8, a, "--mass=")) {
            mass_ov = std.fmt.parseFloat(f32, a["--mass=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--fat=")) {
            fat_ov = std.fmt.parseFloat(f32, a["--fat=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--sex=")) {
            sex_ov = std.fmt.parseFloat(f32, a["--sex=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--anime=")) {
            anime_ov = std.fmt.parseFloat(f32, a["--anime=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--height=")) {
            height_ov = std.fmt.parseFloat(f32, a["--height=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--head=")) {
            head_ov = std.fmt.parseFloat(f32, a["--head=".len..]) catch null;
        } else if (std.mem.startsWith(u8, a, "--laxity=")) {
            lax_ov = std.fmt.parseFloat(f32, a["--laxity=".len..]) catch null;
        } else if (std.mem.eql(u8, a, "apose")) {
            pose_kind = .a_pose;
        } else if (std.mem.eql(u8, a, "contrapposto")) {
            pose_kind = .contrapposto;
        } else if (params_mod.PresetId.parseCli(a)) |pid| {
            preset_id = pid;
        }
    }

    const kind = PartKind.parse(part_str orelse return error.MissingPartArg) orelse return error.InvalidPartArg;
    const dpath = dll_path orelse return error.MissingDllArg;

    // Smart default preset & pose per part
    const default_preset: params_mod.PresetId = if (kind.isBone())
        .real_female
    else if (kind.isMuscle() or kind == .veins)
        .real_male
    else if (kind == .fat)
        .real_female
    else
        .anime_teen;
    const default_pose: pose_mod.PoseKind = if (kind.isBone() or kind.isMuscle() or kind == .fat or kind == .veins) .a_pose else .contrapposto;

    var p = params_mod.AnatomyParams.fromPreset(preset_id orelse default_preset);
    const pk = pose_kind orelse default_pose;
    if (mass_ov) |v| p.muscle.mass = std.math.clamp(v, 0.45, 1.80);
    if (fat_ov) |v| p.fat.body_fat_pct = std.math.clamp(v, 0.06, 0.45);
    if (sex_ov) |v| p.global.sex = std.math.clamp(v, 0.0, 1.0);
    if (anime_ov) |v| p.global.stylize_anime = std.math.clamp(v, 0.0, 1.0);
    if (height_ov) |v| p.global.height_scale = std.math.clamp(v, 0.62, 1.25);
    if (head_ov) |v| p.global.head_scale = std.math.clamp(v, 0.80, 1.45);
    if (lax_ov) |v| p.skin.laxity = std.math.clamp(v, 0.0, 1.0);

    const sp = ansur.deriveFromParams(p);
    var out_buf: [256]u8 = undefined;
    const out_path = out_override orelse try std.fmt.bufPrint(&out_buf, "zig-out/studio/part_{s}.png", .{@tagName(kind)});

    // Load micro-DLL plugin
    var dyn = try ref_stitch.SharedLib.open(gpa, dpath);
    defer dyn.close();
    const build_fn = dyn.lookup(abi.BuildPartFn, "studio_part_build") orelse return error.MissingPluginSymbol;

    const W: u32 = if (fast_img) 960 else 1800;
    const H: u32 = if (fast_img) 640 else 1200;
    const pw: u32 = W / 3;
    const ph: u32 = H / 2;

    var snap_ms: f32 = 0;
    var snap_hit: bool = true;
    var plugin_ms: f32 = 0;
    var wrap_ms: f32 = 0;
    var compile_ms: f32 = 0;
    var render_ms: f32 = 0;
    var max_pen_mm: f32 = 0;
    var exposed_bone: usize = 0;
    var exposed_muscle: usize = 0;
    var worst_poke_y: f32 = 0;
    var part_res: abi.AbiPartResult = .{};

    // =========================================================================
    // PATH 1: L1 BONES (Zero upstream snapshot needed!)
    // =========================================================================
    if (kind.isBone()) {
        const t_p = nowTime(io);
        var dummy = qm.QuadMesh.init(gpa);
        defer dummy.deinit();
        const pr = pose_mod.applyPose(&dummy, sp, pk);
        var em = EmitCtx.init(gpa);
        defer em.deinit();
        part_res = try invokePlugin(build_fn, kind, p, pk, pr, null, null, &em);
        plugin_ms = elapsedMs(io, t_p);

        const t_c = nowTime(io);
        var empty = qm.QuadMesh.init(gpa);
        defer empty.deinit();
        var comp = try compiler.compileLayered(gpa, &em.mesh, &empty, &empty, &empty, &empty, sp, pr, false);
        defer comp.deinit();
        compile_ms = elapsedMs(io, t_c);

        const t_r = nowTime(io);
        var stage = try vk_stage.OffscreenStage.init(gpa, &comp, W, H);
        defer stage.deinit();

        const js = sp.joints();
        const sh_l = js[@intFromEnum(spec.Bone.upper_arm_l)];
        const el_l = js[@intFromEnum(spec.Bone.forearm_l)];
        const wr_l = js[@intFromEnum(spec.Bone.hand_l)];
        const kn_l = js[@intFromEnum(spec.Bone.shin_l)];
        const an_l = js[@intFromEnum(spec.Bone.foot_l)];
        const b_lay: vk_stage.LayerFlags = .{ .bone = true, .skin = .none };

        const cams: [6]CamSpec = if (focus_region) |fr|
            buildFocusCams(fr, sp, pr, b_lay, 0.30, false)
        else switch (kind) {
            .bone_skull => .{
                .{ .at = Vec3.init(0, sp.headCenterY() - 0.005, 0.008), .yaw = 0, .pitch = 2, .dist = 0.56, .fov = 26, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.headCenterY() - 0.005, 0.008), .yaw = 36, .pitch = 6, .dist = 0.56, .fov = 26, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.headCenterY() - 0.005, 0.008), .yaw = 90, .pitch = 0, .dist = 0.58, .fov = 26, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.headCenterY() - 0.005, 0.008), .yaw = 180, .pitch = 4, .dist = 0.58, .fov = 26, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.headCenterY() - 0.015, 0.020), .yaw = -32, .pitch = -22, .dist = 0.56, .fov = 26, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.yNose() - 0.008, 0.045), .yaw = 20, .pitch = 24, .dist = 0.48, .fov = 25, .layers = b_lay },
            },
            .bone_thorax => .{
                .{ .at = Vec3.init(0, sp.y_bust - 0.04, 0), .yaw = 0, .pitch = 4, .dist = 1.38, .fov = 28, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_bust - 0.04, 0), .yaw = 38, .pitch = 6, .dist = 1.38, .fov = 28, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_bust - 0.06, -0.02), .yaw = 90, .pitch = 0, .dist = 1.48, .fov = 28, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_bust - 0.06, -0.02), .yaw = 180, .pitch = 4, .dist = 1.42, .fov = 28, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_bust + 0.04, 0.06), .yaw = 26, .pitch = 16, .dist = 0.92, .fov = 26, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_waist - 0.04, -0.04), .yaw = 148, .pitch = 10, .dist = 0.88, .fov = 26, .layers = b_lay },
            },
            .bone_pelvis => .{
                .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 0, .pitch = 8, .dist = 0.82, .fov = 27, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 42, .pitch = 12, .dist = 0.82, .fov = 27, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 90, .pitch = 4, .dist = 0.80, .fov = 27, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 180, .pitch = 8, .dist = 0.82, .fov = 27, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 142, .pitch = 16, .dist = 0.82, .fov = 27, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_hip_joint + 0.02, 0), .yaw = 0, .pitch = 68, .dist = 0.78, .fov = 28, .layers = b_lay },
            },
            .bone_arm => .{
                .{ .at = Vec3.init(sh_l.x * 0.75, (sh_l.y + wr_l.y) * 0.5 + 0.04, 0), .yaw = 0, .pitch = 4, .dist = 1.65, .fov = 28, .layers = b_lay },
                .{ .at = Vec3.init(sh_l.x * 0.65, sh_l.y - 0.04, -0.02), .yaw = 152, .pitch = 8, .dist = 0.92, .fov = 27, .layers = b_lay },
                .{ .at = Vec3.init(sh_l.x * 0.85, sh_l.y - 0.02, 0.01), .yaw = 38, .pitch = 18, .dist = 0.88, .fov = 27, .layers = b_lay },
                .{ .at = el_l, .yaw = 42, .pitch = 6, .dist = 0.65, .fov = 26, .layers = b_lay },
                .{ .at = wr_l.add(Vec3.init(0.03, -0.05, 0.01)), .yaw = 18, .pitch = 12, .dist = 0.44, .fov = 26, .layers = b_lay },
                .{ .at = wr_l.add(Vec3.init(0.03, -0.05, 0.01)), .yaw = 120, .pitch = 10, .dist = 0.44, .fov = 26, .layers = b_lay },
            },
            .skeleton => blk_sk: {
                const k_s = sp.height / 1.629;
                const mid_s = Vec3.init(0, sp.height * 0.50, 0);
                break :blk_sk .{
                    .{ .at = mid_s, .yaw = 0, .pitch = 2, .dist = 3.58 * k_s, .fov = 26, .layers = b_lay },
                    .{ .at = mid_s, .yaw = 90, .pitch = 1, .dist = 3.58 * k_s, .fov = 26, .layers = b_lay },
                    .{ .at = mid_s, .yaw = 180, .pitch = 2, .dist = 3.58 * k_s, .fov = 26, .layers = b_lay },
                    .{ .at = Vec3.init(0, sp.y_clavicle + 0.04 * k_s, 0.0), .yaw = 26, .pitch = 6, .dist = 1.15 * k_s, .fov = 26, .layers = b_lay },
                    .{ .at = Vec3.init(0, sp.y_clavicle + 0.01 * k_s, -0.01 * k_s), .yaw = 18, .pitch = 56, .dist = 0.96 * k_s, .fov = 26, .layers = b_lay },
                    .{ .at = Vec3.init(0, sp.y_hip_joint + 0.055 * k_s, -0.02 * k_s), .yaw = 146, .pitch = 14, .dist = 0.88 * k_s, .fov = 26, .layers = b_lay },
                };
            },
            else => .{
                .{ .at = Vec3.init(0, sp.y_knee + 0.04, 0), .yaw = 0, .pitch = 2, .dist = 2.10, .fov = 28, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_knee + 0.04, 0), .yaw = 42, .pitch = 4, .dist = 2.10, .fov = 28, .layers = b_lay },
                .{ .at = Vec3.init(0, sp.y_knee + 0.04, 0), .yaw = 155, .pitch = 4, .dist = 2.10, .fov = 28, .layers = b_lay },
                .{ .at = Vec3.init(kn_l.x, sp.y_hip_joint - 0.02, 0), .yaw = 32, .pitch = 8, .dist = 0.72, .fov = 26, .layers = b_lay },
                .{ .at = kn_l, .yaw = 38, .pitch = 6, .dist = 0.58, .fov = 26, .layers = b_lay },
                .{ .at = an_l.add(Vec3.init(0, -0.02, 0.05)), .yaw = 52, .pitch = 24, .dist = 0.54, .fov = 26, .layers = b_lay },
            },
        };

        var panels: [6]Panel = undefined;
        for (cams, 0..) |cm, i| panels[i] = buildPanel(cm, @intCast((i % 3) * pw), @intCast((i / 3) * ph), pw, ph);
        const rgb = try stage.renderSheet(W, H, &panels, pr.head_fwd, pr.head_right, pr.head_up, .{ 0.11, 0.13, 0.16 });
        defer gpa.free(rgb);
        drawVLine(rgb, W, H, pw, 0, H, .{ 75, 84, 98 });
        drawVLine(rgb, W, H, pw * 2, 0, H, .{ 75, 84, 98 });
        drawHLine(rgb, W, H, 0, W, ph, .{ 75, 84, 98 });
        _ = try saveFinalImage(gpa, io, &stage, out_path, rgb, W, H, ref_path, fast_img);
        render_ms = elapsedMs(io, t_r);

        std.debug.print(
            "{{\"part\":\"{s}\",\"preset\":\"{s}\",\"verts\":{d},\"quads\":{d},\"plugin_ms\":{d:.1},\"compile_ms\":{d:.1},\"render_ms\":{d:.1},\"total_ms\":{d:.1},\"out\":\"{s}\"}}\n",
            .{ @tagName(kind), @tagName(p.preset), em.mesh.verts.items.len, em.mesh.quads.items.len, plugin_ms, compile_ms, render_ms, elapsedMs(io, t_all), out_path },
        );
        return;
    }

    // =========================================================================
    // PATH 2: L2 MUSCLES (Loads cached L1 Bones+BVH in ~15ms -> shares 1 Bone BVH across Base/Atrophy/Hypertrophy!)
    // =========================================================================
    if (kind.isMuscle()) {
        const t_s = nowTime(io);
        const bkey = snap_cache.computeBonesKey(io, p, pk);
        var spath_buf: [256]u8 = undefined;
        const spath = try snap_cache.formatSnapPath(&spath_buf, snap_dir, "bones", bkey);
        snap_hit = try ensureSnapExists(gpa, io, spath, "bones", p, pk, rebuild_snap);
        var bsnap = try snap_cache.loadBones(gpa, io, spath);
        defer bsnap.deinit();
        snap_ms = elapsedMs(io, t_s);

        var bctx: HostBvhCtx = .{ .gpa = gpa, .bone_snapper = &bsnap.bone_snapper };

        const t_p = nowTime(io);
        var em_base = EmitCtx.init(gpa);
        defer em_base.deinit();
        part_res = try invokePlugin(build_fn, kind, p, pk, bsnap.pose, &bsnap.anchors, &bctx, &em_base);

        var em_atr = EmitCtx.init(gpa);
        defer em_atr.deinit();
        var em_hyp = EmitCtx.init(gpa);
        defer em_hyp.deinit();
        var atr_res: abi.AbiPartResult = .{};
        var hyp_res: abi.AbiPartResult = .{};
        if (!quick) {
            var p_atr = p;
            p_atr.muscle.mass = 0.55;
            atr_res = try invokePlugin(build_fn, kind, p_atr, pk, bsnap.pose, &bsnap.anchors, &bctx, &em_atr);
            var p_hyp = p;
            p_hyp.muscle.mass = 1.55;
            hyp_res = try invokePlugin(build_fn, kind, p_hyp, pk, bsnap.pose, &bsnap.anchors, &bctx, &em_hyp);
        }
        plugin_ms = elapsedMs(io, t_p);

        const t_c = nowTime(io);
        var empty = qm.QuadMesh.init(gpa);
        defer empty.deinit();
        var comp_base = try compiler.compileLayered(gpa, &bsnap.bones_mesh, &em_base.mesh, &empty, &empty, &empty, sp, bsnap.pose, false);
        defer comp_base.deinit();
        compile_ms = elapsedMs(io, t_c);

        const t_r = nowTime(io);
        var stage = try vk_stage.OffscreenStage.init(gpa, &comp_base, W, H);
        defer stage.deinit();

        const js = sp.joints();
        const sh_l = js[@intFromEnum(spec.Bone.upper_arm_l)];
        const el_l = js[@intFromEnum(spec.Bone.forearm_l)];
        const wr_l = js[@intFromEnum(spec.Bone.hand_l)];
        const an_l = js[@intFromEnum(spec.Bone.foot_l)];
        const m_lay: vk_stage.LayerFlags = .{ .bone = true, .muscle = true, .skin = .none };

        const cams: [6]CamSpec = if (focus_region) |fr| blk: {
            var fc = buildFocusCams(fr, sp, bsnap.pose, m_lay, 0.28, false);
            if (!quick) {
                fc[4].mode = .toon;
                fc[5].mode = .toon;
            }
            break :blk fc;
        } else switch (kind) {
            .muscle_head_neck => .{
                .{ .at = Vec3.init(0, sp.y_chin - 0.01, 0.01), .yaw = 0, .pitch = 2, .dist = 0.78, .fov = 26, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_chin - 0.01, 0.01), .yaw = 42, .pitch = 4, .dist = 0.78, .fov = 26, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_chin - 0.01, 0.00), .yaw = 90, .pitch = 2, .dist = 0.78, .fov = 26, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_chin - 0.02, -0.01), .yaw = 152, .pitch = 6, .dist = 0.80, .fov = 26, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_chin - 0.01, 0.01), .yaw = 36, .pitch = 4, .dist = 0.76, .fov = 26, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_chin - 0.01, 0.01), .yaw = 36, .pitch = 4, .dist = 0.76, .fov = 26, .layers = m_lay },
            },
            .muscle_torso_front => .{
                .{ .at = Vec3.init(0, sp.y_waist + 0.07, 0.02), .yaw = 0, .pitch = 4, .dist = 1.48, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_waist + 0.07, 0.02), .yaw = 36, .pitch = 5, .dist = 1.46, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_waist + 0.07, 0.02), .yaw = 76, .pitch = 4, .dist = 1.44, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_bust + 0.02, 0.03), .yaw = 28, .pitch = 8, .dist = 0.98, .fov = 26, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_waist + 0.07, 0.02), .yaw = 30, .pitch = 5, .dist = 1.42, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_waist + 0.07, 0.02), .yaw = 30, .pitch = 5, .dist = 1.42, .fov = 27, .layers = m_lay },
            },
            .muscle_torso_back => .{
                .{ .at = Vec3.init(0, sp.y_waist + 0.09, -0.02), .yaw = 180, .pitch = 4, .dist = 1.50, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_waist + 0.09, -0.02), .yaw = 144, .pitch = 6, .dist = 1.48, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_waist + 0.09, -0.02), .yaw = 104, .pitch = 4, .dist = 1.48, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_bust + 0.04, -0.03), .yaw = 155, .pitch = 10, .dist = 1.02, .fov = 26, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_waist + 0.09, -0.02), .yaw = 152, .pitch = 5, .dist = 1.46, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_waist + 0.09, -0.02), .yaw = 152, .pitch = 5, .dist = 1.46, .fov = 27, .layers = m_lay },
            },
            .muscle_arm => .{
                .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 18, .pitch = 4, .dist = 1.68, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 92, .pitch = 4, .dist = 1.62, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 160, .pitch = 6, .dist = 1.62, .fov = 27, .layers = m_lay },
                .{ .at = el_l.mul(0.55).add(wr_l.mul(0.45)), .yaw = 34, .pitch = 6, .dist = 0.88, .fov = 26, .layers = m_lay },
                .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 62, .pitch = 4, .dist = 1.62, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(sh_l.x * 0.90, (sh_l.y + wr_l.y) * 0.5 + 0.02, 0), .yaw = 62, .pitch = 4, .dist = 1.62, .fov = 27, .layers = m_lay },
            },
            else => .{
                .{ .at = Vec3.init(0, sp.y_knee - 0.02, 0.02), .yaw = 0, .pitch = 3, .dist = 2.28, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_knee - 0.02, 0.02), .yaw = 52, .pitch = 5, .dist = 2.28, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_knee - 0.02, 0.00), .yaw = 180, .pitch = 3, .dist = 2.28, .fov = 27, .layers = m_lay },
                .{ .at = an_l.add(Vec3.init(0, 0.02, 0.055)), .yaw = -58, .pitch = 16, .dist = 0.56, .fov = 26, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_knee - 0.02, 0.02), .yaw = 36, .pitch = 4, .dist = 2.26, .fov = 27, .layers = m_lay },
                .{ .at = Vec3.init(0, sp.y_knee - 0.02, 0.02), .yaw = 36, .pitch = 4, .dist = 2.26, .fov = 27, .layers = m_lay },
            },
        };

        const out_rgb = try gpa.alloc(u8, @as(usize, W) * H * 3);
        defer gpa.free(out_rgb);
        @memset(out_rgb, 28);

        if (quick) {
            var p6: [6]Panel = undefined;
            for (0..4) |i| p6[i] = buildPanel(cams[i], @intCast((i % 3) * pw), @intCast((i / 3) * ph), pw, ph);
            var c4 = cams[4];
            c4.mode = .clay;
            var c5 = cams[5];
            c5.mode = .wire_clay;
            p6[4] = buildPanel(c4, pw, ph, pw, ph);
            p6[5] = buildPanel(c5, pw * 2, ph, pw, ph);
            const rgb = try stage.renderSheet(W, H, &p6, bsnap.pose.head_fwd, bsnap.pose.head_right, bsnap.pose.head_up, .{ 0.11, 0.13, 0.16 });
            defer gpa.free(rgb);
            @memcpy(out_rgb, rgb);
        } else {
            var p4: [4]Panel = undefined;
            for (0..4) |i| p4[i] = buildPanel(cams[i], @intCast((i % 3) * pw), @intCast((i / 3) * ph), pw, ph);
            const rgb0 = try stage.renderSheet(W, H, &p4, bsnap.pose.head_fwd, bsnap.pose.head_right, bsnap.pose.head_up, .{ 0.11, 0.13, 0.16 });
            defer gpa.free(rgb0);
            @memcpy(out_rgb, rgb0);

            var sp_atr = sp;
            sp_atr.muscle_mass = 0.55;
            var comp_atr = try compiler.compileLayered(gpa, &bsnap.bones_mesh, &em_atr.mesh, &empty, &empty, &empty, sp_atr, bsnap.pose, false);
            defer comp_atr.deinit();
            stage.uploadMesh(&comp_atr);
            const pa = [1]Panel{buildPanel(cams[4], 0, 0, pw, ph)};
            const rgb_a = try stage.renderSheet(pw, ph, &pa, bsnap.pose.head_fwd, bsnap.pose.head_right, bsnap.pose.head_up, .{ 0.10, 0.12, 0.16 });
            defer gpa.free(rgb_a);
            blitSubImage(out_rgb, W, rgb_a, pw, ph, pw, ph);

            var sp_hyp = sp;
            sp_hyp.muscle_mass = 1.55;
            var comp_hyp = try compiler.compileLayered(gpa, &bsnap.bones_mesh, &em_hyp.mesh, &empty, &empty, &empty, sp_hyp, bsnap.pose, false);
            defer comp_hyp.deinit();
            stage.uploadMesh(&comp_hyp);
            const phyp = [1]Panel{buildPanel(cams[5], 0, 0, pw, ph)};
            const rgb_h = try stage.renderSheet(pw, ph, &phyp, bsnap.pose.head_fwd, bsnap.pose.head_right, bsnap.pose.head_up, .{ 0.12, 0.13, 0.16 });
            defer gpa.free(rgb_h);
            blitSubImage(out_rgb, W, rgb_h, pw, ph, pw * 2, ph);
        }

        drawVLine(out_rgb, W, H, pw, 0, H, .{ 75, 84, 98 });
        drawVLine(out_rgb, W, H, pw * 2, 0, H, .{ 75, 84, 98 });
        drawHLine(out_rgb, W, H, 0, W, ph, .{ 75, 84, 98 });
        _ = try saveFinalImage(gpa, io, &stage, out_path, out_rgb, W, H, ref_path, fast_img);
        render_ms = elapsedMs(io, t_r);

        const wn = part_res.worst_name[0..part_res.worst_name_len];
        std.debug.print(
            "{{\"part\":\"{s}\",\"preset\":\"{s}\",\"snap_hit\":{},\"snap_ms\":{d:.1},\"plugin_ms\":{d:.1},\"compile_ms\":{d:.1},\"render_ms\":{d:.1},\"total_ms\":{d:.1},\"muscles\":{d},\"mean_gap_mm\":{d:.3},\"max_gap_mm\":{d:.3},\"worst\":\"{s}\",\"atr_max_gap_mm\":{d:.3},\"hyp_max_gap_mm\":{d:.3},\"out\":\"{s}\"}}\n",
            .{ @tagName(kind), @tagName(p.preset), snap_hit, snap_ms, plugin_ms, compile_ms, render_ms, elapsedMs(io, t_all), part_res.part_count, part_res.mean_gap_mm, part_res.max_gap_mm, wn, atr_res.max_gap_mm, hyp_res.max_gap_mm, out_path },
        );
        return;
    }

    // =========================================================================
    // PATH 3: L3 FAT, L4 VEINS, L5 SKIN (Seamless Body+Head), L6 HAIR (Loads cached L1+L2+BVH Anatomy Snapshot!)
    // =========================================================================
    const t_s = nowTime(io);
    const akey = snap_cache.computeAnatomyKey(io, p, pk);
    var spath_buf: [256]u8 = undefined;
    const spath = try snap_cache.formatSnapPath(&spath_buf, snap_dir, "anatomy", akey);
    snap_hit = try ensureSnapExists(gpa, io, spath, "anatomy", p, pk, rebuild_snap);
    var asnap = try snap_cache.loadAnatomy(gpa, io, spath);
    defer asnap.deinit();
    snap_ms = elapsedMs(io, t_s);

    var bctx: HostBvhCtx = .{ .gpa = gpa, .surface_snapper = &asnap.surface_snapper };
    var em = EmitCtx.init(gpa);
    defer em.deinit();

    const t_p = nowTime(io);
    part_res = try invokePlugin(
        build_fn,
        kind,
        p,
        pk,
        asnap.pose,
        &asnap.anchors,
        &bctx,
        &em,
    );
    plugin_ms = elapsedMs(io, t_p);

    var empty = qm.QuadMesh.init(gpa);
    defer empty.deinit();
    var fat_mesh = qm.QuadMesh.init(gpa);
    defer fat_mesh.deinit();
    var vessel_mesh = qm.QuadMesh.init(gpa);
    defer vessel_mesh.deinit();
    var skin_mesh = qm.QuadMesh.init(gpa);
    defer skin_mesh.deinit();

    var pr_use = asnap.pose;

    switch (kind) {
        .fat => {
            try em.scene.meshLayers(&fat_mesh, .{ .bone = false, .muscle = false, .fat = true, .vessel = false }, false);
        },
        .veins => {
            try em.scene.meshLayers(&vessel_mesh, .{ .bone = false, .muscle = false, .fat = false, .vessel = true }, false);
        },
        .hair => {
            // Reuses cached posed skin mesh as head base + subdivides ONLY hair (~2ms)!
            try skin_mesh.appendMesh(&asnap.skin_lod1);
            var sm_hair = try subdiv.subdivide(gpa, &em.mesh, 1);
            defer sm_hair.deinit();
            const hm = asnap.pose.skin_mats[@intFromEnum(spec.Bone.head)];
            for (sm_hair.verts.items) |*v| {
                const h = hm.apply(v.pos);
                v.pos = .{ .x = h[0], .y = h[1] + asnap.pose.y_shift, .z = h[2] };
            }
            try skin_mesh.appendMesh(&sm_hair);
        },
        .skin => {
            const t_w = nowTime(io);
            const sub_lv: u32 = if (lod <= 1) 1 else 2;
            var sm = try subdiv.subdivide(gpa, &em.mesh, sub_lv);
            defer sm.deinit();
            pr_use = pose_mod.applyPose(&sm, sp, pk);

            var anat_tmp = sys.AnatomyScene.init(gpa);
            defer anat_tmp.deinit();
            try anat_tmp.strands.appendSlice(gpa, asnap.bone_strands.items);
            var grid = try anat_tmp.buildTissueGrid(true);
            defer grid.deinit();

            // Use exact same 24-thread CPU XPBD wrap solver as `studio-look` (with Final Lock 1/2 + Collar Relaxation)
            // so `max_pen_mm`, `exposed_bone`, and `exposed_muscle` match production 1:1!
            const ws = try skin_wrap.shrinkWrapToAnatomyEx(gpa, &sm, &asnap.bones_mesh, &asnap.muscles_mesh, &empty, &grid, sp, .{
                .prebuilt_bvh = &asnap.surface_snapper.bvh,
                .bvh_gen = 1,
                .gpu_hook = null,
                .full_audit = (sub_lv >= 2),
                .substeps = if (sub_lv <= 1) 8 else 16,
                .polish_rounds = if (sub_lv <= 1) 2 else 4,
            });
            max_pen_mm = ws.max_penetration_mm;
            exposed_bone = ws.exposed_bone_verts;
            exposed_muscle = ws.exposed_muscle_verts;
            worst_poke_y = ws.worst_poke_y;
            try skin_mesh.appendMesh(&sm);
            wrap_ms = elapsedMs(io, t_w);
        },
        else => unreachable,
    }

    const t_c = nowTime(io);
    const use_bones = if (kind == .hair) &empty else &asnap.bones_mesh;
    const use_muscles = if (kind == .hair) &empty else &asnap.muscles_mesh;
    const use_skin = if (kind == .fat or kind == .veins) &asnap.skin_lod1 else &skin_mesh;
    var comp = try compiler.compileLayered(gpa, use_bones, use_muscles, &fat_mesh, &vessel_mesh, use_skin, sp, pr_use, false);
    defer comp.deinit();
    compile_ms = elapsedMs(io, t_c);

    const t_r = nowTime(io);
    var stage = try vk_stage.OffscreenStage.init(gpa, &comp, W, H);
    defer stage.deinit();

    const mid = Vec3.init(0, sp.height * 0.51, 0);
    const hc = pr_use.head_center;
    const js = sp.joints();
    const el_l = js[@intFromEnum(spec.Bone.forearm_l)];
    const wr_l = js[@intFromEnum(spec.Bone.hand_l)];

    const focus_layers: vk_stage.LayerFlags = switch (kind) {
        .fat => .{ .bone = true, .muscle = true, .fat = true, .skin = .none },
        .veins => .{ .bone = true, .muscle = true, .vessel = true, .skin = .none },
        .skin => .{ .skin = .opaque_skin },
        else => .{ .skin = .opaque_skin },
    };

    const cams: [6]CamSpec = if (focus_region) |fr|
        buildFocusCams(fr, sp, pr_use, focus_layers, if (kind == .skin or kind == .hair) 0.85 else 0.30, kind == .skin or kind == .hair)
    else switch (kind) {
        .fat => .{
            .{ .at = mid, .yaw = 0, .pitch = 2, .dist = 3.55, .fov = 28, .layers = .{ .bone = true, .muscle = true, .fat = true, .skin = .none } },
            .{ .at = mid, .yaw = 36, .pitch = 4, .dist = 3.55, .fov = 28, .layers = .{ .bone = true, .muscle = true, .fat = true, .skin = .none } },
            .{ .at = mid, .yaw = 180, .pitch = 2, .dist = 3.55, .fov = 28, .layers = .{ .bone = true, .muscle = true, .fat = true, .skin = .none } },
            .{ .at = mid, .yaw = 90, .pitch = 2, .dist = 3.55, .fov = 28, .layers = .{ .bone = true, .muscle = true, .fat = true, .skin = .none } },
            .{ .at = Vec3.init(0, sp.y_waist + 0.05, 0), .yaw = 32, .pitch = 5, .dist = 1.65, .fov = 27, .layers = .{ .bone = true, .muscle = true, .fat = true, .skin = .xray_glass, .xray_alpha = 0.65 } },
            .{ .at = Vec3.init(0, sp.y_hip_wide + 0.05, 0), .yaw = 148, .pitch = 5, .dist = 1.65, .fov = 27, .layers = .{ .bone = true, .muscle = true, .fat = true, .skin = .split_ecorche } },
        },
        .veins => .{
            .{ .at = mid, .yaw = 0, .pitch = 2, .dist = 3.55, .fov = 28, .layers = .{ .bone = true, .muscle = true, .vessel = true, .skin = .none } },
            .{ .at = el_l.mul(0.45).add(wr_l.mul(0.55)), .yaw = 30, .pitch = 6, .dist = 0.92, .fov = 26, .layers = .{ .bone = true, .muscle = true, .vessel = true, .skin = .none } },
            .{ .at = Vec3.init(0, sp.y_knee - 0.04, 0.02), .yaw = 34, .pitch = 4, .dist = 2.15, .fov = 27, .layers = .{ .bone = true, .muscle = true, .vessel = true, .skin = .none } },
            .{ .at = Vec3.init(0, sp.y_chin - 0.01, 0.01), .yaw = 45, .pitch = 4, .dist = 0.72, .fov = 26, .layers = .{ .bone = true, .muscle = true, .vessel = true, .skin = .none } },
            .{ .at = mid, .yaw = 180, .pitch = 2, .dist = 3.55, .fov = 28, .layers = .{ .bone = true, .muscle = true, .vessel = true, .skin = .none } },
            .{ .at = el_l.mul(0.45).add(wr_l.mul(0.55)), .yaw = 30, .pitch = 6, .dist = 0.92, .fov = 26, .layers = .{ .bone = true, .muscle = true, .vessel = true, .skin = .xray_glass, .xray_alpha = 0.58 } },
        },
        .hair => .{
            .{ .at = hc, .yaw = 0, .pitch = 2, .dist = 0.78, .fov = 26, .mode = .toon, .layers = .{ .skin = .opaque_skin }, .outline = 0.85 },
            .{ .at = hc, .yaw = 38, .pitch = 5, .dist = 0.78, .fov = 26, .mode = .toon, .layers = .{ .skin = .opaque_skin }, .outline = 0.85 },
            .{ .at = hc, .yaw = -38, .pitch = 5, .dist = 0.78, .fov = 26, .mode = .toon, .layers = .{ .skin = .opaque_skin }, .outline = 0.85 },
            .{ .at = hc, .yaw = 90, .pitch = 2, .dist = 0.80, .fov = 26, .mode = .toon, .layers = .{ .skin = .opaque_skin }, .outline = 0.85 },
            .{ .at = hc, .yaw = 180, .pitch = 4, .dist = 0.80, .fov = 26, .mode = .toon, .layers = .{ .skin = .opaque_skin }, .outline = 0.85 },
            .{ .at = hc, .yaw = 34, .pitch = 6, .dist = 0.78, .fov = 26, .mode = .wire_clay, .layers = .{ .skin = .opaque_skin }, .outline = 0.0 },
        },
        else => .{
            .{ .at = mid, .yaw = 0, .pitch = 2, .dist = 3.55, .fov = 28, .mode = .toon, .layers = .{ .bone = true, .muscle = true, .skin = .opaque_skin }, .outline = 0.85 },
            .{ .at = mid, .yaw = 35, .pitch = 4, .dist = 3.55, .fov = 28, .mode = .toon, .layers = .{ .bone = true, .muscle = true, .skin = .opaque_skin }, .outline = 0.85 },
            .{ .at = mid, .yaw = 90, .pitch = 2, .dist = 3.55, .fov = 28, .mode = .toon, .layers = .{ .bone = true, .muscle = true, .skin = .opaque_skin }, .outline = 0.85 },
            .{ .at = mid, .yaw = 180, .pitch = 2, .dist = 3.55, .fov = 28, .mode = .toon, .layers = .{ .bone = true, .muscle = true, .skin = .opaque_skin }, .outline = 0.85 },
            .{ .at = mid, .yaw = 30, .pitch = 4, .dist = 3.55, .fov = 28, .mode = .clay, .layers = .{ .skin = .opaque_skin }, .outline = 0.0 },
            .{ .at = mid, .yaw = 30, .pitch = 4, .dist = 3.55, .fov = 28, .mode = .wire_clay, .layers = .{ .skin = .opaque_skin }, .outline = 0.0 },
        },
    };

    var panels: [6]Panel = undefined;
    for (cams, 0..) |cm, i| panels[i] = buildPanel(cm, @intCast((i % 3) * pw), @intCast((i / 3) * ph), pw, ph);
    const rgb = try stage.renderSheet(W, H, &panels, pr_use.head_fwd, pr_use.head_right, pr_use.head_up, .{ 0.12, 0.14, 0.18 });
    defer gpa.free(rgb);
    drawVLine(rgb, W, H, pw, 0, H, .{ 75, 84, 98 });
    drawVLine(rgb, W, H, pw * 2, 0, H, .{ 75, 84, 98 });
    drawHLine(rgb, W, H, 0, W, ph, .{ 75, 84, 98 });
    _ = try saveFinalImage(gpa, io, &stage, out_path, rgb, W, H, ref_path, fast_img);
    render_ms = elapsedMs(io, t_r);

    std.debug.print(
        "{{\"part\":\"{s}\",\"preset\":\"{s}\",\"lod\":{d},\"snap_hit\":{},\"snap_ms\":{d:.1},\"plugin_ms\":{d:.1},\"wrap_ms\":{d:.1},\"compile_ms\":{d:.1},\"render_ms\":{d:.1},\"total_ms\":{d:.1},\"items\":{d},\"non_manifold\":{d},\"degen\":{d},\"max_pen_mm\":{d:.3},\"exposed_bone\":{d},\"exposed_muscle\":{d},\"worst_poke_y\":{d:.3},\"out\":\"{s}\"}}\n",
        .{ @tagName(kind), @tagName(p.preset), lod, snap_hit, snap_ms, plugin_ms, wrap_ms, compile_ms, render_ms, elapsedMs(io, t_all), part_res.part_count, part_res.non_manifold_edges, part_res.degenerate_quads, max_pen_mm, exposed_bone, exposed_muscle, worst_poke_y, out_path },
    );
}
