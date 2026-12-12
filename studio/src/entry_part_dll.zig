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
const PartKind = abi.PartKind;
const TARGET_PART: PartKind = abi.parsePartKind(build_options.part) orelse @compileError("Unknown -Dpart=" ++ build_options.part);

fn stampPart(mesh: *qm.QuadMesh, part: spec.AnatPart) void {
    const pid: u8 = @backingInt(part);
    for (mesh.verts.items) |*v| {
        v.bones[0] = pid;
        v.bones[1] = pid;
    }
}

fn emitSlice(comptime AbiT: type, src: anytype, gpa: std.mem.Allocator, ctx: ?*anyopaque, cb: anytype) !void {
    if (src.len == 0) return;
    const buf = try convertSlice(AbiT, src, gpa);
    defer gpa.free(buf);
    if (cb(ctx, buf.ptr, src.len) != 0) return error.HostEmitFailed;
}
fn convertSlice(comptime AbiT: type, src: anytype, gpa: std.mem.Allocator) ![]AbiT {
    const buf = try gpa.alloc(AbiT, src.len);
    for (src, 0..) |item, i| buf[i] = AbiT.from(item);
    return buf;
}

fn makeAtlas(sp: spec.CharSpec, req: *const abi.AbiPartRequest) ansur.LandmarkAtlas {
    if (req.has_pose_mats != 0) {
        var pr: pose_mod.PoseResult = .{ .skin_mats = undefined, .head_center = Vec3.init(0, sp.headCenterY(), 0), .head_fwd = Vec3.init(0, 0, 1), .head_right = Vec3.init(1, 0, 0), .head_up = Vec3.init(0, 1, 0), .y_shift = req.pose_y_shift, .foot_height_diff_mm = 0 };
        for (0..spec.bone_count) |bi| pr.skin_mats[bi] = .{ .m = req.pose_mats[bi] };
        return ansur.LandmarkAtlas.init(sp, pr, req.pose_y_shift);
    }
    var dummy = qm.QuadMesh.init(std.heap.c_allocator);
    defer dummy.deinit();
    const pr = pose_mod.applyPose(&dummy, sp, @fromBackingInt(@intCast(req.params.pose_kind)));
    return ansur.LandmarkAtlas.init(sp, pr, 0.0);
}

fn unpackAnchors(atlas: *const ansur.LandmarkAtlas, req: *const abi.AbiPartRequest) ba.OsteoAnchors {
    const expected = abi.countVec3Floats(ba.OsteoAnchors);
    if (req.anchors_ptr) |ptr| if (req.anchors_len == expected) {
        var anc: ba.OsteoAnchors = undefined;
        var cur: usize = 0;
        abi.unpackVec3Struct(ba.OsteoAnchors, ptr[0..expected], &anc, &cur);
        return anc;
    };
    return ba.OsteoAnchors.initFallback(atlas);
}

