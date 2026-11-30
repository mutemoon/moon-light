//! Sculpt Process & Causal Provenance Tracer (`anatomy/trace.zig`).
//! Records TRUE geometric provenance at every stage of the pipeline:
//!   Step 0 (Blueprint): ANSUR II joints & stature/breadth landmarks
//!   Step 1 (Bones):     Per-region L1 bone mesh ranges + parameter displacement from preset baseline
//!   Step 2 (Anchors):   Cortical OsteoAnchors extracted directly from sculpted L1 bones (+ shift vs baseline)
//!   Step 3 (M-Paths):   L2 muscle origin/insertion BVH snaps onto L1 cortex + bone-wrapping spine curves
//!   Step 4 (Muscles):   Per-muscle sculpted quad ranges growing along Step 3 trajectories
//!   Step 5 (Fat):       L3 adipose pads sampling newly sculpted L2 muscle + L1 bone outer surface & lifting along surface normal
//!   Step 6 (Skin):      L4 superficial veins & L5 XPBD elastic skin wrap over L1-L3
//!   Step 7 (Final):     L6 style compilation (proxy face normals, Face SDF, colored outlines, hair)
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

    pub fn shortLabel(self: SculptStage) []const u8 {
        return switch (self) {
            .blueprint => "0 骨标蓝图",
            .bones => "1 骨骼雕刻",
            .bone_anchors => "2 骨皮质锚点",
            .muscle_paths => "3 肌骨附着链",
            .muscles => "4 肌肉雕刻",
            .fat_attach => "5 肌表脂肪附着",
            .skin_wrap => "6 静脉与真皮包覆",
            .styled_final => "7 风格编译成片",
        };
    }

    pub fn causalNote(self: SculptStage) []const u8 {
        return switch (self) {
            .blueprint => "输入: 全局生物与骨骼参数 -> 计算 ANSUR II 20关节骨架与人体解剖标高框架",
            .bones => "输入: Step 0 骨架 + L1 骨骼参数 -> 5区 SDF 雕刻出24万面实体骨骼 (青->金箭头示骨标位移)",
            .bone_anchors => "输入: Step 1 重雕骨骼实体 -> 提取骨性附着锚点并建 L1 骨皮质 BVH (非写死坐标)",
            .muscle_paths => "输入: Step 2 新骨锚点 + 骨皮质 BVH -> 吸附肌肉起止点到新骨面并绕凸骨防穿模",
            .muscles => "输入: Step 3 骨面吸附路径 + L2 肌肉参数 -> 沿新路径雕刻232块肌腹与珍珠白肌腱",
            .fat_attach => "输入: Step 1 骨骼 + Step 4 新肌肉外表面 BVH -> 脂肪垫采样肌膜外表面并沿法线抬升附着",
            .skin_wrap => "输入: L1骨 + L2肌 + L3脂 10区 BVH -> 铺设L4浅静脉并执行 XPBD 弹性真皮膜物理包覆",
            .styled_final => "输入: L5 物理包裹真皮 + 风格参数 -> 编译代理法线、Face SDF、彩色描边与导引毛发",
        };
    }
};

pub const BoneRegionId = enum(u8) {
    skull = 0,
    thorax = 1,
    pelvis = 2,
    arm = 3,
    leg = 4,
};

pub const MuscleRegionId = enum(u8) {
    head_neck = 0,
    torso_front = 1,
    torso_back = 2,
    arm = 3,
    leg = 4,
};

pub const JointLink = struct {
    parent: Vec3,
    child: Vec3,
    base_parent: Vec3,
    base_child: Vec3,
};

pub const BonePartRange = struct {
    region: BoneRegionId,
    quad_start: u32 = 0,
    quad_count: u32 = 0,
};

