const std = @import("std");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const jobs = @import("../../core/jobs.zig");
const sys = @import("../system.zig");
const ba = @import("../anchors.zig");
const trace_mod = @import("../trace.zig");
const ms = @import("sculpt.zig");

pub const muscle_head_neck = @import("head_neck.zig");
pub const muscle_torso_front = @import("torso_front.zig");
pub const muscle_torso_back = @import("torso_back.zig");
pub const muscle_arm = @import("arm.zig");
pub const muscle_leg = @import("leg.zig");

pub const MuscleRegion = enum { all, head_neck, torso_front, torso_back, arm, leg };

pub const BuildResult = struct { muscle_count: usize, audit: ba.AttachmentAudit };

const all_region_ids = [5]trace_mod.MuscleRegionId{ .head_neck, .torso_front, .torso_back, .arm, .leg };

fn runRegion(mb: *ms.MuscleBuilder, rid: trace_mod.MuscleRegionId) !void {
    mb.region = rid;
    switch (rid) {
        .head_neck => try muscle_head_neck.build(mb),
        .torso_front => try muscle_torso_front.build(mb),
        .torso_back => try muscle_torso_back.build(mb),
        .arm => try muscle_arm.build(mb),
        .leg => try muscle_leg.build(mb),
    }
}

fn mergeAudit(audit: *ba.AttachmentAudit, sa: ba.AttachmentAudit) void {
    audit.sample_count += sa.sample_count;
    audit.sum_gap_mm += sa.sum_gap_mm;
    if (sa.max_gap_mm > audit.max_gap_mm) {
        audit.max_gap_mm = sa.max_gap_mm;
        audit.worst_muscle = sa.worst_muscle;
    }
    if (audit.tendons.achilles_w_mm == 0.0 and sa.tendons.achilles_w_mm > 0.0) audit.tendons.achilles_w_mm = sa.tendons.achilles_w_mm;
    if (audit.tendons.patellar_w_mm == 0.0 and sa.tendons.patellar_w_mm > 0.0) audit.tendons.patellar_w_mm = sa.tendons.patellar_w_mm;
    if (audit.tendons.biceps_distal_w_mm == 0.0 and sa.tendons.biceps_distal_w_mm > 0.0) audit.tendons.biceps_distal_w_mm = sa.tendons.biceps_distal_w_mm;
    if (audit.tendons.wrist_flexor_w_mm == 0.0 and sa.tendons.wrist_flexor_w_mm > 0.0) audit.tendons.wrist_flexor_w_mm = sa.tendons.wrist_flexor_w_mm;
}

pub fn buildDetailedMuscles(
    muscles_mesh: *qm.QuadMesh,
    scene: *sys.AnatomyScene,
    atlas: *const ansur.LandmarkAtlas,
    anchors: *const ba.OsteoAnchors,
    snapper: *const ba.BoneCortexSnapper,
    region: MuscleRegion,
) !BuildResult {
    return buildDetailedMusclesTraced(muscles_mesh, scene, atlas, anchors, snapper, region, null);
}

pub fn buildDetailedMusclesTraced(
    muscles_mesh: *qm.QuadMesh,
    scene: *sys.AnatomyScene,
    atlas: *const ansur.LandmarkAtlas,
    anchors: *const ba.OsteoAnchors,
    snapper: *const ba.BoneCortexSnapper,
    region: MuscleRegion,
    trace: ?*trace_mod.SculptTrace,
) !BuildResult {
    var audit: ba.AttachmentAudit = .{};
    var mb: ms.MuscleBuilder = .{
        .mesh = muscles_mesh,
        .scene = scene,
        .atlas = atlas,
        .anchors = anchors,
        .snapper = snapper,
        .audit = &audit,
        .trace = trace,
    };

    if (region == .all) {
        if (jobs.threadCount() > 1) {
            const RegionSlot = struct {
                mesh: qm.QuadMesh,
                scene: sys.AnatomyScene,
                trace: trace_mod.SculptTrace,
                audit: ba.AttachmentAudit = .{},
                count: usize = 0,
                failed: bool = false,
            };
            var slots: [5]RegionSlot = undefined;
            for (0..5) |si| {
                slots[si] = .{
                    .mesh = qm.QuadMesh.init(muscles_mesh.gpa),
                    .scene = sys.AnatomyScene.init(scene.gpa),
                    .trace = trace_mod.SculptTrace.init(if (trace) |t| t.gpa else muscles_mesh.gpa),
                };
            }
            defer for (0..5) |si| {
                slots[si].mesh.deinit();
                slots[si].scene.deinit();
                slots[si].trace.deinit();
            };

            const ParCtx = struct {
                slots: *[5]RegionSlot,
                atlas: *const ansur.LandmarkAtlas,
                anchors: *const ba.OsteoAnchors,
                snapper: *const ba.BoneCortexSnapper,
                want_trace: bool,
            };
            var pctx: ParCtx = .{ .slots = &slots, .atlas = atlas, .anchors = anchors, .snapper = snapper, .want_trace = (trace != null) };
            const regWork = struct {
                fn run(c: *ParCtx, r0: usize, r1: usize) void {
                    for (r0..r1) |ri| {
                        const sl = &c.slots[ri];
                        var lmb: ms.MuscleBuilder = .{
                            .mesh = &sl.mesh,
                            .scene = &sl.scene,
                            .atlas = c.atlas,
                            .anchors = c.anchors,
                            .snapper = c.snapper,
                            .audit = &sl.audit,
                            .trace = if (c.want_trace) &sl.trace else null,
                        };
                        if (runRegion(&lmb, all_region_ids[ri])) |_| {
                            sl.count = lmb.muscle_count;
                        } else |_| {
                            sl.failed = true;
                        }
                    }
                }
            }.run;
            jobs.parallelFor(5, 1, ParCtx, &pctx, regWork);

            for (0..5) |ri| {
                if (slots[ri].failed) return error.OutOfMemory;
                const q_off: u32 = @intCast(muscles_mesh.quads.items.len);
                try muscles_mesh.appendMesh(&slots[ri].mesh);
                try scene.strands.appendSlice(scene.gpa, slots[ri].scene.strands.items);
                mb.muscle_count += slots[ri].count;
                if (trace) |tr| {
                    for (slots[ri].trace.muscles.items) |mt| {
                        var copy = mt;
                        copy.quad_start += q_off;
                        try tr.muscles.append(tr.gpa, copy);
                    }
                }
                mergeAudit(&audit, slots[ri].audit);
            }
        } else {
            for (all_region_ids) |rid| try runRegion(&mb, rid);
        }
    } else {
        const rid: trace_mod.MuscleRegionId = switch (region) {
            .head_neck => .head_neck,
            .torso_front => .torso_front,
            .torso_back => .torso_back,
            .arm => .arm,
            .leg => .leg,
            .all => unreachable,
        };
        try runRegion(&mb, rid);
    }

    return .{ .muscle_count = mb.muscle_count, .audit = audit };
}
