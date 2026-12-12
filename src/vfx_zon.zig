const std = @import("std");
const game = @import("sim/game.zig");
const style = @import("style.zig");
const anim = @import("anim.zig");
const vfx = @import("vfx.zig");
const vfx_mesh = @import("vfx_mesh.zig");
const rt = @import("vfxtex/root.zig").runtime;
const sh_vt = @import("vfxtex/root.zig").shared;

const data = game.data;
const assets = @import("assets.zig");

pub const PropKind = enum {
    boulder,
    crag,
    ledge,
    banner,
    barrel,
    turret,
    apex_turret,
    lantern,
    sherd,
    rubble,
    bush,
    reed,
    fern,
    grass,
    bloom,
    jack_box,
    shark,
    shark_fin,
    trident,
    scythe,
    critter,
    hourglass,
    spear,
    greatsword,
    axe,
    spectral_rider,
    tentacle,
    gauntlet,
    forge_ram,
    mushroom,
    rooster_head,
    pub fn toAsset(self: PropKind) assets.Asset {
        return switch (self) {
            inline else => |tag| @field(assets.Asset, @tagName(tag)),
        };
    }
};

pub const PalColor = enum { gold, moon, ink, sprout, flame, ice, void_c, mist, blood, storm, rose, venom, aqua, sand, shadow, ember, steel, spectral, violet, magenta, azure, royal_blue, sky, frost, teal, jade, emerald, lime, sunlight, amber, orange_fire, crimson, dark_red, sakura, hot_pink, amethyst, indigo, void_purple, bronze, silver, ivory, sea_blue, coral };
pub const ColSlot = enum { a, b, c, d, t };
pub const RampKind = enum { strike, bloom, mark, smoke, ember };
pub const Pt = enum { ground, chest, head, skull, weapon_tip, grip, off_head, off_grip, back_l, back_r };

pub fn palRgb(p: PalColor) [3]f32 {
    return switch (p) {
        .gold => style.gold,
        .moon => style.moon,
        .ink => style.ink,
        .sprout => style.ui.sprout,
        .void_c => style.ui.magic,
        .mist => style.celadon,
        .storm => style.ui.mp,
        inline else => |tag| @field(style.vfx_pal, @tagName(tag)),
    };
}
pub fn pickCol(col: ColSlot, hue: [3]f32, accent: [3]f32, team_col: [3]f32) [3]f32 {
    return ([5][3]f32{ hue, accent, style.moon, style.ink, team_col })[@backingInt(col)];
}
pub fn pickRamp(k: RampKind) *const vfx.Ramp {
    return switch (k) {
        inline else => |tag| &@field(vfx.ramp, @tagName(tag)),
    };
}

