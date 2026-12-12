const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const anchors_mod = @import("anchors.zig");
const Vec3 = math.Vec3;

pub const SculptStage = enum(u8) {
    blueprint = 0,
    bones = 1,
    bone_anchors = 2,
    muscle_paths = 3,
    muscles = 4,
    fat_attach = 5,
    skin_wrap = 6,
    styled_final = 7,

    pub const count: usize = 8;
    pub const labels = [count][]const u8{ "0 骨标蓝图", "1 骨骼雕刻", "2 骨皮质锚点", "3 肌骨附着链", "4 肌肉雕刻", "5 肌表脂肪附着", "6 静脉与真皮包覆", "7 风格编译成片" };
    const notes = [count][]const u8{
        "输入: 全局生物与骨骼参数 -> 计算 ANSUR II 20关节骨架与人体解剖标高框架",
        "输入: Step 0 骨架 + L1 骨骼参数 -> 5区 SDF 雕刻出24万面实体骨骼 (青->金箭头示骨标位移)",
        "输入: Step 1 重雕骨骼实体 -> 提取骨性附着锚点并建 L1 骨皮质 BVH (非写死坐标)",
        "输入: Step 2 新骨锚点 + 骨皮质 BVH -> 吸附肌肉起止点到新骨面并绕凸骨防穿模",
        "输入: Step 3 骨面吸附路径 + L2 肌肉参数 -> 沿新路径雕刻232块肌腹与珍珠白肌腱",
        "输入: Step 1 骨骼 + Step 4 新肌肉外表面 BVH -> 脂肪垫采样肌膜外表面并沿法线抬升附着",
        "输入: L1骨 + L2肌 + L3脂 10区 BVH -> 铺设L4浅静脉并执行 XPBD 弹性真皮膜物理包覆",
        "输入: L5 物理包裹真皮 + 风格参数 -> 编译代理法线、Face SDF、彩色描边与导引毛发",
    };
    pub fn shortLabel(self: SculptStage) []const u8 {
        return labels[@backingInt(self)];
    }
    pub fn causalNote(self: SculptStage) []const u8 {
        return notes[@backingInt(self)];
    }
};

pub const BoneRegionId = enum(u8) { skull = 0, thorax = 1, pelvis = 2, arm = 3, leg = 4 };
pub const MuscleRegionId = enum(u8) { head_neck = 0, torso_front = 1, torso_back = 2, arm = 3, leg = 4 };
pub const JointLink = struct { parent: Vec3, child: Vec3, base_parent: Vec3, base_child: Vec3 };
pub const BonePartRange = struct { region: BoneRegionId, quad_start: u32 = 0, quad_count: u32 = 0 };
pub const AnchorSample = struct { group: BoneRegionId, pos: Vec3, baseline: Vec3, shift_mm: f32 };
pub const MAX_SPINE_SAMPLES: usize = 10;

pub const MuscleTrace = struct {
    name: []const u8,
    region: MuscleRegionId = .torso_front,
    quad_start: u32 = 0,
    quad_count: u32 = 0,
    raw_origin: Vec3 = .{},
    snapped_origin: Vec3 = .{},
    raw_insert: Vec3 = .{},
    snapped_insert: Vec3 = .{},
    spine_n: u8 = 0,
    spine: [MAX_SPINE_SAMPLES]Vec3 = @splat(.{}),
    snap_shift_mm: f32 = 0.0,
    bone_gap_mm: f32 = 0.0,
};

pub const FatTrace = struct {
    name: []const u8,
    quad_start: u32 = 0,
    quad_count: u32 = 0,
    raw_pts: [3]Vec3 = @splat(.{}),
    surface_pts: [3]Vec3 = @splat(.{}),
    surface_normals: [3]Vec3 = @splat(Vec3.init(0, 0, 1)),
    final_pts: [3]Vec3 = @splat(.{}),
    support_kind: [3]u8 = .{ 1, 1, 1 },
    attach_shift_mm: f32 = 0.0,
    surface_gap_mm: f32 = 0.0,
};

pub const TraceStats = struct {
    anchor_count: usize = 0,
    mean_anchor_shift_mm: f32 = 0.0,
    max_anchor_shift_mm: f32 = 0.0,
    muscle_trace_count: usize = 0,
    mean_muscle_snap_mm: f32 = 0.0,
    max_muscle_snap_mm: f32 = 0.0,
    fat_pad_count: usize = 0,
    fat_muscle_supported: usize = 0,
    fat_bone_supported: usize = 0,
    mean_fat_shift_mm: f32 = 0.0,
    mean_fat_gap_mm: f32 = 0.0,
};

