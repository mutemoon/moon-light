const std = @import("std");
const spec = @import("../core/spec.zig");
const params_mod = @import("../core/params.zig");
const ansur = @import("../core/ansur2.zig");
const qm = @import("../core/quadmesh.zig");
const subdiv = @import("../core/subdiv.zig");
const jobs = @import("../core/jobs.zig");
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

pub const BuiltCharacter = struct { compiled: compiler.CompiledMesh, pose: pose_mod.PoseResult, manifold: qm.ManifoldReport, wrap: skin_wrap.WrapStats, attach_audit: ba.AttachmentAudit, bone_strands: usize, muscle_strands: usize, muscle_quads: usize, fat_strands: usize, vessel_strands: usize, cage_quads: usize, lod1_tris: usize, high_tris: usize, head_to_body_ratio: f32, leg_to_height_ratio: f32, waist_to_hip_ratio: f32, shoulder_to_hip_ratio: f32 };

pub const RebuildTiming = struct { stage_rebuilt: params_mod.DirtyStage = .none, bone_ms: f32 = 0.0, muscle_ms: f32 = 0.0, fat_ms: f32 = 0.0, skin_ms: f32 = 0.0, compile_ms: f32 = 0.0, total_ms: f32 = 0.0 };

fn appendPosedHair(gpa: std.mem.Allocator, dst: *qm.QuadMesh, sp: spec.CharSpec, pr: pose_mod.PoseResult, subdiv_levels: u32) !void {
    if (!sp.include_hair) return;
    var hair_cage = qm.QuadMesh.init(gpa);
    defer hair_cage.deinit();
    try hair.buildHair(&hair_cage, sp);
    var smooth_hair = try subdiv.subdivide(gpa, &hair_cage, if (subdiv_levels > 0) 1 else 0);
    defer smooth_hair.deinit();
    try dst.appendPosed(&smooth_hair, pr.skin_mats[@backingInt(spec.Bone.head)], pr.y_shift);
}
fn applyPoseDummy(gpa: std.mem.Allocator, sp: spec.CharSpec, pose_kind: pose_mod.PoseKind) !pose_mod.PoseResult {
    var dummy = qm.QuadMesh.init(gpa);
    defer dummy.deinit();
    return pose_mod.applyPose(&dummy, sp, pose_kind);
}
fn countVisibleStrands(strands: []const anat_sys.AnatStrand) struct { fat: usize, vessel: usize } {
    var fat: usize = 0;
    var vessel: usize = 0;
    for (strands) |st| {
        if (!st.visible) continue;
        if (st.layer == .fat) fat += 1 else if (st.layer == .vessel) vessel += 1;
    }
    return .{ .fat = fat, .vessel = vessel };
}
fn makeBuilt(sp: spec.CharSpec, comp: compiler.CompiledMesh, pr: pose_mod.PoseResult, man: qm.ManifoldReport, wrap: skin_wrap.WrapStats, audit: ba.AttachmentAudit, bone_cnt: usize, muscle_cnt: usize, muscle_quads: usize, fat_cnt: usize, ves_cnt: usize, cage_quads: usize) BuiltCharacter {
    return .{ .compiled = comp, .pose = pr, .manifold = man, .wrap = wrap, .attach_audit = audit, .bone_strands = bone_cnt, .muscle_strands = muscle_cnt, .muscle_quads = muscle_quads, .fat_strands = fat_cnt, .vessel_strands = ves_cnt, .cage_quads = cage_quads, .lod1_tris = (cage_quads * 4) * 2, .high_tris = comp.skin_range.count / 3, .head_to_body_ratio = sp.height / sp.head_h, .leg_to_height_ratio = sp.y_hip_joint / sp.height, .waist_to_hip_ratio = sp.waist_rx / sp.hip_rx, .shoulder_to_hip_ratio = sp.shoulder_x / sp.hip_rx };
}

