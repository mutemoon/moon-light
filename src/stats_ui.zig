//! Post-match statistics screen: MVP/SVP ratings, Damage/Taken/Healing bar charts, and Team Gold-Diff curve.
const std = @import("std");
const ui = @import("ui.zig");
const style = @import("style.zig");
const icons = @import("icons.zig");
const view = @import("view.zig");
const shop_ui = @import("shop_ui.zig");
const game = @import("sim/game.zig");
const Ui = ui.Ui;
const Rect = ui.Rect;
const Game = game.Game;

const white = ui.rgba(style.ui.text, 1);
const dim = ui.rgba(style.ui.dim, 1);
const leaf_c = ui.rgba(style.ui.sprout, 1);
const gold_c = ui.rgba(style.ui.honey, 1);
const rim = ui.rgba(style.ui.bark_hi, 1);
const rim_lo = ui.rgba(style.ui.bark, 1);
const phys_c = ui.rgba(style.ui.physical, 1);
const mag_c = ui.rgba(style.ui.magic, 1);
const good = ui.rgba(style.ui.good, 1);
const bad = ui.rgba(style.ui.bad, 1);

pub const Tab = enum { overview, charts, curve };

pub const State = struct {
    tab: Tab = .overview,
    metric: enum { dealt, taken, healed } = .dealt,
};

fn scoreOf(h: anytype, team_kills: u32, max_dmg: f32) f32 {
    const kda = (@as(f32, @floatFromInt(h.kills)) + @as(f32, @floatFromInt(h.assists)) * 0.7) / @as(f32, @floatFromInt(@max(1, h.deaths)));
    const kp = @as(f32, @floatFromInt(h.kills + h.assists)) / @as(f32, @floatFromInt(@max(1, team_kills)));
    const dmg_share = h.damage_done / @max(1, max_dmg);
    return kda * 2.4 + kp * 4.0 + dmg_share * 4.5 + @min(2.5, @as(f32, @floatFromInt(h.cs)) / 50.0);
}

fn gradeOf(sc: f32) struct { []const u8, ui.Color } {
    if (sc >= 11.5) return .{ "S+", gold_c };
    if (sc >= 9.0) return .{ "S", leaf_c };
    if (sc >= 6.8) return .{ "A", mag_c };
    if (sc >= 4.5) return .{ "B", white };
    return .{ "C", dim };
}

