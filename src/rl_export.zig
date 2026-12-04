//! `zig build rl-export` writes static map, nav, terrain and tuning tables to `zig-out/rl/static.bin` for `python/moongpu`.
const std = @import("std");
const game = @import("sim/game.zig");
const data = game.data;
const map = game.map;

const grid = 296;
const brush_res = 592;
const stats_f = 20;
const items_n = data.items.len;
const mid_wp = 11;

pub const AbilityC = extern struct {
    kind: i32 = 0,
    style: i32 = 0,
    dtype: i32 = 0,
    cc: i32 = 0,
    cd: f32 = 0,
    cd_per: f32 = 0,
    mana: f32 = 0,
    dmg: f32 = 0,
    dmg_per: f32 = 0,
    ad: f32 = 0,
    ap: f32 = 0,
    range: f32 = 0,
    radius: f32 = 0,
    speed: f32 = 0,
    windup: f32 = 0,
    recover: f32 = 0,
    cc_amt: f32 = 0,
    cc_dur: f32 = 0,
    push: f32 = 0,
    shield: f32 = 0,
    shield_per: f32 = 0,
    buff_armor: f32 = 0,
    buff_mr: f32 = 0,
    buff_per_armor: f32 = 0,
    buff_per_mr: f32 = 0,
    ms_pct: f32 = 0,
    buff_dur: f32 = 0,
    _pad: i32 = 0,
};

pub const HeroDefC = extern struct {
    base: [stats_f]f32 = @splat(0),
    per: [stats_f]f32 = @splat(0),
    proj_speed: f32 = 0,
    skill_order: [3]i32 = @splat(0),
    build_len: i32 = 0,
    build: [8]i32 = @splat(0),
    _pad: [3]i32 = @splat(0),
    abilities: [4]AbilityC = @splat(.{}),
};

pub const MinionDefC = extern struct {
    stats: [stats_f]f32 = @splat(0),
    growth: [stats_f]f32 = @splat(0),
    radius: f32 = 0,
    proj_speed: f32 = 0,
    gold: f32 = 0,
    xp: f32 = 0,
};

pub const ItemDefC = extern struct {
    cost: i32 = 0,
    from_n: i32 = 0,
    from: [4]i32 = @splat(0),
    passive: i32 = 0,
    _pad: i32 = 0,
    stats: [stats_f]f32 = @splat(0),
};

pub const StaticData = extern struct {
    magic: u32 = 0x4D475055,
    version: u32 = 1,
    obs_n: u32 = 1624,
    mask_n: u32 = 37,
    hero_count: u32 = data.hero_count,
    items_n: u32 = items_n,
    grid: u32 = grid,
    brush_res: u32 = brush_res,

    wf: f32 = map.wf,
    hf: f32 = map.hf,
    cell_size: f32 = map.cell_size,
    unit_clearance: f32 = map.unit_clearance,
    fountain: [2]f32 = .{ map.fountain.x, map.fountain.y },
    fountain_radius: f32 = map.fountain_radius,
    core: [2]f32 = .{ map.core.x, map.core.y },
    tower_radius: f32 = map.tower_radius,
    barracks_radius: f32 = map.barracks_radius,
    core_radius: f32 = map.core_radius,
    tower_shot_speed: f32 = data.tower_shot_speed,
    relight_time: f32 = data.relight_time,
    relight_hp: f32 = data.relight_hp,
    _pad0: f32 = 0,

    mid_wp: [mid_wp][2]f32 = undefined,
    mid_tower_pos: [5][2]f32 = undefined,
    mid_tower_tier: [5]i32 = undefined,
    mid_barracks_pos: [2]f32 = undefined,
    _pad1: i32 = 0,

    all_tower_pos: [11][2]f32 = undefined,
    all_tower_lane: [11]i32 = undefined,
    all_tower_tier: [11]i32 = undefined,
    all_barracks_pos: [3][2]f32 = undefined,

    heroes: [2]HeroDefC = undefined,
    minions: [3]MinionDefC = undefined,
    tower_stats: [4][stats_f]f32 = undefined,
    barracks_stats: [stats_f]f32 = undefined,
    core_stats: [stats_f]f32 = undefined,
    items: [items_n]ItemDefC = undefined,

    nav_terrain: [grid * grid]u8 = undefined,
    wall_grid: [grid * grid]u8 = undefined,
    snap_table: [grid * grid][2]i16 = undefined,
    brush_grid: [brush_res * brush_res]u8 = undefined,
    plateau_grid: [grid * grid]u8 = undefined,
};

