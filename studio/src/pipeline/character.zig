//! True 5-Layer First-Principles Character Pipeline (`pipeline/character.zig`):
//!   L0 ANSUR II Anthropometry (`AnatomyParams` -> `CharSpec` -> Posed `LandmarkAtlas`)
//!   -> L1 Real 3D Skeleton (240k+ bone tris) + Single-Source `OsteoAnchors` + `BoneCortexSnapper` BVH
//!   -> L2 First-Principles Sculpted Musculature & Tendons locked to NEW L1 bone cortex
//!   -> L3 Subcutaneous Adipose Fat Pads dynamically seated onto NEW L1 Bone + L2 Muscle outer surface (`TissueSurfaceSnapper`)
//!   -> L4 Superficial Venous Network seated inside solved hypodermis
//!   -> L5 Physical Elastic Skin Shrink-Wrap Solver directly over 10-Part Exact Triangle BVH + TissueGrid
//!   -> L6 Style Compilation + Full Causal `SculptTrace` for interactive process inspection!
//!
//! Includes `CharacterPipeline`: a clean dirty-stage incremental cache so editing Fat skips Bones+Muscles,
//! editing Muscles skips Bones, and editing Bones cleanly cascades down the entire dependency graph!
const std = @import("std");
const spec = @import("../core/spec.zig");
const params_mod = @import("../core/params.zig");
const ansur = @import("../core/ansur2.zig");
const qm = @import("../core/quadmesh.zig");
const subdiv = @import("../core/subdiv.zig");
const body = @import("../skin/body.zig");
const head = @import("../skin/head.zig");
const hair = @import("../skin/hair.zig");
const pose_mod = @import("../anatomy/pose.zig");
const anat_sys = @import("../anatomy/system.zig");
const anat_bones = @import("../anatomy/bones/mod.zig");
const anat_muscles = @import("../anatomy/muscles/mod.zig");
const anat_tissues = @import("../anatomy/tissues/mod.zig");
const ba = @import("../anatomy/anchors.zig");
const trace_mod = @import("../anatomy/trace.zig");
const skin_wrap = @import("../skin/wrap.zig");
const compiler = @import("compiler.zig");
const snap_cache = @import("snap_cache.zig");

pub const BuiltCharacter = struct {
    compiled: compiler.CompiledMesh,
    pose: pose_mod.PoseResult,
    manifold: qm.ManifoldReport,
    wrap: skin_wrap.WrapStats,
    attach_audit: ba.AttachmentAudit,
    bone_strands: usize,
    muscle_strands: usize,
    muscle_quads: usize,
    fat_strands: usize,
    vessel_strands: usize,
    cage_quads: usize,
    lod1_tris: usize,
    high_tris: usize,
    head_to_body_ratio: f32,
    leg_to_height_ratio: f32,
    waist_to_hip_ratio: f32,
    shoulder_to_hip_ratio: f32,

    pub fn deinit(self: *BuiltCharacter) void {
        self.compiled.deinit();
    }
};

pub const RebuildTiming = struct {
    stage_rebuilt: params_mod.DirtyStage = .none,
    bone_ms: f32 = 0.0,
    muscle_ms: f32 = 0.0,
    fat_ms: f32 = 0.0,
    skin_ms: f32 = 0.0,
    compile_ms: f32 = 0.0,
    total_ms: f32 = 0.0,
};

fn nowTime(io: std.Io) std.Io.Timestamp {
    return std.Io.Clock.awake.now(io);
}

fn elapsedMs(io: std.Io, t0: std.Io.Timestamp) f32 {
    const dt = t0.durationTo(std.Io.Clock.awake.now(io)).nanoseconds;
    return @as(f32, @floatFromInt(@max(dt, 0))) / 1_000_000.0;
}

