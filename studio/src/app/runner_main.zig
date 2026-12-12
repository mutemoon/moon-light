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
const CamSpec = vk_stage.CamSpec;
const PartKind = abi.PartKind;

const HostBvhCtx = struct { gpa: std.mem.Allocator, bone_snapper: ?*const ba.BoneCortexSnapper = null, surface_snapper: ?*const ba.TissueSurfaceSnapper = null };
fn castPtr(comptime T: type, raw: ?*anyopaque) ?T {
    return @ptrCast(@alignCast(raw orelse return null));
}
fn boneSnapper(raw: ?*anyopaque) ?*const ba.BoneCortexSnapper {
    return (castPtr(*const HostBvhCtx, raw) orelse return null).bone_snapper;
}

fn cbBoneSnap(raw: ?*anyopaque, p: bvh_host.AbiVec3, mask: u16, out_mm: f32, has_hint: u8, hint: bvh_host.AbiVec3) callconv(.c) bvh_host.AbiVec3 {
    const bs = boneSnapper(raw) orelse return p;
    return bvh_host.AbiVec3.from(bs.snapToCortex(p.to(), mask, out_mm, if (has_hint != 0) hint.to() else null));
}
fn cbBonePush(raw: ?*anyopaque, p: bvh_host.AbiVec3, mask: u16, clr_mm: f32, has_hint: u8, hint: bvh_host.AbiVec3) callconv(.c) bvh_host.AbiVec3 {
    const bs = boneSnapper(raw) orelse return p;
    return bvh_host.AbiVec3.from(bs.pushOutsideBone(p.to(), mask, clr_mm, if (has_hint != 0) hint.to() else null));
}
fn cbBoneWrapCurve(raw: ?*anyopaque, pts_ptr: [*]bvh_host.AbiVec3, len: usize, mask: u16, clr_mm: f32, has_hint: u8, hint: bvh_host.AbiVec3, iters: usize) callconv(.c) void {
    const bs = boneSnapper(raw) orelse return;
    var tmp: [64]Vec3 = undefined;
    if (len > tmp.len) return;
    for (0..len) |i| tmp[i] = pts_ptr[i].to();
    bs.wrapCurveOverBone(tmp[0..len], mask, clr_mm, if (has_hint != 0) hint.to() else null, iters);
    for (0..len) |i| pts_ptr[i] = bvh_host.AbiVec3.from(tmp[i]);
}
fn cbBoneGap(raw: ?*anyopaque, p: bvh_host.AbiVec3, mask: u16) callconv(.c) f32 {
    return (boneSnapper(raw) orelse return 150.0).measureGapMm(p.to(), mask);
}
fn cbSurfaceSnap(raw: ?*anyopaque, p: bvh_host.AbiVec3, mask: u16, lift_mm: f32, out_hint: bvh_host.AbiVec3) callconv(.c) bvh_host.AbiSurfaceSnap {
    const ss = (castPtr(*const HostBvhCtx, raw) orelse return .{}).surface_snapper orelse return .{};
    const r = ss.snapToOuterSurface(p.to(), mask, lift_mm, out_hint.to());
    return .{ .found = @intFromBool(r.found), .kind = r.kind, .surface_pos = bvh_host.AbiVec3.from(r.surface_pos), .lifted_pos = bvh_host.AbiVec3.from(r.lifted_pos), .normal = bvh_host.AbiVec3.from(r.normal), .shift_mm = r.shift_mm, .gap_mm = r.gap_mm };
}
fn appendAbiSlice(comptime T: type, list: *std.ArrayList(T), gpa: std.mem.Allocator, ptr: anytype, n: usize) !void {
    try list.ensureUnusedCapacity(gpa, n);
    for (0..n) |i| list.appendAssumeCapacity(ptr[i].to());
}
fn cbLayerBvhCreate(raw: ?*anyopaque, vp: [*]const bvh_host.AbiVertex, vn: usize, qp: [*]const bvh_host.AbiQuad, qn: usize, kind_u8: u8) callconv(.c) ?*anyopaque {
    const ctx = castPtr(*const HostBvhCtx, raw) orelse return null;
    var mesh = qm.QuadMesh.init(ctx.gpa);
    defer mesh.deinit();
    appendAbiSlice(qm.Vertex, &mesh.verts, ctx.gpa, vp, vn) catch return null;
    appendAbiSlice(qm.Quad, &mesh.quads, ctx.gpa, qp, qn) catch return null;
    const bp = ctx.gpa.create(bvh_mod.PartBarrierBvh) catch return null;
    bp.* = bvh_mod.PartBarrierBvh.buildSingle(ctx.gpa, &mesh, @fromBackingInt(@intCast(kind_u8))) catch {
        ctx.gpa.destroy(bp);
        return null;
    };
    return @ptrCast(bp);
}
fn cbLayerBvhDestroy(raw: ?*anyopaque, handle: ?*anyopaque) callconv(.c) void {
    const ctx = castPtr(*const HostBvhCtx, raw) orelse return;
    const bp = castPtr(*bvh_mod.PartBarrierBvh, handle) orelse return;
    bp.deinit();
    ctx.gpa.destroy(bp);
}
fn toAbiTriHit(h: anytype) bvh_host.AbiTriHit {
    return .{ .found = @intFromBool(h.found), .kind = @backingInt(h.kind), .signed_dist = h.signed_dist, .abs_dist2 = h.abs_dist2, .closest = bvh_host.AbiVec3.from(h.closest), .normal = bvh_host.AbiVec3.from(h.normal) };
}
fn bvhPtr(hdl: ?*anyopaque) ?*const bvh_mod.PartBarrierBvh {
    return castPtr(*const bvh_mod.PartBarrierBvh, hdl);
}
fn cbLayerBvhOutermost(_: ?*anyopaque, hdl: ?*anyopaque, mask: u16, p: bvh_host.AbiVec3, out_dir: bvh_host.AbiVec3, tb: f32, tf: f32) callconv(.c) bvh_host.AbiSurfaceHit {
    const h = (bvhPtr(hdl) orelse return .{}).queryOutermostSurfaceHit(mask, p.to(), out_dir.to(), tb, tf);
    return .{ .found = @intFromBool(h.found), .signed_t = h.signed_t, .normal = bvh_host.AbiVec3.from(h.normal) };
}
fn cbLayerBvhPartsSoft(_: ?*anyopaque, hdl: ?*anyopaque, mask: u16, p: bvh_host.AbiVec3, n_skin: bvh_host.AbiVec3, max_r: f32) callconv(.c) bvh_host.AbiTriHit {
    return toAbiTriHit((bvhPtr(hdl) orelse return .{}).queryParts(mask, p.to(), n_skin.to(), max_r).soft);
}
fn cbLayerBvhNearest(_: ?*anyopaque, hdl: ?*anyopaque, mask: u16, p: bvh_host.AbiVec3, has_hint: u8, hint: bvh_host.AbiVec3, max_r: f32) callconv(.c) bvh_host.AbiTriHit {
    return toAbiTriHit((bvhPtr(hdl) orelse return .{}).querySurfaceNearest(mask, p.to(), if (has_hint != 0) hint.to() else null, max_r));
}
const HOST_BVH_API: bvh_host.HostBvhApi = .{ .bone_snap_to_cortex = &cbBoneSnap, .bone_push_outside = &cbBonePush, .bone_wrap_curve = &cbBoneWrapCurve, .bone_measure_gap_mm = &cbBoneGap, .surface_snap_outer = &cbSurfaceSnap, .layer_bvh_create = &cbLayerBvhCreate, .layer_bvh_destroy = &cbLayerBvhDestroy, .layer_bvh_query_outermost = &cbLayerBvhOutermost, .layer_bvh_query_parts_soft = &cbLayerBvhPartsSoft, .layer_bvh_query_nearest = &cbLayerBvhNearest };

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

