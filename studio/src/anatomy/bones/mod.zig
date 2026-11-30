//! Layer 1 (L1): Modular High-Precision Parametric Human Skeleton Orchestrator.
//! Delegates each anatomical region to a dedicated osteology module:
//!   - `bone_skull.zig`  : Cranium, orbits, nasal cavity, zygomatic arches, maxilla + teeth, mandible + teeth
//!   - `bone_thorax.zig` : 24 articulated vertebrae (C1-L5), sacrum + coccyx, 3-part sternum, 12 pairs of sculpted ribs
//!   - `bone_pelvis.zig` : Paired sculpted Os Coxae (ilium wing/crest, acetabulum, ischium, pubis, obturator foramen)
//!   - `bone_arm.zig`    : S-clavicles, curved scapulae + spine/acromion/coracoid/glenoid, humerus, ulna, radius, 27-bone hands
//!   - `bone_leg.zig`    : Femur (head/neck/trochanters/condyles), patella, triangular tibia, slender fibula, 26-bone feet
//!
//! Each module writes:
//!   1) High-precision museum-grade 3D pure-quad bone geometry directly to `bones_mesh`
//!   2) Lightweight invisible collision proxies (`visible = false, supports_skin = true`) to `scene` for fast L5 skin wrap!
const std = @import("std");
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const ba = @import("../anchors.zig");
const trace_mod = @import("../trace.zig");

pub const bone_skull = @import("skull.zig");
pub const bone_thorax = @import("thorax.zig");
pub const bone_pelvis = @import("pelvis.zig");
pub const bone_arm = @import("arm.zig");
pub const bone_leg = @import("leg.zig");

pub const BoneRegion = enum {
    all,
    skull,
    thorax,
    pelvis,
    arm,
    leg,
};

/// Stamps every vertex in `mesh.verts[start_v..]` with its exact anatomical part ID in `bones[0..1]`
/// so the V2 part-isolated exact triangle BVH achieves zero cross-limb interference.
pub fn stampPart(mesh: *qm.QuadMesh, start_v: usize, part: spec.AnatPart) void {
    const pid: u8 = @intFromEnum(part);
    for (mesh.verts.items[start_v..]) |*v| {
        v.bones[0] = pid;
        v.bones[1] = pid;
    }
}

pub fn buildDetailedSkeleton(
    bones_mesh: *qm.QuadMesh,
    scene: *sys.AnatomyScene,
    atlas: *const ansur.LandmarkAtlas,
    region: BoneRegion,
    anchors: ?*ba.OsteoAnchors,
) !void {
    return buildDetailedSkeletonTraced(bones_mesh, scene, atlas, region, anchors, null);
}

pub fn buildDetailedSkeletonTraced(
    bones_mesh: *qm.QuadMesh,
    scene: *sys.AnatomyScene,
    atlas: *const ansur.LandmarkAtlas,
    region: BoneRegion,
    anchors: ?*ba.OsteoAnchors,
    trace: ?*trace_mod.SculptTrace,
) !void {
    if (anchors) |anc| anc.* = ba.OsteoAnchors.initFallback(atlas);
    switch (region) {
        .all => {
            const q_sk: u32 = @intCast(bones_mesh.quads.items.len);
            const v_sk = bones_mesh.verts.items.len;
            try bone_skull.build(bones_mesh, scene, atlas, anchors);
            stampPart(bones_mesh, v_sk, .head_neck);
            if (trace) |tr| tr.bone_parts[0] = .{ .region = .skull, .quad_start = q_sk, .quad_count = @as(u32, @intCast(bones_mesh.quads.items.len)) - q_sk };

            const q_th: u32 = @intCast(bones_mesh.quads.items.len);
            try bone_thorax.build(bones_mesh, scene, atlas, anchors);
            if (trace) |tr| tr.bone_parts[1] = .{ .region = .thorax, .quad_start = q_th, .quad_count = @as(u32, @intCast(bones_mesh.quads.items.len)) - q_th };

            const q_pv: u32 = @intCast(bones_mesh.quads.items.len);
            const v_pv = bones_mesh.verts.items.len;
            try bone_pelvis.build(bones_mesh, scene, atlas, anchors);
            stampPart(bones_mesh, v_pv, .torso);
            if (trace) |tr| tr.bone_parts[2] = .{ .region = .pelvis, .quad_start = q_pv, .quad_count = @as(u32, @intCast(bones_mesh.quads.items.len)) - q_pv };

            const q_ar: u32 = @intCast(bones_mesh.quads.items.len);
            try bone_arm.build(bones_mesh, scene, atlas, anchors);
            if (trace) |tr| tr.bone_parts[3] = .{ .region = .arm, .quad_start = q_ar, .quad_count = @as(u32, @intCast(bones_mesh.quads.items.len)) - q_ar };

            const q_lg: u32 = @intCast(bones_mesh.quads.items.len);
            try bone_leg.build(bones_mesh, scene, atlas, anchors);
            if (trace) |tr| tr.bone_parts[4] = .{ .region = .leg, .quad_start = q_lg, .quad_count = @as(u32, @intCast(bones_mesh.quads.items.len)) - q_lg };
        },
        .skull => {
            const v0 = bones_mesh.verts.items.len;
            try bone_skull.build(bones_mesh, scene, atlas, anchors);
            stampPart(bones_mesh, v0, .head_neck);
        },
        .thorax => try bone_thorax.build(bones_mesh, scene, atlas, anchors),
        .pelvis => {
            const v0 = bones_mesh.verts.items.len;
            try bone_pelvis.build(bones_mesh, scene, atlas, anchors);
            stampPart(bones_mesh, v0, .torso);
        },
        .arm => try bone_arm.build(bones_mesh, scene, atlas, anchors),
        .leg => try bone_leg.build(bones_mesh, scene, atlas, anchors),
    }
}
