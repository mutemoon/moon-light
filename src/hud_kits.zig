//! Hero passive & signature-resource HUD helpers for all 11 heroes.
const std = @import("std");
const game = @import("sim/game.zig");
const ui = @import("ui.zig");
const icons = @import("icons.zig");
const style = @import("style.zig");
const data = game.data;
const Ui = ui.Ui;
const Rect = ui.Rect;

pub fn passiveFrac(h: *const game.comp.Hero, max_hp: f32) f32 {
    return switch (h.kind) {
        .warden => game.kits.crackFraction(h, max_hp),
        .ash => @as(f32, @floatFromInt(h.kit.ash.stacks)) / @as(f32, @floatFromInt(data.ash.stack_cap)),
        .pyre => if (h.kit.pyre.passive_cd <= 0) 1 else 1 - std.math.clamp(h.kit.pyre.passive_cd / game.kits.pyre.passiveCooldown(h.level), 0, 1),
        .shard => @as(f32, @floatFromInt(h.kit.shard.passive_stacks)) / @as(f32, @floatFromInt(data.shard.stack_cap)),
        .glint => if (h.kit.glint.vital_t > 0) std.math.clamp(h.kit.glint.vital_t / data.glint.vital_refresh, 0, 1) else 0,
        .plume => @as(f32, @floatFromInt(h.kit.plume.stacks)) / @as(f32, @floatFromInt(data.plume.stack_cap)),
        .cord => if (h.kit.cord.shield_cd <= 0) 1 else 1 - std.math.clamp(h.kit.cord.shield_cd / data.cord.shield_cd, 0, 1),
        .grit => if (h.kit.grit.wrath_t > 0) h.kit.grit.wrath_t / data.grit.wrath_dur else 0,
        .soot => if (h.kit.soot.aura_t > 0) h.kit.soot.aura_t / data.soot.stack_dur else @as(f32, @floatFromInt(h.kit.soot.stacks)) / @as(f32, @floatFromInt(data.soot.stack_cap)),
        .storm => if (h.kit.storm.passive_icd <= 0) 1 else 1 - std.math.clamp(h.kit.storm.passive_icd / data.storm.passive_icd, 0, 1),
        .brawl => std.math.clamp(h.kit.brawl.grit / @max(max_hp * data.brawl.grit_cap_pct, 1), 0, 1),
    };
}

pub fn passiveBadge(u: *Ui, h: *const game.comp.Hero, pr: Rect, white: ui.Color) void {
    switch (h.kind) {
        .warden => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d:.0}", .{h.kit.cracks}),
        .ash => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d}", .{h.kit.ash.stacks}),
        .pyre => if (h.kit.pyre.passive_cd > 0) u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d:.0}", .{h.kit.pyre.passive_cd}),
        .shard => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d}", .{h.kit.shard.passive_stacks}),
        .plume => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d}", .{h.kit.plume.stacks}),
        .cord => if (h.kit.cord.shield_cd > 0) u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d:.0}", .{h.kit.cord.shield_cd}),
        .soot => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d}", .{h.kit.soot.stacks}),
        .brawl => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d:.0}", .{h.kit.brawl.grit}),
        else => {},
    }
}

