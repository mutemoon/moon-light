//! Strict C-ABI Plugin Interface (`pipeline/plugin_abi.zig`) between the ReleaseFast Resident Host (`studio-runner.exe`)
//! and Ultra-Fast Single-Part Hot-Reload DLLs (`part_<name>.dll`, compiled in Debug in ~1s with zero Vulkan/UI/c.h!).
//!
//! Guarantees 100% identical binary layout across Debug DLL <-> ReleaseFast EXE:
//!   - Every struct crossing the DLL boundary is `extern struct` (pure C layout, zero Zig struct reordering!).
//!   - Every BVH query and temporary layer BVH build runs inside the ReleaseFast Host via `HostBvhApi` function pointers!
//!   - `OsteoAnchors` is packed/unpacked automatically via comptime field reflection into flat `[ANCHOR_FLOAT_COUNT]f32`!
//!   - All returned geometry/strands are written via `HostEmitApi` callbacks so the Host owns 100% of allocations!
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const params_mod = @import("../core/params.zig");
const qm = @import("../core/quadmesh.zig");
const bvh_host = @import("../core/bvh_host.zig");
const sys = @import("../anatomy/system.zig");

const Vec3 = math.Vec3;

pub const ABI_VERSION: u32 = 2;
pub const AbiVec3 = bvh_host.AbiVec3;
pub const AbiVertex = bvh_host.AbiVertex;
pub const AbiQuad = bvh_host.AbiQuad;
pub const AbiTriHit = bvh_host.AbiTriHit;
pub const AbiSurfaceHit = bvh_host.AbiSurfaceHit;
pub const AbiSurfaceSnap = bvh_host.AbiSurfaceSnap;
pub const HostBvhApi = bvh_host.HostBvhApi;

pub const PartKind = enum(u8) {
    bone_skull = 0,
    bone_thorax = 1,
    bone_pelvis = 2,
    bone_arm = 3,
    bone_leg = 4,
    muscle_head_neck = 5,
    muscle_torso_front = 6,
    muscle_torso_back = 7,
    muscle_arm = 8,
    muscle_leg = 9,
    fat = 10,
    veins = 11,
    skin = 12,
    hair = 13,
    skeleton = 14,

    pub fn parse(name: []const u8) ?PartKind {
        inline for (std.enums.values(PartKind)) |v| {
            if (std.mem.eql(u8, name, @tagName(v))) return v;
        }
        return null;
    }

    pub fn needsBonesSnap(self: PartKind) bool {
        return switch (self) {
            .muscle_head_neck, .muscle_torso_front, .muscle_torso_back, .muscle_arm, .muscle_leg => true,
            else => false,
        };
    }

    pub fn needsAnatomySnap(self: PartKind) bool {
        return switch (self) {
            .fat, .veins, .skin, .hair => true,
            else => false,
        };
    }

    pub fn isBone(self: PartKind) bool {
        return @intFromEnum(self) <= @intFromEnum(PartKind.bone_leg) or self == .skeleton;
    }

    pub fn isMuscle(self: PartKind) bool {
        return @intFromEnum(self) >= @intFromEnum(PartKind.muscle_head_neck) and
            @intFromEnum(self) <= @intFromEnum(PartKind.muscle_leg);
    }
};

