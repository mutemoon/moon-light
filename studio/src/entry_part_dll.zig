//! Ultra-Fast Single-Part Hot-Reloadable Micro-DLL Entry (`studio/src/entry_part_dll.zig`).
//! Compiled with `-Dpart=<name>` and `ui_kit = core/math_only_kit.zig`:
//!   - ZERO Vulkan, ZERO `c.h`, ZERO Win32, ZERO shaders, ZERO UI, ZERO other 14 parts!
//!   - Uses `comptime switch (build_options.part)` so Zig's lazy Sema compiles ONLY 1 part file (~1.0s)!
//!   - All BVH construction & queries execute inside the ReleaseFast Host (`studio-runner.exe`) via `HostBvhApi`!
const std = @import("std");
const build_options = @import("part_options");
const math = @import("ui_kit").math;
const spec = @import("core/spec.zig");
const ansur = @import("core/ansur2.zig");
const qm = @import("core/quadmesh.zig");
const pose_mod = @import("anatomy/pose.zig");
const sys = @import("anatomy/system.zig");
const ba = @import("anatomy/anchors.zig");
const abi = @import("pipeline/plugin_abi.zig");

const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const PartKind = abi.PartKind;
const TARGET_PART: PartKind = PartKind.parse(build_options.part) orelse @compileError("Unknown -Dpart=" ++ build_options.part);

fn stampPart(mesh: *qm.QuadMesh, start_v: usize, part: spec.AnatPart) void {
    const pid: u8 = @intFromEnum(part);
    for (mesh.verts.items[start_v..]) |*v| {
        v.bones[0] = pid;
        v.bones[1] = pid;
    }
}

fn emitQuadMesh(gpa: std.mem.Allocator, req: *const abi.AbiPartRequest, mesh: *const qm.QuadMesh) !void {
    const nv = mesh.verts.items.len;
    const nq = mesh.quads.items.len;
    if (nv == 0 or nq == 0) return;
    const av = try gpa.alloc(abi.AbiVertex, nv);
    defer gpa.free(av);
    for (mesh.verts.items, 0..) |v, i| av[i] = abi.AbiVertex.from(v);
    const aq = try gpa.alloc(abi.AbiQuad, nq);
    defer gpa.free(aq);
    for (mesh.quads.items, 0..) |q, i| aq[i] = abi.AbiQuad.from(q);
    if (req.emit_api.emit_mesh(req.emit_ctx, av.ptr, nv, aq.ptr, nq) != 0) return error.HostEmitFailed;
}

fn emitSceneStrands(gpa: std.mem.Allocator, req: *const abi.AbiPartRequest, scene: *const sys.AnatomyScene) !void {
    const ns = scene.strands.items.len;
    if (ns == 0) return;
    const as = try gpa.alloc(abi.AbiStrand, ns);
    defer gpa.free(as);
    for (scene.strands.items, 0..) |st, i| as[i] = abi.AbiStrand.from(st);
    if (req.emit_api.emit_strands(req.emit_ctx, as.ptr, ns) != 0) return error.HostEmitFailed;
}

fn makeAtlas(sp: spec.CharSpec, req: *const abi.AbiPartRequest) ansur.LandmarkAtlas {
    if (req.has_pose_mats != 0) {
        var pr: pose_mod.PoseResult = .{
            .skin_mats = undefined,
            .head_center = Vec3.init(0, sp.headCenterY(), 0),
            .head_fwd = Vec3.init(0, 0, 1),
            .head_right = Vec3.init(1, 0, 0),
            .head_up = Vec3.init(0, 1, 0),
            .y_shift = req.pose_y_shift,
            .foot_height_diff_mm = 0,
        };
        for (0..spec.bone_count) |bi| {
            pr.skin_mats[bi] = .{ .m = req.pose_mats[bi] };
        }
        return ansur.LandmarkAtlas.init(sp, pr, req.pose_y_shift);
    }
    var dummy = qm.QuadMesh.init(std.heap.c_allocator);
    defer dummy.deinit();
    const pk: pose_mod.PoseKind = @enumFromInt(req.params.pose_kind);
    const pr = pose_mod.applyPose(&dummy, sp, pk);
    return ansur.LandmarkAtlas.init(sp, pr, 0.0);
}

fn unpackAnchors(atlas: *const ansur.LandmarkAtlas, req: *const abi.AbiPartRequest) ba.OsteoAnchors {
    const expected = abi.countVec3Floats(ba.OsteoAnchors);
    if (req.anchors_ptr) |ptr| {
        if (req.anchors_len == expected) {
            var anc: ba.OsteoAnchors = undefined;
            var cur: usize = 0;
            abi.unpackVec3Struct(ba.OsteoAnchors, ptr[0..expected], &anc, &cur);
            return anc;
        }
    }
    return ba.OsteoAnchors.initFallback(atlas);
}

