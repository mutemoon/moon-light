//! Hero passive, signature-resource, status pills, and training charge helpers for all 160 heroes.
const std = @import("std");
const game = @import("sim/game.zig");
const ui = @import("ui.zig");
const style = @import("style.zig");
const data = game.data;
const Game = game.Game;
const Ui = ui.Ui;
const Rect = ui.Rect;

pub fn resourceColor(r: data.ResourceKind) ui.Color {
    return switch (r) {
        .mana => ui.rgba(style.ui.mp, 1),
        .energy => ui.rgba(style.ui.xp, 1),
        .fury, .ferocity => ui.rgba(style.ui.bad, 1),
        .heat => ui.rgba(style.ui.physical, 1),
        .flow => ui.rgba(style.moon, 1),
        .ammo => ui.rgba(style.ui.honey, 1),
        .none => ui.rgba(style.ui.dim, 1),
    };
}

pub fn resourceLabel(r: data.ResourceKind) []const u8 {
    return switch (r) {
        .mana => "法力",
        .energy => "能量",
        .fury => "怒气",
        .heat => "热量",
        .flow => "剑意",
        .ferocity => "残暴",
        .ammo => "弹药",
        .none => "无消耗",
    };
}

pub fn passiveFrac(h: *const game.comp.Hero, max_hp: f32) f32 {
    return switch (@intFromEnum(h.kind)) {
        0 => game.kits.crackFraction(h, max_hp),
        1 => @as(f32, @floatFromInt(h.kit.ash.stacks)) / @as(f32, @floatFromInt(data.ash.stack_cap)),
        2 => if (h.kit.pyre.passive_cd <= 0) 1 else 1 - std.math.clamp(h.kit.pyre.passive_cd / game.kits.pyre.passiveCooldown(h.level), 0, 1),
        3 => @as(f32, @floatFromInt(h.kit.shard.passive_stacks)) / @as(f32, @floatFromInt(data.shard.stack_cap)),
        4 => if (h.kit.glint.vital_t > 0) std.math.clamp(h.kit.glint.vital_t / data.glint.vital_refresh, 0, 1) else 0,
        5 => @as(f32, @floatFromInt(h.kit.plume.stacks)) / @as(f32, @floatFromInt(data.plume.stack_cap)),
        6 => if (h.kit.cord.shield_cd <= 0) 1 else 1 - std.math.clamp(h.kit.cord.shield_cd / data.cord.shield_cd, 0, 1),
        7 => if (h.kit.grit.wrath_t > 0) h.kit.grit.wrath_t / data.grit.wrath_dur else 0,
        8 => if (h.kit.soot.aura_t > 0) h.kit.soot.aura_t / data.soot.stack_dur else @as(f32, @floatFromInt(h.kit.soot.stacks)) / @as(f32, @floatFromInt(data.soot.stack_cap)),
        9 => if (h.kit.storm.passive_icd <= 0) 1 else 1 - std.math.clamp(h.kit.storm.passive_icd / data.storm.passive_icd, 0, 1),
        10 => std.math.clamp(h.kit.brawl.grit / @max(max_hp * data.brawl.grit_cap_pct, 1), 0, 1),
        else => blk: {
            const d = &h.kit.dyn;
            if (d.stacks.count > 0) break :blk std.math.clamp(@as(f32, @floatFromInt(d.stacks.count)) / 5.0, 0, 1);
            if (d.channel.active and d.channel.dur > 0) break :blk std.math.clamp(d.channel.t / d.channel.dur, 0, 1);
            if (d.recast.active()) break :blk std.math.clamp(d.recast.timer / 4.0, 0, 1);
            if (d.perm_u > 0) break :blk 1;
            break :blk 0;
        },
    };
}

pub fn passiveBadge(u: *Ui, h: *const game.comp.Hero, pr: Rect, white: ui.Color) void {
    switch (@intFromEnum(h.kind)) {
        0 => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d:.0}", .{h.kit.cracks}),
        1 => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d}", .{h.kit.ash.stacks}),
        2 => if (h.kit.pyre.passive_cd > 0) u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d:.0}", .{h.kit.pyre.passive_cd}),
        3 => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d}", .{h.kit.shard.passive_stacks}),
        5 => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d}", .{h.kit.plume.stacks}),
        6 => if (h.kit.cord.shield_cd > 0) u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d:.0}", .{h.kit.cord.shield_cd}),
        8 => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d}", .{h.kit.soot.stacks}),
        10 => u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d:.0}", .{h.kit.brawl.grit}),
        else => {
            const d = &h.kit.dyn;
            if (d.perm_u > 0) {
                u.shadowed(pr.x + 18, pr.y + 18, 11, .center, ui.rgba(style.gold, 1), "{d}", .{d.perm_u});
            } else if (d.stacks.count > 0) {
                u.shadowed(pr.x + 18, pr.y + 18, 12, .center, white, "{d}", .{d.stacks.count});
            }
        },
    }
}

