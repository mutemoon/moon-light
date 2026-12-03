//! Studio Director Interactive State (`ui/state.zig`).
//! Holds camera, lighting, visibility layers, full `AnatomyParams`, sculpt-process playback state,
//! and UI panel state — completely decoupled from Vulkan & windowing code!
const std = @import("std");
const params_mod = @import("../core/params.zig");
const pose_mod = @import("../anatomy/pose.zig");
const trace_mod = @import("../anatomy/trace.zig");
const stage3d = @import("../render/stage3d.zig");

pub const ParamTab = enum(u8) {
    global = 0,
    bone = 1,
    muscle = 2,
    fat = 3,
    skin = 4,

    pub fn label(self: ParamTab) []const u8 {
        return switch (self) {
            .global => "全局",
            .bone => "骨骼",
            .muscle => "肌肉",
            .fat => "脂肪",
            .skin => "皮肤",
        };
    }
};

pub const Page = enum(u8) { anatomy, vfx };
/// Effect-texture browser: which set (0 shared, then heroes), which texture, which channel view.
pub const VfxBrowse = struct {
    set: usize = 1,
    sel: usize = 0,
    /// 0 tinted, 1-4 R/G/B/A, 5 live (flipbook frames, flow and erosion).
    view: u8 = 0,
    scroll: f32 = 0,
};

pub const ComputeBackend = enum(u8) {
    cpu24 = 0,
    gpu_compute = 1,
};

pub const StudioState = struct {
    // Camera & lighting (framed cleanly between top toolbar and bottom process dock)
    yaw: f32 = 0.36,
    pitch: f32 = 0.08,
    dist: f32 = 3.92,
    target_y: f32 = 0.78,
    light_yaw: f32 = 0.52,
    light_elev: f32 = 0.54,

    // Rendering & anatomical layer visibility
    mode: stage3d.ViewMode = .toon,
    layers: stage3d.LayerFlags = .{
        .bone = true,
        .muscle = true,
        .fat = true,
        .vessel = true,
        .skin = .split_ecorche,
        .xray_alpha = 0.65,
    },

    // Full procedural sculpting parameters & pose
    params: params_mod.AnatomyParams = params_mod.AnatomyParams.fromPreset(.anime_teen),
    pose: pose_mod.PoseKind = .contrapposto,

    // Sculpt Process Inspector & Causal Playback
    process: stage3d.ProcessView = .{
        .active = false,
        .stage = .bones,
        .progress = 1.0,
        .show_guides = true,
        .xray_guides = true,
    },
    process_playing: bool = false,
    process_speed: f32 = 0.55, // stage progress per second

    // Page: anatomy sculpting, or the procedural effect-texture browser (V)
    page: Page = .anatomy,
    vfx: VfxBrowse = .{},

    // UI layout state
    active_tab: ParamTab = .bone,
    left_open: bool = true,
    right_open: bool = true,
    tab_scroll: [5]f32 = @splat(0.0),

    // Compute backend & non-blocking live drag preview controls
    backend: ComputeBackend = .cpu24,
    live_drag_preview: bool = true,

    // Dirty & action flags
    dirty_mesh: bool = false,
    dirty_preview: bool = false,
    dirty_overlay: bool = true,
    want_feedback: bool = false,
    want_diag: bool = false,
    resized: bool = false,
    w: u32 = 1440,
    h: u32 = 860,

    // Pointer tracking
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
            const idx = @intFromEnum(self.process.stage);
            if (idx + 1 < trace_mod.SculptStage.count) {
                self.process.stage = @enumFromInt(idx + 1);
                self.process.progress = 0.04;
            } else {
                self.process.progress = 1.0;
                self.process_playing = false;
            }
        }
    }

    pub fn needsSkinSolve(self: *const StudioState) bool {
        if (self.process.active) {
            return @intFromEnum(self.process.stage) >= @intFromEnum(trace_mod.SculptStage.skin_wrap);
        }
        return self.layers.skin != .none;
    }

    pub fn focusCamera(self: *StudioState, kind: enum { body, face, shoulder, wrist, sole, reset }) void {
        switch (kind) {
            .body => {
                self.target_y = 0.85;
                self.dist = 3.68;
                self.pitch = 0.08;
            },
            .face => {
                self.target_y = 1.42;
                self.dist = 0.78;
                self.pitch = 0.04;
            },
            .shoulder => {
                self.target_y = 1.18;
                self.dist = 1.25;
                self.pitch = 0.10;
            },
            .wrist => {
                self.target_y = 0.76;
                self.dist = 0.92;
                self.pitch = 0.06;
            },
            .sole => {
                self.target_y = 0.08;
                self.dist = 0.82;
                self.pitch = -0.35;
                self.yaw = 0.55;
            },
            .reset => {
                self.yaw = 0.36;
                self.pitch = 0.08;
                self.dist = 3.68;
                self.target_y = 0.85;
                self.light_yaw = 0.52;
                self.light_elev = 0.54;
            },
        }
    }
};