fn runBuild(req: *const abi.AbiPartRequest, out: *abi.AbiPartResult) !void {
    const gpa = std.heap.c_allocator;
    const sp = ansur.deriveFromParams(req.params.toAnatomyParams());
    const atlas = makeAtlas(sp, req);
    var mesh = qm.QuadMesh.init(gpa);
    defer mesh.deinit();
    var scene = sys.AnatomyScene.init(gpa);
    defer scene.deinit();

    switch (TARGET_PART) {
        .bone_skull, .bone_thorax, .bone_pelvis, .bone_arm, .bone_leg, .skeleton => {
            switch (TARGET_PART) {
                .bone_skull => {
                    try @import("anatomy/bones/skull.zig").build(&mesh, &scene, &atlas, null);
                    stampPart(&mesh, .head_neck);
                },
                .bone_thorax => try @import("anatomy/bones/thorax.zig").build(&mesh, &scene, &atlas, null),
                .bone_pelvis => {
                    try @import("anatomy/bones/pelvis.zig").build(&mesh, &scene, &atlas, null);
                    stampPart(&mesh, .torso);
                },
                .bone_arm => try @import("anatomy/bones/arm.zig").build(&mesh, &scene, &atlas, null),
                .bone_leg => try @import("anatomy/bones/leg.zig").build(&mesh, &scene, &atlas, null),
                .skeleton => try @import("anatomy/bones/mod.zig").buildDetailedSkeleton(&mesh, &scene, &atlas, .all, null),
                else => unreachable,
            }
            out.part_count = @intCast(scene.strands.items.len);
        },
        .muscle_head_neck, .muscle_torso_front, .muscle_torso_back, .muscle_arm, .muscle_leg => {
            const ms = @import("anatomy/muscles/sculpt.zig");
            const anc = unpackAnchors(&atlas, req);
            var snapper = ba.BoneCortexSnapper.initHost(gpa, req.bvh_api orelse return error.MissingHostBvhApi, req.bvh_ctx);
            defer snapper.deinit();
            var audit: ba.AttachmentAudit = .{};
            const region: ms.MuscleRegion = switch (TARGET_PART) {
                .muscle_head_neck => .head_neck,
                .muscle_torso_front => .torso_front,
                .muscle_torso_back => .torso_back,
                .muscle_arm => .arm,
                .muscle_leg => .leg,
                else => unreachable,
            };
            var mb: ms.MuscleBuilder = .{ .mesh = &mesh, .scene = &scene, .atlas = &atlas, .anchors = &anc, .snapper = &snapper, .audit = &audit, .region = region };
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
            const nl = @min(audit.worst_muscle.len, out.worst_name.len);
            @memcpy(out.worst_name[0..nl], audit.worst_muscle[0..nl]);
            out.worst_name_len = @intCast(nl);
        },
        .fat => {
            const anc = unpackAnchors(&atlas, req);
            var surf = if (req.bvh_api) |api| ba.TissueSurfaceSnapper.initHost(gpa, api, req.bvh_ctx) else null;
            try @import("anatomy/tissues/fat.zig").build(&scene, &atlas, &anc, if (surf) |*s| s else null, null);
            var visible_fat: u32 = 0;
            for (scene.strands.items) |st| if (st.visible and st.layer == .fat) {
                visible_fat += 1;
            };
            out.part_count = visible_fat;
        },
        .veins => {
            const anc = unpackAnchors(&atlas, req);
            try @import("anatomy/tissues/veins.zig").build(&scene, &atlas, &anc);
            out.part_count = @intCast(scene.strands.items.len);
        },
        .skin => {
            const bres = try @import("skin/body.zig").buildBody(&mesh, sp);
            try @import("skin/head.zig").buildHead(&mesh, sp, bres.neck_ring);
            const man = try mesh.verifyManifold();
            out.part_count = @intCast(man.quads);
            out.non_manifold_edges = @intCast(man.non_manifold_edges);
            out.degenerate_quads = @intCast(man.degenerate_quads);
        },
        .hair => {
            try @import("skin/hair.zig").buildHair(&mesh, sp);
            out.part_count = @intCast(mesh.quads.items.len);
        },
    }

    if (mesh.verts.items.len > 0 and mesh.quads.items.len > 0) {
        const av = try convertSlice(abi.AbiVertex, mesh.verts.items, gpa);
        defer gpa.free(av);
        const aq = try convertSlice(abi.AbiQuad, mesh.quads.items, gpa);
        defer gpa.free(aq);
        if (req.emit_api.emit_mesh(req.emit_ctx, av.ptr, av.len, aq.ptr, aq.len) != 0) return error.HostEmitFailed;
    }
    try emitSlice(abi.AbiStrand, scene.strands.items, gpa, req.emit_ctx, req.emit_api.emit_strands);
}

export fn studio_part_build(req: *const abi.AbiPartRequest, out: *abi.AbiPartResult) callconv(.c) i32 {
    out.* = .{};
    if (req.abi_version != abi.ABI_VERSION) return -2;
    if (req.part_kind != @backingInt(TARGET_PART)) return -3;
    runBuild(req, out) catch return -1;
    return 0;
}