/// Incremental Dirty-Stage Character Pipeline for real-time interactive sculpting & process visualization.
pub const CharacterPipeline = struct {
    gpa: std.mem.Allocator,
    initialized: bool = false,
    last_params: params_mod.AnatomyParams = .{},
    last_pose: pose_mod.PoseKind = .contrapposto,
    last_subdiv: u32 = 2,
    last_stage: bool = true,
    cur_spec: spec.CharSpec = .{},

    // Baseline preset anchors & joints (so parameter edits show exact displacement arrows!)
    base_preset: params_mod.PresetId = .anime_teen,
    base_pose: pose_mod.PoseKind = .contrapposto,
    has_baseline: bool = false,
    baseline_joints: [spec.bone_count]spec.Vec3 = @splat(.{}),
    baseline_anchors: ba.OsteoAnchors = undefined,

    // Cached Stage 1 (Skin Cages LOD1 & LOD2 + L1 Bones + Bone Anchors + Bone Cortex BVH)
    base_skin_lod1: qm.QuadMesh,
    base_skin_posed: qm.QuadMesh,
    pr_pre_ground: pose_mod.PoseResult = undefined,
    manifold: qm.ManifoldReport = undefined,
    cage_quads: usize = 0,
    bones_mesh: qm.QuadMesh,
    bone_strands_cache: std.ArrayList(anat_sys.AnatStrand) = .empty,
    anchors: ba.OsteoAnchors = undefined,
    bone_snapper: ?ba.BoneCortexSnapper = null,

    // Cached Stage 2 (L2 Muscles + Muscle-Bone Outer Surface Snapper + VRAM BVH Generation!)
    muscles_mesh: qm.QuadMesh,
    muscle_count: usize = 0,
    muscle_audit: ba.AttachmentAudit = .{},
    surface_snapper: ?ba.TissueSurfaceSnapper = null,
    surface_bvh_gen: u64 = 0,

    // Optional Vulkan 1.3 GPU Compute Skin Solver Hook (0 Vulkan deps in pipeline!)
    gpu_hook: ?skin_wrap.GpuWrapHook = null,
    full_audit: bool = false,
    debug_profile: bool = false,

    // Cached Per-Layer GPU Compiled Slices (editing Fat/Skin NEVER recompiles or copies Bones/Muscles!)
    comp_bone: compiler.LayerCompiled = .{},
    comp_muscle: compiler.LayerCompiled = .{},
    comp_fat: compiler.LayerCompiled = .{},
    comp_vessel: compiler.LayerCompiled = .{},
    comp_skin: compiler.LayerCompiled = .{},
    comp_stage: compiler.LayerCompiled = .{},
    layer_gens: [6]u64 = @splat(0),
    /// When false (interactive `Stage3D.uploadDirtyLayers`), skips allocating/copying the 110 MB merged buffer!
    pack_merged: bool = true,
    comp_dy: f32 = 0.0,

    // Cached Stage 3 (L3 Fat + L4 Vessels + Deep Fascia Scene)
    anat_scene: anat_sys.AnatomyScene,
    fat_mesh: qm.QuadMesh,
    vessels_mesh_cache: qm.QuadMesh,
    skin_mesh_cache: qm.QuadMesh,
    wrap_stats_cache: skin_wrap.WrapStats = .{
        .wrapped_verts = 0,
        .mean_tissue_gap_mm = 0,
        .max_penetration_mm = 0,
        .bone_supported_verts = 0,
        .exposed_bone_verts = 0,
        .max_bone_poke_mm = 0,
        .worst_poke_y = 0,
        .exposed_muscle_verts = 0,
        .max_muscle_poke_mm = 0,
    },
    cached_ground_dy: f32 = 0.0,
    skin_stale: bool = true,
    fat_strands: usize = 0,
    vessel_strands: usize = 0,

    // Final Grounded + Compiled Output + Full Causal SculptTrace
    built: ?BuiltCharacter = null,
    trace: trace_mod.SculptTrace,
    trace_y_shift: f32 = 0.0,
    last_timing: RebuildTiming = .{},

    pub fn init(gpa: std.mem.Allocator) CharacterPipeline {
        return .{
            .gpa = gpa,
            .base_skin_lod1 = qm.QuadMesh.init(gpa),
            .base_skin_posed = qm.QuadMesh.init(gpa),
            .bones_mesh = qm.QuadMesh.init(gpa),
            .muscles_mesh = qm.QuadMesh.init(gpa),
            .anat_scene = anat_sys.AnatomyScene.init(gpa),
            .fat_mesh = qm.QuadMesh.init(gpa),
            .vessels_mesh_cache = qm.QuadMesh.init(gpa),
            .skin_mesh_cache = qm.QuadMesh.init(gpa),
            .trace = trace_mod.SculptTrace.init(gpa),
        };
    }

    pub fn deinit(self: *CharacterPipeline) void {
        if (self.built) |*b| b.deinit();
        if (self.surface_snapper) |*ss| ss.deinit();
        if (self.bone_snapper) |*bs| bs.deinit();
        self.comp_bone.deinit(self.gpa);
        self.comp_muscle.deinit(self.gpa);
        self.comp_fat.deinit(self.gpa);
        self.comp_vessel.deinit(self.gpa);
        self.comp_skin.deinit(self.gpa);
        self.comp_stage.deinit(self.gpa);
        self.base_skin_lod1.deinit();
        self.base_skin_posed.deinit();
        self.bones_mesh.deinit();
        self.bone_strands_cache.deinit(self.gpa);
        self.muscles_mesh.deinit();
        self.anat_scene.deinit();
        self.fat_mesh.deinit();
        self.vessels_mesh_cache.deinit();
        self.skin_mesh_cache.deinit();
        self.trace.deinit();
    }

    pub fn layerSlices(self: *const CharacterPipeline) [6]*const compiler.LayerCompiled {
        return .{ &self.comp_bone, &self.comp_muscle, &self.comp_fat, &self.comp_vessel, &self.comp_skin, &self.comp_stage };
    }

    pub fn bumpGen(g: *u64) void {
        g.* +%= 1;
        if (g.* == 0) g.* = 1;
    }

    fn resetMesh(m: *qm.QuadMesh) void {
        m.verts.clearRetainingCapacity();
        m.quads.clearRetainingCapacity();
    }

    fn copyMesh(dst: *qm.QuadMesh, src: *const qm.QuadMesh) !void {
        dst.verts.clearRetainingCapacity();
        dst.quads.clearRetainingCapacity();
        try dst.verts.appendSlice(dst.gpa, src.verts.items);
        try dst.quads.appendSlice(dst.gpa, src.quads.items);
    }

    fn computePosedJoints(atlas: *const ansur.LandmarkAtlas) [spec.bone_count]spec.Vec3 {
        var out: [spec.bone_count]spec.Vec3 = undefined;
        for (0..spec.bone_count) |bi| {
            const b: spec.Bone = @enumFromInt(bi);
            out[bi] = atlas.pt(b, atlas.bind_joints[bi]);
        }
        return out;
    }

    /// Rebuilds ONLY the stages invalidated by `next_params` / `pose_kind`.
    /// When `solve_skin` is false (e.g. inspecting L1-L3 anatomy or sculpt process Steps 0-5),
    /// skips the heavy L5 XPBD skin solver for sub-second interactive sculpting and marks `skin_stale = true`!
    pub fn rebuild(
        self: *CharacterPipeline,
        io: std.Io,
        next_params: params_mod.AnatomyParams,
        pose_kind: pose_mod.PoseKind,
        subdiv_levels: u32,
        include_stage: bool,
    ) !RebuildTiming {
        return self.rebuildEx(io, next_params, pose_kind, subdiv_levels, include_stage, true);
    }

    pub fn rebuildEx(
        self: *CharacterPipeline,
        io: std.Io,
        next_params: params_mod.AnatomyParams,
        pose_kind: pose_mod.PoseKind,
        subdiv_levels: u32,
        include_stage: bool,
        solve_skin: bool,
    ) !RebuildTiming {
        const t_total = nowTime(io);
        var dirty: params_mod.DirtyStage = if (!self.initialized or self.last_pose != pose_kind or self.last_stage != include_stage)
            .bone
        else
            params_mod.AnatomyParams.diffStage(self.last_params, next_params);

        // Switching LOD1 <-> LOD2 ONLY invalidates L5 Skin (zero bone/muscle rebuild!)
        if (self.initialized and self.last_subdiv != subdiv_levels and @intFromEnum(dirty) < @intFromEnum(params_mod.DirtyStage.skin)) {
            dirty = .skin;
        }
        const preset_changed = (!self.has_baseline or self.base_preset != next_params.preset or self.base_pose != pose_kind);
        if (preset_changed) dirty = .bone;
        if (dirty == .none and solve_skin and self.skin_stale) dirty = .skin;
        if (dirty == .none and self.built != null) return self.last_timing;

        // Undo previous grounding offset on cached trace so incremental rebuilds stay 0.000mm aligned!
        if (@abs(self.trace_y_shift) > 1e-6) {
            self.trace.applyYShift(-self.trace_y_shift);
            self.trace_y_shift = 0.0;
        }

        var timing: RebuildTiming = .{ .stage_rebuilt = dirty };
        const sp = ansur.deriveFromParams(next_params);
        self.cur_spec = sp;

        // =====================================================================
        // STAGE 1: Skin Control Cage + Posing + L1 Detailed Bones + OsteoAnchors + Bone BVH
        // =====================================================================
        if (@intFromEnum(dirty) >= @intFromEnum(params_mod.DirtyStage.bone)) {
            const t0 = nowTime(io);
            var base = qm.QuadMesh.init(self.gpa);
            defer base.deinit();
            const bres = try body.buildBody(&base, sp);
            try head.buildHead(&base, sp, bres.neck_ring);
            self.manifold = try base.verifyManifold();
            self.cage_quads = base.quads.items.len;

            var lod1 = try subdiv.subdivide(self.gpa, &base, 1);
            defer lod1.deinit();
            var lod2 = try subdiv.subdivide(self.gpa, &lod1, 1);
            defer lod2.deinit();
            _ = pose_mod.applyPose(&lod1, sp, pose_kind);
            self.pr_pre_ground = pose_mod.applyPose(&lod2, sp, pose_kind);
            try copyMesh(&self.base_skin_lod1, &lod1);
            try copyMesh(&self.base_skin_posed, &lod2);

            const atlas = ansur.LandmarkAtlas.init(sp, self.pr_pre_ground, self.pr_pre_ground.y_shift);

            resetMesh(&self.bones_mesh);
            self.anat_scene.strands.clearRetainingCapacity();
            self.trace.clearAll();

            try anat_bones.buildDetailedSkeletonTraced(&self.bones_mesh, &self.anat_scene, &atlas, .all, &self.anchors, &self.trace);

            self.bone_strands_cache.clearRetainingCapacity();
            try self.bone_strands_cache.appendSlice(self.gpa, self.anat_scene.strands.items);

            if (self.bone_snapper) |*bs| bs.deinit();
            self.bone_snapper = try ba.BoneCortexSnapper.init(self.gpa, &self.bones_mesh);

            const cur_joints = computePosedJoints(&atlas);
            if (preset_changed) {
                self.base_preset = next_params.preset;
                self.base_pose = pose_kind;
                self.has_baseline = true;
                self.baseline_joints = cur_joints;
                self.baseline_anchors = self.anchors;
            }
            try self.trace.recordJoints(cur_joints, self.baseline_joints);
            try self.trace.recordOsteoAnchors(&self.anchors, &self.baseline_anchors);

            timing.bone_ms = elapsedMs(io, t0);
        }

        const atlas = ansur.LandmarkAtlas.init(sp, self.pr_pre_ground, self.pr_pre_ground.y_shift);

        // =====================================================================
        // STAGE 2: L2 Sculpted Musculature locked onto NEW L1 Bone Cortex + TissueSurfaceSnapper BVH
        // =====================================================================
        if (@intFromEnum(dirty) >= @intFromEnum(params_mod.DirtyStage.muscle)) {
            const t0 = nowTime(io);
            resetMesh(&self.muscles_mesh);
            self.trace.clearFromMuscles();

            // Restore clean bone-only proxy strands before L2/L3 append
            self.anat_scene.strands.clearRetainingCapacity();
            try self.anat_scene.strands.appendSlice(self.gpa, self.bone_strands_cache.items);

            const mres = try anat_muscles.buildDetailedMusclesTraced(
                &self.muscles_mesh,
                &self.anat_scene,
                &atlas,
                &self.anchors,
                &self.bone_snapper.?,
                .all,
                &self.trace,
            );
            self.muscle_count = mres.muscle_count;
            self.muscle_audit = mres.audit;

            if (self.surface_snapper) |*ss| ss.deinit();
            self.surface_snapper = try ba.TissueSurfaceSnapper.init(self.gpa, &self.bones_mesh, &self.muscles_mesh);
            self.surface_bvh_gen +%= 1;
            if (self.surface_bvh_gen == 0) self.surface_bvh_gen = 1;
            timing.muscle_ms = elapsedMs(io, t0);
        }

        // =====================================================================
        // STAGE 3: L3 Adipose Pads dynamically seated on NEW L1 Bone + L2 Muscle outer surface + L4 Vessels
        // =====================================================================
        if (@intFromEnum(dirty) >= @intFromEnum(params_mod.DirtyStage.fat)) {
            const t0 = nowTime(io);
            self.trace.clearFromFat();
            self.anat_scene.strands.clearRetainingCapacity();
            try self.anat_scene.strands.appendSlice(self.gpa, self.bone_strands_cache.items);

            try anat_tissues.buildFatAndVesselsAttached(
                &self.anat_scene,
                &atlas,
                &self.anchors,
                &self.surface_snapper.?,
                &self.trace,
            );

            self.fat_strands = 0;
            self.vessel_strands = 0;
            for (self.anat_scene.strands.items) |st| {
                if (!st.visible) continue;
                if (st.layer == .fat) self.fat_strands += 1 else if (st.layer == .vessel) self.vessel_strands += 1;
            }

            resetMesh(&self.fat_mesh);
            const fat_ranges = try self.gpa.alloc([2]u32, self.trace.fats.items.len);
            defer self.gpa.free(fat_ranges);
            @memset(fat_ranges, .{ 0, 0 });
            try self.anat_scene.meshLayersTraced(&self.fat_mesh, .{ .bone = false, .muscle = false, .fat = true, .vessel = false }, false, fat_ranges);
            for (self.trace.fats.items, 0..) |*ft, fi| {
                ft.quad_start = fat_ranges[fi][0];
                ft.quad_count = fat_ranges[fi][1];
            }
            timing.fat_ms = elapsedMs(io, t0);
        }

        // =====================================================================
        // STAGE 4: L5 Physical Elastic Skin Shrink-Wrap (lazy when `solve_skin == false`!)
        // =====================================================================
        var pr_final = self.pr_pre_ground;
        var dy: f32 = self.cached_ground_dy;
        if (solve_skin) {
            const t_skin = nowTime(io);
            const src_skin = if (subdiv_levels <= 1) &self.base_skin_lod1 else &self.base_skin_posed;
            try copyMesh(&self.skin_mesh_cache, src_skin);

            var grid = try self.anat_scene.buildTissueGrid(true);
            defer grid.deinit();
            const t_wrap0 = nowTime(io);
            self.wrap_stats_cache = try skin_wrap.shrinkWrapToAnatomyEx(
                self.gpa,
                &self.skin_mesh_cache,
                &self.bones_mesh,
                &self.muscles_mesh,
                &self.fat_mesh,
                &grid,
                sp,
                .{
                    .prebuilt_bvh = if (self.surface_snapper) |*ss| &ss.bvh else null,
                    .bvh_gen = self.surface_bvh_gen,
                    .gpu_hook = self.gpu_hook,
                    .full_audit = self.full_audit and (subdiv_levels >= 2),
                    .substeps = if (subdiv_levels >= 2) 16 else 8,
                    .polish_rounds = if (subdiv_levels >= 2) 4 else 2,
                },
            );
            const wrap_ms = elapsedMs(io, t_wrap0);

            const t_ves0 = nowTime(io);
            var vessel_scene = anat_sys.AnatomyScene.init(self.gpa);
            defer vessel_scene.deinit();
            for (self.anat_scene.strands.items) |st| {
                if (st.layer == .vessel) try vessel_scene.strands.append(self.gpa, st);
            }
            try skin_wrap.seatVesselsInsideSkin(self.gpa, &vessel_scene, &self.skin_mesh_cache);
            resetMesh(&self.vessels_mesh_cache);
            try vessel_scene.meshLayers(&self.vessels_mesh_cache, .{ .bone = false, .muscle = false, .fat = false, .vessel = true }, false);
            const ves_ms = elapsedMs(io, t_ves0);

            var min_skin_y: f32 = 999.0;
            for (self.skin_mesh_cache.verts.items) |v| {
                if (v.pos.y < min_skin_y) min_skin_y = v.pos.y;
            }
            dy = if (min_skin_y < 900.0 and @abs(min_skin_y) > 1e-4) -min_skin_y else 0.0;
            self.cached_ground_dy = dy;
            pr_final.head_center.y += dy;
            pr_final.y_shift += dy;

            if (@abs(dy) > 1e-5) {
                for (self.skin_mesh_cache.verts.items) |*v| v.pos.y += dy;
                for (self.vessels_mesh_cache.verts.items) |*v| v.pos.y += dy;
            }

            const t_hair0 = nowTime(io);
            if (sp.include_hair) {
                var hair_cage = qm.QuadMesh.init(self.gpa);
                defer hair_cage.deinit();
                try hair.buildHair(&hair_cage, sp);
                var smooth_hair = try subdiv.subdivide(self.gpa, &hair_cage, if (subdiv_levels > 0) 1 else 0);
                defer smooth_hair.deinit();
                const hm = pr_final.skin_mats[@intFromEnum(spec.Bone.head)];
                for (smooth_hair.verts.items) |*v| {
                    const h = hm.apply(v.pos);
                    v.pos = .{ .x = h[0], .y = h[1] + pr_final.y_shift, .z = h[2] };
                }
                try self.skin_mesh_cache.appendMesh(&smooth_hair);
            }
            const hair_ms = elapsedMs(io, t_hair0);
            self.skin_stale = false;
            timing.skin_ms = elapsedMs(io, t_skin);
            if (self.debug_profile) {
                std.debug.print("    [skin breakdown] wrap={d:.1}ms vessels={d:.1}ms hair={d:.1}ms total={d:.1}ms\n", .{ wrap_ms, ves_ms, hair_ms, timing.skin_ms });
            }
        } else {
            self.skin_stale = true;
            // Fast grounding directly from lowest bone sole vertex when skin wrap is deferred!
            var min_bone_y: f32 = 999.0;
            for (self.bones_mesh.verts.items) |v| {
                if (v.pos.y < min_bone_y) min_bone_y = v.pos.y;
            }
            dy = if (min_bone_y < 900.0 and min_bone_y < 0.004) -min_bone_y + 0.008 else 0.0;
            self.cached_ground_dy = dy;
            pr_final.head_center.y += dy;
            pr_final.y_shift += dy;
            if (@intFromEnum(dirty) >= @intFromEnum(params_mod.DirtyStage.fat)) {
                resetMesh(&self.vessels_mesh_cache);
                try self.anat_scene.meshLayers(&self.vessels_mesh_cache, .{ .bone = false, .muscle = false, .fat = false, .vessel = true }, false);
                if (@abs(dy) > 1e-5) {
                    for (self.vessels_mesh_cache.verts.items) |*v| v.pos.y += dy;
                }
            }
        }

        // =====================================================================
        // STAGE 5: Incremental Per-Layer Compile (NEVER recompiles unchanged layers!) + Fast Pack
        // =====================================================================
        const t_comp = nowTime(io);
        const d_dy = dy - self.comp_dy;
        const dy_changed = @abs(d_dy) > 1e-4;
        if (@abs(dy) > 1e-5) {
            self.trace.applyYShift(dy);
            self.trace_y_shift = dy;
        }
        const need_c_bone = !self.initialized or @intFromEnum(dirty) >= @intFromEnum(params_mod.DirtyStage.bone);
        const need_c_musc = !self.initialized or @intFromEnum(dirty) >= @intFromEnum(params_mod.DirtyStage.muscle);
        const need_c_fat = !self.initialized or @intFromEnum(dirty) >= @intFromEnum(params_mod.DirtyStage.fat);
        const need_c_ves = !self.initialized or dy_changed or solve_skin or @intFromEnum(dirty) >= @intFromEnum(params_mod.DirtyStage.fat);
        const need_c_skin = !self.initialized or dy_changed or solve_skin;

        const shiftY = struct {
            fn apply(ly: *compiler.LayerCompiled, delta: f32) void {
                for (ly.verts) |*v| v.pos[1] += delta;
            }
        }.apply;

        if (need_c_bone) {
            self.comp_bone.deinit(self.gpa);
            self.comp_bone = try compiler.compileSingleLayer(self.gpa, &self.bones_mesh, sp, pr_final, false, dy);
            bumpGen(&self.layer_gens[0]);
        } else if (dy_changed) {
            shiftY(&self.comp_bone, d_dy);
            bumpGen(&self.layer_gens[0]);
        }
        if (need_c_musc) {
            self.comp_muscle.deinit(self.gpa);
            self.comp_muscle = try compiler.compileSingleLayer(self.gpa, &self.muscles_mesh, sp, pr_final, false, dy);
            bumpGen(&self.layer_gens[1]);
        } else if (dy_changed) {
            shiftY(&self.comp_muscle, d_dy);
            bumpGen(&self.layer_gens[1]);
        }
        if (need_c_fat) {
            self.comp_fat.deinit(self.gpa);
            self.comp_fat = try compiler.compileSingleLayer(self.gpa, &self.fat_mesh, sp, pr_final, false, dy);
            bumpGen(&self.layer_gens[2]);
        } else if (dy_changed) {
            shiftY(&self.comp_fat, d_dy);
            bumpGen(&self.layer_gens[2]);
        }
        if (need_c_ves) {
            self.comp_vessel.deinit(self.gpa);
            self.comp_vessel = try compiler.compileSingleLayer(self.gpa, &self.vessels_mesh_cache, sp, pr_final, false, 0.0);
            bumpGen(&self.layer_gens[3]);
        }
        if (need_c_skin) {
            self.comp_skin.deinit(self.gpa);
            self.comp_skin = try compiler.compileSingleLayer(self.gpa, &self.skin_mesh_cache, sp, pr_final, true, 0.0);
            bumpGen(&self.layer_gens[4]);
        }
        if (!self.initialized or self.last_stage != include_stage) {
            self.comp_stage.deinit(self.gpa);
            self.comp_stage = try compiler.buildStageLayer(self.gpa, include_stage);
            bumpGen(&self.layer_gens[5]);
        }
        self.comp_dy = dy;

        const comp: compiler.CompiledMesh = if (self.pack_merged)
            try compiler.packLayers(
                self.gpa,
                &self.comp_bone,
                &self.comp_muscle,
                &self.comp_fat,
                &self.comp_vessel,
                &self.comp_skin,
                self.skin_mesh_cache.quads.items.len,
                self.skin_mesh_cache.verts.items.len,
                include_stage,
            )
        else
            .{
                .gpa = self.gpa,
                .verts = &.{},
                .indices = &.{},
                .quad_count = self.skin_mesh_cache.quads.items.len,
                .vert_count_logical = self.skin_mesh_cache.verts.items.len,
            };
        self.trace.finalizeStats();
        timing.compile_ms = elapsedMs(io, t_comp);
        timing.total_ms = elapsedMs(io, t_total);

        if (self.built) |*old| old.deinit();
        self.built = .{
            .compiled = comp,
            .pose = pr_final,
            .manifold = self.manifold,
            .wrap = self.wrap_stats_cache,
            .attach_audit = self.muscle_audit,
            .bone_strands = self.bone_strands_cache.items.len,
            .muscle_strands = self.muscle_count,
            .muscle_quads = self.muscles_mesh.quads.items.len,
            .fat_strands = self.fat_strands,
            .vessel_strands = self.vessel_strands,
            .cage_quads = self.cage_quads,
            .lod1_tris = (self.cage_quads * 4) * 2,
            .high_tris = comp.skin_range.count / 3,
            .head_to_body_ratio = sp.height / sp.head_h,
            .leg_to_height_ratio = sp.y_hip_joint / sp.height,
            .waist_to_hip_ratio = sp.waist_rx / sp.hip_rx,
            .shoulder_to_hip_ratio = sp.shoulder_x / sp.hip_rx,
        };

        self.initialized = true;
        self.last_params = next_params;
        self.last_pose = pose_kind;
        self.last_subdiv = subdiv_levels;
        self.last_stage = include_stage;
        self.last_timing = timing;
        return timing;
    }
};

