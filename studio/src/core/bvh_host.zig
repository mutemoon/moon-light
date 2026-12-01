//! Pure Core-Layer C-ABI BVH Acceleration Table (`core/bvh_host.zig`).
//! Lives in `core/` so `anatomy/bvh.zig` and `anatomy/anchors.zig` remain 100% unidirectional (`anatomy -> core`)
//! while letting Debug micro-DLL part plugins execute ALL BVH builds & queries inside ReleaseFast `studio-runner.exe`!
const math = @import("ui_kit").math;
const qm = @import("quadmesh.zig");
const Vec3 = math.Vec3;

pub const AbiVec3 = extern struct {
    x: f32 = 0,
    y: f32 = 0,
    z: f32 = 0,

    pub inline fn from(v: Vec3) AbiVec3 {
        return .{ .x = v.x, .y = v.y, .z = v.z };
    }
    pub inline fn to(self: AbiVec3) Vec3 {
        return Vec3.init(self.x, self.y, self.z);
    }
};

pub const AbiVertex = extern struct {
    pos: [3]f32,
    uv: [2]f32,
    outline_w: f32,
    spec: f32,
    extra: f32,
    bones: [4]u8,
    weights: [4]f32,

    pub inline fn from(v: qm.Vertex) AbiVertex {
        return .{
            .pos = .{ v.pos.x, v.pos.y, v.pos.z },
            .uv = v.uv,
            .outline_w = v.outline_w,
            .spec = v.spec,
            .extra = v.extra,
            .bones = v.bones,
            .weights = v.weights,
        };
    }
    pub inline fn to(self: AbiVertex) qm.Vertex {
        return .{
            .pos = Vec3.init(self.pos[0], self.pos[1], self.pos[2]),
            .uv = self.uv,
            .outline_w = self.outline_w,
            .spec = self.spec,
            .extra = self.extra,
            .bones = self.bones,
            .weights = self.weights,
        };
    }
};

pub const AbiQuad = extern struct {
    v: [4]u32,
    crease: [4]f32,
    region: u8,
    _pad: [3]u8 = .{ 0, 0, 0 },

    pub inline fn from(q: qm.Quad) AbiQuad {
        return .{
            .v = q.v,
            .crease = q.crease,
            .region = @intFromEnum(q.region),
        };
    }
    pub inline fn to(self: AbiQuad) qm.Quad {
        return .{
            .v = self.v,
            .crease = self.crease,
            .region = @enumFromInt(self.region),
        };
    }
};

pub const AbiTriHit = extern struct {
    found: u8 = 0,
    kind: u8 = 0,
    _pad: [2]u8 = .{ 0, 0 },
    signed_dist: f32 = 1e6,
    abs_dist2: f32 = 1e12,
    closest: AbiVec3 = .{},
    normal: AbiVec3 = .{ .x = 0, .y = 1, .z = 0 },
};

pub const AbiSurfaceHit = extern struct {
    found: u8 = 0,
    _pad: [3]u8 = .{ 0, 0, 0 },
    signed_t: f32 = 0,
    normal: AbiVec3 = .{ .x = 0, .y = 1, .z = 0 },
};

pub const AbiSurfaceSnap = extern struct {
    found: u8 = 0,
    kind: u8 = 1,
    _pad: [2]u8 = .{ 0, 0 },
    surface_pos: AbiVec3 = .{},
    lifted_pos: AbiVec3 = .{},
    normal: AbiVec3 = .{ .x = 0, .y = 0, .z = 1 },
    shift_mm: f32 = 0,
    gap_mm: f32 = 0,
};

pub const HostBvhApi = extern struct {
    bone_snap_to_cortex: *const fn (?*anyopaque, AbiVec3, u16, f32, u8, AbiVec3) callconv(.c) AbiVec3,
    bone_push_outside: *const fn (?*anyopaque, AbiVec3, u16, f32, u8, AbiVec3) callconv(.c) AbiVec3,
    bone_wrap_curve: *const fn (?*anyopaque, [*]AbiVec3, usize, u16, f32, u8, AbiVec3, usize) callconv(.c) void,
    bone_measure_gap_mm: *const fn (?*anyopaque, AbiVec3, u16) callconv(.c) f32,
    surface_snap_outer: *const fn (?*anyopaque, AbiVec3, u16, f32, AbiVec3) callconv(.c) AbiSurfaceSnap,
    layer_bvh_create: *const fn (?*anyopaque, [*]const AbiVertex, usize, [*]const AbiQuad, usize, u8) callconv(.c) ?*anyopaque,
    layer_bvh_destroy: *const fn (?*anyopaque, ?*anyopaque) callconv(.c) void,
    layer_bvh_query_outermost: *const fn (?*anyopaque, ?*anyopaque, u16, AbiVec3, AbiVec3, f32, f32) callconv(.c) AbiSurfaceHit,
    layer_bvh_query_parts_soft: *const fn (?*anyopaque, ?*anyopaque, u16, AbiVec3, AbiVec3, f32) callconv(.c) AbiTriHit,
    layer_bvh_query_nearest: *const fn (?*anyopaque, ?*anyopaque, u16, AbiVec3, u8, AbiVec3, f32) callconv(.c) AbiTriHit,
};
