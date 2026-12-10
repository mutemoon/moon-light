//! RL environment: a batch of matches stepped in parallel by a worker pool, read and driven through flat buffers the
//! caller owns (python/moonrl wraps them as numpy arrays, zero copy). Layout and rules: docs/rl.md.
const std = @import("std");
const builtin = @import("builtin");
const math = @import("math");
const game = @import("../sim/game.zig");
const ai = @import("../sim/ai.zig");
const data = game.data;
const map = game.map;
const comp = game.comp;
const types = game.types;
const abilities = game.abilities;
const kits = @import("../sim/kits.zig");
const replay = @import("../net/replay.zig");
const codec = @import("../net/codec.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;

pub const Control = enum { agent, bot, none };
pub const SeatCfg = struct { control: Control = .none, hero: data.HeroKind = .riven };
pub const seats = 2 * types.team_size;

pub const Config = struct {
    num_envs: u32 = 8,
    threads: u32 = 0, // 0 = one per core
    frameskip: u32 = 4, // sim ticks (1/30 s) per step
    max_minutes: f32 = 8, // then truncated
    seats: [seats]SeatCfg = default_seats,
    swap_sides: bool = true, // teams trade places on odd episodes, at random per seed
    fog: bool = true, // false: everything is visible to agents
    seed: u64 = 1,
    view: f32 = 2000, // entity list radius, units
    /// Lane leash, units from the mid lane's centre line (0 = off). Staying out `leash_grace` seconds forfeits.
    leash: f32 = 1500,
    /// Lanes that send waves (bit per lane, mid = 0b010).
    waves: u8 = 0b010,
    leash_grace: f32 = 5,
    /// Record the first `record` matches of every row as replays (`zig build run -- --replay F`); needs `fog`.
    record: u32 = 0,
    /// Where replays go, one file per match: `r<row>-e<episode>-<win|loss|draw>.moonrep`.
    record_dir: []const u8 = "replays",
    /// SOLO match targets (0 = disabled). First team to reach kills / enemy towers lost / CS wins immediately.
    solo_kills: u16 = 0,
    solo_towers: u8 = 0,
    solo_cs: u16 = 0,
    /// When true, leash forfeit penalizes ONLY the offending agent (-1.0, win=0) and opponent gets 0 reward (win=0.5).
    leash_self_only: bool = true,
    /// Curriculum initial state overrides (1 / 0 / 0 / 1.0 = standard match).
    start_level: u8 = 1,
    start_gold: f32 = 0,
    spawn_mid: f32 = 0,
    spawn_mid_max: f32 = 0,
    start_hp_min: f32 = 1.0,
    start_hp_max: f32 = 1.0,
    foe_hp_min: f32 = 0.0,
    foe_hp_max: f32 = 0.0,
    no_tower_attack: bool = false,
    arena_radius: f32 = 0.0,
    arena_min: f32 = 0.0,
    arena_rate: f32 = 0.0,
    arena_delay: f32 = 0.0,
};

const default_seats = blk: {
    var s: [seats]SeatCfg = @splat(.{});
    s[0] = .{ .control = .agent, .hero = .riven };
    s[5] = .{ .control = .agent, .hero = .darius };
    break :blk s;
};

// ---------------------------------------------------------------- layout

pub const ent_k = 24; // nearest units listed; also the attack/aim targets
pub const ent_f = 48;
pub const self_f = 96;
pub const glob_f = 16;
pub const hero_f = 24;
pub const struct_n = 15; // per team: 11 towers in map order, 3 barracks, core
pub const struct_f = 4;
pub const rays = 16;
pub const off_self = 0;
pub const off_glob = off_self + self_f;
pub const off_hero = off_glob + glob_f;
pub const off_struct = off_hero + seats * hero_f;
pub const off_ent = off_struct + 2 * struct_n * struct_f;
pub const obs_n = off_ent + ent_k * ent_f;

pub const ActType = enum(u8) { noop, move, attack_move, attack, q, w, e, r, blink, recall, stop, potion };
pub const act_types = std.enums.values(ActType).len;
pub const dirs = 16;
pub const dists = [_]f32{ 150, 400, 800 };
pub const action_dims = [4]u32{ act_types, dirs, dists.len, 1 + ent_k };
pub const mask_n = act_types + 1 + ent_k;

pub const stat_names = [_][]const u8{ "return", "steps", "win", "kills", "deaths", "assists", "cs", "gold", "dealt", "taken", "minutes", "level", "off_lane", "forfeit", "taken_hero", "taken_tower", "taken_other" };
pub const stat_n = stat_names.len;

const wf: f32 = map.width;

// ---------------------------------------------------------------- state

pub const Agent = struct {
    seat: u8,
    e: Entity = .none,
    team: u8 = 0,
    up: comp.Bot = .{ .lane = 1 },
    targets: [ent_k]Entity = @splat(.none),
    ret: f32 = 0,
    steps: u32 = 0,
    dealt: f32 = 0,
    taken: f32 = 0,
    off_steps: u32 = 0, // steps ended outside the leash
    off_run: u32 = 0, // consecutive ones
    taken_by: [3]f32 = @splat(0), // whole match: from heroes, structures, everything else
};

pub const Env = struct {
    g: ?*Game = null,
    episode: u64 = 0,
    swapped: bool = false,
    agents: [seats]Agent = undefined,
    structs: [2][struct_n]Entity = @splat(@splat(.none)),
    tape: ?*Tape = null,
};

/// One match being recorded. Agents' orders reach the game outside `tick`, so they are written down as they are given
/// (the game's `tap`); bots inside `tick` replay by themselves.
const Tape = struct {
    rec: replay.Recorder,
    /// While upkeep runs: its purchases wait until the skill points it spent before them are written.
    holding: bool = false,
    held: [24]struct { seat: replay.Seat, cmd: game.Command } = undefined,
    held_n: usize = 0,

    fn see(ctx: *anyopaque, e: Entity, c: game.Command) void {
        const t: *Tape = @ptrCast(@alignCast(ctx));
        const g = t.rec.g;
        const seat: replay.Seat = for (0..seats) |k| {
            if (g.heroes[k / types.team_size][k % types.team_size].eql(e)) break @intCast(k);
        } else return;
        if (t.holding and t.held_n < t.held.len) {
            t.held[t.held_n] = .{ .seat = seat, .cmd = c };
            t.held_n += 1;
        } else t.rec.note(seat, c) catch @panic("oom");
    }
};

pub const Buffers = struct {
    obs: [*]f32,
    mask: [*]u8,
    actions: [*]i32,
    rewards: [*]f32,
    terminals: [*]u8,
    truncations: [*]u8,
    stats: [*]f32,
};

const Job = enum(u8) { step, reset };

const Sync = if (builtin.os.tag == .windows) struct {
    const win = std.os.windows;
    const Mutex = win.SRWLOCK;
    const Cond = win.CONDITION_VARIABLE;
    extern "kernel32" fn AcquireSRWLockExclusive(SRWLock: *Mutex) callconv(.winapi) void;
    extern "kernel32" fn ReleaseSRWLockExclusive(SRWLock: *Mutex) callconv(.winapi) void;
    extern "kernel32" fn SleepConditionVariableSRW(ConditionVariable: *Cond, SRWLock: *Mutex, dwMilliseconds: win.DWORD, Flags: win.ULONG) callconv(.winapi) win.BOOL;
    extern "kernel32" fn WakeAllConditionVariable(ConditionVariable: *Cond) callconv(.winapi) void;

    mutex: Mutex = .{},
    go: Cond = .{},
    done_cv: Cond = .{},

    fn lock(s: *Sync) void {
        AcquireSRWLockExclusive(&s.mutex);
    }
    fn unlock(s: *Sync) void {
        ReleaseSRWLockExclusive(&s.mutex);
    }
    fn waitGo(s: *Sync) void {
        _ = SleepConditionVariableSRW(&s.go, &s.mutex, 0xFFFFFFFF, 0);
    }
    fn waitDone(s: *Sync) void {
        _ = SleepConditionVariableSRW(&s.done_cv, &s.mutex, 0xFFFFFFFF, 0);
    }
    fn wakeGo(s: *Sync) void {
        WakeAllConditionVariable(&s.go);
    }
    fn wakeDone(s: *Sync) void {
        WakeAllConditionVariable(&s.done_cv);
    }
} else struct {
    mutex: std.c.pthread_mutex_t = .{},
    go: std.c.pthread_cond_t = .{},
    done_cv: std.c.pthread_cond_t = .{},

    fn lock(s: *Sync) void {
        _ = std.c.pthread_mutex_lock(&s.mutex);
    }
    fn unlock(s: *Sync) void {
        _ = std.c.pthread_mutex_unlock(&s.mutex);
    }
    fn waitGo(s: *Sync) void {
        _ = std.c.pthread_cond_wait(&s.go, &s.mutex);
    }
    fn waitDone(s: *Sync) void {
        _ = std.c.pthread_cond_wait(&s.done_cv, &s.mutex);
    }
    fn wakeGo(s: *Sync) void {
        _ = std.c.pthread_cond_broadcast(&s.go);
    }
    fn wakeDone(s: *Sync) void {
        _ = std.c.pthread_cond_broadcast(&s.done_cv);
    }
};

pub const Batch = struct {
    gpa: std.mem.Allocator,
    cfg: Config,
    buf: Buffers,
    envs: []Env,
    agent_seats: [seats]u8 = undefined,
    na: u32 = 0, // agents per env
    max_ticks: u32,
    // worker pool
    threads: []std.Thread,
    sync: Sync = .{},
    gen: u32 = 0,
    done: u32 = 0,
    quit: bool = false,
    job: Job = .step,
    next: std.atomic.Value(u32) = .init(0),
    left: std.atomic.Value(u32) = .init(0),
    running: bool = false,
    /// Only when recording: file output for the workers.
    io: ?*std.Io.Threaded = null,

    pub fn agentsPerEnv(cfg: Config) u32 {
        var n: u32 = 0;
        for (cfg.seats) |s| n += @intFromBool(s.control == .agent);
        return n;
    }

    pub fn create(gpa: std.mem.Allocator, cfg: Config, buf: Buffers) !*Batch {
        map.ensure();
        const b = try gpa.create(Batch);
        errdefer gpa.destroy(b);
        const envs = try gpa.alloc(Env, cfg.num_envs);
        errdefer gpa.free(envs);
        for (envs) |*e| e.* = .{};
        const want = if (cfg.threads == 0) std.Thread.getCpuCount() catch 4 else cfg.threads;
        const nt = @max(1, @min(want, cfg.num_envs));
        b.* = .{ .gpa = gpa, .cfg = cfg, .buf = buf, .envs = envs, .threads = try gpa.alloc(std.Thread, nt), .max_ticks = @intFromFloat(cfg.max_minutes * 60 / types.dt) };
        b.cfg.record_dir = "";
        if (cfg.record > 0) {
            if (!cfg.fog) return error.RecordNeedsFog; // replays always rebuild the match with fog on
            b.cfg.record_dir = try gpa.dupe(u8, cfg.record_dir);
            const t = try gpa.create(std.Io.Threaded);
            t.* = .init(gpa, .{});
            b.io = t;
            try std.Io.Dir.cwd().createDirPath(t.io(), b.cfg.record_dir);
        }
        for (cfg.seats, 0..) |s, i| if (s.control == .agent) {
            b.agent_seats[b.na] = @intCast(i);
            b.na += 1;
        };
        for (b.threads) |*t| t.* = try std.Thread.spawn(.{}, worker, .{b});
        return b;
    }

    pub fn destroy(b: *Batch) void {
        if (b.running) b.wait();
        b.sync.lock();
        @atomicStore(bool, &b.quit, true, .release);
        b.sync.wakeGo();
        b.sync.unlock();
        for (b.threads) |t| t.join();
        for (b.envs) |*e| {
            if (e.tape) |t| {
                t.rec.deinit();
                b.gpa.destroy(t);
            }
            if (e.g) |g| g.destroy();
        }
        if (b.io) |t| {
            t.deinit();
            b.gpa.destroy(t);
        }
        b.gpa.free(b.cfg.record_dir);
        b.gpa.free(b.threads);
        b.gpa.free(b.envs);
        b.gpa.destroy(b);
    }

    /// Fresh matches everywhere; observations written. `seed` replaces the configured one.
    pub fn reset(b: *Batch, seed: u64) void {
        b.cfg.seed = seed;
        for (b.envs) |*e| e.episode = 0;
        b.launch(.reset);
        b.wait();
    }

    /// Applies `actions`, advances every match `frameskip` ticks, writes rewards, flags and observations.
    /// A finished match restarts at once: its row then holds the new match's first observation.
    pub fn step(b: *Batch) void {
        b.launch(.step);
        b.wait();
    }

    pub fn launch(b: *Batch, job: Job) void {
        b.job = job;
        b.next.store(0, .monotonic);
        b.left.store(@intCast(b.threads.len), .monotonic);
        b.running = true;
        b.sync.lock();
        @atomicStore(u32, &b.gen, b.gen +% 1, .release);
        b.sync.wakeGo();
        b.sync.unlock();
    }

    pub fn wait(b: *Batch) void {
        const want = b.gen;
        var spins: u32 = 0;
        while (@atomicLoad(u32, &b.done, .acquire) != want and spins < spin_n) : (spins += 1) std.atomic.spinLoopHint();
        if (@atomicLoad(u32, &b.done, .acquire) != want) {
            b.sync.lock();
            while (@atomicLoad(u32, &b.done, .acquire) != want) b.sync.waitDone();
            b.sync.unlock();
        }
        b.running = false;
    }

    const spin_n = 20_000;

    fn worker(b: *Batch) void {
        var seen: u32 = 0;
        while (true) {
            var spins: u32 = 0;
            while (@atomicLoad(u32, &b.gen, .acquire) == seen and spins < spin_n) : (spins += 1) std.atomic.spinLoopHint();
            if (@atomicLoad(u32, &b.gen, .acquire) == seen) {
                b.sync.lock();
                while (@atomicLoad(u32, &b.gen, .acquire) == seen and !@atomicLoad(bool, &b.quit, .acquire)) b.sync.waitGo();
                b.sync.unlock();
            }
            if (@atomicLoad(bool, &b.quit, .acquire)) return;
            seen = @atomicLoad(u32, &b.gen, .acquire);
            while (true) {
                const i = b.next.fetchAdd(1, .monotonic);
                if (i >= b.envs.len) break;
                switch (b.job) {
                    .step => b.stepEnv(i),
                    .reset => {
                        b.newMatch(i);
                        b.observeEnv(i);
                    },
                }
            }
            if (b.left.fetchSub(1, .acq_rel) == 1) {
                b.sync.lock();
                @atomicStore(u32, &b.done, seen, .release);
                b.sync.wakeDone();
                b.sync.unlock();
            }
        }
    }

    // ------------------------------------------------------------ one env

    fn seedOf(b: *const Batch, i: usize, episode: u64) u64 {
        var x = b.cfg.seed *% 0x9E3779B97F4A7C15 +% @as(u64, i) *% 0xBF58476D1CE4E5B9 +% episode *% 0x94D049BB133111EB;
        x ^= x >> 31;
        x *%= 0xD6E8FEB86659FD93;
        return (x ^ (x >> 32)) | 1;
    }

    fn newMatch(b: *Batch, i: usize) void {
        const env = &b.envs[i];
        if (env.tape) |t| {
            t.rec.deinit();
            b.gpa.destroy(t);
            env.tape = null;
        }
        if (env.g) |g| g.destroy();
        const record = env.episode < b.cfg.record;
        const seed = b.seedOf(i, env.episode);
        env.episode += 1;
        env.swapped = b.cfg.swap_sides and (seed >> 40) & 1 == 1;
        var roster: types.Roster = undefined;
        for (b.cfg.seats, 0..) |s, k| {
            const t = teamOf(env.swapped, k);
            roster[t][k % types.team_size] = .{ .hero = s.hero, .control = switch (s.control) {
                .agent => .human,
                .bot => .bot,
                .none => .none,
            } };
        }
        const g = Game.create(b.gpa, .{ .seed = seed, .roster = roster, .fog = b.cfg.fog, .lanes = b.cfg.waves }) catch @panic("oom");
        env.g = g;
        for (0..b.na) |a| {
            const k = b.agent_seats[a];
            const t = teamOf(env.swapped, k);
            env.agents[a] = .{ .seat = k, .team = t, .e = g.heroes[t][k % types.team_size] };
        }
        var setup: replay.Setup = .{};
        const has_foe_hp = b.cfg.foe_hp_min > 0 or b.cfg.foe_hp_max > 0;
        if (b.cfg.start_level > 1 or b.cfg.start_gold > 0 or b.cfg.spawn_mid > 0 or b.cfg.spawn_mid_max > 0 or b.cfg.start_hp_min < 1.0 or b.cfg.start_hp_max < 1.0 or has_foe_hp or b.cfg.no_tower_attack or b.cfg.arena_radius > 0) {
            setup.start_level = b.cfg.start_level;
            setup.start_gold = @intFromFloat(std.math.clamp(@round(b.cfg.start_gold), 0, 65535));
            setup.no_tower_attack = b.cfg.no_tower_attack;
            setup.arena_radius = @intFromFloat(std.math.clamp(@round(b.cfg.arena_radius), 0, 65535));
            setup.arena_min = @intFromFloat(std.math.clamp(@round(b.cfg.arena_min), 0, 65535));
            setup.arena_rate = @intFromFloat(std.math.clamp(@round(b.cfg.arena_rate), 0, 65535));
            setup.arena_delay_ds = @intFromFloat(std.math.clamp(@round(b.cfg.arena_delay * 10.0), 0, 65535));
            const sp_lo = b.cfg.spawn_mid;
            const sp_hi = @max(sp_lo, b.cfg.spawn_mid_max);
            const sp_u = @as(f32, @floatFromInt((b.seedOf(i, env.episode) >> 24) & 0xFFFF)) / 65535.0;
            const sp_mid = if (sp_hi > sp_lo) sp_lo + (sp_hi - sp_lo) * sp_u else sp_lo;
            setup.spawn_mid = @intFromFloat(std.math.clamp(@round(sp_mid), 0, 65535));
            for (env.agents[0..b.na], 0..) |*ag, a| {
                const seat_idx: usize = @intCast(ag.team * types.team_size + ag.seat % types.team_size);
                setup.seat_mask |= @as(u16, 1) << @intCast(seat_idx);
                const use_foe = has_foe_hp and ag.seat >= types.team_size;
                const hp_lo = if (use_foe) b.cfg.foe_hp_min else b.cfg.start_hp_min;
                const hp_hi = @max(hp_lo, if (use_foe) b.cfg.foe_hp_max else b.cfg.start_hp_max);
                if (hp_lo < 1.0 or hp_hi < 1.0) {
                    const u_rng = @as(f32, @floatFromInt((b.seedOf(i, env.episode +% a) >> 16) & 0xFFFF)) / 65535.0;
                    const f_hp = std.math.clamp(hp_lo + (hp_hi - hp_lo) * u_rng, 0.05, 1.0);
                    setup.hp_bp[seat_idx] = @intFromFloat(@round(f_hp * 10000.0));
                } else {
                    setup.hp_bp[seat_idx] = 10000;
                }
            }
            const bots = replay.applySetup(g, setup);
            for (env.agents[0..b.na]) |*ag| {
                const seat_idx: usize = @intCast(ag.team * types.team_size + ag.seat % types.team_size);
                ag.up = bots[seat_idx];
            }
        }
        if (record) {
            const t = b.gpa.create(Tape) catch @panic("oom");
            t.* = .{ .rec = replay.Recorder.initWithSetup(b.gpa, g, seed, roster, setup) catch @panic("oom") };
            env.tape = t;
        }
        env.structs = @splat(@splat(.none));
        var q = g.w.query(&.{ .tower, .unit, .pos });
        scan: while (q.next()) |r| {
            const u = r.get(.unit);
            const p = r.get(.pos).p;
            const idx: usize = switch (u.kind) {
                .core => struct_n - 1,
                .barracks => for (map.barracks, 0..) |s, l| {
                    if (map.forTeam(s, u.team).dist(p) < 1) break 11 + l;
                } else continue :scan,
                else => for (map.towers, 0..) |s, l| {
                    if (map.forTeam(s.p, u.team).dist(p) < 1) break l;
                } else continue :scan,
            };
            env.structs[u.team][idx] = r.e;
        }
    }

    fn save(b: *Batch, t: *Tape, row: usize, episode: u64, outcome: []const u8) void {
        const bytes = t.rec.finish() catch @panic("oom");
        if (t.rec.inexact > 0) std.debug.print("replay r{d}: {d} orders off wire precision, it will drift\n", .{ row, t.rec.inexact });
        var name: [256]u8 = undefined;
        const path = std.fmt.bufPrint(&name, "{s}/r{d:0>3}-e{d}-{s}.moonrep", .{ b.cfg.record_dir, row, episode, outcome }) catch return;
        std.Io.Dir.cwd().writeFile(b.io.?.io(), .{ .sub_path = path, .data = bytes }) catch |e| std.debug.print("replay {s}: {t}\n", .{ path, e });
    }

    /// Alive, outside its own base, and farther than `leash` from the mid lane's centre line.
    fn offLane(g: *Game, ag: *const Agent, leash: f32) bool {
        if (!g.w.get(ag.e, .unit).?.alive) return false;
        const p = g.w.get(ag.e, .pos).?.p;
        if (p.dist(map.forTeam(map.fountain, ag.team)) < base_radius) return false;
        const lane = map.lanes[1];
        var best: f32 = std.math.inf(f32);
        for (lane[0 .. lane.len - 1], lane[1..]) |a, c| best = @min(best, segDist(p, a, c));
        return best > leash;
    }
    const base_radius: f32 = 2500;

    fn segDist(p: Vec2, a: Vec2, c: Vec2) f32 {
        const ab = c.sub(a);
        const t = std.math.clamp(p.sub(a).dot(ab) / @max(ab.dot(ab), 1e-6), 0, 1);
        return p.dist(a.add(ab.mul(t)));
    }

    fn teamOf(swapped: bool, seat: usize) u8 {
        const t: u8 = @intCast(seat / types.team_size);
        return if (swapped) 1 - t else t;
    }

    fn stepEnv(b: *Batch, i: usize) void {
        const env = &b.envs[i];
        const g = env.g.?;
        const agents = env.agents[0..b.na];
        for (agents, 0..) |*ag, a| {
            const row = (i * b.na + a) * 4;
            const h = g.w.get(ag.e, .hero).?;
            if (env.tape) |t| g.tap = .{ .ctx = t, .see = Tape.see };
            act(g, ag, b.buf.actions[row..][0..4].*);
            const rank = h.rank;
            if (env.tape) |t| t.holding = true;
            ai.upkeep(g, ag.e, &ag.up, h);
            if (env.tape) |t| {
                // Upkeep spends skill points directly, before it shops: write them first, as orders.
                const seat: replay.Seat = @intCast(ag.team * types.team_size + ag.seat % types.team_size);
                for (0..4) |s| for (rank[s]..h.rank[s]) |_| t.rec.note(seat, .{ .level = @intCast(s) }) catch @panic("oom");
                for (t.held[0..t.held_n]) |x| t.rec.note(x.seat, x.cmd) catch @panic("oom");
                t.holding = false;
                t.held_n = 0;
                g.tap = null;
            }
        }
        var f: u32 = 0;
        while (f < b.cfg.frameskip and g.winner == null) : (f += 1) {
            if (env.tape) |t| t.rec.step() catch @panic("oom") else g.tick();
            for (g.events.items) |ev| switch (ev) {
                .damage => |d| for (agents) |*ag| {
                    if (d.dst.eql(ag.e)) {
                        ag.taken += d.amount;
                        const k: usize = if (g.w.get(d.src, .unit)) |su| switch (su.kind) {
                            .hero => 0,
                            .tower, .core, .barracks => 1,
                            else => 2,
                        } else 2;
                        ag.taken_by[k] += d.amount;
                    }
                    if (d.src.eql(ag.e)) if (g.w.get(d.dst, .unit)) |u| if (u.kind == .hero and u.team != ag.team) {
                        ag.dealt += d.amount;
                    };
                },
                else => {},
            };
            g.events.clearRetainingCapacity();
        }
        var forfeit: ?u8 = null; // the team whose agent strayed off its lane too long
        if (b.cfg.leash > 0 and g.winner == null) for (agents) |*ag| {
            const off = offLane(g, ag, b.cfg.leash);
            ag.off_run = if (off) ag.off_run + 1 else 0;
            ag.off_steps += @intFromBool(off);
            if (@as(f32, @floatFromInt(ag.off_run * b.cfg.frameskip)) * types.dt > b.cfg.leash_grace) forfeit = ag.team;
        };
        var solo_winner: ?u8 = null;
        var solo_tie = false;
        if (g.winner == null and forfeit == null) {
            var team_won = [2]bool{ false, false };
            for (agents) |*ag| {
                const h = g.w.get(ag.e, .hero).?;
                if ((b.cfg.solo_kills > 0 and h.kills >= b.cfg.solo_kills) or
                    (b.cfg.solo_towers > 0 and g.towers_lost[1 - ag.team] >= b.cfg.solo_towers) or
                    (b.cfg.solo_cs > 0 and h.cs >= b.cfg.solo_cs))
                {
                    team_won[ag.team] = true;
                }
            }
            if (team_won[0] and team_won[1]) {
                solo_tie = true;
            } else if (team_won[0]) {
                solo_winner = 0;
            } else if (team_won[1]) {
                solo_winner = 1;
            }
        }
        const winner: ?u8 = g.winner orelse solo_winner orelse if (forfeit != null and !b.cfg.leash_self_only) 1 - forfeit.? else null;
        const over = winner != null or solo_tie or forfeit != null;
        const trunc = !over and g.time >= @as(f32, @floatFromInt(b.max_ticks)) * types.dt;
        for (agents, 0..) |*ag, a| {
            const h = g.w.get(ag.e, .hero).?;
            var r: f32 = 0;
            if (forfeit != null and b.cfg.leash_self_only) {
                if (forfeit.? == ag.team) r = -1.0;
            } else if (winner) |win| {
                r = if (win == ag.team) 1.0 else -1.0;
            }
            ag.ret += r;
            ag.steps += 1;
            const row = i * b.na + a;
            b.buf.rewards[row] = r;
            b.buf.terminals[row] = @intFromBool(over);
            b.buf.truncations[row] = @intFromBool(trunc);
            if (over or trunc) {
                const s = b.buf.stats[row * stat_n ..][0..stat_n];
                const win: f32 = if (forfeit != null and b.cfg.leash_self_only)
                    (if (forfeit.? == ag.team) 0.0 else 0.5)
                else if (winner) |wt|
                    @floatFromInt(@intFromBool(wt == ag.team))
                else
                    0.5;
                const off = @as(f32, @floatFromInt(ag.off_steps)) / @as(f32, @floatFromInt(@max(ag.steps, 1)));
                const lost_lane: f32 = @floatFromInt(@intFromBool(forfeit == ag.team));
                s.* = .{ ag.ret, @floatFromInt(ag.steps), win, @floatFromInt(h.kills), @floatFromInt(h.deaths), @floatFromInt(h.assists), @floatFromInt(h.cs), h.total_gold, ag.dealt, ag.taken, g.time / 60, @floatFromInt(h.level), off, lost_lane, ag.taken_by[0], ag.taken_by[1], ag.taken_by[2] };
            }
        }
        if (over or trunc) {
            if (env.tape) |t| b.save(t, i, env.episode - 1, if (winner) |wt| (if (wt == agents[0].team) "win" else "loss") else "draw");
            b.newMatch(i);
        }
        b.observeEnv(i);
    }

    fn observeEnv(b: *Batch, i: usize) void {
        const env = &b.envs[i];
        for (env.agents[0..b.na], 0..) |*ag, a| {
            const row = i * b.na + a;
            observe(b, env, ag, b.buf.obs[row * obs_n ..][0..obs_n], b.buf.mask[row * mask_n ..][0..mask_n]);
        }
    }
};

// ---------------------------------------------------------------- actions

/// Agent frame (own base bottom-left, like team 0) <-> world.
fn frame(team: u8, p: Vec2) Vec2 {
    return if (team == 0) p else map.turned(p);
}

fn frameDir(team: u8, d: Vec2) Vec2 {
    return if (team == 0) d else d.mul(-1);
}

fn act(g: *Game, ag: *Agent, a: [4]i32) void {
    const u = g.w.get(ag.e, .unit).?;
    if (!u.alive) return;
    const kind: ActType = if (a[0] >= 0 and a[0] < act_types) @enumFromInt(@as(u8, @intCast(a[0]))) else .noop;
    if (kind == .noop) return;
    const p = g.w.get(ag.e, .pos).?.p;
    const dir = frameDir(ag.team, Vec2.fromAngle(@as(f32, @floatFromInt(@mod(a[1], dirs))) * std.math.tau / dirs));
    const at = onWire(clampMap(p.add(dir.mul(dists[@intCast(@mod(a[2], @as(i32, dists.len)))]))));
    const t: Entity = if (a[3] >= 1 and a[3] <= ent_k) ag.targets[@intCast(a[3] - 1)] else .none;
    const tgt: Entity = if (!t.isNone() and g.aimable(t, ag.team)) t else .none;
    const aim = if (tgt.isNone()) at else onWire(g.w.get(tgt, .pos).?.p);
    switch (kind) {
        .noop => {},
        .move => g.command(ag.e, .{ .move = at }),
        .attack_move => g.command(ag.e, .{ .attack_move = at }),
        .attack => if (!tgt.isNone()) g.command(ag.e, .{ .attack = tgt }),
        .q, .w, .e, .r => g.command(ag.e, .{ .cast = .{ .slot = @intFromEnum(kind) - @intFromEnum(ActType.q), .at = aim } }),
        .blink => g.command(ag.e, .{ .blink = at }),
        .recall => g.command(ag.e, .recall),
        .stop => g.command(ag.e, .stop),
        .potion => {
            const h = g.w.get(ag.e, .hero).?;
            for (h.items, 0..) |it, k| if (it == .potion) {
                g.command(ag.e, .{ .use_item = @intCast(k) });
                break;
            };
        },
    }
}

/// Points at the precision a replay stores (1/8 unit), so a recorded match and an unrecorded one play the same.
fn onWire(p: Vec2) Vec2 {
    return .{ .x = codec.unpackPos(codec.packPos(p.x)), .y = codec.unpackPos(codec.packPos(p.y)) };
}

fn clampMap(p: Vec2) Vec2 {
    return .{ .x = std.math.clamp(p.x, 1, wf - 1), .y = std.math.clamp(p.y, 1, wf - 1) };
}

// ---------------------------------------------------------------- observation

const Out = struct {
    buf: []f32,
    i: usize = 0,
    fn put(o: *Out, x: f32) void {
        o.buf[o.i] = x;
        o.i += 1;
    }
    fn bit(o: *Out, x: bool) void {
        o.put(@floatFromInt(@intFromBool(x)));
    }
    fn pad(o: *Out, to: usize) void {
        std.debug.assert(o.i <= to);
        @memset(o.buf[o.i..to], 0);
        o.i = to;
    }
};

fn frac(a: f32, b: f32) f32 {
    return if (b > 0) std.math.clamp(a / b, 0, 1) else 0;
}

fn slotReady(g: *Game, e: Entity, h: *const comp.Hero, s: u8) bool {
    if (h.kind == .ash) {
        const k = h.kit.ash;
        if (s == 3 and k.phase == .draw) return true;
        if (s == 2 and k.phase == .vault and k.t > 0) return true;
        if (k.phase != .none) return false;
    }
    if (h.kind == .irelia and s == 1 and h.kit.irelia.w_t > 0) return true;
    if (h.kind == .camille and s == 2 and h.kit.camille.e_wall_t > 0) return true;
    if (h.kind == .mordekaiser and s == 1 and h.kit.mordekaiser.w_shield_t > 0) return true;
    return abilities.ready(h, s) and kits.canCast(g, e, h, s, null);
}

fn observe(b: *const Batch, env: *Env, ag: *Agent, obs: *[obs_n]f32, mask: *[mask_n]u8) void {
    const g = env.g.?;
    const me = ag.e;
    const team = ag.team;
    const u = g.w.get(me, .unit).?;
    const h = g.w.get(me, .hero).?;
    const hp = g.w.get(me, .health).?;
    const st = g.w.get(me, .stats).?;
    const pos = g.w.get(me, .pos).?;
    const bf = g.w.get(me, .buffs).?;
    const p = pos.p;
    var o: Out = .{ .buf = obs };

    // self
    o.bit(u.alive);
    o.put(frac(hp.hp, hp.max));
    o.put(hp.max / 3000);
    o.put(frac(h.mp, st.mp));
    o.put(hp.shield / 500);
    o.put(@as(f32, @floatFromInt(h.level)) / data.max_level);
    o.put(frac(h.xp, data.xpForNext(h.level)));
    o.put(h.gold / 3000);
    o.put(h.total_gold / 20000);
    const fp = frame(team, p);
    o.put(fp.x / wf);
    o.put(fp.y / wf);
    const face = frameDir(team, Vec2.fromAngle(pos.face));
    o.put(face.x);
    o.put(face.y);
    for (0..4) |s| {
        const sl: u8 = @intCast(s);
        o.put(frac(h.cd[s], h.cd_max[s]));
        o.put(@min(h.cd[s], 120) / 120);
        o.bit(slotReady(g, me, h, sl));
        o.put(@as(f32, @floatFromInt(h.rank[s])) / 5);
    }
    o.put(h.blink_cd / 180);
    o.bit(h.blink_cd <= 0);
    o.put(h.recall / game.recall_time);
    o.put(@min(h.respawn, 60) / 60);
    o.put(@min(h.cast_lock, 2));
    o.bit(h.cast.slot < 4);
    o.put(st.ad / 300);
    o.put(st.armor / 200);
    o.put(st.mr / 200);
    o.put(st.ms / 600);
    o.put(st.range / 600);
    o.put(st.attackPeriod());
    o.put(st.crit);
    o.put(st.lifesteal);
    const ash = h.kit.ash;
    const is_ash = h.kind == .ash;
    for (std.enums.values(@TypeOf(ash.phase))) |ph| o.bit(is_ash and ash.phase == ph);
    o.put(if (is_ash) @as(f32, @floatFromInt(ash.stacks)) / data.ash.stack_cap else 0);
    o.put(if (is_ash) std.math.clamp(ash.t, -1, 3) else 0);
    o.put(if (is_ash) @as(f32, @floatFromInt(ash.n)) / 3 else 0);
    o.put(h.kit.cracks / 1000);
    for ([_]comp.BuffKind{ .slow, .root, .stun, .ms, .shield, .regen, .whet, .empower, .stats }) |k| o.bit(bf.has(k));
    o.bit(g.inFountain(me));
    o.bit(u.brush != 0);
    o.bit(u.sheltered);
    var potions: f32 = 0;
    var filled: f32 = 0;
    for (h.items) |it| {
        potions += @floatFromInt(@intFromBool(it == .potion));
        filled += @floatFromInt(@intFromBool(it != .none));
    }
    o.put(potions / 3);
    o.put(filled / 6);
    o.bit(g.w.get(me, .attack).?.windup > 0);
    o.put(@as(f32, @floatFromInt(h.kills)) / 10);
    o.put(@as(f32, @floatFromInt(h.deaths)) / 10);
    o.put(@as(f32, @floatFromInt(h.cs)) / 200);
    // free distance along each action direction (walls, structures, and live arena ring): steering and 借壁
    const mid_c = Vec2.init(wf * 0.5, wf * 0.5);
    for (0..rays) |k| {
        const d = frameDir(team, Vec2.fromAngle(@as(f32, @floatFromInt(k)) * std.math.tau / rays));
        var s: f32 = 50;
        while (s <= 800) : (s += 50) {
            const rp = p.add(d.mul(s));
            if (!g.nav.walkable(rp) or (g.arena_radius > 0 and rp.dist(mid_c) > g.arena_radius)) break;
        }
        o.put((s - 50) / 750);
    }
    // riven (锐雯) & darius (德莱厄斯) kit state + solo CS progress in remaining self_f padding [85..92]
    o.bit(h.kind == .riven);
    o.bit(h.kind == .darius);
    o.put(if (h.kind == .riven) @as(f32, @floatFromInt(h.kit.riven.passive_stacks)) / 3.0 else if (h.kind == .darius) std.math.clamp(h.kit.darius.wrath_t / 5.0, 0, 1) else 0);
    o.put(if (h.kind == .riven) @as(f32, @floatFromInt(h.kit.riven.q_stage)) / 3.0 else if (h.kind == .darius) @floatFromInt(@intFromBool(h.kit.darius.w_ready)) else 0);
    o.put(if (h.kind == .riven) std.math.clamp(h.kit.riven.q_win / 4.0, 0, 1) else if (h.kind == .darius) std.math.clamp(h.kit.darius.r_win / 20.0, 0, 1) else 0);
    o.put(if (h.kind == .riven) std.math.clamp(h.kit.riven.ult_t / 15.0, 0, 1) else if (h.kind == .darius) blk: {
        var mb: u8 = 0;
        for (h.kit.darius.bleeds) |bl| if (bl.t > 0 and !bl.dst.isNone()) if (g.w.get(bl.dst, .unit)) |bu| if (bu.kind == .hero and bu.team != team) {
            mb = @max(mb, bl.stacks);
        };
        break :blk @as(f32, @floatFromInt(mb)) / 5.0;
    } else 0);
    o.put(if (h.kind == .riven) @floatFromInt(@intFromBool(h.kit.riven.ult_t > 0 and !h.kit.riven.r2_used)) else 0);
    o.put(if (b.cfg.solo_cs > 0) std.math.clamp(@as(f32, @floatFromInt(h.cs)) / @as(f32, @floatFromInt(b.cfg.solo_cs)), 0, 1) else 0);
    o.pad(off_glob);

    // global
    const foe = 1 - team;
    o.put(g.time / 1800);
    o.put(@as(f32, @floatFromInt(g.team_kills[team])) / 30);
    o.put(@as(f32, @floatFromInt(g.team_kills[foe])) / 30);
    o.put(@as(f32, @floatFromInt(g.towers_lost[team])) / 11);
    o.put(@as(f32, @floatFromInt(g.towers_lost[foe])) / 11);
    // lanes in the agent's frame: team 1 sees its own lanes swapped by map.laneFor
    for (0..map.lane_count) |l| o.bit(g.lane_open[team][map.laneFor(@intCast(l), team)]);
    for (0..map.lane_count) |l| o.bit(g.lane_open[foe][map.laneFor(@intCast(l), team)]);
    o.put(std.math.clamp((g.next_wave - g.time) / game.wave_interval, 0, 1));
    o.bit(team == 1);
    o.pad(off_hero);

    // every hero: own team's slots, then the enemy's
    for ([2]u8{ team, foe }) |t| for (g.heroes[t]) |e| {
        const eu = g.w.get(e, .unit).?;
        const eh = g.w.get(e, .hero).?;
        const ehp = g.w.get(e, .health).?;
        const vis = !g.absent[t][eh.slot] and g.seen(e, team);
        o.bit(!g.absent[t][eh.slot]);
        o.bit(vis);
        o.bit(e.eql(me));
        o.bit(eu.alive);
        const ep = frame(team, g.w.get(e, .pos).?.p);
        o.put(if (vis) ep.x / wf else 0);
        o.put(if (vis) ep.y / wf else 0);
        o.put(if (vis) frac(ehp.hp, ehp.max) else 0);
        o.put(@as(f32, @floatFromInt(eh.level)) / data.max_level);
        for (0..data.core_hero_count) |hk_i| o.bit(data.visualBase(eh.kind) == @as(data.HeroKind, @enumFromInt(hk_i)));
        o.put(@min(eh.respawn, 60) / 60);
        o.put(eh.total_gold / 20000);
        o.pad(o.i + hero_f - 10 - data.core_hero_count);
    };

    // structures (positions are fixed: alive, health, open to damage, aiming at me)
    for ([2]u8{ team, foe }) |t| for (env.structs[t]) |e| {
        const su = g.w.get(e, .unit) orelse {
            o.pad(o.i + struct_f);
            continue;
        };
        const shp = g.w.get(e, .health).?;
        const tw = g.w.get(e, .tower).?;
        o.bit(su.alive);
        o.put(if (su.alive) frac(shp.hp, shp.max) else 0);
        o.bit(su.alive and tw.vulnerable);
        o.bit(su.alive and tw.target.eql(me));
    };
    std.debug.assert(o.i == off_ent);

    // nearest seen units
    var near: [ent_k]struct { d: f32, e: Entity } = undefined;
    var n: usize = 0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const ou = r.get(.unit);
        if (!ou.alive or r.e.eql(me)) continue;
        const d = r.get(.pos).p.dist(p);
        if (d > b.cfg.view or (n == ent_k and d >= near[n - 1].d)) continue;
        if (!g.seen(r.e, team)) continue;
        var k = if (n < ent_k) n else n - 1;
        while (k > 0 and near[k - 1].d > d) : (k -= 1) near[k] = near[k - 1];
        near[k] = .{ .d = d, .e = r.e };
        if (n < ent_k) n += 1;
    }
    @memset(mask, 0);
    mask[0] = 1;
    mask[act_types] = 1;
    var any_target = false;
    for (0..ent_k) |k| {
        if (k >= n) {
            ag.targets[k] = .none;
            o.pad(o.i + ent_f);
            continue;
        }
        const e = near[k].e;
        ag.targets[k] = e;
        const start = o.i;
        const eu = g.w.get(e, .unit).?;
        const ehp = g.w.get(e, .health).?;
        const epos = g.w.get(e, .pos).?;
        const est = g.w.get(e, .stats).?;
        const rel = frameDir(team, epos.p.sub(p));
        o.put(1);
        o.put(rel.x / b.cfg.view);
        o.put(rel.y / b.cfg.view);
        o.put(near[k].d / b.cfg.view);
        o.bit(eu.team == team);
        o.bit(eu.team == foe);
        o.bit(eu.team >= 2);
        o.bit(eu.kind == .hero);
        o.bit(eu.kind == .melee);
        o.bit(eu.kind == .ranged);
        o.bit(eu.kind == .siege);
        o.bit(eu.kind == .tower);
        o.bit(eu.kind == .core);
        o.bit(eu.kind == .barracks);
        o.bit(eu.kind.wild());
        o.put(frac(ehp.hp, ehp.max));
        o.put(ehp.hp / 3000);
        o.put(ehp.shield / 500);
        const aim = g.aimable(e, team);
        o.bit(aim);
        if (aim and u.alive) {
            mask[act_types + 1 + k] = 1;
            any_target = true;
        }
        const at = g.w.get(e, .attack);
        const tw = g.w.get(e, .tower);
        o.bit((at != null and at.?.target.eql(me)) or (tw != null and tw.?.target.eql(me)));
        const vel = frameDir(team, epos.p.sub(epos.prev).mul(1 / types.dt));
        o.put(vel.x / 500);
        o.put(vel.y / 500);
        o.bit(eu.empowered);
        o.put(est.range / 600);
        o.put(est.ad / 300);
        o.put(if (at) |x| @floatFromInt(@intFromBool(x.windup > 0)) else 0);
        if (g.w.get(e, .buffs)) |eb| {
            o.bit(eb.has(.stun));
            o.bit(eb.has(.slow) or eb.has(.root));
        } else o.pad(o.i + 2);
        if (g.w.get(e, .hero)) |eh| {
            o.put(@as(f32, @floatFromInt(eh.level)) / data.max_level);
            for (0..data.core_hero_count) |hk_i| o.bit(data.visualBase(eh.kind) == @as(data.HeroKind, @enumFromInt(hk_i)));
            o.bit(eh.cast.slot < 4);
            o.put(if (eh.cast.slot < 4) @as(f32, @floatFromInt(eh.cast.slot + 1)) / 4 else 0);
            o.put(@min(eh.cast.t, 1));
            o.bit(eh.recall > 0);
            o.bit(eh.kind == .ash and eh.kit.ash.phase != .none);
        } else o.pad(o.i + 6 + data.core_hero_count);
        o.pad(start + ent_f);
    }
    std.debug.assert(o.i == obs_n);

    if (u.alive) {
        mask[@intFromEnum(ActType.move)] = 1;
        mask[@intFromEnum(ActType.attack_move)] = 1;
        mask[@intFromEnum(ActType.attack)] = @intFromBool(any_target);
        for (0..4) |s| mask[@intFromEnum(ActType.q) + s] = @intFromBool(slotReady(g, me, h, @intCast(s)));
        mask[@intFromEnum(ActType.blink)] = @intFromBool(h.blink_cd <= 0);
        mask[@intFromEnum(ActType.recall)] = @intFromBool(g.arena_radius <= 0 and h.recall == 0);
        mask[@intFromEnum(ActType.stop)] = 1;
        var pot = false;
        for (h.items) |it| pot = pot or it == .potion;
        mask[@intFromEnum(ActType.potion)] = @intFromBool(pot and !bf.has(.regen));
    }
}

