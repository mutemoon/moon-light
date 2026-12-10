//! Programmatic 8-shot cinematic trailer director + synced 60fps MP4 & stereo WAV exporter.
//! Run via `zig build look -Doptimize=fast -- trailer` or `trailer:<1..8>`.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const look = @import("look.zig");
const Video = @import("gfx/video.zig").Video;
const bake = @import("audio/bake.zig");
const App = @import("app.zig").App;

const Vec2 = math.Vec2;
const Kind = game.data.HeroKind;
const Entity = game.Entity;
const step: f32 = 1.0 / 60.0;
const audio_per_frame: usize = 735 * 2;

const CamKey = struct {
    t: f32,
    at: Vec2,
    zoom: f32,
    pitch: f32,
    yaw: f32,
    roll: f32 = 0,
    fov: f32 = 0.72,
    up0: f32 = 0.85,
    follow: f32 = 0,
};

const SlowWin = struct { t0: f32, t1: f32, scale: f32 };
const Act = enum { move, attack, cast, bot_on, set_hp, clear_cd, attack_core };
const Beat = struct { t: f32, who: u8, act: Act, slot: u8 = 0, target: u8 = 255, at: Vec2 = .{} };
const Spot = struct { slot: u8, p: Vec2, face_to: Vec2 };

const ShotMeta = struct {
    id: u8,
    act: []const u8,
    title_zh: []const u8,
    subtitle_zh: []const u8,
    dur: f32,
    poster_t: f32,
    cam: []const CamKey,
    slowmo: []const SlowWin,
    beats: []const Beat,
    default_impacts: []const f32,
    track_slot: u8 = 0,
};

const ShotResult = struct {
    id: u8,
    act: []const u8,
    title_zh: []const u8,
    subtitle_zh: []const u8,
    dur: f32,
    poster_t: f32,
    kills: u32,
    winner: ?u8,
    impacts: [12]f32 = @splat(0),
    impacts_n: usize = 0,
    slowmo: [4]SlowWin = undefined,
    slowmo_n: usize = 0,
};

const blue_5v5 = [5]Kind{ .aatrox, .kayn, .lux, .ezreal, .braum };
const red_5v5 = [5]Kind{ .riven, .leesin, .ahri, .ashe, .leona };

fn roster5v5(human_control: bool) game.Roster {
    const ctrl: game.types.Control = if (human_control) .human else .bot;
    var r: game.Roster = undefined;
    for (0..5) |i| {
        r[0][i] = .{ .control = ctrl, .hero = blue_5v5[i] };
        r[1][i] = .{ .control = ctrl, .hero = red_5v5[i] };
    }
    return r;
}

fn rosterActive(mask_blue: u8, mask_red: u8) game.Roster {
    var r = roster5v5(true);
    for (0..5) |i| {
        if ((mask_blue >> @intCast(i)) & 1 == 0) r[0][i].control = .none;
        if ((mask_red >> @intCast(i)) & 1 == 0) r[1][i].control = .none;
    }
    return r;
}

fn slotEntity(g: *const game.Game, slot: u8) Entity {
    return if (slot < 5) g.heroes[0][slot] else g.heroes[1][slot - 5];
}

fn setBlueKayn(g: *game.Game, e: Entity) void {
    if (g.w.get(e, .hero)) |h| if (h.kind == .kayn) {
        h.kit.dyn.perm_u = (1000 << 2) | 1; // Blue Shadow Assassin form 1
        h.kit.dyn.f[2] = 3.0;
    };
}

fn prepHero(g: *game.Game, e: Entity, lv: u8, max_items: usize) void {
    if (g.aliveUnit(e) == null) return;
    const h = g.w.get(e, .hero) orelse return;
    while (h.level < @min(lv, game.data.max_level)) g.giveXp(e, game.data.xpForNext(h.level));
    for (0..5) |_| {
        if (game.abilities.canLevel(h, 3)) game.abilities.levelUp(h, 3);
        for (game.data.hero(h.kind).skill_order) |s| game.abilities.levelUp(h, s);
        for (0..4) |s| game.abilities.levelUp(h, @intCast(s));
    }
    h.gold += 30000;
    const build = game.data.hero(h.kind).build;
    for (0..@min(max_items, build.len)) |i| g.command(e, .{ .buy = build[i] });
    g.tick();
    const st = g.w.get(e, .stats).?.*;
    if (g.w.get(e, .health)) |hp| {
        hp.max = st.hp;
        hp.hp = st.hp;
    }
    h.mp = st.mp;
    h.cd = @splat(0);
    h.blink_cd = 0;
    setBlueKayn(g, e);
}

fn placeSpots(g: *game.Game, spots: []const Spot) void {
    for (spots) |s| {
        const e = slotEntity(g, s.slot);
        const p = g.nav.snap(s.p);
        g.teleport(e, p);
        if (g.w.get(e, .pos)) |ps| ps.face = s.face_to.sub(p).angle();
    }
}

fn enableBots(g: *game.Game, active: bool) void {
    for (0..10) |idx| {
        const e = slotEntity(g, @intCast(idx));
        if (g.aliveUnit(e) == null) continue;
        if (active) g.w.set(e, .bot, .{ .lane = 1, .jungle = false, .think = 0 }) else if (g.w.get(e, .bot)) |b| b.think = 9999;
    }
}

fn resolveTargetPos(g: *const game.Game, src: Entity, b: Beat) Vec2 {
    if (b.target < 10) {
        if (g.w.get(slotEntity(g, b.target), .pos)) |tp| return tp.p.add(b.at);
    } else if (b.target == 254) {
        return g.w.get(g.cores[1], .pos).?.p.add(b.at);
    }
    if (b.at.x > 1 or b.at.y > 1) return b.at;
    return g.w.get(src, .pos).?.p.add(b.at);
}

fn execBeat(g: *game.Game, b: Beat) void {
    if (b.act == .bot_on) {
        enableBots(g, true);
        return;
    }
    const e = slotEntity(g, b.who);
    if (g.aliveUnit(e) == null) return;
    const pt = resolveTargetPos(g, e, b);
    switch (b.act) {
        .move => g.command(e, .{ .move = g.nav.snap(pt) }),
        .attack => if (b.target < 10) g.command(e, .{ .attack = slotEntity(g, b.target) }) else g.command(e, .{ .attack_move = pt }),
        .attack_core => g.command(e, .{ .attack = g.cores[1] }),
        .cast => g.command(e, .{ .cast = .{ .slot = b.slot, .at = pt } }),
        .set_hp => if (g.w.get(e, .health)) |hp| {
            hp.hp = @min(hp.hp, hp.max * (@as(f32, @floatFromInt(b.slot)) / 100.0));
        },
        .clear_cd => if (g.w.get(e, .hero)) |h| {
            h.cd[b.slot] = 0;
            h.mp = g.w.get(e, .stats).?.mp;
        },
        .bot_on => {},
    }
}

