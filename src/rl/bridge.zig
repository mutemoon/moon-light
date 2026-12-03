//! State bridge between CPU `rl/env.zig` and GPU `gpu/moongpu.cu` (`BridgeState == MgpuEnvState`).
const std = @import("std");
const env = @import("env.zig");
const game = @import("../sim/game.zig");
const data = game.data;
const map = game.map;
const comp = game.comp;
const types = game.types;

pub const U: usize = 112;
pub const P: usize = 64;
pub const stats_f: usize = 20;
pub const ent_k: usize = env.ent_k;

pub const UnitSlot = extern struct {
    kind: i32 = 0,
    team: i32 = 0,
    alive: i32 = 0,
    used: i32 = 0,
    eid: i32 = 0,

    pos_x: f32 = 0,
    pos_y: f32 = 0,
    prev_x: f32 = 0,
    prev_y: f32 = 0,
    face: f32 = 0,
    radius: f32 = 0,

    hp: f32 = 0,
    hp_max: f32 = 0,
    shield_sum: f32 = 0,
    last_hit: f32 = -100,
    last_src: i32 = -1,

    stats: [stats_f]f32 = @splat(0),
    gold_val: f32 = 0,
    xp_val: f32 = 0,
    empowered: i32 = 0,
    brush: i32 = 0,
    sheltered: i32 = 0,
    reveal: f32 = 0,

    atk_cd: f32 = 0,
    atk_windup: f32 = 0,
    atk_target: i32 = -1,
    atk_proj_speed: f32 = 0,

    ord_kind: i32 = 0,
    ord_target: i32 = -1,
    ord_point_x: f32 = 0,
    ord_point_y: f32 = 0,

    moving: i32 = 0,
    goal_x: f32 = 0,
    goal_y: f32 = 0,
    dash_t: f32 = 0,
    dash_vel_x: f32 = 0,
    dash_vel_y: f32 = 0,
    dash_slot: i32 = 255,

    wp: i32 = 0,
    tier: i32 = 0,
    twr_target: i32 = -1,
    ramp: f32 = 0,
    relight: f32 = 0,
    vulnerable: i32 = 0,

    slow_v: f32 = 0,
    slow_t: f32 = 0,
    root_t: f32 = 0,
    stun_t: f32 = 0,
    ms_v: f32 = 0,
    ms_t: f32 = 0,
    ms_dur: f32 = 0,
    regen_v: f32 = 0,
    regen_t: f32 = 0,
    whet_v: f32 = 0,
    whet_t: f32 = 0,
    empower_v: f32 = 0,
    empower_t: f32 = 0,
    stats_t: f32 = 0,
    stats_armor: f32 = 0,
    stats_mr: f32 = 0,
    shield_v: [4]f32 = @splat(0),
    shield_t: [4]f32 = @splat(0),
    _pad_u: i32 = 0,
};

pub const HeroExt = extern struct {
    hero_kind: i32 = 0,
    level: i32 = 1,
    points: i32 = 1,
    streak: i32 = 0,

    xp: f32 = 0,
    gold: f32 = 500,
    total_gold: f32 = 500,
    mp: f32 = 0,

    rank: [4]i32 = @splat(0),
    cd: [4]f32 = @splat(0),
    cd_max: [4]f32 = @splat(1),

    blink_cd: f32 = 0,
    lifeline_cd: f32 = 0,
    cast_lock: f32 = 0,
    respawn: f32 = 0,
    recall: f32 = 0,
    aggro_until: f32 = 0,
    damage_done: f32 = 0,
    items: [6]i32 = @splat(0),
    next_item: i32 = 0,

    cast_slot: i32 = 255,
    cast_t: f32 = 0,
    cast_at_x: f32 = 0,
    cast_at_y: f32 = 0,

    q_slot: i32 = -1,
    q_at_x: f32 = 0,
    q_at_y: f32 = 0,
    q_until: f32 = 0,

    kills: i32 = 0,
    deaths: i32 = 0,
    assists: i32 = 0,
    cs: i32 = 0,
    credit_t: f32 = -100,

    cracks: f32 = 0,
    shell: f32 = 0,

    ash_stacks: i32 = 0,
    ash_phase: i32 = 0,
    ash_n: i32 = 0,
    ash_seg: i32 = 0,
    ash_t: f32 = 0,
    ash_pts: [4][2]f32 = @splat(.{ 0, 0 }),
    ash_aim: [2]f32 = .{ 0, 0 },
    ash_normal: [2]f32 = .{ 0, 0 },
    _pad_h: [2]i32 = .{ 0, 0 },
};