fn buildCageMesh(gpa: std.mem.Allocator, sp: spec.CharSpec) !struct { base: qm.QuadMesh, man: qm.ManifoldReport, cage_quads: usize } {
    var base = qm.QuadMesh.init(gpa);
    errdefer base.deinit();
    const bres = try body.buildBody(&base, sp);
    try head.buildHead(&base, sp, bres.neck_ring);
    const man = try base.verifyManifold();
    return .{ .base = base, .man = man, .cage_quads = base.quads.items.len };
}

fn buildBaseSkins(gpa: std.mem.Allocator, sp: spec.CharSpec, pose_kind: pose_mod.PoseKind) !struct { man: qm.ManifoldReport, cage_quads: usize, lod1: qm.QuadMesh, lod2: qm.QuadMesh, pr: pose_mod.PoseResult } {
    var cage = try buildCageMesh(gpa, sp);
    defer cage.base.deinit();
    var lod1 = try subdiv.subdivide(gpa, &cage.base, 1);
    errdefer lod1.deinit();
    var lod2 = try subdiv.subdivide(gpa, &lod1, 1);
    errdefer lod2.deinit();
    _ = pose_mod.applyPose(&lod1, sp, pose_kind);
    const pr = pose_mod.applyPose(&lod2, sp, pose_kind);
    return .{ .man = cage.man, .cage_quads = cage.cage_quads, .lod1 = lod1, .lod2 = lod2, .pr = pr };
}

fn buildSkeletonAndMuscles(gpa: std.mem.Allocator, sp: spec.CharSpec, pr: pose_mod.PoseResult, anat: *anat_sys.AnatomyScene, bones_mesh: *qm.QuadMesh, muscles_mesh: *qm.QuadMesh, anchors: *ba.OsteoAnchors, bone_strands_out: ?*std.ArrayList(anat_sys.AnatStrand)) !struct { bone_cnt: usize, mres: anat_muscles.BuildResult, surf_snapper: ba.TissueSurfaceSnapper } {
    const atlas = ansur.LandmarkAtlas.init(sp, pr, pr.y_shift);
    try anat_bones.buildDetailedSkeleton(bones_mesh, anat, &atlas, .all, anchors);
    const bone_cnt = anat.strands.items.len;
    if (bone_strands_out) |bs| try bs.appendSlice(gpa, anat.strands.items);
    var snapper = try ba.BoneCortexSnapper.init(gpa, bones_mesh);
    defer snapper.deinit();
    const mres = try anat_muscles.buildDetailedMuscles(muscles_mesh, anat, &atlas, anchors, &snapper, .all);
    return .{ .bone_cnt = bone_cnt, .mres = mres, .surf_snapper = try ba.TissueSurfaceSnapper.init(gpa, bones_mesh, muscles_mesh) };
}

fn finalizeSkinAndVessels(gpa: std.mem.Allocator, sp: spec.CharSpec, pr: *pose_mod.PoseResult, skin_mesh: *qm.QuadMesh, bones_mesh: *const qm.QuadMesh, muscles_mesh: *const qm.QuadMesh, fat_mesh: *const qm.QuadMesh, anat_src: *const anat_sys.AnatomyScene, vessels_out: *qm.QuadMesh, wrap_opt: skin_wrap.WrapOptions, subdiv_levels: u32, extra_shift: []const *qm.QuadMesh) !skin_wrap.WrapStats {
    var grid = try @constCast(anat_src).buildTissueGrid(true);
    defer grid.deinit();
    const wrap_stats = try skin_wrap.shrinkWrapToAnatomyEx(gpa, skin_mesh, bones_mesh, muscles_mesh, fat_mesh, &grid, sp, wrap_opt);
    var vessel_scene = anat_sys.AnatomyScene.init(gpa);
    defer vessel_scene.deinit();
    for (anat_src.strands.items) |st| if (st.layer == .vessel) try vessel_scene.strands.append(gpa, st);
    try skin_wrap.seatVesselsInsideSkin(gpa, &vessel_scene, skin_mesh);
    vessels_out.reset();
    try vessel_scene.meshLayers(vessels_out, .{ .bone = false, .muscle = false, .fat = false, .vessel = true }, false);
    const mn_y = skin_mesh.minY();
    if (mn_y < 900.0 and @abs(mn_y) > 1e-4) {
        const dy = -mn_y;
        pr.head_center.y += dy;
        pr.y_shift += dy;
        skin_mesh.shiftY(dy);
        vessels_out.shiftY(dy);
        for (extra_shift) |m| m.shiftY(dy);
    }
    try appendPosedHair(gpa, skin_mesh, sp, pr.*, subdiv_levels);
    return wrap_stats;
}

