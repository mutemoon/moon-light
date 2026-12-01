//! Atomic Binary Upstream Snapshot Cache (`pipeline/snap_cache.zig`):
//! Serializes L1 Bones + OsteoAnchors + prebuilt 20-tree Bone BVH (`.bones`) AND
//! L2 Full Anatomy + prebuilt 20-tree Surface BVH + Head Shell (`.anatomy`) directly to disk
//! under `.zig-cache/studio_snap/` with source-file mtime+size auto-invalidation and atomic rename.
//!
//! Result:
//!   - Muscle Agents load L1 Bones + Bone BVH in ~15ms (ZERO bone sculpting, ZERO BVH building!)
//!   - Fat / Veins / Skin / Hair Agents load L1+L2 + Surface BVH in ~35ms (ZERO bone/muscle work!)
//!   - 8 parallel Agents can read/populate shared snapshots simultaneously with zero file corruption!
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const params_mod = @import("../core/params.zig");
const qm = @import("../core/quadmesh.zig");
const pose_mod = @import("../anatomy/pose.zig");
const sys = @import("../anatomy/system.zig");
const bvh_mod = @import("../anatomy/bvh.zig");
const ba = @import("../anatomy/anchors.zig");
const abi = @import("plugin_abi.zig");

const Vec3 = math.Vec3;
const QuadMesh = qm.QuadMesh;
const PART_COUNT = spec.anat_part_count;

const MAGIC_BONES: u32 = 0x534E4233; // "SNB3"
const MAGIC_ANAT: u32 = 0x534E4133; // "SNA3"
const SNAP_FORMAT_VER: u32 = 3;

pub const ANCHOR_FLOATS = abi.countVec3Floats(ba.OsteoAnchors);

pub const BonesSnapshot = struct {
    gpa: std.mem.Allocator,
    pose: pose_mod.PoseResult,
    bones_mesh: QuadMesh,
    bone_strands: std.ArrayList(sys.AnatStrand) = .empty,
    anchors: ba.OsteoAnchors,
    bone_snapper: ba.BoneCortexSnapper,

    pub fn deinit(self: *BonesSnapshot) void {
        self.bones_mesh.deinit();
        self.bone_strands.deinit(self.gpa);
        self.bone_snapper.deinit();
    }
};

pub const AnatomySnapshot = struct {
    gpa: std.mem.Allocator,
    pose: pose_mod.PoseResult,
    bones_mesh: QuadMesh,
    muscles_mesh: QuadMesh,
    /// Optional posed un-wrapped skin base (LOD1 & LOD2) for instant Hair/Fat/Veins overlay!
    skin_lod1: QuadMesh,
    skin_lod2: QuadMesh,
    bone_strands: std.ArrayList(sys.AnatStrand) = .empty,
    anchors: ba.OsteoAnchors,
    surface_snapper: ba.TissueSurfaceSnapper,

    pub fn deinit(self: *AnatomySnapshot) void {
        self.bones_mesh.deinit();
        self.muscles_mesh.deinit();
        self.skin_lod1.deinit();
        self.skin_lod2.deinit();
        self.bone_strands.deinit(self.gpa);
        self.surface_snapper.deinit();
    }
};

fn hashFileStat(io: std.Io, hasher: *std.hash.Wyhash, rel_path: []const u8) void {
    const st = std.Io.Dir.cwd().statFile(io, rel_path, .{}) catch {
        hasher.update(rel_path);
        return;
    };
    hasher.update(rel_path);
    const sz: u64 = @intCast(st.size);
    const mt: i128 = st.mtime.nanoseconds;
    hasher.update(std.mem.asBytes(&sz));
    hasher.update(std.mem.asBytes(&mt));
}