fn smooth5(x: f32) f32 {
    const t = std.math.clamp(x, 0, 1);
    return t * t * t * (t * (t * 6 - 15) + 10);
}

fn evalCam(a: *App, keys: []const CamKey, track: Entity, t: f32, init_lift: bool) void {
    var k0 = keys[0];
    var k1 = keys[keys.len - 1];
    for (0..keys.len - 1) |i| {
        if (t >= keys[i].t and t <= keys[i + 1].t) {
            k0 = keys[i];
            k1 = keys[i + 1];
            break;
        }
    }
    if (t <= keys[0].t) k1 = keys[0];
    const span = @max(k1.t - k0.t, 1e-4);
    const w = if (t <= k0.t) 0 else if (t >= k1.t) 1 else smooth5((t - k0.t) / span);
    var at = k0.at.lerp(k1.at, w);
    const follow = k0.follow + (k1.follow - k0.follow) * w;
    if (follow > 0.001) if (a.g.w.get(track, .pos)) |ps| {
        at = at.lerp(ps.p, follow);
    };
    a.cam.at = at;
    a.cam.zoom = k0.zoom + (k1.zoom - k0.zoom) * w;
    a.cam.pitch = k0.pitch + (k1.pitch - k0.pitch) * w;
    a.cam.yaw = k0.yaw + (k1.yaw - k0.yaw) * w;
    a.cam.roll = k0.roll + (k1.roll - k0.roll) * w;
    a.cam.fov = k0.fov + (k1.fov - k0.fov) * w;
    a.cam.up0 = k0.up0 + (k1.up0 - k0.up0) * w;
    if (init_lift) a.cam.lift = @max(view.gy(a.cam.at.mul(1.0 / game.map.unit_per_m)), game.map.terrain.water_level);
}

fn spawnWavePair(g: *game.Game, lane: u8, blue_pts: []const Vec2, red_pts: []const Vec2) void {
    for (blue_pts, 0..) |p, i| _ = g.spawnMinion(if (i == 0) .melee else .ranged, 0, lane, g.nav.snap(p), false);
    for (red_pts, 0..) |p, i| _ = g.spawnMinion(if (i == 0) .melee else .ranged, 1, lane, g.nav.snap(p), false);
}

fn prepScene(a: *App, mask_b: u8, mask_r: u8, lv: u8, spots: []const Spot) !void {
    try a.newGame(.{ .seed = 19, .player = .aatrox, .autoplay = false, .fog = false, .roster = rosterActive(mask_b, mask_r) });
    for (0..10) |i| prepHero(a.g, slotEntity(a.g, @intCast(i)), lv, 5);
    placeSpots(a.g, spots);
    a.fx.reset();
}

const baron_spots_open = [_]Spot{
    .{ .slot = 3, .p = .{ .x = 4760, .y = 9020 }, .face_to = .{ .x = 5960, .y = 9380 } }, // Ezreal (ADC)
    .{ .slot = 4, .p = .{ .x = 4930, .y = 9130 }, .face_to = .{ .x = 4360, .y = 9340 } }, // Braum (Sup)
    .{ .slot = 2, .p = .{ .x = 5150, .y = 8880 }, .face_to = .{ .x = 5960, .y = 9380 } }, // Lux (Mid)
    .{ .slot = 0, .p = .{ .x = 5380, .y = 9620 }, .face_to = .{ .x = 5960, .y = 9380 } }, // Aatrox (Top N flank)
    .{ .slot = 1, .p = .{ .x = 6080, .y = 8860 }, .face_to = .{ .x = 5960, .y = 9380 } }, // Kayn (Jg SE flank)
    .{ .slot = 8, .p = .{ .x = 5960, .y = 9380 }, .face_to = .{ .x = 4760, .y = 9020 } }, // Ashe (ADC)
    .{ .slot = 9, .p = .{ .x = 5800, .y = 9310 }, .face_to = .{ .x = 4760, .y = 9020 } }, // Leona (Sup)
    .{ .slot = 7, .p = .{ .x = 5810, .y = 9080 }, .face_to = .{ .x = 4760, .y = 9020 } }, // Ahri (Mid)
    .{ .slot = 5, .p = .{ .x = 4360, .y = 9340 }, .face_to = .{ .x = 4760, .y = 9020 } }, // Riven (Top W flank)
    .{ .slot = 6, .p = .{ .x = 5260, .y = 8580 }, .face_to = .{ .x = 4760, .y = 9020 } }, // LeeSin (Jg S flank)
};
const baron_spots_climax = [_]Spot{
    .{ .slot = 3, .p = .{ .x = 4860, .y = 9060 }, .face_to = .{ .x = 5860, .y = 9380 } },
    .{ .slot = 4, .p = .{ .x = 4770, .y = 9150 }, .face_to = .{ .x = 4560, .y = 9280 } },
    .{ .slot = 2, .p = .{ .x = 5180, .y = 8950 }, .face_to = .{ .x = 5860, .y = 9380 } },
    .{ .slot = 0, .p = .{ .x = 5520, .y = 9500 }, .face_to = .{ .x = 5860, .y = 9380 } },
    .{ .slot = 1, .p = .{ .x = 6020, .y = 8920 }, .face_to = .{ .x = 5860, .y = 9380 } },
    .{ .slot = 8, .p = .{ .x = 5860, .y = 9380 }, .face_to = .{ .x = 4860, .y = 9060 } },
    .{ .slot = 9, .p = .{ .x = 5690, .y = 9300 }, .face_to = .{ .x = 4860, .y = 9060 } },
    .{ .slot = 7, .p = .{ .x = 5740, .y = 9100 }, .face_to = .{ .x = 4860, .y = 9060 } },
    .{ .slot = 5, .p = .{ .x = 4560, .y = 9280 }, .face_to = .{ .x = 4860, .y = 9060 } },
    .{ .slot = 6, .p = .{ .x = 5020, .y = 8860 }, .face_to = .{ .x = 4860, .y = 9060 } },
};

fn prepBaron5v5(a: *App, lv: u8, climax: bool) !void {
    try a.newGame(.{ .seed = 19, .player = .aatrox, .autoplay = false, .fog = false, .roster = roster5v5(true) });
    a.g.objectives.pits[1].back = 0; // spawn Baron in NW pit (4800, 9800)
    for (0..10) |i| prepHero(a.g, slotEntity(a.g, @intCast(i)), lv, 6);
    a.g.objectives.pits[1].foe = .none;
    placeSpots(a.g, if (climax) &baron_spots_climax else &baron_spots_open);
    a.fx.reset();
}

