//! In-match HUD, shop, scoreboard, hero select.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const view = @import("view_state.zig");
const ui = @import("ui.zig");
const data = game.data;
const map = game.map;
const Vec2 = math.Vec2;
const Ui = ui.Ui;
const Rect = ui.Rect;
const Game = game.Game;
const Entity = game.Entity;

const style = @import("style.zig");
const icons = @import("icons.zig");
const bar = @import("bar.zig");
const shop_ui = @import("shop_ui.zig");
const stats_ui = @import("stats_ui.zig");
const hud_kits = @import("hud_kits.zig");
const is_ios = @import("platform.zig").is_ios;
const white = ui.rgba(style.ui.text, 1);
const dim = ui.rgba(style.ui.dim, 1);
const gold_c = ui.rgba(style.ui.honey, 1); // money only
const leaf_c = ui.rgba(style.ui.sprout, 1); // titles, ready, selected
const rim = ui.rgba(style.ui.bark_hi, 1);
const rim_lo = ui.rgba(style.ui.bark, 1);
const green = ui.rgba(style.ui.hp, 1);
const blue = ui.rgba(style.ui.mp, 1);
const good = ui.rgba(style.ui.good, 1);
const bad = ui.rgba(style.ui.bad, 1);
const ink = ui.rgba(style.ink, 1);
const slot_bg = ui.rgba(style.ui.slot, 1);

fn dmgColor(d: data.DamageType) ui.Color {
    return ui.rgba(switch (d) { .physical => style.ui.physical, .magic => style.ui.magic, .true_damage => style.ui.true_dmg }, 1);
}
fn shadeBg(a: f32) ui.Color { return ui.rgba(style.ink, a); }

const FloatKind = enum { dmg, crit, gold };
const Float = struct { kind: FloatKind, p: Vec2, h0: f32, t: f32, txt: [16]u8, len: u8, col: ui.Color, size: f32, vx: f32 };
fn unitTop(k: data.UnitKind) f32 {
    return switch (k) { .hero => 2.75, .tower => 5.6, .core => 5.2, .barracks => 3.9, .baron => 4.2, .dragon => 3.4, .blue_buff, .red_buff => 2.5, .siege, .turtle, .bug_big => 1.8, .wolf_big, .hen_big => 1.65, else => 1.5 };
}
const Feed = struct { t: f32, killer: [32]u8, kl: u8, victim: [32]u8, vl: u8, team: u8 }; // team that scored

