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
const MAGIC_BONES: u32 = 0x534E4233;
const MAGIC_ANAT: u32 = 0x534E4133;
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
    skin_lod1: QuadMesh,
    skin_lod2: QuadMesh,
    bone_strands: std.ArrayList(sys.AnatStrand) = .empty,
    anchors: ba.OsteoAnchors,
    surface_snapper: ba.TissueSurfaceSnapper,

    pub fn deinit(self: *AnatomySnapshot) void {
        for ([4]*QuadMesh{ &self.bones_mesh, &self.muscles_mesh, &self.skin_lod1, &self.skin_lod2 }) |m| m.deinit();
        self.bone_strands.deinit(self.gpa);
        self.surface_snapper.deinit();
    }
};

fn hashFiles(io: std.Io, hasher: *std.hash.Wyhash, paths: []const []const u8) void {
    for (paths) |rel_path| {
        hasher.update(rel_path);
        const st = std.Io.Dir.cwd().statFile(io, rel_path, .{}) catch continue;
        const sz: u64 = @intCast(st.size);
        const mt: i128 = st.mtime.nanoseconds;
        hasher.update(std.mem.asBytes(&sz));
        hasher.update(std.mem.asBytes(&mt));
    }
}

pub fn computeBonesKey(io: std.Io, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind) u64 {
    var h = std.hash.Wyhash.init(0xB04E5101);
    const ver: u32 = SNAP_FORMAT_VER;
    const pk: u8 = @backingInt(pose_kind);
    h.update(std.mem.asBytes(&ver));
    h.update(std.mem.asBytes(&pk));
    const ap = abi.AbiParams.from(p, pk);
    const bone_fields = .{ "preset", "sex", "stylize_anime", "height_scale", "head_scale", "leg_ratio", "arm_ratio", "arm_a_pose_deg", "robustness", "shoulder_width", "ribcage_width", "ribcage_depth", "pelvis_width", "pelvis_tilt_deg", "spine_lordosis", "clavicle_curve", "cranium_width", "jaw_width", "neck_length", "neck_incline_deg", "joint_flare" };
    inline for (bone_fields) |f| h.update(std.mem.asBytes(&@field(ap, f)));
    hashFiles(io, &h, &.{ "studio/src/core/spec.zig", "studio/src/core/params.zig", "studio/src/core/ansur2.zig", "studio/src/anatomy/pose.zig", "studio/src/anatomy/anchors.zig", "studio/src/anatomy/bones/mod.zig", "studio/src/anatomy/bones/sculpt.zig", "studio/src/anatomy/bones/skull.zig", "studio/src/anatomy/bones/thorax.zig", "studio/src/anatomy/bones/pelvis.zig", "studio/src/anatomy/bones/arm.zig", "studio/src/anatomy/bones/leg.zig" });
    return h.final();
}

pub fn computeAnatomyKey(io: std.Io, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind) u64 {
    var h = std.hash.Wyhash.init(computeBonesKey(io, p, pose_kind));
    const ap = abi.AbiParams.from(p, @backingInt(pose_kind));
    const m_fields = .{ "mass", "belly_bulge", "belly_width", "definition", "tendon_bias", "tendon_scale", "fascicle_relief", "bone_clearance_mm", "snap_to_bone", "region_head_neck", "region_torso", "region_arm", "region_leg", "laxity" };
    inline for (m_fields) |f| h.update(std.mem.asBytes(&@field(ap, f)));
    hashFiles(io, &h, &.{ "studio/src/anatomy/muscles/mod.zig", "studio/src/anatomy/muscles/sculpt.zig", "studio/src/anatomy/muscles/head_neck.zig", "studio/src/anatomy/muscles/torso_front.zig", "studio/src/anatomy/muscles/torso_back.zig", "studio/src/anatomy/muscles/arm.zig", "studio/src/anatomy/muscles/leg.zig" });
    return h.final();
}

pub fn formatSnapPath(buf: []u8, snap_dir: []const u8, kind: []const u8, key: u64) ![]const u8 {
    return std.fmt.bufPrint(buf, "{s}/{s}_{x:0>16}.bin", .{ snap_dir, kind, key });
}

fn appendVal(out: *std.ArrayList(u8), gpa: std.mem.Allocator, val: anytype) !void {
    try out.appendSlice(gpa, std.mem.asBytes(&val));
}

