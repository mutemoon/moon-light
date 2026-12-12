const std = @import("std");
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const ba = @import("../anchors.zig");
const trace_mod = @import("../trace.zig");
const bs = @import("sculpt.zig");

pub const bone_skull = @import("skull.zig");
pub const bone_thorax = @import("thorax.zig");
pub const bone_pelvis = @import("pelvis.zig");
pub const bone_arm = @import("arm.zig");
pub const bone_leg = @import("leg.zig");

pub const BoneRegion = enum { all, skull, thorax, pelvis, arm, leg };
pub const stampPart = bs.stampPart;

fn buildOneRegion(bones_mesh: *qm.QuadMesh, scene: *sys.AnatomyScene, atlas: *const ansur.LandmarkAtlas, reg: trace_mod.BoneRegionId, anchors: ?*ba.OsteoAnchors, trace: ?*trace_mod.SculptTrace) !void {
    const q0: u32 = @intCast(bones_mesh.quads.items.len);
    const v0 = bones_mesh.verts.items.len;
    switch (reg) {
        .skull => {
            try bone_skull.build(bones_mesh, scene, atlas, anchors);
            stampPart(bones_mesh, v0, .head_neck);
        },
        .thorax => try bone_thorax.build(bones_mesh, scene, atlas, anchors),
        .pelvis => {
            try bone_pelvis.build(bones_mesh, scene, atlas, anchors);
            stampPart(bones_mesh, v0, .torso);
        },
        .arm => try bone_arm.build(bones_mesh, scene, atlas, anchors),
        .leg => try bone_leg.build(bones_mesh, scene, atlas, anchors),
    }
    if (trace) |tr| tr.bone_parts[@backingInt(reg)] = .{ .region = reg, .quad_start = q0, .quad_count = @as(u32, @intCast(bones_mesh.quads.items.len)) - q0 };
}

pub fn buildDetailedSkeleton(bones_mesh: *qm.QuadMesh, scene: *sys.AnatomyScene, atlas: *const ansur.LandmarkAtlas, region: BoneRegion, anchors: ?*ba.OsteoAnchors) !void {
    return buildDetailedSkeletonTraced(bones_mesh, scene, atlas, region, anchors, null);
}

pub fn buildDetailedSkeletonTraced(bones_mesh: *qm.QuadMesh, scene: *sys.AnatomyScene, atlas: *const ansur.LandmarkAtlas, region: BoneRegion, anchors: ?*ba.OsteoAnchors, trace: ?*trace_mod.SculptTrace) !void {
    if (anchors) |anc| anc.* = ba.OsteoAnchors.initFallback(atlas);
    if (region == .all) {
        inline for (std.enums.values(trace_mod.BoneRegionId)) |rid| try buildOneRegion(bones_mesh, scene, atlas, rid, anchors, trace);
    } else {
        try buildOneRegion(bones_mesh, scene, atlas, std.meta.stringToEnum(trace_mod.BoneRegionId, @tagName(region)).?, anchors, null);
    }
}