fn cbEmitMesh(raw: ?*anyopaque, vp: [*]const abi.AbiVertex, vn: usize, qp: [*]const abi.AbiQuad, qn: usize) callconv(.c) i32 {
    const ctx = castPtr(*EmitCtx, raw) orelse return -1;
    appendAbiSlice(qm.Vertex, &ctx.mesh.verts, ctx.gpa, vp, vn) catch return -1;
    appendAbiSlice(qm.Quad, &ctx.mesh.quads, ctx.gpa, qp, qn) catch return -1;
    return 0;
}
fn cbEmitStrands(raw: ?*anyopaque, sp: [*]const abi.AbiStrand, sn: usize) callconv(.c) i32 {
    const ctx = castPtr(*EmitCtx, raw) orelse return -1;
    appendAbiSlice(sys.AnatStrand, &ctx.scene.strands, ctx.gpa, sp, sn) catch return -1;
    return 0;
}
const HOST_EMIT_API: abi.HostEmitApi = .{ .emit_mesh = &cbEmitMesh, .emit_strands = &cbEmitStrands };

fn ensureSnapExists(io: std.Io, snap_path: []const u8, kind_str: []const u8, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind, force_rebuild: bool) !bool {
    if (!force_rebuild) if (std.Io.Dir.cwd().statFile(io, snap_path, .{})) |_| return true else |_| {};
    const look_exe = if (builtin.os.tag == .windows) "zig-out/bin/studio-look.exe" else "zig-out/bin/studio-look";
    var bufs: [10][64]u8 = undefined;
    var out_buf: [320]u8 = undefined;
    const vals = [7]struct { k: []const u8, v: f32 }{ .{ .k = "mass", .v = p.muscle.mass }, .{ .k = "fat", .v = p.fat.body_fat_pct }, .{ .k = "sex", .v = p.global.sex }, .{ .k = "anime", .v = p.global.stylize_anime }, .{ .k = "height", .v = p.global.height_scale }, .{ .k = "head", .v = p.global.head_scale }, .{ .k = "laxity", .v = p.skin.laxity } };
    var argv: [12][]const u8 = .{ look_exe, try std.fmt.bufPrint(&bufs[0], "--dump-snap={s}", .{kind_str}), try std.fmt.bufPrint(&out_buf, "--snap-out={s}", .{snap_path}), try std.fmt.bufPrint(&bufs[1], "--preset={s}", .{@tagName(p.preset)}), if (pose_kind == .a_pose) "apose" else "contrapposto", undefined, undefined, undefined, undefined, undefined, undefined, undefined };
    for (vals, 0..) |it, i| argv[5 + i] = try std.fmt.bufPrint(&bufs[2 + i], "--{s}={d:.4}", .{ it.k, it.v });
    var child = try std.process.spawn(io, .{ .argv = &argv });
    const term = try child.wait(io);
    if (term != .exited or term.exited != 0) return error.SnapshotGeneratorFailed;
    return false;
}

fn loadPartSnap(comptime T: type, gpa: std.mem.Allocator, io: std.Io, snap_dir: []const u8, kind_str: []const u8, key: u64, p: params_mod.AnatomyParams, pk: pose_mod.PoseKind, rebuild: bool) !struct { snap: T, hit: bool, ms: f32 } {
    const t0 = std.Io.Clock.awake.now(io);
    var spath_buf: [256]u8 = undefined;
    const spath = try snap_cache.formatSnapPath(&spath_buf, snap_dir, kind_str, key);
    const hit = try ensureSnapExists(io, spath, kind_str, p, pk, rebuild);
    const snap = if (T == snap_cache.BonesSnapshot) try snap_cache.loadBones(gpa, io, spath) else try snap_cache.loadAnatomy(gpa, io, spath);
    return .{ .snap = snap, .hit = hit, .ms = jobs.elapsedMs(io, t0) };
}