fn appendPodSlice(comptime T: type, out: *std.ArrayList(u8), gpa: std.mem.Allocator, items: []const T) !void {
    try appendVal(out, gpa, @as(u32, @intCast(items.len)));
    if (items.len > 0) try out.appendSlice(gpa, std.mem.sliceAsBytes(items));
}

fn appendMesh(out: *std.ArrayList(u8), gpa: std.mem.Allocator, m: *const QuadMesh) !void {
    try appendPodSlice(qm.Vertex, out, gpa, m.verts.items);
    try appendPodSlice(qm.Quad, out, gpa, m.quads.items);
}

fn appendBvh(out: *std.ArrayList(u8), gpa: std.mem.Allocator, bvh: *const bvh_mod.PartBarrierBvh) !void {
    for ([2]*const [PART_COUNT]bvh_mod.PartTree{ &bvh.bone_parts, &bvh.soft_parts }) |arr| for (arr) |pt| {
        try appendPodSlice(bvh_mod.BvhTri, out, gpa, pt.tris.items);
        try appendPodSlice(bvh_mod.TriBounds, out, gpa, pt.tri_bounds.items);
        try appendPodSlice(bvh_mod.BvhNode, out, gpa, pt.nodes.items);
    };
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
        var v: T = undefined;
        @memcpy(std.mem.asBytes(&v), try self.readBytes(@sizeOf(T)));
        return v;
    }
    fn readPodList(self: *Reader, comptime T: type, gpa: std.mem.Allocator, dst: *std.ArrayList(T)) !void {
        const cnt = try self.readVal(u32);
        dst.clearRetainingCapacity();
        if (cnt == 0) return;
        const raw = try self.readBytes(@as(usize, cnt) * @sizeOf(T));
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
        for (0..cnt) |_| list.appendAssumeCapacity((try self.readVal(abi.AbiStrand)).to());
        return list;
    }
    fn readAnchors(self: *Reader, gpa: std.mem.Allocator) !ba.OsteoAnchors {
        var anc_list: std.ArrayList(f32) = .empty;
        defer anc_list.deinit(gpa);
        try self.readPodList(f32, gpa, &anc_list);
        if (anc_list.items.len != ANCHOR_FLOATS) return error.InvalidAnchorLength;
        var anchors: ba.OsteoAnchors = undefined;
        var cur: usize = 0;
        abi.unpackVec3Struct(ba.OsteoAnchors, anc_list.items, &anchors, &cur);
        return anchors;
    }
    fn readBvh(self: *Reader, gpa: std.mem.Allocator) !bvh_mod.PartBarrierBvh {
        var bvh: bvh_mod.PartBarrierBvh = .{ .gpa = gpa, .bone_parts = @splat(.{}), .soft_parts = @splat(.{}) };
        errdefer bvh.deinit();
        for ([2]*[PART_COUNT]bvh_mod.PartTree{ &bvh.bone_parts, &bvh.soft_parts }) |arr| for (arr) |*pt| {
            try self.readPodList(bvh_mod.BvhTri, gpa, &pt.tris);
            try self.readPodList(bvh_mod.TriBounds, gpa, &pt.tri_bounds);
            try self.readPodList(bvh_mod.BvhNode, gpa, &pt.nodes);
        };
        return bvh;
    }
};

fn writeSnap(gpa: std.mem.Allocator, io: std.Io, path: []const u8, magic: u32, cap_hint: usize, pose: pose_mod.PoseResult, meshes: []const *const QuadMesh, strands: []const sys.AnatStrand, anchors: *const ba.OsteoAnchors, bvh: *const bvh_mod.PartBarrierBvh) !void {
    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(gpa);
    try buf.ensureTotalCapacity(gpa, cap_hint);
    try appendVal(&buf, gpa, magic);
    try appendVal(&buf, gpa, SNAP_FORMAT_VER);
    try appendVal(&buf, gpa, pose);
    for (meshes) |m| try appendMesh(&buf, gpa, m);
    try appendVal(&buf, gpa, @as(u32, @intCast(strands.len)));
    for (strands) |st| try appendVal(&buf, gpa, abi.AbiStrand.from(st));
    var anc_f: [ANCHOR_FLOATS]f32 = undefined;
    var cur: usize = 0;
    abi.packVec3Struct(ba.OsteoAnchors, anchors, &anc_f, &cur);
    try appendPodSlice(f32, &buf, gpa, &anc_f);
    try appendBvh(&buf, gpa, bvh);

    if (std.mem.lastIndexOfAny(u8, path, "/\\")) |slash| std.Io.Dir.cwd().createDirPath(io, path[0..slash]) catch {};
    var tmp_buf: [320]u8 = undefined;
    const salt: u32 = @truncate(@as(u96, @bitCast(std.Io.Clock.awake.now(io).nanoseconds)));
    const tmp_path = try std.fmt.bufPrint(&tmp_buf, "{s}.tmp.{x}", .{ path, salt });
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = tmp_path, .data = buf.items });
    std.Io.Dir.cwd().rename(tmp_path, std.Io.Dir.cwd(), path, io) catch {
        std.Io.Dir.cwd().deleteFile(io, tmp_path) catch {};
    };
}