pub fn passiveTip(u: *Ui, h: *const game.comp.Hero, max_hp: f32, col: ui.Color, x: f32, y: f32) void {
    switch (h.kind) {
        .warden => u.print(x, y, 13, .left, col, "当前裂痕 {d:.0} / {d:.0}", .{ h.kit.cracks, max_hp * 0.4 }),
        .ash => u.print(x, y, 13, .left, col, "当前层数 {d} / {d}（+{d:.1} 穿甲）", .{ h.kit.ash.stacks, data.ash.stack_cap, game.kits.ash.lethality(&h.kit.ash) }),
        .pyre => if (h.kit.pyre.passive_cd <= 0) u.label(x, y, 13, .left, col, "焦刃就绪") else u.print(x, y, 13, .left, col, "焦刃冷却 {d:.1} 秒", .{h.kit.pyre.passive_cd}),
        .shard => u.print(x, y, 13, .left, col, "当前聚芒 {d} / {d}", .{ h.kit.shard.passive_stacks, data.shard.stack_cap }),
        .glint => u.label(x, y, 13, .left, col, if (h.kit.glint.r_t > 0) "四鉴全破开启" else "鉴瑕破绽追踪中"),
        .plume => u.print(x, y, 13, .left, col, "瓷鸣 {d} / {d} 层", .{ h.kit.plume.stacks, data.plume.stack_cap }),
        .cord => if (h.kit.cord.shield_cd <= 0) u.label(x, y, 13, .left, col, "应釉护盾就绪") else u.print(x, y, 13, .left, col, "应釉冷却 {d:.1} 秒", .{h.kit.cord.shield_cd}),
        .grit => if (h.kit.grit.wrath_t > 0) u.print(x, y, 13, .left, col, "沸势激活 {d:.1} 秒（+50% AD）", .{h.kit.grit.wrath_t}) else u.label(x, y, 13, .left, col, "叠满 5 层渗裂触发沸势"),
        .soot => if (h.kit.soot.aura_t > 0) u.print(x, y, 13, .left, col, "黑烟光环激活 {d:.1} 秒", .{h.kit.soot.aura_t}) else u.print(x, y, 13, .left, col, "凝壳池 {d:.0}（{d} / 3 层烟）", .{ h.kit.soot.pool, h.kit.soot.stacks }),
        .storm => u.label(x, y, 13, .left, col, if (h.kit.storm.r_t > 0) "天倾巨体激活中" else "涌息肉搏续航"),
        .brawl => u.print(x, y, 13, .left, col, "烈劲 {d:.0} / {d:.0}", .{ h.kit.brawl.grit, max_hp * data.brawl.grit_cap_pct }),
    }
}

pub fn stripFrac(h: anytype, max_hp: f32) f32 {
    return switch (h.kind) {
        .warden => game.kits.crackFraction(h, max_hp),
        .ash => @as(f32, @floatFromInt(h.kit.ash.stacks)) / @as(f32, @floatFromInt(data.ash.stack_cap)),
        .pyre => if (h.kit.pyre.ult_t > 0) h.kit.pyre.ult_t / data.pyre.r_dur else 1 - std.math.clamp(h.kit.pyre.passive_cd / game.kits.pyre.passiveCooldown(h.level), 0, 1),
        .shard => if (h.kit.shard.ult_t > 0) h.kit.shard.ult_t / data.shard.r_dur else @as(f32, @floatFromInt(h.kit.shard.passive_stacks)) / @as(f32, @floatFromInt(data.shard.stack_cap)),
        .glint => if (h.kit.glint.r_t > 0) h.kit.glint.r_t / data.glint.r_dur else if (h.kit.glint.parry_t > 0) h.kit.glint.parry_t / data.glint.parry_dur else 0,
        .plume => @as(f32, @floatFromInt(h.kit.plume.stacks)) / @as(f32, @floatFromInt(data.plume.stack_cap)),
        .cord => if (h.kit.cord.r_arena_t > 0) h.kit.cord.r_arena_t / data.cord.r_arena_dur else 1 - std.math.clamp(h.kit.cord.shield_cd / data.cord.shield_cd, 0, 1),
        .grit => if (h.kit.grit.wrath_t > 0) h.kit.grit.wrath_t / data.grit.wrath_dur else 0,
        .soot => if (h.kit.soot.realm_t > 0) h.kit.soot.realm_t / data.soot.r_dur else std.math.clamp(h.kit.soot.pool / @max(max_hp * data.soot.pool_max_pct, 1), 0, 1),
        .storm => if (h.kit.storm.r_t > 0) h.kit.storm.r_t / data.storm.r_dur else if (h.kit.storm.q_t > 0) h.kit.storm.q_t / data.storm.q_dur else 0,
        .brawl => std.math.clamp(h.kit.brawl.grit / @max(max_hp * data.brawl.grit_cap_pct, 1), 0, 1),
    };
}