fn prepEndgame(a: *App) !void {
    try a.newGame(.{ .seed = 23, .player = .aatrox, .autoplay = false, .fog = false, .roster = rosterActive(0b11111, 0b00011) });
    for (0..5) |i| prepHero(a.g, a.g.heroes[0][i], 16, 8);
    for (0..2) |i| prepHero(a.g, a.g.heroes[1][i], 14, 5);
    var q = a.g.w.query(&.{ .tower, .unit, .health, .pos });
    while (q.next()) |row| {
        const tu = row.get(.unit);
        const tw = row.get(.tower);
        if (tu.team != 1 or tu.kind == .core) continue;
        if (tw.tier == game.map.tier_guard or (tw.lane == 1 and (tu.kind == .barracks or tw.tier <= game.map.tier_high))) {
            tu.alive = false;
            row.get(.health).hp = 0;
            a.g.nav.circle(row.get(.pos).p, tu.radius, false);
            if (tu.kind == .barracks) a.g.lane_open[1][1] = true else a.g.w.kill(row.e);
        }
    }
    a.g.w.flush();
    for (0..4) |_| {
        a.g.tick();
        a.g.events.clearRetainingCapacity();
    }
    const core_p = a.g.w.get(a.g.cores[1], .pos).?.p;
    if (a.g.w.get(a.g.cores[1], .health)) |chp| chp.hp = 1650;
    placeSpots(a.g, &.{
        .{ .slot = 0, .p = .{ .x = 12820, .y = 12720 }, .face_to = core_p },
        .{ .slot = 1, .p = .{ .x = 12600, .y = 12800 }, .face_to = core_p },
        .{ .slot = 2, .p = .{ .x = 12520, .y = 12520 }, .face_to = core_p },
        .{ .slot = 3, .p = .{ .x = 12680, .y = 12440 }, .face_to = core_p },
        .{ .slot = 4, .p = .{ .x = 12890, .y = 12590 }, .face_to = core_p },
        .{ .slot = 5, .p = .{ .x = 13040, .y = 12960 }, .face_to = .{ .x = 12700, .y = 12620 } },
        .{ .slot = 6, .p = .{ .x = 12980, .y = 13060 }, .face_to = .{ .x = 12700, .y = 12620 } },
    });
    for ([_]Vec2{ .{ .x = 12780, .y = 12700 }, .{ .x = 12690, .y = 12820 } }) |sp| _ = a.g.spawnMinion(.siege, 0, 1, a.g.nav.snap(sp), true);
    for ([_]Vec2{ .{ .x = 12880, .y = 12740 }, .{ .x = 12820, .y = 12850 } }) |mp| _ = a.g.spawnMinion(.melee, 0, 1, a.g.nav.snap(mp), false);
    enableBots(a.g, false);
    a.fx.reset();
}

const cam_1 = [_]CamKey{
    .{ .t = 0.0, .at = .{ .x = 1750, .y = 1800 }, .zoom = 17.0, .pitch = 0.44, .yaw = -0.60, .up0 = 1.2, .fov = 0.72 },
    .{ .t = 3.6, .at = .{ .x = 2050, .y = 2050 }, .zoom = 13.0, .pitch = 0.50, .yaw = 0.15, .up0 = 1.2, .fov = 0.68 },
};
const cam_2 = [_]CamKey{
    .{ .t = 0.0, .at = .{ .x = 2135, .y = 12485 }, .zoom = 15.8, .pitch = 0.56, .yaw = -0.25, .fov = 0.72, .follow = 0.45 },
    .{ .t = 2.75, .at = .{ .x = 2210, .y = 12560 }, .zoom = 12.2, .pitch = 0.48, .yaw = 0.08, .fov = 0.66, .follow = 0.85 },
    .{ .t = 3.25, .at = .{ .x = 2260, .y = 12610 }, .zoom = 9.8, .pitch = 0.42, .yaw = 0.22, .roll = 0.055, .fov = 0.58, .follow = 1.0 },
    .{ .t = 5.2, .at = .{ .x = 2260, .y = 12610 }, .zoom = 13.0, .pitch = 0.50, .yaw = 0.32, .fov = 0.70, .follow = 0.85 },
};
const cam_3 = [_]CamKey{
    .{ .t = 0.0, .at = .{ .x = 6800, .y = 6800 }, .zoom = 16.5, .pitch = 0.54, .yaw = -0.30, .fov = 0.72, .follow = 0.35 },
    .{ .t = 2.65, .at = .{ .x = 6850, .y = 6850 }, .zoom = 13.8, .pitch = 0.48, .yaw = 0.05, .fov = 0.65, .follow = 0.45 },
    .{ .t = 3.45, .at = .{ .x = 6950, .y = 6950 }, .zoom = 12.2, .pitch = 0.44, .yaw = 0.25, .roll = -0.04, .fov = 0.60, .follow = 0.35 },
    .{ .t = 4.4, .at = .{ .x = 6900, .y = 6900 }, .zoom = 14.2, .pitch = 0.50, .yaw = 0.35, .fov = 0.70, .follow = 0.30 },
};
const cam_4 = [_]CamKey{
    .{ .t = 0.0, .at = .{ .x = 11680, .y = 1750 }, .zoom = 17.5, .pitch = 0.56, .yaw = -0.25, .fov = 0.72, .follow = 0.35 },
    .{ .t = 2.60, .at = .{ .x = 11750, .y = 1800 }, .zoom = 14.5, .pitch = 0.48, .yaw = 0.08, .fov = 0.64, .follow = 0.45 },
    .{ .t = 3.50, .at = .{ .x = 11900, .y = 1860 }, .zoom = 12.0, .pitch = 0.44, .yaw = 0.28, .roll = 0.04, .fov = 0.58, .follow = 0.40 },
    .{ .t = 4.8, .at = .{ .x = 11850, .y = 1840 }, .zoom = 14.8, .pitch = 0.50, .yaw = 0.35, .fov = 0.70, .follow = 0.35 },
};
const cam_5 = [_]CamKey{
    .{ .t = 0.0, .at = .{ .x = 8160, .y = 3510 }, .zoom = 13.0, .pitch = 0.68, .yaw = 1.65, .fov = 0.72, .follow = 0.40 },
    .{ .t = 2.15, .at = .{ .x = 8000, .y = 3480 }, .zoom = 10.6, .pitch = 0.58, .yaw = 1.92, .fov = 0.64, .follow = 0.85 },
    .{ .t = 3.00, .at = .{ .x = 7980, .y = 3480 }, .zoom = 9.2, .pitch = 0.52, .yaw = 2.12, .roll = -0.05, .fov = 0.56, .follow = 0.95 },
    .{ .t = 4.6, .at = .{ .x = 8020, .y = 3490 }, .zoom = 11.8, .pitch = 0.60, .yaw = 2.22, .fov = 0.70, .follow = 0.75 },
};
const cam_6 = [_]CamKey{
    .{ .t = 0.0, .at = .{ .x = 5280, .y = 9300 }, .zoom = 25.5, .pitch = 0.62, .yaw = -0.30, .up0 = 0.95 },
    .{ .t = 2.3, .at = .{ .x = 5330, .y = 9260 }, .zoom = 21.0, .pitch = 0.56, .yaw = -0.04, .up0 = 0.95 },
    .{ .t = 5.6, .at = .{ .x = 5380, .y = 9220 }, .zoom = 18.0, .pitch = 0.50, .yaw = 0.20, .up0 = 0.95 },
};
const cam_7 = [_]CamKey{
    .{ .t = 0.0, .at = .{ .x = 5260, .y = 9280 }, .zoom = 20.5, .pitch = 0.56, .yaw = -0.18, .follow = 0.25 },
    .{ .t = 2.10, .at = .{ .x = 5420, .y = 9220 }, .zoom = 13.2, .pitch = 0.44, .yaw = 0.06, .roll = 0.045, .fov = 0.62, .follow = 0.72 },
    .{ .t = 3.25, .at = .{ .x = 5480, .y = 9200 }, .zoom = 14.5, .pitch = 0.48, .yaw = 0.24, .fov = 0.68, .follow = 0.65 },
    .{ .t = 5.4, .at = .{ .x = 5380, .y = 9220 }, .zoom = 16.5, .pitch = 0.52, .yaw = 0.32, .fov = 0.72, .follow = 0.45 },
};
const cam_8 = [_]CamKey{
    .{ .t = 0.0, .at = .{ .x = 12880, .y = 12800 }, .zoom = 16.5, .pitch = 0.44, .yaw = -0.42, .up0 = 1.4 },
    .{ .t = 2.20, .at = .{ .x = 13250, .y = 13140 }, .zoom = 12.2, .pitch = 0.42, .yaw = 0.02, .up0 = 1.8, .fov = 0.65 },
    .{ .t = 4.6, .at = .{ .x = 13250, .y = 13140 }, .zoom = 19.5, .pitch = 0.62, .yaw = 0.38, .up0 = 2.1, .fov = 0.72 },
};