/// Layout and names for the wrapper, as JSON.
pub fn describe(cfg: Config, w: *std.Io.Writer) !void {
    try w.print("{{\"obs\":{d},\"mask\":{d},\"action_dims\":[{d},{d},{d},{d}],\"agents_per_env\":{d},\"num_envs\":{d},", .{ obs_n, mask_n, action_dims[0], action_dims[1], action_dims[2], action_dims[3], Batch.agentsPerEnv(cfg), cfg.num_envs });
    try w.print("\"blocks\":{{\"self\":[{d},{d}],\"global\":[{d},{d}],\"heroes\":[{d},{d}],\"structures\":[{d},{d}],\"entities\":[{d},{d}]}},", .{ off_self, self_f, off_glob, glob_f, off_hero, hero_f, off_struct, struct_f, off_ent, ent_f });
    try w.print("\"frameskip\":{d},\"ent_k\":{d},\"stats\":[", .{ cfg.frameskip, ent_k });
    for (stat_names, 0..) |s, i| try w.print("{s}\"{s}\"", .{ if (i == 0) "" else ",", s });
    try w.writeAll("],\"actions\":[");
    for (std.enums.values(ActType), 0..) |t, i| try w.print("{s}\"{t}\"", .{ if (i == 0) "" else ",", t });
    try w.writeAll("]}");
}