pub fn trainChargeLabel(kind: data.HeroKind) []const u8 {
    return switch (kind) {
        .warden => "裂痕拉满",
        .ash => "落灰拉满",
        .pyre => "焦刃就绪",
        .shard => "聚芒拉满",
        .plume => "瓷鸣拉满",
        .soot => "黑烟凝壳",
        .brawl => "烈劲拉满",
        else => "资源就绪",
    };
}

pub fn trainCharge(h: *game.comp.Hero, max_hp: f32) void {
    switch (h.kind) {
        .warden => h.kit.cracks = game.kits.crackCap(max_hp),
        .ash => h.kit.ash.stacks = data.ash.stack_cap,
        .pyre => h.kit.pyre.passive_cd = 0,
        .shard => {
            h.kit.shard.passive_stacks = data.shard.stack_cap;
            h.kit.shard.passive_t = data.shard.stack_dur;
        },
        .glint => h.kit.glint.vital_t = data.glint.vital_refresh,
        .plume => {
            h.kit.plume.stacks = data.plume.stack_cap;
            h.kit.plume.stack_t = data.plume.stack_dur;
        },
        .cord => h.kit.cord.shield_cd = 0,
        .grit => h.kit.grit.wrath_t = data.grit.wrath_dur,
        .soot => {
            h.kit.soot.aura_t = data.soot.stack_dur;
            h.kit.soot.pool = max_hp * data.soot.pool_max_pct;
        },
        .storm => h.kit.storm.passive_icd = 0,
        .brawl => h.kit.brawl.grit = max_hp * data.brawl.grit_cap_pct,
    }
}

pub fn heroSelectExtra(u: *Ui, hovered: *?usize, offset: *usize, card_y: f32, white: ui.Color, leaf_c: ui.Color, rim: ui.Color) ?data.HeroKind {
    const kinds = std.enums.values(data.HeroKind);
    const max_off = kinds.len - 3;
    const pw: f32 = 88;
    const gap: f32 = 5;
    const bw: f32 = 30;
    const strip_w = @as(f32, @floatFromInt(kinds.len)) * pw + @as(f32, @floatFromInt(kinds.len - 1)) * gap;
    const x0 = u.w / 2 - strip_w * 0.5;
    const y = card_y - 44;
    const prev_r: Rect = .{ .x = x0 - bw - 8, .y = y, .w = bw, .h = 34 };
    const next_r: Rect = .{ .x = x0 + strip_w + 8, .y = y, .w = bw, .h = 34 };
    inline for (.{ .{ prev_r, "<", true }, .{ next_r, ">", false } }) |btn| {
        u.panel(btn[0]);
        if (u.hover(btn[0])) u.slab(btn[0], 1);
        u.label(btn[0].x + bw * 0.5, y + 17, 15, .center, white, btn[1]);
        if (u.button(btn[0])) offset.* = if (btn[2]) (if (offset.* > 0) offset.* - 1 else max_off) else (if (offset.* < max_off) offset.* + 1 else 0);
    }
    var picked: ?data.HeroKind = null;
    for (kinds, 0..) |k, idx| {
        const d = data.hero(k);
        const pr: Rect = .{ .x = x0 + @as(f32, @floatFromInt(idx)) * (pw + gap), .y = y, .w = pw, .h = 34 };
        const hov = u.hover(pr);
        const in_win = idx >= offset.* and idx < offset.* + 3;
        u.panel(pr);
        if (hov or in_win) u.slab(pr, if (hov) 2 else 1);
        u.icon(.{ .x = pr.x + 5, .y = pr.y + 5, .w = 24, .h = 24 }, 12, icons.hero(k), d.color, 1, if (in_win) leaf_c else rim);
        u.label(pr.x + 34, pr.y + 17, 13, .left, white, d.name);
        u.label(pr.x + pw - 6, pr.y + 17, 10, .right, ui.rgba(d.color, 1), d.title);
        if (hov) {
            hovered.* = idx;
            if (!in_win) offset.* = @min(if (idx > 0) idx - 1 else 0, max_off);
        }
        if (u.button(pr)) picked = k;
    }
    return picked;
}
