const std = @import("std");
const params_mod = @import("../core/params.zig");
const pose_mod = @import("../anatomy/pose.zig");
const trace_mod = @import("../anatomy/trace.zig");
const stage3d = @import("../render/stage3d.zig");

pub const ParamTab = enum(u8) { global = 0, bone = 1, muscle = 2, fat = 3, skin = 4 };
pub const Page = enum(u8) { anatomy, vfx };
pub const VfxBrowse = struct { set: usize = 1, sel: usize = 0, view: u8 = 0, scroll: f32 = 0 };
pub const ComputeBackend = enum(u8) { cpu24 = 0, gpu_compute = 1 };

pub const StudioState = struct {
    yaw: f32 = 0.36,
    pitch: f32 = 0.08,
    dist: f32 = 3.92,
    target_y: f32 = 0.78,
    light_yaw: f32 = 0.52,
    light_elev: f32 = 0.54,
    mode: stage3d.ViewMode = .toon,
    layers: stage3d.LayerFlags = .{ .bone = true, .muscle = true, .fat = true, .vessel = true, .skin = .split_ecorche, .xray_alpha = 0.65 },
    params: params_mod.AnatomyParams = params_mod.AnatomyParams.fromPreset(.anime_teen),
    pose: pose_mod.PoseKind = .contrapposto,
    process: stage3d.ProcessView = .{ .active = false, .stage = .bones, .progress = 1.0, .show_guides = true, .xray_guides = true },
    process_playing: bool = false,
    process_speed: f32 = 0.55,
    page: Page = .anatomy,
    vfx: VfxBrowse = .{},
    active_tab: ParamTab = .bone,
    left_open: bool = true,
    right_open: bool = true,
    tab_scroll: [5]f32 = @splat(0.0),
    backend: ComputeBackend = .cpu24,
    live_drag_preview: bool = true,
    dirty_mesh: bool = false,
    dirty_preview: bool = false,
    dirty_overlay: bool = true,
    want_feedback: bool = false,
    want_diag: bool = false,
    resized: bool = false,
    w: u32 = 1440,
    h: u32 = 860,
    last_x: f64 = 0,
    last_y: f64 = 0,
    has_mouse: bool = false,
    cursor_x: f64 = 720,
    cursor_y: f64 = 430,
    orbiting: bool = false,
    lighting: bool = false,

    pub fn selectPreset(self: *StudioState, preset: params_mod.PresetId) void {
        self.params = params_mod.AnatomyParams.fromPreset(preset);
        self.dirty_mesh = true;
        self.dirty_overlay = true;
    }

    pub fn resetCurrentTab(self: *StudioState) void {
        const base = params_mod.AnatomyParams.fromPreset(self.params.preset);
        switch (self.active_tab) {
            .global => self.params.global = base.global,
            .bone => self.params.bone = base.bone,
            .muscle => self.params.muscle = base.muscle,
            .fat => self.params.fat = base.fat,
            .skin => self.params.skin = base.skin,
        }
        self.dirty_mesh = true;
        self.dirty_overlay = true;
    }

    pub fn setProcessStage(self: *StudioState, stage: trace_mod.SculptStage, prog: f32) void {
        self.process.stage = stage;
        self.process.progress = std.math.clamp(prog, 0.0, 1.0);
        self.dirty_overlay = true;
    }

    pub fn stepProcess(self: *StudioState, dt: f32) void {
        if (!self.process.active or !self.process_playing) return;
        self.process.progress += dt * self.process_speed;
        self.dirty_overlay = true;
        if (self.process.progress >= 1.0) {
            const idx = @backingInt(self.process.stage);
            if (idx + 1 < trace_mod.SculptStage.count) {
                self.process.stage = @fromBackingInt(@intCast(idx + 1));
                self.process.progress = 0.04;
            } else {
                self.process.progress = 1.0;
                self.process_playing = false;
            }
        }
    }

    pub fn needsSkinSolve(self: *const StudioState) bool {
        if (self.process.active) return @backingInt(self.process.stage) >= @backingInt(trace_mod.SculptStage.skin_wrap);
        return self.layers.skin != .none;
    }

    pub fn cameraVectors(self: *const StudioState) struct { eye: stage3d.Vec3, at: stage3d.Vec3, light_dir: stage3d.Vec3 } {
        const at = stage3d.Vec3.init(0, self.target_y, 0);
        return .{
            .at = at,
            .eye = at.add(stage3d.Vec3.init(@sin(self.yaw) * @cos(self.pitch) * self.dist, @sin(self.pitch) * self.dist, @cos(self.yaw) * @cos(self.pitch) * self.dist)),
            .light_dir = stage3d.Vec3.init(@sin(self.light_yaw) * @cos(self.light_elev), @sin(self.light_elev), @cos(self.light_yaw) * @cos(self.light_elev)).norm(),
        };
    }

    pub const FocusTarget = enum { body, face, shoulder, wrist, sole, reset };

    pub fn focusCamera(self: *StudioState, kind: FocusTarget) void {
        const presets = [_]struct { ty: f32, d: f32, p: f32, y: ?f32, reset_l: bool }{
            .{ .ty = 0.85, .d = 3.68, .p = 0.08, .y = null, .reset_l = false },
            .{ .ty = 1.42, .d = 0.78, .p = 0.04, .y = null, .reset_l = false },
            .{ .ty = 1.18, .d = 1.25, .p = 0.10, .y = null, .reset_l = false },
            .{ .ty = 0.76, .d = 0.92, .p = 0.06, .y = null, .reset_l = false },
            .{ .ty = 0.08, .d = 0.82, .p = -0.35, .y = 0.55, .reset_l = false },
            .{ .ty = 0.85, .d = 3.68, .p = 0.08, .y = 0.36, .reset_l = true },
        };
        const cfg = presets[@backingInt(kind)];
        self.target_y = cfg.ty;
        self.dist = cfg.d;
        self.pitch = cfg.p;
        if (cfg.y) |yw| self.yaw = yw;
        if (cfg.reset_l) {
            self.light_yaw = 0.52;
            self.light_elev = 0.54;
        }
    }
};