fn runBuild(req: *const abi.AbiPartRequest, out: *abi.AbiPartResult) !void {
    const gpa = std.heap.c_allocator;
    const p = req.params.toAnatomyParams();
    const sp = ansur.deriveFromParams(p);
    const atlas = makeAtlas(sp, req);

    var mesh = qm.QuadMesh.init(gpa);
    defer mesh.deinit();
    var scene = sys.AnatomyScene.init(gpa);
    defer scene.deinit();

    switch (TARGET_PART) {
        .bone_skull => {
            const mod = @import("anatomy/bones/skull.zig");
            try mod.build(&mesh, &scene, &atlas, null);
            stampPart(&mesh, 0, .head_neck);
            out.part_count = @intCast(scene.strands.items.len);
        },
        .bone_thorax => {
            const mod = @import("anatomy/bones/thorax.zig");
            try mod.build(&mesh, &scene, &atlas, null);
            out.part_count = @intCast(scene.strands.items.len);
        },
        .bone_pelvis => {
            const mod = @import("anatomy/bones/pelvis.zig");
            try mod.build(&mesh, &scene, &atlas, null);
            stampPart(&mesh, 0, .torso);
            out.part_count = @intCast(scene.strands.items.len);
        },
        .bone_arm => {
            const mod = @import("anatomy/bones/arm.zig");
            try mod.build(&mesh, &scene, &atlas, null);
            out.part_count = @intCast(scene.strands.items.len);
        },
        .skeleton => {
            const mod = @import("anatomy/bones/mod.zig");
            try mod.buildDetailedSkeleton(&mesh, &scene, &atlas, .all, null);
            out.part_count = @intCast(scene.strands.items.len);
        },
        .bone_leg => {
            const mod = @import("anatomy/bones/leg.zig");
            try mod.build(&mesh, &scene, &atlas, null);
            out.part_count = @intCast(scene.strands.items.len);
        },
        .muscle_head_neck, .muscle_torso_front, .muscle_torso_back, .muscle_arm, .muscle_leg => {
            const ms = @import("anatomy/muscles/sculpt.zig");
            const anc = unpackAnchors(&atlas, req);
            const bvh_api = req.bvh_api orelse return error.MissingHostBvhApi;
            var snapper = ba.BoneCortexSnapper.initHost(gpa, bvh_api, req.bvh_ctx);
            defer snapper.deinit();
            var audit: ba.AttachmentAudit = .{};
            var mb: ms.MuscleBuilder = .{
                .mesh = &mesh,
                .scene = &scene,
                .atlas = &atlas,
                .anchors = &anc,
                .snapper = &snapper,
                .audit = &audit,
                .region = switch (TARGET_PART) {
                    .muscle_head_neck => .head_neck,
                    .muscle_torso_front => .torso_front,
                    .muscle_torso_back => .torso_back,
                    .muscle_arm => .arm,
                    .muscle_leg => .leg,
                    else => unreachable,
                },
            };
            switch (TARGET_PART) {
                .muscle_head_neck => try @import("anatomy/muscles/head_neck.zig").build(&mb),
                .muscle_torso_front => try @import("anatomy/muscles/torso_front.zig").build(&mb),
                .muscle_torso_back => try @import("anatomy/muscles/torso_back.zig").build(&mb),
                .muscle_arm => try @import("anatomy/muscles/arm.zig").build(&mb),
                .muscle_leg => try @import("anatomy/muscles/leg.zig").build(&mb),
                else => unreachable,
            }
            out.part_count = @intCast(mb.muscle_count);
            out.attach_samples = @intCast(audit.sample_count);
            out.mean_gap_mm = audit.meanGapMm();
            out.max_gap_mm = audit.max_gap_mm;
            out.achilles_w_mm = audit.tendons.achilles_w_mm;
            out.patellar_w_mm = audit.tendons.patellar_w_mm;
            out.biceps_distal_w_mm = audit.tendons.biceps_distal_w_mm;
            out.wrist_flexor_w_mm = audit.tendons.wrist_flexor_w_mm;
            const wn = audit.worst_muscle;
            const nl = @min(wn.len, out.worst_name.len);
            @memcpy(out.worst_name[0..nl], wn[0..nl]);
            out.worst_name_len = @intCast(nl);
        },
        .fat => {
            const fat_mod = @import("anatomy/tissues/fat.zig");
            const anc = unpackAnchors(&atlas, req);
            var surf = if (req.bvh_api) |api| ba.TissueSurfaceSnapper.initHost(gpa, api, req.bvh_ctx) else null;
            try fat_mod.build(&scene, &atlas, &anc, if (surf) |*s| s else null, null);
            var visible_fat: u32 = 0;
            for (scene.strands.items) |st| if (st.visible and st.layer == .fat) {
                visible_fat += 1;
            };
            out.part_count = visible_fat;
        },
        .veins => {
            const veins_mod = @import("anatomy/tissues/veins.zig");
            const anc = unpackAnchors(&atlas, req);
            try veins_mod.build(&scene, &atlas, &anc);
            out.part_count = @intCast(scene.strands.items.len);
        },
        .skin => {
            const body_mod = @import("skin/body.zig");
            const head_mod = @import("skin/head.zig");
            const bres = try body_mod.buildBody(&mesh, sp);
            try head_mod.buildHead(&mesh, sp, bres.neck_ring);
            const man = try mesh.verifyManifold();
            out.part_count = @intCast(man.quads);
            out.non_manifold_edges = @intCast(man.non_manifold_edges);
            out.degenerate_quads = @intCast(man.degenerate_quads);
        },
        .hair => {
            const hair_mod = @import("skin/hair.zig");
            try hair_mod.buildHair(&mesh, sp);
            out.part_count = @intCast(mesh.quads.items.len);
        },
    }

    try emitQuadMesh(gpa, req, &mesh);
    try emitSceneStrands(gpa, req, &scene);
}

export fn studio_part_build(req: *const abi.AbiPartRequest, out: *abi.AbiPartResult) callconv(.c) i32 {
    out.* = .{};
    if (req.abi_version != abi.ABI_VERSION) return -2;
    if (req.part_kind != @intFromEnum(TARGET_PART)) return -3;
    runBuild(req, out) catch return -1;
    return 0;
}