/// Computes an automatic freshness key covering upstream parameters + upstream source mtimes/sizes!
/// Editing a bone file invalidates BOTH `bones` and `anatomy` caches; editing a muscle file ONLY invalidates `anatomy`!
pub fn computeBonesKey(io: std.Io, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind) u64 {
    var h = std.hash.Wyhash.init(0xB04E5101);
    const ver: u32 = SNAP_FORMAT_VER;
    h.update(std.mem.asBytes(&ver));
    const pk: u8 = @intFromEnum(pose_kind);
    h.update(std.mem.asBytes(&pk));
    const ap = abi.AbiParams.from(p, pk);
    // Hash ONLY preset + global + bone fields (muscle/fat/skin edits KEEP bones cache 100% HOT!)
    h.update(std.mem.asBytes(&ap.preset));
    h.update(std.mem.asBytes(&ap.sex));
    h.update(std.mem.asBytes(&ap.stylize_anime));
    h.update(std.mem.asBytes(&ap.height_scale));
    h.update(std.mem.asBytes(&ap.head_scale));
    h.update(std.mem.asBytes(&ap.leg_ratio));
    h.update(std.mem.asBytes(&ap.arm_ratio));
    h.update(std.mem.asBytes(&ap.arm_a_pose_deg));
    h.update(std.mem.asBytes(&ap.robustness));
    h.update(std.mem.asBytes(&ap.shoulder_width));
    h.update(std.mem.asBytes(&ap.ribcage_width));
    h.update(std.mem.asBytes(&ap.ribcage_depth));
    h.update(std.mem.asBytes(&ap.pelvis_width));
    h.update(std.mem.asBytes(&ap.pelvis_tilt_deg));
    h.update(std.mem.asBytes(&ap.spine_lordosis));
    h.update(std.mem.asBytes(&ap.clavicle_curve));
    h.update(std.mem.asBytes(&ap.cranium_width));
    h.update(std.mem.asBytes(&ap.jaw_width));
    h.update(std.mem.asBytes(&ap.neck_length));
    h.update(std.mem.asBytes(&ap.neck_incline_deg));
    h.update(std.mem.asBytes(&ap.joint_flare));
    const bone_srcs = [_][]const u8{
        "studio/src/core/spec.zig",
        "studio/src/core/params.zig",
        "studio/src/core/ansur2.zig",
        "studio/src/anatomy/pose.zig",
        "studio/src/anatomy/anchors.zig",
        "studio/src/anatomy/bones/mod.zig",
        "studio/src/anatomy/bones/sculpt.zig",
        "studio/src/anatomy/bones/skull.zig",
        "studio/src/anatomy/bones/thorax.zig",
        "studio/src/anatomy/bones/pelvis.zig",
        "studio/src/anatomy/bones/arm.zig",
        "studio/src/anatomy/bones/leg.zig",
    };
    for (bone_srcs) |s| hashFileStat(io, &h, s);
    return h.final();
}

pub fn computeAnatomyKey(io: std.Io, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind) u64 {
    var h = std.hash.Wyhash.init(computeBonesKey(io, p, pose_kind));
    const ap = abi.AbiParams.from(p, @intFromEnum(pose_kind));
    // Include muscle params + laxity (fat/skin-tightness edits KEEP anatomy cache 100% HOT!)
    h.update(std.mem.asBytes(&ap.mass));
    h.update(std.mem.asBytes(&ap.belly_bulge));
    h.update(std.mem.asBytes(&ap.belly_width));
    h.update(std.mem.asBytes(&ap.definition));
    h.update(std.mem.asBytes(&ap.tendon_bias));
    h.update(std.mem.asBytes(&ap.tendon_scale));
    h.update(std.mem.asBytes(&ap.fascicle_relief));
    h.update(std.mem.asBytes(&ap.bone_clearance_mm));
    h.update(std.mem.asBytes(&ap.snap_to_bone));
    h.update(std.mem.asBytes(&ap.region_head_neck));
    h.update(std.mem.asBytes(&ap.region_torso));
    h.update(std.mem.asBytes(&ap.region_arm));
    h.update(std.mem.asBytes(&ap.region_leg));
    h.update(std.mem.asBytes(&ap.laxity));
    const muscle_srcs = [_][]const u8{
        "studio/src/anatomy/muscles/mod.zig",
        "studio/src/anatomy/muscles/sculpt.zig",
        "studio/src/anatomy/muscles/head_neck.zig",
        "studio/src/anatomy/muscles/torso_front.zig",
        "studio/src/anatomy/muscles/torso_back.zig",
        "studio/src/anatomy/muscles/arm.zig",
        "studio/src/anatomy/muscles/leg.zig",
    };
    for (muscle_srcs) |s| hashFileStat(io, &h, s);
    return h.final();
}

