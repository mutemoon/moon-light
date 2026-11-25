//! In-match HUD, shop, scoreboard, hero select.
const std = @import("std");
const math = @import("math.zig");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const ui = @import("ui.zig");
const data = game.data;
const map = game.map;
const Vec2 = math.Vec2;
const Ui = ui.Ui;
const Rect = ui.Rect;
const Game = game.Game;
const Entity = game.Entity;

const style = @import("style.zig");
const update_mod = @import("update.zig");
const icons = @import("icons.zig");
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
    return ui.rgba(switch (d) {
        .physical => style.ui.physical,
        .magic => style.ui.magic,
        .true_damage => style.ui.true_dmg,
    }, 1);
}
fn shadeBg(a: f32) ui.Color {
    return ui.rgba(style.ink, a);
}

const Float = struct { p: Vec2, t: f32, txt: [16]u8, len: u8, col: ui.Color, size: f32, dx: f32 };
const Feed = struct { t: f32, killer: [32]u8, kl: u8, victim: [32]u8, vl: u8, team: u8 }; // team that scored

pub const Hud = struct {
    shop_open: bool = false,
    scoreboard: bool = false,
    floats: [96]Float = undefined,
    nf: usize = 0,
    feed: [6]Feed = undefined,
    nfeed: usize = 0,
    banner: [48]u8 = undefined,
    banner_len: usize = 0,
    banner_t: f32 = 0,
    fps: f32 = 0,

    pub fn consume(h: *Hud, g: *Game) void {
        for (g.events.items) |ev| switch (ev) {
            .damage => |d| {
                // Only numbers the player cares about.
                if (!d.src.eql(g.player) and !d.dst.eql(g.player)) continue;
                const col = if (d.dst.eql(g.player)) bad else dmgColor(d.dtype);
                h.float(d.p, col, if (d.crit) 24 else 16, "{d:.0}{s}", .{ d.amount, if (d.crit) "!" else "" });
            },
            .gold => |x| if (x.hero.eql(g.player)) h.float(x.p.add(.{ .x = 0, .y = 120 }), gold_c, 15, "+{d:.0}", .{x.amount}),
            .heal, .cast, .release, .cancel, .area, .shot, .kit => {},
            .flash => {},
            .level_up => |x| if (x.hero.eql(g.player)) h.say("升级！按 ⌃+QWER 学习技能", .{}),
            .kill => |k| switch (k.victim_kind) {
                .hero => {
                    h.push(name(g, k.killer), name(g, k.victim), 1 - k.team);
                    if (k.victim.eql(g.player)) h.say("你被击杀了", .{}) else if (k.killer.eql(g.player)) h.say("你击杀了 {s}", .{name(g, k.victim)});
                },
                .tower => {
                    const what = switch (k.tier) {
                        map.tier_guard => "门牙塔",
                        map.tier_high => "高地塔",
                        else => "防御塔",
                    };
                    h.push(name(g, k.killer), what, 1 - k.team);
                    h.say("{s}{s}被摧毁", .{ if (k.team == view.side) "我方" else "敌方", what });
                },
                .barracks => {
                    h.push(name(g, k.killer), "坯窑", 1 - k.team);
                    h.say("{s}坯窑熄火，{s}炮车强化", .{ if (k.team == view.side) "我方" else "敌方", if (k.team == view.side) "敌方" else "我方" });
                },
                else => {},
            },
        };
        g.events.clearRetainingCapacity();
    }

    fn name(g: *Game, e: Entity) []const u8 {
        if (g.w.get(e, .hero)) |x| return data.hero(x.kind).name;
        if (g.w.get(e, .unit)) |u| return if (u.kind == .tower) "防御塔" else "小兵";
        return "小兵";
    }

    fn float(h: *Hud, p: Vec2, col: ui.Color, size: f32, comptime fmt: []const u8, args: anytype) void {
        if (h.nf == h.floats.len) {
            std.mem.copyForwards(Float, h.floats[0 .. h.nf - 1], h.floats[1..h.nf]);
            h.nf -= 1;
        }
        const f = &h.floats[h.nf];
        const s = std.fmt.bufPrint(&f.txt, fmt, args) catch return;
        f.len = @intCast(s.len);
        f.p = p;
        f.t = 0;
        f.col = col;
        f.size = size;
        f.dx = @as(f32, @floatFromInt(h.nf * 37 % 11)) * 4 - 20;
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

    pub fn draw(h: *Hud, u: *Ui, g: *Game, cam: *view.Camera, alpha: f32, dt: f32) void {
        h.bars(u, g, cam, alpha);
        h.drawFloats(u, cam, dt);
        h.topBar(u, g);
        h.drawFeed(u, dt);
        h.minimap(u, g, cam);
        h.bottom(u, g);
        if (h.shop_open) h.shop(u, g);
        if (h.scoreboard) board(u, g, 130);
        const hero = g.w.get(g.player, .hero).?;
        if (!g.w.get(g.player, .unit).?.alive and g.winner == null) {
            u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, shadeBg(0.45));
            u.shadowed(u.w / 2, 200, 30, .center, white, "复活倒计时 {d:.0}", .{@ceil(hero.respawn)});
            u.shadowed(u.w / 2, 235, 15, .center, dim, "死亡期间可以按 P 购买装备", .{});
        }
        if (h.banner_t > 0) {
            h.banner_t -= dt;
            u.shadowed(u.w / 2, 120, 24, .center, ui.rgba(style.ui.sprout, @min(1, h.banner_t * 2)), "{s}", .{h.banner[0..h.banner_len]});
        }
        if (g.winner) |w| {
            u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, shadeBg(0.62));
            u.shadowed(u.w / 2, 95, 54, .center, if (w == view.side) leaf_c else bad, "{s}", .{if (w == view.side) "胜 利" else "失 败"});
            board(u, g, 170);
            u.shadowed(u.w / 2, 560, 18, .center, white, "按 Enter 再来一局", .{});
        }
    }

    // ---------------------------------------------------------- world space

    fn bars(_: *Hud, u: *Ui, g: *Game, cam: *view.Camera, alpha: f32) void {
        var q = g.w.query(&.{ .unit, .health, .pos });
        while (q.next()) |r| {
            const un = r.get(.unit);
            if (!un.alive or !g.seen(r.e, view.side)) continue;
            const hp = r.get(.health);
            const ps = r.get(.pos);
            const height: f32 = switch (un.kind) {
                .hero => 3.0,
                .tower => 6.4,
                .core => 6.2,
                .barracks => 4.4,
                .siege => 1.8,
                else => 1.6,
            };
            const sp = cam.project(ps.prev.lerp(ps.p, alpha), height, u.w, u.h) orelse continue;
            if (sp.x < -80 or sp.x > u.w + 80 or sp.y < -40 or sp.y > u.h + 40) continue;
            const mine = r.e.eql(g.player);
            const col: ui.Color = if (mine) green else ui.rgba(view.teamColor(un.team), 1);
            const total = @max(hp.max, hp.hp + hp.shield);
            if (g.w.get(r.e, .hero)) |h| {
                const w: f32 = 84;
                const x = sp.x - w / 2 + 8;
                const y = sp.y - 8;
                u.round(.{ .x = x - 22, .y = y - 1, .w = 20, .h = 17 }, 3, ink, col, 1);
                u.print(x - 12, y + 7.5, 12, .center, white, "{d}", .{h.level});
                u.bar(.{ .x = x - 1, .y = y - 1, .w = w + 2, .h = 11 }, hp.hp / total, col);
                if (hp.shield > 0) u.rect(.{ .x = x + w * hp.hp / total, .y = y, .w = w * hp.shield / total, .h = 9 }, ui.rgba(style.moon, 0.95));
                // 250-hp ticks
                var t: f32 = 250;
                while (t < total) : (t += 250) u.rect(.{ .x = x + w * t / total, .y = y, .w = 1, .h = if (@mod(t, 1000) == 0) 9 else 5 }, shadeBg(0.7));
                u.bar(.{ .x = x - 1, .y = y + 9, .w = w + 2, .h = 6 }, h.mp / @max(1, (if (g.w.get(r.e, .stats)) |s| s.mp else 1)), blue);
                if (h.recall > 0) u.shadowed(sp.x, y - 12, 12, .center, ui.rgba(style.moon, 1), "回城 {d:.1}", .{game.recall_time - h.recall});
            } else {
                const w: f32 = switch (un.kind) {
                    .tower, .core, .barracks => 110,
                    .siege => 52,
                    else => 40,
                };
                const hh: f32 = if (w > 100) 9 else 5;
                const dimmed = if (g.w.get(r.e, .tower)) |t| !t.vulnerable else false;
                u.bar(.{ .x = sp.x - w / 2, .y = sp.y, .w = w, .h = hh }, hp.hp / hp.max, if (dimmed) ui.rgba(style.slate, 1) else col);
            }
        }
    }

    fn drawFloats(h: *Hud, u: *Ui, cam: *view.Camera, dt: f32) void {
        var n: usize = 0;
        for (0..h.nf) |i| {
            var f = h.floats[i];
            f.t += dt;
            if (f.t > 0.9) continue;
            if (cam.project(f.p, 1.8, u.w, u.h)) |sp| {
                var col = f.col;
                col[3] = @min(1, (0.9 - f.t) * 3);
                u.shadowed(sp.x + f.dx, sp.y - 46 * f.t, f.size, .center, col, "{s}", .{f.txt[0..f.len]});
            }
            h.floats[n] = f;
            n += 1;
        }
        h.nf = n;
    }

    // -------------------------------------------------------------- overlays

    fn topBar(h: *Hud, u: *Ui, g: *Game) void {
        const cx = u.w / 2;
        u.panel(.{ .x = cx - 150, .y = 6, .w = 300, .h = 40 });
        const t: u32 = @intFromFloat(g.time);
        u.print(cx, 26, 18, .center, white, "{d:0>2}:{d:0>2}", .{ t / 60, t % 60 });
        u.print(cx - 60, 26, 22, .center, ui.rgba(view.ally, 1), "{d}", .{g.team_kills[view.side]});
        u.print(cx + 60, 26, 22, .center, ui.rgba(view.enemy, 1), "{d}", .{g.team_kills[1 - view.side]});
        u.print(cx - 140, 26, 13, .left, dim, "塔 {d}", .{g.towers_lost[1]});
        u.print(cx + 140, 26, 13, .right, dim, "塔 {d}", .{g.towers_lost[0]});
        u.shadowed(8, 12, 12, .left, dim, "{d:.0} FPS  {d} 实体", .{ h.fps, g.w.count });
        if (g.time < game.first_wave and !g.sandbox) u.shadowed(cx, 66, 16, .center, white, "{d:.0} 秒后出兵 · 右键移动/攻击，P 打开商店，⌃+QWER 加点", .{@ceil(game.first_wave - g.time)});
    }

    fn drawFeed(h: *Hud, u: *Ui, dt: f32) void {
        var n: usize = 0;
        for (0..h.nfeed) |i| {
            var f = h.feed[i];
            f.t += dt;
            if (f.t > 7) continue;
            const y = 14 + @as(f32, @floatFromInt(n)) * 28;
            u.slab(.{ .x = u.w - 278, .y = y, .w = 268, .h = 25 }, 0);
            u.print(u.w - 268, y + 12, 13, .left, ui.rgba(view.teamColor(f.team), 1), "{s}", .{f.killer[0..f.kl]});
            u.print(u.w - 144, y + 12, 12, .center, dim, "击破", .{});
            u.print(u.w - 20, y + 12, 13, .right, ui.rgba(view.teamColor(1 - f.team), 1), "{s}", .{f.victim[0..f.vl]});
            h.feed[n] = f;
            n += 1;
        }
        h.nfeed = n;
    }

    pub fn mapRect(u: *const Ui) Rect {
        return .{ .x = u.w - 258, .y = u.h - 258, .w = 250, .h = 250.0 };
    }

    /// World point under the pointer when it is over the minimap.
    pub fn mapPick(u: *const Ui) ?Vec2 {
        const r = mapRect(u);
        if (!r.has(u.mx, u.my)) return null;
        const q: Vec2 = .{ .x = (u.mx - r.x) / r.w * map.wf, .y = (1 - (u.my - r.y) / r.h) * map.hf };
        return if (view.side == 0) q else map.turned(q);
    }

    fn minimap(_: *Hud, u: *Ui, g: *Game, cam: *view.Camera) void {
        const r = mapRect(u);
        u.panel(.{ .x = r.x - 4, .y = r.y - 4, .w = r.w + 8, .h = r.h + 8 });
        const P = struct {
            fn at(rc: Rect, p: Vec2) Vec2 {
                const q = if (view.side == 0) p else map.turned(p);
                return .{ .x = rc.x + q.x / map.wf * rc.w, .y = rc.y + (1 - q.y / map.hf) * rc.h };
            }
        };
        u.quad(r, @splat(0), @splat(1), .{ if (view.side == 0) 0 else 1, 0, 0, 0 }, .{ 5, 0, 0, 0 });
        // Structures, minions, then heroes on top.
        for (0..3) |layer| {
            var q = g.w.query(&.{ .unit, .pos });
            while (q.next()) |row| {
                const un = row.get(.unit);
                if (!un.alive or !g.seen(row.e, view.side)) continue;
                const l: usize = switch (un.kind) {
                    .tower, .core, .barracks => 0,
                    .hero => 2,
                    else => 1,
                };
                if (l != layer) continue;
                const p = P.at(r, row.get(.pos).p);
                const s: f32 = switch (un.kind) {
                    .core => 12,
                    .tower, .barracks => 8,
                    .hero => 13,
                    else => 4,
                };
                const c: ui.Color = ui.rgba(view.teamColor(un.team), 1);
                const rc: Rect = .{ .x = p.x - s / 2, .y = p.y - s / 2, .w = s, .h = s };
                if (g.w.get(row.e, .hero)) |h| {
                    u.icon(.{ .x = p.x - 9, .y = p.y - 9, .w = 18, .h = 18 }, 9, icons.hero(h.kind), data.hero(h.kind).color, 1, if (row.e.eql(g.player)) white else c);
                } else u.round(rc, if (un.kind == .tower) 1 else s / 2, c, ink, if (l == 0) 1 else 0);
            }
        }
        const p = P.at(r, cam.at);
        const vw = cam.zoom * 1.25 * map.unit_per_m / map.wf * r.w;
        const vh = cam.zoom * 0.9 * map.unit_per_m / map.hf * r.h;
        const x0 = @max(p.x - vw / 2, r.x);
        const y0 = @max(p.y - vh / 2, r.y);
        u.round(.{ .x = x0, .y = y0, .w = @min(vw, r.x + r.w - x0), .h = @min(vh, r.y + r.h - y0) }, 1, @splat(0), ui.rgba(style.porcelain, 0.8), 1);
    }

    // ---------------------------------------------------------- bottom panel

    fn bottom(h: *Hud, u: *Ui, g: *Game) void {
        const e = g.player;
        const hero = g.w.get(e, .hero).?;
        const d = data.hero(hero.kind);
        const hp = g.w.get(e, .health).?;
        const st = g.w.get(e, .stats).?;
        const x = u.w / 2 - 330;
        const y = u.h - 112;
        u.panel(.{ .x = x, .y = y, .w = 660, .h = 108 });
        u.sprig(.{ .x = x - 4, .y = y - 30, .w = 190, .h = 46 });

        // Portrait + level + xp.
        u.icon(.{ .x = x + 10, .y = y + 10, .w = 74, .h = 74 }, 37, icons.hero(hero.kind), d.color, 1, rim);
        u.round(.{ .x = x + 62, .y = y + 62, .w = 26, .h = 22 }, 3, slot_bg, rim, 1.2);
        u.print(x + 75, y + 73, 14, .center, white, "{d}", .{hero.level});
        u.bar(.{ .x = x + 10, .y = y + 92, .w = 78, .h = 7 }, if (hero.level >= data.max_level) 1 else hero.xp / data.xpForNext(hero.level), ui.rgba(style.ui.xp, 1));

        // Stat column.
        const rows = [_]struct { n: []const u8, v: f32, pct: bool }{
            .{ .n = "攻击", .v = st.ad, .pct = false },
            .{ .n = "法强", .v = st.ap, .pct = false },
            .{ .n = "护甲", .v = st.armor, .pct = false },
            .{ .n = "魔抗", .v = st.mr, .pct = false },
            .{ .n = "攻速", .v = 1 / st.attackPeriod(), .pct = false },
            .{ .n = "暴击", .v = st.crit * 100, .pct = true },
            .{ .n = "移速", .v = st.ms, .pct = false },
            .{ .n = "急速", .v = st.haste, .pct = false },
        };
        for (rows, 0..) |row, i| {
            const cx = x + 98 + @as(f32, @floatFromInt(i % 2)) * 58;
            const cy = y + 19 + @as(f32, @floatFromInt(i / 2)) * 23;
            u.label(cx, cy, 12, .left, dim, row.n);
            if (row.pct) u.print(cx + 28, cy, 12, .left, white, "{d:.0}%", .{row.v}) else if (row.v < 10) u.print(cx + 28, cy, 12, .left, white, "{d:.1}", .{row.v}) else u.print(cx + 28, cy, 12, .left, white, "{d:.0}", .{row.v});
        }

        // Abilities.
        const keys = [_][]const u8{ "Q", "W", "E", "R" };
        var tip: ?usize = null;
        for (0..4) |i| {
            const a = &d.abilities[i];
            const s: f32 = if (i == 3) 54 else 46; // the ultimate is one size up
            const r: Rect = .{ .x = x + 222 + @as(f32, @floatFromInt(i)) * 51 + @as(f32, if (i == 3) 5 else 0), .y = y + 61 - s, .w = s, .h = s };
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
        const br: Rect = .{ .x = x + 449, .y = y + 25, .w = 36, .h = 36 };
        u.icon(br, 4, icons.blink, style.ui.sprout, if (hero.blink_cd > 0) 0.3 else 1, rim_lo);
        if (hero.blink_cd > 0) {
            u.sweep(br, 4, hero.blink_cd / 180);
            u.shadowed(br.x + 18, br.y + 18, 14, .center, white, "{d:.0}", .{hero.blink_cd});
        }
        u.shadowed(br.x + 3, br.y + 5, 9, .left, white, "D", .{});

        kitStrip(u, hero, hp.max, d.color, .{ .x = x + 498, .y = y + 84, .w = 114, .h = 4 });

        // Health / mana.
        const hb: Rect = .{ .x = x + 220, .y = y + 64, .w = 264, .h = 18 };
        u.bar(hb, hp.hp / @max(hp.max, hp.hp + hp.shield), green);
        if (hp.shield > 0) u.print(hb.x + hb.w - 6, hb.y + 9, 11, .right, white, "+{d:.0}", .{hp.shield});
        u.shadowed(hb.x + hb.w / 2, hb.y + 9, 12, .center, white, "{d:.0} / {d:.0}", .{ hp.hp, hp.max });
        const mb: Rect = .{ .x = x + 220, .y = y + 84, .w = 264, .h = 15 };
        u.bar(mb, hero.mp / @max(1, st.mp), blue);
        u.shadowed(mb.x + mb.w / 2, mb.y + 7.5, 11, .center, white, "{d:.0} / {d:.0}", .{ hero.mp, st.mp });

        // Inventory + gold.
        var item_tip: ?data.ItemId = null;
        for (hero.items, 0..) |id, i| {
            const r: Rect = .{ .x = x + 496 + @as(f32, @floatFromInt(i % 3)) * 40, .y = y + 8 + @as(f32, @floatFromInt(i / 3)) * 38, .w = 36, .h = 34 };
            icon(u, r, id);
            u.shadowed(r.x + 2, r.y + 5, 8, .left, dim, "{d}", .{i + 1});
            if (id != .none and u.hover(r)) {
                item_tip = id;
                if (u.rclicked) {
                    if (game.shop.canShop(g, e)) g.command(e, .{ .sell = @intCast(i) });
                } else if (u.clicked) g.command(e, .{ .use_item = @intCast(i) });
            }
        }
        u.print(x + 498, y + 95, 15, .left, gold_c, "● {d:.0}", .{@floor(hero.gold)});
        u.print(x + 612, y + 95, 12, .right, dim, "补刀 {d}", .{hero.cs});
        const sb: Rect = .{ .x = x + 620, .y = y + 8, .w = 32, .h = 72 };
        u.slab(sb, if (u.hover(sb)) 1 else 0);
        u.label(sb.x + 16, sb.y + 24, 13, .center, leaf_c, "商");
        u.label(sb.x + 16, sb.y + 42, 13, .center, leaf_c, "店");
        u.label(sb.x + 16, sb.y + 61, 10, .center, dim, "P");
        if (u.button(sb)) h.shop_open = !h.shop_open;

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
            if (dmg > 0 and a.kind != .self_buff) u.print(r.x + 12, r.y + 66, 13, .left, dmgColor(a.dtype), "当前伤害 {d:.0}{s}", .{ dmg, if (a.ticks > 1) "（每段）" else "" }) else u.label(r.x + 12, r.y + 66, 13, .left, dim, "按住按键预览，松开施放");
        } else if (item_tip) |id| itemTip(u, id, x + 360, y - 78);
    }

    fn icon(u: *Ui, r: Rect, id: data.ItemId) void {
        if (id == .none) return u.slot(r);
        const it = data.item(id);
        u.icon(r, 3, icons.item(id), it.color, 1, if (it.from.len > 0) rim else rim_lo);
    }

    /// The signature resource, always in the hero's hue.
    fn kitStrip(u: *Ui, h: anytype, max_hp: f32, hue: [3]f32, r: Rect) void {
        const on = ui.rgba(hue, 1);
        switch (h.kind) {
            .warden => u.bar(.{ .x = r.x, .y = r.y - 1, .w = r.w, .h = 6 }, game.kits.crackFraction(h, max_hp), on),
        }
    }

    fn itemTip(u: *Ui, id: data.ItemId, x: f32, y: f32) void {
        const it = data.item(id);
        const w = @max(220, u.textWidth(13, it.desc) + 24);
        const r: Rect = .{ .x = @min(x, u.w - w - 8), .y = y, .w = w, .h = 64 };
        u.slab(r, 0);
        u.print(r.x + 12, r.y + 20, 15, .left, white, "{s}", .{it.name});
        u.print(r.x + w - 12, r.y + 20, 14, .right, gold_c, "{d}", .{it.cost});
        u.label(r.x + 12, r.y + 45, 13, .left, dim, it.desc);
    }

    // ------------------------------------------------------------------ shop

    fn shop(h: *Hud, u: *Ui, g: *Game) void {
        const e = g.player;
        const hero = g.w.get(e, .hero).?;
        const r: Rect = .{ .x = 24, .y = 90, .w = 470, .h = 428 };
        u.panel(r);
        u.label(r.x + 18, r.y + 24, 20, .left, leaf_c, "装备商店");
        const open = game.shop.canShop(g, e);
        u.print(r.x + r.w - 46, r.y + 24, 15, .right, gold_c, "● {d:.0}", .{@floor(hero.gold)});
        const close: Rect = .{ .x = r.x + r.w - 34, .y = r.y + 12, .w = 24, .h = 24 };
        u.slot(close);
        u.label(close.x + 12, close.y + 12, 14, .center, white, "×");
        if (u.button(close)) h.shop_open = false;
        u.label(r.x + 18, r.y + 50, 12, .left, if (open) good else bad, if (open) "左键购买 · 右键点击物品栏出售（70%）" else "需要在泉水或死亡时才能购买");
        var tip: ?data.ItemId = null;
        var tip_y: f32 = 0;
        const groups = [_]struct { n: []const u8, full: bool }{ .{ .n = "基础组件", .full = false }, .{ .n = "合成装备", .full = true } };
        var y = r.y + 78;
        for (groups) |grp| {
            u.label(r.x + 18, y, 14, .left, white, grp.n);
            y += 18;
            var col: usize = 0;
            for (std.enums.values(data.ItemId)) |id| {
                if (id == .none or (data.item(id).from.len > 0) != grp.full) continue;
                const cell: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(col)) * 74, .y = y, .w = 46, .h = 46 };
                var used: [6]bool = undefined;
                const cost = game.shop.price(hero.items, id, &used);
                icon(u, cell, id);
                const afford = cost <= hero.gold;
                if (!afford or !open) u.round(cell, 3, ui.rgba(style.ui.slot, 0.55), @splat(0), 0);
                u.print(cell.x + 23, cell.y + 56, 12, .center, if (afford) gold_c else dim, "{d:.0}", .{cost});
                if (u.hover(cell)) {
                    tip = id;
                    tip_y = cell.y + 70;
                }
                if (u.button(cell)) g.command(e, .{ .buy = id });
                col += 1;
                if (col == 6) {
                    col = 0;
                    y += 72;
                }
            }
            if (col > 0) y += 72;
            y += 12;
        }
        if (tip) |id| itemTip(u, id, r.x + 18, tip_y);
    }

    fn board(u: *Ui, g: *Game, top: f32) void {
        const w: f32 = 720;
        const x = u.w / 2 - w / 2;
        u.panel(.{ .x = x, .y = top, .w = w, .h = 524 });
        for (0..2) |t| {
            const y0 = top + 16 + @as(f32, @floatFromInt(t ^ view.side)) * 252;
            u.label(x + 20, y0 + 8, 15, .left, ui.rgba(view.teamColor(@intCast(t)), 1), if (t == view.side) "我方" else "敌方");
            for ([_][]const u8{ "等级", "K / D / A", "补刀", "总经济", "装备" }, [_]f32{ 180, 250, 340, 405, 475 }) |s, dx| u.label(x + dx, y0 + 8, 12, .left, dim, s);
            for (g.heroes[t], 0..) |e, i| {
                const h = g.w.get(e, .hero).?;
                const d = data.hero(h.kind);
                const y = y0 + 22 + @as(f32, @floatFromInt(i)) * 44;
                u.round(.{ .x = x + 12, .y = y, .w = w - 24, .h = 40 }, 3, if (e.eql(g.player)) ui.rgba(style.ui.moss, 0.22) else ui.rgba(style.ui.slot, 0.45), @splat(0), 0);
                u.icon(.{ .x = x + 17, .y = y + 4, .w = 32, .h = 32 }, 16, icons.hero(h.kind), d.color, 1, ui.rgba(view.teamColor(@intCast(t)), 1));
                u.label(x + 58, y + 20, 14, .left, white, d.name);
                u.print(x + 186, y + 20, 14, .left, white, "{d}", .{h.level});
                u.print(x + 250, y + 20, 14, .left, white, "{d} / {d} / {d}", .{ h.kills, h.deaths, h.assists });
                u.print(x + 342, y + 20, 14, .left, white, "{d}", .{h.cs});
                u.print(x + 405, y + 20, 14, .left, gold_c, "{d:.0}", .{h.total_gold});
                for (h.items, 0..) |id, j| icon(u, .{ .x = x + 475 + @as(f32, @floatFromInt(j)) * 38, .y = y + 4, .w = 34, .h = 32 }, id);
            }
        }
    }
};