const beats_1 = [_]Beat{.{ .t = 0.1, .who = 0, .act = .bot_on }};
const beats_2 = [_]Beat{
    // Top lane Aatrox (0) vs Riven (5), 523u apart -> Q1 sweetspot, W tether, step to ~415u -> Q2 sweetspot, E+Q3 -> 200u sweetspot kill.
    .{ .t = 0.08, .who = 0, .act = .cast, .slot = 3, .target = 5 }, // Aatrox R
    .{ .t = 0.12, .who = 5, .act = .cast, .slot = 3, .target = 0 }, // Riven R1 (in place)
    .{ .t = 0.26, .who = 0, .act = .cast, .slot = 0, .target = 5 }, // Aatrox Q1 -> lands ~0.61s @ ~523u (sweetspot 1/3)
    .{ .t = 0.78, .who = 0, .act = .cast, .slot = 1, .target = 5 }, // Aatrox W tether
    .{ .t = 0.90, .who = 5, .act = .cast, .slot = 1, .target = 0 }, // Riven W
    .{ .t = 1.18, .who = 5, .act = .cast, .slot = 3, .target = 0 }, // Riven R2 wind slash
    .{ .t = 1.48, .who = 0, .act = .move, .target = 5, .at = .{ .x = -290, .y = -290 } },
    .{ .t = 1.72, .who = 0, .act = .cast, .slot = 0, .target = 5 }, // Aatrox Q2 -> lands ~2.07s @ ~415u (sweetspot 2/3)
    .{ .t = 2.15, .who = 5, .act = .move, .target = 0, .at = .{ .x = 290, .y = 290 } },
    .{ .t = 2.66, .who = 5, .act = .set_hp, .slot = 18 },
    .{ .t = 2.70, .who = 0, .act = .clear_cd, .slot = 2 },
    .{ .t = 2.72, .who = 0, .act = .cast, .slot = 0, .target = 5 }, // Aatrox Q3 windup
    .{ .t = 2.86, .who = 0, .act = .cast, .slot = 2, .target = 5, .at = .{ .x = -142, .y = -142 } }, // E dashes to ~200u -> Q3 sweetspot 3/3 + kill
};
const beats_3 = [_]Beat{
    // Mid lane: Lux (2) vs Ahri (7) -> Lux sidesteps Ahri charm -> E+Q root + R Final Spark laser kill.
    .{ .t = 0.15, .who = 7, .act = .cast, .slot = 1, .target = 2 }, // Ahri W fox-fire
    .{ .t = 0.25, .who = 7, .act = .cast, .slot = 0, .target = 2 }, // Ahri Q orb
    .{ .t = 0.35, .who = 2, .act = .cast, .slot = 1, .target = 7 }, // Lux W shield
    .{ .t = 0.65, .who = 7, .act = .cast, .slot = 3, .target = 2, .at = .{ .x = 260, .y = 60 } }, // Ahri R1 dash
    .{ .t = 0.80, .who = 2, .act = .move, .at = .{ .x = 6660, .y = 6440 } }, // Lux sidesteps
    .{ .t = 0.85, .who = 7, .act = .cast, .slot = 2, .target = 2, .at = .{ .x = -160, .y = 160 } }, // Ahri E whizzes past
    .{ .t = 1.15, .who = 2, .act = .cast, .slot = 2, .target = 7 }, // Lux E zone under Ahri
    .{ .t = 1.48, .who = 2, .act = .cast, .slot = 0, .target = 7 }, // Lux Q root
    .{ .t = 1.85, .who = 2, .act = .cast, .slot = 2, .target = 7 }, // Lux E2 detonate
    .{ .t = 1.92, .who = 7, .act = .set_hp, .slot = 22 },
    .{ .t = 1.98, .who = 2, .act = .cast, .slot = 3, .target = 7 }, // Lux R Final Spark (0.95s delay -> fires ~3.33s in 0.26x)
};
const beats_4 = [_]Beat{
    // Bot lane 2v2: Ezreal (3) + Braum (4) vs Ashe (8) + Leona (9).
    .{ .t = 0.12, .who = 9, .act = .cast, .slot = 3, .target = 4 }, // Leona R Solar Flare onto Braum
    .{ .t = 0.20, .who = 8, .act = .cast, .slot = 3, .target = 3 }, // Ashe R Crystal Arrow
    .{ .t = 0.28, .who = 4, .act = .cast, .slot = 1, .target = 3 }, // Braum W onto Ezreal
    .{ .t = 0.40, .who = 4, .act = .cast, .slot = 2, .target = 8 }, // Braum E Unbreakable blocking Ashe R
    .{ .t = 0.45, .who = 3, .act = .cast, .slot = 2, .target = 3, .at = .{ .x = -120, .y = 220 } }, // Ezreal E dodges Solar Flare
    .{ .t = 0.78, .who = 3, .act = .cast, .slot = 3, .target = 8 }, // Ezreal R Trueshot Barrage (fires ~1.78s)
    .{ .t = 0.82, .who = 9, .act = .cast, .slot = 2, .target = 4 }, // Leona E onto Braum
    .{ .t = 0.88, .who = 8, .act = .cast, .slot = 1, .target = 3 }, // Ashe W volley
    .{ .t = 1.15, .who = 9, .act = .cast, .slot = 1, .target = 4 }, // Leona W eclipse
    .{ .t = 1.25, .who = 4, .act = .cast, .slot = 3, .target = 8 }, // Braum R Glacial Fissure
    .{ .t = 2.15, .who = 3, .act = .cast, .slot = 1, .target = 8 }, // Ezreal W mark on Ashe
    .{ .t = 2.65, .who = 8, .act = .set_hp, .slot = 9 },
    .{ .t = 2.68, .who = 3, .act = .clear_cd, .slot = 2 },
    .{ .t = 2.72, .who = 3, .act = .cast, .slot = 2, .target = 8, .at = .{ .x = -260, .y = 140 } }, // Ezreal E homing bolt detonates W -> kills Ashe
    .{ .t = 2.95, .who = 3, .act = .cast, .slot = 0, .target = 8 },
};
const beats_5 = [_]Beat{
    // Jungle brush ambush: Blue Kayn (1) in (7860, 3420) ambushes Lee Sin (6) walking past (7980, 3480).
    .{ .t = 0.05, .who = 6, .act = .move, .at = .{ .x = 7980, .y = 3480 } },
    .{ .t = 1.15, .who = 1, .act = .cast, .slot = 1, .target = 6 }, // Blue Kayn W Blade's Reach (0.55s delay)
    .{ .t = 1.80, .who = 1, .act = .cast, .slot = 0, .target = 6 }, // Kayn Q Reaping Slash dash + spin
    .{ .t = 2.18, .who = 1, .act = .cast, .slot = 3, .target = 6 }, // Kayn R Umbral Trespass infest
    .{ .t = 2.46, .who = 6, .act = .set_hp, .slot = 8 },
    .{ .t = 2.86, .who = 1, .act = .cast, .slot = 3, .target = 6 }, // Kayn R2 burst out in 0.22x slow-mo -> instant kill
};
const beats_6 = [_]Beat{
    // Baron River 5v5: both sides focus enemy ADC & Support while Top/Jg flank from N/SE & W/S wings.
    .{ .t = 0.12, .who = 0, .act = .cast, .slot = 3, .target = 8 }, // Aatrox R N-flank -> Ashe
    .{ .t = 0.15, .who = 7, .act = .cast, .slot = 3, .target = 3 }, // Ahri R -> Ezreal
    .{ .t = 0.18, .who = 4, .act = .cast, .slot = 1, .target = 3 }, // Braum W onto Ezreal
    .{ .t = 0.22, .who = 3, .act = .cast, .slot = 3, .target = 8 }, // Ezreal R -> Ashe+Leona
    .{ .t = 0.25, .who = 8, .act = .cast, .slot = 3, .target = 3 }, // Ashe R -> Ezreal+Braum
    .{ .t = 0.28, .who = 2, .act = .cast, .slot = 0, .target = 8 }, // Lux Q -> Ashe+Leona
    .{ .t = 0.36, .who = 4, .act = .cast, .slot = 2, .target = 5 }, // Braum E shield facing Riven/Ashe
    .{ .t = 0.46, .who = 5, .act = .cast, .slot = 3, .target = 3 }, // Riven R1 W-flank -> Ezreal+Braum
    .{ .t = 0.50, .who = 6, .act = .cast, .slot = 0, .target = 3 }, // LeeSin Q1 S-flank -> Ezreal+Braum
    .{ .t = 0.62, .who = 2, .act = .cast, .slot = 2, .target = 8 }, // Lux E -> Ashe+Leona
    .{ .t = 0.68, .who = 9, .act = .cast, .slot = 2, .target = 4 }, // Leona E -> Braum+Ezreal
    .{ .t = 0.72, .who = 1, .act = .cast, .slot = 1, .target = 8 }, // Blue Kayn W SE-flank -> Ashe+Leona
    .{ .t = 0.85, .who = 0, .act = .cast, .slot = 0, .target = 8 }, // Aatrox Q1 -> Ashe+Leona
    .{ .t = 1.00, .who = 2, .act = .cast, .slot = 3, .target = 8 }, // Lux R Final Spark -> Ashe+Leona (fires ~2.15s)
    .{ .t = 1.08, .who = 7, .act = .cast, .slot = 2, .target = 3 }, // Ahri E -> Ezreal
    .{ .t = 1.15, .who = 4, .act = .cast, .slot = 3, .target = 5 }, // Braum R -> Riven/LeeSin
    .{ .t = 1.22, .who = 6, .act = .cast, .slot = 0, .target = 3 }, // LeeSin Q2 dash onto Ezreal+Braum
    .{ .t = 1.28, .who = 9, .act = .cast, .slot = 3, .target = 3 }, // Leona R -> Ezreal+Braum
    .{ .t = 1.38, .who = 1, .act = .cast, .slot = 0, .target = 8 }, // Kayn Q into Ashe+Leona
    .{ .t = 1.55, .who = 3, .act = .cast, .slot = 2, .target = 2 }, // Ezreal E blink toward Lux -> Ashe
    .{ .t = 1.65, .who = 5, .act = .cast, .slot = 0, .target = 4 }, // Riven Q1 -> Braum
    .{ .t = 1.68, .who = 8, .act = .cast, .slot = 1, .target = 3 }, // Ashe W -> Ezreal+Braum
    .{ .t = 2.45, .who = 0, .act = .bot_on },
};
const beats_7 = [_]Beat{
    // Baron River climax: LeeSin/Riven kill Braum, then Aatrox R+Q + Lux R + Blue Kayn R2 + Ezreal Q multi-kill Ashe/Leona/Ahri.
    .{ .t = 0.12, .who = 0, .act = .cast, .slot = 3, .target = 8 }, // Aatrox R
    .{ .t = 0.15, .who = 6, .act = .cast, .slot = 2, .target = 4 }, // LeeSin E1 on Braum+Ezreal
    .{ .t = 0.22, .who = 2, .act = .cast, .slot = 2, .target = 8 }, // Lux E -> Ashe+Leona
    .{ .t = 0.30, .who = 4, .act = .set_hp, .slot = 14 },
    .{ .t = 0.35, .who = 6, .act = .cast, .slot = 3, .target = 4 }, // LeeSin R Dragon's Rage kicks & kills Braum
    .{ .t = 0.42, .who = 2, .act = .cast, .slot = 3, .target = 8 }, // Lux R Final Spark across Ashe+Leona+Ahri
    .{ .t = 0.55, .who = 1, .act = .cast, .slot = 1, .target = 8 }, // Kayn W -> Ashe+Leona
    .{ .t = 0.85, .who = 8, .act = .set_hp, .slot = 16 },
    .{ .t = 0.90, .who = 0, .act = .cast, .slot = 0, .target = 8 }, // Aatrox Q1 kills Ashe
    .{ .t = 1.25, .who = 1, .act = .cast, .slot = 0, .target = 9 }, // Kayn Q into Leona+Ahri
    .{ .t = 1.55, .who = 9, .act = .set_hp, .slot = 16 },
    .{ .t = 1.55, .who = 7, .act = .set_hp, .slot = 16 },
    .{ .t = 1.62, .who = 3, .act = .cast, .slot = 0, .target = 7 }, // Ezreal Q kills Ahri
    .{ .t = 1.68, .who = 1, .act = .cast, .slot = 3, .target = 9 }, // Kayn R infests Leona
    .{ .t = 2.00, .who = 0, .act = .cast, .slot = 0, .target = 7 }, // Aatrox Q2 smash
    .{ .t = 2.38, .who = 1, .act = .cast, .slot = 3, .target = 9 }, // Kayn R2 erupts in 0.22x slow-mo -> kills Leona
    .{ .t = 2.95, .who = 0, .act = .bot_on },
};
const beats_8 = [_]Beat{
    .{ .t = 0.10, .who = 5, .act = .set_hp, .slot = 20 },
    .{ .t = 0.10, .who = 6, .act = .set_hp, .slot = 20 },
    .{ .t = 0.15, .who = 0, .act = .cast, .slot = 0, .target = 5 }, // Aatrox Q1 sweeps defenders
    .{ .t = 0.25, .who = 2, .act = .cast, .slot = 3, .target = 254 }, // Lux R Final Spark into Red Core
    .{ .t = 0.30, .who = 3, .act = .cast, .slot = 0, .target = 254 }, // Ezreal Q
    .{ .t = 0.35, .who = 1, .act = .cast, .slot = 0, .target = 5 }, // Kayn Q
    .{ .t = 0.45, .who = 4, .act = .cast, .slot = 3, .target = 6 }, // Braum R
    .{ .t = 0.65, .who = 0, .act = .attack_core },
    .{ .t = 0.65, .who = 1, .act = .attack_core },
    .{ .t = 0.65, .who = 2, .act = .attack_core },
    .{ .t = 0.65, .who = 3, .act = .attack_core },
    .{ .t = 0.65, .who = 4, .act = .attack_core },
    .{ .t = 1.60, .who = 0, .act = .bot_on },
};