pub const CharacterPipeline = struct {
    gpa: std.mem.Allocator,
    initialized: bool = false,
    last_params: params_mod.AnatomyParams = .{},
    last_pose: pose_mod.PoseKind = .contrapposto,
    last_subdiv: u32 = 2,
    last_stage: bool = true,
    cur_spec: spec.CharSpec = .{},
    base_preset: params_mod.PresetId = .anime_teen,
    base_pose: pose_mod.PoseKind = .contrapposto,
    has_baseline: bool = false,
    baseline_joints: [spec.bone_count]spec.Vec3 = @splat(.{}),
    baseline_anchors: ba.OsteoAnchors = undefined,
    base_skin_lod1: qm.QuadMesh,
    base_skin_posed: qm.QuadMesh,
    pr_pre_ground: pose_mod.PoseResult = undefined,
    manifold: qm.ManifoldReport = undefined,
    cage_quads: usize = 0,
    bones_mesh: qm.QuadMesh,
    bone_strands_cache: std.ArrayList(anat_sys.AnatStrand) = .empty,
    anchors: ba.OsteoAnchors = undefined,
    bone_snapper: ?ba.BoneCortexSnapper = null,
    muscles_mesh: qm.QuadMesh,
    muscle_count: usize = 0,
    muscle_audit: ba.AttachmentAudit = .{},
    surface_snapper: ?ba.TissueSurfaceSnapper = null,
    surface_bvh_gen: u64 = 0,
    gpu_hook: ?skin_wrap.GpuWrapHook = null,
    full_audit: bool = false,
    debug_profile: bool = false,
    comp_layers: [6]compiler.LayerCompiled = @splat(.{}),
    layer_gens: [6]u64 = @splat(0),
    pack_merged: bool = true,
    comp_dy: f32 = 0.0,
    anat_scene: anat_sys.AnatomyScene,
    fat_mesh: qm.QuadMesh,
    vessels_mesh_cache: qm.QuadMesh,
    skin_mesh_cache: qm.QuadMesh,
    wrap_stats_cache: skin_wrap.WrapStats = std.mem.zeroes(skin_wrap.WrapStats),
    cached_ground_dy: f32 = 0.0,
    skin_stale: bool = true,
    fat_strands: usize = 0,
    vessel_strands: usize = 0,
    built: ?BuiltCharacter = null,
    trace: trace_mod.SculptTrace,
    trace_y_shift: f32 = 0.0,
    last_timing: RebuildTiming = .{},

    pub fn init(gpa: std.mem.Allocator) CharacterPipeline {
        return .{ .gpa = gpa, .base_skin_lod1 = qm.QuadMesh.init(gpa), .base_skin_posed = qm.QuadMesh.init(gpa), .bones_mesh = qm.QuadMesh.init(gpa), .muscles_mesh = qm.QuadMesh.init(gpa), .anat_scene = anat_sys.AnatomyScene.init(gpa), .fat_mesh = qm.QuadMesh.init(gpa), .vessels_mesh_cache = qm.QuadMesh.init(gpa), .skin_mesh_cache = qm.QuadMesh.init(gpa), .trace = trace_mod.SculptTrace.init(gpa) };
    }

    pub fn deinit(self: *CharacterPipeline) void {
        if (self.built) |*b| b.compiled.deinit();
        if (self.surface_snapper) |*ss| ss.deinit();
        if (self.bone_snapper) |*bs| bs.deinit();
        for (&self.comp_layers) |*ly| ly.deinit(self.gpa);
        for ([7]*qm.QuadMesh{ &self.base_skin_lod1, &self.base_skin_posed, &self.bones_mesh, &self.muscles_mesh, &self.fat_mesh, &self.vessels_mesh_cache, &self.skin_mesh_cache }) |m| m.deinit();
        self.bone_strands_cache.deinit(self.gpa);
        self.anat_scene.deinit();
        self.trace.deinit();
    }

    fn resetSceneWithBones(self: *CharacterPipeline) !void {
        self.anat_scene.strands.clearRetainingCapacity();
        try self.anat_scene.strands.appendSlice(self.gpa, self.bone_strands_cache.items);
    }

    pub fn layerSlices(self: *const CharacterPipeline) [6]*const compiler.LayerCompiled {
        var out: [6]*const compiler.LayerCompiled = undefined;
        for (0..6) |i| out[i] = &self.comp_layers[i];
        return out;
    }
    pub fn bumpGen(g: *u64) void {
        g.* +%= 1;
        if (g.* == 0) g.* = 1;
    }

    pub fn rebuild(self: *CharacterPipeline, io: std.Io, next_params: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind, subdiv_levels: u32, include_stage: bool) !RebuildTiming {
        return self.rebuildEx(io, next_params, pose_kind, subdiv_levels, include_stage, true);
    }

    pub fn rebuildEx(self: *CharacterPipeline, io: std.Io, next_params: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind, subdiv_levels: u32, include_stage: bool, solve_skin: bool) !RebuildTiming {
        const t_total = jobs.nowTime(io);
        var dirty: params_mod.DirtyStage = if (!self.initialized or self.last_pose != pose_kind or self.last_stage != include_stage) .bone else params_mod.AnatomyParams.diffStage(self.last_params, next_params);
        if (self.initialized and self.last_subdiv != subdiv_levels and @backingInt(dirty) < @backingInt(params_mod.DirtyStage.skin)) dirty = .skin;
        const preset_changed = (!self.has_baseline or self.base_preset != next_params.preset or self.base_pose != pose_kind);
        if (preset_changed) dirty = .bone;
        if (dirty == .none and solve_skin and self.skin_stale) dirty = .skin;
        if (dirty == .none and self.built != null) return self.last_timing;

        if (@abs(self.trace_y_shift) > 1e-6) {
            self.trace.applyYShift(-self.trace_y_shift);
            self.trace_y_shift = 0.0;
        }

        var timing: RebuildTiming = .{ .stage_rebuilt = dirty };
        const sp = ansur.deriveFromParams(next_params);
        self.cur_spec = sp;
        const d_i = @backingInt(dirty);

        if (d_i >= @backingInt(params_mod.DirtyStage.bone)) {
            const t0 = jobs.nowTime(io);
            const bs_skins = try buildBaseSkins(self.gpa, sp, pose_kind);
            self.manifold = bs_skins.man;
            self.cage_quads = bs_skins.cage_quads;
            self.pr_pre_ground = bs_skins.pr;
            self.base_skin_lod1.deinit();
            self.base_skin_lod1 = bs_skins.lod1;
            self.base_skin_posed.deinit();
            self.base_skin_posed = bs_skins.lod2;

            const atlas = ansur.LandmarkAtlas.init(sp, self.pr_pre_ground, self.pr_pre_ground.y_shift);
            self.bones_mesh.reset();
            self.anat_scene.strands.clearRetainingCapacity();
            self.trace.clearAll();
            try anat_bones.buildDetailedSkeletonTraced(&self.bones_mesh, &self.anat_scene, &atlas, .all, &self.anchors, &self.trace);
            self.bone_strands_cache.clearRetainingCapacity();
            try self.bone_strands_cache.appendSlice(self.gpa, self.anat_scene.strands.items);

            if (self.bone_snapper) |*bs| bs.deinit();
            self.bone_snapper = try ba.BoneCortexSnapper.init(self.gpa, &self.bones_mesh);

            var cur_joints: [spec.bone_count]spec.Vec3 = undefined;
            for (0..spec.bone_count) |bi| cur_joints[bi] = atlas.pt(@fromBackingInt(@intCast(bi)), atlas.bind_joints[bi]);
            if (preset_changed) {
                self.base_preset = next_params.preset;
                self.base_pose = pose_kind;
                self.has_baseline = true;
                self.baseline_joints = cur_joints;
                self.baseline_anchors = self.anchors;
            }
            try self.trace.recordJoints(cur_joints, self.baseline_joints);
            try self.trace.recordOsteoAnchors(&self.anchors, &self.baseline_anchors);
            timing.bone_ms = jobs.elapsedMs(io, t0);
        }

        const atlas = ansur.LandmarkAtlas.init(sp, self.pr_pre_ground, self.pr_pre_ground.y_shift);
        if (d_i >= @backingInt(params_mod.DirtyStage.muscle)) {
            const t0 = jobs.nowTime(io);
            self.muscles_mesh.reset();
            self.trace.clearFromMuscles();
            try self.resetSceneWithBones();
            const mres = try anat_muscles.buildDetailedMusclesTraced(&self.muscles_mesh, &self.anat_scene, &atlas, &self.anchors, &self.bone_snapper.?, .all, &self.trace);
            self.muscle_count = mres.muscle_count;
            self.muscle_audit = mres.audit;
            if (self.surface_snapper) |*ss| ss.deinit();
            self.surface_snapper = try ba.TissueSurfaceSnapper.init(self.gpa, &self.bones_mesh, &self.muscles_mesh);
            bumpGen(&self.surface_bvh_gen);
            timing.muscle_ms = jobs.elapsedMs(io, t0);
        }

        if (d_i >= @backingInt(params_mod.DirtyStage.fat)) {
            const t0 = jobs.nowTime(io);
            self.trace.clearFromFat();
            try self.resetSceneWithBones();
            try anat_tissues.buildFatAndVesselsAttached(&self.anat_scene, &atlas, &self.anchors, &self.surface_snapper.?, &self.trace);
            const vc = countVisibleStrands(self.anat_scene.strands.items);
            self.fat_strands = vc.fat;
            self.vessel_strands = vc.vessel;
            self.fat_mesh.reset();
            const fat_ranges = try jobs.allocFill([2]u32, self.gpa, self.trace.fats.items.len, .{ 0, 0 });
            defer self.gpa.free(fat_ranges);
            try self.anat_scene.meshLayersTraced(&self.fat_mesh, .{ .bone = false, .muscle = false, .fat = true, .vessel = false }, false, fat_ranges);
            for (self.trace.fats.items, 0..) |*ft, fi| {
                ft.quad_start = fat_ranges[fi][0];
                ft.quad_count = fat_ranges[fi][1];
            }
            timing.fat_ms = jobs.elapsedMs(io, t0);
        }

        var pr_final = self.pr_pre_ground;
        if (solve_skin) {
            const t_skin = jobs.nowTime(io);
            try self.skin_mesh_cache.copyFrom(if (subdiv_levels <= 1) &self.base_skin_lod1 else &self.base_skin_posed);
            self.wrap_stats_cache = try finalizeSkinAndVessels(self.gpa, sp, &pr_final, &self.skin_mesh_cache, &self.bones_mesh, &self.muscles_mesh, &self.fat_mesh, &self.anat_scene, &self.vessels_mesh_cache, .{ .prebuilt_bvh = if (self.surface_snapper) |*ss| &ss.bvh else null, .bvh_gen = self.surface_bvh_gen, .gpu_hook = self.gpu_hook, .full_audit = self.full_audit and (subdiv_levels >= 2), .substeps = if (subdiv_levels >= 2) 16 else 8, .polish_rounds = if (subdiv_levels >= 2) 4 else 2 }, subdiv_levels, &.{});
            self.cached_ground_dy = pr_final.y_shift - self.pr_pre_ground.y_shift;
            self.skin_stale = false;
            timing.skin_ms = jobs.elapsedMs(io, t_skin);
        } else {
            self.skin_stale = true;
            const mn_b = self.bones_mesh.minY();
            const dy = if (mn_b < 900.0 and mn_b < 0.004) -mn_b + 0.008 else 0.0;
            self.cached_ground_dy = dy;
            pr_final.head_center.y += dy;
            pr_final.y_shift += dy;
            if (d_i >= @backingInt(params_mod.DirtyStage.fat)) {
                self.vessels_mesh_cache.reset();
                try self.anat_scene.meshLayers(&self.vessels_mesh_cache, .{ .bone = false, .muscle = false, .fat = false, .vessel = true }, false);
                if (@abs(dy) > 1e-5) self.vessels_mesh_cache.shiftY(dy);
            }
        }

        const dy = self.cached_ground_dy;
        const t_comp = jobs.nowTime(io);
        const d_dy = dy - self.comp_dy;
        const dy_changed = @abs(d_dy) > 1e-4;
        if (@abs(dy) > 1e-5) {
            self.trace.applyYShift(dy);
            self.trace_y_shift = dy;
        }
        const need = [5]bool{
            !self.initialized or d_i >= @backingInt(params_mod.DirtyStage.bone),
            !self.initialized or d_i >= @backingInt(params_mod.DirtyStage.muscle),
            !self.initialized or d_i >= @backingInt(params_mod.DirtyStage.fat),
            !self.initialized or dy_changed or solve_skin or d_i >= @backingInt(params_mod.DirtyStage.fat),
            !self.initialized or dy_changed or solve_skin,
        };
        const srcs = [5]*const qm.QuadMesh{ &self.bones_mesh, &self.muscles_mesh, &self.fat_mesh, &self.vessels_mesh_cache, &self.skin_mesh_cache };
        for (0..5) |li| {
            if (need[li]) {
                self.comp_layers[li].deinit(self.gpa);
                self.comp_layers[li] = try compiler.compileSingleLayer(self.gpa, srcs[li], sp, pr_final, li == 4, if (li < 3) dy else 0.0);
                bumpGen(&self.layer_gens[li]);
            } else if (li < 3 and dy_changed) {
                for (self.comp_layers[li].verts) |*v| v.pos[1] += d_dy;
                bumpGen(&self.layer_gens[li]);
            }
        }
        if (!self.initialized or self.last_stage != include_stage) {
            self.comp_layers[5].deinit(self.gpa);
            self.comp_layers[5] = try compiler.buildStageLayer(self.gpa, include_stage);
            bumpGen(&self.layer_gens[5]);
        }
        self.comp_dy = dy;

        const comp: compiler.CompiledMesh = if (self.pack_merged) try compiler.packLayers(self.gpa, self.comp_layers[0..5], self.skin_mesh_cache.quads.items.len, self.skin_mesh_cache.verts.items.len, include_stage) else .{ .gpa = self.gpa, .verts = &.{}, .indices = &.{}, .quad_count = self.skin_mesh_cache.quads.items.len, .vert_count_logical = self.skin_mesh_cache.verts.items.len };
        self.trace.finalizeStats();
        timing.compile_ms = jobs.elapsedMs(io, t_comp);
        timing.total_ms = jobs.elapsedMs(io, t_total);

        if (self.built) |*old| old.compiled.deinit();
        self.built = makeBuilt(sp, comp, pr_final, self.manifold, self.wrap_stats_cache, self.muscle_audit, self.bone_strands_cache.items.len, self.muscle_count, self.muscles_mesh.quads.items.len, self.fat_strands, self.vessel_strands, self.cage_quads);
        self.initialized = true;
        self.last_params = next_params;
        self.last_pose = pose_kind;
        self.last_subdiv = subdiv_levels;
        self.last_stage = include_stage;
        self.last_timing = timing;
        return timing;
    }
};

