const std = @import("std");
const math = @import("math");
const ecs = @import("../ecs.zig");
const data = @import("data.zig");
const map = @import("map.zig");
pub const kits = @import("kits.zig");
pub const items = @import("items.zig");
pub const spellbook = @import("spellbook.zig");
pub const summon = @import("summon.zig");
const Vec2 = math.Vec2;
const Entity = ecs.Entity;

pub const Position = struct { p: Vec2, prev: Vec2, face: f32 = 0, prev_face: f32 = 0 };

pub const Stealth = enum(u8) { none, camouflage, invisible };

pub const Unit = struct {
    pub const max_count = 512;
    kind: data.UnitKind,
    team: u8,
    radius: f32,
    alive: bool = true,
    gold: f32 = 0,
    xp: f32 = 0,
    empowered: bool = false,
    brush: u8 = 0, // brush patch the unit stands in, 0 = none
    sheltered: bool = false, // on its own high ground, with no enemy up there or close by
    reveal: f32 = 0, // seconds left of being visible there after acting
    stealth: Stealth = .none,
};

pub const Credit = struct { hero: Entity = .none, time: f32 = -100 };

pub const Health = struct {
    pub const max_count = 512;
    hp: f32,
    max: f32,
    shield: f32 = 0,
    last_hit: f32 = -100, // game time of last damage taken
    last_src: Entity = .none,
    credits: [5]Credit = @splat(.{}), // recent enemy heroes, for assists
};

pub const Mover = struct {
    pub const max_count = 512;
    path: [map.max_path]Vec2 = undefined,
    len: usize = 0,
    i: usize = 0,
    goal: Vec2 = .{},
    repath: f32 = 0,
    stuck: f32 = 0,
    /// where the last step started: progress is measured from here, after others' bodies have stopped it
    from: Vec2 = .{},
    /// A planned way round bodies on the path (detour.zig): walk `detour[detour_i..detour_n]`, then resume the
    /// path at `detour_rejoin`.
    detour: [6]Vec2 = @splat(.{}),
    detour_n: u8 = 0,
    detour_i: u8 = 0,
    detour_rejoin: usize = 0,
    /// seconds until another detour may be planned
    detour_wait: f32 = 0,
    moving: bool = false,
    dash_t: f32 = 0,
    dash_vel: Vec2 = .{},
    dash_dur: f32 = 0,
    dash_arc_h: f32 = 0,
    dash_hide_body: bool = false,
    dash_surf_y: f32 = 0,
    dash_slot: u8 = 255, // ability resolved on landing
};

pub const OrderKind = enum { idle, move, attack, attack_move };
pub const Order = struct {
    pub const max_count = 512;
    kind: OrderKind = .idle,
    target: Entity = .none,
    point: Vec2 = .{},
};

pub const Attack = struct {
    pub const max_count = 512;
    cd: f32 = 0,
    windup: f32 = 0, // >0 while winding up
    target: Entity = .none,
    proj_speed: f32 = 0,
    anim: f32 = 0, // 1 -> 0 after a swing, for rendering
};

