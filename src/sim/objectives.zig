//! Strategic river objectives: 潮汐灵龙 (Dragon, SE river) and 月渊巨像 (Baron, NW river).
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const map = @import("map.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const combat = @import("combat.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

pub const camp_dragon: u8 = 250;
pub const camp_baron: u8 = 251;

pub const dragon_first: f32 = 180; // 3:00
pub const dragon_respawn: f32 = 240; // 4:00
pub const baron_first: f32 = 720; // 12:00
pub const baron_respawn: f32 = 300; // 5:00
pub const baron_dur: f32 = 180; // 3:00 siege aura
pub const leash: f32 = 900;

pub const Pit = struct {
    kind: data.UnitKind = .dragon,
    home: Vec2 = .{},
    face: f32 = 0,
    entity: Entity = .none,
    back: f32 = dragon_first,
    foe: Entity = .none,
};

pub const State = struct {
    pits: [2]Pit = .{
        .{ .kind = .dragon, .home = .{ .x = 9800, .y = 4800 }, .face = 2.35, .back = dragon_first },
        .{ .kind = .baron, .home = .{ .x = 4800, .y = 9800 }, .face = -0.78, .back = baron_first },
    },
    dragon_stacks: [2]u8 = .{ 0, 0 },
    baron_t: [2]f32 = .{ 0, 0 },

    pub fn init(s: *State, g: *Game, sandbox: bool) void {
        s.* = .{};
        s.pits[0].home = g.nav.snap(.{ .x = 9800, .y = 4800 });
        s.pits[1].home = g.nav.snap(.{ .x = 4800, .y = 9800 });
        if (sandbox) {
            s.pits[0].back = 2;
            s.pits[1].back = 2;
        }
    }

    pub fn isObjective(camp: u8) bool {
        return camp == camp_dragon or camp == camp_baron;
    }

    pub fn pitFor(s: *State, camp: u8) *Pit {
        return &s.pits[if (camp == camp_dragon) 0 else 1];
    }

    pub fn provoke(s: *State, g: *Game, camp: u8, src: Entity) void {
        const pit = s.pitFor(camp);
        const su = g.aliveUnit(src) orelse return;
        if (su.team >= 2) return;
        if (!pit.foe.isNone() and g.aimable(pit.foe, 2) and g.w.get(pit.foe, .pos).?.p.dist(pit.home) < leash + 250) return;
        pit.foe = src;
    }

    pub fn tick(s: *State, g: *Game) void {
        for (&s.baron_t) |*t| t.* = @max(0, t.* - dt);

        for (&s.pits, 0..) |*pit, idx| {
            if (pit.entity.isNone() and g.time >= pit.back) {
                const camp_id: u8 = if (idx == 0) camp_dragon else camp_baron;
                pit.entity = g.spawnMonster(pit.kind, pit.home, pit.face, camp_id);
                pit.foe = .none;
                pit.back = std.math.inf(f32);
                g.emit(.{ .objective = .{ .kind = pit.kind, .team = 2, .p = pit.home, .spawn = true } });
            }
            if (pit.entity.isNone()) continue;
            if (g.aliveUnit(pit.entity) == null) {
                pit.entity = .none;
                continue;
            }
            const pos = g.w.get(pit.entity, .pos).?;
            const hp = g.w.get(pit.entity, .health).?;
            const o = g.w.get(pit.entity, .order).?;
            const w = g.w.get(pit.entity, .wild).?;
            // Validate or pick target.
            if (!pit.foe.isNone()) {
                const ok = g.aimable(pit.foe, 2) and g.w.get(pit.foe, .pos).?.p.dist(pit.home) < leash + 250;
                if (!ok) pit.foe = .none;
            }
            if (pit.foe.isNone() and g.time - hp.last_hit < 3 and g.aimable(hp.last_src, 2)) {
                if (g.w.get(hp.last_src, .pos).?.p.dist(pit.home) < leash + 250) pit.foe = hp.last_src;
            }
            const away = pos.p.dist(pit.home);
            if (!w.back and !pit.foe.isNone() and away < leash) {
                if (o.kind != .attack or !o.target.eql(pit.foe)) o.* = .{ .kind = .attack, .target = pit.foe };
            } else {
                hp.hp = @min(hp.max, hp.hp + hp.max * 0.15 * dt);
                if (!w.back and away > 35) w.back = true;
                if (w.back) {
                    if (away < 35) {
                        w.back = false;
                        hp.hp = hp.max;
                        o.* = .{};
                        pos.face = pit.face;
                    } else if (o.kind != .move) o.* = .{ .kind = .move, .point = pit.home };
                }
            }
        }
    }

    pub fn slain(s: *State, g: *Game, e: Entity, killer: Entity, p: Vec2) void {
        const u = g.w.get(e, .unit).?;
        const camp = g.w.get(e, .wild).?.camp;
        const pit = s.pitFor(camp);
        const kteam: u8 = if (g.w.get(killer, .unit)) |ku| (if (ku.team < 2) ku.team else 2) else 2;
        if (kteam < 2) {
            const team_gold: f32 = if (pit.kind == .dragon) 150 else 300;
            for (g.heroes[kteam]) |h| {
                g.giveGold(h, team_gold, p);
                if (g.aliveUnit(h) != null) g.giveXp(h, u.xp * 0.6);
            }
            if (pit.kind == .dragon) {
                s.dragon_stacks[kteam] = @min(4, s.dragon_stacks[kteam] + 1);
            } else {
                s.baron_t[kteam] = baron_dur;
            }
            g.emit(.{ .objective = .{ .kind = pit.kind, .team = kteam, .p = p, .spawn = false } });
        }
        g.w.kill(e);
        pit.entity = .none;
        pit.foe = .none;
        pit.back = g.time + if (pit.kind == .dragon) dragon_respawn else baron_respawn;
    }

    /// Team-wide stat bonuses from Dragon stacks (permanent) and Baron buff (180s).
    pub fn heroBonus(s: *const State, team: u8, st: *data.Stats) void {
        if (team >= 2) return;
        const dr: f32 = @floatFromInt(s.dragon_stacks[team]);
        if (dr > 0) {
            const k = 1.0 + 0.05 * dr;
            st.ad *= k;
            st.ap *= k;
            st.armor *= k;
            st.mr *= k;
            if (s.dragon_stacks[team] >= 4) {
                st.ms *= 1.08;
                st.hp_regen += 4.0;
            }
        }
        if (s.baron_t[team] > 0) {
            st.ad += 40;
            st.ap += 60;
            st.haste += 20;
        }
    }

    /// Samples team gold difference (team0 - team1) every 60s for the post-match curve.
    pub fn sampleGold(g: *Game) void {
        if (g.time < g.next_gold_sample or g.gold_hist_n >= g.gold_hist.len) return;
        g.next_gold_sample += 60.0;
        var sum = [2]f32{ 0, 0 };
        for (0..2) |t| for (g.heroes[t]) |e| if (g.w.get(e, .hero)) |h| {
            sum[t] += h.total_gold;
        };
        g.gold_hist[g.gold_hist_n] = @intFromFloat(std.math.clamp(sum[0] - sum[1], -32000, 32000));
        g.gold_hist_n += 1;
    }

    /// True if a minion of `team` at `p` is empowered by a nearby Baron-buffed allied hero.
    pub fn baronMinionBoost(s: *const State, g: *const Game, team: u8, p: Vec2) bool {
        if (team >= 2 or s.baron_t[team] <= 0) return false;
        for (g.heroes[team]) |h| {
            const u = g.w.get(h, .unit) orelse continue;
            if (!u.alive) continue;
            if (g.w.get(h, .pos).?.p.dist(p) <= 1200) return true;
        }
        return false;
    }
};
