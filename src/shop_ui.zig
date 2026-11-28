//! Shop panel, item tooltips, and item icon badges.
const std = @import("std");
const game = @import("sim/game.zig");
const ui = @import("ui.zig");
const style = @import("style.zig");
const icons = @import("icons.zig");
const is_ios = @import("platform.zig").is_ios;
const data = game.data;
const Ui = ui.Ui;
const Rect = ui.Rect;
const Game = game.Game;
const Entity = game.Entity;

const white = ui.rgba(style.ui.text, 1);
const dim = ui.rgba(style.ui.dim, 1);
const gold_c = ui.rgba(style.ui.honey, 1);
const leaf_c = ui.rgba(style.ui.sprout, 1);
const rim = ui.rgba(style.ui.bark_hi, 1);
const rim_lo = ui.rgba(style.ui.bark, 1);
const good = ui.rgba(style.ui.good, 1);
const bad = ui.rgba(style.ui.bad, 1);

pub const Tab = enum { all, rec, phys, mag, def, misc };
pub const TipMode = enum { shop, inv, board };

pub const State = struct {
    tab: Tab = .all,
    selected: data.ItemId = .none,
    hovered: data.ItemId = .none,
    msg: [48]u8 = undefined,
    msg_len: usize = 0,
    msg_t: f32 = 0,

    pub fn tick(s: *State, dt: f32) void {
        s.msg_t = @max(0, s.msg_t - dt);
    }
    fn setMsg(s: *State, msg: []const u8) void {
        const n = @min(msg.len, s.msg.len);
        @memcpy(s.msg[0..n], msg[0..n]);
        s.msg_len = n;
        s.msg_t = 1.8;
    }
};

pub fn icon(u: *Ui, r: Rect, id: data.ItemId) void {
    if (id == .none) return u.slot(r);
    const it = data.item(id);
    u.icon(r, 3, icons.item(id), it.color, 1, if (it.from.len > 0) rim else rim_lo);
    if (r.w >= 30 and it.short.len > 0) {
        u.shadowed(r.x + r.w - 3, r.y + r.h - 7, if (r.w >= 42) 10 else 8, .right, white, "{s}", .{it.short});
    }
}

fn countInv(inv: [6]data.ItemId, id: data.ItemId) usize {
    var n: usize = 0;
    for (inv) |it| if (it == id) {
        n += 1;
    };
    return n;
}

fn hasSpace(inv: [6]data.ItemId, used: *const [6]bool) bool {
    for (inv, used.*) |it, c| if (it == .none or c) return true;
    return false;
}

fn inTab(tab: Tab, id: data.ItemId, build: []const data.ItemId) bool {
    if (id == .none) return false;
    const s = data.item(id).stats;
    return switch (tab) {
        .all => true,
        .rec => blk: {
            for (build) |b| {
                if (b == id) break :blk true;
                for (data.item(b).from) |f| if (f == id) break :blk true;
            }
            break :blk id == .potion;
        },
        .phys => s.ad > 0 or s.as_pct > 0 or s.crit > 0 or s.armor_pen > 0 or s.lethality > 0 or s.lifesteal > 0,
        .mag => s.ap > 0 or s.mp > 0 or s.magic_pen > 0 or s.mp_regen > 0 or s.haste > 0,
        .def => s.hp > 0 or s.armor > 0 or s.mr > 0 or s.hp_regen > 0,
        .misc => s.ms > 0 or id == .potion,
    };
}