pub const AbiStrand = extern struct {
    name: [48]u8 = @splat(0),
    name_len: u8 = 0,
    layer: u8 = 0,
    n_pts: u8 = 0,
    radial_segs: u8 = 8,
    pts: [sys.MAX_STATIONS][3]f32 = @splat(.{ 0, 0, 0 }),
    ru: [sys.MAX_STATIONS]f32 = @splat(0),
    rv: [sys.MAX_STATIONS]f32 = @splat(0),
    up_hint: [3]f32 = .{ 0, 0, 1 },
    tendon_start: f32 = 0.0,
    tendon_end: f32 = 1.0,
    skin_blend: f32 = 0.012,
    supports_skin: u8 = 1,
    visible: u8 = 1,
    part_mask: u16 = 0,

    pub fn from(st: sys.AnatStrand) AbiStrand {
        var out: AbiStrand = .{
            .layer = @intFromEnum(st.layer),
            .n_pts = @intCast(@min(st.n_pts, sys.MAX_STATIONS)),
            .radial_segs = st.radial_segs,
            .ru = st.ru,
            .rv = st.rv,
            .up_hint = .{ st.up_hint.x, st.up_hint.y, st.up_hint.z },
            .tendon_start = st.tendon_start,
            .tendon_end = st.tendon_end,
            .skin_blend = st.skin_blend,
            .supports_skin = if (st.supports_skin) 1 else 0,
            .visible = if (st.visible) 1 else 0,
            .part_mask = st.part_mask,
        };
        const nl = @min(st.name.len, out.name.len);
        @memcpy(out.name[0..nl], st.name[0..nl]);
        out.name_len = @intCast(nl);
        for (0..sys.MAX_STATIONS) |i| {
            out.pts[i] = .{ st.pts[i].x, st.pts[i].y, st.pts[i].z };
        }
        return out;
    }

    pub fn to(self: *const AbiStrand) sys.AnatStrand {
        var out: sys.AnatStrand = .{
            .name = "cached_strand",
            .layer = @enumFromInt(self.layer),
            .n_pts = self.n_pts,
            .pts = undefined,
            .ru = self.ru,
            .rv = self.rv,
            .up_hint = Vec3.init(self.up_hint[0], self.up_hint[1], self.up_hint[2]),
            .radial_segs = self.radial_segs,
            .tendon_start = self.tendon_start,
            .tendon_end = self.tendon_end,
            .skin_blend = self.skin_blend,
            .supports_skin = (self.supports_skin != 0),
            .visible = (self.visible != 0),
            .part_mask = self.part_mask,
        };
        for (0..sys.MAX_STATIONS) |i| {
            out.pts[i] = Vec3.init(self.pts[i][0], self.pts[i][1], self.pts[i][2]);
        }
        return out;
    }
};