fn packStats(s: data.Stats) [stats_f]f32 {
    var out: [stats_f]f32 = undefined;
    inline for (comptime std.meta.fieldNames(data.Stats), 0..) |name, i| {
        out[i] = @field(s, name);
    }
    comptime std.debug.assert(std.meta.fieldNames(data.Stats).len == stats_f);
    return out;
}

fn packHero(k: data.HeroKind) HeroDefC {
    const d = data.hero(k);
    var out: HeroDefC = .{};
    out.base = packStats(d.base);
    out.per = packStats(d.per);
    out.proj_speed = d.projectile_speed;
    for (d.skill_order, 0..) |so, i| out.skill_order[i] = so;
    out.build_len = @intCast(@min(d.build.len, 8));
    for (d.build[0..@intCast(out.build_len)], 0..) |b, i| out.build[i] = @intFromEnum(b);
    for (d.abilities, 0..) |a, i| {
        out.abilities[i] = .{
            .kind = @intFromEnum(a.kind),
            .style = @intFromEnum(a.style),
            .dtype = @intFromEnum(a.dtype),
            .cc = @intFromEnum(a.cc),
            .cd = a.cd,
            .cd_per = a.cd_per,
            .mana = a.mana,
            .dmg = a.dmg,
            .dmg_per = a.dmg_per,
            .ad = a.ad,
            .ap = a.ap,
            .range = a.range,
            .radius = a.radius,
            .speed = a.speed,
            .windup = a.windup,
            .recover = a.recover,
            .cc_amt = a.cc_amt,
            .cc_dur = a.cc_dur,
            .push = a.push,
            .shield = a.shield,
            .shield_per = a.shield_per,
            .buff_armor = a.buff.armor,
            .buff_mr = a.buff.mr,
            .buff_per_armor = a.buff_per.armor,
            .buff_per_mr = a.buff_per.mr,
            .ms_pct = a.ms_pct,
            .buff_dur = a.buff_dur,
        };
    }
    return out;
}