pub fn itemTip(u: *Ui, id: data.ItemId, inv: [6]data.ItemId, ax: f32, ay: f32, mode: TipMode, can_shop: bool, gold: f32, above: bool) void {
    const it = data.item(id);
    const w: f32 = 280;
    const desc_lines = u.labelWrap(0, 0, 13, w - 24, 17, white, it.desc, false);
    var into: [6]data.ItemId = undefined;
    var into_n: usize = 0;
    for (std.enums.values(data.ItemId)) |cand| {
        if (cand == .none or into_n >= into.len) continue;
        for (data.item(cand).from) |f| if (f == id) {
            into[into_n] = cand;
            into_n += 1;
            break;
        };
    }
    const has_from = it.from.len > 0;
    const has_into = into_n > 0;
    var used: [6]bool = undefined;
    const cost = game.shop.price(inv, id, &used);
    const show_warn = mode == .shop and (!can_shop or cost > gold or !hasSpace(inv, &used));
    const h: f32 = 42 + @as(f32, @floatFromInt(desc_lines)) * 17 + 8 +
        (if (has_from) @as(f32, 46) else 0) +
        (if (has_into) @as(f32, 42) else 0) +
        (if (show_warn) @as(f32, 22) else 0) + 6;
    const rx = std.math.clamp(ax, 8, u.w - w - 8);
    const ry = std.math.clamp(if (above) ay - h else ay, 8, u.h - h - 8);
    u.panel(.{ .x = rx, .y = ry, .w = w, .h = h });

    icon(u, .{ .x = rx + 12, .y = ry + 10, .w = 24, .h = 24 }, id);
    u.print(rx + 42, ry + 22, 15, .left, white, "{s}", .{it.name});
    switch (mode) {
        .shop => {
            if (cost < @as(f32, @floatFromInt(it.cost))) {
                u.print(rx + w - 12, ry + 17, 14, .right, if (cost <= gold) gold_c else bad, "● {d:.0}", .{cost});
                u.print(rx + w - 12, ry + 32, 10, .right, dim, "原价 {d}", .{it.cost});
            } else {
                u.print(rx + w - 12, ry + 22, 14, .right, if (cost <= gold) gold_c else bad, "● {d}", .{it.cost});
            }
        },
        .inv => u.print(rx + w - 12, ry + 22, 13, .right, gold_c, "售出 +{d:.0}", .{@as(f32, @floatFromInt(it.cost)) * 0.7}),
        .board => u.print(rx + w - 12, ry + 22, 13, .right, gold_c, "● {d}", .{it.cost}),
    }

    var cy = ry + 44;
    _ = u.labelWrap(rx + 12, cy, 13, w - 24, 17, white, it.desc, true);
    cy += @as(f32, @floatFromInt(desc_lines)) * 17 + 8;

    if (has_from) {
        u.label(rx + 12, cy + 6, 11, .left, dim, "合成所需");
        var matched: [6]bool = @splat(false);
        const col_w = (w - 24) / @as(f32, @floatFromInt(@max(it.from.len, 1)));
        for (it.from, 0..) |comp, idx| {
            var owned = false;
            for (inv, 0..) |have, slot| if (have == comp and !matched[slot]) {
                matched[slot] = true;
                owned = true;
                break;
            };
            const cx = rx + 12 + @as(f32, @floatFromInt(idx)) * col_w;
            const ir: Rect = .{ .x = cx, .y = cy + 16, .w = 22, .h = 22 };
            icon(u, ir, comp);
            if (owned) u.round(ir, 3, @splat(0), good, 1.5);
            const cd = data.item(comp);
            if (owned) {
                u.print(cx + 26, cy + 27, 11, .left, good, "{s} ✓", .{cd.short});
            } else {
                u.print(cx + 26, cy + 27, 11, .left, dim, "{s} {d}", .{ cd.short, cd.cost });
            }
        }
        cy += 46;
    }

    if (has_into) {
        u.label(rx + 12, cy + 6, 11, .left, dim, "可合成");
        for (into[0..into_n], 0..) |target, idx| {
            const tx = rx + 12 + @as(f32, @floatFromInt(idx)) * 64;
            icon(u, .{ .x = tx, .y = cy + 16, .w = 20, .h = 20 }, target);
            u.print(tx + 24, cy + 26, 11, .left, leaf_c, "{s}", .{data.item(target).short});
        }
        cy += 42;
    }

    if (show_warn) {
        if (!can_shop) {
            u.label(rx + 12, cy + 8, 12, .left, bad, "不在泉水");
        } else if (cost > gold) {
            u.print(rx + 12, cy + 8, 12, .left, bad, "金币不足（还差 {d:.0}）", .{cost - gold});
        } else {
            u.label(rx + 12, cy + 8, 12, .left, bad, "物品栏已满");
        }
    }
}