pub const AbiParams = extern struct {
    preset: u8,
    pose_kind: u8,
    style_mode: u8,
    include_hair: u8,
    snap_to_bone: u8,
    snap_to_muscle: u8,
    _pad: [2]u8 = .{ 0, 0 },
    // Global (7)
    sex: f32,
    stylize_anime: f32,
    height_scale: f32,
    head_scale: f32,
    leg_ratio: f32,
    arm_ratio: f32,
    arm_a_pose_deg: f32,
    // Bone (12)
    robustness: f32,
    shoulder_width: f32,
    ribcage_width: f32,
    ribcage_depth: f32,
    pelvis_width: f32,
    pelvis_tilt_deg: f32,
    spine_lordosis: f32,
    clavicle_curve: f32,
    cranium_width: f32,
    jaw_width: f32,
    neck_length: f32,
    neck_incline_deg: f32,
    joint_flare: f32,
    // Muscle (12)
    mass: f32,
    belly_bulge: f32,
    belly_width: f32,
    definition: f32,
    tendon_bias: f32,
    tendon_scale: f32,
    fascicle_relief: f32,
    bone_clearance_mm: f32,
    region_head_neck: f32,
    region_torso: f32,
    region_arm: f32,
    region_leg: f32,
    // Fat (9)
    body_fat_pct: f32,
    gynoid_bias: f32,
    surface_offset_mm: f32,
    pad_softness: f32,
    buccal: f32,
    mammary: f32,
    abdominal: f32,
    gluteal: f32,
    limb: f32,
    // Skin (3)
    tightness: f32,
    laxity: f32,
    bend_stiffness: f32,

    pub fn from(p: params_mod.AnatomyParams, pose_kind_u8: u8) AbiParams {
        return .{
            .preset = @intFromEnum(p.preset),
            .pose_kind = pose_kind_u8,
            .style_mode = @intFromEnum(p.skin.style_mode),
            .include_hair = if (p.skin.include_hair) 1 else 0,
            .snap_to_bone = if (p.muscle.snap_to_bone) 1 else 0,
            .snap_to_muscle = if (p.fat.snap_to_muscle) 1 else 0,
            .sex = p.global.sex,
            .stylize_anime = p.global.stylize_anime,
            .height_scale = p.global.height_scale,
            .head_scale = p.global.head_scale,
            .leg_ratio = p.global.leg_ratio,
            .arm_ratio = p.global.arm_ratio,
            .arm_a_pose_deg = p.global.arm_a_pose_deg,
            .robustness = p.bone.robustness,
            .shoulder_width = p.bone.shoulder_width,
            .ribcage_width = p.bone.ribcage_width,
            .ribcage_depth = p.bone.ribcage_depth,
            .pelvis_width = p.bone.pelvis_width,
            .pelvis_tilt_deg = p.bone.pelvis_tilt_deg,
            .spine_lordosis = p.bone.spine_lordosis,
            .clavicle_curve = p.bone.clavicle_curve,
            .cranium_width = p.bone.cranium_width,
            .jaw_width = p.bone.jaw_width,
            .neck_length = p.bone.neck_length,
            .neck_incline_deg = p.bone.neck_incline_deg,
            .joint_flare = p.bone.joint_flare,
            .mass = p.muscle.mass,
            .belly_bulge = p.muscle.belly_bulge,
            .belly_width = p.muscle.belly_width,
            .definition = p.muscle.definition,
            .tendon_bias = p.muscle.tendon_bias,
            .tendon_scale = p.muscle.tendon_scale,
            .fascicle_relief = p.muscle.fascicle_relief,
            .bone_clearance_mm = p.muscle.bone_clearance_mm,
            .region_head_neck = p.muscle.region_head_neck,
            .region_torso = p.muscle.region_torso,
            .region_arm = p.muscle.region_arm,
            .region_leg = p.muscle.region_leg,
            .body_fat_pct = p.fat.body_fat_pct,
            .gynoid_bias = p.fat.gynoid_bias,
            .surface_offset_mm = p.fat.surface_offset_mm,
            .pad_softness = p.fat.pad_softness,
            .buccal = p.fat.buccal,
            .mammary = p.fat.mammary,
            .abdominal = p.fat.abdominal,
            .gluteal = p.fat.gluteal,
            .limb = p.fat.limb,
            .tightness = p.skin.tightness,
            .laxity = p.skin.laxity,
            .bend_stiffness = p.skin.bend_stiffness,
        };
    }

    pub fn toAnatomyParams(self: AbiParams) params_mod.AnatomyParams {
        return .{
            .preset = @enumFromInt(self.preset),
            .global = .{
                .sex = self.sex,
                .stylize_anime = self.stylize_anime,
                .height_scale = self.height_scale,
                .head_scale = self.head_scale,
                .leg_ratio = self.leg_ratio,
                .arm_ratio = self.arm_ratio,
                .arm_a_pose_deg = self.arm_a_pose_deg,
            },
            .bone = .{
                .robustness = self.robustness,
                .shoulder_width = self.shoulder_width,
                .ribcage_width = self.ribcage_width,
                .ribcage_depth = self.ribcage_depth,
                .pelvis_width = self.pelvis_width,
                .pelvis_tilt_deg = self.pelvis_tilt_deg,
                .spine_lordosis = self.spine_lordosis,
                .clavicle_curve = self.clavicle_curve,
                .cranium_width = self.cranium_width,
                .jaw_width = self.jaw_width,
                .neck_length = self.neck_length,
                .neck_incline_deg = self.neck_incline_deg,
                .joint_flare = self.joint_flare,
            },
            .muscle = .{
                .mass = self.mass,
                .belly_bulge = self.belly_bulge,
                .belly_width = self.belly_width,
                .definition = self.definition,
                .tendon_bias = self.tendon_bias,
                .tendon_scale = self.tendon_scale,
                .fascicle_relief = self.fascicle_relief,
                .bone_clearance_mm = self.bone_clearance_mm,
                .snap_to_bone = (self.snap_to_bone != 0),
                .region_head_neck = self.region_head_neck,
                .region_torso = self.region_torso,
                .region_arm = self.region_arm,
                .region_leg = self.region_leg,
            },
            .fat = .{
                .body_fat_pct = self.body_fat_pct,
                .gynoid_bias = self.gynoid_bias,
                .surface_offset_mm = self.surface_offset_mm,
                .snap_to_muscle = (self.snap_to_muscle != 0),
                .pad_softness = self.pad_softness,
                .buccal = self.buccal,
                .mammary = self.mammary,
                .abdominal = self.abdominal,
                .gluteal = self.gluteal,
                .limb = self.limb,
            },
            .skin = .{
                .tightness = self.tightness,
                .laxity = self.laxity,
                .bend_stiffness = self.bend_stiffness,
                .include_hair = (self.include_hair != 0),
                .style_mode = @enumFromInt(self.style_mode),
            },
        };
    }
};