pub fn passiveTip(u: *Ui, h: *const game.comp.Hero, max_hp: f32, col: ui.Color, x: f32, y: f32) void {
    switch (@intFromEnum(h.kind)) {
        0 => u.print(x, y, 13, .left, col, "当前裂痕 {d:.0} / {d:.0}", .{ h.kit.cracks, max_hp * 0.4 }),
        1 => u.print(x, y, 13, .left, col, "当前层数 {d} / {d}（+{d:.1} 穿甲）", .{ h.kit.ash.stacks, data.ash.stack_cap, game.kits.ash.lethality(&h.kit.ash) }),
        2 => if (h.kit.pyre.passive_cd <= 0) u.label(x, y, 13, .left, col, "焦刃就绪") else u.print(x, y, 13, .left, col, "焦刃冷却 {d:.1} 秒", .{h.kit.pyre.passive_cd}),
        3 => u.print(x, y, 13, .left, col, "当前聚芒 {d} / {d}", .{ h.kit.shard.passive_stacks, data.shard.stack_cap }),
        4 => u.label(x, y, 13, .left, col, if (h.kit.glint.r_t > 0) "四鉴全破开启" else "鉴瑕破绽追踪中"),
        5 => u.print(x, y, 13, .left, col, "瓷鸣 {d} / {d} 层", .{ h.kit.plume.stacks, data.plume.stack_cap }),
        6 => if (h.kit.cord.shield_cd <= 0) u.label(x, y, 13, .left, col, "应釉护盾就绪") else u.print(x, y, 13, .left, col, "应釉冷却 {d:.1} 秒", .{h.kit.cord.shield_cd}),
        7 => if (h.kit.grit.wrath_t > 0) u.print(x, y, 13, .left, col, "沸势激活 {d:.1} 秒（+50% AD）", .{h.kit.grit.wrath_t}) else u.label(x, y, 13, .left, col, "叠满 5 层渗裂触发沸势"),
        8 => if (h.kit.soot.aura_t > 0) u.print(x, y, 13, .left, col, "黑烟光环激活 {d:.1} 秒", .{h.kit.soot.aura_t}) else u.print(x, y, 13, .left, col, "凝壳池 {d:.0}（{d} / 3 层烟）", .{ h.kit.soot.pool, h.kit.soot.stacks }),
        9 => u.label(x, y, 13, .left, col, if (h.kit.storm.r_t > 0) "天倾巨体激活中" else "涌息肉搏续航"),
        10 => u.print(x, y, 13, .left, col, "烈劲 {d:.0} / {d:.0}", .{ h.kit.brawl.grit, max_hp * data.brawl.grit_cap_pct }),
        else => {
            const d = &h.kit.dyn;
            if (h.spell.morph.active) {
                u.print(x, y, 13, .left, col, "附身 {s}（剩余 {d:.1} 秒）", .{ data.hero(h.kind).name, h.spell.morph.timer });
            } else if (d.perm_u > 0 and d.stacks.count > 0) {
                u.print(x, y, 13, .left, col, "永久印记 {d} 层 · 当前充能 {d} 层", .{ d.perm_u, d.stacks.count });
            } else if (d.perm_u > 0) {
                u.print(x, y, 13, .left, col, "永久成长层数：{d}", .{d.perm_u});
            } else if (d.stacks.count > 0) {
                u.print(x, y, 13, .left, col, "被动层数 {d}（剩余 {d:.1} 秒）", .{ d.stacks.count, d.stacks.timer });
            } else if (d.recast.active()) {
                u.print(x, y, 13, .left, col, "可重施阶段（剩余 {d:.1} 秒）", .{d.recast.timer});
            } else {
                u.print(x, y, 13, .left, col, "{s}被动已就绪", .{data.hero(h.kind).name});
            }
        },
    }
}