fn isIngredient(target: data.ItemId, id: data.ItemId) bool {
    if (target == .none) return false;
    for (data.item(target).from) |f| if (f == id) return true;
    return false;
}

fn drawCell(s: *State, u: *Ui, g: *Game, e: Entity, hero: anytype, id: data.ItemId, cell: Rect, open: bool, focus: data.ItemId, tip: *?data.ItemId, tip_y: *f32) void {
    var used: [6]bool = undefined;
    const cost = game.shop.price(hero.items, id, &used);
    const it = data.item(id);
    icon(u, cell, id);
    const afford = cost <= hero.gold;
    const space = hasSpace(hero.items, &used);
    if (!open) {
        u.round(cell, 3, ui.rgba(style.ui.slot, 0.55), @splat(0), 0);
    } else if (!afford) {
        u.round(cell, 3, ui.rgba(style.ui.slot, 0.35), @splat(0), 0);
    }
    if (s.selected == id) {
        u.round(cell, 3, @splat(0), leaf_c, 2.0);
    } else if (isIngredient(focus, id)) {
        u.round(cell, 3, ui.rgba(style.ui.honey, 0.16), gold_c, 2.0);
    }
    const owned_n = countInv(hero.items, id);
    if (owned_n > 0) {
        if (owned_n == 1) {
            u.shadowed(cell.x + cell.w - 3, cell.y + 7, 10, .right, good, "✓", .{});
        } else {
            u.shadowed(cell.x + cell.w - 3, cell.y + 7, 10, .right, good, "×{d}", .{owned_n});
        }
    } else if (it.from.len > 0 and cost < @as(f32, @floatFromInt(it.cost))) {
        u.shadowed(cell.x + 3, cell.y + 7, 9, .left, gold_c, "折", .{});
    }
    if (open and afford and !space) {
        u.shadowed(cell.x + cell.w - 3, cell.y + 7, 9, .right, bad, "满", .{});
    }
    const pcol = if (!open) dim else if (!afford) bad else if (!space) dim else gold_c;
    u.print(cell.x + 23, cell.y + 56, 12, .center, pcol, "{d:.0}", .{cost});
    if (u.hover(cell)) {
        tip.* = id;
        tip_y.* = cell.y;
    }
    if (u.button(cell)) {
        s.selected = if (s.selected == id) .none else id;
    }
    if (u.rbutton(cell)) {
        if (game.shop.canBuy(g, e, id)) {
            g.command(e, .{ .buy = id });
        } else if (!open) {
            s.setMsg("不在泉水");
        } else if (!afford) {
            s.setMsg("金币不足");
        } else if (!space) {
            s.setMsg("物品栏已满");
        }
    }
}