/// Returns the chosen hero, if any was clicked. `hovered` receives the card under the pointer.
pub fn heroSelect(u: *Ui, hovered: *?usize) ?data.HeroKind {
    hovered.* = null;
    u.shadowed(u.w / 2, 46, 40, .center, white, "月 境", .{});
    u.shadowed(u.w / 2, 84, 13, .center, dim, "择一器灵，入窑应战 · 点击或按数字键", .{});
    var picked: ?data.HeroKind = null;
    for (std.enums.values(data.HeroKind), 0..) |k, i| {
        const d = data.hero(k);
        const cx = u.w / 2 + view.slotOffset(i) * 388;
        const hit: Rect = .{ .x = cx - 180, .y = 100, .w = 360, .h = 605 };
        const hov = u.hover(hit);
        if (hov) hovered.* = i;
        const r: Rect = .{ .x = cx - 176, .y = 522, .w = 352, .h = 188 };
        u.panel(r);
        if (hov) u.slab(r, 1);
        u.icon(.{ .x = r.x + 12, .y = r.y + 10, .w = 40, .h = 40 }, 20, icons.hero(k), d.color, 1, rim);
        u.label(r.x + 62, r.y + 23, 20, .left, white, d.name);
        u.label(r.x + 62, r.y + 42, 12, .left, ui.rgba(d.color, 1), d.title);
        u.label(r.x + r.w - 14, r.y + 23, 12, .right, dim, d.role);
        u.print(r.x + 14, r.y + 70, 12, .left, leaf_c, "{s}", .{d.passive[0]});
        wrap(u, r.x + 48, r.y + 70, 12, r.w - 62, d.passive[1]);
        for (d.abilities, 0..) |a, j| {
            const bx = r.x + 14 + @as(f32, @floatFromInt(j)) * 84;
            const b: Rect = .{ .x = bx, .y = r.y + 94, .w = 44, .h = 44 };
            u.icon(b, 4, icons.ability(a.style), d.color, 1, rim_lo);
            u.print(bx + 50, r.y + 106, 12, .left, leaf_c, "{c}", .{"QWER"[j]});
            u.label(bx + 50, r.y + 124, 12, .left, white, a.name);
        }
        var tip: ?usize = null;
        for (0..4) |j| if (u.hover(.{ .x = r.x + 14 + @as(f32, @floatFromInt(j)) * 84, .y = r.y + 94, .w = 80, .h = 44 })) {
            tip = j;
        };
        wrap(u, r.x + 14, r.y + 158, 12, r.w - 28, if (tip) |j| d.abilities[j].desc else d.lore);
        if (u.button(hit)) picked = k;
    }
    return picked;
}