pub fn formatSnapPath(buf: []u8, snap_dir: []const u8, kind: []const u8, key: u64) ![]const u8 {
    return std.fmt.bufPrint(buf, "{s}/{s}_{x:0>16}.bin", .{ snap_dir, kind, key });
}

fn appendBytes(out: *std.ArrayList(u8), gpa: std.mem.Allocator, bytes: []const u8) !void {
    try out.appendSlice(gpa, bytes);
}

fn appendU32(out: *std.ArrayList(u8), gpa: std.mem.Allocator, v: u32) !void {
    try out.appendSlice(gpa, std.mem.asBytes(&v));
}

fn appendPodSlice(comptime T: type, out: *std.ArrayList(u8), gpa: std.mem.Allocator, items: []const T) !void {
    try appendU32(out, gpa, @intCast(items.len));
    if (items.len > 0) {
        try out.appendSlice(gpa, std.mem.sliceAsBytes(items));
    }
}

fn appendMesh(out: *std.ArrayList(u8), gpa: std.mem.Allocator, m: *const QuadMesh) !void {
    try appendPodSlice(qm.Vertex, out, gpa, m.verts.items);
    try appendPodSlice(qm.Quad, out, gpa, m.quads.items);
}

fn appendStrands(out: *std.ArrayList(u8), gpa: std.mem.Allocator, strands: []const sys.AnatStrand) !void {
    try appendU32(out, gpa, @intCast(strands.len));
    for (strands) |st| {
        const ab = abi.AbiStrand.from(st);
        try out.appendSlice(gpa, std.mem.asBytes(&ab));
    }
}

fn appendBvh(out: *std.ArrayList(u8), gpa: std.mem.Allocator, bvh: *const bvh_mod.PartBarrierBvh) !void {
    for (0..PART_COUNT) |pi| {
        try appendPodSlice(bvh_mod.BvhTri, out, gpa, bvh.bone_parts[pi].tris.items);
        try appendPodSlice(bvh_mod.TriBounds, out, gpa, bvh.bone_parts[pi].tri_bounds.items);
        try appendPodSlice(bvh_mod.BvhNode, out, gpa, bvh.bone_parts[pi].nodes.items);
    }
    for (0..PART_COUNT) |pi| {
        try appendPodSlice(bvh_mod.BvhTri, out, gpa, bvh.soft_parts[pi].tris.items);
        try appendPodSlice(bvh_mod.TriBounds, out, gpa, bvh.soft_parts[pi].tri_bounds.items);
        try appendPodSlice(bvh_mod.BvhNode, out, gpa, bvh.soft_parts[pi].nodes.items);
    }
}

const Reader = struct {
    data: []const u8,
    pos: usize = 0,

    fn readBytes(self: *Reader, n: usize) ![]const u8 {
        if (self.pos + n > self.data.len) return error.TruncatedSnapshot;
        const sl = self.data[self.pos .. self.pos + n];
        self.pos += n;
        return sl;
    }

    fn readVal(self: *Reader, comptime T: type) !T {
        const b = try self.readBytes(@sizeOf(T));
        var v: T = undefined;
        @memcpy(std.mem.asBytes(&v), b);
        return v;
    }

    fn readPodList(self: *Reader, comptime T: type, gpa: std.mem.Allocator, dst: *std.ArrayList(T)) !void {
        const cnt = try self.readVal(u32);
        dst.clearRetainingCapacity();
        if (cnt == 0) return;
        const nbytes = @as(usize, cnt) * @sizeOf(T);
        const raw = try self.readBytes(nbytes);
        try dst.resize(gpa, cnt);
        @memcpy(std.mem.sliceAsBytes(dst.items), raw);
    }

    fn readMesh(self: *Reader, gpa: std.mem.Allocator) !QuadMesh {
        var m = QuadMesh.init(gpa);
        errdefer m.deinit();
        try self.readPodList(qm.Vertex, gpa, &m.verts);
        try self.readPodList(qm.Quad, gpa, &m.quads);
        return m;
    }

    fn readStrands(self: *Reader, gpa: std.mem.Allocator) !std.ArrayList(sys.AnatStrand) {
        var list: std.ArrayList(sys.AnatStrand) = .empty;
        errdefer list.deinit(gpa);
        const cnt = try self.readVal(u32);
        try list.ensureTotalCapacity(gpa, cnt);
        for (0..cnt) |_| {
            const ab = try self.readVal(abi.AbiStrand);
            list.appendAssumeCapacity(ab.to());
        }
        return list;
    }

    fn readBvh(self: *Reader, gpa: std.mem.Allocator) !bvh_mod.PartBarrierBvh {
        var bvh: bvh_mod.PartBarrierBvh = .{
            .gpa = gpa,
            .bone_parts = @splat(.{}),
            .soft_parts = @splat(.{}),
        };
        errdefer bvh.deinit();
        for (0..PART_COUNT) |pi| {
            try self.readPodList(bvh_mod.BvhTri, gpa, &bvh.bone_parts[pi].tris);
            try self.readPodList(bvh_mod.TriBounds, gpa, &bvh.bone_parts[pi].tri_bounds);
            try self.readPodList(bvh_mod.BvhNode, gpa, &bvh.bone_parts[pi].nodes);
        }
        for (0..PART_COUNT) |pi| {
            try self.readPodList(bvh_mod.BvhTri, gpa, &bvh.soft_parts[pi].tris);
            try self.readPodList(bvh_mod.TriBounds, gpa, &bvh.soft_parts[pi].tri_bounds);
            try self.readPodList(bvh_mod.BvhNode, gpa, &bvh.soft_parts[pi].nodes);
        }
        return bvh;
    }
};