/// One-shot headless build (100% compatible with existing `studio-look` diagnostic sheets).
pub fn build(gpa: std.mem.Allocator, sp: spec.CharSpec, pose_kind: pose_mod.PoseKind, subdiv_levels: u32, include_stage: bool) !BuiltCharacter {
    var base = qm.QuadMesh.init(gpa);
    defer base.deinit();
    const bres = try body.buildBody(&base, sp);
    try head.buildHead(&base, sp, bres.neck_ring);
    const man = try base.verifyManifold();
    const cage_quads = base.quads.items.len;

    var smooth_skin = try subdiv.subdivide(gpa, &base, subdiv_levels);
    defer smooth_skin.deinit();

    const pr = pose_mod.applyPose(&smooth_skin, sp, pose_kind);
    const atlas = ansur.LandmarkAtlas.init(sp, pr, pr.y_shift);
    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();

    var bones_mesh = qm.QuadMesh.init(gpa);
    defer bones_mesh.deinit();
    var anchors: ba.OsteoAnchors = undefined;
    try anat_bones.buildDetailedSkeleton(&bones_mesh, &anat, &atlas, .all, &anchors);
    const bone_cnt = anat.strands.items.len;

    var snapper = try ba.BoneCortexSnapper.init(gpa, &bones_mesh);
    defer snapper.deinit();

    var muscles_mesh = qm.QuadMesh.init(gpa);
    defer muscles_mesh.deinit();
    const mres = try anat_muscles.buildDetailedMuscles(&muscles_mesh, &anat, &atlas, &anchors, &snapper, .all);

    var surf_snapper = try ba.TissueSurfaceSnapper.init(gpa, &bones_mesh, &muscles_mesh);
    defer surf_snapper.deinit();
    try anat_tissues.buildFatAndVesselsAttached(&anat, &atlas, &anchors, &surf_snapper, null);

    var fat_cnt: usize = 0;
    var ves_cnt: usize = 0;
    for (anat.strands.items) |st| {
        if (!st.visible) continue;
        if (st.layer == .fat) fat_cnt += 1 else if (st.layer == .vessel) ves_cnt += 1;
    }

    var fat_mesh = qm.QuadMesh.init(gpa);
    defer fat_mesh.deinit();
    try anat.meshLayers(&fat_mesh, .{ .bone = false, .muscle = false, .fat = true, .vessel = false }, false);

    var grid = try anat.buildTissueGrid(true);
    defer grid.deinit();
    const wrap_stats = try skin_wrap.shrinkWrapToAnatomyEx(gpa, &smooth_skin, &bones_mesh, &muscles_mesh, &fat_mesh, &grid, sp, .{
        .prebuilt_bvh = &surf_snapper.bvh,
        .full_audit = true,
    });
    try skin_wrap.seatVesselsInsideSkin(gpa, &anat, &smooth_skin);

    var vessels_mesh = qm.QuadMesh.init(gpa);
    defer vessels_mesh.deinit();
    try anat.meshLayers(&vessels_mesh, .{ .bone = false, .muscle = false, .fat = false, .vessel = true }, false);

    var pr_final = pr;
    var min_skin_y: f32 = 999.0;
    for (smooth_skin.verts.items) |v| {
        if (v.pos.y < min_skin_y) min_skin_y = v.pos.y;
    }
    if (min_skin_y < 900.0 and @abs(min_skin_y) > 1e-4) {
        const dy = -min_skin_y;
        for (smooth_skin.verts.items) |*v| v.pos.y += dy;
        for (bones_mesh.verts.items) |*v| v.pos.y += dy;
        for (muscles_mesh.verts.items) |*v| v.pos.y += dy;
        for (fat_mesh.verts.items) |*v| v.pos.y += dy;
        for (vessels_mesh.verts.items) |*v| v.pos.y += dy;
        pr_final.head_center.y += dy;
        pr_final.y_shift += dy;
    }

    if (sp.include_hair) {
        var hair_cage = qm.QuadMesh.init(gpa);
        defer hair_cage.deinit();
        try hair.buildHair(&hair_cage, sp);
        var smooth_hair = try subdiv.subdivide(gpa, &hair_cage, if (subdiv_levels > 0) 1 else 0);
        defer smooth_hair.deinit();
        const hm = pr_final.skin_mats[@intFromEnum(spec.Bone.head)];
        for (smooth_hair.verts.items) |*v| {
            const h = hm.apply(v.pos);
            v.pos = .{ .x = h[0], .y = h[1] + pr_final.y_shift, .z = h[2] };
        }
        try smooth_skin.appendMesh(&smooth_hair);
    }

    const comp = try compiler.compileLayered(gpa, &bones_mesh, &muscles_mesh, &fat_mesh, &vessels_mesh, &smooth_skin, sp, pr_final, include_stage);

    return .{
        .compiled = comp,
        .pose = pr_final,
        .manifold = man,
        .wrap = wrap_stats,
        .attach_audit = mres.audit,
        .bone_strands = bone_cnt,
        .muscle_strands = mres.muscle_count,
        .muscle_quads = muscles_mesh.quads.items.len,
        .fat_strands = fat_cnt,
        .vessel_strands = ves_cnt,
        .cage_quads = cage_quads,
        .lod1_tris = (cage_quads * 4) * 2,
        .high_tris = comp.skin_range.count / 3,
        .head_to_body_ratio = sp.height / sp.head_h,
        .leg_to_height_ratio = sp.y_hip_joint / sp.height,
        .waist_to_hip_ratio = sp.waist_rx / sp.hip_rx,
        .shoulder_to_hip_ratio = sp.shoulder_x / sp.hip_rx,
    };
}