pub const Hud = struct {
    shop_open: bool = false,
    /// A replay: nothing can be bought or ordered.
    watching: bool = false,
    shop_state: shop_ui.State = .{},
    stats: stats_ui.State = .{},
    scoreboard: bool = false,
    floats: [96]Float = undefined,
    nf: usize = 0,
    feed: [6]Feed = undefined,
    nfeed: usize = 0,
    banner: [48]u8 = undefined,
    banner_len: usize = 0,
    banner_t: f32 = 0,
    fps: f32 = 0,
    side: u8 = 0,
    store: bar.Store = .{},
    clock: f32 = 0,
    /// Minimap memory per entity slot: eased visibility, and for enemy buildings whether we last saw them standing.
    marks: [game.comp.World.capacity_n]Mark = @splat(.{}),

    const Mark = struct { a: f32 = 0, known: bool = false, alive: bool = false };

    pub fn consume(h: *Hud, g: *Game) void {
        var kill_p: ?Vec2 = null;
        var kill_kind: data.UnitKind = .melee;
        for (g.events.items) |ev| switch (ev) {
            .damage => |d| {
                // Only numbers the player cares about.
                if (!d.src.eql(g.player) and !d.dst.eql(g.player)) continue;
                const col = if (d.dst.eql(g.player)) bad else dmgColor(d.dtype);
                const h0: f32 = if (g.w.get(d.dst, .unit)) |u| unitTop(u.kind) * 0.62 else 1.45;
                h.float(if (d.crit) .crit else .dmg, d.p, h0, col, if (d.crit) 24 else 16, "{d:.0}{s}", .{ d.amount, if (d.crit) "!" else "" });
            },
            .gold => |x| if (x.hero.eql(g.player)) {
                const top = if (kill_p) |kp| (if (kp.dist(x.p) < 1) unitTop(kill_kind) else 1.6) else 1.6;
                h.float(.gold, x.p, top, gold_c, 18, "+{d:.0}", .{x.amount});
            },
            .heal, .cast, .release, .cancel, .area, .shot, .kit, .flash, .ward => {},
            .objective => |o| {
                const nm = if (o.kind == .baron) "月渊巨像" else "潮汐灵龙";
                if (o.spawn) h.say("{s}已降临河道！", .{nm}) else h.say("{s}击杀了{s}！", .{ if (o.team == h.side) "我方" else "敌方", nm });
            },
            .level_up => |x| if (x.hero.eql(g.player)) h.say("升级！按 ⌃+QWER 学习技能", .{}),
            .kill => |k| {
                kill_p = k.p;
                kill_kind = k.victim_kind;
                switch (k.victim_kind) {
                    .hero => {
                        h.push(name(g, k.killer), name(g, k.victim), 1 - k.team);
                        if (k.victim.eql(g.player)) h.say("你被击杀了", .{}) else if (k.killer.eql(g.player)) h.say("你击杀了 {s}", .{name(g, k.victim)});
                    },
                    .tower => {
                        const what = switch (k.tier) { map.tier_guard => "门牙塔", map.tier_high => "高地塔", else => "防御塔" };
                        h.push(name(g, k.killer), what, 1 - k.team);
                        h.say("{s}{s}被摧毁", .{ if (k.team == h.side) "我方" else "敌方", what });
                    },
                    .barracks => {
                        h.push(name(g, k.killer), "坯窑", 1 - k.team);
                        h.say("{s}坯窑熄火，{s}炮车强化", .{ if (k.team == h.side) "我方" else "敌方", if (k.team == h.side) "敌方" else "我方" });
                    },
                    else => {},
                }
            },
        };
        g.events.clearRetainingCapacity();
    }

    fn name(g: *Game, e: Entity) []const u8 {
        if (g.w.get(e, .hero)) |x| return data.hero(x.kind).name;
        if (g.w.get(e, .unit)) |u| return if (u.kind == .tower) "防御塔" else "小兵";
        return "小兵";
    }

    fn float(h: *Hud, kind: FloatKind, p: Vec2, h0: f32, col: ui.Color, size: f32, comptime fmt: []const u8, args: anytype) void {
        if (h.nf == h.floats.len) {
            std.mem.copyForwards(Float, h.floats[0 .. h.nf - 1], h.floats[1..h.nf]);
            h.nf -= 1;
        }
        const f = &h.floats[h.nf];
        const s = std.fmt.bufPrint(&f.txt, fmt, args) catch return;
        f.kind = kind; f.len = @intCast(s.len); f.p = p; f.h0 = h0; f.t = 0; f.col = col; f.size = size;
        f.vx = (@as(f32, @floatFromInt(h.nf * 37 % 11)) - 5.0) / 5.0 * (if (kind == .gold) @as(f32, 10) else 34);
        h.nf += 1;
    }

    fn push(h: *Hud, a: []const u8, b: []const u8, team: u8) void {
        if (h.nfeed == h.feed.len) {
            std.mem.copyForwards(Feed, h.feed[0 .. h.nfeed - 1], h.feed[1..h.nfeed]);
            h.nfeed -= 1;
        }
        const f = &h.feed[h.nfeed];
        f.* = .{ .t = 0, .killer = undefined, .kl = @intCast(a.len), .victim = undefined, .vl = @intCast(b.len), .team = team };
        @memcpy(f.killer[0..a.len], a);
        @memcpy(f.victim[0..b.len], b);
        h.nfeed += 1;
    }

    pub fn say(h: *Hud, comptime fmt: []const u8, args: anytype) void {
        const s = std.fmt.bufPrint(&h.banner, fmt, args) catch return;
        h.banner_len = s.len;
        h.banner_t = 2.5;
    }

    pub fn draw(h: *Hud, u: *Ui, g: *Game, cam: anytype, alpha: f32, dt: f32) void {
        h.clock += dt;
        h.shop_state.tick(dt);
        h.bars(u, g, cam, alpha, dt);
        h.drawFloats(u, cam, dt);
        h.topBar(u, g);
        h.drawFeed(u, dt);
        h.minimap(u, g, cam, dt);
        h.bottom(u, g);
        if (h.shop_open) shop_ui.draw(&h.shop_state, &h.shop_open, u, g);
        if (h.scoreboard) board(u, g, 130, h.side);
        const hero = g.w.get(g.player, .hero).?;
        if (!g.w.get(g.player, .unit).?.alive and g.winner == null) {
            u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, shadeBg(0.45));
            u.shadowed(u.w / 2, 200, 30, .center, white, "复活倒计时 {d:.0}", .{@ceil(hero.respawn)});
            if (!h.watching) u.shadowed(u.w / 2, 235, 15, .center, dim, if (is_ios) "死亡期间可点击「商店」购买装备" else "死亡期间可以按 P 购买装备", .{});
        }
        if (h.banner_t > 0) {
            h.banner_t -= dt;
            u.shadowed(u.w / 2, 120, 24, .center, ui.rgba(style.ui.sprout, @min(1, h.banner_t * 2)), "{s}", .{h.banner[0..h.banner_len]});
        }
        if (g.winner != null) stats_ui.draw(&h.stats, u, g, h.side);
    }

    // ---------------------------------------------------------- world space

    fn bars(h: *Hud, u: *Ui, g: *Game, cam: anytype, alpha: f32, dt: f32) void {
        h.store.begin();
        var q = g.w.query(&.{ .unit, .health, .pos });
        while (q.next()) |r| {
            const un = r.get(.unit);
            const hp = r.get(.health);
            const ps = r.get(.pos);
            const height: f32 = switch (un.kind) {
                .hero => if (g.w.get(r.e, .hero)) |hk| @import("anim.zig").heroTop(hk.kind) + 0.25 else 3.0,
                .tower => 6.4,
                .core => 6.2,
                .barracks => 4.4,
                .siege => 1.8,
                else => 1.6,
            };
            const sp_opt = cam.project(ps.prev.lerp(ps.p, alpha), height, u.w, u.h);
            const on = if (sp_opt) |sp| sp.x >= -80 and sp.x <= u.w + 80 and sp.y >= -40 and sp.y <= u.h + 40 else false;
            const sl = h.store.slot(r.e);
            sl.live(un.alive, un.alive and on and (view.reveal or g.seen(r.e, h.side)), dt);
            if (!un.alive) continue;

            // Gauges step every frame, on screen or not, so they are current when a unit comes back.
            const hero = g.w.get(r.e, .hero);
            const total = @max(hp.max, hp.hp + hp.shield);
            sl.hp.step(hp.hp / (if (hero != null) total else hp.max), dt);
            sl.shield.step(hp.shield / total, dt);
            if (hero) |hr| {
                const st = g.w.get(r.e, .stats);
                sl.mp.step(hr.mp / @max(1, if (st) |s| s.mp else 1), dt);
                // Level up: the xp bar fills, then starts again from empty.
                if (hr.level != sl.level) {
                    if (sl.level != 0) sl.wrap = bar.wrap_s;
                    sl.level = hr.level;
                }
                var xt: f32 = if (hr.level >= data.max_level) 1 else hr.xp / data.xpForNext(hr.level);
                if (sl.wrap > 0) {
                    sl.wrap -= dt;
                    xt = 1;
                    if (sl.wrap <= 0) sl.xp.reset(0);
                }
                sl.xp.step(xt, dt);
            }

            const sp = sp_opt orelse continue;
            if (sl.vis < 0.01) continue;
            const mine = r.e.eql(g.player);
            const col: ui.Color = if (mine) green else ui.rgba(view.teamColor(un.team, h.side), 1);
            // Our hero in brush turns translucent with its patch, the same ease as the grass.
            const fade: f32 = if (hero != null) view.heroFade(un.team, h.side, un.brush) else 0;
            const a = sl.vis * (1 - fade);
            const px_s = 1.0 / u.k;
            if (hero) |hr| {
                const w = u.snap(84);
                const x = u.snap(sp.x - w / 2 + 8 + bar.shake(&sl.hp, h.clock));
                const y = u.snap(sp.y - 22);
                const bw = @max(px_s, u.snap(1.2));
                // Snap every bar edge and tick to framebuffer pixels so thin lines never shimmer while moving.
                u.round(.{ .x = x - u.snap(26), .y = y - u.snap(4), .w = u.snap(20), .h = u.snap(19) }, 3, ui.rgba(style.ui.panel, style.ui.panel_a * a), ui.rgba(style.ui.bark_hi, a), bw);
                u.rect(.{ .x = x - u.snap(23), .y = y + u.snap(12), .w = u.snap(14), .h = @max(px_s, u.snap(1.5)) }, .{ col[0], col[1], col[2], a });
                u.print(x - u.snap(16), y + u.snap(5.5), 11, .center, ui.rgba(style.ui.text, a), "{d}", .{hr.level});
                u.round(.{ .x = x - u.snap(4), .y = y - u.snap(4), .w = w + u.snap(8), .h = u.snap(19) }, 3, ui.rgba(style.ui.panel, style.ui.panel_a * a), ui.rgba(style.ui.bark, a), bw);
                u.rect(.{ .x = x - u.snap(2), .y = y - u.snap(3), .w = w + u.snap(4), .h = px_s }, ui.rgba(style.ui.bark_hi, 0.75 * a));
                const hb: Rect = .{ .x = x - px_s, .y = y - px_s, .w = w + 2 * px_s, .h = u.snap(8) };
                bar.meter(u, hb, &sl.hp, col, a, hp.hp < 0.25 * total, .head, total);
                sl.bar_r = hb;
                // Shield: its own band on top of the hp fill, hatched.
                if (sl.shield.cur > 0.001) {
                    const sx = x + u.snap(w * sl.hp.cur);
                    const sw = u.snap(w * sl.shield.cur);
                    bar.shield(u, .{ .x = sx, .y = y, .w = sw, .h = u.snap(6) }, a, false);
                }
                bar.meter(u, .{ .x = x - px_s, .y = y + u.snap(8), .w = w + 2 * px_s, .h = u.snap(4) }, &sl.mp, blue, a, false, .head, 0);
                if (hr.recall > 0) u.shadowed(u.snap(sp.x), y - u.snap(14), 12, .center, ui.rgba(style.moon, a), "回城 {d:.1}", .{game.recall_time - hr.recall});
            } else {
                const w = u.snap(switch (un.kind) { .tower, .core, .barracks => 110, .siege => 52, else => 40 });
                const hh = u.snap(if (w > 100) 9 else 5);
                const dimmed = if (g.w.get(r.e, .tower)) |t| !t.vulnerable else false;
                const br: Rect = .{ .x = u.snap(sp.x - w / 2 + bar.shake(&sl.hp, h.clock)), .y = u.snap(sp.y), .w = w, .h = hh };
                bar.meter(u, br, &sl.hp, if (dimmed) ui.rgba(style.slate, a) else .{ col[0], col[1], col[2], a }, a, hp.hp < 0.25 * hp.max, .head, hp.max);
                sl.bar_r = br;
            }
        }
        h.store.finish(dt);
        // Units that died this frame or earlier shrink into grey in their last place.
        for (&h.store.slots) |*sl| {
            if (sl.e.isNone() or sl.alive or sl.dying < 0 or sl.dying >= bar.death_s) continue;
            bar.dying(u, sl);
        }
    }

    fn drawFloats(h: *Hud, u: *Ui, cam: anytype, dt: f32) void {
        var n: usize = 0;
        for (0..h.nf) |i| {
            var f = h.floats[i];
            f.t += dt;
            const dur: f32 = switch (f.kind) { .gold => 1.05, .crit => 0.85, .dmg => 0.72 };
            if (f.t > dur) continue;
            if (cam.project(f.p, f.h0, u.w, u.h)) |sp| {
                var col = f.col;
                col[3] = @min(1, (dur - f.t) * 3.5);
                if (f.kind == .gold) {
                    const dy = -56 * (1 - std.math.pow(f32, 1 - f.t / dur, 2.2));
                    u.outlinedSmooth(sp.x + f.vx, sp.y + dy, f.size, .center, col, ui.rgba(style.ink, col[3] * 0.96), true, "{s}", .{f.txt[0..f.len]});
                } else {
                    const vy0: f32 = if (f.kind == .crit) -155 else -125;
                    const grav: f32 = if (f.kind == .crit) 480 else 460;
                    u.shadowedSmooth(sp.x + f.vx * f.t, sp.y + vy0 * f.t + 0.5 * grav * f.t * f.t, f.size, .center, col, "{s}", .{f.txt[0..f.len]});
                }
            }
            h.floats[n] = f;
            n += 1;
        }
        h.nf = n;
    }

    // -------------------------------------------------------------- overlays

    fn topBar(h: *Hud, u: *Ui, g: *Game) void {
        const cx = u.w / 2;
        const bx = u.w - 156 - u.safe_right;
        const ty = 6 + u.safe_top;
        const bar_r: Rect = .{ .x = bx - 150, .y = ty, .w = 300, .h = 40 };
        u.panel(bar_r);
        if (is_ios and u.button(bar_r)) h.scoreboard = !h.scoreboard;
        const t: u32 = @intFromFloat(g.time);
        u.print(bx, ty + 20, 18, .center, white, "{d:0>2}:{d:0>2}", .{ t / 60, t % 60 });
        u.print(bx - 60, ty + 20, 22, .center, ui.rgba(view.ally, 1), "{d}", .{g.team_kills[h.side]});
        u.print(bx + 60, ty + 20, 22, .center, ui.rgba(view.enemy, 1), "{d}", .{g.team_kills[1 - h.side]});
        u.icon(.{ .x = bx - 142, .y = ty + 12, .w = 16, .h = 16 }, 3, icons.hud_tower, view.ally, 1, rim_lo);
        u.print(bx - 121, ty + 20, 13, .left, dim, "{d}", .{g.towers_lost[1]});
        u.icon(.{ .x = bx + 126, .y = ty + 12, .w = 16, .h = 16 }, 3, icons.hud_tower, view.enemy, 1, rim_lo);
        u.print(bx + 121, ty + 20, 13, .right, dim, "{d}", .{g.towers_lost[0]});
        stats_ui.drawTopObjectives(u, g, bar_r, h.side);
        if (g.w.get(g.player, .hero)) |hero| {
            const cs_r: Rect = .{ .x = bar_r.x - 62, .y = ty, .w = 56, .h = 40 };
            u.panel(cs_r);
            u.icon(.{ .x = cs_r.x + 10, .y = ty + 13, .w = 14, .h = 14 }, 3, icons.hud_cs, style.ui.dim, 1, rim_lo);
            u.print(cs_r.x + 28, ty + 20, 13, .left, dim, "{d}", .{hero.cs});
        }
        if (is_ios) {
            u.shadowed(bar_r.x - 10, ty + 20, 11, .right, dim, "{d:.0} FPS", .{h.fps});
            if (g.time < game.first_wave and !g.sandbox) u.shadowed(cx, ty + 60, 15, .center, white, "{d:.0} 秒后出兵 · 左手移动，右手施法/普攻", .{@ceil(game.first_wave - g.time)});
        } else {
            u.shadowed(8, 12, 12, .left, dim, "{d:.0} FPS", .{h.fps});
            if (g.time < game.first_wave and !g.sandbox) u.shadowed(cx, 66, 16, .center, white, "{d:.0} 秒后出兵 · 右键移动/攻击，P 打开商店，⌃+QWER 加点", .{@ceil(game.first_wave - g.time)});
        }
    }

    fn drawFeed(h: *Hud, u: *Ui, dt: f32) void {
        var n: usize = 0;
        const y0: f32 = 54 + u.safe_top;
        for (0..h.nfeed) |i| {
            var f = h.feed[i];
            f.t += dt;
            if (f.t > 7) continue;
            const y = y0 + @as(f32, @floatFromInt(n)) * 28;
            const rx = u.w - u.safe_right;
            u.slab(.{ .x = rx - 278, .y = y, .w = 268, .h = 25 }, 0);
            u.print(rx - 268, y + 12, 13, .left, ui.rgba(view.teamColor(f.team, h.side), 1), "{s}", .{f.killer[0..f.kl]});
            u.print(rx - 144, y + 12, 12, .center, dim, "击破", .{});
            u.print(rx - 20, y + 12, 13, .right, ui.rgba(view.teamColor(1 - f.team, h.side), 1), "{s}", .{f.victim[0..f.vl]});
            h.feed[n] = f;
            n += 1;
        }
        h.nfeed = n;
    }

    pub fn mapRect(u: *const Ui) Rect {
        if (is_ios) return .{ .x = 12 + u.safe_left, .y = 12 + u.safe_top, .w = 176, .h = 176 };
        return .{ .x = u.w - 262 - u.safe_right, .y = u.h - 262 - u.safe_bottom, .w = 248, .h = 248.0 };
    }

    /// World point under `pt` when it is over the minimap.
    pub fn mapPickAt(u: *const Ui, pt: Vec2) ?Vec2 {
        const r = mapRect(u);
        if (!r.has(pt.x, pt.y)) return null;
        const q: Vec2 = .{ .x = (pt.x - r.x) / r.w * map.wf, .y = (1 - (pt.y - r.y) / r.h) * map.hf };
        return if (view.side == 0) q else map.turned(q);
    }

    /// World point under the pointer when it is over the minimap.
    pub fn mapPick(u: *const Ui) ?Vec2 {
        return mapPickAt(u, .{ .x = u.mx, .y = u.my });
    }

    fn minimap(h: *Hud, u: *Ui, g: *Game, cam: anytype, dt: f32) void {
        const r = mapRect(u);
        u.box(.{ .x = r.x - 6, .y = r.y - 6, .w = r.w + 12, .h = r.h + 12 });
        const P = struct {
            fn at(rc: Rect, p: Vec2) Vec2 {
                const q = if (view.side == 0) p else map.turned(p);
                return .{ .x = rc.x + q.x / map.wf * rc.w, .y = rc.y + (1 - q.y / map.hf) * rc.h };
            }
        };
        u.quad(r, @splat(0), @splat(1), .{ if (h.side == 0) 0 else 1, 0, 0, 0 }, .{ 5, 0, 0, 0 });
        // Structures, minions, then heroes on top. Only what the side sees is drawn: each mark eases in and out,
        // and an enemy structure we saw standing stays as a faint ghost until we look again.
        const k_in = 1 - @exp(-dt / 0.10);
        const k_out = 1 - @exp(-dt / 0.16);
        for (0..3) |layer| {
            var q = g.w.query(&.{ .unit, .pos });
            while (q.next()) |row| {
                const un = row.get(.unit);
                const l: usize = switch (un.kind) {
                    .tower, .core, .barracks => 0,
                    .hero => 2,
                    else => 1,
                };
                if (l != layer) continue;
                const seen = view.reveal or g.seen(row.e, h.side);
                const mk = &h.marks[row.e.index];
                if (seen) {
                    mk.known = true;
                    mk.alive = un.alive;
                }
                const ghost = l == 0 and mk.known and mk.alive;
                const target: f32 = if (seen) @floatFromInt(@intFromBool(un.alive)) else if (ghost) 0.4 else 0;
                mk.a += (target - mk.a) * (if (target > mk.a) k_in else k_out);
                if (mk.a < 0.02) continue;
                const a = mk.a;
                const p0 = P.at(r, row.get(.pos).p);
                const s: f32 = switch (un.kind) {
                    .core => 12,
                    .tower, .barracks => 8,
                    .hero => 13,
                    else => 4,
                };
                const pad: f32 = if (g.w.get(row.e, .hero) != null) 9 else s * 0.5;
                const p: Vec2 = .{
                    .x = std.math.clamp(p0.x, r.x + pad, r.x + r.w - pad),
                    .y = std.math.clamp(p0.y, r.y + pad, r.y + r.h - pad),
                };
                const c: ui.Color = ui.rgba(view.teamColor(un.team, h.side), a);
                const rc: Rect = .{ .x = p.x - s / 2, .y = p.y - s / 2, .w = s, .h = s };
                if (g.w.get(row.e, .hero)) |hero| {
                    u.icon(.{ .x = p.x - 9, .y = p.y - 9, .w = 18, .h = 18 }, 9, icons.hero(hero.kind), data.hero(hero.kind).color, 1, if (row.e.eql(g.player)) white else c);
                } else u.round(rc, if (un.kind == .tower) 1 else s / 2, c, ui.rgba(style.ink, a), if (l == 0) 1 else 0);
            }
        }
        stats_ui.drawMinimapExtras(u, g, r, h.side);
        const p = P.at(r, cam.at);
        const vw = cam.zoom * 1.25 * map.unit_per_m / map.wf * r.w;
        const vh = cam.zoom * 0.9 * map.unit_per_m / map.hf * r.h;
        const x0 = @max(p.x - vw / 2, r.x);
        const y0 = @max(p.y - vh / 2, r.y);
        u.round(.{ .x = x0, .y = y0, .w = @min(vw, r.x + r.w - x0), .h = @min(vh, r.y + r.h - y0) }, 1, @splat(0), ui.rgba(style.porcelain, 0.8), 1);
    }

    // ---------------------------------------------------------- bottom panel

    fn bottom(h: *Hud, u: *Ui, g: *Game) void {
        if (is_ios) return;
        const e = g.player;
        const hero = g.w.get(e, .hero).?;
        const d = data.hero(hero.kind);
        const hp = g.w.get(e, .health).?;
        const st = g.w.get(e, .stats).?;
        const x = u.w / 2 - 322;
        const y = u.h - 112;
        u.panel(.{ .x = x, .y = y, .w = 644, .h = 108 });
        u.sprig(.{ .x = x - 4, .y = y - 30, .w = 190, .h = 46 });

        // Portrait + level + xp.
        u.icon(.{ .x = x + 10, .y = y + 10, .w = 74, .h = 74 }, 37, icons.hero(hero.kind), d.color, 1, rim);
        u.round(.{ .x = x + 62, .y = y + 62, .w = 26, .h = 22 }, 3, slot_bg, rim, 1.2);
        u.print(x + 75, y + 73, 14, .center, white, "{d}", .{hero.level});
        bar.meter(u, .{ .x = x + 10, .y = y + 92, .w = 78, .h = 7 }, &h.store.slot(g.player).xp, ui.rgba(style.ui.xp, 1), 1, false, .xp, 0);

        // Stat column.
        // Each stat is an icon tile; the name shows while hovered.
        const rows = [_]struct { ic: u8, hue: [3]f32, n: []const u8, v: f32, pct: bool }{
            .{ .ic = icons.stat_attack, .hue = style.ui.physical, .n = "攻击", .v = st.ad, .pct = false },
            .{ .ic = icons.stat_power, .hue = style.ui.magic, .n = "法强", .v = st.ap, .pct = false },
            .{ .ic = icons.stat_armor, .hue = style.ui.hp, .n = "护甲", .v = st.armor, .pct = false },
            .{ .ic = icons.stat_resist, .hue = style.ui.mp, .n = "魔抗", .v = st.mr, .pct = false },
            .{ .ic = icons.stat_aspeed, .hue = style.ui.xp, .n = "攻速", .v = 1 / st.attackPeriod(), .pct = false },
            .{ .ic = icons.stat_crit, .hue = style.ui.bad, .n = "暴击", .v = st.crit * 100, .pct = true },
            .{ .ic = icons.stat_speed, .hue = style.ui.good, .n = "移速", .v = st.ms, .pct = false },
            .{ .ic = icons.stat_haste, .hue = style.ui.sprout, .n = "急速", .v = st.haste, .pct = false },
        };
        for (rows, 0..) |row, i| {
            const cx = x + 98 + @as(f32, @floatFromInt(i % 2)) * 58;
            const cy = y + 19 + @as(f32, @floatFromInt(i / 2)) * 23;
            const ir: Rect = .{ .x = cx, .y = cy - 9, .w = 18, .h = 18 };
            u.icon(ir, 3, row.ic, row.hue, 1, rim_lo);
            if (row.pct) u.print(cx + 25, cy, 12, .left, white, "{d:.0}%", .{row.v}) else if (row.v < 10) u.print(cx + 25, cy, 12, .left, white, "{d:.1}", .{row.v}) else u.print(cx + 25, cy, 12, .left, white, "{d:.0}", .{row.v});
            if (u.hover(ir)) {
                const tr: Rect = .{ .x = cx - 4, .y = cy - 30, .w = u.textWidth(13, row.n) + 20, .h = 22 };
                u.slab(tr, 0);
                u.label(tr.x + 10, tr.y + 4, 13, .left, white, row.n);
            }
        }

        // Passive.
        const pr: Rect = .{ .x = x + 220, .y = y + 25, .w = 36, .h = 36 };
        const p_frac = hud_kits.passiveFrac(hero, hp.max);
        u.icon(pr, 4, icons.hero(hero.kind), d.color, if (p_frac > 0) 1 else 0.65, if (p_frac > 0) ui.rgba(d.color, 1) else rim_lo);
        hud_kits.passiveBadge(u, hero, pr, white);
        u.bar(.{ .x = pr.x + 2, .y = pr.y + pr.h - 4, .w = pr.w - 4, .h = 3 }, p_frac, ui.rgba(d.color, 1));
        const p_tip = u.hover(pr);

        // Abilities.
        const keys = [_][]const u8{ "Q", "W", "E", "R" };
        var tip: ?usize = null;
        for (0..4) |i| {
            const a = &d.abilities[i];
            const s: f32 = if (i == 3) 50 else 44; // the ultimate is one size up
            const r: Rect = .{ .x = x + 262 + @as(f32, @floatFromInt(i)) * 48 + @as(f32, if (i == 3) 2 else 0), .y = y + 61 - s, .w = s, .h = s };
            const rank = hero.rank[i];
            const can = game.abilities.ready(hero, @intCast(i));
            const lv = game.abilities.canLevel(hero, @intCast(i));
            const lit: f32 = if (rank == 0) 0.12 else if (can) 1 else 0.45;
            u.icon(r, 4, icons.ability(a.style), a.color, lit, if (can) leaf_c else rim_lo);
            if (hero.cd[i] > 0) {
                u.sweep(r, 4, hero.cd[i] / hero.cd_max[i]);
                if (hero.cd[i] < 10) u.shadowed(r.x + s / 2, r.y + s / 2, 20, .center, white, "{d:.1}", .{hero.cd[i]}) else u.shadowed(r.x + s / 2, r.y + s / 2, 20, .center, white, "{d:.0}", .{hero.cd[i]});
            }
            u.shadowed(r.x + 4, r.y + 8, 11, .left, white, "{s}", .{keys[i]});
            for (0..game.abilities.maxRank(@intCast(i))) |j| {
                u.rect(.{ .x = r.x + 4 + @as(f32, @floatFromInt(j)) * 8.2, .y = r.y + s - 5, .w = 6, .h = 3 }, if (j < rank) leaf_c else slot_bg);
            }
            if (lv) {
                const b: Rect = .{ .x = r.x + s / 2 - 12, .y = y - 24, .w = 24, .h = 20 };
                u.round(b, 3, leaf_c, white, 1);
                u.label(b.x + 12, b.y + 10, 16, .center, ink, "+");
                if (u.button(b)) g.command(e, .{ .level = @intCast(i) });
            }
            if (u.hover(r)) tip = i;
        }
        const br: Rect = .{ .x = x + 464, .y = y + 25, .w = 36, .h = 36 };
        u.icon(br, 4, icons.blink, style.ui.sprout, if (hero.blink_cd > 0) 0.3 else 1, rim_lo);
        if (hero.blink_cd > 0) {
            u.sweep(br, 4, hero.blink_cd / 180);
            u.shadowed(br.x + 18, br.y + 18, 14, .center, white, "{d:.0}", .{hero.blink_cd});
        }
        u.shadowed(br.x + 3, br.y + 5, 9, .left, white, "D", .{});
        stats_ui.drawTrinket(u, hero, x, y);

        kitStrip(u, hero, hp.max, d.color, .{ .x = x + 516, .y = y + 84, .w = 114, .h = 4 });

        // Health / mana.
        const hb: Rect = .{ .x = x + 220, .y = y + 64, .w = 280, .h = 18 };
        const hp_g = &h.store.slot(g.player).hp;
        bar.meter(u, hb, hp_g, green, 1, hp.hp < 0.25 * hp.max, .hp, hp.max);
        if (hp.shield > 0) {
            // Shield sits on the end of the hp fill, as much as the bar has room for.
            const sx = hb.x + hb.w * std.math.clamp(hp_g.cur, 0, 1);
            const sw = @min(hb.w * hp.shield / hp.max, hb.x + hb.w - sx);
            if (sw > 0.5) bar.shield(u, .{ .x = sx, .y = hb.y, .w = sw, .h = hb.h }, 1, true);
        }
        if (hp.shield > 0) u.print(hb.x + hb.w - 6, hb.y + 9, 11, .right, white, "+{d:.0}", .{hp.shield});
        u.shadowed(hb.x + hb.w / 2, hb.y + 9, 12, .center, white, "{d:.0} / {d:.0}", .{ hp.hp, hp.max });
        const mb: Rect = .{ .x = x + 220, .y = y + 84, .w = 280, .h = 15 };
        bar.meter(u, mb, &h.store.slot(g.player).mp, blue, 1, false, .mp, 0);
        if (st.mp > 0) u.shadowed(mb.x + mb.w / 2, mb.y + 7.5, 11, .center, white, "{d:.0} / {d:.0}", .{ hero.mp, st.mp }) else u.shadowed(mb.x + mb.w / 2, mb.y + 7.5, 11, .center, white, "无消耗", .{});

        // Inventory + gold.
        const buffs = g.w.get(e, .buffs).?;
        var item_tip: ?data.ItemId = null;
        var item_tip_r: Rect = .{ .x = 0, .y = 0, .w = 0, .h = 0 };
        for (hero.items, 0..) |id, i| {
            const r: Rect = .{ .x = x + 514 + @as(f32, @floatFromInt(i % 3)) * 40, .y = y + 8 + @as(f32, @floatFromInt(i / 3)) * 38, .w = 36, .h = 34 };
            shop_ui.icon(u, r, id);
            const icd = game.items.slotCooldown(hero, i);
            if (icd.cd > 0) {
                u.sweep(r, 3, icd.cd / icd.max);
                u.shadowed(r.x + r.w / 2, r.y + r.h / 2, 11, .center, white, "{d:.0}", .{@ceil(icd.cd)});
            }
            const armed = ((id == .trinity_force or id == .sheen) and hero.item.spellblade_t > 0) or (id == .heartsteel and hero.item.heartsteel_charge >= 3.0);
            if (armed or (id == .potion and buffs.has(.regen))) u.round(r, 3, @splat(0), if (armed) gold_c else good, 1.5);
            if (data.item(id).active != .none) u.shadowed(r.x + 3, r.y + 6, 9, .left, leaf_c, "{d}", .{i + 1});
            if (id != .none and u.hover(r)) {
                item_tip = id;
                item_tip_r = r;
                if (u.rclicked) {
                    if (game.shop.canShop(g, e)) g.command(e, .{ .sell = @intCast(i) });
                } else if (u.clicked) {
                    if (h.shop_open) h.shop_state.select(id, true) else g.command(e, .{ .use_item = @intCast(i) });
                }
            }
        }
        const gb: Rect = .{ .x = x + 514, .y = y + 87, .w = 116, .h = 18 };
        if (u.hover(gb)) u.round(gb, 3, ui.rgba(style.ui.panel, 0.5), ui.rgba(style.ui.honey, 0.8), 1);
        u.icon(.{ .x = x + 544, .y = y + 89, .w = 14, .h = 14 }, 3, icons.hud_gold, style.ui.honey, 1, rim_lo);
        u.print(x + 562, y + 96, 14, .left, gold_c, "{d:.0}", .{@floor(hero.gold)});
        if (u.button(gb)) h.shop_open = !h.shop_open;

        if (tip) |i| {
            const a = &d.abilities[i];
            const rank = @max(1, hero.rank[i]);
            const w = @max(300, u.textWidth(13, a.desc) + 24);
            const r: Rect = .{ .x = u.w / 2 - w / 2, .y = y - 100, .w = w, .h = 88 };
            u.panel(r);
            u.print(r.x + 12, r.y + 18, 16, .left, leaf_c, "{s}", .{a.name});
            u.print(r.x + w - 12, r.y + 18, 12, .right, dim, "{d:.0} 法力 · {d:.1} 秒", .{ a.mana, a.cooldown(rank, st.*) });
            u.label(r.x + 12, r.y + 42, 13, .left, white, a.desc);
            const dmg = a.damage(rank, st.*);
            if (dmg > 0 and a.kind != .self_buff) u.print(r.x + 12, r.y + 66, 13, .left, dmgColor(a.dtype), "当前伤害 {d:.0}{s}", .{ dmg, if (a.ticks > 1) "（每段）" else "" }) else u.label(r.x + 12, r.y + 66, 13, .left, dim, "按下施放，Ctrl+键升级");
        } else if (p_tip) {
            const w = @max(320, u.textWidth(13, d.passive[1]) + 24);
            const r: Rect = .{ .x = u.w / 2 - w / 2, .y = y - 100, .w = w, .h = 88 };
            u.panel(r);
            u.print(r.x + 12, r.y + 18, 16, .left, ui.rgba(d.color, 1), "{s}", .{d.passive[0]});
            u.label(r.x + w - 12, r.y + 18, 12, .right, dim, "被动");
            u.label(r.x + 12, r.y + 42, 13, .left, white, d.passive[1]);
            hud_kits.passiveTip(u, hero, hp.max, ui.rgba(d.color, 1), r.x + 12, r.y + 66);
        } else if (item_tip) |id| shop_ui.itemTip(u, id, hero.items, item_tip_r.x - 100, y - 8, .inv, game.shop.canShop(g, e), hero.gold, true);
    }

    /// The signature resource, always in the hero's hue.
    fn kitStrip(u: *Ui, h: anytype, max_hp: f32, hue: [3]f32, r: Rect) void {
        u.bar(.{ .x = r.x, .y = r.y - 1, .w = r.w, .h = 6 }, hud_kits.stripFrac(h, max_hp), ui.rgba(hue, 1));
    }

    fn board(u: *Ui, g: *Game, top: f32, side: u8) void {
        const w: f32 = 720;
        const x = u.w / 2 - w / 2;
        u.panel(.{ .x = x, .y = top, .w = w, .h = 524 });
        var tip_id: data.ItemId = .none;
        var tip_x: f32 = 0;
        var tip_y: f32 = 0;
        for (0..2) |t| {
            const y0 = top + 16 + @as(f32, @floatFromInt(t ^ side)) * 252;
            u.label(x + 20, y0 + 8, 15, .left, ui.rgba(view.teamColor(@intCast(t), side), 1), if (t == side) "我方" else "敌方");
            for ([_][]const u8{ "等级", "K / D / A", "补刀", "总经济", "装备" }, [_]f32{ 180, 250, 340, 405, 475 }) |s, dx| u.label(x + dx, y0 + 8, 12, .left, dim, s);
            var row: f32 = 0;
            for (g.heroes[t], 0..) |e, i| {
                if (g.absent[t][i]) continue;
                defer row += 1;
                const h = g.w.get(e, .hero).?;
                const d = data.hero(h.kind);
                const y = y0 + 22 + row * 44;
                u.round(.{ .x = x + 12, .y = y, .w = w - 24, .h = 40 }, 3, if (e.eql(g.player)) ui.rgba(style.ui.moss, 0.22) else ui.rgba(style.ui.slot, 0.45), @splat(0), 0);
                u.icon(.{ .x = x + 17, .y = y + 4, .w = 32, .h = 32 }, 16, icons.hero(h.kind), d.color, 1, ui.rgba(view.teamColor(@intCast(t), side), 1));
                u.label(x + 58, y + 20, 14, .left, white, d.name);
                u.print(x + 186, y + 20, 14, .left, white, "{d}", .{h.level});
                u.print(x + 250, y + 20, 14, .left, white, "{d} / {d} / {d}", .{ h.kills, h.deaths, h.assists });
                u.print(x + 342, y + 20, 14, .left, white, "{d}", .{h.cs});
                u.print(x + 405, y + 20, 14, .left, gold_c, "{d:.0}", .{h.total_gold});
                for (h.items, 0..) |id, j| {
                    const ir: Rect = .{ .x = x + 475 + @as(f32, @floatFromInt(j)) * 38, .y = y + 4, .w = 34, .h = 32 };
                    shop_ui.icon(u, ir, id);
                    if (id != .none and u.hover(ir)) {
                        tip_id = id;
                        tip_x = ir.x - 100;
                        tip_y = ir.y - 6;
                    }
                }
            }
        }
        if (tip_id != .none) shop_ui.itemTip(u, tip_id, @splat(.none), tip_x, tip_y, .board, false, 0, true);
    }
};