pub fn draw(s: *State, open_flag: *bool, u: *Ui, g: *Game) void {
    const e = g.player;
    const hero = g.w.get(e, .hero).?;
    const build = data.hero(hero.kind).build;
    const r: Rect = if (is_ios) blk: {
        u.captured = true;
        u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui.rgba(style.ink, 0.58));
        const total_w: f32 = 476 + 12 + 280;
        const sx = u.safe_left + (u.w - u.safe_left - u.safe_right - total_w) * 0.5;
        const sy = 56 + u.safe_top + @max(0, (u.h - 56 - u.safe_top - u.safe_bottom - 524) * 0.5);
        break :blk .{ .x = sx, .y = sy, .w = 476, .h = 524 };
    } else .{ .x = (u.w - 476) * 0.5, .y = @max(24, (u.h - 112 - 468) * 0.5), .w = 476, .h = 468 };
    u.panel(r);
    u.label(r.x + 18, r.y + 24, 20, .left, leaf_c, "装备商店");
    const open = game.shop.canShop(g, e);
    const can_undo = open and hero.undo_n > 0;
    const btn_h: f32 = if (is_ios) 34 else 24;
    const undo_r: Rect = .{ .x = r.x + r.w - (if (is_ios) @as(f32, 118) else 86), .y = r.y + 10, .w = if (is_ios) 64 else 44, .h = btn_h };
    u.round(undo_r, 3, if (can_undo) ui.rgba(style.ui.moss, 0.7) else ui.rgba(style.ui.slot, 0.8), if (can_undo) leaf_c else rim_lo, 1);
    u.label(undo_r.x + undo_r.w / 2, undo_r.y + btn_h / 2, 12, .center, if (can_undo) leaf_c else dim, "撤销");
    if (u.button(undo_r) and can_undo) g.command(e, .undo);
    u.print(r.x + r.w - (if (is_ios) @as(f32, 128) else 96), r.y + 24, 15, .right, gold_c, "● {d:.0}", .{@floor(hero.gold)});
    const close: Rect = .{ .x = r.x + r.w - (if (is_ios) @as(f32, 46) else 34), .y = r.y + 10, .w = if (is_ios) 36 else btn_h, .h = btn_h };
    u.slot(close);
    u.label(close.x + close.w / 2, close.y + btn_h / 2, 16, .center, white, "×");
    if (u.button(close)) open_flag.* = false;

    if (s.msg_t > 0) {
        u.label(r.x + 18, r.y + 47, 12, .left, bad, s.msg[0..s.msg_len]);
    } else if (!open) {
        u.label(r.x + 18, r.y + 47, 12, .left, bad, "不在泉水");
    }

    const tabs = [_]struct { t: Tab, name: []const u8 }{
        .{ .t = .all, .name = "全部" },
        .{ .t = .rec, .name = "推荐" },
        .{ .t = .phys, .name = "物理" },
        .{ .t = .mag, .name = "法术" },
        .{ .t = .def, .name = "防御" },
        .{ .t = .misc, .name = "移动/药" },
    };
    for (tabs, 0..) |tb, i| {
        const tr: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(i)) * 74, .y = r.y + 60, .w = 68, .h = if (is_ios) 28 else 22 };
        const sel = s.tab == tb.t;
        u.round(tr, 3, if (sel) ui.rgba(style.ui.moss, 0.75) else ui.rgba(style.ui.slot, 0.8), if (sel) leaf_c else rim_lo, if (sel) 1.2 else 1);
        u.label(tr.x + tr.w / 2, tr.y + tr.h / 2, 12, .center, if (sel) leaf_c else dim, tb.name);
        if (u.button(tr)) h_tab: {
            s.tab = tb.t;
            break :h_tab;
        }
    }

    const focus = if (s.hovered != .none) s.hovered else s.selected;
    var tip: ?data.ItemId = null;
    var tip_y: f32 = 0;
    var y = r.y + 98;
    if (s.tab == .rec) {
        u.label(r.x + 18, y, 14, .left, white, "推荐核心装");
        y += 18;
        var col: usize = 0;
        for (build) |id| {
            const cell: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(col)) * 74, .y = y, .w = 46, .h = 46 };
            drawCell(s, u, g, e, hero, id, cell, open, focus, &tip, &tip_y);
            col += 1;
            if (col == 6) {
                col = 0;
                y += 72;
            }
        }
        if (col > 0) y += 72;
        y += 10;
        u.label(r.x + 18, y, 14, .left, white, "推荐组件与药水");
        y += 18;
        col = 0;
        for (std.enums.values(data.ItemId)) |id| {
            if (id == .none or data.item(id).from.len > 0 or !inTab(.rec, id, build)) continue;
            const cell: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(col)) * 74, .y = y, .w = 46, .h = 46 };
            drawCell(s, u, g, e, hero, id, cell, open, focus, &tip, &tip_y);
            col += 1;
            if (col == 6) {
                col = 0;
                y += 72;
            }
        }
    } else {
        const groups = [_]struct { n: []const u8, full: bool }{ .{ .n = "基础组件", .full = false }, .{ .n = "合成装备", .full = true } };
        for (groups) |grp| {
            var any = false;
            for (std.enums.values(data.ItemId)) |id| {
                if (id != .none and (data.item(id).from.len > 0) == grp.full and inTab(s.tab, id, build)) {
                    any = true;
                    break;
                }
            }
            if (!any) continue;
            u.label(r.x + 18, y, 14, .left, white, grp.n);
            y += 18;
            var col: usize = 0;
            for (std.enums.values(data.ItemId)) |id| {
                if (id == .none or (data.item(id).from.len > 0) != grp.full or !inTab(s.tab, id, build)) continue;
                const cell: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(col)) * 74, .y = y, .w = 46, .h = 46 };
                drawCell(s, u, g, e, hero, id, cell, open, focus, &tip, &tip_y);
                col += 1;
                if (col == 6) {
                    col = 0;
                    y += 72;
                }
            }
            if (col > 0) y += 72;
            y += 10;
        }
    }
    s.hovered = tip orelse .none;
    if (is_ios) {
        // Owned inventory strip at the bottom of the shop panel so players can inspect or sell items.
        const inv_y = r.y + r.h - 54;
        u.label(r.x + 18, inv_y + 20, 12, .left, dim, "已装备");
        for (hero.items, 0..) |id, i| {
            const ir: Rect = .{ .x = r.x + 70 + @as(f32, @floatFromInt(i)) * 46, .y = inv_y + 2, .w = 40, .h = 38 };
            icon(u, ir, id);
            if (id != .none and s.selected == id) u.round(ir, 3, @splat(0), leaf_c, 2);
            if (id != .none and u.button(ir)) s.selected = id;
        }
        const tip_r: Rect = .{ .x = r.x + r.w + 12, .y = r.y, .w = 280, .h = r.h };
        if (s.selected != .none) {
            itemTip(u, s.selected, hero.items, tip_r.x, tip_r.y, .shop, open, hero.gold, false);
            var used: [6]bool = undefined;
            const cost = game.shop.price(hero.items, s.selected, &used);
            const can_buy = game.shop.canBuy(g, e, s.selected);
            const has_owned = countInv(hero.items, s.selected) > 0;
            const bw: f32 = if (has_owned) 134 else 280;
            const buy_r: Rect = .{ .x = tip_r.x, .y = r.y + r.h - 46, .w = bw, .h = 42 };
            u.panel(buy_r);
            u.round(buy_r, 4, if (can_buy) ui.rgba(style.ui.moss, 0.85) else ui.rgba(style.ui.slot, 0.8), if (can_buy) leaf_c else rim_lo, 1.5);
            u.print(buy_r.x + buy_r.w / 2, buy_r.y + 21, 14, .center, if (can_buy) leaf_c else dim, "购买 ● {d:.0}", .{cost});
            if (u.button(buy_r)) {
                if (can_buy) {
                    g.command(e, .{ .buy = s.selected });
                } else if (!open) {
                    s.setMsg("不在泉水");
                } else if (cost > hero.gold) {
                    s.setMsg("金币不足");
                } else {
                    s.setMsg("物品栏已满");
                }
            }
            if (has_owned) {
                const sell_r: Rect = .{ .x = buy_r.x + bw + 12, .y = buy_r.y, .w = 134, .h = 42 };
                u.panel(sell_r);
                u.round(sell_r, 4, if (open) ui.rgba(style.ui.slot, 0.9) else ui.rgba(style.ui.slot, 0.5), if (open) gold_c else rim_lo, 1.2);
                u.label(sell_r.x + sell_r.w / 2, sell_r.y + 21, 14, .center, if (open) gold_c else dim, "出售");
                if (u.button(sell_r) and open) {
                    for (hero.items, 0..) |it, idx| if (it == s.selected) {
                        g.command(e, .{ .sell = @intCast(idx) });
                        break;
                    };
                }
            }
        } else {
            u.panel(tip_r);
            u.label(tip_r.x + tip_r.w / 2, tip_r.y + tip_r.h / 2, 13, .center, dim, "点选左侧装备查看详情与购买");
        }
        // Tapping outside both the shop panel and detail panel closes the shop.
        if (u.clicked and !r.has(u.mx, u.my) and !tip_r.has(u.mx, u.my)) open_flag.* = false;
    } else if (tip) |id| {
        itemTip(u, id, hero.items, r.x + r.w + 10, tip_y, .shop, open, hero.gold, false);
    } else if (s.selected != .none) {
        itemTip(u, s.selected, hero.items, r.x + r.w + 10, r.y, .shop, open, hero.gold, false);
    }
}