/// Ultra-fast bone-only compilation (`--bone=<region>`).
pub fn buildBonesOnly(
    gpa: std.mem.Allocator,
    sp: spec.CharSpec,
    pose_kind: pose_mod.PoseKind,
    region: anat_bones.BoneRegion,
) !struct { compiled: compiler.CompiledMesh, pose: pose_mod.PoseResult, bone_quads: usize, bone_verts: usize, proxy_count: usize } {
    var dummy = qm.QuadMesh.init(gpa);
    defer dummy.deinit();
    const pr = pose_mod.applyPose(&dummy, sp, pose_kind);

    const atlas = ansur.LandmarkAtlas.init(sp, pr, 0.0);
    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();

    var bones_mesh = qm.QuadMesh.init(gpa);
    defer bones_mesh.deinit();
    try anat_bones.buildDetailedSkeleton(&bones_mesh, &anat, &atlas, region, null);

    var empty = qm.QuadMesh.init(gpa);
    defer empty.deinit();
    const comp = try compiler.compileLayered(gpa, &bones_mesh, &empty, &empty, &empty, &empty, sp, pr, false);
    return .{
        .compiled = comp,
        .pose = pr,
        .bone_quads = bones_mesh.quads.items.len,
        .bone_verts = bones_mesh.verts.items.len,
        .proxy_count = anat.strands.items.len,
    };
}