const slow_none = [_]SlowWin{};
const slow_2 = [_]SlowWin{.{ .t0 = 2.82, .t1 = 3.66, .scale = 0.22 }};
const slow_3 = [_]SlowWin{.{ .t0 = 2.75, .t1 = 3.45, .scale = 0.26 }};
const slow_4 = [_]SlowWin{.{ .t0 = 2.70, .t1 = 3.50, .scale = 0.24 }};
const slow_5 = [_]SlowWin{.{ .t0 = 2.55, .t1 = 3.35, .scale = 0.22 }};
const slow_6 = [_]SlowWin{.{ .t0 = 1.72, .t1 = 2.34, .scale = 0.42 }};
const slow_7 = [_]SlowWin{.{ .t0 = 1.82, .t1 = 2.74, .scale = 0.22 }};

const imp_1 = [_]f32{1.8};
const imp_2 = [_]f32{ 0.62, 2.08, 3.76 };
const imp_3 = [_]f32{ 1.72, 3.33 };
const imp_4 = [_]f32{ 1.85, 2.95 };
const imp_5 = [_]f32{ 1.72, 2.90 };
const imp_6 = [_]f32{ 0.95, 1.48, 2.10 };
const imp_7 = [_]f32{ 0.65, 1.35, 2.38 };
const imp_8 = [_]f32{ 0.60, 2.15 };