pub fn saveBones(gpa: std.mem.Allocator, io: std.Io, path: []const u8, pose: pose_mod.PoseResult, bones_mesh: *const QuadMesh, bone_strands: []const sys.AnatStrand, anchors: *const ba.OsteoAnchors, bone_snapper: *const ba.BoneCortexSnapper) !void {
    try writeSnap(gpa, io, path, MAGIC_BONES, 8 * 1024 * 1024, pose, &.{bones_mesh}, bone_strands, anchors, &bone_snapper.bvh);
}

pub fn saveAnatomy(gpa: std.mem.Allocator, io: std.Io, path: []const u8, pose: pose_mod.PoseResult, bones_mesh: *const QuadMesh, muscles_mesh: *const QuadMesh, skin_lod1: *const QuadMesh, skin_lod2: *const QuadMesh, bone_strands: []const sys.AnatStrand, anchors: *const ba.OsteoAnchors, surface_snapper: *const ba.TissueSurfaceSnapper) !void {
    try writeSnap(gpa, io, path, MAGIC_ANAT, 24 * 1024 * 1024, pose, &.{ bones_mesh, muscles_mesh, skin_lod1, skin_lod2 }, bone_strands, anchors, &surface_snapper.bvh);
}

fn loadSnap(gpa: std.mem.Allocator, io: std.Io, path: []const u8, magic: u32, max_bytes: usize, comptime NM: usize) !struct { pose: pose_mod.PoseResult, meshes: [NM]QuadMesh, strands: std.ArrayList(sys.AnatStrand), anchors: ba.OsteoAnchors, bvh: bvh_mod.PartBarrierBvh } {
    const raw = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(max_bytes));
    defer gpa.free(raw);
    var rd: Reader = .{ .data = raw };
    if ((try rd.readVal(u32)) != magic or (try rd.readVal(u32)) != SNAP_FORMAT_VER) return error.InvalidSnapshotHeader;
    const pose = try rd.readVal(pose_mod.PoseResult);
    var meshes: [NM]QuadMesh = undefined;
    for (0..NM) |i| {
        errdefer for (meshes[0..i]) |*m| m.deinit();
        meshes[i] = try rd.readMesh(gpa);
    }
    errdefer for (&meshes) |*m| m.deinit();
    var strands = try rd.readStrands(gpa);
    errdefer strands.deinit(gpa);
    return .{ .pose = pose, .meshes = meshes, .strands = strands, .anchors = try rd.readAnchors(gpa), .bvh = try rd.readBvh(gpa) };
}

pub fn loadBones(gpa: std.mem.Allocator, io: std.Io, path: []const u8) !BonesSnapshot {
    const s = try loadSnap(gpa, io, path, MAGIC_BONES, 256 * 1024 * 1024, 1);
    return .{ .gpa = gpa, .pose = s.pose, .bones_mesh = s.meshes[0], .bone_strands = s.strands, .anchors = s.anchors, .bone_snapper = .{ .bvh = s.bvh } };
}

pub fn loadAnatomy(gpa: std.mem.Allocator, io: std.Io, path: []const u8) !AnatomySnapshot {
    const s = try loadSnap(gpa, io, path, MAGIC_ANAT, 512 * 1024 * 1024, 4);
    return .{ .gpa = gpa, .pose = s.pose, .bones_mesh = s.meshes[0], .muscles_mesh = s.meshes[1], .skin_lod1 = s.meshes[2], .skin_lod2 = s.meshes[3], .bone_strands = s.strands, .anchors = s.anchors, .surface_snapper = .{ .bvh = s.bvh } };
}