pub const HostEmitApi = extern struct {
    emit_mesh: *const fn (?*anyopaque, [*]const AbiVertex, usize, [*]const AbiQuad, usize) callconv(.c) i32,
    emit_strands: *const fn (?*anyopaque, [*]const AbiStrand, usize) callconv(.c) i32,
};

pub const AbiPartRequest = extern struct {
    abi_version: u32 = ABI_VERSION,
    part_kind: u8,
    _pad: [3]u8 = .{ 0, 0, 0 },
    params: AbiParams,
    /// Optional flat packed `OsteoAnchors` floats from Host L1 snapshot (len == 0 if none)
    anchors_ptr: ?[*]const f32 = null,
    anchors_len: usize = 0,
    /// Posed skin matrices from Host (flat 20 * 16 floats) + y_shift so plugin matches Host pose 1:1!
    has_pose_mats: u8 = 0,
    _pad2: [3]u8 = .{ 0, 0, 0 },
    pose_y_shift: f32 = 0.0,
    pose_mats: [spec.bone_count][16]f32 = @splat(@splat(0)),
    bvh_api: ?*const HostBvhApi = null,
    bvh_ctx: ?*anyopaque = null,
    emit_api: *const HostEmitApi,
    emit_ctx: ?*anyopaque = null,
};

pub const AbiPartResult = extern struct {
    part_count: u32 = 0,
    attach_samples: u32 = 0,
    mean_gap_mm: f32 = 0.0,
    max_gap_mm: f32 = 0.0,
    achilles_w_mm: f32 = 0.0,
    patellar_w_mm: f32 = 0.0,
    biceps_distal_w_mm: f32 = 0.0,
    wrist_flexor_w_mm: f32 = 0.0,
    non_manifold_edges: u32 = 0,
    degenerate_quads: u32 = 0,
    worst_name: [64]u8 = @splat(0),
    worst_name_len: u8 = 0,
    _pad: [3]u8 = .{ 0, 0, 0 },
};

pub const BuildPartFn = *const fn (*const AbiPartRequest, *AbiPartResult) callconv(.c) i32;

/// Comptime recursive float counter & flat serializer for ANY struct containing only `Vec3` and arrays of `Vec3`
/// (e.g. `OsteoAnchors`). Zero manual field lists and 100% immune to Debug vs ReleaseFast layout differences!
pub fn countVec3Floats(comptime T: type) usize {
    if (T == Vec3) return 3;
    return switch (@typeInfo(T)) {
        .array => |arr| arr.len * countVec3Floats(arr.child),
        .@"struct" => |st| blk: {
            var total: usize = 0;
            inline for (st.field_types) |ft| total += countVec3Floats(ft);
            break :blk total;
        },
        else => @compileError("Unsupported field type in flat Vec3 packer: " ++ @typeName(T)),
    };
}

pub fn packVec3Struct(comptime T: type, val: *const T, out: []f32, cursor: *usize) void {
    if (T == Vec3) {
        out[cursor.* + 0] = val.x;
        out[cursor.* + 1] = val.y;
        out[cursor.* + 2] = val.z;
        cursor.* += 3;
        return;
    }
    switch (@typeInfo(T)) {
        .array => |arr| {
            for (0..arr.len) |i| packVec3Struct(arr.child, &val.*[i], out, cursor);
        },
        .@"struct" => |st| {
            inline for (st.field_names, st.field_types) |fname, ftype| {
                packVec3Struct(ftype, &@field(val.*, fname), out, cursor);
            }
        },
        else => @compileError("Unsupported field type in flat Vec3 packer"),
    }
}

pub fn unpackVec3Struct(comptime T: type, in_buf: []const f32, val: *T, cursor: *usize) void {
    if (T == Vec3) {
        val.* = Vec3.init(in_buf[cursor.* + 0], in_buf[cursor.* + 1], in_buf[cursor.* + 2]);
        cursor.* += 3;
        return;
    }
    switch (@typeInfo(T)) {
        .array => |arr| {
            for (0..arr.len) |i| unpackVec3Struct(arr.child, in_buf, &val.*[i], cursor);
        },
        .@"struct" => |st| {
            inline for (st.field_names, st.field_types) |fname, ftype| {
                unpackVec3Struct(ftype, in_buf, &@field(val.*, fname), cursor);
            }
        },
        else => @compileError("Unsupported field type in flat Vec3 unpacker"),
    }
}