const shots = [_]ShotMeta{
    .{ .id = 1, .act = "01 月境觉醒", .title_zh = "月境觉醒", .subtitle_zh = "窑火初燃 · 峡谷苏醒", .dur = 3.6, .poster_t = 1.8, .cam = &cam_1, .slowmo = &slow_none, .beats = &beats_1, .default_impacts = &imp_1 },
    .{ .id = 2, .act = "02 三路交锋", .title_zh = "亚托克斯 · 上路断剑", .subtitle_zh = "大灭跃空 · 三段剑锋绝杀", .dur = 5.2, .poster_t = 3.75, .cam = &cam_2, .slowmo = &slow_2, .beats = &beats_2, .default_impacts = &imp_2 },
    .{ .id = 3, .act = "02 三路交锋", .title_zh = "中路对线 · 终极闪光", .subtitle_zh = "阿狸狐火交锋 · 拉克丝激光斩杀", .dur = 4.4, .poster_t = 3.33, .cam = &cam_3, .slowmo = &slow_3, .beats = &beats_3, .default_impacts = &imp_3, .track_slot = 7 },
    .{ .id = 4, .act = "02 三路交锋", .title_zh = "下路对拼 · 双人协防", .subtitle_zh = "布隆举盾护航 · 精准弹幕反杀", .dur = 4.8, .poster_t = 2.95, .cam = &cam_4, .slowmo = &slow_4, .beats = &beats_4, .default_impacts = &imp_4, .track_slot = 3 },
    .{ .id = 5, .act = "02 三路交锋", .title_zh = "野区伏击 · 暗影秒杀", .subtitle_zh = "凯隐草丛蹲守 · 寄生一击必杀", .dur = 4.6, .poster_t = 2.90, .cam = &cam_5, .slowmo = &slow_5, .beats = &beats_5, .default_impacts = &imp_5, .track_slot = 1 },
    .{ .id = 6, .act = "03 大龙团战", .title_zh = "大龙河道 · 侧翼包抄", .subtitle_zh = "辅助护主中单支援 · 双翼齐切射辅", .dur = 5.6, .poster_t = 2.10, .cam = &cam_6, .slowmo = &slow_6, .beats = &beats_6, .default_impacts = &imp_6 },
    .{ .id = 7, .act = "03 大龙团战", .title_zh = "河道决战 · 溃敌收割", .subtitle_zh = "多核集火 · 暗影猎杀后排", .dur = 5.4, .poster_t = 2.38, .cam = &cam_7, .slowmo = &slow_7, .beats = &beats_7, .default_impacts = &imp_7, .track_slot = 1 },
    .{ .id = 8, .act = "04 月心破局", .title_zh = "决胜高地 · 月心破局", .subtitle_zh = "五人齐推 · 红方月心碎裂", .dur = 4.6, .poster_t = 2.40, .cam = &cam_8, .slowmo = &slow_none, .beats = &beats_8, .default_impacts = &imp_8 },
};

