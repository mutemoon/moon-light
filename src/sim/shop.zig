//! Shop transactions: recursive multi-tier recipe deduction, unique item/boot rules, and active dispatch.
const std = @import("std");
const data = @import("data.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const items = @import("items.zig");
const Game = game.Game;
const Entity = types.Entity;
const ItemId = data.ItemId;

fn creditComponents(inv: [6]ItemId, id: ItemId, consumed: *[6]bool) f32 {
    var credit: f32 = 0;
    for (data.item(id).from) |c| {
        // Direct component match first.
        const matched = for (inv, 0..) |have, i| {
            if (have == c and !consumed[i]) {
                consumed[i] = true;
                credit += @floatFromInt(data.item(c).cost);
                break true;
            }
        } else false;
        // Otherwise recursively credit sub-components owned in inventory.
        if (!matched) credit += creditComponents(inv, c, consumed);
    }
    return credit;
}

/// Price after recursively crediting owned components. `consumed[i]` marks slots that would be used up.
pub fn price(inv: [6]ItemId, id: ItemId, consumed: *[6]bool) f32 {
    consumed.* = @splat(false);
    const base: f32 = @floatFromInt(data.item(id).cost);
    return @max(0, base - creditComponents(inv, id, consumed));
}

pub fn canShop(g: *Game, e: Entity) bool {
    const u = g.w.get(e, .unit) orelse return false;
    return g.sandbox or !u.alive or g.inFountain(e);
}

pub fn canBuy(g: *Game, e: Entity, id: ItemId) bool {
    const h = g.w.get(e, .hero) orelse return false;
    if (id == .none or !canShop(g, e)) return false;
    const it = data.item(id);
    var used: [6]bool = undefined;
    if (price(h.items, id, &used) > h.gold) return false;
    // Enforce single-boot rule (upgrading unconsumed boots is disallowed; consuming boots is allowed).
    if (it.tier == .boots) {
        for (h.items, used) |have, c| {
            if (!c and have != .none and data.item(have).tier == .boots) return false;
        }
    }
    // Prevent duplicate Legendary items.
    if (it.tier == .legendary) {
        for (h.items) |have| if (have == id) return false;
    }
    for (h.items, used) |have, c| if (have == .none or c) return true;
    return false;
}

fn pushUndo(h: anytype) void {
    if (h.undo_n == h.undo_buf.len) {
        std.mem.copyForwards(@TypeOf(h.undo_buf[0]), h.undo_buf[0 .. h.undo_buf.len - 1], h.undo_buf[1..]);
        h.undo_n -= 1;
    }
    h.undo_buf[h.undo_n] = .{ .items = h.items, .gold = h.gold };
    h.undo_n += 1;
}

pub fn buy(g: *Game, e: Entity, id: ItemId) void {
    if (!canBuy(g, e, id)) return;
    const h = g.w.get(e, .hero).?;
    pushUndo(h);
    var used: [6]bool = undefined;
    h.gold -= price(h.items, id, &used);
    for (&h.items, used) |*it, c| if (c) {
        it.* = .none;
    };
    for (&h.items) |*it| if (it.* == .none) {
        it.* = id;
        break;
    };
}

pub fn sell(g: *Game, e: Entity, i: u8) void {
    const h = g.w.get(e, .hero) orelse return;
    if (i >= 6 or h.items[i] == .none or !canShop(g, e)) return;
    pushUndo(h);
    const rate: f32 = if (data.item(h.items[i]).tier == .starter) 0.4 else 0.7;
    h.gold += @as(f32, @floatFromInt(data.item(h.items[i]).cost)) * rate;
    h.items[i] = .none;
}

pub fn undo(g: *Game, e: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (!canShop(g, e) or h.undo_n == 0) return;
    h.undo_n -= 1;
    const snap = h.undo_buf[h.undo_n];
    h.items = snap.items;
    h.gold = snap.gold;
}

pub fn use(g: *Game, e: Entity, i: u8) void {
    items.useActive(g, e, i);
}