pub fn stripFrac(h: anytype, max_hp: f32) f32 {
    return switch (@intFromEnum(h.kind)) {
        0 => game.kits.crackFraction(h, max_hp),
        1 => @as(f32, @floatFromInt(h.kit.ash.stacks)) / @as(f32, @floatFromInt(data.ash.stack_cap)),
        2 => if (h.kit.pyre.ult_t > 0) h.kit.pyre.ult_t / data.pyre.r_dur else 1 - std.math.clamp(h.kit.pyre.passive_cd / game.kits.pyre.passiveCooldown(h.level), 0, 1),
        3 => if (h.kit.shard.ult_t > 0) h.kit.shard.ult_t / data.shard.r_dur else @as(f32, @floatFromInt(h.kit.shard.passive_stacks)) / @as(f32, @floatFromInt(data.shard.stack_cap)),
        4 => if (h.kit.glint.r_t > 0) h.kit.glint.r_t / data.glint.r_dur else if (h.kit.glint.parry_t > 0) h.kit.glint.parry_t / data.glint.parry_dur else 0,
        5 => @as(f32, @floatFromInt(h.kit.plume.stacks)) / @as(f32, @floatFromInt(data.plume.stack_cap)),
        6 => if (h.kit.cord.r_arena_t > 0) h.kit.cord.r_arena_t / data.cord.r_arena_dur else 1 - std.math.clamp(h.kit.cord.shield_cd / data.cord.shield_cd, 0, 1),
        7 => if (h.kit.grit.wrath_t > 0) h.kit.grit.wrath_t / data.grit.wrath_dur else 0,
        8 => if (h.kit.soot.realm_t > 0) h.kit.soot.realm_t / data.soot.r_dur else std.math.clamp(h.kit.soot.pool / @max(max_hp * data.soot.pool_max_pct, 1), 0, 1),
        9 => if (h.kit.storm.r_t > 0) h.kit.storm.r_t / data.storm.r_dur else if (h.kit.storm.q_t > 0) h.kit.storm.q_t / data.storm.q_dur else 0,
        10 => std.math.clamp(h.kit.brawl.grit / @max(max_hp * data.brawl.grit_cap_pct, 1), 0, 1),
        else => blk: {
            if (h.spell.morph.active) break :blk std.math.clamp(h.spell.morph.timer / game.spellbook.morph_duration, 0, 1);
            if (h.kit.dyn.recast.active()) break :blk std.math.clamp(h.kit.dyn.recast.timer / 4.0, 0, 1);
            if (h.kit.dyn.channel.active and h.kit.dyn.channel.dur > 0) break :blk std.math.clamp(h.kit.dyn.channel.t / h.kit.dyn.channel.dur, 0, 1);
            break :blk std.math.clamp(@as(f32, @floatFromInt(h.kit.dyn.stacks.count)) / 5.0, 0, 1);
        },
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
        else => "资源与充能拉满",
    };
}

pub fn trainCharge(h: *game.comp.Hero, max_hp: f32, max_mp: f32) void {
    switch (@intFromEnum(h.kind)) {
        0 => h.kit.cracks = game.kits.crackCap(max_hp),
        1 => h.kit.ash.stacks = data.ash.stack_cap,
        2 => h.kit.pyre.passive_cd = 0,
        3 => {
            h.kit.shard.passive_stacks = data.shard.stack_cap;
            h.kit.shard.passive_t = data.shard.stack_dur;
        },
        4 => h.kit.glint.vital_t = data.glint.vital_refresh,
        5 => {
            h.kit.plume.stacks = data.plume.stack_cap;
            h.kit.plume.stack_t = data.plume.stack_dur;
        },
        6 => h.kit.cord.shield_cd = 0,
        7 => h.kit.grit.wrath_t = data.grit.wrath_dur,
        8 => {
            h.kit.soot.aura_t = data.soot.stack_dur;
            h.kit.soot.pool = max_hp * data.soot.pool_max_pct;
        },
        9 => h.kit.storm.passive_icd = 0,
        10 => h.kit.brawl.grit = max_hp * data.brawl.grit_cap_pct,
        else => {
            h.mp = max_mp;
            h.kit.dyn.stacks.count = 5;
            h.kit.dyn.stacks.timer = 6;
            for (&h.spell.charges) |*ch| {
                if (ch.max > 1) {
                    ch.charges = ch.max;
                    ch.timer = 0;
                }
            }
        },
    }
}