fn evalAatroxSweet(g: *game.Game, stage: u8, t: f32) bool {
    const ae = g.heroes[0][0];
    const re = g.heroes[1][0];
    const ap = g.w.get(ae, .pos).?.p;
    const ah = g.w.get(ae, .hero).?;
    const rp = g.w.get(re, .pos).?.p;
    const rad = g.w.get(re, .unit).?.radius;
    const dir = Vec2.fromAngle(ah.kit.aatrox.q_dir);
    const side = Vec2.init(-dir.y, dir.x);
    const rel = rp.sub(ap);
    const fwd = rel.dot(dir);
    const lat = @abs(rel.dot(side));
    const q3d = rp.dist(ap.add(dir.mul(200)));
    const sweet = switch (stage) {
        0 => fwd >= 425.0 - rad * 0.4 and fwd <= game.data.aatrox.q_len + rad and lat <= game.data.aatrox.q_width * 0.5 + rad,
        1 => blk: {
            const uq = std.math.clamp((fwd - 20.0) / 480.0, 0, 1);
            break :blk fwd >= 340.0 - rad * 0.4 and fwd <= 500.0 + rad and lat <= 100.0 + 160.0 * uq + rad;
        },
        else => q3d <= 140.0 + rad * 0.5,
    };
    const metric = if (stage == 2) q3d else fwd;
    std.debug.print("  aatrox Q{d} @ {d:.2}s: metric={d:.1} sweet={}\n", .{ stage + 1, t, metric, sweet });
    return sweet;
}

fn setupShot(a: *App, id: u8) !void {
    switch (id) {
        1 => {
            try a.newGame(.{ .seed = 7, .player = .aatrox, .autoplay = true, .fog = false, .roster = roster5v5(false) });
            while (a.g.time < 35 and a.g.winner == null) {
                a.g.tick();
                a.g.events.clearRetainingCapacity();
            }
            for ([_]Vec2{ .{ .x = 2400, .y = 2400 }, .{ .x = 2850, .y = 2850 } }) |p| _ = a.g.spawnMinion(.siege, 0, 1, a.g.nav.snap(p), false);
        },
        2 => {
            try prepScene(a, 0b00001, 0b00001, 13, &.{ .{ .slot = 0, .p = .{ .x = 1950, .y = 12300 }, .face_to = .{ .x = 2320, .y = 12670 } }, .{ .slot = 5, .p = .{ .x = 2320, .y = 12670 }, .face_to = .{ .x = 1950, .y = 12300 } } });
            spawnWavePair(a.g, 0, &.{ .{ .x = 1780, .y = 12130 }, .{ .x = 1850, .y = 12420 } }, &.{ .{ .x = 2490, .y = 12840 }, .{ .x = 2420, .y = 12540 } });
        },
        3 => {
            try prepScene(a, 0b00100, 0b00100, 13, &.{ .{ .slot = 2, .p = .{ .x = 6550, .y = 6550 }, .face_to = .{ .x = 7050, .y = 7050 } }, .{ .slot = 7, .p = .{ .x = 7050, .y = 7050 }, .face_to = .{ .x = 6550, .y = 6550 } } });
            spawnWavePair(a.g, 1, &.{ .{ .x = 6700, .y = 6700 }, .{ .x = 6640, .y = 6760 } }, &.{ .{ .x = 6920, .y = 6920 }, .{ .x = 6980, .y = 6860 } });
        },
        4 => {
            try prepScene(a, 0b11000, 0b11000, 13, &.{
                .{ .slot = 3, .p = .{ .x = 11250, .y = 1520 }, .face_to = .{ .x = 12120, .y = 1980 } },
                .{ .slot = 4, .p = .{ .x = 11420, .y = 1610 }, .face_to = .{ .x = 11960, .y = 1890 } },
                .{ .slot = 8, .p = .{ .x = 12120, .y = 1980 }, .face_to = .{ .x = 11250, .y = 1520 } },
                .{ .slot = 9, .p = .{ .x = 11960, .y = 1890 }, .face_to = .{ .x = 11420, .y = 1610 } },
            });
            spawnWavePair(a.g, 2, &.{ .{ .x = 11540, .y = 1480 }, .{ .x = 11600, .y = 1430 } }, &.{ .{ .x = 11840, .y = 1580 }, .{ .x = 11780, .y = 1640 } });
        },
        5 => try prepScene(a, 0b00010, 0b00010, 13, &.{ .{ .slot = 1, .p = .{ .x = 7860, .y = 3420 }, .face_to = .{ .x = 8520, .y = 3620 } }, .{ .slot = 6, .p = .{ .x = 8520, .y = 3620 }, .face_to = .{ .x = 7980, .y = 3480 } } }),
        6 => try prepBaron5v5(a, 14, false),
        7 => try prepBaron5v5(a, 15, true),
        8 => try prepEndgame(a),
        else => return error.UnknownShot,
    }
    a.snd.reset();
    a.snd.began = (id != 1);
    var drain: [audio_per_frame]i16 = undefined;
    for (0..18) |_| a.snd.m.render(&drain);
    a.selecting = false;
    a.hide_ui = true;
    a.cam.cinematic = true;
    a.cam.locked = false;
    a.time_scale = 1.0;
    evalCam(a, shots[id - 1].cam, slotEntity(a.g, shots[id - 1].track_slot), 0, true);
    try look.warm(a, 0.2);
}

fn pushImpact(res: *ShotResult, t: f32) void {
    if (res.impacts_n >= res.impacts.len) return;
    if (res.impacts_n > 0 and @abs(res.impacts[res.impacts_n - 1] - t) < 0.25) return;
    res.impacts[res.impacts_n] = t;
    res.impacts_n += 1;
}