/// Ultra-fast Bones + Selected Muscle Region compilation (`--muscle=<region>`).
pub fn buildMusclesOnly(
    gpa: std.mem.Allocator,
    sp: spec.CharSpec,
    pose_kind: pose_mod.PoseKind,
    region: anat_muscles.MuscleRegion,
) !struct {
    compiled: compiler.CompiledMesh,
    pose: pose_mod.PoseResult,
    muscle_count: usize,
    muscle_quads: usize,
    muscle_verts: usize,
    audit: ba.AttachmentAudit,
} {
    var dummy = qm.QuadMesh.init(gpa);
    defer dummy.deinit();
    const pr = pose_mod.applyPose(&dummy, sp, pose_kind);

    const atlas = ansur.LandmarkAtlas.init(sp, pr, 0.0);
    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();

    var bones_mesh = qm.QuadMesh.init(gpa);
    defer bones_mesh.deinit();
    var anchors: ba.OsteoAnchors = undefined;
    try anat_bones.buildDetailedSkeleton(&bones_mesh, &anat, &atlas, .all, &anchors);

    var snapper = try ba.BoneCortexSnapper.init(gpa, &bones_mesh);
    defer snapper.deinit();

    var muscles_mesh = qm.QuadMesh.init(gpa);
    defer muscles_mesh.deinit();
    const mres = try anat_muscles.buildDetailedMuscles(&muscles_mesh, &anat, &atlas, &anchors, &snapper, region);

    var empty = qm.QuadMesh.init(gpa);
    defer empty.deinit();
    const comp = try compiler.compileLayered(gpa, &bones_mesh, &muscles_mesh, &empty, &empty, &empty, sp, pr, false);
    return .{
        .compiled = comp,
        .pose = pr,
        .muscle_count = mres.muscle_count,
        .muscle_quads = muscles_mesh.quads.items.len,
        .muscle_verts = muscles_mesh.verts.items.len,
        .audit = mres.audit,
    };
}

