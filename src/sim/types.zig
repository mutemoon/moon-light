//! Leaf types shared by the sim systems: entity handle, time step, events, commands.
//! Systems import this instead of game.zig when they only need these names.
const math = @import("math");
const ecs = @import("../ecs.zig");
const data = @import("data.zig");
const comp = @import("components.zig");
const Vec2 = math.Vec2;

pub const Entity = ecs.Entity;

pub const dt: f32 = 1.0 / 30.0;
pub const team_size = 5;

/// Short burst of light around somebody.
pub const Flash = enum { blink, teleport, level, lifeline };

/// One-way notifications for the presentation layer.
pub const Event = union(enum) {
    damage: struct { p: Vec2, amount: f32, dtype: data.DamageType, crit: bool, basic: bool, style: ?data.Style = null, variant: u8 = 0, src: Entity, dst: Entity },
    gold: struct { p: Vec2, amount: f32, hero: Entity },
    heal: struct { p: Vec2, amount: f32 },
    kill: struct { killer: Entity, victim: Entity, victim_kind: data.UnitKind, team: u8, p: Vec2, face: f32, hero: data.HeroKind, tier: u8 }, // team of the victim
    /// Windup begins / effect fires / windup interrupted.
    cast: struct { src: Entity, slot: u8, p: Vec2, dir: f32, a: *const data.Ability, variant: u8 = 0 },
    release: struct { src: Entity, slot: u8, p: Vec2, dir: f32, a: *const data.Ability, variant: u8 = 0 },
    cancel: struct { src: Entity },
    /// An ability resolved over an area (nova, cone, zone tick, explosion, dash landing).
    area: struct { p: Vec2, dir: f32, radius: f32, a: *const data.Ability, src: Entity = .none, push: f32 = 0, left: u8 = 0, variant: u8 = 0 },
    /// Signature-mechanic moments (kits.zig).
    kit: struct {
        src: Entity,
        tag: enum {
            reassemble, plant, perch, slash, vault, launch, ash_end,
            aatrox_q, aatrox_tether, aatrox_pull, aatrox_ult,
            riven_q, riven_r, fiora_q, fiora_vital, fiora_parry, fiora_zone, fiora_r,
            irelia_w, irelia_e, irelia_cage, camille_q, camille_hook, camille_cage, darius_q, darius_e, darius_r,
            mordekaiser_aura, mordekaiser_q, mordekaiser_w, mordekaiser_e, mordekaiser_realm, volibear_w, volibear_e, volibear_r, sett_w, sett_e, sett_r,
        },
        p: Vec2 = .{},
        to: Vec2 = .{},
        seg: u8 = 0,
    },
    shot: struct { src: Entity, p: Vec2, dir: f32 },
    level_up: struct { hero: Entity },
    flash: struct { p: Vec2, src: Entity, kind: Flash },
    ward: struct { src: Entity, team: u8, p: Vec2 },
    objective: struct { kind: data.UnitKind, team: u8, p: Vec2, spawn: bool },
    proj_interact: struct { p: Vec2, src: Entity, dst: Entity, kind: enum(u8) { block, intercept, reflect } },
    form_swap: struct { src: Entity, form: u8 },
    morph: struct { src: Entity, kind: data.HeroKind, start: bool },
};

pub const DamageEvent = struct {
    src: Entity,
    dst: Entity,
    amount: f32,
    dtype: data.DamageType,
    flags: comp.DamageFlags = .{},
    style: ?data.Style = null,
    variant: u8 = 0,
};

/// Everything a controller (human or bot) may ask a hero to do.
pub const Command = union(enum) {
    move: Vec2,
    attack: Entity,
    attack_move: Vec2,
    stop,
    cast: struct { slot: u8, at: Vec2 },
    level: u8,
    blink: Vec2,
    /// Cursor while a perch waits for its launch direction (隙's E).
    aim: Vec2,
    recall,
    buy: data.ItemId,
    sell: u8,
    undo,
    use_item: u8,
    place_ward: Vec2,
    /// Propose giving up or agree to it, or refuse (surrender.zig).
    surrender: bool,
};

/// `none` leaves the seat empty: its hero exists, dead and unseen.
pub const Control = enum { human, bot, none };
pub const Seat = struct { control: Control, hero: data.HeroKind };
/// Who plays each hero, per team and slot.
pub const Roster = [2][team_size]Seat;

pub const HeroPick = struct { kind: data.HeroKind, lane: u8 };