pub const BeatKind = enum { shell, stamp, sprite, emit, flash, shock, light, fissure, afterimage, arc, sweep, splinter, bolt, shards, teeth, tiles, recall, halo, dial, ripple, seam, mist, flecks, motes, beam_fx, erupt_prop };
pub const BeatDef = struct { what: BeatKind = .sprite, pt: Pt = .ground, at: f32 = 0, col: ColSlot = .a, col2: ?ColSlot = null, k: f32 = 1.0, a: f32 = 0.9, r: f32 = 1.0, r_mul: f32 = 0, h: f32 = 1.0, h_mul: f32 = 0, dur: f32 = 0.35, dur_mul: f32 = 0, fwd: f32 = 0, up: f32 = 0, right: f32 = 0, tex: []const u8 = "", mask: []const u8 = "", flow: f32 = 0, erode: f32 = 0.5, scroll: [2]f32 = .{ 0.6, 0.2 }, mscale: f32 = 1.5, toon: bool = false, distort: bool = false, ramp: ?RampKind = null, shake: f32 = 0, shell_kind: vfx_mesh.Kind = .dome, half: f32 = 1.2, tilt: f32 = 0, roll: f32 = 0, spin: f32 = 0, wrap: f32 = 2, rim: f32 = 1, s0: f32 = 0.7, s1: ?f32 = null, ink: bool = false, rot_rel: f32 = 0, add: f32 = 1, over: bool = true, pk: vfx.PK = .glow, count: u16 = 8, speed: [2]f32 = .{ 1, 3 }, jitter: f32 = 0.3, spread: f32 = 0.8, life: [2]f32 = .{ 0.3, 0.6 }, up_vel: f32 = 0, grav: f32 = 0, drag: f32 = 0, flat: bool = false, stretch: f32 = 0, grow: f32 = 0, radial: bool = false, height: f32 = 0.09, dk: ?vfx.DK = null, after_count: u8 = 0, hold_dur: f32 = 0, return_dur: f32 = 0, wake_tex: []const u8 = "", hold_strip_a: f32 = 0.75, return_only_wake: bool = false, pal: ?PalColor = null, pal2: ?PalColor = null, ring_r: f32 = 0, ring_r_mul: f32 = 0, when_target_buff: ?game.comp.BuffKind = null, when_variant: ?u8 = null, dark_core: bool = false, ground_strip: bool = true, no_white_core: bool = false, inward: bool = false, swirl_tan: f32 = 0.0, prop_asset: ?PropKind = null, prop_scale: f32 = 1.0, fall_from_y: f32 = 0, linger_dur: f32 = 0, pitch0: f32 = 0, pitch1: f32 = 0, formation_v: bool = false, prop_fade: f32 = 0, prop_glow: f32 = 0, to_dest: bool = false, dark_tint: bool = false, wake_ink: bool = false };
pub const ProjVfx = struct { tex: []const u8 = "", mask: []const u8 = "", shell_kind: ?vfx_mesh.Kind = null, follow_arc: bool = false, r: f32 = 0.55, h: f32 = 0.9, spin: f32 = 2.0, ink: bool = false, toon: bool = false, distort: bool = false, col: ColSlot = .a, col2: ?ColSlot = null, pal: ?PalColor = null, pal2: ?PalColor = null, k: f32 = 1.25, a: f32 = 0.92, trail_w: f32 = 0.55, trail_l: f32 = 1.6, trail_strip: bool = true, trail_col: ?ColSlot = null, trail_pal: ?PalColor = null, trail_add: f32 = 1.0, curve_trail: bool = false, trail_col2: ?ColSlot = null, trail_pal2: ?PalColor = null, flow: f32 = 0.8, emit_pk: ?vfx.PK = null, emit_tex: []const u8 = "", tether_to_src: bool = false, tether_dark: bool = false, tether_tex: []const u8 = "", tether_mask: []const u8 = "", tether_r: f32 = 0, tether_src_pt: Pt = .grip, add: f32 = 1.0, fixed_rot: ?f32 = null, target_tex: []const u8 = "", target_r: f32 = 1.25, target_col: ColSlot = .a, target_spin: f32 = 1.8, step_dist: f32 = 0, step_tex: []const u8 = "", step_r: f32 = 1.1, step_h: f32 = 2.2, step_dur: f32 = 0.55, step_shell: vfx_mesh.Kind = .pillar, fly_h: ?f32 = null, dark_core: bool = false, tether_col: ?ColSlot = null, tether_pal: ?PalColor = null, step_fissure: bool = false, step_col: ?ColSlot = null, step_pal: ?PalColor = null, prop_asset: ?PropKind = null, prop_scale: f32 = 1.0, pitch_to_vel: bool = false, prop_tumble: bool = false, emit_count: u8 = 1, emit_span: f32 = 0, emit_size: f32 = 0, emit_add: ?f32 = null, scale_from_proj_size: bool = false, ground_rest: bool = false, roll_speed: f32 = 0, render_victim_mesh: bool = false, prop_glow: f32 = 0 };
pub const TetherVfx = struct { tex: []const u8 = "", mask: []const u8 = "", col: ColSlot = .a, col2: ?ColSlot = null, col3: ?ColSlot = null, pal: ?PalColor = null, pal2: ?PalColor = null, pal3: ?PalColor = null, k: f32 = 1.0, r: f32 = 0.24, dark_core: bool = false, core_k: f32 = 1.4, endpoint_rings: bool = true, src_pt: Pt = .chest, dst_y: f32 = 1.05, scroll: [2]f32 = .{ 1.2, 0.3 }, mscale: f32 = 1.6, toon: bool = false, distort: bool = true, emit_tex: []const u8 = "", reverse_flow: bool = false, ink: bool = false, use_field_origin: bool = false, src_y: f32 = 1.05, extend_over_life: bool = false, scroll_speed: f32 = 0, progress_dyn_u_idx: u8 = 255, progress_dyn_u_max: f32 = 1.0, twin_src_pt: ?Pt = null, src_tip_pal: ?PalColor = null, dst_sep: f32 = 0 };
pub const FieldVfx = struct { tex: []const u8 = "", mask: []const u8 = "", shell_kind: ?vfx_mesh.Kind = .curtain, ground_tex: []const u8 = "", ground_a: f32 = 0.72, ground_add: f32 = 1.0, h: f32 = 2.6, spin: f32 = 0.8, scroll: [2]f32 = .{ 1.2, 0.3 }, mscale: f32 = 1.8, ink: bool = false, toon: bool = false, distort: bool = true, col: ColSlot = .a, col2: ColSlot = .b, pal: ?PalColor = null, pal2: ?PalColor = null, k: f32 = 1.0, ink_ground: bool = false, emit_tex: []const u8 = "", emit_add: f32 = 1.0, perimeter_ring: bool = false, ring_w: f32 = 0.12, ring_a: f32 = 0.85, tether_to_owner: bool = false, center_shell: ?vfx_mesh.Kind = null, center_r: f32 = 0.42, center_h: f32 = 0.75, center_tex: []const u8 = "", center_up: f32 = 0, center_orbit_r: f32 = 0, center_orbit_speed: f32 = 2.4, center_dark_core: bool = false, segment_rails: bool = false, wall_a: f32 = 0.88, rail_tex: []const u8 = "", rail_r: f32 = 0.15, rail_a: f32 = 0.92, post_tex: []const u8 = "", post_ink: ?bool = null, post_a: f32 = 0.92, post_r: f32 = 0.38, orbit_emit: bool = false, orbit_flat: bool = false, orbit_count: u8 = 0, orbit_speed: f32 = 2.2, emit_size: f32 = 0.24, enemy_mark_tex: []const u8 = "", enemy_mark_r: f32 = 1.15, enemy_mark_count: u8 = 2, ring_col: ?ColSlot = null, ring_pal: ?PalColor = null, ground_col: ?ColSlot = null, ground_pal: ?PalColor = null, emit_col: ?ColSlot = null, emit_pal: ?PalColor = null, prop_tint_col: ?ColSlot = null, prop_tint_pal: ?PalColor = null, prop_kind: ?PropKind = null, prop_scale: f32 = 1.0, center_prop: ?PropKind = null, center_prop_scale: f32 = 1.0, grid_prop: ?PropKind = null, grid_prop_scale: f32 = 0.55, rise_dur: f32 = 0.0, sink_dur: f32 = 0.0, respect_radius: bool = false, spire_count: u8 = 0, hp_tick_ring: bool = false, charge_dial: bool = false, center_after_charge: bool = false, portal_endpoints: bool = false, entry_ground_tex: []const u8 = "", entry_ground_r: f32 = 1.6, tunnel_beam: bool = false, tunnel_r: f32 = 0.65, perimeter_rect: bool = false, chain_radius_mul: f32 = 0, chain_trail_tex: []const u8 = "", entry_ground_a: ?f32 = null, suppress_segment_ground: bool = false, portal_ring_tex: []const u8 = "", prop_cluster: u8 = 0, hero_decoy: bool = false, decoy_fade: f32 = 0.45, decoy_tint: bool = true, ring_col2: ?ColSlot = null, ring_pal2: ?PalColor = null, trap_stealth_fade: f32 = 0, orbit_prop: ?PropKind = null, center_prop_tilt: f32 = 0, center_prop_tilt_end: f32 = 0, center_prop_bob: f32 = 0, center_prop_spin: f32 = 0, radial_sweep: bool = false, sweep_hand: bool = false, sweep_r: f32 = 0, sweep_col: ?ColSlot = null, sweep_pal: ?PalColor = null, orbit_up: f32 = 0.15, endpoint_ground_tex: []const u8 = "", endpoint_ground_r: f32 = 1.8, endpoint_prop: ?PropKind = null, endpoint_prop_cluster: u8 = 0, endpoint_prop_scale: f32 = 1.0, ground_crack_tex: []const u8 = "", ground_crack_w: f32 = 1.2, center_fall_tex: []const u8 = "", center_fall_from_y: f32 = 0, center_fall_y: f32 = 1.0, center_fall_size: f32 = 0.9, center_fall_col: ?ColSlot = null, center_fall_pal: ?PalColor = null, trap_trigger_glow: f32 = 0 };
pub const OrbitItem = struct { pt: Pt = .chest, tex: []const u8 = "", count: u8 = 1, orbit_r: f32 = 0.9, up: f32 = 0.2, speed: f32 = 1.5, size: f32 = 0.38, spin: f32 = 1.0, col: ColSlot = .a, min_stacks: u16 = 0, shell_kind: ?vfx_mesh.Kind = null, shell_r: f32 = 0, dyn_u_idx: u8 = 255, dyn_u_val: u8 = 0, ink: bool = false, dark_core: bool = false, toon: bool = false };
pub const LiveRule = struct { when_buff: ?game.comp.BuffKind = null, on_shielded_allies: bool = false, dyn_u_idx: u8 = 255, dyn_u_val: u8 = 0, dyn_u_ge: bool = false, when_dyn_f_pos: u8 = 255, when_dyn_f_zero: u8 = 255, when_channel: bool = false, pt: Pt = .chest, fwd: f32 = 0, up: f32 = 0, right: f32 = 0, tex: []const u8 = "", mask: []const u8 = "", shell_kind: ?vfx_mesh.Kind = null, decal_kind: ?vfx.DK = null, r: f32 = 0.6, h: f32 = 0.6, half: f32 = 1.2, tilt: f32 = 0, rot_rel: f32 = 0, spin: f32 = 1.5, col: ColSlot = .a, col2: ?ColSlot = null, pal: ?PalColor = null, pal2: ?PalColor = null, k: f32 = 1.1, a: f32 = 0.82, add: f32 = 1.0, fixed_rot: ?f32 = null, ink: bool = false, toon: bool = false, distort: bool = false, emit_pk: ?vfx.PK = null, emit_rate: f32 = 16, emit_size: f32 = 0.18, emit_speed: f32 = 2.0, emit_spread: f32 = 0.8, emit_stretch: f32 = 0, emit_up: f32 = 0.6, emit_grav: f32 = 0, emit_life: [2]f32 = .{ 0.18, 0.36 }, face_rot: bool = false, count_from_dyn_u: u8 = 255, arc_span: ?f32 = null, aim_target: bool = false, orient_to_target: bool = false, target_reticle: bool = false, line_tex: []const u8 = "", line_w: f32 = 0.10, rail_w: f32 = 0.0, reticle_ring: bool = true, body_glow: f32 = 0, on_marked_enemies: bool = false, on_buffed_allies: bool = false, mark_val: f32 = 0, mark_val_max: f32 = 0, stack_ring_max: u8 = 0, stack_orbit: bool = false, stack_orbit_up: f32 = 1.05, stack_orbit_size: f32 = 0.22, stack_orbit_speed: f32 = 3.2, scent_trail: bool = false, freeze_pose: bool = false, stone_tint: f32 = 0, hide_body: bool = false, surf_y: f32 = 0, surf_prop: ?PropKind = null, surf_vertical: bool = false, surf_tint_pal: ?PalColor = null, when_dashing: bool = false, ghost_pt_idx: u8 = 255, ghost_fade: f32 = 0.45, ghost_tint: bool = false, ghost_dur: f32 = 0, ghost_ribbon_tex: []const u8 = "", afterimage_col: ?ColSlot = null, afterimage_pal: ?PalColor = null, fill_progress: bool = false, owner_pointer: bool = false, pointer_tex: []const u8 = "", pointer_r: f32 = 1.6, pointer_dist: f32 = 1.1, body_tint_pal: ?PalColor = null, body_fade: f32 = 0, wall_submerge_y: f32 = 0, wall_edge_orb: bool = false, dash_arc_ribbon: bool = false, dash_arc_w: f32 = 0.28, dash_wake_dur: f32 = 0, pointer_from_target: bool = false, pointer_dark_core: bool = false, pet_body: ?anim.PetBody = null, pet_scale: f32 = 0.85, body_scale: f32 = 1.0, submerge_y: f32 = 0, radial_countdown: bool = false, orbit_prop: ?PropKind = null, orbit_prop_scale: f32 = 0.85, orbit_prop_tilt: f32 = 0.28, orbit_prop_count: u8 = 4, stack_embed_prop: ?PropKind = null, stack_embed_scale: f32 = 0.85, body_spin: f32 = 0, whirl_pose: bool = false, whirl_tilt: f32 = 0.14, world_aligned: bool = false, attach_prop: ?PropKind = null, attach_prop_scale: f32 = 1.0, attach_prop_glow: f32 = 1.5, paranoia_vignette: f32 = 0, r_dyn_f_idx: u8 = 255, r_dyn_f_max_t: f32 = 3.0, r_max: f32 = 0, fwd_from_r: bool = false, ground_rest: bool = false, roll_speed: f32 = 0, yaw_locked: bool = false, follow_dash_arc: bool = false, attach_prop_bob: f32 = 0, attach_prop_preserve_mats: bool = false, bounce_dyn_f_idx: u8 = 255, bounce_period: f32 = 0.625, bounce_h: f32 = 0, bounce_squash: f32 = 0, body_scale_xz: f32 = 1.0, body_scale_y: f32 = 1.0, pull_back_max: f32 = 0, pull_back_dyn_f_idx: u8 = 255, pull_back_max_t: f32 = 1.2, body_tint_alpha: f32 = 1.0, body_rim_pal: ?PalColor = null, body_rim_k: f32 = 0, pet_glow: f32 = 0.35, pet_tint_override: bool = false, flicker: f32 = 0 };
pub const SummonVfx = struct { tag: u8 = 255, body: ?anim.PetBody = .beetle, owner_hero: bool = false, clone_target: bool = false, slam_hinge: bool = false, clone_fade: f32 = 0.28, clone_dark: bool = false, clone_tint_override: bool = false, instant_spawn: bool = false, ring_col: ?ColSlot = null, ring_pal: ?PalColor = null, prop_asset: ?PropKind = null, prop_scale: f32 = 1.0, prop_y: f32 = 0, up: f32 = 0.35, spin_mesh: bool = true, scale: f32 = 0.85, col: ColSlot = .a, col2: ?ColSlot = null, pal: ?PalColor = null, pal2: ?PalColor = null, glow: f32 = 0.45, tex: []const u8 = "", shell_kind: ?vfx_mesh.Kind = null, r: f32 = 0.55, h: f32 = 0.55, spin: f32 = 1.5, ink: bool = false, toon: bool = false, emit_pk: ?vfx.PK = null, emit_tex: []const u8 = "", emit_rate: f32 = 12, emit_size: f32 = 0.16, emit_add: f32 = 1.0, emit_col: ?ColSlot = null, emit_pal: ?PalColor = null, ring_r: f32 = 0.52, vision_cone: bool = false, cone_r: f32 = 4.5, cone_half: f32 = 0.55, cone_col: ?ColSlot = null, cone_pal: ?PalColor = null };
pub const SkillShape = enum { circle, cone, rect, line, single, self, spin };
pub const VariantShape = struct { variant: u8, shape: SkillShape };
pub const SkillVfx = struct { shape: ?SkillShape = null, alt_shape: ?SkillShape = null, variant_shapes: []const VariantShape = &.{}, cast: []const BeatDef = &.{}, release: []const BeatDef = &.{}, area: []const BeatDef = &.{}, on_hit: []const BeatDef = &.{}, proj: ?ProjVfx = null, proj_variants: []const ProjVfx = &.{}, field: ?FieldVfx = null, tether: ?TetherVfx = null };
pub const HitVfx = struct { tex: []const u8 = "", slash_tex: []const u8 = "", scale: f32 = 1.0, k: f32 = 1.0, toon: bool = false, col: ColSlot = .a };
pub const HeroVfx = struct { primary: ?PalColor = null, accent: PalColor = .gold, dash_afterimage: bool = true, suppress_form_swap_dial: bool = false, textures: []const rt.TexDef, signature: []const OrbitItem = &.{}, live_vfx: []const LiveRule = &.{}, summons: []const SummonVfx = &.{}, skills: [4]SkillVfx = .{ .{}, .{}, .{}, .{} }, hit: HitVfx = .{} };
pub const TexEntry = struct { name: []const u8, layer: u16, grid: u8, variants: bool, toon: bool };
pub const Slot = struct { active: bool = false, kind: data.HeroKind = .warden, slot_idx: u32 = 0, last_use: u64 = 0, mtime: i96 = 0, dirty: bool = false, arena: ?std.heap.ArenaAllocator = null, def: HeroVfx = undefined, mip_bytes: []u8 = &.{}, mip_offsets: [vfx.vt.mips]usize = @splat(0) };