pub const BuffKind = enum {
    none,
    slow,
    root,
    grounded,
    silence,
    disarm,
    blind,
    stun,
    knockup,
    fear,
    charm,
    taunt,
    suppress,
    ms,
    stats,
    shield,
    regen,
    burn,
    empower,
    lunar,
    ember,
    whet,
    grievous,
    stasis,
    polymorph,
    spell_shield,
    unstoppable,
    stealth,
    nearsight,
};
pub const Buff = struct {
    kind: BuffKind = .none,
    value: f32 = 0,
    time: f32 = 0,
    dur: f32 = 0, // >0: linear decay (time / dur)
    stats: data.Stats = .{},
    src: Entity = .none,
};
pub const Buffs = struct {
    pub const max_count = 512;
    list: [12]Buff = @splat(.{}),
    /// Bit k set while some entry has kind k, so `has` reads one word instead of the whole list. Derived from
    /// `list`: kept by `add`, `remove` and `settle` (call it after changing kinds in place); hash.zig skips it.
    kinds: u32 = 0,

    fn bit(k: BuffKind) u32 {
        return @as(u32, 1) << @intCast(@intFromEnum(k));
    }
    pub fn has(b: *const Buffs, k: BuffKind) bool {
        const yes = b.kinds & bit(k) != 0;
        if (std.debug.runtime_safety) std.debug.assert(yes == for (b.list) |x| {
            if (x.kind == k) break true;
        } else false);
        return yes;
    }
    /// Recounts `kinds` from the list.
    pub fn settle(b: *Buffs) void {
        var m: u32 = 0;
        for (b.list) |x| m |= bit(x.kind);
        b.kinds = m & ~bit(.none);
    }
    /// Same-kind effects refresh instead of stacking; shields stack.
    pub fn add(b: *Buffs, n: Buff) void {
        var free: ?*Buff = null;
        for (&b.list) |*x| {
            if (x.kind == n.kind and n.kind != .shield and n.kind != .stats) {
                // A weaker effect must not shorten or replace a stronger one.
                if (n.value >= x.value) {
                    const t = @max(x.time, n.time);
                    x.* = n;
                    if (n.kind == .stun or n.kind == .root or n.kind == .knockup or n.kind == .suppress) x.time = t;
                }
                return;
            }
            if (x.kind == .none and free == null) free = x;
        }
        if (free) |f| {
            f.* = n;
            b.kinds |= bit(n.kind) & ~bit(.none);
        }
    }
    pub fn remove(b: *Buffs, k: BuffKind) void {
        for (&b.list) |*x| if (x.kind == k) {
            x.* = .{};
        };
        b.kinds &= ~bit(k);
    }
};

pub const LaneWalker = struct {
    pub const max_count = 480;
    lane: u8,
    wp: usize = 0,
};

pub const Tower = struct {
    pub const max_count = 48;
    lane: u8,
    tier: u8,
    target: Entity = .none,
    ramp: f32 = 0,
    vulnerable: bool = false,
    relight: f32 = 0, // seconds until broken barracks fire up again
    disabled: f32 = 0, // seconds stunned/disabled (霆 R)
};

/// A jungle monster: where it stands guard, and whether it is walking back there.
pub const Wild = struct {
    pub const max_count = 64;
    camp: u8,
    home: Vec2,
    face: f32,
    back: bool = false,
};

/// An ability between key press and hit.
pub const Cast = struct {
    slot: u8 = 255,
    t: f32 = 0,
    at: Vec2 = .{},
    owner_kind: data.HeroKind = .warden,
    origin_slot: u8 = 255,
    rank: u8 = 1,
    is_override: bool = false,
    convert_ad_to_ap: bool = false,
    form: u8 = 0,
    cast_variant: u8 = 0,
};

pub const UndoSnap = struct { items: [6]data.ItemId, gold: f32 };

pub const Hero = struct {
    pub const max_count = 16;
    kind: data.HeroKind,
    slot: u8, // index within team
    level: u8 = 1,
    xp: f32 = 0,
    points: u8 = 1,
    gold: f32 = 500,
    total_gold: f32 = 500,
    mp: f32 = 0,
    rank: [4]u8 = @splat(0),
    cd: [4]f32 = @splat(0),
    cd_max: [4]f32 = @splat(1),
    blink_cd: f32 = 0,
    items: [6]data.ItemId = @splat(.none),
    undo_buf: [8]UndoSnap = undefined,
    undo_n: u8 = 0,
    lifeline_cd: f32 = 0,
    cast_lock: f32 = 0,
    cast: Cast = .{},
    queued: ?struct { slot: u8, at: Vec2, until: f32 } = null, // pressed while still recovering
    respawn: f32 = 0,
    recall: f32 = 0, // channel progress in seconds, 0 = not recalling
    kills: u16 = 0,
    deaths: u16 = 0,
    assists: u16 = 0,
    cs: u16 = 0,
    streak: u8 = 0,
    aggro_until: f32 = 0, // towers & minions focus this hero until then
    damage_done: f32 = 0,
    damage_taken: f32 = 0,
    healing_done: f32 = 0,
    ward_charges: u8 = 1,
    ward_cd: f32 = 0,
    kit: kits.State = .{},
    spell: spellbook.State = .{},
    item: items.State = .{},

    pub fn hasPassive(h: *const Hero, p: data.Passive) bool {
        for (h.items) |it| if (data.item(it).passive == p) return true;
        return false;
    }
};