pub const SculptTrace = struct {
    gpa: std.mem.Allocator,
    joints: [spec.bone_count]Vec3 = @splat(.{}),
    baseline_joints: [spec.bone_count]Vec3 = @splat(.{}),
    joint_links: std.ArrayList(JointLink) = .empty,
    bone_parts: [5]BonePartRange = .{ .{ .region = .skull }, .{ .region = .thorax }, .{ .region = .pelvis }, .{ .region = .arm }, .{ .region = .leg } },
    anchors: std.ArrayList(AnchorSample) = .empty,
    muscles: std.ArrayList(MuscleTrace) = .empty,
    fats: std.ArrayList(FatTrace) = .empty,
    current_muscle_region: MuscleRegionId = .head_neck,
    stats: TraceStats = .{},

    pub fn init(gpa: std.mem.Allocator) SculptTrace {
        return .{ .gpa = gpa };
    }
    pub fn deinit(self: *SculptTrace) void {
        self.joint_links.deinit(self.gpa);
        self.anchors.deinit(self.gpa);
        self.muscles.deinit(self.gpa);
        self.fats.deinit(self.gpa);
    }
    pub fn clearAll(self: *SculptTrace) void {
        self.joint_links.clearRetainingCapacity();
        self.anchors.clearRetainingCapacity();
        self.muscles.clearRetainingCapacity();
        self.fats.clearRetainingCapacity();
        for (&self.bone_parts) |*bp| {
            bp.quad_start = 0;
            bp.quad_count = 0;
        }
        self.stats = .{};
    }
    pub fn clearFromMuscles(self: *SculptTrace) void {
        self.muscles.clearRetainingCapacity();
        self.fats.clearRetainingCapacity();
    }
    pub fn clearFromFat(self: *SculptTrace) void {
        self.fats.clearRetainingCapacity();
    }
    pub fn cloneFrom(self: *SculptTrace, src: *const SculptTrace) !void {
        self.joints = src.joints;
        self.baseline_joints = src.baseline_joints;
        self.bone_parts = src.bone_parts;
        self.current_muscle_region = src.current_muscle_region;
        self.stats = src.stats;
        inline for (.{ "joint_links", "anchors", "muscles", "fats" }) |fname| {
            @field(self, fname).clearRetainingCapacity();
            try @field(self, fname).appendSlice(self.gpa, @field(src, fname).items);
        }
    }
    pub fn recordJoints(self: *SculptTrace, cur: [spec.bone_count]Vec3, base: [spec.bone_count]Vec3) !void {
        self.joints = cur;
        self.baseline_joints = base;
        self.joint_links.clearRetainingCapacity();
        for (1..spec.bone_count) |bi| {
            const pi = spec.CharSpec.bone_parent[bi];
            try self.joint_links.append(self.gpa, .{ .parent = cur[pi], .child = cur[bi], .base_parent = base[pi], .base_child = base[bi] });
        }
    }
    fn pushAnchor(self: *SculptTrace, group: BoneRegionId, p: Vec3, base_p: Vec3) !void {
        const d = p.sub(base_p);
        try self.anchors.append(self.gpa, .{ .group = group, .pos = p, .baseline = base_p, .shift_mm = @sqrt(d.dot(d)) * 1000.0 });
    }
    fn pushSideField(self: *SculptTrace, group: BoneRegionId, cur: *const anchors_mod.OsteoAnchors, base: *const anchors_mod.OsteoAnchors, si: usize, comptime fname: []const u8, comptime idx: ?usize) !void {
        const a = @field(cur, fname)[si];
        const b = @field(base, fname)[si];
        try self.pushAnchor(group, if (idx) |i| a[i] else a, if (idx) |i| b[i] else b);
    }
    const side_tables = .{
        .{ .skull, .{ .{ "mastoid", null }, .{ "gonial_angle", null }, .{ "zygomatic_arch", 0 }, .{ "zygomatic_arch", 3 }, .{ "temporal_line", 2 } } },
        .{ .pelvis, .{ .{ "asis", null }, .{ "psis", null }, .{ "aiis", null }, .{ "iliac_crest", 4 }, .{ "ischial_tub", null }, .{ "acetabulum_sup", null } } },
        .{ .arm, .{ .{ "clavicle_curve", 0 }, .{ "clavicle_curve", 3 }, .{ "acromion", null }, .{ "coracoid", null }, .{ "scapula_inf", null }, .{ "scapula_spine", 2 }, .{ "hum_head", null }, .{ "deltoid_tub", null }, .{ "hum_lat_epi", null }, .{ "hum_med_epi", null }, .{ "olecranon", null }, .{ "radial_styloid", null }, .{ "ulnar_styloid", null } } },
        .{ .leg, .{ .{ "greater_troch", null }, .{ "fem_lat_condyle", null }, .{ "fem_med_condyle", null }, .{ "patella_center", null }, .{ "tibial_tub", null }, .{ "gerdy_tub", null }, .{ "fibular_head", null }, .{ "med_malleolus", null }, .{ "lat_malleolus", null }, .{ "calcaneal_tub", null }, .{ "mt_head_dorsal", 0 }, .{ "mt_head_dorsal", 4 } } },
    };
    pub fn recordOsteoAnchors(self: *SculptTrace, cur: *const anchors_mod.OsteoAnchors, base: *const anchors_mod.OsteoAnchors) !void {
        self.anchors.clearRetainingCapacity();
        inline for (.{ "inion", "chin_menton", "hyoid" }) |f| try self.pushAnchor(.skull, @field(cur, f), @field(base, f));
        for (0..2) |si| inline for (side_tables[0][1]) |it| try self.pushSideField(.skull, cur, base, si, it[0], it[1]);
        for ([_]usize{ 0, 3, 6, 9, 12, 15, 18, 21, 23 }) |vi| try self.pushAnchor(.thorax, cur.spinous[vi], base.spinous[vi]);
        for ([_]usize{ 0, 2, 5 }) |si| try self.pushAnchor(.thorax, cur.sternum_line[si], base.sternum_line[si]);
        for (0..2) |si| {
            for ([_]usize{ 0, 2, 4, 7 }) |ri| try self.pushAnchor(.thorax, cur.rib_lat[si][ri], base.rib_lat[si][ri]);
            try self.pushAnchor(.thorax, cur.costal_arch[si][2], base.costal_arch[si][2]);
        }
        try self.pushAnchor(.pelvis, cur.pubic_symphysis, base.pubic_symphysis);
        try self.pushAnchor(.pelvis, cur.sacrum_crest[1], base.sacrum_crest[1]);
        inline for (1..side_tables.len) |gi| {
            const grp = side_tables[gi];
            for (0..2) |si| inline for (grp[1]) |it| try self.pushSideField(grp[0], cur, base, si, it[0], it[1]);
        }
    }
    fn meanAndMax(items: anytype, comptime fld: []const u8) struct { mean: f32, max: f32 } {
        if (items.len == 0) return .{ .mean = 0, .max = 0 };
        var sum: f64 = 0;
        var mx: f32 = 0;
        for (items) |it| {
            const v = @field(it, fld);
            sum += v;
            mx = @max(mx, v);
        }
        return .{ .mean = @floatCast(sum / @as(f64, @floatFromInt(items.len))), .max = mx };
    }
    pub fn finalizeStats(self: *SculptTrace) void {
        const am = meanAndMax(self.anchors.items, "shift_mm");
        const mm = meanAndMax(self.muscles.items, "snap_shift_mm");
        var st: TraceStats = .{ .anchor_count = self.anchors.items.len, .mean_anchor_shift_mm = am.mean, .max_anchor_shift_mm = am.max, .muscle_trace_count = self.muscles.items.len, .mean_muscle_snap_mm = mm.mean, .max_muscle_snap_mm = mm.max, .fat_pad_count = self.fats.items.len };
        if (st.fat_pad_count > 0) {
            var sum_shift: f64 = 0;
            var sum_gap: f64 = 0;
            for (self.fats.items) |f| {
                sum_shift += f.attach_shift_mm;
                sum_gap += f.surface_gap_mm;
                var musc_hits: usize = 0;
                for (f.support_kind) |sk| musc_hits += @intFromBool(sk == 1);
                if (musc_hits >= 2) st.fat_muscle_supported += 1 else st.fat_bone_supported += 1;
            }
            const inv = 1.0 / @as(f64, @floatFromInt(st.fat_pad_count));
            st.mean_fat_shift_mm = @floatCast(sum_shift * inv);
            st.mean_fat_gap_mm = @floatCast(sum_gap * inv);
        }
        self.stats = st;
    }
    pub fn applyYShift(self: *SculptTrace, dy: f32) void {
        if (@abs(dy) <= 1e-6) return;
        for (&self.joints) |*p| p.y += dy;
        for (&self.baseline_joints) |*p| p.y += dy;
        for (self.joint_links.items) |*jl| inline for (.{ "parent", "child", "base_parent", "base_child" }) |f| {
            @field(jl, f).y += dy;
        };
        for (self.anchors.items) |*a| {
            a.pos.y += dy;
            a.baseline.y += dy;
        }
        for (self.muscles.items) |*m| {
            inline for (.{ "raw_origin", "snapped_origin", "raw_insert", "snapped_insert" }) |f| @field(m, f).y += dy;
            for (0..m.spine_n) |i| m.spine[i].y += dy;
        }
        for (self.fats.items) |*f| for (0..3) |i| inline for (.{ "raw_pts", "surface_pts", "final_pts" }) |fnm| {
            @field(f, fnm)[i].y += dy;
        };
    }
};
