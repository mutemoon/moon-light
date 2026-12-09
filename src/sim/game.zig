//! Match state, fixed-step scheduler, spawning, orders and economy.
const std = @import("std");
const math = @import("math");
const ecs = @import("../ecs.zig");
pub const data = @import("data.zig");
pub const map = @import("map.zig");
pub const comp = @import("components.zig");
const combat = @import("combat.zig");
const ai = @import("ai.zig");
pub const surrender = @import("surrender.zig");
const movement = @import("movement.zig");
pub const kits = @import("kits.zig");
const style = @import("../style.zig");
pub const abilities = @import("abilities.zig");
pub const shop = @import("shop.zig");
pub const items = @import("items.zig");
pub const wards = @import("wards.zig");
pub const objectives = @import("objectives.zig");
pub const jungle = @import("jungle.zig");
const sight = @import("sight.zig");
const Vec2 = math.Vec2;
const World = comp.World;

pub const types = @import("types.zig");
pub const Entity = types.Entity;
pub const dt = types.dt;
pub const team_size = types.team_size;
pub const Event = types.Event;
pub const DamageEvent = types.DamageEvent;
pub const Command = types.Command;
pub const HeroPick = types.HeroPick;
pub const Roster = types.Roster;

/// Default lane of each team slot: one mid, two on each side lane.
const slot_lanes = [team_size]u8{ 1, 0, 2, 0, 2 };
/// The bot in this slot clears the jungle instead (its lane is where it joins the late push).
const jungler = 3;

pub const first_wave: f32 = 12;
pub const wave_interval: f32 = 28;
pub const recall_time: f32 = 5;
pub const blink_range: f32 = 500;

pub const Options = struct {
    seed: u64 = 1,
    /// the player's hero (slot 0 of `side`)
    player: data.HeroKind = .warden,
    /// team of the player's hero (0 = bottom-left)
    side: u8 = 0,
    /// when false a human controls the player's hero
    autoplay: bool = false,
    /// no waves, no bots; used by training and look.zig
    sandbox: bool = false,
    /// fog of war: units show only inside a side's sight (off in sandbox matches and in tests that are not about sight)
    fog: bool = true,
    /// Networked and recorded matches: overrides player/side/autoplay for control and hero picks.
    roster: ?types.Roster = null,
    /// Lanes that send waves, one bit per lane (map.lanes order); 1v1 training sends mid only.
    lanes: u8 = 0b111,
};