pub const Bot = struct {
    pub const max_count = 16;
    lane: u8,
    jungle: bool = false, // clears camps instead of holding a lane
    think: f32 = 0,
    retreat: bool = false,
    next_item: usize = 0,
};

pub const DamageFlags = packed struct {
    basic: bool = false,
    ability: bool = false,
    crit: bool = false,
    proc: bool = false, // never triggers further on-hit effects
};

pub const Projectile = struct {
    pub const ProjMode = enum(u8) { homing, linear, boomerang_out, boomerang_back, orbit };
    pub const max_count = 512;
    src: Entity,
    team: u8,
    speed: f32,
    dmg: f32,
    dtype: data.DamageType,
    flags: DamageFlags,
    target: Entity = .none, // homing when set, else linear
    dir: Vec2 = .{},
    left: f32 = 0, // remaining range (linear)
    width: f32 = 0,
    pierce: bool = false,
    explode: f32 = 0,
    ability: ?*const data.Ability = null,
    hits: [12]Entity = @splat(.none),
    nhits: u8 = 0,
    color: [3]f32,
    size: f32 = 22,
    push: f32 = 0, // signed displacement on explosion, units
    mode: ProjMode = .linear,
    blockable: bool = true,
    reflectable: bool = true,
    reflected: bool = false,
    stop_on_wall: bool = false,
    max_range: f32 = 0,
    return_dmg: f32 = 0,
    return_dtype: data.DamageType = .true_damage,
    orbit_angle: f32 = 0,
    orbit_radius: f32 = 0,
    orbit_speed: f32 = 0,
    orbit_ttl: f32 = 0,
    origin_src: Entity = .none,
    arc_h: f32 = 0,
    no_collide: bool = false,
    vfx_variant: u8 = 0,
    vfx_slot: u8 = 255,
    start_p: Vec2 = .{},
    curve: f32 = 0,
    hit_style: ?data.Style = null,
    victim_unit: Entity = .none,
    victim_team: u8 = 0,
    victim_hero: u8 = 255,
    has_victim_mesh: bool = false,
};

pub const Zone = struct {
    pub const max_count = 128;
    src: Entity,
    team: u8,
    ability: *const data.Ability,
    dmg: f32,
    delay: f32,
    total_delay: f32,
    ticks: u8,
    push: f32 = 0,
};

pub const FxKind = enum { ring, burst, cone, beam, arrow, telegraph_rect, telegraph_ring, telegraph_cone, telegraph_crescent, sky_bolt, telegraph_bezier, bezier_arc, arc_bolt, sky_drop, telegraph_laser, wall_contour };
pub const Fx = struct {
    kind: FxKind,
    t: f32 = 0,
    dur: f32,
    radius: f32,
    color: [3]f32,
    dir: f32 = 0,
    width: f32 = 0,
    to: Vec2 = .{},
    team: u8 = 0,
    inner: f32 = 0,
    mid: Vec2 = .{},
    up: f32 = 0,
};

pub const Spec = struct {
    pos: Position,
    unit: Unit,
    health: Health,
    stats: data.Stats,
    mover: Mover,
    order: Order,
    attack: Attack,
    buffs: Buffs,
    lane: LaneWalker,
    tower: Tower,
    wild: Wild,
    hero: Hero,
    bot: Bot,
    summon: summon.Comp,
    proj: Projectile,
    zone: Zone,
    fx: Fx,
};

pub const World = ecs.World(Spec, 1024);