fn tryDir(al: std.mem.Allocator, io2: std.Io, parts: []const []const u8) ?[]u8 {
    const p = std.fs.path.join(al, parts) catch return null;
    var dir = std.Io.Dir.cwd().openDir(io2, p, .{}) catch {
        al.free(p);
        return null;
    };
    dir.close(io2);
    return p;
}
pub const Manager = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    base_dir: ?[]u8 = null,
    slots: [rt.dyn_slots]Slot = @splat(.{}),
    missing: [data.hero_count]bool = @splat(false),
    tick_id: u64 = 1,
    reload_acc: f32 = 0,
    err_buf: [192]u8 = @splat(0),
    err_len: usize = 0,
    pub fn init(gpa: std.mem.Allocator, io: std.Io, bundle_dir: []const u8) Manager {
        var m: Manager = .{ .gpa = gpa, .io = io, .base_dir = resolveBaseDir(gpa, io, bundle_dir) };
        for (&m.slots, 0..) |*s, i| s.slot_idx = @intCast(i);
        return m;
    }
    pub fn deinit(m: *Manager) void {
        if (m.base_dir) |d| m.gpa.free(d);
        for (&m.slots) |*s| {
            if (s.arena) |*a| a.deinit();
            if (s.mip_bytes.len > 0) m.gpa.free(s.mip_bytes);
        }
        m.* = undefined;
    }
    fn resolveBaseDir(gpa: std.mem.Allocator, io: std.Io, bundle_dir: []const u8) ?[]u8 {
        if (bundle_dir.len > 0) if (tryDir(gpa, io, &.{ bundle_dir, "assets", "vfx" })) |p| return p;
        const exe = std.process.executableDirPathAlloc(io, gpa) catch return null;
        defer gpa.free(exe);
        for ([_][]const u8{ "", ".." }) |up| if (tryDir(gpa, io, &.{ exe, up, "assets", "vfx" })) |p| return p;
        return null;
    }
    pub fn lastError(m: *const Manager) []const u8 {
        return m.err_buf[0..m.err_len];
    }
    fn zonPath(m: *const Manager, buf: *[512]u8, kind: data.HeroKind) ?[]const u8 {
        return std.fmt.bufPrint(buf, "{s}/{s}.zon", .{ m.base_dir orelse "assets/vfx", @tagName(kind) }) catch null;
    }
    pub fn ensureLoaded(m: *Manager, kind: data.HeroKind) ?*const Slot {
        m.tick_id +%= 1;
        for (&m.slots) |*s| if (s.active and s.kind == kind) {
            s.last_use = m.tick_id;
            return s;
        };
        if (m.missing[@backingInt(kind)]) return null;
        var path_buf: [512]u8 = undefined;
        const path = m.zonPath(&path_buf, kind) orelse return null;
        const st = std.Io.Dir.cwd().statFile(m.io, path, .{}) catch {
            m.missing[@backingInt(kind)] = true;
            return null;
        };
        var target = &m.slots[0];
        for (&m.slots) |*s| {
            if (!s.active) {
                target = s;
                break;
            } else if (s.last_use < target.last_use) target = s;
        }
        m.loadIntoSlot(target, kind, path, st.mtime.toNanoseconds()) catch return null;
        return target;
    }
    fn loadIntoSlot(m: *Manager, s: *Slot, kind: data.HeroKind, path: []const u8, mtime: i96) !void {
        var new_arena = std.heap.ArenaAllocator.init(m.gpa);
        errdefer new_arena.deinit();
        const def = try parseFile(m.gpa, new_arena.allocator(), m.io, path, &m.err_buf, &m.err_len);
        _ = validateHeroVfx(&def, path, &m.err_buf, &m.err_len) catch return error.InvalidVfxZon;
        m.err_len = 0;
        if (s.mip_bytes.len == 0) s.mip_bytes = try m.gpa.alloc(u8, rt.slotMipOffsets(&s.mip_offsets));
        rt.buildSlotMips(def.textures, s.mip_bytes, s.mip_offsets);
        if (s.arena) |*old| old.deinit();
        s.* = .{ .active = true, .kind = kind, .slot_idx = s.slot_idx, .last_use = m.tick_id, .mtime = mtime, .dirty = true, .arena = new_arena, .def = def, .mip_bytes = s.mip_bytes, .mip_offsets = s.mip_offsets };
    }
    pub fn pollHotReload(m: *Manager, dt: f32) void {
        m.reload_acc += dt;
        if (m.reload_acc < 0.25) return;
        m.reload_acc = 0;
        var path_buf: [512]u8 = undefined;
        for (&m.slots) |*s| if (s.active) if (m.zonPath(&path_buf, s.kind)) |path| {
            const st = std.Io.Dir.cwd().statFile(m.io, path, .{}) catch continue;
            if (st.mtime.toNanoseconds() != s.mtime) m.loadIntoSlot(s, s.kind, path, st.mtime.toNanoseconds()) catch {
                s.mtime = st.mtime.toNanoseconds();
            };
        };
    }
    pub const DirtyUpload = struct { slot: u32, bytes: []const u8 };
    pub fn collectDirty(m: *Manager, out: *[rt.dyn_slots]DirtyUpload) []const DirtyUpload {
        var n: usize = 0;
        for (&m.slots) |*s| if (s.active and s.dirty and s.mip_bytes.len > 0) {
            s.dirty = false;
            out[n] = .{ .slot = s.slot_idx, .bytes = s.mip_bytes };
            n += 1;
        };
        return out[0..n];
    }
};
pub fn resolveTex(s: *const Slot, name: []const u8, flow: f32, erode: f32, toon: bool, mask_name: []const u8, scroll: [2]f32, mscale: f32, distort: bool) ?vfx.Tex {
    if (name.len == 0) return null;
    var base = resolveSingle(s, name) orelse return null;
    base.flow = flow;
    base.erode = erode;
    base.toon = base.toon or toon;
    return if (mask_name.len > 0) (if (resolveSingle(s, mask_name)) |msk| base.masked(msk, .{ .scroll = scroll, .scale = mscale, .distort = distort }) else base) else base;
}
fn failErr(err_buf: *[192]u8, err_len: *usize, comptime fmt: []const u8, args: anytype, err: anytype) anyerror {
    err_len.* = (std.fmt.bufPrint(err_buf, fmt, args) catch @as([]const u8, "")).len;
    return err;
}
fn sharedTexEnum(name: []const u8) ?sh_vt.T {
    return if (std.mem.startsWith(u8, name, "shared.")) std.meta.stringToEnum(sh_vt.T, name["shared.".len..]) else null;
}
fn findTexIdx(textures: []const rt.TexDef, name: []const u8) ?usize {
    for (textures, 0..) |*td, i| if (std.mem.eql(u8, td.name, name)) return i;
    return null;
}
fn resolveSingle(s: *const Slot, name: []const u8) ?vfx.Tex {
    if (std.mem.startsWith(u8, name, "shared.")) return switch (sharedTexEnum(name) orelse return null) {
        inline else => |t| vfx.tex(sh_vt, t, .{}),
    };
    const i = findTexIdx(s.def.textures, name) orelse return null;
    const td = &s.def.textures[i];
    return .{ .layer = rt.slotLayer(s.slot_idx, @intCast(i)), .grid = td.grid, .variants = td.variants, .toon = td.toon };
}
fn parseSlice(gpa: std.mem.Allocator, arena: std.mem.Allocator, src: [:0]const u8, path: []const u8, err_buf: *[192]u8, err_len: *usize) !HeroVfx {
    var diag: std.zon.parse.Diagnostics = undefined;
    @setEvalBranchQuota(75000);
    return std.zon.parse.fromSlice(HeroVfx, .{ .gpa = gpa, .arena = arena, .source = src, .diagnostics = &diag }) catch |e| {
        if (e == error.ParseZon and diag.errors.len > 0) err_len.* = (std.fmt.bufPrint(err_buf, "VFX热重载错误 {s}:{d}:{d} {s}", .{ path, diag.errors[0].loc.line + 1, diag.errors[0].loc.column + 1, diag.errors[0].msg }) catch @as([]const u8, "")).len;
        return e;
    };
}
pub fn parseFile(gpa: std.mem.Allocator, arena: std.mem.Allocator, io: std.Io, path: []const u8, err_buf: *[192]u8, err_len: *usize) !HeroVfx {
    const src_z = std.Io.Dir.cwd().readFileAllocOptions(io, path, gpa, .limited(512 * 1024), .of(u8), 0) catch return error.FileOpenFailed;
    defer gpa.free(src_z);
    return parseSlice(gpa, arena, src_z, path, err_buf, err_len);
}
const proj_tex_fields = [_][]const u8{ "tex", "mask", "emit_tex", "target_tex", "step_tex", "tether_tex", "tether_mask" };
fn checkTexFields(def: *const HeroVfx, item: anytype, comptime fields: []const []const u8, path: []const u8, err_buf: *[192]u8, err_len: *usize) !void {
    inline for (fields) |f| {
        const nm = @field(item, f);
        if (nm.len > 0 and (if (std.mem.startsWith(u8, nm, "shared.")) sharedTexEnum(nm) == null else findTexIdx(def.textures, nm) == null)) return failErr(err_buf, err_len, "{s}: 未定义贴图引用 '{s}'", .{ path, nm }, error.UnknownTexture);
    }
}
fn mixU64(acc: *u64, val: u64) void {
    acc.* = (acc.* ^ val) *% 0x100000001b3;
}
pub fn validateHeroVfx(def: *const HeroVfx, path: []const u8, err_buf: *[192]u8, err_len: *usize) !u64 {
    if (def.textures.len == 0 or def.textures.len > rt.max_per_hero) return failErr(err_buf, err_len, "{s}: textures 数量须在 1..{d} 之间", .{ path, rt.max_per_hero }, error.BadTextureCount);
    for (def.textures) |*td| if (td.layers.len == 0) return failErr(err_buf, err_len, "{s}: texture '{s}' 缺少 layers", .{ path, td.name }, error.EmptyLayers);
    try checkTexFields(def, def.hit, &.{ "tex", "slash_tex" }, path, err_buf, err_len);
    for (def.signature) |*sg| try checkTexFields(def, sg, &.{"tex"}, path, err_buf, err_len);
    for (def.live_vfx) |*lr| try checkTexFields(def, lr, &.{ "tex", "mask", "line_tex" }, path, err_buf, err_len);
    for (def.summons) |*sv| try checkTexFields(def, sv, &.{ "tex", "emit_tex" }, path, err_buf, err_len);
    for (&def.skills) |*sk| {
        if (sk.proj) |pr| try checkTexFields(def, pr, &proj_tex_fields, path, err_buf, err_len);
        for (sk.proj_variants) |pr| try checkTexFields(def, pr, &proj_tex_fields, path, err_buf, err_len);
        if (sk.field) |fd| try checkTexFields(def, fd, &.{ "tex", "mask", "ground_tex", "emit_tex", "center_tex", "enemy_mark_tex", "rail_tex", "post_tex" }, path, err_buf, err_len);
        if (sk.tether) |tv| try checkTexFields(def, tv, &.{ "tex", "mask", "emit_tex" }, path, err_buf, err_len);
        for ([_][]const BeatDef{ sk.cast, sk.release, sk.area, sk.on_hit }) |beats| for (beats) |*b| try checkTexFields(def, b, &.{ "tex", "mask", "wake_tex" }, path, err_buf, err_len);
    }
    var h: u64 = 0xcbf29ce484222325;
    mixU64(&h, if (def.primary) |pp| @as(u64, @backingInt(pp)) + 1 else 0);
    mixU64(&h, @backingInt(def.accent));
    for (def.textures) |*td| for (td.layers) |*ly| {
        mixU64(&h, @backingInt(ly.prim));
        mixU64(&h, @backingInt(ly.op));
        inline for (.{ ly.scale, ly.rot, ly.weight, ly.warp }) |fv| mixU64(&h, @as(u32, @bitCast(fv)));
        switch (ly.prim) {
            inline else => |pl| inline for (@typeInfo(@TypeOf(pl)).@"struct".field_names) |fname| mixU64(&h, switch (@TypeOf(@field(pl, fname))) {
                f32, u32, i32 => @as(u32, @bitCast(@field(pl, fname))),
                bool => @intFromBool(@field(pl, fname)),
                else => @backingInt(@field(pl, fname)),
            }),
        }
    };
    return h;
}
pub fn inferSkillShape(ab: data.Ability) ?SkillShape {
    return switch (ab.kind) {
        .nova, .zone => .circle,
        .cone => .cone,
        .bolt => .line,
        .self_buff => .self,
        .dash => if (ab.radius > 0) .circle else .line,
        .special => null,
    };
}
fn checkBeatGeometry(shape: SkillShape, ab: data.Ability, b: BeatDef, slot: usize, path: []const u8, err_buf: *[192]u8, err_len: *usize) !void {
    if (((b.what == .shock or b.what == .ripple) or (b.what == .stamp and b.tex.len == 0 and (b.dk == .shock or b.dk == .ripple))) and (shape == .line or shape == .rect or shape == .cone or shape == .single)) return failErr(err_buf, err_len, "{s}: skills[{d}] ({t}) 禁止使用 .{t}", .{ path, slot, shape, b.what }, error.ShapeShockForbidden);
    const is_dot_arc = b.what == .arc or (b.what == .stamp and b.tex.len == 0 and b.dk == .arc);
    if ((is_dot_arc or b.what == .sweep) and shape != .cone and shape != .spin) return failErr(err_buf, err_len, "{s}: skills[{d}] ({t}) 禁止使用 .{t}", .{ path, slot, shape, b.what }, error.ShapeArcForbidden);
    if (shape == .cone and ab.kind == .cone and is_dot_arc and b.half > ab.radius + 0.15) return failErr(err_buf, err_len, "{s}: skills[{d}] cone .arc half={d:.2} 超出判定 {d:.2}", .{ path, slot, b.half, ab.radius }, error.ConeArcTooWide);
}
pub fn validateSkillGeometry(def: *const HeroVfx, kind: data.HeroKind, path: []const u8, err_buf: *[192]u8, err_len: *usize) !void {
    const hd = data.hero(kind);
    for (def.skills, 0..) |sk, slot| {
        const ab = hd.abilities[slot];
        const base_shape: SkillShape = sk.shape orelse inferSkillShape(ab) orelse {
            if (sk.cast.len > 0 or sk.release.len > 0 or sk.area.len > 0 or sk.on_hit.len > 0) return failErr(err_buf, err_len, "{s}: skills[{d}] (.special) 缺少 .shape 标注", .{ path, slot }, error.MissingSkillShape);
            continue;
        };
        const alt_ab: ?data.Ability = if (hd.alt_abilities) |alts| alts[slot] else null;
        for ([_][]const BeatDef{ sk.cast, sk.release, sk.area, sk.on_hit }) |beats| for (beats) |b| {
            if (b.when_variant) |v| {
                const v_shape = for (sk.variant_shapes) |vs| {
                    if (vs.variant == v) break vs.shape;
                } else null;
                try checkBeatGeometry(v_shape orelse if (v == 1) (sk.alt_shape orelse (if (alt_ab) |aa| inferSkillShape(aa) else null) orelse base_shape) else base_shape, if (v == 1 and alt_ab != null) alt_ab.? else ab, b, slot, path, err_buf, err_len);
            } else {
                try checkBeatGeometry(base_shape, ab, b, slot, path, err_buf, err_len);
                if (sk.alt_shape) |as| try checkBeatGeometry(as, alt_ab orelse ab, b, slot, path, err_buf, err_len) else if (alt_ab) |aa| if (inferSkillShape(aa)) |ad| try checkBeatGeometry(ad, aa, b, slot, path, err_buf, err_len);
                for (sk.variant_shapes) |vs| try checkBeatGeometry(vs.shape, ab, b, slot, path, err_buf, err_len);
            }
        };
    }
}
test "vfx_zon: parses, validates, and hashes unique .zon recipe" {
    const sample: [:0]const u8 = ".{.accent=.moon,.textures=.{.{.name=\"wind\",.toon=true,.layers=.{.{.prim=.{.wind_spiral=.{.arms=4,.blades=3}}}}},.{.name=\"hit\",.layers=.{.{.prim=.{.shuriken=.{.blades=4}}}}}},.skills=.{.{.cast=.{.{.what=.emit,.tex=\"wind\",.s0=0.2},.{.what=.emit,.tex=\"wind\",.s0=0.2,.s1=0.6,.ramp=.strike}}},.{},.{},.{}},.hit=.{.tex=\"hit\"}}";
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var eb: [192]u8 = undefined;
    var el: usize = 0;
    const def = try parseSlice(std.testing.allocator, arena.allocator(), sample, "mem.zon", &eb, &el);
    try std.testing.expect((try validateHeroVfx(&def, "mem.zon", &eb, &el)) != 0 and def.textures.len == 2 and def.skills[0].cast[0].s1 == null and def.skills[0].cast[0].ramp == null and def.skills[0].cast[1].s1.? == 0.6 and def.skills[0].cast[1].ramp.? == .strike);
}
test "vfx_zon: parses compact single-line and defaulted .zon and formats parse errors" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var eb: [192]u8 = undefined;
    var el: usize = 0;
    const def = try parseSlice(std.testing.allocator, arena.allocator(), ".{.textures=.{.{.name=\"t\",.layers=.{.{.prim=.{.glow=.{}}}}}}}", "compact.zon", &eb, &el);
    try std.testing.expect((try validateHeroVfx(&def, "compact.zon", &eb, &el)) != 0);
    try validateSkillGeometry(&def, .warden, "compact.zon", &eb, &el);
    try std.testing.expect(def.accent == .gold and def.skills.len == 4 and PropKind.rooster_head.toAsset() == .rooster_head and pickRamp(.ember) == &vfx.ramp.ember);
    try std.testing.expectEqualSlices(f32, &style.gold, &palRgb(.gold));
    try std.testing.expectEqualSlices(f32, &style.vfx_pal.coral, &palRgb(.coral));
    const slot: Slot = .{ .slot_idx = 2, .def = def };
    try std.testing.expect(resolveTex(&slot, "shared.glow", 0, 0, false, "", .{ 0, 0 }, 1, false) != null and resolveTex(&slot, "shared.missing", 0, 0, false, "", .{ 0, 0 }, 1, false) == null and resolveTex(&slot, "t", 0.5, 0.2, true, "shared.mist", .{ 1, 0 }, 2, true) != null);
    var mgr = Manager.init(std.testing.allocator, std.testing.io, "");
    defer mgr.deinit();
    try std.testing.expectError(error.ParseZon, parseSlice(std.testing.allocator, arena.allocator(), ".{ .bad = 1 }", "bad.zon", &eb, &el));
    try std.testing.expect(std.mem.startsWith(u8, eb[0..el], "VFX热重载错误 bad.zon:"));
}
test "vfx_zon: validateSkillGeometry rejects shape mismatches" {
    var eb: [192]u8 = undefined;
    var el: usize = 0;
    const dummy_tex = [_]rt.TexDef{.{ .name = "t", .layers = &.{.{ .prim = .{ .glow = .{} } }} }};
    var def: HeroVfx = .{ .textures = &dummy_tex, .skills = .{ .{ .area = &.{.{ .what = .shock }} }, .{ .shape = .self, .area = &.{.{ .what = .arc }} }, .{ .area = &.{.{ .what = .arc }} }, .{ .shape = .circle, .area = &.{.{ .what = .shock }} } } };
    try std.testing.expectError(error.ShapeShockForbidden, validateSkillGeometry(&def, .warden, "warden.zon", &eb, &el));
    for ([_]struct { slot: usize, area: []const BeatDef, err: anyerror }{
        .{ .slot = 0, .area = &.{.{ .what = .arc, .half = 1.2 }}, .err = error.ConeArcTooWide },
        .{ .slot = 0, .area = &.{.{ .what = .arc, .half = 0.65 }}, .err = error.ShapeArcForbidden },
        .{ .slot = 1, .area = &.{.{ .what = .halo }}, .err = error.ShapeArcForbidden },
    }) |c| {
        def.skills[c.slot].area = c.area;
        try std.testing.expectError(c.err, validateSkillGeometry(&def, .warden, "warden.zon", &eb, &el));
    }
    def.skills[2].area = &.{.{ .what = .shock }};
    try validateSkillGeometry(&def, .warden, "warden.zon", &eb, &el);
    def.skills[3] = .{ .shape = .line, .alt_shape = .cone, .variant_shapes = &.{.{ .variant = 2, .shape = .circle }}, .area = &.{ .{ .when_variant = 0, .what = .flash }, .{ .when_variant = 1, .what = .arc, .half = 0.6 }, .{ .when_variant = 2, .what = .shock } } };
    try validateSkillGeometry(&def, .warden, "warden.zon", &eb, &el);
    def.skills[3].area = &.{.{ .when_variant = 0, .what = .shock }};
    try std.testing.expectError(error.ShapeShockForbidden, validateSkillGeometry(&def, .warden, "warden.zon", &eb, &el));
}