/// Entry to the training ground on the select screen.
pub fn trainButton(u: *Ui) bool {
    const r: Rect = .{ .x = u.w - 168, .y = 24, .w = 140, .h = 36 };
    u.panel(r);
    if (u.hover(r)) u.slab(r, 1);
    u.label(r.x + r.w / 2, r.y + 18, 14, .center, leaf_c, "训练场  T");
    return u.button(r);
}

/// Online play with the invite on the clipboard; `notice` says why the last try failed.
pub fn joinButton(u: *Ui, notice: []const u8) bool {
    const r: Rect = .{ .x = u.w - 168, .y = 112, .w = 140, .h = 36 };
    u.panel(r);
    if (u.hover(r)) u.slab(r, 1);
    u.label(r.x + r.w / 2, r.y + 18, 14, .center, leaf_c, "粘贴邀请联机  J");
    if (notice.len > 0) u.label(u.w - 28, 208, 13, .right, ui.rgba(style.ui.bad, 1), notice);
    return u.button(r);
}

/// Covers the game while an update is fetched; there is no way around it.
pub fn updateGate(u: *Ui, up: *update_mod.Updater) void {
    const state = up.state.load(.acquire);
    switch (state) {
        .off, .checking, .current, .unreachable_ => return,
        else => {},
    }
    u.captured = true;
    u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui.rgba(style.ink, 0.86));
    const r: Rect = .{ .x = u.w / 2 - 240, .y = u.h / 2 - 90, .w = 480, .h = 180 };
    u.panel(r);
    const x = u.w / 2;
    switch (state) {
        .failed => {
            u.label(x, r.y + 60, 20, .center, white, "更新没有成功");
            u.label(x, r.y + 104, 14, .center, dim, switch (up.problem.load(.acquire)) {
                .read_only => "没有写权限。把游戏移到别的文件夹再打开",
                .translocated => "先把月境拖进“应用程序”文件夹再打开",
                .network => "网络断了。关掉游戏重新打开，会接着下载",
                else => "更新包不完整或来源不对。稍后重新打开，或找朋友要新包",
            });
        },
        .ready => u.label(x, r.y + 90, 20, .center, white, "更新完成，正在重启"),
        else => {
            u.label(x, r.y + 52, 20, .center, white, "有新版本，正在更新");
            const total = @max(1, up.total.load(.acquire));
            const done = @min(total, up.done.load(.acquire));
            const k = @as(f32, @floatFromInt(done)) / @as(f32, @floatFromInt(total));
            u.bar(.{ .x = r.x + 40, .y = r.y + 92, .w = 400, .h = 14 }, k, ui.rgba(style.ui.moss_hi, 1));
            u.print(x, r.y + 134, 14, .center, dim, "{d:.1} / {d:.1} MB", .{ @as(f32, @floatFromInt(done)) / 1e6, @as(f32, @floatFromInt(total)) / 1e6 });
        },
    }
}