fn invokePlugin(build_fn: abi.BuildPartFn, kind: PartKind, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind, pose_opt: ?pose_mod.PoseResult, anchors_opt: ?*const ba.OsteoAnchors, bvh_ctx: ?*HostBvhCtx, emit_ctx: *EmitCtx) !abi.AbiPartResult {
    var anc_buf: [snap_cache.ANCHOR_FLOATS]f32 = undefined;
    var req: abi.AbiPartRequest = .{ .part_kind = @backingInt(kind), .params = abi.AbiParams.from(p, @backingInt(pose_kind)), .bvh_api = if (bvh_ctx != null) &HOST_BVH_API else null, .bvh_ctx = if (bvh_ctx) |c| @ptrCast(c) else null, .emit_api = &HOST_EMIT_API, .emit_ctx = @ptrCast(emit_ctx) };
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
    if (build_fn(&req, &res) != 0) return error.PluginBuildFailed;
    return res;
}

const FocusRegion = enum(u8) { head, neck_shoulder, arm, elbow, wrist, hand, back, chest, abs, waist, pelvis, thigh, knee, calf, ankle, foot };

fn parseFocusRegion(s: []const u8) ?FocusRegion {
    inline for (std.enums.values(FocusRegion)) |v| if (std.mem.eql(u8, s, @tagName(v))) return v;
    return if (std.mem.eql(u8, s, "neck") or std.mem.eql(u8, s, "shoulder")) .neck_shoulder else if (std.mem.eql(u8, s, "face")) .head else null;
}

fn posedJoint(sp: spec.CharSpec, pr: pose_mod.PoseResult, b: spec.Bone) Vec3 {
    const h = pr.skin_mats[@backingInt(b)].apply(sp.joints()[@backingInt(b)]);
    return Vec3.init(h[0], h[1] + pr.y_shift, h[2]);
}