pub fn build(gpa: std.mem.Allocator, sp: spec.CharSpec, pose_kind: pose_mod.PoseKind, subdiv_levels: u32, include_stage: bool) !BuiltCharacter {
    var cage = try buildCageMesh(gpa, sp);
    defer cage.base.deinit();
    var smooth_skin = try subdiv.subdivide(gpa, &cage.base, subdiv_levels);
    defer smooth_skin.deinit();
    var pr_final = pose_mod.applyPose(&smooth_skin, sp, pose_kind);

    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();
    var bones_mesh = qm.QuadMesh.init(gpa);
    defer bones_mesh.deinit();
    var muscles_mesh = qm.QuadMesh.init(gpa);
    defer muscles_mesh.deinit();
    var anchors: ba.OsteoAnchors = undefined;
    var bm = try buildSkeletonAndMuscles(gpa, sp, pr_final, &anat, &bones_mesh, &muscles_mesh, &anchors, null);
    defer bm.surf_snapper.deinit();

    const atlas = ansur.LandmarkAtlas.init(sp, pr_final, pr_final.y_shift);
    try anat_tissues.buildFatAndVesselsAttached(&anat, &atlas, &anchors, &bm.surf_snapper, null);
    const vc = countVisibleStrands(anat.strands.items);

    var fat_mesh = qm.QuadMesh.init(gpa);
    defer fat_mesh.deinit();
    try anat.meshLayers(&fat_mesh, .{ .bone = false, .muscle = false, .fat = true, .vessel = false }, false);
    var vessels_mesh = qm.QuadMesh.init(gpa);
    defer vessels_mesh.deinit();

    const wrap_stats = try finalizeSkinAndVessels(gpa, sp, &pr_final, &smooth_skin, &bones_mesh, &muscles_mesh, &fat_mesh, &anat, &vessels_mesh, .{ .prebuilt_bvh = &bm.surf_snapper.bvh, .full_audit = true }, subdiv_levels, &.{ &bones_mesh, &muscles_mesh, &fat_mesh });
    const comp = try compiler.compileLayered(gpa, &bones_mesh, &muscles_mesh, &fat_mesh, &vessels_mesh, &smooth_skin, sp, pr_final, include_stage);
    return makeBuilt(sp, comp, pr_final, cage.man, wrap_stats, bm.mres.audit, bm.bone_cnt, bm.mres.muscle_count, muscles_mesh.quads.items.len, vc.fat, vc.vessel, cage.cage_quads);
}