pub const Game = struct {
    gpa: std.mem.Allocator,
    w: *World,
    nav: *map.Nav,
    prng: std.Random.DefaultPrng,
    time: f32 = 0,
    next_wave: f32 = first_wave,
    lanes: u8 = 0b111,
    wave: u32 = 0,
    /// The current wave's next doll (`wave_kinds` index; past the end once all are out) and when it leaves.
    file: u8 = wave_kinds.len,
    file_at: f32 = 0,
    damage: std.ArrayList(DamageEvent) = .empty,
    events: std.ArrayList(Event) = .empty,
    player: Entity = .none,
    heroes: [2][team_size]Entity = undefined,
    cores: [2]Entity = undefined,
    team_kills: [2]u16 = .{ 0, 0 },
    towers_lost: [2]u8 = .{ 0, 0 },
    /// barracks broken per [team][lane]
    lane_open: [2][map.lane_count]bool = @splat(@splat(false)),
    winner: ?u8 = null,
    surrender: [2]surrender.Vote = @splat(.{}),
    /// Seats nobody plays.
    absent: [2][team_size]bool = @splat(@splat(false)),
    /// training / review ground: no waves or bots, shop open everywhere
    sandbox: bool = false,
    no_tower_attack: bool = false,
    arena_radius: f32 = 0, arena_min: f32 = 0, arena_rate: f32 = 0, arena_delay: f32 = 0,
    arena_center: Vec2 = .{ .x = map.wf * 0.5, .y = map.hf * 0.5 },
    camps: [jungle.count]jungle.Camp = @splat(.{}),
    wards: wards.Pool = .{},
    objectives: objectives.State = .{},
    gold_hist: [40]i16 = @splat(0),
    gold_hist_n: u8 = 0,
    next_gold_sample: f32 = 0,
    eyes: [2]Eyes = @splat(.{}),
    sight_cells: [2]Sight = std.mem.zeroes([2]Sight),
    sight_painted: bool = true,
    fog: bool = true,
    remote: ?struct { ctx: *anyopaque, send: *const fn (ctx: *anyopaque, c: Command) void } = null,
    tap: ?struct { ctx: *anyopaque, see: *const fn (ctx: *anyopaque, e: Entity, c: Command) void } = null,
    sealed: bool = false,
    ticking: bool = false,

    pub fn create(gpa: std.mem.Allocator, opt: Options) !*Game {
        const g = try gpa.create(Game);
        errdefer gpa.destroy(g);
        const w = try World.init(gpa);
        errdefer w.deinit();
        const nav = try gpa.create(map.Nav);
        nav.reset();
        g.* = .{ .gpa = gpa, .w = w, .nav = nav, .prng = .init(opt.seed), .lanes = opt.lanes };
        for (0..2) |ord| {
            const t = (ord + opt.seed) % 2;
            const team: u8 = @intCast(t);
            for (map.towers) |s| {
                const p = map.forTeam(s.p, team);
                const st = data.towerStats(s.tier);
                nav.circle(p, map.tower_radius, true);
                _ = w.spawnWith(.{
                    .pos = comp.Position{ .p = p, .prev = p },
                    .unit = comp.Unit{ .kind = .tower, .team = team, .radius = map.tower_radius, .gold = 160, .xp = 120 },
                    .health = comp.Health{ .hp = st.hp, .max = st.hp },
                    .stats = st,
                    .attack = comp.Attack{ .proj_speed = data.tower_shot_speed },
                    .tower = comp.Tower{ .lane = map.laneFor(s.lane, team), .tier = s.tier },
                });
            }
            const cp = map.forTeam(map.core, team);
            nav.circle(cp, map.core_radius, true);
            g.cores[t] = w.spawnWith(.{
                .pos = comp.Position{ .p = cp, .prev = cp },
                .unit = comp.Unit{ .kind = .core, .team = team, .radius = map.core_radius },
                .health = comp.Health{ .hp = data.core_stats.hp, .max = data.core_stats.hp },
                .stats = data.core_stats,
                .tower = comp.Tower{ .lane = 1, .tier = 3 },
            });
            for (map.barracks, 0..) |b, l| {
                const p = map.forTeam(b, team);
                nav.circle(p, map.barracks_radius, true); // the ruin keeps blocking
                _ = w.spawnWith(.{
                    .pos = comp.Position{ .p = p, .prev = p },
                    .unit = comp.Unit{ .kind = .barracks, .team = team, .radius = map.barracks_radius, .gold = 120, .xp = 100 },
                    .health = comp.Health{ .hp = data.barracks_stats.hp, .max = data.barracks_stats.hp },
                    .stats = data.barracks_stats,
                    .tower = comp.Tower{ .lane = map.laneFor(@intCast(l), team), .tier = 0 },
                });
            }
            // Roster: slots cycle through the hero list, the player's pick goes mid.
            for (0..team_size) |i| {
                const base: usize = if (t == opt.side) @backingInt(opt.player) else 0;
                const seat: ?types.Seat = if (opt.roster) |ro| ro[t][i] else null;
                const kind: data.HeroKind = if (seat) |s| s.hero else @fromBackingInt(@intCast((base + i) % data.hero_count));
                const lane = map.laneFor(slot_lanes[i], team);
                const e = g.spawnHero(kind, team, @intCast(i));
                g.heroes[t][i] = e;
                if (t == opt.side and i == 0) g.player = e;
                const human = if (seat) |s| s.control == .human else t == opt.side and i == 0 and !opt.autoplay;
                if (seat) |s| if (s.control == .none) {
                    g.absent[t][i] = true;
                    w.get(e, .unit).?.alive = false;
                    w.get(e, .health).?.hp = 0;
                    continue;
                };
                if (!opt.sandbox and !human) w.set(e, .bot, .{ .lane = lane, .jungle = i == jungler });
            }
        }
        g.sandbox = opt.sandbox;
        g.fog = opt.fog and !opt.sandbox;
        if (opt.sandbox) g.next_wave = 1e9;
        jungle.init(g, opt.sandbox);
        g.objectives.init(g, opt.sandbox);
        return g;
    }

    pub fn destroy(g: *Game) void {
        g.damage.deinit(g.gpa);
        g.events.deinit(g.gpa);
        g.w.deinit();
        g.gpa.destroy(g.nav);
        g.gpa.destroy(g);
    }

    /// Hero of a flat seat index: team 0's slots first, then team 1's.
    /// Fields a snapshot leaves out: handles, transient output, the sight cache (repainted from `eyes` on demand), and
    /// `player`, which only says whose eyes the screen uses.
    const unsaved = [_][]const u8{ "gpa", "w", "nav", "damage", "events", "remote", "tap", "sealed", "ticking", "sight_cells", "sight_painted", "player" };

    /// Appends the whole match state as bytes, between ticks. `load` on any Game puts it back exactly.
    pub fn save(g: *Game, gpa: std.mem.Allocator, out: *std.ArrayList(u8)) !void {
        @setEvalBranchQuota(4000);
        inline for (comptime std.meta.fieldNames(Game)) |name| {
            if (comptime isUnsaved(name)) continue;
            try out.appendSlice(gpa, std.mem.asBytes(&@field(g, name)));
        }
        try out.appendSlice(gpa, std.mem.asBytes(g.nav));
        const n: u32 = @intCast(g.damage.items.len);
        try out.appendSlice(gpa, std.mem.asBytes(&n));
        try out.appendSlice(gpa, std.mem.sliceAsBytes(g.damage.items));
        try g.w.save(gpa, out);
    }

    pub fn load(g: *Game, bytes: []const u8) void {
        @setEvalBranchQuota(4000);
        var at: usize = 0;
        inline for (comptime std.meta.fieldNames(Game)) |name| {
            if (comptime isUnsaved(name)) continue;
            const dst = std.mem.asBytes(&@field(g, name));
            @memcpy(dst, bytes[at..][0..dst.len]);
            at += dst.len;
        }
        @memcpy(std.mem.asBytes(g.nav), bytes[at..][0..@sizeOf(map.Nav)]);
        at += @sizeOf(map.Nav);
        const n = std.mem.bytesToValue(u32, bytes[at..][0..4]);
        at += 4;
        g.damage.resize(g.gpa, n) catch @panic("oom");
        @memcpy(std.mem.sliceAsBytes(g.damage.items), bytes[at..][0 .. n * @sizeOf(DamageEvent)]);
        at += n * @sizeOf(DamageEvent);
        at += g.w.load(bytes[at..]);
        std.debug.assert(at == bytes.len);
        g.events.clearRetainingCapacity();
        g.sight_painted = false;
    }

    fn isUnsaved(comptime name: []const u8) bool {
        for (unsaved) |u| if (std.mem.eql(u8, u, name)) return true;
        return false;
    }

    pub fn seatHero(g: *const Game, seat: u8) Entity {
        return g.heroes[seat / team_size][seat % team_size];
    }

    fn spawnHero(g: *Game, kind: data.HeroKind, team: u8, slot: u8) Entity {
        const d = data.hero(kind);
        const p = spawnPoint(team, slot);
        return g.w.spawnWith(.{
            .pos = comp.Position{ .p = p, .prev = p, .face = if (team == 0) 0 else std.math.pi },
            .unit = comp.Unit{ .kind = .hero, .team = team, .radius = 65 },
            .health = comp.Health{ .hp = d.base.hp, .max = d.base.hp },
            .stats = d.base,
            .mover = comp.Mover{},
            .order = comp.Order{},
            .attack = comp.Attack{ .proj_speed = d.projectile_speed },
            .buffs = comp.Buffs{},
            .hero = comp.Hero{ .kind = kind, .slot = slot, .mp = d.base.mp },
        });
    }

    pub fn spawnPoint(team: u8, slot: u8) Vec2 {
        const off: f32 = (@as(f32, @floatFromInt(slot)) - (team_size - 1) / 2) * 2;
        return map.forTeam(.{ .x = map.fountain.x + off * 100, .y = map.fountain.y - off * 100 }, team);
    }

    pub fn spawnMinion(g: *Game, kind: data.UnitKind, team: u8, lane: u8, p: Vec2, empowered: bool) Entity {
        const d = data.minion(kind);
        var st = d.stats;
        st.addScaled(d.growth, g.time / 60);
        if (empowered) {
            st.hp *= 2;
            st.ad *= 1.8;
        }
        return g.w.spawnWith(.{
            .pos = comp.Position{ .p = p, .prev = p, .face = if (team == 0) 0 else std.math.pi },
            .unit = comp.Unit{ .kind = kind, .team = team, .radius = d.radius, .gold = d.gold + g.time / 120, .xp = d.xp, .empowered = empowered },
            .health = comp.Health{ .hp = st.hp, .max = st.hp },
            .stats = st,
            .mover = comp.Mover{},
            .order = comp.Order{},
            .attack = comp.Attack{ .proj_speed = d.projectile_speed },
            .buffs = comp.Buffs{},
            .lane = comp.LaneWalker{ .lane = lane, .wp = ai.nearestWaypoint(lane, team, p) },
        });
    }

    pub fn spawnMonster(g: *Game, kind: data.UnitKind, p: Vec2, face: f32, camp: u8) Entity {
        const d = data.wild(kind);
        const min = g.time / 60;
        var st = d.stats;
        st.addScaled(d.growth, min);
        return g.w.spawnWith(.{
            .pos = comp.Position{ .p = p, .prev = p, .face = face, .prev_face = face },
            .unit = comp.Unit{ .kind = kind, .team = jungle.neutral, .radius = d.radius, .gold = d.gold * (1 + min / 40), .xp = d.xp * (1 + min / 25) },
            .health = comp.Health{ .hp = st.hp, .max = st.hp },
            .stats = st,
            .mover = comp.Mover{},
            .order = comp.Order{},
            .attack = comp.Attack{},
            .buffs = comp.Buffs{},
            .wild = comp.Wild{ .camp = camp, .home = p, .face = face },
        });
    }

    pub fn flash(g: *Game, p: Vec2, src: Entity, kind: types.Flash) void {
        g.flashLight(p, kind);
        g.emit(.{ .flash = .{ .p = p, .src = src, .kind = kind } });
    }
    /// Only the light; mirrored matches call this when the event arrives.
    pub fn flashLight(g: *Game, p: Vec2, kind: types.Flash) void {
        g.fx(p, switch (kind) {
            .blink => .{ .kind = .burst, .dur = 0.35, .radius = 120, .color = style.gold },
            .teleport => .{ .kind = .burst, .dur = 0.6, .radius = 180, .color = style.moon },
            .level => .{ .kind = .burst, .dur = 0.8, .radius = 200, .color = style.gold },
            .lifeline => .{ .kind = .burst, .dur = 0.5, .radius = 180, .color = style.gold },
        });
    }

    pub fn fx(g: *Game, p: Vec2, f: comp.Fx) void {
        _ = g.w.spawnWith(.{ .pos = comp.Position{ .p = p, .prev = p }, .fx = f });
    }

    pub fn emit(g: *Game, e: Event) void {
        // Nobody may be draining events (tests); cap the backlog.
        if (g.events.items.len > 512) g.events.clearRetainingCapacity();
        g.events.append(g.gpa, e) catch {};
    }

    pub fn hit(g: *Game, d: DamageEvent) void {
        g.damage.append(g.gpa, d) catch @panic("oom");
    }

    pub fn aliveUnit(g: *Game, e: Entity) ?*comp.Unit {
        const u = g.w.get(e, .unit) orelse return null;
        return if (u.alive) u else null;
    }

    /// A living enemy of `team` that is currently allowed to take damage.
    pub fn targetable(g: *Game, e: Entity, team: u8) bool {
        const u = g.aliveUnit(e) orelse return false;
        if (u.team == team or kits.untargetable(g, e)) return false;
        if (g.w.get(e, .tower)) |t| return t.vulnerable;
        return true;
    }

    /// A hero nobody plays.
    pub fn hollow(g: *const Game, e: Entity) bool {
        const h = g.w.get(e, .hero) orelse return false;
        return g.absent[g.w.get(e, .unit).?.team][h.slot];
    }

    pub const sight_n = sight.n;
    pub const Sight = sight.Grid;
    pub const Eyes = sight.Eyes;
    pub const sightRange = sight.reachOf;
    pub fn sightSystem(g: *Game) void {
        sight.record(g);
    }
    /// Both sides' sight as cells (255 = in sight now), painted from this tick's eyes on first ask.
    pub fn sightGrid(g: *Game) *const [2]Sight {
        if (!g.sight_painted) sight.paint(g);
        return &g.sight_cells;
    }
    pub fn inSight(g: *const Game, team: u8, p: Vec2) bool {
        return sight.inSight(g, team, p);
    }

    /// Whether `team` can see a unit. Outside its sight nothing shows, not even after an attack.
    /// Inside it, high ground shelters its owners; brush hides a unit unless an enemy shares the patch or it just acted.
    pub fn seen(g: *Game, e: Entity, team: u8) bool {
        const u = g.w.get(e, .unit) orelse return false;
        if (!u.alive and u.kind == .hero and g.hollow(e)) return false;
        if (u.team == team) return true;
        if (!g.inSight(team, g.w.get(e, .pos).?.p)) return false;
        if (u.team == jungle.neutral or u.reveal > 0) return true; // monsters never hide in brush
        if ((u.sheltered and !g.wards.seesPlateau(team, u.team + 1)) or wards.Pool.elevationBlocked(g, team, g.w.get(e, .pos).?.p)) return false;
        if (u.brush == 0) return true;
        if (g.wards.inBrush(team, u.brush)) return true;
        for (g.w.items(.unit)) |o| if (o.brush == u.brush and o.team == team and o.alive) return true;
        return false;
    }
    /// Targetable and visible: what a player or bot may aim an attack at.
    pub fn aimable(g: *Game, e: Entity, team: u8) bool {
        return g.targetable(e, team) and g.seen(e, team);
    }
    /// Seen from below only when an enemy is this close (centre to centre).
    pub const ledge_sight: f32 = 350;
    fn coverSystem(g: *Game) void {
        var climbed: [2]bool = @splat(false); // an enemy stands on [team]'s high ground
        var cq = g.w.query(&.{ .unit, .pos, .mover });
        while (cq.next()) |r| {
            const on = map.terrain.plateau(r.get(.pos).p.mul(1 / map.unit_per_m));
            const u = r.get(.unit);
            if (u.team == jungle.neutral) continue;
            u.sheltered = u.alive and on == u.team + 1;
            if (u.alive and on != 0 and on != u.team + 1) climbed[on - 1] = true;
        }
        // Living walkers as flat lists for the ledge test (it reads nothing this pass writes).
        const cap = comp.Mover.max_count + 8;
        var wx: [cap]f32 = undefined;
        var wy: [cap]f32 = undefined;
        var wt: [cap]u8 = undefined;
        var wn: usize = 0;
        var lq = g.w.query(&.{ .unit, .pos, .mover });
        while (lq.next()) |r| {
            const u = r.get(.unit);
            if (!u.alive) continue;
            wx[wn] = r.get(.pos).p.x;
            wy[wn] = r.get(.pos).p.y;
            wt[wn] = u.team;
            wn += 1;
        }
        for (wn..wn + 8) |i| {
            wx[i] = std.math.inf(f32);
            wy[i] = 0;
            wt[i] = 255;
        }
        var sq = g.w.query(&.{ .unit, .pos, .mover });
        while (sq.next()) |r| {
            const u = r.get(.unit);
            if (!u.sheltered) continue;
            u.sheltered = !climbed[u.team] and !enemyNear(wx[0 .. wn + 8], wy[0 .. wn + 8], wt[0 .. wn + 8], r.get(.pos).p, u.team, ledge_sight);
        }
        var q = g.w.query(&.{ .unit, .pos, .mover });
        while (q.next()) |r| {
            const u = r.get(.unit);
            u.brush = map.terrain.brushAt(r.get(.pos).p.mul(1 / map.unit_per_m));
            u.reveal = @max(0, u.reveal - dt);
        }
    }

    /// `enemyWithin` over flat lists padded to whole vectors.
    fn enemyNear(xs: []const f32, ys: []const f32, ts: []const u8, p: Vec2, team: u8, range: f32) bool {
        const V = @Vector(8, f32);
        var i: usize = 0;
        while (i + 8 <= xs.len) : (i += 8) {
            const dx = @as(V, xs[i..][0..8].*) - @as(V, @splat(p.x));
            const dy = @as(V, ys[i..][0..8].*) - @as(V, @splat(p.y));
            const foe = @as(@Vector(8, u8), ts[i..][0..8].*) != @as(@Vector(8, u8), @splat(team));
            if (@reduce(.Or, foe & (@sqrt(dx * dx + dy * dy) < @as(V, @splat(range))))) return true;
        }
        return false;
    }

    pub fn inFountain(g: *Game, e: Entity) bool {
        const u = g.w.get(e, .unit) orelse return false;
        return g.w.get(e, .pos).?.p.dist(map.forTeam(map.fountain, u.team)) < map.fountain_radius;
    }

    // ------------------------------------------------------------- commands

    pub fn command(g: *Game, e: Entity, c: Command) void {
        const h = g.w.get(e, .hero) orelse return;
        const u = g.w.get(e, .unit).?;
        if (g.winner != null or (g.sealed and !g.ticking)) return;
        if (g.tap) |t| t.see(t.ctx, e, c);
        if (g.remote) |r| return r.send(r.ctx, c);
        // Shopping and skilling work while dead.
        switch (c) {
            .buy => |id| return shop.buy(g, e, id),
            .sell => |i| return shop.sell(g, e, i),
            .undo => return shop.undo(g, e),
            .level => |s| return abilities.levelUp(h, s),
            .surrender => |agree| return surrender.command(g, e, agree),
            else => {},
        }
        if (!u.alive) return;
        const o = g.w.get(e, .order).?;
        const at = g.w.get(e, .attack).?;
        if (c != .recall) h.recall = 0;
        switch (c) {
            .move => |p| {
                const pt = movement.clampArena(g, p);
                if (kits.onMoveOrder(g, e, pt)) { o.* = .{}; return; }
                o.* = .{ .kind = .move, .point = pt };
                if (!combat.unstoppableWindup(g, e)) at.windup = 0;
            },
            .attack => |t| {
                if (!g.aimable(t, u.team)) return;
                if (kits.onMoveOrder(g, e, g.w.get(t, .pos).?.p)) { o.* = .{}; return; }
                if (!at.target.eql(t) and !combat.unstoppableWindup(g, e)) at.windup = 0;
                o.* = .{ .kind = .attack, .target = t };
            },
            .attack_move => |p| o.* = .{ .kind = .attack_move, .point = movement.clampArena(g, p) },
            .stop => {
                o.* = .{};
                if (!combat.unstoppableWindup(g, e)) at.windup = 0;
                movement.stop(g.w.get(e, .mover).?);
            },
            .cast => |k| abilities.cast(g, e, k.slot, k.at),
            .aim => |p| kits.aim(g, e, p),
            .blink => |p| {
                const b = g.w.get(e, .buffs).?;
                if (h.blink_cd > 0 or b.has(.stun) or b.has(.root) or b.has(.stasis)) return;
                const pos = g.w.get(e, .pos).?;
                const d = p.sub(pos.p);
                const l = @min(d.len(), blink_range);
                g.flash(pos.p, e, .blink);
                pos.p = kits.clampPos(g, e, g.nav.snap(pos.p.add(d.norm().mul(l))));
                pos.prev = pos.p;
                g.flash(pos.p, e, .blink);
                h.blink_cd = 180.0 * 100.0 / (100.0 + items.blinkHaste(h));
                o.* = .{};
                movement.stop(g.w.get(e, .mover).?);
            },
            .recall => {
                if (g.arena_radius > 0 or h.recall > 0 or g.w.get(e, .buffs).?.has(.stun)) return;
                h.recall = 0.001;
                o.* = .{};
                at.windup = 0;
                movement.stop(g.w.get(e, .mover).?);
            },
            .use_item => |i| shop.use(g, e, i),
            .place_ward => |p| _ = g.wards.place(g, e, p),
            .buy, .sell, .undo, .level, .surrender => unreachable,
        }
    }

    // ------------------------------------------------------------- schedule

    pub fn tick(g: *Game) void {
        g.ticking = true;
        defer g.ticking = false;
        var q = g.w.query(&.{.pos});
        while (q.next()) |r| {
            const p = r.get(.pos);
            p.prev = p.p;
            p.prev_face = p.face;
        }
        g.fxSystem();
        if (g.winner != null) {
            g.w.flush();
            return;
        }
        g.time += dt;
        g.nav.budget = map.tick_budget;
        g.waveSystem();
        combat.relightSystem(g);
        combat.vulnerabilitySystem(g);
        combat.statsSystem(g);
        ai.minionSystem(g);
        jungle.system(g);
        ai.towerSystem(g);
        ai.botSystem(g);
        abilities.castSystem(g);
        combat.controlSystem(g);
        movement.system(g);
        g.coverSystem();
        g.sightSystem();
        combat.projectileSystem(g);
        abilities.zoneSystem(g);
        combat.buffSystem(g);
        combat.fountainSystem(g);
        combat.damageSystem(g);
        kits.tick(g);
        movement.clampArenaHeroes(g);
        items.tick(g);
        g.wards.tick(g);
        g.objectives.tick(g);
        objectives.State.sampleGold(g);
        g.heroSystem();
        surrender.tick(g);
        g.w.flush();
    }

    /// Seconds between two dolls of a wave: each lane's wave leaves its kiln in single file.
    pub const file_gap: f32 = 0.5;
    const wave_kinds = [_]data.UnitKind{ .melee, .melee, .melee, .siege, .ranged, .ranged, .ranged };

    fn waveSystem(g: *Game) void {
        if (g.time >= g.next_wave) {
            g.next_wave += wave_interval;
            g.wave += 1;
            g.file = 0;
            g.file_at = g.time;
        }
        while (g.file < wave_kinds.len and g.time >= g.file_at) : ({
            g.file += 1;
            g.file_at += file_gap;
        }) {
            const i = g.file;
            const k = wave_kinds[i];
            for (0..2) |ord| for (0..map.lane_count) |l| {
                if ((g.lanes >> @intCast(l)) & 1 == 0) continue;
                const t = (ord + g.wave) % 2; // neither side always acts first
                const team: u8 = @intCast(t);
                const breached = g.lane_open[1 - t][l];
                if (i == 0 and g.lane_open[t][l]) continue; // a cold kiln fires one doll fewer
                if (k == .siege and g.wave % 3 != 0 and !breached) continue;
                const start = map.waypoint(l, team, 0);
                const back = start.sub(map.waypoint(l, team, 1)).norm();
                _ = g.spawnMinion(k, team, @intCast(l), g.nav.snap(start.add(back.mul(-420))), breached and k == .siege);
            };
        }
    }

    fn heroSystem(g: *Game) void {
        var q = g.w.query(&.{ .hero, .unit, .health, .stats, .pos });
        while (q.next()) |r| {
            const h = r.get(.hero);
            const u = r.get(.unit);
            const hp = r.get(.health);
            for (&h.cd) |*c| c.* = @max(0, c.* - dt);
            h.blink_cd = @max(0, h.blink_cd - dt);
            h.lifeline_cd = @max(0, h.lifeline_cd - dt);
            h.cast_lock = @max(0, h.cast_lock - dt);
            if (g.time > first_wave) g.giveGold(r.e, 1.9 * dt, null);
            if (!u.alive) {
                if (g.absent[u.team][h.slot]) continue;
                h.respawn -= dt;
                if (h.respawn <= 0) {
                    u.alive = true;
                    hp.hp = hp.max;
                    h.mp = r.get(.stats).mp;
                    hp.last_hit = -100;
                    g.teleport(r.e, spawnPoint(u.team, h.slot));
                }
                continue;
            }
            if (!g.sandbox and !g.inFountain(r.e)) h.undo_n = 0;
            if (h.recall > 0) {
                if (hp.last_hit > g.time - h.recall) {
                    h.recall = 0;
                } else {
                    h.recall += dt;
                    if (h.recall >= recall_time) {
                        h.recall = 0;
                        g.teleport(r.e, spawnPoint(u.team, h.slot));
                    }
                }
            }
        }
    }

    pub fn teleport(g: *Game, e: Entity, p: Vec2) void {
        const dst = if (g.arena_radius > 0 and g.w.has(e, .hero)) movement.clampArena(g, p) else p;
        const pos = g.w.get(e, .pos).?;
        pos.p = dst; pos.prev = dst;
        g.w.get(e, .order).?.* = .{}; g.w.get(e, .mover).?.* = .{};
        g.flash(dst, e, .teleport);
    }

    /// Hot-swaps a hero's kind inside sandbox/training while preserving level, gold, and items.
    pub fn switchHero(g: *Game, e: Entity, kind: data.HeroKind) void {
        if (!g.sandbox) return;
        const h = g.w.get(e, .hero) orelse return;
        const d = data.hero(kind);
        h.kind = kind;
        h.kit = .{};
        h.cast = .{};
        h.cast_lock = 0;
        h.queued = null;
        h.recall = 0;
        h.respawn = 0;
        h.cd = @splat(0);
        h.cd_max = @splat(1);
        h.blink_cd = 0;
        g.w.get(e, .unit).?.alive = true;
        const buffs = g.w.get(e, .buffs).?;
        buffs.* = .{};
        g.w.get(e, .order).?.* = .{};
        g.w.get(e, .mover).?.* = .{};
        g.w.get(e, .attack).?.* = .{ .proj_speed = d.projectile_speed };
        var qp = g.w.query(&.{.proj});
        while (qp.next()) |r| if (r.get(.proj).src.eql(e)) g.w.kill(r.e);
        var qz = g.w.query(&.{.zone});
        while (qz.next()) |r| if (r.get(.zone).src.eql(e)) g.w.kill(r.e);
        g.w.flush();
        const s = combat.heroStats(h, buffs);
        g.w.get(e, .stats).?.* = s;
        g.w.get(e, .health).?.* = .{ .hp = s.hp, .max = s.hp };
        h.mp = s.mp;
        g.flash(g.w.get(e, .pos).?.p, e, .teleport);
    }

    pub fn fxSystem(g: *Game) void {
        var q = g.w.query(&.{.fx});
        while (q.next()) |r| {
            const f = r.get(.fx);
            f.t += dt;
            if (f.t >= f.dur) g.w.kill(r.e);
        }
    }

    // -------------------------------------------------------------- economy

    /// Awards gold to `e`; when `at` is set, emits a pickup event at that world position (the slain unit).
    pub fn giveGold(g: *Game, e: Entity, amount: f32, at: ?Vec2) void {
        const h = g.w.get(e, .hero) orelse return;
        h.gold += amount;
        h.total_gold += amount;
        if (at) |p| g.emit(.{ .gold = .{ .p = p, .amount = amount, .hero = e } });
    }

    pub fn giveXp(g: *Game, e: Entity, amount: f32) void {
        const h = g.w.get(e, .hero) orelse return;
        if (h.level >= data.max_level) return;
        h.xp += amount;
        while (h.level < data.max_level and h.xp >= data.xpForNext(h.level)) {
            h.xp -= data.xpForNext(h.level);
            h.level += 1;
            h.points += 1;
            g.emit(.{ .level_up = .{ .hero = e } });
            g.flash(g.w.get(e, .pos).?.p, e, .level);
        }
    }
};