fn buildFocusCams(focus: FocusRegion, sp: spec.CharSpec, pr: pose_mod.PoseResult, layers: vk_stage.LayerFlags, outline: f32, is_skin: bool) [6]CamSpec {
    const k = sp.height / 1.629;
    const sh_l = posedJoint(sp, pr, .upper_arm_l);
    const el_l = posedJoint(sp, pr, .forearm_l);
    const wr_l = posedJoint(sp, pr, .hand_l);
    const hip_l = posedJoint(sp, pr, .thigh_l);
    const kn_l = posedJoint(sp, pr, .shin_l);
    const an_l = posedJoint(sp, pr, .foot_l);
    const skin_only: vk_stage.LayerFlags = if (is_skin) .{ .skin = .opaque_skin } else layers;
    const centers = [16]Vec3{
        pr.head_center.add(Vec3.init(0, -0.010 * k, 0)), Vec3.init(0, sp.y_clavicle + 0.05 * k, 0.01),   sh_l.mul(0.45).add(wr_l.mul(0.55)),         el_l,
        wr_l,                                            wr_l.add(wr_l.sub(el_l).norm().mul(0.068 * k)), Vec3.init(0, sp.y_bust - 0.04 * k, -0.02),  Vec3.init(0, sp.y_bust + 0.02 * k, 0.02),
        Vec3.init(0, sp.y_waist + 0.02 * k, 0.02),       Vec3.init(0, sp.y_waist, 0),                    Vec3.init(0, sp.y_hip_joint - 0.02 * k, 0), hip_l.mul(0.52).add(kn_l.mul(0.48)),
        kn_l,                                            kn_l.mul(0.52).add(an_l.mul(0.48)),             an_l.add(Vec3.init(0, 0.02 * k, 0.01)),     an_l.add(Vec3.init(0, -0.025 * k, 0.065 * k)),
    };
    const V = struct { y: f32, p: f32, d: f32, f: f32 = 26, m: vk_stage.ViewMode = .toon, s: bool = false, at_o: ?Vec3 = null };
    const base_c = centers[@backingInt(focus)];
    const sets = [16][6]V{
        .{ .{ .y = 0, .p = 2, .d = 0.66, .f = 25 }, .{ .y = 34, .p = 4, .d = 0.66, .f = 25 }, .{ .y = 90, .p = 0, .d = 0.68, .f = 25 }, .{ .y = 26, .p = 3, .d = 0.66, .f = 25, .m = .clay, .s = true }, .{ .y = 34, .p = 4, .d = 0.66, .f = 25, .m = .wire_clay, .s = true }, .{ .y = 34, .p = 4, .d = 0.66, .f = 25, .m = if (is_skin) .zebra else .toon, .s = true } },
        .{ .{ .y = 0, .p = 4, .d = 0.88 }, .{ .y = 38, .p = 8, .d = 0.88 }, .{ .y = 90, .p = 4, .d = 0.88, .at_o = Vec3.init(0, sp.y_clavicle + 0.05 * k, 0) }, .{ .y = 180, .p = 6, .d = 0.90, .at_o = Vec3.init(0, sp.y_clavicle + 0.04 * k, -0.02) }, .{ .y = 32, .p = 22, .d = 0.88, .m = .clay, .s = true }, .{ .y = 146, .p = 10, .d = 0.90, .m = .wire_clay, .s = true } },
        .{ .{ .y = 18, .p = 4, .d = 1.48, .f = 27 }, .{ .y = 90, .p = 4, .d = 1.45, .f = 27 }, .{ .y = 162, .p = 6, .d = 1.45, .f = 27 }, .{ .y = 34, .p = 6, .d = 0.84, .at_o = el_l.mul(0.50).add(wr_l.mul(0.50)) }, .{ .y = 56, .p = 4, .d = 1.45, .f = 27, .m = .clay, .s = true }, .{ .y = 56, .p = 4, .d = 1.45, .f = 27, .m = .wire_clay, .s = true } },
        .{ .{ .y = 14, .p = 4, .d = 0.56 }, .{ .y = 88, .p = 4, .d = 0.56 }, .{ .y = 168, .p = 6, .d = 0.56 }, .{ .y = -54, .p = 4, .d = 0.56 }, .{ .y = 140, .p = 8, .d = 0.56, .m = .clay, .s = true }, .{ .y = 42, .p = 6, .d = 0.56, .m = .wire_clay, .s = true } },
        .{ .{ .y = 22, .p = 10, .d = 0.42, .f = 25 }, .{ .y = 110, .p = 8, .d = 0.42, .f = 25 }, .{ .y = -65, .p = 8, .d = 0.42, .f = 25 }, .{ .y = 175, .p = 10, .d = 0.42, .f = 25 }, .{ .y = 52, .p = 12, .d = 0.42, .f = 25, .m = .clay, .s = true }, .{ .y = 52, .p = 12, .d = 0.42, .f = 25, .m = .wire_clay, .s = true } },
        .{ .{ .y = 22, .p = 14, .d = 0.46, .f = 25 }, .{ .y = 118, .p = 12, .d = 0.46, .f = 25 }, .{ .y = -62, .p = 10, .d = 0.46, .f = 25 }, .{ .y = 168, .p = 14, .d = 0.46, .f = 25 }, .{ .y = 45, .p = 16, .d = 0.46, .f = 25, .m = .clay, .s = true }, .{ .y = 45, .p = 16, .d = 0.46, .f = 25, .m = .wire_clay, .s = true } },
        .{ .{ .y = 180, .p = 4, .d = 1.38, .f = 27 }, .{ .y = 146, .p = 6, .d = 1.38, .f = 27 }, .{ .y = -146, .p = 6, .d = 1.38, .f = 27 }, .{ .y = 156, .p = 12, .d = 0.96, .at_o = Vec3.init(0, sp.y_bust + 0.04 * k, -0.03) }, .{ .y = 152, .p = 5, .d = 1.38, .f = 27, .m = .clay, .s = true }, .{ .y = 152, .p = 5, .d = 1.38, .f = 27, .m = .wire_clay, .s = true } },
        .{ .{ .y = 0, .p = 4, .d = 1.08 }, .{ .y = 36, .p = 6, .d = 1.08 }, .{ .y = 82, .p = 4, .d = 1.08 }, .{ .y = -36, .p = 6, .d = 1.08 }, .{ .y = 28, .p = 8, .d = 1.08, .m = .clay, .s = true }, .{ .y = 28, .p = 8, .d = 1.08, .m = .wire_clay, .s = true } },
        .{ .{ .y = 0, .p = 3, .d = 1.06 }, .{ .y = 34, .p = 4, .d = 1.06 }, .{ .y = 78, .p = 3, .d = 1.06 }, .{ .y = -34, .p = 4, .d = 1.06 }, .{ .y = 26, .p = 4, .d = 1.06, .m = .clay, .s = true }, .{ .y = 26, .p = 4, .d = 1.06, .m = .wire_clay, .s = true } },
        .{ .{ .y = 0, .p = 4, .d = 1.12 }, .{ .y = 90, .p = 4, .d = 1.12 }, .{ .y = 180, .p = 4, .d = 1.12 }, .{ .y = 135, .p = 6, .d = 1.12 }, .{ .y = 42, .p = 6, .d = 1.12, .m = .clay, .s = true }, .{ .y = 42, .p = 6, .d = 1.12, .m = .wire_clay, .s = true } },
        .{ .{ .y = 0, .p = 4, .d = 1.10, .f = 27 }, .{ .y = 90, .p = 2, .d = 1.10, .f = 27 }, .{ .y = 144, .p = 8, .d = 1.10, .f = 27 }, .{ .y = 0, .p = 4, .d = 1.10, .f = 27, .m = .clay, .s = true }, .{ .y = 90, .p = 2, .d = 1.10, .f = 27, .m = .clay, .s = true }, .{ .y = 144, .p = 8, .d = 1.10, .f = 27, .m = .clay, .s = true } },
        .{ .{ .y = 0, .p = 3, .d = 1.28, .f = 27 }, .{ .y = 84, .p = 3, .d = 1.28, .f = 27 }, .{ .y = -60, .p = 3, .d = 1.28, .f = 27 }, .{ .y = 180, .p = 3, .d = 1.28, .f = 27 }, .{ .y = 38, .p = 4, .d = 1.28, .f = 27, .m = .clay, .s = true }, .{ .y = 38, .p = 4, .d = 1.28, .f = 27, .m = .wire_clay, .s = true } },
        .{ .{ .y = 0, .p = 4, .d = 0.68 }, .{ .y = 86, .p = 4, .d = 0.68 }, .{ .y = -68, .p = 4, .d = 0.68 }, .{ .y = 180, .p = 4, .d = 0.68 }, .{ .y = 38, .p = 6, .d = 0.68, .m = .clay, .s = true }, .{ .y = 38, .p = 6, .d = 0.68, .m = .wire_clay, .s = true } },
        .{ .{ .y = 0, .p = 3, .d = 1.18, .f = 27 }, .{ .y = 88, .p = 3, .d = 1.18, .f = 27 }, .{ .y = 180, .p = 3, .d = 1.18, .f = 27 }, .{ .y = -62, .p = 3, .d = 1.18, .f = 27 }, .{ .y = 148, .p = 4, .d = 1.18, .f = 27, .m = .clay, .s = true }, .{ .y = 148, .p = 4, .d = 1.18, .f = 27, .m = .wire_clay, .s = true } },
        .{ .{ .y = 86, .p = 8, .d = 0.50 }, .{ .y = -82, .p = 8, .d = 0.50 }, .{ .y = 180, .p = 6, .d = 0.52, .at_o = an_l.add(Vec3.init(0, 0.03 * k, -0.01)) }, .{ .y = 18, .p = 12, .d = 0.50, .at_o = an_l.add(Vec3.init(0, 0.02 * k, 0.03)) }, .{ .y = 135, .p = 10, .d = 0.50, .m = .clay, .s = true }, .{ .y = 52, .p = 12, .d = 0.50, .m = .wire_clay, .s = true } },
        .{ .{ .y = 90, .p = 8, .d = 0.65 }, .{ .y = -86, .p = 8, .d = 0.65 }, .{ .y = 22, .p = 34, .d = 0.64 }, .{ .y = 18, .p = -64, .d = 0.64 }, .{ .y = 52, .p = 18, .d = 0.64, .m = .clay, .s = true }, .{ .y = 52, .p = 18, .d = 0.64, .m = .wire_clay, .s = true } },
    };
    var out: [6]CamSpec = undefined;
    for (sets[@backingInt(focus)], 0..) |v, i| out[i] = .{ .at = v.at_o orelse base_c, .yaw = v.y, .pitch = v.p, .dist = v.d * k, .fov = v.f, .mode = v.m, .layers = if (v.s) skin_only else layers, .outline = if (v.m == .toon) outline else 0.0 };
    return out;
}