pub fn buildBonesOnly(gpa: std.mem.Allocator, sp: spec.CharSpec, pose_kind: pose_mod.PoseKind, region: anat_bones.BoneRegion) !struct { compiled: compiler.CompiledMesh, pose: pose_mod.PoseResult, bone_quads: usize, bone_verts: usize, proxy_count: usize } {
    const pr = try applyPoseDummy(gpa, sp, pose_kind);
    const atlas = ansur.LandmarkAtlas.init(sp, pr, 0.0);
    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();
    var bones_mesh = qm.QuadMesh.init(gpa);
    defer bones_mesh.deinit();
    try anat_bones.buildDetailedSkeleton(&bones_mesh, &anat, &atlas, region, null);
    const comp = try compiler.compileLayered(gpa, &bones_mesh, &qm.QuadMesh.empty, &qm.QuadMesh.empty, &qm.QuadMesh.empty, &qm.QuadMesh.empty, sp, pr, false);
    return .{ .compiled = comp, .pose = pr, .bone_quads = bones_mesh.quads.items.len, .bone_verts = bones_mesh.verts.items.len, .proxy_count = anat.strands.items.len };
}

pub const BoneBaseCache = struct {
    pose: pose_mod.PoseResult,
    bones_mesh: qm.QuadMesh,
    anchors: ba.OsteoAnchors,
    snapper: ba.BoneCortexSnapper,

    pub fn initWithStrands(gpa: std.mem.Allocator, sp: spec.CharSpec, pose_kind: pose_mod.PoseKind, anat_out: ?*anat_sys.AnatomyScene) !BoneBaseCache {
        const pr = try applyPoseDummy(gpa, sp, pose_kind);
        const atlas = ansur.LandmarkAtlas.init(sp, pr, 0.0);
        var local_anat = anat_sys.AnatomyScene.init(gpa);
        defer local_anat.deinit();
        const anat = anat_out orelse &local_anat;
        var bones_mesh = qm.QuadMesh.init(gpa);
        errdefer bones_mesh.deinit();
        var anchors: ba.OsteoAnchors = undefined;
        try anat_bones.buildDetailedSkeleton(&bones_mesh, anat, &atlas, .all, &anchors);
        return .{ .pose = pr, .bones_mesh = bones_mesh, .anchors = anchors, .snapper = try ba.BoneCortexSnapper.init(gpa, &bones_mesh) };
    }
    pub fn init(gpa: std.mem.Allocator, sp: spec.CharSpec, pose_kind: pose_mod.PoseKind) !BoneBaseCache {
        return initWithStrands(gpa, sp, pose_kind, null);
    }
    pub fn deinit(self: *BoneBaseCache) void {
        self.bones_mesh.deinit();
        self.snapper.deinit();
    }
};

