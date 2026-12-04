//! Stealth trinket wards and elevation/brush vision helpers.
const std = @import("std");
const math = @import("math");
const map = @import("map.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

pub const sight_radius: f32 = 900;
pub const cast_range: f32 = 600;
pub const duration: f32 = 90;
pub const recharge: f32 = 90;
pub const max_charges: u8 = 2;
pub const max_per_hero: u8 = 3;
pub const max_wards = 32;

pub const Ward = struct {
    active: bool = false,
    team: u8 = 0,
    owner: u8 = 0, // team * 5 + slot
    p: Vec2 = .{},
    left: f32 = 0,
    brush: u8 = 0,
    elevation: f32 = 0,
};

pub const Pool = struct {
    list: [max_wards]Ward = @splat(.{}),

    pub fn place(pool: *Pool, g: *Game, e: Entity, target: Vec2) bool {
        const h = g.w.get(e, .hero) orelse return false;
        const u = g.w.get(e, .unit) orelse return false;
        if (!u.alive or h.ward_charges == 0) return false;
        const pos = g.w.get(e, .pos).?.p;
        const d = target.sub(pos);
        const l = @min(d.len(), cast_range);
        const p = g.nav.snap(if (l > 1) pos.add(d.norm().mul(l)) else pos);
        const owner: u8 = u.team * types.team_size + h.slot;

        // Enforce max active wards per hero by replacing their oldest ward.
        var mine: u8 = 0;
        var oldest_idx: ?usize = null;
        var oldest_left: f32 = 1e9;
        var free_idx: ?usize = null;
        for (pool.list, 0..) |w, i| {
            if (!w.active) {
                if (free_idx == null) free_idx = i;
                continue;
            }
            if (w.owner == owner) {
                mine += 1;
                if (w.left < oldest_left) {
                    oldest_left = w.left;
                    oldest_idx = i;
                }
            }
        }
        const slot = if (mine >= max_per_hero and oldest_idx != null) oldest_idx.? else (free_idx orelse oldest_idx orelse 0);
        const m = p.mul(1 / map.unit_per_m);
        pool.list[slot] = .{
            .active = true,
            .team = u.team,
            .owner = owner,
            .p = p,
            .left = duration,
            .brush = map.terrain.brushAt(m),
            .elevation = map.terrain.ground(m),
        };
        h.ward_charges -= 1;
        if (h.ward_cd <= 0) h.ward_cd = recharge;
        g.emit(.{ .ward = .{ .src = e, .team = u.team, .p = p } });
        return true;
    }

    pub fn tick(pool: *Pool, g: *Game) void {
        for (&pool.list) |*w| {
            if (!w.active) continue;
            w.left -= dt;
            if (w.left <= 0) w.* = .{};
        }
        var q = g.w.query(&.{.hero});
        while (q.next()) |r| {
            const h = r.get(.hero);
            if (h.ward_charges >= max_charges) {
                h.ward_cd = 0;
                continue;
            }
            if (h.ward_cd <= 0) h.ward_cd = recharge;
            h.ward_cd -= dt;
            if (h.ward_cd <= 0) {
                h.ward_charges += 1;
                h.ward_cd = if (h.ward_charges < max_charges) recharge else 0;
            }
        }
    }

    pub fn inBrush(pool: *const Pool, team: u8, brush: u8) bool {
        if (brush == 0) return false;
        for (pool.list) |w| if (w.active and w.team == team and w.brush == brush) return true;
        return false;
    }

    pub fn seesPlateau(pool: *const Pool, team: u8, plateau_id: u8) bool {
        if (plateau_id == 0) return false;
        for (pool.list) |w| {
            if (!w.active or w.team != team) continue;
            if (map.terrain.plateau(w.p.mul(1 / map.unit_per_m)) == plateau_id) return true;
        }
        return false;
    }

    /// True if `team` has a ward near `p` at least as high as `target_h - 0.5m`.
    pub fn hasHighWard(pool: *const Pool, team: u8, p: Vec2, target_h: f32) bool {
        for (pool.list) |w| {
            if (!w.active or w.team != team) continue;
            if (w.elevation + 0.55 >= target_h and w.p.dist(p) <= sight_radius) return true;
        }
        return false;
    }

    /// True when `p` sits on higher bank/cliff than every in-range eye of `team` (e.g. viewer down in river).
    pub fn elevationBlocked(g: *const Game, team: u8, p: Vec2) bool {
        if (team >= 2 or !g.fog) return false;
        const m = p.mul(1 / map.unit_per_m);
        if (map.terrain.water(m) < 0.8) return false; // river targets are never elevation-sheltered
        const th = map.terrain.ground(m);
        if (g.wards.hasHighWard(team, p, th)) return false;
        const e = &g.eyes[team];
        var any_in = false;
        for (0..e.n) |i| {
            const ep = Vec2.init(e.x[i], e.y[i]);
            if (ep.dist(p) > e.range[i]) continue;
            any_in = true;
            if (map.terrain.ground(ep.mul(1 / map.unit_per_m)) + 0.55 >= th) return false;
        }
        return any_in;
    }
};