fn buffName(kind: game.comp.BuffKind) ?struct { txt: []const u8, bad: bool } {
    return switch (kind) {
        .stun => .{ .txt = "眩晕", .bad = true },
        .root => .{ .txt = "禁锢", .bad = true },
        .silence => .{ .txt = "沉默", .bad = true },
        .knockup => .{ .txt = "击飞", .bad = true },
        .suppress => .{ .txt = "压制", .bad = true },
        .fear => .{ .txt = "恐惧", .bad = true },
        .charm => .{ .txt = "魅惑", .bad = true },
        .taunt => .{ .txt = "嘲讽", .bad = true },
        .blind => .{ .txt = "致盲", .bad = true },
        .slow => .{ .txt = "减速", .bad = true },
        .grounded => .{ .txt = "缚地", .bad = true },
        .disarm => .{ .txt = "缴械", .bad = true },
        .polymorph => .{ .txt = "变形", .bad = true },
        .grievous => .{ .txt = "重伤", .bad = true },
        .stasis => .{ .txt = "凝滞", .bad = false },
        .unstoppable => .{ .txt = "免控", .bad = false },
        .spell_shield => .{ .txt = "法盾", .bad = false },
        .stats => .{ .txt = "增益", .bad = false },
        .ms => .{ .txt = "加速", .bad = false },
        .regen => .{ .txt = "回复", .bad = false },
        else => null,
    };
}

/// Renders compact status pills above the bottom ability bar (morph, form, stolen R, stealth, CC, buffs).
pub fn drawStatusBar(u: *Ui, g: *Game, e: game.Entity, base_x: f32, base_y: f32) void {
    const hero = g.w.get(e, .hero) orelse return;
    const unit = g.w.get(e, .unit) orelse return;
    const buffs = g.w.get(e, .buffs) orelse return;
    const d = data.hero(hero.kind);

    var has_lv_btn = false;
    for (0..4) |i| if (game.abilities.canLevel(hero, @intCast(i))) {
        has_lv_btn = true;
        break;
    };

    var px = base_x + 220;
    const py = base_y - (if (has_lv_btn) @as(f32, 46) else 24);
    const max_x = base_x + 634;

    if (hero.spell.morph.active) {
        px = drawPill(u, px, py, max_x, style.gold, "{s} {d:.1}s", .{ d.name, hero.spell.morph.timer });
    } else if (d.alt_abilities != null and hero.spell.form == 1) {
        px = drawPill(u, px, py, max_x, style.ui.sprout, "形态 II", .{});
    }
    if (hero.spell.overrides[3].active) {
        const oh = data.hero(hero.spell.overrides[3].origin_hero);
        px = drawPill(u, px, py, max_x, style.gold, "窃取:{s}", .{oh.name});
    }
    if (hero.kit.dyn.channel.active) {
        px = drawPill(u, px, py, max_x, style.ui.sprout, "引导 {d:.1}s", .{hero.kit.dyn.channel.t});
    } else if (hero.kit.dyn.recast.active()) {
        px = drawPill(u, px, py, max_x, style.gold, "连段 {d:.1}s", .{hero.kit.dyn.recast.timer});
    }
    if (unit.stealth != .none) {
        px = drawPill(u, px, py, max_x, style.moon, "潜行", .{});
    }
    if (game.kits.untargetable(g, e)) {
        px = drawPill(u, px, py, max_x, style.moon, "不可选中", .{});
    }

    var shown_mask: u32 = 0;
    var count: usize = 0;
    for (buffs.list) |b| {
        if (b.time <= 0) continue;
        const bit: u32 = @as(u32, 1) << @intCast(@intFromEnum(b.kind));
        if ((shown_mask & bit) != 0) continue;
        const info = buffName(b.kind) orelse continue;
        shown_mask |= bit;
        const col = if (info.bad) style.ui.bad else style.ui.sprout;
        px = drawPill(u, px, py, max_x, col, "{s} {d:.1}s", .{ info.txt, b.time });
        count += 1;
        if (count >= 5 or px >= max_x) break;
    }
}

fn drawPill(u: *Ui, x: f32, y: f32, max_x: f32, col: style.RGB, comptime fmt: []const u8, args: anytype) f32 {
    var buf: [48]u8 = undefined;
    const txt = std.fmt.bufPrint(&buf, fmt, args) catch return x;
    const w = u.textWidth(11, txt) + 14;
    if (x + w > max_x) return x;
    const r: Rect = .{ .x = x, .y = y, .w = w, .h = 18 };
    u.round(r, 4, ui.rgba(style.ui.panel, 0.92), ui.rgba(col, 0.9), 1);
    u.label(r.x + w * 0.5, r.y + 9, 11, .center, ui.rgba(col, 1), txt);
    return x + w + 5;
}