/// Accounts, friends, rooms and the ranked queue.
pub fn lobbyButton(u: *Ui) bool {
    const r: Rect = .{ .x = u.w - 168, .y = 68, .w = 140, .h = 36 };
    u.panel(r);
    if (u.hover(r)) u.slab(r, 1);
    u.label(r.x + r.w / 2, r.y + 18, 14, .center, leaf_c, "联机大厅  O");
    return u.button(r);
}
pub fn hostButton(u: *Ui) bool {
    const r: Rect = .{ .x = u.w - 168, .y = 156, .w = 140, .h = 36 };
    u.panel(r);
    if (u.hover(r)) u.slab(r, 1);
    u.label(r.x + r.w / 2, r.y + 18, 14, .center, leaf_c, "开局域网房间  L");
    return u.button(r);
}
/// The `i`-th room found on the local network.
pub fn roomButton(u: *Ui, i: usize, humans: u8, same_version: bool) bool {
    const r: Rect = .{ .x = u.w - 168, .y = 228 + @as(f32, @floatFromInt(i)) * 40, .w = 140, .h = 34 };
    u.panel(r);
    if (same_version and u.hover(r)) u.slab(r, 1);
    var buf: [48]u8 = undefined;
    const text = if (same_version) std.fmt.bufPrint(&buf, "加入局域网 · {d} 人", .{humans}) catch return false else "局域网 · 版本不同";
    u.label(r.x + r.w / 2, r.y + 17, 13, .center, if (same_version) leaf_c else dim, text);
    return same_version and u.button(r);
}

/// Connection line during online play. Returns true when the player leaves.
pub fn netBar(u: *Ui, status: ?[]const u8, rtt: f32) bool {
    if (status) |s| {
        const p: Rect = .{ .x = u.w / 2 - 170, .y = 92, .w = 340, .h = 40 };
        u.panel(p);
        u.label(u.w / 2, p.y + 20, 15, .center, leaf_c, s);
    }
    u.print(84, 46, 12, .left, dim, "延迟 {d:.0} 毫秒", .{rtt});
    const r: Rect = .{ .x = 10, .y = 34, .w = 64, .h = 24 };
    u.panel(r);
    u.label(r.x + 32, r.y + 12, 12, .center, leaf_c, "离开");
    return u.button(r);
}

/// Picks the side to play; the far side's view is turned so it reads the same.
pub fn sideButton(u: *Ui, side: u8) bool {
    const r: Rect = .{ .x = 28, .y = 24, .w = 140, .h = 36 };
    u.panel(r);
    if (u.hover(r)) u.slab(r, 1);
    u.label(r.x + r.w / 2, r.y + 18, 14, .center, leaf_c, if (side == 0) "蓝方出战  Tab" else "红方出战  Tab");
    return u.button(r);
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