pub const MuscleInspectResult = struct { compiled: compiler.CompiledMesh, pose: pose_mod.PoseResult, muscle_count: usize, muscle_quads: usize, muscle_verts: usize, audit: ba.AttachmentAudit };

pub fn buildMusclesOnBase(gpa: std.mem.Allocator, base: *const BoneBaseCache, sp: spec.CharSpec, region: anat_muscles.MuscleRegion) !MuscleInspectResult {
    const atlas = ansur.LandmarkAtlas.init(sp, base.pose, 0.0);
    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();
    var muscles_mesh = qm.QuadMesh.init(gpa);
    defer muscles_mesh.deinit();
    const mres = try anat_muscles.buildDetailedMuscles(&muscles_mesh, &anat, &atlas, &base.anchors, &base.snapper, region);
    const comp = try compiler.compileLayered(gpa, &base.bones_mesh, &muscles_mesh, &qm.QuadMesh.empty, &qm.QuadMesh.empty, &qm.QuadMesh.empty, sp, base.pose, false);
    return .{ .compiled = comp, .pose = base.pose, .muscle_count = mres.muscle_count, .muscle_quads = muscles_mesh.quads.items.len, .muscle_verts = muscles_mesh.verts.items.len, .audit = mres.audit };
}

pub fn buildMusclesOnly(gpa: std.mem.Allocator, sp: spec.CharSpec, pose_kind: pose_mod.PoseKind, region: anat_muscles.MuscleRegion) !MuscleInspectResult {
    var base = try BoneBaseCache.init(gpa, sp, pose_kind);
    defer base.deinit();
    return buildMusclesOnBase(gpa, &base, sp, region);
}

