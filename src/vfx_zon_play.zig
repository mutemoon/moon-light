//! Playback engine for data-driven `.zon` hero VFX + 3D hero afterimage pool.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const rig = @import("rig.zig");
const style = @import("style.zig");
const vfx = @import("vfx.zig");
const zon = @import("vfx_zon.zig");
const Renderer = @import("gfx/renderer.zig").Renderer;

const data = game.data;
const Vec2 = math.Vec2;
const Mat4 = math.Mat4;
const Game = game.Game;
const at = vfx.at;

const kit = @import("vfx_zon_kit.zig");
const zon_after = @import("vfx_zon_after.zig");
const zon_beats = @import("vfx_zon_beats.zig");
const zon_live = @import("vfx_zon_live.zig");
const zon_unit = @import("vfx_zon_unit.zig");
const zon_proj = @import("vfx_zon_proj.zig");
const zon_field = @import("vfx_zon_field.zig");
const zon_wall = @import("vfx_zon_wall.zig");
const ensureMgr = kit.ensureMgr;

pub const UnitOverride = zon_unit.UnitOverride;
pub const unitOverrides = zon_unit.unitOverrides;
pub const hasCustomFear = zon_unit.hasCustomFear;
pub const hasCustomShield = zon_unit.hasCustomShield;
pub const globalParanoia = zon_unit.globalParanoia;
pub const drawSummon = zon_unit.drawSummon;
pub const liveSummon = zon_unit.liveSummon;
pub const cast = zon_beats.cast;
pub const release = zon_beats.release;
pub const area = zon_beats.area;
pub const onHit = zon_beats.onHit;
pub const stepPending = zon_beats.stepPending;
pub const live = zon_live.live;
pub const projectile = zon_proj.projectile;
pub const field = zon_field.field;
pub const stepAfterimages = zon_after.stepAfterimages;

pub fn initGlobal(gpa: std.mem.Allocator, io: std.Io, bundle_dir: []const u8) void {
    if (kit.g_mgr != null) return;
    kit.g_mgr = zon.Manager.init(gpa, io, bundle_dir);
}

pub fn deinitGlobal() void {
    if (kit.g_mgr) |*m| {
        m.deinit();
        kit.g_mgr = null;
    }
    resetAfterimages();
}

pub fn pollHotReload(dt: f32) void {
    if (kit.g_mgr) |*m| m.pollHotReload(dt);
}

pub fn lastError() []const u8 {
    return if (kit.g_mgr) |*m| m.lastError() else "";
}

pub fn collectDirty(out: *[16]Renderer.PendingVfx) []const Renderer.PendingVfx {
    var raw: [16]zon.Manager.DirtyUpload = undefined;
    const list = collectDirtyRaw(&raw);
    for (list, 0..) |item, i| out[i] = .{ .slot = item.slot, .bytes = item.bytes };
    return out[0..list.len];
}

pub fn collectDirtyRaw(out: *[16]zon.Manager.DirtyUpload) []const zon.Manager.DirtyUpload {
    const m = &(kit.g_mgr orelse return &.{});
    return m.collectDirty(out);
}

pub fn resetAfterimages() void {
    kit.reset();
    zon_wall.reset();
}

pub fn screenHurtW(g: *Game, raw_hurt: f32) f32 {
    const gp = globalParanoia(g);
    return if (gp > 0.01) -gp else std.math.clamp(raw_hurt, 0, 0.85);
}

pub fn suppressFormSwapDial(kind: data.HeroKind) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    return s.def.suppress_form_swap_dial;
}

pub fn syncPetOut(st: *anim.State, p: Vec2, face: f32, scale: f32, lift_y: f32) void {
    const f2 = Vec2.fromAngle(face);
    const r2 = Vec2.init(f2.y, -f2.x);
    const head_p = at(p.add(f2.mul(1.15 * scale)), lift_y + 1.08 * scale);
    const chest_p = at(p, lift_y + 0.85 * scale);
    st.out = .{
        .skin = @splat(Mat4.identity),
        .head = head_p,
        .skull = at(p.add(f2.mul(0.88 * scale)), lift_y + 1.32 * scale),
        .grip = at(p.add(f2.mul(0.45 * scale)).add(r2.mul(0.42 * scale)), lift_y + 0.55 * scale),
        .off_head = head_p,
        .off_grip = at(p.add(f2.mul(0.45 * scale)).sub(r2.mul(0.42 * scale)), lift_y + 0.55 * scale),
        .foot_r = at(p.add(r2.mul(0.32 * scale)), lift_y),
        .foot_l = at(p.sub(r2.mul(0.32 * scale)), lift_y),
        .shield = chest_p,
        .chest = chest_p,
    };
}
