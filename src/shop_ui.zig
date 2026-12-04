//! Shop panel, pinned interactive detail drawer (3-tier recipe tree + structured stats), and item badges.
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
const phys_c = ui.rgba(style.ui.physical, 1);
const mag_c = ui.rgba(style.ui.magic, 1);
const line_c = ui.rgba(style.ui.bark_hi, 0.75);
const line_ok = ui.rgba(style.ui.good, 0.85);

pub const Tab = enum { rec, fighter, mage, tank, epic, base, all };
pub const TipMode = enum { shop, inv, board };

pub const State = struct {
    tab: Tab = .rec,
    page: u8 = 0,
    selected: data.ItemId = .none,
    hovered: data.ItemId = .none,
    history: [8]data.ItemId = @splat(.none),
    hist_n: u8 = 0,
    last_click_id: data.ItemId = .none,
    last_click_t: f32 = 0,
    msg: [48]u8 = undefined,
    msg_len: usize = 0,
    msg_t: f32 = 0,

    pub fn tick(s: *State, dt: f32) void {
        s.msg_t = @max(0, s.msg_t - dt);
        s.last_click_t = @max(0, s.last_click_t - dt);
        if (s.last_click_t <= 0) s.last_click_id = .none;
    }
    fn setMsg(s: *State, msg: []const u8) void {
        const n = @min(msg.len, s.msg.len);
        @memcpy(s.msg[0..n], msg[0..n]);
        s.msg_len = n;
        s.msg_t = 1.8;
    }
    pub fn select(s: *State, id: data.ItemId, push_history: bool) void {
        if (id == .none or id == s.selected) return;
        if (push_history and s.selected != .none) {
            if (s.hist_n == s.history.len) {
                std.mem.copyForwards(data.ItemId, s.history[0 .. s.history.len - 1], s.history[1..]);
                s.hist_n -= 1;
            }
            s.history[s.hist_n] = s.selected;
            s.hist_n += 1;
        }
        s.selected = id;
    }
    fn back(s: *State) void {
        if (s.hist_n == 0) return;
        s.hist_n -= 1;
        s.selected = s.history[s.hist_n];
    }
    fn clickItem(s: *State, g: *Game, e: Entity, hero: anytype, id: data.ItemId, open: bool, push_history: bool) void {
        if (s.last_click_id == id and s.last_click_t > 0) {
            s.last_click_id = .none;
            s.last_click_t = 0;
            tryBuy(s, g, e, hero, id, open);
        } else {
            s.last_click_id = id;
            s.last_click_t = 0.35;
            s.select(id, push_history);
        }
    }
};