pub const Proj = extern struct {
    used: i32 = 0,
    src: i32 = -1,
    target: i32 = -1,
    team: i32 = 0,
    dtype: i32 = 0,
    flags: i32 = 0,
    pos_x: f32 = 0,
    pos_y: f32 = 0,
    speed: f32 = 0,
    dmg: f32 = 0,
};

pub const AgentExt = extern struct {
    seat: i32 = 0,
    team: i32 = 0,
    kills: i32 = 0,
    deaths: i32 = 0,
    assists: i32 = 0,
    xp: f32 = 0,
    ret: f32 = 0,
    steps: i32 = 0,
    dealt: f32 = 0,
    taken: f32 = 0,
    off_steps: i32 = 0,
    off_run: i32 = 0,
    step_gold: f32 = 0,
    step_dealt: f32 = 0,
    step_taken: f32 = 0,
    taken_by: [3]f32 = @splat(0),
    targets: [ent_k]i32 = @splat(-1),
    prev_lost: [2]i32 = @splat(0),
};

pub const BridgeState = extern struct {
    rng_state: u64 = 1,
    episode: u64 = 0,
    base_seed: u64 = 1,

    time: f32 = 0,
    next_wave: f32 = 12,
    file_at: f32 = 0,
    wave: i32 = 0,
    file: i32 = 7,

    team_kills: [2]i32 = .{ 0, 0 },
    towers_lost: [2]i32 = .{ 0, 0 },
    lane_open: [2]i32 = .{ 0, 0 },
    winner: i32 = -1,
    swapped: i32 = 0,
    seat_team: [2]i32 = .{ 0, 1 },
    fog: i32 = 1,
    crit_mode: i32 = 0,

    overflow_minion: u32 = 0,
    overflow_proj: u32 = 0,
    overflow_dmg: u32 = 0,
    _pad_g: [2]u32 = .{ 0, 0 },

    u: [U]UnitSlot = @splat(.{}),
    hero: [2]HeroExt = @splat(.{}),
    proj: [P]Proj = @splat(.{}),
    agent: [2]AgentExt = @splat(.{}),
};

comptime {
    std.debug.assert(@sizeOf(UnitSlot) == 352);
    std.debug.assert(@sizeOf(HeroExt) == 272);
    std.debug.assert(@sizeOf(Proj) == 40);
    std.debug.assert(@sizeOf(AgentExt) == 176);
    std.debug.assert(@sizeOf(BridgeState) == 42992);
}

fn packStats(s: data.Stats) [stats_f]f32 {
    var out: [stats_f]f32 = undefined;
    inline for (comptime std.meta.fieldNames(data.Stats), 0..) |name, i| {
        out[i] = @field(s, name);
    }
    return out;
}

fn findSlot(slot_entities: *const [U]types.Entity, e: types.Entity) i32 {
    if (e.isNone()) return -1;
    for (slot_entities, 0..) |se, idx| {
        if (se.eql(e)) return @intCast(idx);
    }
    return -1;
}