fn atomicWriteFile(io: std.Io, path: []const u8, data: []const u8) !void {
    if (std.mem.lastIndexOfAny(u8, path, "/\\")) |slash| {
        std.Io.Dir.cwd().createDirPath(io, path[0..slash]) catch {};
    }
    var tmp_buf: [320]u8 = undefined;
    const salt: u32 = @truncate(@as(u96, @bitCast(std.Io.Clock.awake.now(io).nanoseconds)));
    const tmp_path = try std.fmt.bufPrint(&tmp_buf, "{s}.tmp.{x}", .{ path, salt });
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = tmp_path, .data = data });
    std.Io.Dir.cwd().rename(tmp_path, std.Io.Dir.cwd(), path, io) catch {
        // Another parallel agent may have populated the identical snapshot first; remove our temp cleanly.
        std.Io.Dir.cwd().deleteFile(io, tmp_path) catch {};
    };
}

pub fn saveBones(
    gpa: std.mem.Allocator,
    io: std.Io,
    path: []const u8,
    pose: pose_mod.PoseResult,
    bones_mesh: *const QuadMesh,
    bone_strands: []const sys.AnatStrand,
    anchors: *const ba.OsteoAnchors,
    bone_snapper: *const ba.BoneCortexSnapper,
) !void {
    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(gpa);
    try buf.ensureTotalCapacity(gpa, 8 * 1024 * 1024);

    try appendU32(&buf, gpa, MAGIC_BONES);
    try appendU32(&buf, gpa, SNAP_FORMAT_VER);
    try appendBytes(&buf, gpa, std.mem.asBytes(&pose));
    try appendMesh(&buf, gpa, bones_mesh);
    try appendStrands(&buf, gpa, bone_strands);

    var anc_f: [ANCHOR_FLOATS]f32 = undefined;
    var cur: usize = 0;
    abi.packVec3Struct(ba.OsteoAnchors, anchors, &anc_f, &cur);
    try appendPodSlice(f32, &buf, gpa, &anc_f);
    try appendBvh(&buf, gpa, &bone_snapper.bvh);

    try atomicWriteFile(io, path, buf.items);
}