pub fn icon(u: *Ui, r: Rect, id: data.ItemId) void {
    if (id == .none) return u.slot(r);
    const it = data.item(id);
    const border = if (it.tier == .legendary) gold_c else if (it.from.len > 0) rim else rim_lo;
    u.icon(r, 3, icons.item(id), it.color, 1, border);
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

fn hasBootConflict(inv: [6]data.ItemId, used: *const [6]bool, id: data.ItemId) bool {
    if (data.item(id).tier != .boots) return false;
    for (inv, used.*) |have, c| if (!c and have != .none and data.item(have).tier == .boots) return true;
    return false;
}

fn isDupLegendary(inv: [6]data.ItemId, id: data.ItemId) bool {
    if (data.item(id).tier != .legendary) return false;
    return countInv(inv, id) > 0;
}

fn tryBuy(s: *State, g: *Game, e: Entity, hero: anytype, id: data.ItemId, open: bool) void {
    var used: [6]bool = undefined;
    const cost = game.shop.price(hero.items, id, &used);
    if (game.shop.canBuy(g, e, id)) {
        g.command(e, .{ .buy = id });
    } else if (!open) {
        s.setMsg("不在泉水，无法购买");
    } else if (cost > hero.gold) {
        s.setMsg("金币不足");
    } else if (hasBootConflict(hero.items, &used, id)) {
        s.setMsg("限购一双鞋");
    } else if (isDupLegendary(hero.items, id)) {
        s.setMsg("传说装备不可重复购买");
    } else {
        s.setMsg("物品栏已满");
    }
}

fn isIngredient(target: data.ItemId, id: data.ItemId) bool {
    if (target == .none or id == .none) return false;
    for (data.item(target).from) |f| {
        if (f == id or isIngredient(f, id)) return true;
    }
    return false;
}

fn defaultPick(hero: anytype, build: []const data.ItemId) data.ItemId {
    for (build) |id| {
        if (countInv(hero.items, id) == 0) {
            if (id == .boots) {
                var any_boot = false;
                for (hero.items) |it| if (it != .none and data.item(it).tier == .boots) {
                    any_boot = true;
                };
                if (any_boot) continue;
            }
            return id;
        }
    }
    return if (build.len > 0) build[0] else .dorans_blade;
}

fn tierLabel(it: *const data.Item) []const u8 {
    return switch (it.tier) {
        .starter => if (it.active == .potion) "消耗品 · 主动" else "出门装",
        .basic => "基础组件",
        .boots => if (it.from.len > 0) "二级鞋 · 限购一双" else "基础鞋 · 限购一双",
        .epic => if (it.active != .none) "史诗组件 · 主动" else "史诗组件",
        .legendary => if (it.active != .none) "传说装备 · 主动" else "传说装备",
    };
}

const StatEntry = struct { text: [32]u8 = undefined, len: usize = 0, col: ui.Color = white };

fn collectStats(s: data.Stats, out: *[10]StatEntry) usize {
    var n: usize = 0;
    const add = struct {
        fn push(arr: *[10]StatEntry, idx: *usize, col: ui.Color, comptime fmt: []const u8, args: anytype) void {
            if (idx.* >= arr.len) return;
            const sl = std.fmt.bufPrint(&arr[idx.*].text, fmt, args) catch return;
            arr[idx.*].len = sl.len;
            arr[idx.*].col = col;
            idx.* += 1;
        }
    }.push;
    if (s.ad > 0) add(out, &n, phys_c, "+{d:.0} 攻击力", .{s.ad});
    if (s.ap > 0) add(out, &n, mag_c, "+{d:.0} 法术强度", .{s.ap});
    if (s.hp > 0) add(out, &n, good, "+{d:.0} 生命值", .{s.hp});
    if (s.armor > 0) add(out, &n, good, "+{d:.0} 护甲", .{s.armor});
    if (s.mr > 0) add(out, &n, good, "+{d:.0} 魔法抗性", .{s.mr});
    if (s.haste > 0) add(out, &n, gold_c, "+{d:.0} 技能急速", .{s.haste});
    if (s.as_pct > 0) add(out, &n, phys_c, "+{d:.0}% 攻速", .{s.as_pct * 100});
    if (s.crit > 0) add(out, &n, phys_c, "+{d:.0}% 暴击", .{s.crit * 100});
    if (s.crit_dmg > 0) add(out, &n, phys_c, "+{d:.0}% 暴伤", .{s.crit_dmg * 100});
    if (s.lethality > 0) add(out, &n, phys_c, "+{d:.0} 穿甲", .{s.lethality});
    if (s.armor_pen > 0) add(out, &n, phys_c, "+{d:.0}% 护穿", .{s.armor_pen * 100});
    if (s.magic_pen > 0) add(out, &n, mag_c, "+{d:.0}% 法穿", .{s.magic_pen * 100});
    if (s.lifesteal > 0) add(out, &n, phys_c, "+{d:.1}% 生命偷取", .{s.lifesteal * 100});
    if (s.omnivamp > 0) add(out, &n, mag_c, "+{d:.1}% 全能吸血", .{s.omnivamp * 100});
    if (s.ms > 0) add(out, &n, gold_c, "+{d:.0} 移速", .{s.ms});
    if (s.mp > 0) add(out, &n, mag_c, "+{d:.0} 法力值", .{s.mp});
    if (s.hp_regen > 0) add(out, &n, good, "+{d:.1}/秒 生命回复", .{s.hp_regen});
    if (s.mp_regen > 0) add(out, &n, mag_c, "+{d:.1}/秒 法力回复", .{s.mp_regen});
    return n;
}

/// Extract pure passive/active text from `desc` (skipping the leading "+stats；" clause when structured stats exist).
fn effectText(it: *const data.Item, has_stats: bool) []const u8 {
    if (!has_stats) return it.desc;
    if (it.desc.len > 0 and it.desc[0] == '+') {
        if (std.mem.indexOf(u8, it.desc, "；")) |sep| {
            return it.desc[sep + "；".len ..];
        }
        return "";
    }
    return it.desc;
}

fn drawEffects(u: *Ui, x: f32, y_in: f32, w: f32, it: *const data.Item, text: []const u8) f32 {
    if (text.len == 0) return y_in;
    var y = y_in;
    // Measure total height to draw a crisp recessed effect card.
    var total_lines: usize = 0;
    var clauses: [4][]const u8 = undefined;
    var nc: usize = 0;
    var iter = std.mem.splitSequence(u8, text, "；");
    while (iter.next()) |part| {
        if (part.len == 0 or nc >= clauses.len) continue;
        clauses[nc] = part;
        nc += 1;
        total_lines += u.labelWrap(0, 0, 12, w - 16, 16, white, part, false);
    }
    if (nc == 0) return y;
    const card_h = @as(f32, @floatFromInt(total_lines)) * 16 + @as(f32, @floatFromInt(nc - 1)) * 5 + 14;
    u.round(.{ .x = x, .y = y, .w = w, .h = card_h }, 4, ui.rgba(style.ui.slot, 0.72), ui.rgba(style.ui.bark, 0.6), 1);
    var cy = y + 11;
    for (clauses[0..nc]) |part| {
        const is_act = std.mem.startsWith(u8, part, "主动") or (it.active != .none and std.mem.indexOf(u8, part, "主动") != null);
        const col = if (is_act) leaf_c else white;
        const lines = u.labelWrap(x + 8, cy, 12, w - 16, 16, col, part, true);
        cy += @as(f32, @floatFromInt(lines)) * 16 + 5;
    }
    y += card_h + 8;
    return y;
}

fn inTab(tab: Tab, id: data.ItemId, build: []const data.ItemId) bool {
    if (id == .none) return false;
    const it = data.item(id);
    const s = it.stats;
    return switch (tab) {
        .all => true,
        .rec => blk: {
            for (build) |b| if (b == id or isIngredient(b, id)) break :blk true;
            break :blk id == .potion;
        },
        .fighter => it.tier == .legendary and (s.ad > 0 or s.as_pct > 0 or s.crit > 0 or s.lethality > 0 or it.passive == .steraks_gage),
        .mage => it.tier == .legendary and s.ap > 0,
        .tank => it.tier == .legendary and s.ad == 0 and s.ap == 0 and it.passive != .steraks_gage,
        .epic => it.tier == .epic,
        .base => it.tier == .starter or it.tier == .basic or it.tier == .boots,
    };
}

/// Floating tooltip for HUD inventory slots and Tab scoreboard (structured stats + effect card).
pub fn itemTip(u: *Ui, id: data.ItemId, inv: [6]data.ItemId, ax: f32, ay: f32, mode: TipMode, can_shop: bool, gold: f32, above: bool) void {
    const it = data.item(id);
    const w: f32 = 296;
    var st_buf: [10]StatEntry = undefined;
    const st_n = collectStats(it.stats, &st_buf);
    const eff = effectText(it, st_n > 0);
    const stat_rows: usize = (st_n + 1) / 2;
    var eff_h: f32 = 0;
    if (eff.len > 0) {
        var lines: usize = 0;
        var nc: usize = 0;
        var iter = std.mem.splitSequence(u8, eff, "；");
        while (iter.next()) |part| {
            if (part.len == 0 or nc >= 4) continue;
            nc += 1;
            lines += u.labelWrap(0, 0, 12, w - 40, 16, white, part, false);
        }
        if (nc > 0) eff_h = @as(f32, @floatFromInt(lines)) * 16 + @as(f32, @floatFromInt(nc - 1)) * 5 + 22;
    }
    var used: [6]bool = undefined;
    const cost = game.shop.price(inv, id, &used);
    const h: f32 = 46 + @as(f32, @floatFromInt(stat_rows)) * 17 + (if (stat_rows > 0) @as(f32, 6) else 0) + eff_h + (if (mode == .inv) @as(f32, 18) else 4);
    const rx = std.math.clamp(ax, 8, u.w - w - 8);
    const ry = std.math.clamp(if (above) ay - h else ay, 8, u.h - h - 8);
    u.panel(.{ .x = rx, .y = ry, .w = w, .h = h });

    icon(u, .{ .x = rx + 12, .y = ry + 10, .w = 26, .h = 26 }, id);
    u.print(rx + 44, ry + 18, 14, .left, white, "{s}", .{it.name});
    u.label(rx + 44, ry + 32, 10, .left, dim, tierLabel(it));
    switch (mode) {
        .shop => u.print(rx + w - 12, ry + 22, 13, .right, if (cost <= gold) gold_c else bad, "● {d:.0}", .{cost}),
        .inv => {
            const rate: f32 = if (it.tier == .starter) 0.4 else 0.7;
            u.print(rx + w - 12, ry + 22, 12, .right, gold_c, "售出 +{d:.0}", .{@as(f32, @floatFromInt(it.cost)) * rate});
        },
        .board => u.print(rx + w - 12, ry + 22, 12, .right, gold_c, "● {d}", .{it.cost}),
    }

    var cy = ry + 48;
    for (st_buf[0..st_n], 0..) |se, i| {
        const col_x = rx + 12 + @as(f32, @floatFromInt(i % 2)) * ((w - 24) * 0.5);
        u.label(col_x, cy + @as(f32, @floatFromInt(i / 2)) * 17, 12, .left, se.col, se.text[0..se.len]);
    }
    if (stat_rows > 0) cy += @as(f32, @floatFromInt(stat_rows)) * 17 + 4;
    cy = drawEffects(u, rx + 12, cy, w - 24, it, eff);
    if (mode == .inv) {
        const hint = if (it.active != .none) "左键使用 · 泉水内右键出售" else if (can_shop) "右键出售" else "回泉水后可右键出售";
        u.label(rx + 12, cy + 4, 10, .left, dim, hint);
    }
}

/// Interactive 3-tier visual recipe tree inside the right-hand detail drawer.
fn drawTree(s: *State, u: *Ui, g: *Game, e: Entity, hero: anytype, id: data.ItemId, x: f32, y_in: f32, w: f32, open: bool, hover_node: *?data.ItemId) f32 {
    const it = data.item(id);
    if (it.from.len == 0) return y_in;
    var y = y_in;
    u.label(x, y + 6, 11, .left, dim, "合成路线（左键查详情 · 右键/双击直购小件）");
    y += 16;

    // Determine whether any direct child has sub-components (3-tier vs 2-tier).
    var has_tier3 = false;
    for (it.from) |c| if (data.item(c).from.len > 0) {
        has_tier3 = true;
    };
    const box_h: f32 = if (has_tier3) 144 else 94;
    u.round(.{ .x = x, .y = y, .w = w, .h = box_h }, 4, ui.rgba(style.ui.slot, 0.55), ui.rgba(style.ui.bark, 0.55), 1);

    // Track owned inventory matches so owned nodes light up green without double-counting.
    var matched: [6]bool = @splat(false);
    const root_sz: f32 = 30;
    const root_cx = x + w * 0.5;
    const root_y = y + 6;
    const root_r: Rect = .{ .x = root_cx - root_sz * 0.5, .y = root_y, .w = root_sz, .h = root_sz };
    icon(u, root_r, id);
    if (countInv(hero.items, id) > 0) u.round(root_r, 3, @splat(0), good, 1.5);

    const n1 = it.from.len;
    const c1_sz: f32 = 28;
    const c1_y = root_y + root_sz + 14;
    const bus1_y = root_y + root_sz + 7;
    const slot_w = (w - 16) / @as(f32, @floatFromInt(n1));

    // Vertical drop from root to horizontal bus.
    u.rect(.{ .x = root_cx - 0.75, .y = root_y + root_sz, .w = 1.5, .h = 7 }, line_c);
    if (n1 > 1) {
        const left_cx = x + 8 + slot_w * 0.5;
        const right_cx = x + 8 + slot_w * (@as(f32, @floatFromInt(n1)) - 0.5);
        u.rect(.{ .x = left_cx, .y = bus1_y - 0.75, .w = right_cx - left_cx, .h = 1.5 }, line_c);
    }

    for (it.from, 0..) |c1, i| {
        const cx = x + 8 + slot_w * (@as(f32, @floatFromInt(i)) + 0.5);
        const owned1 = for (hero.items, 0..) |have, slot| {
            if (have == c1 and !matched[slot]) {
                matched[slot] = true;
                break true;
            }
        } else false;

        u.rect(.{ .x = cx - 0.75, .y = bus1_y, .w = 1.5, .h = c1_y - bus1_y }, if (owned1) line_ok else line_c);
        const r1: Rect = .{ .x = cx - c1_sz * 0.5, .y = c1_y, .w = c1_sz, .h = c1_sz };
        var used1: [6]bool = undefined;
        const cost1 = game.shop.price(hero.items, c1, &used1);
        const buy1 = game.shop.canBuy(g, e, c1);
        icon(u, r1, c1);
        if (owned1) {
            u.round(r1, 3, @splat(0), good, 1.8);
            u.shadowed(r1.x + r1.w - 2, r1.y + 7, 9, .right, good, "✓", .{});
        } else if (buy1) {
            u.round(r1, 3, @splat(0), leaf_c, 1.4);
        } else {
            u.round(r1, 3, ui.rgba(style.ink, 0.35), @splat(0), 0);
        }
        if (u.hover(r1)) hover_node.* = c1;
        if (u.button(r1)) s.clickItem(g, e, hero, c1, open, true);
        if (u.rbutton(r1)) tryBuy(s, g, e, hero, c1, open);

        const subs = data.item(c1).from;
        if (subs.len > 0) {
            const c2_sz: f32 = 22;
            const c2_y = c1_y + c1_sz + 14;
            const bus2_y = c1_y + c1_sz + 7;
            const sub_step = @min(28.0, (slot_w - 6) / @as(f32, @floatFromInt(subs.len)));
            const span = sub_step * @as(f32, @floatFromInt(subs.len - 1));
            const start_x = cx - span * 0.5;
            u.rect(.{ .x = cx - 0.75, .y = c1_y + c1_sz, .w = 1.5, .h = 7 }, if (owned1) line_ok else line_c);
            if (subs.len > 1) u.rect(.{ .x = start_x, .y = bus2_y - 0.75, .w = span, .h = 1.5 }, if (owned1) line_ok else line_c);

            for (subs, 0..) |c2, j| {
                const sx = start_x + sub_step * @as(f32, @floatFromInt(j));
                const owned2 = if (owned1) true else for (hero.items, 0..) |have, slot| {
                    if (have == c2 and !matched[slot]) {
                        matched[slot] = true;
                        break true;
                    }
                } else false;
                u.rect(.{ .x = sx - 0.75, .y = bus2_y, .w = 1.5, .h = c2_y - bus2_y }, if (owned2) line_ok else line_c);
                const r2: Rect = .{ .x = sx - c2_sz * 0.5, .y = c2_y, .w = c2_sz, .h = c2_sz };
                const buy2 = !owned2 and game.shop.canBuy(g, e, c2);
                icon(u, r2, c2);
                if (owned1) {
                    u.round(r2, 3, ui.rgba(style.ink, 0.45), good, 1);
                } else if (owned2) {
                    u.round(r2, 3, @splat(0), good, 1.5);
                    u.shadowed(r2.x + r2.w - 1, r2.y + 6, 8, .right, good, "✓", .{});
                } else if (buy2) {
                    u.round(r2, 3, @splat(0), leaf_c, 1.2);
                } else {
                    u.round(r2, 3, ui.rgba(style.ink, 0.35), @splat(0), 0);
                }
                if (u.hover(r2)) hover_node.* = c2;
                if (u.button(r2)) s.clickItem(g, e, hero, c2, open, true);
                if (u.rbutton(r2)) tryBuy(s, g, e, hero, c2, open);
                if (!owned2) u.print(sx, c2_y + c2_sz + 8, 9, .center, if (buy2) gold_c else dim, "{d}", .{data.item(c2).cost});
            }
        } else {
            const label_col = if (owned1) good else if (buy1) gold_c else dim;
            if (owned1) u.label(cx, c1_y + c1_sz + 9, 10, .center, good, "已拥有") else u.print(cx, c1_y + c1_sz + 9, 10, .center, label_col, "{d:.0}", .{cost1});
        }
    }
    return y + box_h + 8;
}

/// Pinned right-hand detail drawer: Identity -> Builds Into -> 3-tier Tree -> Stats -> Effects -> Buy/Sell CTA.
fn drawDetail(s: *State, u: *Ui, g: *Game, e: Entity, hero: anytype, id: data.ItemId, r: Rect, open: bool) void {
    u.panel(r);
    const it = data.item(id);
    const pad: f32 = 14;
    const iw = r.w - pad * 2;
    var y = r.y + 12;

    // 1. Header: Back button + Icon + Name + Tier + Price.
    var hx = r.x + pad;
    if (s.hist_n > 0) {
        const br: Rect = .{ .x = hx, .y = y + 4, .w = 24, .h = 26 };
        u.round(br, 3, ui.rgba(style.ui.slot, 0.9), leaf_c, 1);
        u.label(br.x + 12, br.y + 13, 13, .center, leaf_c, "←");
        if (u.button(br)) s.back();
        hx += 30;
    }
    icon(u, .{ .x = hx, .y = y, .w = 34, .h = 34 }, id);
    u.print(hx + 42, y + 11, 15, .left, white, "{s}", .{it.name});
    u.label(hx + 42, y + 27, 10, .left, if (it.active != .none) leaf_c else dim, tierLabel(it));

    var used: [6]bool = undefined;
    const cost = game.shop.price(hero.items, id, &used);
    if (cost < @as(f32, @floatFromInt(it.cost))) {
        u.print(r.x + r.w - pad, y + 11, 14, .right, if (cost <= hero.gold) gold_c else bad, "● {d:.0}", .{cost});
        u.print(r.x + r.w - pad, y + 27, 10, .right, dim, "原价 {d}", .{it.cost});
    } else {
        u.print(r.x + r.w - pad, y + 17, 14, .right, if (cost <= hero.gold) gold_c else bad, "● {d}", .{it.cost});
    }
    y += 44;

    // 2. Builds Into strip (clickable upward jump).
    var into: [8]data.ItemId = undefined;
    var into_n: usize = 0;
    for (std.enums.values(data.ItemId)) |cand| {
        if (cand == .none or into_n >= into.len) continue;
        for (data.item(cand).from) |f| if (f == id) {
            into[into_n] = cand;
            into_n += 1;
            break;
        };
    }
    var hover_node: ?data.ItemId = null;
    if (into_n > 0) {
        u.label(r.x + pad, y + 5, 11, .left, dim, "可合成（点击跳转）");
        y += 14;
        const step = @min(36.0, iw / @as(f32, @floatFromInt(into_n)));
        for (into[0..into_n], 0..) |target, idx| {
            const tr: Rect = .{ .x = r.x + pad + @as(f32, @floatFromInt(idx)) * step, .y = y, .w = 28, .h = 28 };
            icon(u, tr, target);
            if (u.hover(tr)) {
                u.round(tr, 3, @splat(0), gold_c, 1.5);
                hover_node = target;
            }
            if (u.button(tr)) s.clickItem(g, e, hero, target, open, true);
            if (u.rbutton(tr)) tryBuy(s, g, e, hero, target, open);
        }
        y += 36;
    }

    // 3. Interactive 3-tier recipe tree.
    y = drawTree(s, u, g, e, hero, id, r.x + pad, y, iw, open, &hover_node);
    if (hover_node) |nid| {
        var nu: [6]bool = undefined;
        const nc = game.shop.price(hero.items, nid, &nu);
        u.print(r.x + pad, y - 1, 10, .left, gold_c, "{s} · ● {d:.0}（左键查看 / 右键直购）", .{ data.item(nid).name, nc });
        y += 12;
    }

    // 4. Structured 2-column stats + Active/Passive effect card.
    var st_buf: [10]StatEntry = undefined;
    const st_n = collectStats(it.stats, &st_buf);
    if (st_n > 0) {
        const col_w = iw * 0.5;
        for (st_buf[0..st_n], 0..) |se, i| {
            u.label(r.x + pad + @as(f32, @floatFromInt(i % 2)) * col_w, y + 6 + @as(f32, @floatFromInt(i / 2)) * 17, 12, .left, se.col, se.text[0..se.len]);
        }
        y += @as(f32, @floatFromInt((st_n + 1) / 2)) * 17 + 8;
    }
    const eff = effectText(it, st_n > 0);
    _ = drawEffects(u, r.x + pad, y, iw, it, eff);

    // 5. Bottom CTA bar: Buy (with exact shortfall / status) + Sell if owned.
    const can_buy = game.shop.canBuy(g, e, id);
    const has_owned = countInv(hero.items, id) > 0;
    const btn_y = r.y + r.h - 48;
    const btn_h: f32 = 36;
    const sell_w: f32 = if (has_owned) 98 else 0;
    const buy_w: f32 = iw - (if (has_owned) sell_w + 8 else 0);
    const buy_r: Rect = .{ .x = r.x + pad, .y = btn_y, .w = buy_w, .h = btn_h };
    u.round(buy_r, 4, if (can_buy) ui.rgba(style.ui.moss, 0.88) else ui.rgba(style.ui.slot, 0.85), if (can_buy) leaf_c else rim_lo, 1.5);
    if (can_buy) {
        u.print(buy_r.x + buy_r.w * 0.5, buy_r.y + btn_h * 0.5, 14, .center, leaf_c, "购买 ● {d:.0}", .{cost});
    } else if (!open) {
        u.label(buy_r.x + buy_r.w * 0.5, buy_r.y + btn_h * 0.5, 13, .center, bad, "需回泉水购买");
    } else if (isDupLegendary(hero.items, id)) {
        u.label(buy_r.x + buy_r.w * 0.5, buy_r.y + btn_h * 0.5, 13, .center, dim, "已拥有（唯一）");
    } else if (hasBootConflict(hero.items, &used, id)) {
        u.label(buy_r.x + buy_r.w * 0.5, buy_r.y + btn_h * 0.5, 13, .center, bad, "限购一双鞋");
    } else if (cost > hero.gold) {
        u.print(buy_r.x + buy_r.w * 0.5, buy_r.y + btn_h * 0.5, 13, .center, bad, "还差 {d:.0} 金", .{@ceil(cost - hero.gold)});
    } else {
        u.label(buy_r.x + buy_r.w * 0.5, buy_r.y + btn_h * 0.5, 13, .center, bad, "物品栏已满");
    }
    if (u.button(buy_r)) tryBuy(s, g, e, hero, id, open);

    if (has_owned) {
        const rate: f32 = if (it.tier == .starter) 0.4 else 0.7;
        const refund = @as(f32, @floatFromInt(it.cost)) * rate;
        const sell_r: Rect = .{ .x = buy_r.x + buy_w + 8, .y = btn_y, .w = sell_w, .h = btn_h };
        u.round(sell_r, 4, if (open) ui.rgba(style.ui.slot, 0.92) else ui.rgba(style.ui.slot, 0.5), if (open) gold_c else rim_lo, 1.2);
        u.print(sell_r.x + sell_r.w * 0.5, sell_r.y + btn_h * 0.5, 12, .center, if (open) gold_c else dim, "出售 +{d:.0}", .{refund});
        if (u.button(sell_r) and open) {
            for (hero.items, 0..) |have, idx| if (have == id) {
                g.command(e, .{ .sell = @intCast(idx) });
                break;
            };
        }
    }
}

fn drawCell(s: *State, u: *Ui, g: *Game, e: Entity, hero: anytype, id: data.ItemId, cell: Rect, open: bool, focus: data.ItemId, hov: *?data.ItemId) void {
    var used: [6]bool = undefined;
    const cost = game.shop.price(hero.items, id, &used);
    const it = data.item(id);
    const owned = countInv(hero.items, id);
    const afford = cost <= hero.gold;
    const buyable = game.shop.canBuy(g, e, id);
    icon(u, cell, id);
    if (it.active != .none) u.shadowed(cell.x + 3, cell.y + 7, 8, .left, leaf_c, "主", .{});
    if (!buyable) u.round(cell, 3, ui.rgba(style.ink, 0.45), @splat(0), 0);
    if (s.selected == id) {
        u.round(cell, 3, @splat(0), leaf_c, 2);
    } else if (focus != .none and (isIngredient(focus, id) or isIngredient(id, focus))) {
        u.round(cell, 3, @splat(0), gold_c, 1.5);
    }
    if (owned > 0) {
        const badge: Rect = .{ .x = cell.x + cell.w - 15, .y = cell.y - 2, .w = 17, .h = 13 };
        u.round(badge, 3, ui.rgba(style.ui.moss, 0.95), leaf_c, 1);
        if (owned == 1) u.label(badge.x + 8.5, badge.y + 6.5, 9, .center, leaf_c, "✓") else u.print(badge.x + 8.5, badge.y + 6.5, 9, .center, leaf_c, "×{d}", .{owned});
    }
    const price_col = if (buyable) gold_c else if (!afford) bad else dim;
    u.print(cell.x + cell.w / 2, cell.y + cell.h + 9, 10, .center, price_col, "{d:.0}", .{cost});

    if (u.hover(cell)) hov.* = id;
    if (u.button(cell)) s.clickItem(g, e, hero, id, open, false);
    if (u.rbutton(cell)) tryBuy(s, g, e, hero, id, open);
}

pub fn draw(s: *State, open_flag: *bool, u: *Ui, g: *Game) void {
    const e = g.player;
    const hero = g.w.get(e, .hero).?;
    const build = data.hero(hero.kind).build;
    if (s.selected == .none) s.selected = defaultPick(hero, build);

    const cols: usize = if (is_ios) 6 else 8;
    const cell_s: f32 = 44;
    const step_x: f32 = 72;
    const step_y: f32 = 62;
    const pw: f32 = if (is_ios) 464 else 606;
    const dw: f32 = if (is_ios) 316 else 336;
    const ph: f32 = if (is_ios) 524 else 544;
    const gap: f32 = 10;
    const total_w = pw + gap + dw;

    const r: Rect = if (is_ios) blk: {
        u.captured = true;
        u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui.rgba(style.ink, 0.58));
        const sx = u.safe_left + (u.w - u.safe_left - u.safe_right - total_w) * 0.5;
        const sy = 56 + u.safe_top + @max(0, (u.h - 56 - u.safe_top - u.safe_bottom - ph) * 0.5);
        break :blk .{ .x = sx, .y = sy, .w = pw, .h = ph };
    } else .{ .x = @max(12, (u.w - total_w) * 0.5), .y = @max(38, (u.h - 112 - ph) * 0.5 + 16), .w = pw, .h = ph };
    const detail_r: Rect = .{ .x = r.x + r.w + gap, .y = r.y, .w = dw, .h = ph };

    u.panel(r);
    u.label(r.x + 18, r.y + 22, 19, .left, leaf_c, "装备商店");
    const open = game.shop.canShop(g, e);
    const can_undo = open and hero.undo_n > 0;
    const btn_h: f32 = if (is_ios) 32 else 24;
    const undo_r: Rect = .{ .x = r.x + r.w - (if (is_ios) @as(f32, 118) else 86), .y = r.y + 10, .w = if (is_ios) 64 else 44, .h = btn_h };
    u.round(undo_r, 3, if (can_undo) ui.rgba(style.ui.moss, 0.7) else ui.rgba(style.ui.slot, 0.8), if (can_undo) leaf_c else rim_lo, 1);
    u.label(undo_r.x + undo_r.w / 2, undo_r.y + btn_h / 2, 12, .center, if (can_undo) leaf_c else dim, "撤销");
    if (u.button(undo_r) and can_undo) g.command(e, .undo);
    u.print(r.x + r.w - (if (is_ios) @as(f32, 128) else 96), r.y + 22, 15, .right, gold_c, "● {d:.0}", .{@floor(hero.gold)});
    const close: Rect = .{ .x = r.x + r.w - (if (is_ios) @as(f32, 46) else 34), .y = r.y + 10, .w = if (is_ios) 36 else btn_h, .h = btn_h };
    u.slot(close);
    u.label(close.x + close.w / 2, close.y + btn_h / 2, 16, .center, white, "×");
    if (u.button(close)) open_flag.* = false;

    if (s.msg_t > 0) {
        u.label(r.x + 18, r.y + 44, 12, .left, bad, s.msg[0..s.msg_len]);
    } else if (!open) {
        u.label(r.x + 18, r.y + 44, 11, .left, bad, "不在泉水 · 左键查看详情与合成树");
    } else {
        u.label(r.x + 18, r.y + 44, 11, .left, dim, "左键锁定详情 · 双击/右键直接购买 · 右侧树中可直买小件");
    }

    const tabs = [_]struct { t: Tab, name: []const u8 }{
        .{ .t = .rec, .name = "推荐" },
        .{ .t = .fighter, .name = "战士" },
        .{ .t = .mage, .name = "法系" },
        .{ .t = .tank, .name = "坦克" },
        .{ .t = .epic, .name = "史诗" },
        .{ .t = .base, .name = "基础/鞋" },
        .{ .t = .all, .name = "全部" },
    };
    const tw: f32 = (r.w - 36 - @as(f32, @floatFromInt(tabs.len - 1)) * 6) / @as(f32, @floatFromInt(tabs.len));
    for (tabs, 0..) |tb, i| {
        const tr: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(i)) * (tw + 6), .y = r.y + 56, .w = tw, .h = if (is_ios) 28 else 22 };
        const sel = s.tab == tb.t;
        u.round(tr, 3, if (sel) ui.rgba(style.ui.moss, 0.75) else ui.rgba(style.ui.slot, 0.8), if (sel) leaf_c else rim_lo, if (sel) 1.2 else 1);
        u.label(tr.x + tr.w / 2, tr.y + tr.h / 2, 11, .center, if (sel) leaf_c else dim, tb.name);
        if (u.button(tr)) {
            s.tab = tb.t;
            s.page = 0;
        }
    }

    const focus = if (s.hovered != .none) s.hovered else s.selected;
    var hov: ?data.ItemId = null;
    var y = r.y + 92;
    const max_y = r.y + r.h - (if (is_ios) @as(f32, 64) else 34);

    if (s.tab == .rec) {
        u.label(r.x + 18, y, 13, .left, leaf_c, "核心出装顺序");
        y += 16;
        var col: usize = 0;
        for (build) |id| {
            const cell: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(col)) * step_x, .y = y, .w = cell_s, .h = cell_s };
            drawCell(s, u, g, e, hero, id, cell, open, focus, &hov);
            col += 1;
            if (col == cols) {
                col = 0;
                y += step_y;
            }
        }
        if (col > 0) y += step_y;
        y += 6;
        u.label(r.x + 18, y, 13, .left, white, "常用史诗与基础组件");
        y += 16;
        col = 0;
        for (std.enums.values(data.ItemId)) |id| {
            if (id == .none or !inTab(.rec, id, build)) continue;
            const in_build = for (build) |b| {
                if (b == id) break true;
            } else false;
            if (in_build) continue;
            if (y + cell_s + 14 > max_y) break;
            const cell: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(col)) * step_x, .y = y, .w = cell_s, .h = cell_s };
            drawCell(s, u, g, e, hero, id, cell, open, focus, &hov);
            col += 1;
            if (col == cols) {
                col = 0;
                y += step_y;
            }
        }
    } else if (s.tab == .all) {
        var list: [64]data.ItemId = undefined;
        var n: usize = 0;
        for (std.enums.values(data.ItemId)) |id| if (id != .none) {
            list[n] = id;
            n += 1;
        };
        const per_page: usize = cols * 6;
        const pages: usize = (n + per_page - 1) / per_page;
        if (s.page >= pages) s.page = 0;
        const start = @as(usize, s.page) * per_page;
        const end = @min(n, start + per_page);
        var col: usize = 0;
        for (list[start..end]) |id| {
            const cell: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(col)) * step_x, .y = y, .w = cell_s, .h = cell_s };
            drawCell(s, u, g, e, hero, id, cell, open, focus, &hov);
            col += 1;
            if (col == cols) {
                col = 0;
                y += step_y;
            }
        }
        const py = r.y + r.h - (if (is_ios) @as(f32, 84) else 32);
        const prev_r: Rect = .{ .x = r.x + r.w / 2 - 96, .y = py, .w = 64, .h = 22 };
        const next_r: Rect = .{ .x = r.x + r.w / 2 + 32, .y = py, .w = 64, .h = 22 };
        u.round(prev_r, 3, ui.rgba(style.ui.slot, 0.85), if (s.page > 0) leaf_c else rim_lo, 1);
        u.label(prev_r.x + 32, prev_r.y + 11, 11, .center, if (s.page > 0) white else dim, "上一页");
        if (u.button(prev_r) and s.page > 0) s.page -= 1;
        u.print(r.x + r.w / 2, py + 11, 11, .center, dim, "{d}/{d}", .{ s.page + 1, pages });
        u.round(next_r, 3, ui.rgba(style.ui.slot, 0.85), if (s.page + 1 < pages) leaf_c else rim_lo, 1);
        u.label(next_r.x + 32, next_r.y + 11, 11, .center, if (s.page + 1 < pages) white else dim, "下一页");
        if (u.button(next_r) and s.page + 1 < pages) s.page += 1;
    } else if (s.tab == .base) {
        const groups = [_]struct { n: []const u8, tier: data.Tier }{
            .{ .n = "出门与消耗", .tier = .starter },
            .{ .n = "鞋子（限购一双）", .tier = .boots },
            .{ .n = "基础组件", .tier = .basic },
        };
        for (groups) |grp| {
            u.label(r.x + 18, y, 13, .left, white, grp.n);
            y += 16;
            var col: usize = 0;
            for (std.enums.values(data.ItemId)) |id| {
                if (id == .none or data.item(id).tier != grp.tier) continue;
                const cell: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(col)) * step_x, .y = y, .w = cell_s, .h = cell_s };
                drawCell(s, u, g, e, hero, id, cell, open, focus, &hov);
                col += 1;
                if (col == cols) {
                    col = 0;
                    y += step_y;
                }
            }
            if (col > 0) y += step_y;
            y += 4;
        }
    } else {
        var col: usize = 0;
        for (std.enums.values(data.ItemId)) |id| {
            if (!inTab(s.tab, id, build)) continue;
            const cell: Rect = .{ .x = r.x + 18 + @as(f32, @floatFromInt(col)) * step_x, .y = y, .w = cell_s, .h = cell_s };
            drawCell(s, u, g, e, hero, id, cell, open, focus, &hov);
            col += 1;
            if (col == cols) {
                col = 0;
                y += step_y;
            }
        }
    }
    s.hovered = hov orelse .none;

    // Subtle hover preview strip at bottom of left panel (never hijacks right detail drawer).
    if (!is_ios) {
        if (hov) |hid| if (hid != s.selected) {
            var hu: [6]bool = undefined;
            const hc = game.shop.price(hero.items, hid, &hu);
            u.print(r.x + 18, r.y + r.h - 14, 11, .left, gold_c, "悬停：{s}  ● {d:.0}  （左键查看详情 / 右键直购）", .{ data.item(hid).name, hc });
        };
    } else {
        const inv_y = r.y + r.h - 54;
        u.label(r.x + 18, inv_y + 20, 12, .left, dim, "已装备");
        for (hero.items, 0..) |id, i| {
            const ir: Rect = .{ .x = r.x + 70 + @as(f32, @floatFromInt(i)) * 46, .y = inv_y + 2, .w = 40, .h = 38 };
            icon(u, ir, id);
            if (id != .none and s.selected == id) u.round(ir, 3, @splat(0), leaf_c, 2);
            if (id != .none and u.button(ir)) s.select(id, true);
        }
    }

    // Always render the pinned interactive detail drawer on the right!
    drawDetail(s, u, g, e, hero, s.selected, detail_r, open);

    if (is_ios and u.clicked and !r.has(u.mx, u.my) and !detail_r.has(u.mx, u.my)) open_flag.* = false;
}