pub fn main(init: std.process.Init) !void {
    comptime {
        std.debug.assert(@sizeOf(AbilityC) == 112);
        std.debug.assert(@sizeOf(HeroDefC) == 672);
        std.debug.assert(@sizeOf(MinionDefC) == 176);
        std.debug.assert(@sizeOf(ItemDefC) == 112);
        std.debug.assert(data.items.len == items_n);
        std.debug.assert(map.lanes[1].len == mid_wp);
    }

    const gpa = init.gpa;
    const io = init.io;
    map.ensure();
    map.terrain.ensure();

    const sd = try gpa.create(StaticData);
    defer gpa.destroy(sd);
    sd.* = .{};

    for (map.lanes[1], 0..) |p, i| sd.mid_wp[i] = .{ p.x, p.y };

    const mid_tower_idx = [5]usize{ 3, 4, 5, 9, 10 };
    for (mid_tower_idx, 0..) |idx, i| {
        const t = map.towers[idx];
        sd.mid_tower_pos[i] = .{ t.p.x, t.p.y };
        sd.mid_tower_tier[i] = t.tier;
    }
    sd.mid_barracks_pos = .{ map.barracks[1].x, map.barracks[1].y };

    for (map.towers, 0..) |t, i| {
        sd.all_tower_pos[i] = .{ t.p.x, t.p.y };
        sd.all_tower_lane[i] = t.lane;
        sd.all_tower_tier[i] = t.tier;
    }
    for (map.barracks, 0..) |b, i| sd.all_barracks_pos[i] = .{ b.x, b.y };

    sd.heroes[0] = packHero(.warden);
    sd.heroes[1] = packHero(.ash);

    for ([3]data.UnitKind{ .melee, .ranged, .siege }, 0..) |k, i| {
        const md = data.minion(k);
        sd.minions[i] = .{
            .stats = packStats(md.stats),
            .growth = packStats(md.growth),
            .radius = md.radius,
            .proj_speed = md.projectile_speed,
            .gold = md.gold,
            .xp = md.xp,
        };
    }

    for (0..4) |tier| sd.tower_stats[tier] = packStats(data.towerStats(@intCast(tier)));
    sd.barracks_stats = packStats(data.barracks_stats);
    sd.core_stats = packStats(data.core_stats);

    for (data.items, 0..) |it, i| {
        var c: ItemDefC = .{
            .cost = it.cost,
            .from_n = @intCast(it.from.len),
            .passive = @intFromEnum(it.passive),
            .stats = packStats(it.stats),
        };
        for (it.from, 0..) |f, j| if (j < 4) {
            c.from[j] = @intFromEnum(f);
        };
        sd.items[i] = c;
    }

    // Terrain + static side-lane structures for nav_terrain, plus full-structure nav for snap lookup table.
    const nav_bare = try gpa.create(map.Nav);
    defer gpa.destroy(nav_bare);
    nav_bare.reset();
    for (0..2) |team_idx| {
        const team: u8 = @intCast(team_idx);
        for (map.towers) |t| if (t.lane != 1) nav_bare.circle(map.forTeam(t.p, team), map.tower_radius, true);
        for (map.barracks, 0..) |b, l| if (l != 1) nav_bare.circle(map.forTeam(b, team), map.barracks_radius, true);
    }

    const nav_full = try gpa.create(map.Nav);
    defer gpa.destroy(nav_full);
    nav_full.reset();
    for (0..2) |team_idx| {
        const team: u8 = @intCast(team_idx);
        for (map.towers) |t| nav_full.circle(map.forTeam(t.p, team), map.tower_radius, true);
        for (map.barracks) |b| nav_full.circle(map.forTeam(b, team), map.barracks_radius, true);
        nav_full.circle(map.forTeam(map.core, team), map.core_radius, true);
    }

    for (0..grid) |y| {
        for (0..grid) |x| {
            const c = y * grid + x;
            const px = (@as(f32, @floatFromInt(x)) + 0.5) * map.cell_size;
            const py = (@as(f32, @floatFromInt(y)) + 0.5) * map.cell_size;
            sd.nav_terrain[c] = nav_bare.blocked[c];
            sd.wall_grid[c] = @intFromBool(map.wall(.{ .x = px, .y = py }));
            const sn = nav_full.snap(.{ .x = px, .y = py });
            const sx: i16 = @intFromFloat(std.math.clamp(@floor(sn.x / map.cell_size), 0, grid - 1));
            const sy: i16 = @intFromFloat(std.math.clamp(@floor(sn.y / map.cell_size), 0, grid - 1));
            sd.snap_table[c] = .{ sx, sy };
            sd.plateau_grid[c] = map.terrain.plateau(.{ .x = px / map.unit_per_m, .y = py / map.unit_per_m });
        }
    }

    const pitch = map.terrain.size / @as(f32, brush_res);
    for (0..brush_res) |y| {
        for (0..brush_res) |x| {
            const mx = (@as(f32, @floatFromInt(x)) + 0.5) * pitch;
            const my = (@as(f32, @floatFromInt(y)) + 0.5) * pitch;
            sd.brush_grid[y * brush_res + x] = map.terrain.brushAt(.{ .x = mx, .y = my });
        }
    }

    try std.Io.Dir.cwd().createDirPath(io, "zig-out/rl");
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = "zig-out/rl/static.bin", .data = std.mem.asBytes(sd) });
    std.debug.print("rl-export: wrote zig-out/rl/static.bin ({d} bytes, StaticData={d})\n", .{ @sizeOf(StaticData), @sizeOf(StaticData) });
}