pub fn draw(st: *State, u: *Ui, g: *Game, side: u8) void {
    const winner = g.winner orelse return;
    const won = winner == side;
    u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui.rgba(style.ink, 0.82));
    u.shadowed(u.w / 2, 30, 32, .center, if (won) good else bad, "{s}", .{if (won) "胜  利" else "失  败"});
    const mins: u32 = @intFromFloat(g.time / 60);
    const secs: u32 = @as(u32, @intFromFloat(g.time)) % 60;
    u.print(u.w / 2, 58, 13, .center, dim, "对局时长 {d:0>2}:{d:0>2}  ·  击杀 {d} : {d}  ·  灵龙 {d} : {d}", .{
        mins, secs, g.team_kills[side], g.team_kills[1 - side], g.objectives.dragon_stacks[side], g.objectives.dragon_stacks[1 - side],
    });

    const w: f32 = 820;
    const x = u.w / 2 - w / 2;
    const top: f32 = 76;
    const ph: f32 = 508;
    u.panel(.{ .x = x, .y = top, .w = w, .h = ph });

    // Tabs
    for ([_]struct { t: Tab, name: []const u8 }{
        .{ .t = .overview, .name = "总览与评价" },
        .{ .t = .charts, .name = "伤害 / 承伤 / 治疗" },
        .{ .t = .curve, .name = "团队经济走势" },
    }, 0..) |tb, i| {
        const tr: Rect = .{ .x = x + 18 + @as(f32, @floatFromInt(i)) * 164, .y = top + 12, .w = 154, .h = 26 };
        const sel = st.tab == tb.t;
        u.round(tr, 3, if (sel) ui.rgba(style.ui.moss, 0.8) else ui.rgba(style.ui.slot, 0.85), if (sel) leaf_c else rim_lo, 1.2);
        u.label(tr.x + tr.w / 2, tr.y + 13, 13, .center, if (sel) leaf_c else dim, tb.name);
        if (u.button(tr)) st.tab = tb.t;
    }

    // Precompute MVP / SVP and max metrics
    var max_dmg: f32 = 1;
    var max_taken: f32 = 1;
    var max_heal: f32 = 1;
    var best_e: [2]game.Entity = .{ .none, .none };
    var best_s: [2]f32 = .{ -1, -1 };
    for (0..2) |t| for (g.heroes[t], 0..) |e, i| {
        if (g.absent[t][i]) continue;
        const h = g.w.get(e, .hero).?;
        max_dmg = @max(max_dmg, h.damage_done);
        max_taken = @max(max_taken, h.damage_taken);
        max_heal = @max(max_heal, h.healing_done);
    };
    for (0..2) |t| for (g.heroes[t], 0..) |e, i| {
        if (g.absent[t][i]) continue;
        const h = g.w.get(e, .hero).?;
        const sc = scoreOf(h, g.team_kills[t], max_dmg);
        if (sc > best_s[t]) {
            best_s[t] = sc;
            best_e[t] = e;
        }
    };

    const body_y = top + 46;
    if (st.tab == .overview) {
        var tip_id: game.data.ItemId = .none;
        var tip_x: f32 = 0;
        var tip_y: f32 = 0;
        for (0..2) |t| {
            const y0 = body_y + @as(f32, @floatFromInt(t ^ side)) * 224;
            u.label(x + 20, y0 + 8, 15, .left, ui.rgba(view.teamColor(@intCast(t)), 1), if (t == side) "我方" else "敌方");
            for ([_][]const u8{ "评价", "K / D / A", "补刀", "伤害", "经济", "装备" }, [_]f32{ 144, 234, 316, 374, 448, 522 }) |s, dx| {
                u.label(x + dx, y0 + 8, 12, .left, dim, s);
            }
            var row: f32 = 0;
            for (g.heroes[t], 0..) |e, i| {
                if (g.absent[t][i]) continue;
                defer row += 1;
                const h = g.w.get(e, .hero).?;
                const d = game.data.hero(h.kind);
                const y = y0 + 20 + row * 39;
                u.round(.{ .x = x + 14, .y = y, .w = w - 28, .h = 35 }, 3, if (e.eql(g.player)) ui.rgba(style.ui.moss, 0.24) else ui.rgba(style.ui.slot, 0.48), @splat(0), 0);
                u.icon(.{ .x = x + 18, .y = y + 3, .w = 29, .h = 29 }, 14, icons.hero(h.kind), d.color, 1, ui.rgba(view.teamColor(@intCast(t)), 1));
                u.print(x + 54, y + 17, 13, .left, white, "{s} Lv{d}", .{ d.name, h.level });
                const sc = scoreOf(h, g.team_kills[t], max_dmg);
                const gr = gradeOf(sc);
                const is_mvp = e.eql(best_e[t]);
                if (is_mvp) {
                    const badge = if (t == winner) "MVP" else "SVP";
                    const bc = if (t == winner) gold_c else mag_c;
                    u.round(.{ .x = x + 144, .y = y + 7, .w = 36, .h = 20 }, 3, ui.rgba(style.ink, 0.65), bc, 1.2);
                    u.label(x + 162, y + 17, 10, .center, bc, badge);
                    u.label(x + 190, y + 17, 14, .left, gr[1], gr[0]);
                } else {
                    u.label(x + 154, y + 17, 14, .left, gr[1], gr[0]);
                }
                u.print(x + 234, y + 17, 13, .left, white, "{d}/{d}/{d}", .{ h.kills, h.deaths, h.assists });
                u.print(x + 318, y + 17, 13, .left, white, "{d}", .{h.cs});
                u.print(x + 374, y + 17, 13, .left, phys_c, "{d:.0}", .{h.damage_done});
                u.print(x + 448, y + 17, 13, .left, gold_c, "{d:.0}", .{h.total_gold});
                for (h.items, 0..) |id, j| {
                    const ir: Rect = .{ .x = x + 522 + @as(f32, @floatFromInt(j)) * 44, .y = y + 2, .w = 32, .h = 31 };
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
    } else if (st.tab == .charts) {
        // Metric toggle buttons
        for ([_]struct { m: @TypeOf(st.metric), name: []const u8, col: ui.Color }{
            .{ .m = .dealt, .name = "对英雄伤害", .col = phys_c },
            .{ .m = .taken, .name = "承受总伤害", .col = mag_c },
            .{ .m = .healed, .name = "总治疗量", .col = good },
        }, 0..) |opt, i| {
            const mr: Rect = .{ .x = x + 20 + @as(f32, @floatFromInt(i)) * 124, .y = body_y, .w = 116, .h = 24 };
            const sel = st.metric == opt.m;
            u.round(mr, 3, if (sel) ui.rgba(style.ui.moss, 0.75) else ui.rgba(style.ui.slot, 0.85), if (sel) opt.col else rim_lo, 1.2);
            u.label(mr.x + 58, mr.y + 12, 12, .center, if (sel) opt.col else dim, opt.name);
            if (u.button(mr)) st.metric = opt.m;
        }
        const bar_max = switch (st.metric) {
            .dealt => max_dmg,
            .taken => max_taken,
            .healed => max_heal,
        };
        const bar_col = switch (st.metric) {
            .dealt => phys_c,
            .taken => mag_c,
            .healed => good,
        };
        for (0..2) |t| {
            const y0 = body_y + 32 + @as(f32, @floatFromInt(t ^ side)) * 208;
            u.label(x + 20, y0 + 6, 14, .left, ui.rgba(view.teamColor(@intCast(t)), 1), if (t == side) "我方" else "敌方");
            var row: f32 = 0;
            for (g.heroes[t], 0..) |e, i| {
                if (g.absent[t][i]) continue;
                defer row += 1;
                const h = g.w.get(e, .hero).?;
                const d = game.data.hero(h.kind);
                const val = switch (st.metric) {
                    .dealt => h.damage_done,
                    .taken => h.damage_taken,
                    .healed => h.healing_done,
                };
                const y = y0 + 20 + row * 36;
                u.icon(.{ .x = x + 20, .y = y + 3, .w = 28, .h = 28 }, 14, icons.hero(h.kind), d.color, 1, ui.rgba(view.teamColor(@intCast(t)), 1));
                u.label(x + 56, y + 17, 13, .left, if (e.eql(g.player)) leaf_c else white, d.name);
                const br: Rect = .{ .x = x + 136, .y = y + 8, .w = w - 260, .h = 17 };
                u.bar(br, val / @max(1, bar_max), bar_col);
                u.print(x + w - 22, y + 17, 13, .right, bar_col, "{d:.0}", .{val});
            }
        }
    } else {
        // Team gold-difference curve (blue - red sampled every 60s)
        u.label(x + 24, body_y + 12, 15, .left, white, "团队经济差走势（我方领先向上 / 落后向下）");
        const gr: Rect = .{ .x = x + 64, .y = body_y + 40, .w = w - 104, .h = 376 };
        u.round(gr, 4, ui.rgba(style.ui.slot, 0.8), rim, 1);
        const mid_y = gr.y + gr.h * 0.5;
        u.rect(.{ .x = gr.x, .y = mid_y - 0.5, .w = gr.w, .h = 1 }, ui.rgba(style.ui.dim, 0.55));
        const n = @max(1, g.gold_hist_n);
        var peak: f32 = 2000;
        for (g.gold_hist[0..n]) |v| peak = @max(peak, @abs(@as(f32, @floatFromInt(v))));
        u.print(gr.x - 8, gr.y + 8, 11, .right, good, "+{d:.0}", .{peak});
        u.label(gr.x - 8, mid_y, 11, .right, dim, "0");
        u.print(gr.x - 8, gr.y + gr.h - 8, 11, .right, bad, "-{d:.0}", .{peak});

        const sign: f32 = if (side == 0) 1.0 else -1.0;
        const bar_w = @max(6.0, (gr.w - 16) / @as(f32, @floatFromInt(@max(n, 2))) - 3);
        for (g.gold_hist[0..n], 0..) |raw_v, i| {
            const diff = @as(f32, @floatFromInt(raw_v)) * sign;
            const frac = std.math.clamp(diff / peak, -1, 1);
            const bx = gr.x + 8 + @as(f32, @floatFromInt(i)) * ((gr.w - 16) / @as(f32, @floatFromInt(@max(n, 1))));
            const bh = @abs(frac) * (gr.h * 0.46);
            const by = if (frac >= 0) mid_y - bh else mid_y;
            const col = if (frac >= 0) good else bad;
            u.round(.{ .x = bx, .y = by, .w = bar_w, .h = @max(2, bh) }, 2, ui.rgba(col[0..3].*, 0.78), col, 1);
            if (i % 5 == 0 or i + 1 == n) u.print(bx + bar_w * 0.5, gr.y + gr.h + 14, 10, .center, dim, "{d}m", .{i});
        }
    }
}

/// Minimap overlays: active wards + Dragon / Baron pit markers & spawn timers.
pub fn drawMinimapExtras(u: *Ui, g: *Game, r: Rect, side: u8) void {
    const map = game.map;
    for (g.wards.list) |w| {
        if (!w.active) continue;
        if (w.team != side and !g.inSight(side, w.p)) continue;
        const q = if (side == 0) w.p else map.turned(w.p);
        const mx = r.x + q.x / map.wf * r.w;
        const my = r.y + (1 - q.y / map.hf) * r.h;
        const col = if (w.team == side) leaf_c else bad;
        u.round(.{ .x = mx - 3.5, .y = my - 3.5, .w = 7, .h = 7 }, 3.5, col, ui.rgba(style.ink, 0.9), 1);
    }
    for (g.objectives.pits) |pit| {
        const q = if (side == 0) pit.home else map.turned(pit.home);
        const mx = r.x + q.x / map.wf * r.w;
        const my = r.y + (1 - q.y / map.hf) * r.h;
        const col = if (pit.kind == .dragon) gold_c else mag_c;
        const alive = !pit.entity.isNone() and g.aliveUnit(pit.entity) != null;
        if (alive) {
            u.round(.{ .x = mx - 6, .y = my - 6, .w = 12, .h = 12 }, 6, ui.rgba(style.ink, 0.8), col, 1.8);
            u.label(mx, my, 8, .center, col, if (pit.kind == .dragon) "龙" else "尊");
        } else if (pit.back < 1e8 and pit.back > g.time) {
            const left = pit.back - g.time;
            if (left < 90) u.print(mx, my, 9, .center, col, "{d:.0}", .{@ceil(left)});
        }
    }
}

/// Top bar dragon soul stacks & Baron buff indicator.
pub fn drawTopObjectives(u: *Ui, g: *Game, bar_r: Rect, side: u8) void {
    const d0 = g.objectives.dragon_stacks[side];
    const d1 = g.objectives.dragon_stacks[1 - side];
    const bt = g.objectives.baron_t[side];
    if (d0 == 0 and d1 == 0 and bt <= 0) return;
    const ox = bar_r.x + bar_r.w * 0.5;
    const oy = bar_r.y + bar_r.h + 10;
    if (bt > 0) {
        u.shadowed(ox, oy, 11, .center, mag_c, "月渊之佑 {d:.0}s · 灵龙 {d}:{d}", .{ @ceil(bt), d0, d1 });
    } else {
        u.shadowed(ox, oy, 11, .center, gold_c, "灵龙 {d} : {d}", .{ d0, d1 });
    }
}

/// Trinket ward slot (`F`) shown right beside Flash (`D`) in the bottom HUD.
pub fn drawTrinket(u: *Ui, hero: anytype, x: f32, y: f32) void {
    const wr: Rect = .{ .x = x + 462, .y = y + 6, .w = 40, .h = 17 };
    const ready = hero.ward_charges > 0;
    u.round(wr, 3, if (ready) ui.rgba(style.ui.moss, 0.78) else ui.rgba(style.ui.slot, 0.88), if (ready) leaf_c else rim_lo, 1);
    if (!ready and hero.ward_cd > 0) {
        u.sweep(wr, 3, hero.ward_cd / game.wards.recharge);
        u.print(wr.x + 20, wr.y + 8.5, 9, .center, dim, "F {d:.0}s", .{@ceil(hero.ward_cd)});
    } else {
        u.print(wr.x + 20, wr.y + 8.5, 9, .center, leaf_c, "F 眼{d}", .{hero.ward_charges});
    }
}