var ios_skill_tip: ?usize = null;

/// Returns the chosen hero, if any was clicked. `hovered` receives the card under the pointer.
pub fn heroSelect(u: *Ui, hovered: *?usize, offset: *usize) ?data.HeroKind {
    hovered.* = null;
    u.shadowed(u.w / 2, 46 + u.safe_top, 40, .center, white, "月 境", .{});
    u.shadowed(u.w / 2, 84 + u.safe_top, 13, .center, dim, if (is_ios) "点技能看详情 · 点卡片出战" else "择一侠客，踏月应战 · 滑过名片预览 · 点击出战", .{});
    var picked: ?data.HeroKind = null;
    const card_y = 522 - u.safe_bottom * 0.7;
    const kinds = std.enums.values(data.HeroKind);
    offset.* = @min(offset.*, kinds.len - 3);
    if (hud_kits.heroSelectExtra(u, hovered, offset, card_y, white, leaf_c, rim)) |ek| picked = ek;
    const blocked = u.captured;
    for (kinds[offset.* .. offset.* + 3], 0..) |k, i| {
        const hi = offset.* + i;
        const d = data.hero(k);
        const cx = u.w / 2 + view.slotOffset(i) * 388;
        const hit: Rect = .{ .x = cx - 180, .y = 100 + u.safe_top, .w = 360, .h = (card_y + 188) - (100 + u.safe_top) };
        const hov = !blocked and u.hover(hit);
        if (hov) hovered.* = hi;
        const r: Rect = .{ .x = cx - 176, .y = card_y, .w = 352, .h = 188 };
        u.panel(r);
        if (hov) u.slab(r, 1);
        u.icon(.{ .x = r.x + 12, .y = r.y + 10, .w = 40, .h = 40 }, 20, icons.hero(k), d.color, 1, rim);
        u.label(r.x + 62, r.y + 23, 20, .left, white, d.name);
        u.label(r.x + 62, r.y + 42, 12, .left, ui.rgba(d.color, 1), d.title);
        u.label(r.x + r.w - 14, r.y + 23, 12, .right, dim, d.role);
        u.print(r.x + 14, r.y + 70, 12, .left, leaf_c, "{s}", .{d.passive[0]});
        wrap(u, r.x + 48, r.y + 70, 12, r.w - 62, d.passive[1]);
        var skill_tapped = false;
        for (d.abilities, 0..) |a, j| {
            const bx = r.x + 14 + @as(f32, @floatFromInt(j)) * 84;
            const b: Rect = .{ .x = bx, .y = r.y + 94, .w = 44, .h = 44 };
            const sel_sk = is_ios and ios_skill_tip == j;
            u.icon(b, 4, icons.ability(a.style), d.color, 1, if (sel_sk) leaf_c else rim_lo);
            u.print(bx + 50, r.y + 106, 12, .left, leaf_c, "{c}", .{"QWER"[j]});
            u.label(bx + 50, r.y + 124, 12, .left, white, a.name);
            if (is_ios and u.button(.{ .x = bx, .y = r.y + 94, .w = 80, .h = 44 })) {
                ios_skill_tip = if (ios_skill_tip == j) null else j;
                skill_tapped = true;
            }
        }
        var tip: ?usize = if (is_ios) ios_skill_tip else null;
        if (!is_ios) for (0..4) |j| if (u.hover(.{ .x = r.x + 14 + @as(f32, @floatFromInt(j)) * 84, .y = r.y + 94, .w = 80, .h = 44 })) {
            tip = j;
        };
        wrap(u, r.x + 14, r.y + 158, 12, r.w - 28, if (tip) |j| d.abilities[j].desc else d.lore);
        if (!skill_tapped and !blocked and u.button(hit)) picked = k;
    }
    return picked;
}

/// Two-line greedy wrap for CJK text.
fn wrap(u: *Ui, x: f32, y0: f32, size: f32, w: f32, str: []const u8) void {
    var y = y0;
    var start: usize = 0;
    var i: usize = 0;
    while (i < str.len) {
        const n = std.unicode.utf8ByteSequenceLength(str[i]) catch 1;
        if (u.textWidth(size, str[start .. i + n]) > w) {
            u.label(x, y, size, .left, dim, str[start..i]);
            y += size * 1.45;
            start = i;
        }
        i += n;
    }
    u.label(x, y, size, .left, dim, str[start..]);
}