pub fn loadBones(gpa: std.mem.Allocator, io: std.Io, path: []const u8) !BonesSnapshot {
    const raw = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(256 * 1024 * 1024));
    defer gpa.free(raw);
    var rd: Reader = .{ .data = raw };
    const magic = try rd.readVal(u32);
    const ver = try rd.readVal(u32);
    if (magic != MAGIC_BONES or ver != SNAP_FORMAT_VER) return error.InvalidSnapshotHeader;

    const pose = try rd.readVal(pose_mod.PoseResult);
    var bones_mesh = try rd.readMesh(gpa);
    errdefer bones_mesh.deinit();
    var bone_strands = try rd.readStrands(gpa);
    errdefer bone_strands.deinit(gpa);

    var anc_list: std.ArrayList(f32) = .empty;
    defer anc_list.deinit(gpa);
    try rd.readPodList(f32, gpa, &anc_list);
    if (anc_list.items.len != ANCHOR_FLOATS) return error.InvalidAnchorLength;
    var anchors: ba.OsteoAnchors = undefined;
    var cur: usize = 0;
    abi.unpackVec3Struct(ba.OsteoAnchors, anc_list.items, &anchors, &cur);

    const bvh = try rd.readBvh(gpa);
    return .{
        .gpa = gpa,
        .pose = pose,
        .bones_mesh = bones_mesh,
        .bone_strands = bone_strands,
        .anchors = anchors,
        .bone_snapper = .{ .bvh = bvh },
    };
}

pub fn saveAnatomy(
    gpa: std.mem.Allocator,
    io: std.Io,
    path: []const u8,
    pose: pose_mod.PoseResult,
    bones_mesh: *const QuadMesh,
    muscles_mesh: *const QuadMesh,
    skin_lod1: *const QuadMesh,
    skin_lod2: *const QuadMesh,
    bone_strands: []const sys.AnatStrand,
    anchors: *const ba.OsteoAnchors,
    surface_snapper: *const ba.TissueSurfaceSnapper,
) !void {
    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(gpa);
    try buf.ensureTotalCapacity(gpa, 24 * 1024 * 1024);

    try appendU32(&buf, gpa, MAGIC_ANAT);
    try appendU32(&buf, gpa, SNAP_FORMAT_VER);
    try appendBytes(&buf, gpa, std.mem.asBytes(&pose));
    try appendMesh(&buf, gpa, bones_mesh);
    try appendMesh(&buf, gpa, muscles_mesh);
    try appendMesh(&buf, gpa, skin_lod1);
    try appendMesh(&buf, gpa, skin_lod2);
    try appendStrands(&buf, gpa, bone_strands);

    var anc_f: [ANCHOR_FLOATS]f32 = undefined;
    var cur: usize = 0;
    abi.packVec3Struct(ba.OsteoAnchors, anchors, &anc_f, &cur);
    try appendPodSlice(f32, &buf, gpa, &anc_f);
    try appendBvh(&buf, gpa, &surface_snapper.bvh);

    try atomicWriteFile(io, path, buf.items);
}

pub fn loadAnatomy(gpa: std.mem.Allocator, io: std.Io, path: []const u8) !AnatomySnapshot {
    const raw = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(512 * 1024 * 1024));
    defer gpa.free(raw);
    var rd: Reader = .{ .data = raw };
    const magic = try rd.readVal(u32);
    const ver = try rd.readVal(u32);
    if (magic != MAGIC_ANAT or ver != SNAP_FORMAT_VER) return error.InvalidSnapshotHeader;

    const pose = try rd.readVal(pose_mod.PoseResult);
    var bones_mesh = try rd.readMesh(gpa);
    errdefer bones_mesh.deinit();
    var muscles_mesh = try rd.readMesh(gpa);
    errdefer muscles_mesh.deinit();
    var skin_lod1 = try rd.readMesh(gpa);
    errdefer skin_lod1.deinit();
    var skin_lod2 = try rd.readMesh(gpa);
    errdefer skin_lod2.deinit();
    var bone_strands = try rd.readStrands(gpa);
    errdefer bone_strands.deinit(gpa);

    var anc_list: std.ArrayList(f32) = .empty;
    defer anc_list.deinit(gpa);
    try rd.readPodList(f32, gpa, &anc_list);
    if (anc_list.items.len != ANCHOR_FLOATS) return error.InvalidAnchorLength;
    var anchors: ba.OsteoAnchors = undefined;
    var cur: usize = 0;
    abi.unpackVec3Struct(ba.OsteoAnchors, anc_list.items, &anchors, &cur);

    const bvh = try rd.readBvh(gpa);
    return .{
        .gpa = gpa,
        .pose = pose,
        .bones_mesh = bones_mesh,
        .muscles_mesh = muscles_mesh,
        .skin_lod1 = skin_lod1,
        .skin_lod2 = skin_lod2,
        .bone_strands = bone_strands,
        .anchors = anchors,
        .surface_snapper = .{ .bvh = bvh },
    };
}