/// Shared-skeleton muscle builder (reuses a single prebuilt `bones_mesh + anchors + BoneCortexSnapper` across
/// Base / Atrophy / Hypertrophy morph renders — eliminates 200% redundant skeleton & BVH construction!).
pub const BoneBaseCache = struct {
    pose: pose_mod.PoseResult,
    bones_mesh: qm.QuadMesh,
    anchors: ba.OsteoAnchors,
    snapper: ba.BoneCortexSnapper,

    pub fn init(gpa: std.mem.Allocator, sp: spec.CharSpec, pose_kind: pose_mod.PoseKind) !BoneBaseCache {
        var dummy = qm.QuadMesh.init(gpa);
        defer dummy.deinit();
        const pr = pose_mod.applyPose(&dummy, sp, pose_kind);
        const atlas = ansur.LandmarkAtlas.init(sp, pr, 0.0);
        var anat = anat_sys.AnatomyScene.init(gpa);
        defer anat.deinit();
        var bones_mesh = qm.QuadMesh.init(gpa);
        errdefer bones_mesh.deinit();
        var anchors: ba.OsteoAnchors = undefined;
        try anat_bones.buildDetailedSkeleton(&bones_mesh, &anat, &atlas, .all, &anchors);
        const snapper = try ba.BoneCortexSnapper.init(gpa, &bones_mesh);
        return .{ .pose = pr, .bones_mesh = bones_mesh, .anchors = anchors, .snapper = snapper };
    }

    pub fn deinit(self: *BoneBaseCache) void {
        self.bones_mesh.deinit();
        self.snapper.deinit();
    }
};