pub fn dumpBonesSnapshot(gpa: std.mem.Allocator, io: std.Io, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind, out_path: []const u8) !void {
    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();
    var base = try BoneBaseCache.initWithStrands(gpa, ansur.deriveFromParams(p), pose_kind, &anat);
    defer base.deinit();
    try snap_cache.saveBones(gpa, io, out_path, base.pose, &base.bones_mesh, anat.strands.items, &base.anchors, &base.snapper);
}

pub fn dumpAnatomySnapshot(gpa: std.mem.Allocator, io: std.Io, p: params_mod.AnatomyParams, pose_kind: pose_mod.PoseKind, out_path: []const u8) !void {
    const sp = ansur.deriveFromParams(p);
    var skins = try buildBaseSkins(gpa, sp, pose_kind);
    defer skins.lod1.deinit();
    defer skins.lod2.deinit();

    var anat = anat_sys.AnatomyScene.init(gpa);
    defer anat.deinit();
    var bones_mesh = qm.QuadMesh.init(gpa);
    defer bones_mesh.deinit();
    var muscles_mesh = qm.QuadMesh.init(gpa);
    defer muscles_mesh.deinit();
    var bone_strands: std.ArrayList(anat_sys.AnatStrand) = .empty;
    defer bone_strands.deinit(gpa);
    var anchors: ba.OsteoAnchors = undefined;
    var bm = try buildSkeletonAndMuscles(gpa, sp, skins.pr, &anat, &bones_mesh, &muscles_mesh, &anchors, &bone_strands);
    defer bm.surf_snapper.deinit();
    try snap_cache.saveAnatomy(gpa, io, out_path, skins.pr, &bones_mesh, &muscles_mesh, &skins.lod1, &skins.lod2, bone_strands.items, &anchors, &bm.surf_snapper);
}
