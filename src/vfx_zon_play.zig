const k = @import("vfx_zon_kit.zig");
const Renderer = @import("gfx/renderer.zig").Renderer;
const zon_after = @import("vfx_zon_after.zig");
const zon_beats = @import("vfx_zon_beats.zig");
const zon_live = @import("vfx_zon_live.zig");
const zon_unit = @import("vfx_zon_unit.zig");
const zon_proj = @import("vfx_zon_proj.zig");
const zon_field = @import("vfx_zon_field.zig");
const zon_wall = @import("vfx_zon_wall.zig");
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
pub fn initGlobal(gpa: k.std.mem.Allocator, io: k.std.Io, bundle_dir: []const u8) void {
    if (k.g_mgr == null) k.g_mgr = k.zon.Manager.init(gpa, io, bundle_dir);
}
pub fn deinitGlobal() void {
    if (k.g_mgr) |*m| m.deinit();
    k.g_mgr = null;
    inline for (.{ &k.afterimages, &k.dash_wakes, &k.prop_anims, &k.beams, &k.pending }) |p| p.n = 0;
    k.proj_trails = @splat(.{});
    zon_wall.reset();
}
pub fn pollHotReload(dt: f32) void {
    if (k.g_mgr) |*m| m.pollHotReload(dt);
}
pub fn lastError() []const u8 {
    return if (k.g_mgr) |*m| m.lastError() else "";
}
pub fn collectDirty(out: *[16]Renderer.PendingVfx) []const Renderer.PendingVfx {
    var raw: [16]k.zon.Manager.DirtyUpload = undefined;
    const list = collectDirtyRaw(&raw);
    for (list, 0..) |item, i| out[i] = .{ .slot = item.slot, .bytes = item.bytes };
    return out[0..list.len];
}
pub fn collectDirtyRaw(out: *[16]k.zon.Manager.DirtyUpload) []const k.zon.Manager.DirtyUpload {
    return (k.g_mgr orelse return &.{}).collectDirty(out);
}
pub fn screenHurtW(g: *k.Game, raw_hurt: f32) f32 {
    const gp = globalParanoia(g);
    return if (gp > 0.01) -gp else k.std.math.clamp(raw_hurt, 0, 0.85);
}
pub fn suppressFormSwapDial(kind: k.data.HeroKind) bool {
    return (k.slot(kind) orelse return false).def.suppress_form_swap_dial;
}
pub fn syncPetOut(st: *k.anim.State, p: k.Vec2, face: f32, sc: f32, y: f32) void {
    const f = k.Vec2.fromAngle(face);
    const r = k.Vec2.init(f.y, -f.x);
    const head = k.at(p.add(f.mul(1.15 * sc)), y + 1.08 * sc);
    const chest = k.at(p, y + 0.85 * sc);
    st.out = .{ .skin = @splat(k.Mat4.identity), .head = head, .skull = k.at(p.add(f.mul(0.88 * sc)), y + 1.32 * sc), .grip = k.at(p.add(f.mul(0.45 * sc)).add(r.mul(0.42 * sc)), y + 0.55 * sc), .off_head = head, .off_grip = k.at(p.add(f.mul(0.45 * sc)).sub(r.mul(0.42 * sc)), y + 0.55 * sc), .foot_r = k.at(p.add(r.mul(0.32 * sc)), y), .foot_l = k.at(p.sub(r.mul(0.32 * sc)), y), .shield = chest, .chest = chest };
}