pub fn buildMusclesOnBase(
    gpa: std.mem.Allocator,
    base: *const BoneBaseCache,
    sp: spec.CharSpec,
    region: anat_muscles.MuscleRegion,
) !struct {
    compiled: compiler.CompiledMesh,
    pose: pose_mod.PoseResult,
    muscle_count: usize,
    muscle_quads: usize,
    muscle_verts: usize,
    audit: ba.AttachmentAudit,
} {
    const atlas = ansur.LandmarkAtlas.init(sp, base.pose, 0.0);
    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();
    var muscles_mesh = qm.QuadMesh.init(gpa);
    defer muscles_mesh.deinit();
    const mres = try anat_muscles.buildDetailedMuscles(&muscles_mesh, &anat, &atlas, &base.anchors, &base.snapper, region);
    var empty = qm.QuadMesh.init(gpa);
    defer empty.deinit();
    const comp = try compiler.compileLayered(gpa, &base.bones_mesh, &muscles_mesh, &empty, &empty, &empty, sp, base.pose, false);
    return .{
        .compiled = comp,
        .pose = base.pose,
        .muscle_count = mres.muscle_count,
        .muscle_quads = muscles_mesh.quads.items.len,
        .muscle_verts = muscles_mesh.verts.items.len,
        .audit = mres.audit,
    };
}