fn fillUnit(g: *game.Game, e: types.Entity, slot: usize, slot_entities: *const [U]types.Entity, dst: *UnitSlot) void {
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?;
    const hp = g.w.get(e, .health).?;
    const st = g.w.get(e, .stats).?;
    dst.* = .{
        .kind = @intFromEnum(u.kind),
        .team = u.team,
        .alive = @intFromBool(u.alive),
        .used = 1,
        .eid = @intCast(e.index),
        .pos_x = pos.p.x,
        .pos_y = pos.p.y,
        .prev_x = pos.prev.x,
        .prev_y = pos.prev.y,
        .face = pos.face,
        .radius = u.radius,
        .hp = hp.hp,
        .hp_max = hp.max,
        .shield_sum = hp.shield,
        .last_hit = hp.last_hit,
        .last_src = findSlot(slot_entities, hp.last_src),
        .stats = packStats(st.*),
        .gold_val = u.gold,
        .xp_val = u.xp,
        .empowered = @intFromBool(u.empowered),
        .brush = u.brush,
        .sheltered = @intFromBool(u.sheltered),
        .reveal = u.reveal,
    };
    if (g.w.get(e, .attack)) |at| {
        dst.atk_cd = at.cd;
        dst.atk_windup = at.windup;
        dst.atk_target = findSlot(slot_entities, at.target);
        dst.atk_proj_speed = at.proj_speed;
    }
    if (g.w.get(e, .order)) |o| {
        dst.ord_kind = @intFromEnum(o.kind);
        dst.ord_target = findSlot(slot_entities, o.target);
        dst.ord_point_x = o.point.x;
        dst.ord_point_y = o.point.y;
    }
    if (g.w.get(e, .mover)) |m| {
        dst.moving = @intFromBool(m.moving);
        dst.goal_x = m.goal.x;
        dst.goal_y = m.goal.y;
        dst.dash_t = m.dash_t;
        dst.dash_vel_x = m.dash_vel.x;
        dst.dash_vel_y = m.dash_vel.y;
        dst.dash_slot = m.dash_slot;
    }
    if (g.w.get(e, .lane)) |lw| dst.wp = @intCast(lw.wp);
    if (g.w.get(e, .tower)) |tw| {
        dst.tier = tw.tier;
        dst.twr_target = findSlot(slot_entities, tw.target);
        dst.ramp = tw.ramp;
        dst.relight = tw.relight;
        dst.vulnerable = @intFromBool(tw.vulnerable);
    }
    if (g.w.get(e, .buffs)) |bf| {
        var sh_n: usize = 0;
        for (bf.list) |b| switch (b.kind) {
            .slow => {
                dst.slow_v = b.value;
                dst.slow_t = b.time;
            },
            .root => dst.root_t = b.time,
            .stun => dst.stun_t = b.time,
            .ms => {
                dst.ms_v = b.value;
                dst.ms_t = b.time;
                dst.ms_dur = b.dur;
            },
            .regen => {
                dst.regen_v = b.value;
                dst.regen_t = b.time;
            },
            .whet => {
                dst.whet_v = b.value;
                dst.whet_t = b.time;
            },
            .empower => {
                dst.empower_v = b.value;
                dst.empower_t = b.time;
            },
            .stats => {
                dst.stats_t = b.time;
                dst.stats_armor = b.stats.armor;
                dst.stats_mr = b.stats.mr;
            },
            .shield => if (sh_n < 4) {
                dst.shield_v[sh_n] = b.value;
                dst.shield_t[sh_n] = b.time;
                sh_n += 1;
            },
            else => {},
        };
    }
    _ = slot;
}