fn saveFinalImage(gpa: std.mem.Allocator, io: std.Io, stage: *vk_stage.OffscreenStage, out_path: []const u8, rgb: []const u8, w: u32, h: u32, ref_path: ?[]const u8, fast_img: bool) !void {
    vk_stage.ensureParentDir(io, out_path);
    if (ref_path) |rp| if (ref_stitch.loadImageRgb(gpa, rp)) |ref_img_val| {
        var ref_img = ref_img_val;
        defer ref_img.deinit();
        var combined = try ref_stitch.stitchSideBySide(gpa, &ref_img, rgb, w, h);
        defer combined.deinit();
        return if (fast_img) ref_stitch.writeFastPng(gpa, io, out_path, combined.rgb, combined.w, combined.h) else stage.saveRgbPng(io, out_path, combined.rgb, combined.w, combined.h);
    };
    if (fast_img) try ref_stitch.writeFastPng(gpa, io, out_path, rgb, w, h) else try stage.saveRgbPng(io, out_path, rgb, w, h);
}

fn renderCams6(gpa: std.mem.Allocator, io: std.Io, comp: *const compiler.CompiledMesh, W: u32, H: u32, cams: [6]CamSpec, pr: pose_mod.PoseResult, bg: [3]f32, out_path: []const u8, ref_path: ?[]const u8, fast_img: bool) !void {
    const pw: u32 = W / 3;
    const ph: u32 = H / 2;
    var stage = try vk_stage.OffscreenStage.init(gpa, comp, W, H);
    defer stage.deinit();
    var panels: [6]Panel = undefined;
    for (cams, 0..) |cm, i| panels[i] = vk_stage.camToPanel(cm, @intCast((i % 3) * pw), @intCast((i / 3) * ph), pw, ph);
    const rgb = try stage.renderSheet(W, H, &panels, pr.head_fwd, pr.head_right, pr.head_up, bg);
    defer gpa.free(rgb);
    vk_stage.drawGridLines(rgb, W, H, 3, 2, .{ 75, 84, 98 });
    try saveFinalImage(gpa, io, &stage, out_path, rgb, W, H, ref_path, fast_img);
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    const t_all = std.Io.Clock.awake.now(io);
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
    var quick = false;
    var fast_img = false;
    var rebuild_snap = false;
    var lod: u32 = 1;
    var ov: params_mod.CliOverrides = .{};

    var args = try init.minimal.args.iterateAllocator(gpa);
    defer args.deinit();
    _ = args.next();
    while (args.next()) |a| {
        if (jobs.argVal(a, "--dll=")) |v| dll_path = v else if (jobs.argVal(a, "--part=")) |v| part_str = v else if (jobs.argVal(a, "--focus=")) |v| focus_region = parseFocusRegion(v) else if (jobs.argVal(a, "--preset=")) |v| preset_id = params_mod.PresetId.parseCli(v) else if (jobs.argVal(a, "--out=")) |v| out_override = v else if (jobs.argVal(a, "--ref=")) |v| ref_path = v else if (jobs.argVal(a, "--snap-dir=")) |v| snap_dir = v else if (std.mem.eql(u8, a, "--quick")) quick = true else if (std.mem.eql(u8, a, "--fast-img")) fast_img = true else if (std.mem.eql(u8, a, "--rebuild-snap")) rebuild_snap = true else if (jobs.argVal(a, "--lod=")) |v| lod = std.fmt.parseInt(u32, v, 10) catch 1 else if (ov.parseFlag(a)) {} else if (std.mem.eql(u8, a, "apose")) pose_kind = .a_pose else if (std.mem.eql(u8, a, "contrapposto")) pose_kind = .contrapposto else if (params_mod.PresetId.parseCli(a)) |pid| preset_id = pid;
    }

    const kind = abi.parsePartKind(part_str orelse return error.MissingPartArg) orelse return error.InvalidPartArg;
    const is_bone = abi.isBonePart(kind);
    const is_musc = abi.isMusclePart(kind);
    var p = params_mod.AnatomyParams.fromPreset(preset_id orelse if (is_bone or kind == .fat) .real_female else if (is_musc or kind == .veins) .real_male else .anime_teen);
    const pk: pose_mod.PoseKind = pose_kind orelse if (is_bone or is_musc or kind == .fat or kind == .veins) .a_pose else .contrapposto;
    ov.apply(&p);
    const sp = ansur.deriveFromParams(p);
    var out_buf: [256]u8 = undefined;
    const out_path = out_override orelse try std.fmt.bufPrint(&out_buf, "zig-out/studio/part_{s}.png", .{@tagName(kind)});

    var dyn = try ref_stitch.SharedLib.open(gpa, dll_path orelse return error.MissingDllArg);
    defer dyn.close();
    const build_fn = dyn.lookup(abi.BuildPartFn, "studio_part_build") orelse return error.MissingPluginSymbol;

    const W: u32 = if (fast_img) 960 else 1800;
    const H: u32 = if (fast_img) 640 else 1200;
    var wrap_ms: f32 = 0;
    var max_pen_mm: f32 = 0;
    var exposed_bone: usize = 0;
    var exposed_muscle: usize = 0;
    var worst_poke_y: f32 = 0;

    if (is_bone) {
        const t_p = jobs.nowTime(io);
        var dummy = qm.QuadMesh.init(gpa);
        defer dummy.deinit();
        const pr = pose_mod.applyPose(&dummy, sp, pk);
        var em = EmitCtx.init(gpa);
        defer em.deinit();
        _ = try invokePlugin(build_fn, kind, p, pk, pr, null, null, &em);
        const plugin_ms = jobs.elapsedMs(io, t_p);

        const t_c = jobs.nowTime(io);
        var comp = try compiler.compileLayered(gpa, &em.mesh, &qm.QuadMesh.empty, &qm.QuadMesh.empty, &qm.QuadMesh.empty, &qm.QuadMesh.empty, sp, pr, false);
        defer comp.deinit();
        const compile_ms = jobs.elapsedMs(io, t_c);

        const t_r = jobs.nowTime(io);
        const b_lay: vk_stage.LayerFlags = .{ .bone = true, .skin = .none };
        const cams: [6]CamSpec = if (focus_region) |fr| buildFocusCams(fr, sp, pr, b_lay, 0.30, false) else vk_stage.boneInspectCams(sp, switch (kind) {
            .bone_skull => .skull,
            .bone_thorax => .thorax,
            .bone_pelvis => .pelvis,
            .bone_arm => .arm,
            .skeleton => .all,
            else => .leg,
        }, b_lay, 0.30);
        try renderCams6(gpa, io, &comp, W, H, cams, pr, .{ 0.11, 0.13, 0.16 }, out_path, ref_path, fast_img);
        std.debug.print("{{\"part\":\"{s}\",\"preset\":\"{s}\",\"verts\":{d},\"quads\":{d},\"plugin_ms\":{d:.1},\"compile_ms\":{d:.1},\"render_ms\":{d:.1},\"total_ms\":{d:.1},\"out\":\"{s}\"}}\n", .{ @tagName(kind), @tagName(p.preset), em.mesh.verts.items.len, em.mesh.quads.items.len, plugin_ms, compile_ms, jobs.elapsedMs(io, t_r), jobs.elapsedMs(io, t_all), out_path });
        return;
    }

    if (is_musc) {
        var bres = try loadPartSnap(snap_cache.BonesSnapshot, gpa, io, snap_dir, "bones", snap_cache.computeBonesKey(io, p, pk), p, pk, rebuild_snap);
        defer bres.snap.deinit();
        var bctx: HostBvhCtx = .{ .gpa = gpa, .bone_snapper = &bres.snap.bone_snapper };
        const t_p = jobs.nowTime(io);
        var em_base = EmitCtx.init(gpa);
        defer em_base.deinit();
        const part_res = try invokePlugin(build_fn, kind, p, pk, bres.snap.pose, &bres.snap.anchors, &bctx, &em_base);
        var em_v: [2]EmitCtx = .{ EmitCtx.init(gpa), EmitCtx.init(gpa) };
        defer for (&em_v) |*ev| ev.deinit();
        var v_res: [2]abi.AbiPartResult = .{ .{}, .{} };
        const v_masses = [2]f32{ 0.55, 1.55 };
        if (!quick) for (v_masses, 0..) |vm, vi| {
            var pv = p;
            pv.muscle.mass = vm;
            v_res[vi] = try invokePlugin(build_fn, kind, pv, pk, bres.snap.pose, &bres.snap.anchors, &bctx, &em_v[vi]);
        };
        const plugin_ms = jobs.elapsedMs(io, t_p);

        const t_c = jobs.nowTime(io);
        var comp_base = try compiler.compileLayered(gpa, &bres.snap.bones_mesh, &em_base.mesh, &qm.QuadMesh.empty, &qm.QuadMesh.empty, &qm.QuadMesh.empty, sp, bres.snap.pose, false);
        defer comp_base.deinit();
        const compile_ms = jobs.elapsedMs(io, t_c);

        const t_r = jobs.nowTime(io);
        const m_lay: vk_stage.LayerFlags = .{ .bone = true, .muscle = true, .skin = .none };
        var cams: [6]CamSpec = if (focus_region) |fr| buildFocusCams(fr, sp, bres.snap.pose, m_lay, 0.28, false) else vk_stage.muscleInspectCams(sp, switch (kind) {
            .muscle_head_neck => .head_neck,
            .muscle_torso_front => .torso_front,
            .muscle_torso_back => .torso_back,
            .muscle_arm => .arm,
            else => .leg,
        }, m_lay, 0.30);

        if (quick) {
            cams[4].mode = .clay;
            cams[5].mode = .wire_clay;
            try renderCams6(gpa, io, &comp_base, W, H, cams, bres.snap.pose, .{ 0.11, 0.13, 0.16 }, out_path, ref_path, fast_img);
        } else {
            if (focus_region != null) {
                cams[4].mode = .toon;
                cams[5].mode = .toon;
            }
            var cms: [2]compiler.CompiledMesh = undefined;
            for (v_masses, 0..) |vm, vi| {
                errdefer for (cms[0..vi]) |*c| c.deinit();
                var spv = sp;
                spv.muscle_mass = vm;
                cms[vi] = try compiler.compileLayered(gpa, &bres.snap.bones_mesh, &em_v[vi].mesh, &qm.QuadMesh.empty, &qm.QuadMesh.empty, &qm.QuadMesh.empty, spv, bres.snap.pose, false);
            }
            defer for (&cms) |*c| c.deinit();
            var stage = try vk_stage.OffscreenStage.init(gpa, &comp_base, W, H);
            defer stage.deinit();
            const out_rgb = try stage.renderVariantGrid6(W, H, cams, .{ .{ 0.11, 0.13, 0.16 }, .{ 0.10, 0.12, 0.16 }, .{ 0.12, 0.13, 0.16 } }, bres.snap.pose.head_fwd, bres.snap.pose.head_right, bres.snap.pose.head_up, &cms[0], &cms[1]);
            defer gpa.free(out_rgb);
            try saveFinalImage(gpa, io, &stage, out_path, out_rgb, W, H, ref_path, fast_img);
        }
        std.debug.print("{{\"part\":\"{s}\",\"preset\":\"{s}\",\"snap_hit\":{},\"snap_ms\":{d:.1},\"plugin_ms\":{d:.1},\"compile_ms\":{d:.1},\"render_ms\":{d:.1},\"total_ms\":{d:.1},\"muscles\":{d},\"mean_gap_mm\":{d:.3},\"max_gap_mm\":{d:.3},\"worst\":\"{s}\",\"atr_max_gap_mm\":{d:.3},\"hyp_max_gap_mm\":{d:.3},\"out\":\"{s}\"}}\n", .{ @tagName(kind), @tagName(p.preset), bres.hit, bres.ms, plugin_ms, compile_ms, jobs.elapsedMs(io, t_r), jobs.elapsedMs(io, t_all), part_res.part_count, part_res.mean_gap_mm, part_res.max_gap_mm, part_res.worst_name[0..part_res.worst_name_len], v_res[0].max_gap_mm, v_res[1].max_gap_mm, out_path });
        return;
    }

    var ares = try loadPartSnap(snap_cache.AnatomySnapshot, gpa, io, snap_dir, "anatomy", snap_cache.computeAnatomyKey(io, p, pk), p, pk, rebuild_snap);
    defer ares.snap.deinit();
    const asnap = &ares.snap;

    var bctx: HostBvhCtx = .{ .gpa = gpa, .surface_snapper = &asnap.surface_snapper };
    var em = EmitCtx.init(gpa);
    defer em.deinit();
    const t_p = jobs.nowTime(io);
    const part_res = try invokePlugin(build_fn, kind, p, pk, asnap.pose, &asnap.anchors, &bctx, &em);
    const plugin_ms = jobs.elapsedMs(io, t_p);

    var fat_mesh = qm.QuadMesh.init(gpa);
    defer fat_mesh.deinit();
    var vessel_mesh = qm.QuadMesh.init(gpa);
    defer vessel_mesh.deinit();
    var skin_mesh = qm.QuadMesh.init(gpa);
    defer skin_mesh.deinit();
    var pr_use = asnap.pose;

    switch (kind) {
        .fat => try em.scene.meshLayers(&fat_mesh, .{ .bone = false, .muscle = false, .fat = true, .vessel = false }, false),
        .veins => try em.scene.meshLayers(&vessel_mesh, .{ .bone = false, .muscle = false, .fat = false, .vessel = true }, false),
        .hair => {
            try skin_mesh.appendMesh(&asnap.skin_lod1);
            var sm_hair = try subdiv.subdivide(gpa, &em.mesh, 1);
            defer sm_hair.deinit();
            try skin_mesh.appendPosed(&sm_hair, asnap.pose.skin_mats[@backingInt(spec.Bone.head)], asnap.pose.y_shift);
        },
        .skin => {
            const t_w = jobs.nowTime(io);
            const sub_lv: u32 = if (lod <= 1) 1 else 2;
            var sm = try subdiv.subdivide(gpa, &em.mesh, sub_lv);
            defer sm.deinit();
            pr_use = pose_mod.applyPose(&sm, sp, pk);
            var anat_tmp = sys.AnatomyScene.init(gpa);
            defer anat_tmp.deinit();
            try anat_tmp.strands.appendSlice(gpa, asnap.bone_strands.items);
            var grid = try anat_tmp.buildTissueGrid(true);
            defer grid.deinit();
            const ws = try skin_wrap.shrinkWrapToAnatomyEx(gpa, &sm, &asnap.bones_mesh, &asnap.muscles_mesh, &qm.QuadMesh.empty, &grid, sp, .{ .prebuilt_bvh = &asnap.surface_snapper.bvh, .bvh_gen = 1, .gpu_hook = null, .full_audit = (sub_lv >= 2), .substeps = if (sub_lv <= 1) 8 else 16, .polish_rounds = if (sub_lv <= 1) 2 else 4 });
            max_pen_mm = ws.max_penetration_mm;
            exposed_bone = ws.exposed_bone_verts;
            exposed_muscle = ws.exposed_muscle_verts;
            worst_poke_y = ws.worst_poke_y;
            try skin_mesh.appendMesh(&sm);
            wrap_ms = jobs.elapsedMs(io, t_w);
        },
        else => unreachable,
    }

    const t_c = jobs.nowTime(io);
    var comp = try compiler.compileLayered(gpa, if (kind == .hair) &qm.QuadMesh.empty else &asnap.bones_mesh, if (kind == .hair) &qm.QuadMesh.empty else &asnap.muscles_mesh, &fat_mesh, &vessel_mesh, if (kind == .fat or kind == .veins) &asnap.skin_lod1 else &skin_mesh, sp, pr_use, false);
    defer comp.deinit();
    const compile_ms = jobs.elapsedMs(io, t_c);

    const t_r = jobs.nowTime(io);
    const mid = Vec3.init(0, sp.height * 0.51, 0);
    const hc = pr_use.head_center;
    const js = sp.joints();
    const arm_m = js[@backingInt(spec.Bone.forearm_l)].mul(0.45).add(js[@backingInt(spec.Bone.hand_l)].mul(0.55));
    const fl: vk_stage.LayerFlags = switch (kind) {
        .fat => .{ .bone = true, .muscle = true, .fat = true, .skin = .none },
        .veins => .{ .bone = true, .muscle = true, .vessel = true, .skin = .none },
        else => .{ .skin = .opaque_skin },
    };
    const cams: [6]CamSpec = if (focus_region) |fr|
        buildFocusCams(fr, sp, pr_use, fl, if (kind == .skin or kind == .hair) 0.85 else 0.30, kind == .skin or kind == .hair)
    else switch (kind) {
        .fat => blk: {
            var c = vk_stage.packCams(6, .{ .{ .at = mid, .y = 0, .p = 2, .d = 3.55, .f = 28 }, .{ .at = mid, .y = 36, .p = 4, .d = 3.55, .f = 28 }, .{ .at = mid, .y = 180, .p = 2, .d = 3.55, .f = 28 }, .{ .at = mid, .y = 90, .p = 2, .d = 3.55, .f = 28 }, .{ .at = Vec3.init(0, sp.y_waist + 0.05, 0), .y = 32, .p = 5, .d = 1.65, .f = 27 }, .{ .at = Vec3.init(0, sp.y_hip_wide + 0.05, 0), .y = 148, .p = 5, .d = 1.65, .f = 27 } }, fl, 0.30);
            c[4].layers = .{ .bone = true, .muscle = true, .fat = true, .skin = .xray_glass, .xray_alpha = 0.65 };
            c[5].layers = .{ .bone = true, .muscle = true, .fat = true, .skin = .split_ecorche };
            break :blk c;
        },
        .veins => blk: {
            var c = vk_stage.packCams(6, .{ .{ .at = mid, .y = 0, .p = 2, .d = 3.55, .f = 28 }, .{ .at = arm_m, .y = 30, .p = 6, .d = 0.92, .f = 26 }, .{ .at = Vec3.init(0, sp.y_knee - 0.04, 0.02), .y = 34, .p = 4, .d = 2.15, .f = 27 }, .{ .at = Vec3.init(0, sp.y_chin - 0.01, 0.01), .y = 45, .p = 4, .d = 0.72, .f = 26 }, .{ .at = mid, .y = 180, .p = 2, .d = 3.55, .f = 28 }, .{ .at = arm_m, .y = 30, .p = 6, .d = 0.92, .f = 26 } }, fl, 0.30);
            c[5].layers = .{ .bone = true, .muscle = true, .vessel = true, .skin = .xray_glass, .xray_alpha = 0.58 };
            break :blk c;
        },
        .hair => blk: {
            var c = vk_stage.packCams(6, .{ .{ .at = hc, .y = 0, .p = 2, .d = 0.78, .f = 26 }, .{ .at = hc, .y = 38, .p = 5, .d = 0.78, .f = 26 }, .{ .at = hc, .y = -38, .p = 5, .d = 0.78, .f = 26 }, .{ .at = hc, .y = 90, .p = 2, .d = 0.80, .f = 26 }, .{ .at = hc, .y = 180, .p = 4, .d = 0.80, .f = 26 }, .{ .at = hc, .y = 34, .p = 6, .d = 0.78, .f = 26 } }, fl, 0.85);
            c[5].mode = .wire_clay;
            c[5].outline = 0;
            break :blk c;
        },
        else => blk: {
            var c = vk_stage.packCams(6, .{ .{ .at = mid, .y = 0, .p = 2, .d = 3.55, .f = 28 }, .{ .at = mid, .y = 35, .p = 4, .d = 3.55, .f = 28 }, .{ .at = mid, .y = 90, .p = 2, .d = 3.55, .f = 28 }, .{ .at = mid, .y = 180, .p = 2, .d = 3.55, .f = 28 }, .{ .at = mid, .y = 30, .p = 4, .d = 3.55, .f = 28 }, .{ .at = mid, .y = 30, .p = 4, .d = 3.55, .f = 28 } }, .{ .bone = true, .muscle = true, .skin = .opaque_skin }, 0.85);
            c[4].mode = .clay;
            c[5].mode = .wire_clay;
            for ([2]usize{ 4, 5 }) |ci| {
                c[ci].layers = fl;
                c[ci].outline = 0;
            }
            break :blk c;
        },
    };
    try renderCams6(gpa, io, &comp, W, H, cams, pr_use, .{ 0.12, 0.14, 0.18 }, out_path, ref_path, fast_img);
    std.debug.print("{{\"part\":\"{s}\",\"preset\":\"{s}\",\"lod\":{d},\"snap_hit\":{},\"snap_ms\":{d:.1},\"plugin_ms\":{d:.1},\"wrap_ms\":{d:.1},\"compile_ms\":{d:.1},\"render_ms\":{d:.1},\"total_ms\":{d:.1},\"items\":{d},\"non_manifold\":{d},\"degen\":{d},\"max_pen_mm\":{d:.3},\"exposed_bone\":{d},\"exposed_muscle\":{d},\"worst_poke_y\":{d:.3},\"out\":\"{s}\"}}\n", .{ @tagName(kind), @tagName(p.preset), lod, ares.hit, ares.ms, plugin_ms, wrap_ms, compile_ms, jobs.elapsedMs(io, t_r), jobs.elapsedMs(io, t_all), part_res.part_count, part_res.non_manifold_edges, part_res.degenerate_quads, max_pen_mm, exposed_bone, exposed_muscle, worst_poke_y, out_path });
}