/// Dumps a complete L1 Bones + OsteoAnchors + prebuilt 20-tree Bone BVH binary snapshot to disk for instant micro-DLL reuse!
pub fn dumpBonesSnapshot(gpa: std.mem.Allocator, io: std.Io, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind, out_path: []const u8) !void {
    const sp = ansur.deriveFromParams(p);
    var dummy = qm.QuadMesh.init(gpa);
    defer dummy.deinit();
    const pr = pose_mod.applyPose(&dummy, sp, pose_kind);
    const atlas = ansur.LandmarkAtlas.init(sp, pr, 0.0);
    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();
    var bones_mesh = qm.QuadMesh.init(gpa);
    defer bones_mesh.deinit();
    var anchors: ba.OsteoAnchors = undefined;
    try anat_bones.buildDetailedSkeleton(&bones_mesh, &anat, &atlas, .all, &anchors);
    var snapper = try ba.BoneCortexSnapper.init(gpa, &bones_mesh);
    defer snapper.deinit();
    try snap_cache.saveBones(gpa, io, out_path, pr, &bones_mesh, anat.strands.items, &anchors, &snapper);
}

/// Dumps a complete L1 Bones + L2 Muscles + Posed Skin LOD1/LOD2 + prebuilt 20-tree Surface BVH snapshot to disk!
pub fn dumpAnatomySnapshot(gpa: std.mem.Allocator, io: std.Io, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind, out_path: []const u8) !void {
    const sp = ansur.deriveFromParams(p);
    var base = qm.QuadMesh.init(gpa);
    defer base.deinit();
    const bres = try body.buildBody(&base, sp);
    try head.buildHead(&base, sp, bres.neck_ring);

    var lod1 = try subdiv.subdivide(gpa, &base, 1);
    defer lod1.deinit();
    var lod2 = try subdiv.subdivide(gpa, &lod1, 1);
    defer lod2.deinit();
    _ = pose_mod.applyPose(&lod1, sp, pose_kind);
    const pr = pose_mod.applyPose(&lod2, sp, pose_kind);
    const atlas = ansur.LandmarkAtlas.init(sp, pr, pr.y_shift);

    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();
    var bones_mesh = qm.QuadMesh.init(gpa);
    defer bones_mesh.deinit();
    var anchors: ba.OsteoAnchors = undefined;
    try anat_bones.buildDetailedSkeleton(&bones_mesh, &anat, &atlas, .all, &anchors);

    var bone_strands: std.ArrayList(anat_sys.AnatStrand) = .empty;
    defer bone_strands.deinit(gpa);
    try bone_strands.appendSlice(gpa, anat.strands.items);

    var bone_snapper = try ba.BoneCortexSnapper.init(gpa, &bones_mesh);
    defer bone_snapper.deinit();

    var muscles_mesh = qm.QuadMesh.init(gpa);
    defer muscles_mesh.deinit();
    _ = try anat_muscles.buildDetailedMuscles(&muscles_mesh, &anat, &atlas, &anchors, &bone_snapper, .all);

    var surf_snapper = try ba.TissueSurfaceSnapper.init(gpa, &bones_mesh, &muscles_mesh);
    defer surf_snapper.deinit();

    try snap_cache.saveAnatomy(gpa, io, out_path, pr, &bones_mesh, &muscles_mesh, &lod1, &lod2, bone_strands.items, &anchors, &surf_snapper);
}