pub fn exportEnv(b: *const env.Batch, env_idx: usize, out: *BridgeState) void {
    const e_state = &b.envs[env_idx];
    const g = e_state.g.?;
    out.* = .{
        .rng_state = b.cfg.seed ^ (e_state.episode *% 0x9E3779B97F4A7C15),
        .episode = e_state.episode,
        .base_seed = b.cfg.seed,
        .time = g.time,
        .next_wave = g.next_wave,
        .file_at = g.file_at,
        .wave = @intCast(g.wave),
        .file = g.file,
        .team_kills = .{ g.team_kills[0], g.team_kills[1] },
        .towers_lost = .{ g.towers_lost[0], g.towers_lost[1] },
        .lane_open = .{ @intFromBool(g.lane_open[0][1]), @intFromBool(g.lane_open[1][1]) },
        .winner = if (g.winner) |w| w else -1,
        .swapped = @intFromBool(e_state.swapped),
        .seat_team = .{ if (e_state.swapped) 1 else 0, if (e_state.swapped) 0 else 1 },
        .fog = @intFromBool(g.fog),
    };

    var slot_entities: [U]types.Entity = @splat(.none);
    slot_entities[0] = g.heroes[0][0];
    slot_entities[1] = g.heroes[1][0];

    // Collect living minions per team (sorted by eid to keep deterministic order).
    var m_n = [2]usize{ 0, 0 };
    var mq = g.w.query(&.{ .lane, .unit });
    while (mq.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team >= 2) continue;
        const off: usize = if (u.team == 0) 2 else 50;
        if (m_n[u.team] < 48) {
            slot_entities[off + m_n[u.team]] = r.e;
            m_n[u.team] += 1;
        }
    }

    // Mid-lane 7 structures per team: [outer=3, inner=4, high=5, barracks=12, guard0=9, guard1=10, core=14].
    const mid_struct_idx = [7]usize{ 3, 4, 5, 12, 9, 10, 14 };
    for (0..2) |team| {
        const base_off: usize = if (team == 0) 98 else 105;
        for (mid_struct_idx, 0..) |si, j| {
            slot_entities[base_off + j] = e_state.structs[team][si];
        }
    }

    for (slot_entities, 0..) |se, idx| {
        if (se.isNone() or g.w.get(se, .unit) == null) continue;
        fillUnit(g, se, idx, &slot_entities, &out.u[idx]);
    }

    for (0..2) |team| {
        const he = slot_entities[team];
        const h = g.w.get(he, .hero).?;
        const hp = g.w.get(he, .health).?;
        var credit_t: f32 = -100;
        for (hp.credits) |c| if (!c.hero.isNone() and c.time > credit_t) {
            credit_t = c.time;
        };
        var hx: HeroExt = .{
            .hero_kind = @intFromEnum(h.kind),
            .level = h.level,
            .points = h.points,
            .streak = h.streak,
            .xp = h.xp,
            .gold = h.gold,
            .total_gold = h.total_gold,
            .mp = h.mp,
            .blink_cd = h.blink_cd,
            .lifeline_cd = h.lifeline_cd,
            .cast_lock = h.cast_lock,
            .respawn = h.respawn,
            .recall = h.recall,
            .aggro_until = h.aggro_until,
            .damage_done = h.damage_done,
            .cast_slot = h.cast.slot,
            .cast_t = h.cast.t,
            .cast_at_x = h.cast.at.x,
            .cast_at_y = h.cast.at.y,
            .kills = h.kills,
            .deaths = h.deaths,
            .assists = h.assists,
            .cs = h.cs,
            .credit_t = credit_t,
            .cracks = h.kit.cracks,
            .shell = h.kit.shell,
            .ash_stacks = h.kit.ash.stacks,
            .ash_phase = @intFromEnum(h.kit.ash.phase),
            .ash_n = h.kit.ash.n,
            .ash_seg = h.kit.ash.seg,
            .ash_t = h.kit.ash.t,
            .ash_aim = .{ h.kit.ash.aim.x, h.kit.ash.aim.y },
            .ash_normal = .{ h.kit.ash.normal.x, h.kit.ash.normal.y },
        };
        for (0..4) |k| {
            hx.rank[k] = h.rank[k];
            hx.cd[k] = h.cd[k];
            hx.cd_max[k] = h.cd_max[k];
            hx.ash_pts[k] = .{ h.kit.ash.pts[k].x, h.kit.ash.pts[k].y };
        }
        for (0..6) |k| hx.items[k] = @intFromEnum(h.items[k]);
        if (h.queued) |qk| {
            hx.q_slot = qk.slot;
            hx.q_at_x = qk.at.x;
            hx.q_at_y = qk.at.y;
            hx.q_until = qk.until;
        }
        // Match agent's upkeep next_item if this team matches an agent slot.
        for (0..b.na) |ai_idx| {
            const ag = &e_state.agents[ai_idx];
            if (ag.e.eql(he)) {
                hx.next_item = @intCast(ag.up.next_item);
            }
        }
        out.hero[team] = hx;
    }

    var pi: usize = 0;
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |r| {
        if (pi >= P) break;
        const p = r.get(.proj);
        const pos = r.get(.pos);
        if (p.target.isNone()) continue;
        const fl: i32 = (@as(i32, @intFromBool(p.flags.basic))) |
            (@as(i32, @intFromBool(p.flags.ability)) << 1) |
            (@as(i32, @intFromBool(p.flags.crit)) << 2) |
            (@as(i32, @intFromBool(p.flags.proc)) << 3);
        out.proj[pi] = .{
            .used = 1,
            .src = findSlot(&slot_entities, p.src),
            .target = findSlot(&slot_entities, p.target),
            .team = p.team,
            .dtype = @intFromEnum(p.dtype),
            .flags = fl,
            .pos_x = pos.p.x,
            .pos_y = pos.p.y,
            .speed = p.speed,
            .dmg = p.dmg,
        };
        pi += 1;
    }

    for (0..@min(b.na, 2)) |a| {
        const ag = &e_state.agents[a];
        var ae: AgentExt = .{
            .seat = ag.seat,
            .team = ag.team,
            .kills = ag.kills,
            .deaths = ag.deaths,
            .assists = ag.assists,
            .xp = ag.xp,
            .ret = ag.ret,
            .steps = @intCast(ag.steps),
            .dealt = ag.dealt,
            .taken = ag.taken,
            .off_steps = @intCast(ag.off_steps),
            .off_run = @intCast(ag.off_run),
            .step_gold = ag.step_gold,
            .step_dealt = ag.step_dealt,
            .step_taken = ag.step_taken,
            .taken_by = ag.taken_by,
            .prev_lost = .{ e_state.lost[0], e_state.lost[1] },
        };
        for (0..ent_k) |k| ae.targets[k] = findSlot(&slot_entities, ag.targets[k]);
        out.agent[a] = ae;
    }
}