fn recordShot(a: *App, meta: ShotMeta) !ShotResult {
    try setupShot(a, meta.id);
    const w = a.r.extent.width;
    const h = a.r.extent.height;
    const px = try a.gpa.alloc(u8, @as(usize, w) * h * 4);
    defer a.gpa.free(px);
    const mp4_path = try std.fmt.allocPrint(a.gpa, "zig-out/trailer/shot_{d:0>2}.mp4", .{meta.id});
    defer a.gpa.free(mp4_path);
    const wav_path = try std.fmt.allocPrint(a.gpa, "zig-out/trailer/shot_{d:0>2}.wav", .{meta.id});
    defer a.gpa.free(wav_path);

    var vid = try Video.initFps(a.gpa, a.io, mp4_path, w, h, 60.0);
    errdefer vid.abort();
    var pcm: std.ArrayList(i16) = .empty;
    defer pcm.deinit(a.gpa);

    var fired: [32]bool = @splat(false);
    var res: ShotResult = .{ .id = meta.id, .act = meta.act, .title_zh = meta.title_zh, .subtitle_zh = meta.subtitle_zh, .dur = meta.dur, .poster_t = meta.poster_t, .kills = 0, .winner = null };
    for (meta.slowmo, 0..) |sw, i| {
        if (i >= res.slowmo.len) break;
        res.slowmo[i] = sw;
        res.slowmo_n += 1;
    }

    var prev_kills = a.g.team_kills[0] + a.g.team_kills[1];
    var prev_q_stage: u8 = 0;
    var aatrox_sweet: u8 = 0;
    var win_t: ?f32 = null;
    const track_ent = slotEntity(a.g, meta.track_slot);
    const total_frames: usize = @intFromFloat(@round(meta.dur * 60.0));

    for (0..total_frames) |fi| {
        const t = @as(f32, @floatFromInt(fi)) * step;
        for (meta.beats, 0..) |b, bi| if (!fired[bi] and t >= b.t) {
            fired[bi] = true;
            execBeat(a.g, b);
        };
        var scale: f32 = 1.0;
        for (res.slowmo[0..res.slowmo_n]) |sw| if (t >= sw.t0 and t <= sw.t1) {
            scale = sw.scale;
        };
        a.time_scale = scale;
        evalCam(a, meta.cam, track_ent, t, false);
        a.r.capture = px;
        try a.frame(step, true);
        try vid.pushFrame(px);

        const pcm_slice = try pcm.addManyAsSlice(a.gpa, audio_per_frame);
        a.snd.m.render(pcm_slice);

        if (meta.id == 2) {
            const q_now = a.g.w.get(a.g.heroes[0][0], .hero).?.kit.aatrox.q_stage;
            if (q_now != prev_q_stage) {
                if (evalAatroxSweet(a.g, prev_q_stage, t)) aatrox_sweet += 1;
                if (prev_q_stage < 2) pushImpact(&res, t);
                prev_q_stage = q_now;
            }
        }
        const kills_now = a.g.team_kills[0] + a.g.team_kills[1];
        if (kills_now > prev_kills) {
            res.kills += kills_now - prev_kills;
            prev_kills = kills_now;
            pushImpact(&res, t);
        }
        if (a.g.winner != null and win_t == null) {
            win_t = t;
            res.winner = a.g.winner;
            pushImpact(&res, t);
            if (res.slowmo_n < res.slowmo.len) {
                res.slowmo[res.slowmo_n] = .{ .t0 = t, .t1 = @min(meta.dur, t + 1.25), .scale = 0.28 };
                res.slowmo_n += 1;
            }
        }
    }
    try vid.finish();
    try bake.wav(a.io, wav_path, pcm.items, 2);

    if (res.impacts_n == 0) {
        for (meta.default_impacts) |di| pushImpact(&res, di);
    } else if (meta.id == 8 and win_t != null) {
        res.poster_t = @min(meta.dur - 0.3, win_t.? + 0.18);
    }
    if (meta.id == 2) std.debug.print("aatrox_sweet={d}/3\n", .{aatrox_sweet});
    std.debug.print("trailer shot {d:0>2}: {d}x{d} {d:.2}s kills={d} winner={?d} impacts={d}\n", .{ meta.id, w, h, meta.dur, res.kills, res.winner, res.impacts_n });
    return res;
}

fn writeJson(a: *App, results: []const ShotResult) !void {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(a.gpa);
    try out.appendSlice(a.gpa, "{\n  \"shots\": [\n");
    for (results, 0..) |r, idx| {
        const line = try std.fmt.allocPrint(a.gpa, "    {{\"id\": {d}, \"act\": \"{s}\", \"title_zh\": \"{s}\", \"subtitle_zh\": \"{s}\", \"video\": \"shot_{d:0>2}.mp4\", \"audio\": \"shot_{d:0>2}.wav\", \"duration_s\": {d:.3}, \"poster_time_s\": {d:.3}, \"kills\": {d}, \"impacts_s\": [", .{ r.id, r.act, r.title_zh, r.subtitle_zh, r.id, r.id, r.dur, r.poster_t, r.kills });
        defer a.gpa.free(line);
        try out.appendSlice(a.gpa, line);
        for (r.impacts[0..r.impacts_n], 0..) |imp, ii| {
            const s = try std.fmt.allocPrint(a.gpa, "{s}{d:.3}", .{ if (ii > 0) ", " else "", imp });
            defer a.gpa.free(s);
            try out.appendSlice(a.gpa, s);
        }
        try out.appendSlice(a.gpa, "], \"slowmo_windows\": [");
        for (r.slowmo[0..r.slowmo_n], 0..) |sw, si| {
            const s = try std.fmt.allocPrint(a.gpa, "{s}[{d:.3}, {d:.3}]", .{ if (si > 0) ", " else "", sw.t0, sw.t1 });
            defer a.gpa.free(s);
            try out.appendSlice(a.gpa, s);
        }
        try out.appendSlice(a.gpa, if (idx + 1 < results.len) "]},\n" else "]}\n");
    }
    try out.appendSlice(a.gpa, "  ]\n}\n");
    const file = try std.Io.Dir.cwd().createFile(a.io, "zig-out/trailer/shots.json", .{});
    defer file.close(a.io);
    try file.writeStreamingAll(a.io, out.items);
}

pub fn run(a: *App, topic: []const u8) !void {
    try std.Io.Dir.cwd().createDirPath(a.io, "zig-out/trailer");
    if (!a.snd.on) {
        const raw = try std.Io.Dir.cwd().readFileAlloc(a.io, "zig-out/sounds.bin", a.gpa, .unlimited);
        defer a.gpa.free(raw);
        a.snd.blob = try a.gpa.alignedAlloc(u8, .@"4", raw.len);
        @memcpy(a.snd.blob, raw);
        try a.snd.load(a.snd.blob);
    }
    defer {
        a.cam.cinematic = false;
        a.time_scale = 1.0;
    }
    if (std.mem.startsWith(u8, topic, "trailer:")) {
        const id = try std.fmt.parseInt(u8, topic["trailer:".len..], 10);
        if (id < 1 or id > shots.len) return error.UnknownShot;
        _ = try recordShot(a, shots[id - 1]);
        return;
    }
    var results: [shots.len]ShotResult = undefined;
    for (shots, 0..) |meta, i| results[i] = try recordShot(a, meta);
    try writeJson(a, &results);
    std.debug.print("zig-out/trailer/shots.json ({d} shots)\n", .{shots.len});
}