pub const AnchorSample = struct {
    group: BoneRegionId,
    pos: Vec3,
    baseline: Vec3,
    shift_mm: f32,
};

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
    /// 0 = bone cortex support, 1 = L2 sculpted muscle fascia support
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
    bone_parts: [5]BonePartRange = .{
        .{ .region = .skull },
        .{ .region = .thorax },
        .{ .region = .pelvis },
        .{ .region = .arm },
        .{ .region = .leg },
    },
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

    /// Lightweight ~50 KB clone used to hand off causal trace data from the async sculpt worker to the 60fps UI thread.
    pub fn cloneFrom(self: *SculptTrace, src: *const SculptTrace) !void {
        self.joints = src.joints;
        self.baseline_joints = src.baseline_joints;
        self.bone_parts = src.bone_parts;
        self.current_muscle_region = src.current_muscle_region;
        self.stats = src.stats;

        self.joint_links.clearRetainingCapacity();
        try self.joint_links.appendSlice(self.gpa, src.joint_links.items);
        self.anchors.clearRetainingCapacity();
        try self.anchors.appendSlice(self.gpa, src.anchors.items);
        self.muscles.clearRetainingCapacity();
        try self.muscles.appendSlice(self.gpa, src.muscles.items);
        self.fats.clearRetainingCapacity();
        try self.fats.appendSlice(self.gpa, src.fats.items);
    }

    pub fn recordJoints(self: *SculptTrace, cur: [spec.bone_count]Vec3, base: [spec.bone_count]Vec3) !void {
        self.joints = cur;
        self.baseline_joints = base;
        self.joint_links.clearRetainingCapacity();
        for (1..spec.bone_count) |bi| {
            const pi = spec.CharSpec.bone_parent[bi];
            try self.joint_links.append(self.gpa, .{
                .parent = cur[pi],
                .child = cur[bi],
                .base_parent = base[pi],
                .base_child = base[bi],
            });
        }
    }

    fn pushAnchor(self: *SculptTrace, group: BoneRegionId, p: Vec3, base_p: Vec3) !void {
        const d = p.sub(base_p);
        const shift_mm = @sqrt(d.dot(d)) * 1000.0;
        try self.anchors.append(self.gpa, .{
            .group = group,
            .pos = p,
            .baseline = base_p,
            .shift_mm = shift_mm,
        });
    }

    /// Captures representative cortical osteological anchors from newly sculpted L1 bones
    /// alongside their baseline coordinates to visualize parameter-driven bone displacement.
    pub fn recordOsteoAnchors(self: *SculptTrace, cur: *const anchors_mod.OsteoAnchors, base: *const anchors_mod.OsteoAnchors) !void {
        self.anchors.clearRetainingCapacity();

        // Skull & Head-Neck
        try self.pushAnchor(.skull, cur.inion, base.inion);
        try self.pushAnchor(.skull, cur.chin_menton, base.chin_menton);
        try self.pushAnchor(.skull, cur.hyoid, base.hyoid);
        for (0..2) |si| {
            try self.pushAnchor(.skull, cur.mastoid[si], base.mastoid[si]);
            try self.pushAnchor(.skull, cur.gonial_angle[si], base.gonial_angle[si]);
            try self.pushAnchor(.skull, cur.zygomatic_arch[si][0], base.zygomatic_arch[si][0]);
            try self.pushAnchor(.skull, cur.zygomatic_arch[si][3], base.zygomatic_arch[si][3]);
            try self.pushAnchor(.skull, cur.temporal_line[si][2], base.temporal_line[si][2]);
        }

        // Thorax & Spine
        for ([_]usize{ 0, 3, 6, 9, 12, 15, 18, 21, 23 }) |vi| {
            try self.pushAnchor(.thorax, cur.spinous[vi], base.spinous[vi]);
        }
        for ([_]usize{ 0, 2, 5 }) |si| {
            try self.pushAnchor(.thorax, cur.sternum_line[si], base.sternum_line[si]);
        }
        for (0..2) |si| {
            for ([_]usize{ 0, 2, 4, 7 }) |ri| {
                try self.pushAnchor(.thorax, cur.rib_lat[si][ri], base.rib_lat[si][ri]);
            }
            try self.pushAnchor(.thorax, cur.costal_arch[si][2], base.costal_arch[si][2]);
        }

        // Pelvis
        try self.pushAnchor(.pelvis, cur.pubic_symphysis, base.pubic_symphysis);
        try self.pushAnchor(.pelvis, cur.sacrum_crest[1], base.sacrum_crest[1]);
        for (0..2) |si| {
            try self.pushAnchor(.pelvis, cur.asis[si], base.asis[si]);
            try self.pushAnchor(.pelvis, cur.psis[si], base.psis[si]);
            try self.pushAnchor(.pelvis, cur.aiis[si], base.aiis[si]);
            try self.pushAnchor(.pelvis, cur.iliac_crest[si][4], base.iliac_crest[si][4]);
            try self.pushAnchor(.pelvis, cur.ischial_tub[si], base.ischial_tub[si]);
            try self.pushAnchor(.pelvis, cur.acetabulum_sup[si], base.acetabulum_sup[si]);
        }

        // Shoulder Girdle & Upper Limb
        for (0..2) |si| {
            try self.pushAnchor(.arm, cur.clavicle_curve[si][0], base.clavicle_curve[si][0]);
            try self.pushAnchor(.arm, cur.clavicle_curve[si][3], base.clavicle_curve[si][3]);
            try self.pushAnchor(.arm, cur.acromion[si], base.acromion[si]);
            try self.pushAnchor(.arm, cur.coracoid[si], base.coracoid[si]);
            try self.pushAnchor(.arm, cur.scapula_inf[si], base.scapula_inf[si]);
            try self.pushAnchor(.arm, cur.scapula_spine[si][2], base.scapula_spine[si][2]);
            try self.pushAnchor(.arm, cur.hum_head[si], base.hum_head[si]);
            try self.pushAnchor(.arm, cur.deltoid_tub[si], base.deltoid_tub[si]);
            try self.pushAnchor(.arm, cur.hum_lat_epi[si], base.hum_lat_epi[si]);
            try self.pushAnchor(.arm, cur.hum_med_epi[si], base.hum_med_epi[si]);
            try self.pushAnchor(.arm, cur.olecranon[si], base.olecranon[si]);
            try self.pushAnchor(.arm, cur.radial_styloid[si], base.radial_styloid[si]);
            try self.pushAnchor(.arm, cur.ulnar_styloid[si], base.ulnar_styloid[si]);
        }

        // Lower Limb & Foot
        for (0..2) |si| {
            try self.pushAnchor(.leg, cur.greater_troch[si], base.greater_troch[si]);
            try self.pushAnchor(.leg, cur.fem_lat_condyle[si], base.fem_lat_condyle[si]);
            try self.pushAnchor(.leg, cur.fem_med_condyle[si], base.fem_med_condyle[si]);
            try self.pushAnchor(.leg, cur.patella_center[si], base.patella_center[si]);
            try self.pushAnchor(.leg, cur.tibial_tub[si], base.tibial_tub[si]);
            try self.pushAnchor(.leg, cur.gerdy_tub[si], base.gerdy_tub[si]);
            try self.pushAnchor(.leg, cur.fibular_head[si], base.fibular_head[si]);
            try self.pushAnchor(.leg, cur.med_malleolus[si], base.med_malleolus[si]);
            try self.pushAnchor(.leg, cur.lat_malleolus[si], base.lat_malleolus[si]);
            try self.pushAnchor(.leg, cur.calcaneal_tub[si], base.calcaneal_tub[si]);
            try self.pushAnchor(.leg, cur.mt_head_dorsal[si][0], base.mt_head_dorsal[si][0]);
            try self.pushAnchor(.leg, cur.mt_head_dorsal[si][4], base.mt_head_dorsal[si][4]);
        }
    }

    pub fn finalizeStats(self: *SculptTrace) void {
        var st: TraceStats = .{};
        st.anchor_count = self.anchors.items.len;
        if (st.anchor_count > 0) {
            var sum: f64 = 0;
            for (self.anchors.items) |a| {
                sum += a.shift_mm;
                if (a.shift_mm > st.max_anchor_shift_mm) st.max_anchor_shift_mm = a.shift_mm;
            }
            st.mean_anchor_shift_mm = @floatCast(sum / @as(f64, @floatFromInt(st.anchor_count)));
        }

        st.muscle_trace_count = self.muscles.items.len;
        if (st.muscle_trace_count > 0) {
            var sum: f64 = 0;
            for (self.muscles.items) |m| {
                sum += m.snap_shift_mm;
                if (m.snap_shift_mm > st.max_muscle_snap_mm) st.max_muscle_snap_mm = m.snap_shift_mm;
            }
            st.mean_muscle_snap_mm = @floatCast(sum / @as(f64, @floatFromInt(st.muscle_trace_count)));
        }

        st.fat_pad_count = self.fats.items.len;
        if (st.fat_pad_count > 0) {
            var sum_shift: f64 = 0;
            var sum_gap: f64 = 0;
            for (self.fats.items) |f| {
                sum_shift += f.attach_shift_mm;
                sum_gap += f.surface_gap_mm;
                var musc_hits: usize = 0;
                for (f.support_kind) |sk| {
                    if (sk == 1) musc_hits += 1;
                }
                if (musc_hits >= 2) st.fat_muscle_supported += 1 else st.fat_bone_supported += 1;
            }
            st.mean_fat_shift_mm = @floatCast(sum_shift / @as(f64, @floatFromInt(st.fat_pad_count)));
            st.mean_fat_gap_mm = @floatCast(sum_gap / @as(f64, @floatFromInt(st.fat_pad_count)));
        }
        self.stats = st;
    }

    pub fn applyYShift(self: *SculptTrace, dy: f32) void {
        if (@abs(dy) <= 1e-6) return;
        for (&self.joints) |*p| p.y += dy;
        for (&self.baseline_joints) |*p| p.y += dy;
        for (self.joint_links.items) |*jl| {
            jl.parent.y += dy;
            jl.child.y += dy;
            jl.base_parent.y += dy;
            jl.base_child.y += dy;
        }
        for (self.anchors.items) |*a| {
            a.pos.y += dy;
            a.baseline.y += dy;
        }
        for (self.muscles.items) |*m| {
            m.raw_origin.y += dy;
            m.snapped_origin.y += dy;
            m.raw_insert.y += dy;
            m.snapped_insert.y += dy;
            for (0..m.spine_n) |i| m.spine[i].y += dy;
        }
        for (self.fats.items) |*f| {
            for (0..3) |i| {
                f.raw_pts[i].y += dy;
                f.surface_pts[i].y += dy;
                f.final_pts[i].y += dy;
            }
        }
    }
};
