//! Hears the match: turns simulation events and state changes into cues. Reads the game, never writes it.
const std = @import("std");
const math = @import("math");
const game = @import("../sim/game.zig");
const cues = @import("cues.zig");
const mixer = @import("mixer.zig");
const Out = @import("out.zig").Out;
const Cue = cues.Cue;
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = game.Entity;
const terrain = game.map.terrain;

pub const Ear = struct { at: Vec2 = .{}, side: u8 = 0 };

/// What one hero was doing last frame.
const Was = struct { p: Vec2 = .{}, alive: bool = true, windup: f32 = 0, walked: f32 = 0, known: bool = false };
/// What the player's hero owned last frame.
const Own = struct { items: u8 = 0, potions: u8 = 0, gold: f32 = 0, points: u8 = 0, level: u8 = 0, known: bool = false };

pub const volumes = [_]f32{ 1, 0.55, 0.25, 0 };

pub const Sound = struct {
    on: bool = false,
    blob: []align(4) u8 = &.{},
    m: mixer.Mixer = .{},
    out: Out = .{},
    rng: std.Random.DefaultPrng = .init(7),
    now: f32 = 0,
    next: [cues.count]f32 = @splat(0), // earliest time each cue may play again
    ends: [cues.count][4]f32 = @splat(@splat(0)), // when its running voices end
    last_take: [cues.count]u8 = @splat(255),
    loops: [cues.count]f32 = @splat(0),
    plays: [cues.count]u32 = @splat(0), // for the offline report
    volume: usize = 0, // index into `volumes`
    heroes: [2][game.team_size]Was = @splat(@splat(.{})),
    own: Own = .{},
    warned: Entity = .none,
    began: bool = false,
    over: bool = false,
    shop: bool = false,
    hot: ?[2]f32 = null,

    /// Load sounds.bin and open the device. Without either the game is silent.
    pub fn start(s: *Sound, gpa: std.mem.Allocator, io: std.Io) void {
        s.startAt(gpa, io, "");
    }
    pub fn startAt(s: *Sound, gpa: std.mem.Allocator, io: std.Io, bundle_dir: []const u8) void {
        s.open(gpa, io, bundle_dir) catch |e| std.debug.print("sound off: {t}\n", .{e});
    }
    fn open(s: *Sound, gpa: std.mem.Allocator, io: std.Io, bundle_dir: []const u8) !void {
        const blob: []u8 = blk: {
            if (bundle_dir.len > 0) {
                const p = try std.fs.path.join(gpa, &.{ bundle_dir, "sounds.bin" });
                defer gpa.free(p);
                if (std.Io.Dir.cwd().readFileAlloc(io, p, gpa, .unlimited)) |buf| break :blk buf else |_| {}
            }
            const dir = try std.process.executableDirPathAlloc(io, gpa);
            defer gpa.free(dir);
            for ([_][]const u8{ "../sounds.bin", "sounds.bin" }) |name| {
                const path = try std.fs.path.join(gpa, &.{ dir, name });
                defer gpa.free(path);
                break :blk std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .unlimited) catch continue;
            } else break :blk try std.Io.Dir.cwd().readFileAlloc(io, "zig-out/sounds.bin", gpa, .unlimited);
        };
        defer gpa.free(blob);
        s.blob = try gpa.alignedAlloc(u8, .@"4", blob.len);
        @memcpy(s.blob, blob);
        try s.load(s.blob);
        try s.out.start(&s.m);
    }
    /// `blob` outlives the device.
    pub fn load(s: *Sound, blob: []align(4) const u8) !void {
        s.m = try .init(blob);
        s.on = true;
    }
    pub fn deinit(s: *Sound, gpa: std.mem.Allocator) void {
        s.out.stop();
        gpa.free(s.blob);
    }

    /// A different match: forget the old one.
    pub fn reset(s: *Sound) void {
        s.heroes = @splat(@splat(.{}));
        s.own = .{};
        s.warned = .none;
        s.began = false;
        s.over = false;
        s.shop = false;
        if (!s.on) return;
        s.m.post(.{ .op = .clear });
        s.loops = @splat(0);
    }
    pub fn setMaster(s: *Sound, v: f32) void {
        if (!s.on) return;
        s.m.post(.{ .op = .master, .gain = std.math.clamp(v, 0, 1) });
    }
    pub fn setBus(s: *Sound, bus: cues.Bus, v: f32) void {
        if (!s.on) return;
        s.m.post(.{ .op = .bus, .bus = bus, .gain = std.math.clamp(v, 0, 1) });
    }
    pub fn cycleVolume(s: *Sound) f32 {
        s.volume = (s.volume + 1) % volumes.len;
        s.m.post(.{ .op = .master, .gain = volumes[s.volume] });
        return volumes[s.volume];
    }

    /// Play unplaced.
    pub fn ui(s: *Sound, c: Cue) void {
        s.emit(c, 1, 0, 0);
    }
    fn emit(s: *Sound, c: Cue, gain: f32, pan: f32, dull: f32) void {
        if (!s.on) return;
        const i = @intFromEnum(c);
        const d = cues.sound(c);
        if (s.now < s.next[i]) return;
        const slot = for (s.ends[i][0..@min(d.max, 4)]) |*e| {
            if (e.* <= s.now) break e;
        } else return;
        const r = s.rng.random();
        const h = &s.m.heads[i];
        var take = r.uintLessThan(u32, h.n);
        if (h.n > 1 and take == s.last_take[i]) take = (take + 1) % h.n;
        s.last_take[i] = @intCast(take);
        const pitch = 1 + (r.float(f32) * 2 - 1) * d.jitter;
        s.next[i] = s.now + d.gap;
        // A tail may overlap; count a voice as busy for half of its length.
        slot.* = s.now + @as(f32, @floatFromInt(h.takes[take].len)) / cues.rate * 0.5;
        s.plays[i] += 1;
        s.m.post(.{ .op = .play, .cue = c, .take = @intCast(take), .gain = gain, .pan = pan, .pitch = pitch, .dull = dull });
    }
    fn at(s: *Sound, ear: Ear, c: Cue, p: Vec2) void {
        s.atGain(ear, c, p, 1);
    }
    fn atGain(s: *Sound, ear: Ear, c: Cue, p: Vec2, k: f32) void {
        const h = place(ear, p, cues.sound(c).far);
        if (h.gain * k > 0.02) s.emit(c, h.gain * k, h.pan, h.dull);
    }
    fn loop(s: *Sound, c: Cue, gain: f32) void {
        if (!s.on) return;
        const l = &s.loops[@intFromEnum(c)];
        if (gain == l.* or (gain > 0 and @abs(gain - l.*) < 0.02)) return;
        if (l.* <= 0 and gain > 0) s.plays[@intFromEnum(c)] += 1;
        l.* = gain;
        s.m.post(.{ .op = .loop, .cue = c, .gain = gain });
    }

    /// Menus. `hot` is where the pointer rests on a button.
    pub fn interface(s: *Sound, pressed: bool, hot: ?[2]f32, shop: bool) void {
        if (pressed) s.ui(.ui_click);
        if (hot) |h| {
            if (s.hot == null or s.hot.?[0] != h[0] or s.hot.?[1] != h[1]) s.ui(.ui_hover);
        }
        s.hot = hot;
        if (shop != s.shop) s.ui(if (shop) .shop_open else .shop_close);
        s.shop = shop;
    }

    /// Hero select: night ambience + gentle music bed.
    pub fn lobby(s: *Sound, dt: f32) void {
        s.now += dt;
        s.loop(.night, 0.8);
        s.loop(.music_bed, 0.85);
        for ([_]Cue{ .river, .kiln_bed, .forest_bed, .heartbeat, .recall }) |c| s.loop(c, 0);
    }

    /// Once per frame, before the events are drained.
    pub fn match(s: *Sound, g: *Game, ear: Ear, dt: f32) void {
        s.now += dt;
        if (!s.began) {
            s.began = true;
            s.ui(.match_start);
        }
        for (g.events.items) |e| s.event(g, ear, e);
        for (0..2) |t| for (g.heroes[t], &s.heroes[t]) |e, *w| s.hero(g, ear, e, w);
        s.player(g, ear);
        s.loop(.night, 1);
        s.loop(.music_bed, 0.72);
        const m = ear.at.mul(1 / game.map.unit_per_m);
        // Distance to water in metres, negative inside.
        const riv = std.math.clamp(1 - terrain.water(m) / 10, 0, 1);
        s.loop(.river, riv);
        // Kiln hearth near either base; forest breeze away from bases & river.
        const d_base = @min(ear.at.dist(game.map.core), ear.at.dist(game.map.forTeam(game.map.core, 1)));
        const kiln = std.math.clamp(1 - d_base / 3200, 0, 1);
        s.loop(.kiln_bed, kiln);
        s.loop(.forest_bed, std.math.clamp(1 - @max(riv, kiln), 0.15, 0.85));
        if (g.winner) |w| if (!s.over) {
            s.over = true;
            s.ui(if (w == ear.side) .win else .lose);
        };
    }

    fn styleCastCue(st: game.data.Style) Cue {
        return switch (st) {
            .cleave => .q_cast,
            .mend => .w_cast,
            .charge => .e_cast,
            .sunder => .r_cast,
            .whet => .ash_q,
            .whirl => .ash_w,
            .vault => .ash_e,
            .grove => .ash_r,
            .aatrox_q => .aatrox_q,
            .aatrox_w => .aatrox_w,
            .aatrox_e => .aatrox_e,
            .aatrox_r => .aatrox_r,
            .riven_q => .riven_q,
            .riven_w => .riven_w,
            .riven_e => .riven_e,
            .riven_r => .riven_r,
            .fiora_q => .fiora_q,
            .fiora_w => .fiora_w,
            .fiora_e => .fiora_e,
            .fiora_r => .fiora_r,
            .irelia_q => .irelia_q,
            .irelia_w => .irelia_w,
            .irelia_e => .irelia_e,
            .irelia_r => .irelia_r,
            .camille_q => .camille_q,
            .camille_w => .camille_w,
            .camille_e => .camille_e,
            .camille_r => .camille_r,
            .darius_q => .darius_q,
            .darius_w => .darius_w,
            .darius_e => .darius_e,
            .darius_r => .darius_r,
            .mordekaiser_q => .mordekaiser_q,
            .mordekaiser_w => .mordekaiser_w,
            .mordekaiser_e => .mordekaiser_e,
            .mordekaiser_r => .mordekaiser_r,
            .volibear_q => .volibear_q,
            .volibear_w => .volibear_w,
            .volibear_e => .volibear_e,
            .volibear_r => .volibear_r,
            .sett_q => .sett_q,
            .sett_w => .sett_w,
            .sett_e => .sett_e,
            .sett_r => .sett_r,
            .arc_slash, .dash_strike => .ash_q,
            .bolt_phys => .riven_q,
            .zone_magic, .zone_phys => .darius_q,
            .buff_shield, .buff_haste => .w_cast,
            .bolt_magic, .summon_cast => .aatrox_q,
            .wall_field => .camille_e,
            .ult_burst => .r_cast,
            .ult_control => .volibear_r,
        };
    }

    fn heroSwingCue(k: game.data.HeroKind) Cue {
        return switch (@intFromEnum(game.data.visualBase(k))) {
            0 => .swing,
            1, 3, 4, 5, 6 => .swing_blade,
            2, 7, 8 => .swing_heavy,
            9, 10 => .swing_fist,
            else => .swing,
        };
    }

    fn heroHitCue(k: game.data.HeroKind) Cue {
        return switch (@intFromEnum(game.data.visualBase(k))) {
            0 => .hit,
            1, 3, 4, 5, 6 => .hit_blade,
            2, 7, 8 => .hit_fire,
            9, 10 => .hit_thunder,
            else => .hit,
        };
    }

    fn event(s: *Sound, g: *Game, ear: Ear, ev: game.Event) void {
        switch (ev) {
            .damage => |d| s.damage(g, ear, d),
            .gold => |x| if (x.hero.eql(g.player)) s.ui(.gold),
            .heal => {},
            .kill => |k| s.kill(g, ear, k),
            .cast => |c| if (g.seen(c.src, ear.side)) s.at(ear, styleCastCue(c.a.style), c.p),
            .release => |c| if (g.seen(c.src, ear.side)) switch (c.a.style) {
                .mend => s.at(ear, .w_hit, c.p),
                .charge => s.at(ear, .e_dash, c.p),
                .aatrox_e => s.at(ear, .aatrox_e, c.p),
                .aatrox_r => s.at(ear, .aatrox_r, c.p),
                .riven_e => s.at(ear, .riven_e, c.p),
                .riven_r => s.at(ear, .riven_r, c.p),
                .irelia_q => s.at(ear, .irelia_q, c.p),
                .irelia_w => s.at(ear, .irelia_w, c.p),
                .mordekaiser_w => s.at(ear, .mordekaiser_w, c.p),
                .volibear_r => s.at(ear, .volibear_r, c.p),
                .sett_r => s.at(ear, .sett_r, c.p),
                else => {},
            },
            .cancel => |c| if (g.seen(c.src, ear.side)) s.at(ear, .cancel, g.w.get(c.src, .pos).?.p),
            .area => |a| s.at(ear, switch (a.a.style) {
                .cleave => .q_hit,
                .mend => .w_hit,
                .charge => .e_hit,
                .sunder => .r_burst,
                else => styleCastCue(a.a.style),
            }, a.p),
            .kit => |k| switch (k.tag) {
                .reassemble => s.at(ear, .r_return, k.p),
                .vault, .launch => s.at(ear, .ash_e, k.p),
                .slash => s.at(ear, .ash_q, k.p),
                .aatrox_q => s.at(ear, .aatrox_q, k.p),
                .aatrox_tether, .aatrox_pull => s.at(ear, .aatrox_w, k.p),
                .aatrox_ult => s.at(ear, .aatrox_r, k.p),
                .riven_q => s.at(ear, .riven_q, k.p),
                .riven_r => s.at(ear, .riven_r, k.p),
                .fiora_q => {},
                .fiora_vital => s.at(ear, .fiora_q, k.p),
                .fiora_parry => s.at(ear, .fiora_w, k.p),
                .fiora_r, .fiora_zone => s.at(ear, .fiora_r, k.p),
                .irelia_w => s.at(ear, .irelia_w, k.p),
                .irelia_e => s.at(ear, .irelia_e, k.p),
                .irelia_cage => s.at(ear, .irelia_r, k.p),
                .camille_q => s.at(ear, .camille_q, k.p),
                .camille_hook => s.at(ear, .camille_e, k.p),
                .camille_cage => s.at(ear, .camille_r, k.p),
                .darius_q => s.at(ear, .darius_q, k.p),
                .darius_e => s.at(ear, .darius_e, k.p),
                .darius_r => s.at(ear, .darius_r, k.p),
                .mordekaiser_q => s.at(ear, .mordekaiser_q, k.p),
                .mordekaiser_w => s.at(ear, .mordekaiser_w, k.p),
                .mordekaiser_e => s.at(ear, .mordekaiser_e, k.p),
                .mordekaiser_realm => s.at(ear, .mordekaiser_r, k.p),
                .volibear_w => s.at(ear, .volibear_w, k.p),
                .volibear_e => s.at(ear, .volibear_e, k.p),
                .volibear_r => s.at(ear, .volibear_r, k.p),
                .sett_w => s.at(ear, .sett_w, k.p),
                .sett_e => s.at(ear, .sett_e, k.p),
                .sett_r => s.at(ear, .sett_r, k.p),
                .plant, .perch, .ash_end, .mordekaiser_aura => {},
            },
            .shot => |x| if (g.w.get(x.src, .unit)) |u| switch (u.kind) {
                .tower => s.at(ear, .tower_shot, x.p),
                .siege => s.at(ear, .siege_shot, x.p),
                .ranged => s.at(ear, .ranged_shot, x.p),
                else => {},
            },
            .flash => {},
            .ward => |w| if (w.team == ear.side or g.inSight(ear.side, w.p)) s.at(ear, .ward_place, w.p),
            .objective => |o| s.ui(if (o.spawn) .boss_spawn else .boss_slain),
            .level_up => |l| if (l.hero.eql(g.player)) s.ui(.level_up) else if (g.seen(l.hero, ear.side)) s.atGain(ear, .level_up, g.w.get(l.hero, .pos).?.p, 0.3),
            .proj_interact, .form_swap, .morph => {},
        }
    }

    fn damage(s: *Sound, g: *Game, ear: Ear, d: anytype) void {
        const mine = d.src.eql(g.player);
        const me = d.dst.eql(g.player);
        if (!me and g.w.get(d.dst, .unit) != null and !g.seen(d.dst, ear.side)) return;
        const mx = if (g.w.get(d.dst, .health)) |h| h.max else 1000;
        if (me and d.amount > mx * 0.03) s.ui(.struck);
        const k: f32 = if (mine or me) 1 else 0.6; // your own fight stands out
        if (!d.basic) {
            if (d.amount > mx * 0.03) s.atGain(ear, .skill_hit, d.p, k);
            return;
        }
        const built = if (g.w.get(d.dst, .unit)) |u| switch (u.kind) {
            .hero, .melee, .ranged, .siege, .summon => false,
            else => true,
        } else false;
        const src = if (g.w.get(d.src, .unit)) |u| u.kind else .melee;
        switch (src) {
            .hero => {
                const hk = if (g.w.get(d.src, .hero)) |h| h.kind else .warden;
                s.atGain(ear, if (d.crit) .crit else if (built) .stone_hit else heroHitCue(hk), d.p, k);
            },
            .tower => s.at(ear, .tower_hit, d.p),
            .siege => s.at(ear, .siege_hit, d.p),
            else => s.at(ear, if (built) .stone_hit else .minion_hit, d.p),
        }
    }

    fn kill(s: *Sound, g: *Game, ear: Ear, k: anytype) void {
        const lost = k.team == ear.side;
        switch (k.victim_kind) {
            .hero => {
                s.at(ear, .hero_die, k.p);
                const total_kills = g.team_kills[0] + g.team_kills[1];
                if (total_kills == 1) {
                    s.ui(.first_blood);
                } else if (g.w.get(k.killer, .hero)) |kh| {
                    if (kh.streak >= 3) s.ui(.multi_kill) else s.ui(if (k.victim.eql(g.player)) .died else if (k.killer.eql(g.player)) .kill_mine else if (lost) .kill_theirs else .kill_ours);
                } else s.ui(if (k.victim.eql(g.player)) .died else if (lost) .kill_theirs else .kill_ours);
            },
            .melee, .ranged, .siege => s.at(ear, .minion_die, k.p),
            .core => s.at(ear, .core_fall, k.p),
            else => {
                s.at(ear, .tower_fall, k.p);
                s.ui(if (lost) .tower_ours else .tower_theirs);
            },
        }
    }

    fn hero(s: *Sound, g: *Game, ear: Ear, e: Entity, w: *Was) void {
        const u = g.w.get(e, .unit) orelse {
            w.known = false;
            return;
        };
        const p = g.w.get(e, .pos).?.p;
        const windup = if (g.w.get(e, .attack)) |a| a.windup else 0;
        defer w.* = .{ .p = p, .alive = u.alive, .windup = windup, .walked = w.walked, .known = true };
        if (!w.known or !u.alive) return;
        if (!g.seen(e, ear.side)) return;
        if (!w.alive) return s.at(ear, .respawn, p);
        const moved = p.dist(w.p);
        if (moved > 250) return s.at(ear, if (g.inFountain(e)) .recall_done else .blink, p);
        if (windup > 0 and w.windup <= 0) {
            const hk = if (g.w.get(e, .hero)) |h| h.kind else .warden;
            s.at(ear, heroSwingCue(hk), p);
        }
        if (g.w.get(e, .mover).?.dash_t > 0) return;
        w.walked += moved;
        if (w.walked < 140) return;
        w.walked = 0;
        const wet = terrain.water(p.mul(1 / game.map.unit_per_m)) < -0.3;
        s.atGain(ear, if (wet) .step_water else .step, p, if (e.eql(g.player)) 1 else 0.6);
    }

    fn player(s: *Sound, g: *Game, ear: Ear) void {
        const h = g.w.get(g.player, .hero) orelse return;
        const hp = g.w.get(g.player, .health).?;
        const alive = g.w.get(g.player, .unit).?.alive;
        const frac = hp.hp / @max(hp.max, 1);
        s.loop(.heartbeat, if (alive and frac < 0.25 and g.winner == null) std.math.clamp(1.2 - frac * 3, 0.3, 1) else 0);
        s.loop(.recall, if (alive and h.recall > 0) 1 else 0);

        var o: Own = .{ .gold = h.gold, .points = h.points, .level = h.level, .known = true };
        for (h.items) |it| {
            if (it != .none) o.items += 1;
            if (it == .potion) o.potions += 1;
        }
        const was = s.own;
        s.own = o;
        if (was.known) {
            if (o.gold < was.gold - 20) s.ui(.buy) else if (o.items < was.items) s.ui(if (o.potions < was.potions and o.gold < was.gold + 15) .potion else .sell);
            if (o.points < was.points and o.level == was.level) s.ui(.learn);
        }
        // A tower has just turned on you.
        var by: Entity = .none;
        var q = g.w.query(&.{ .tower, .unit });
        while (q.next()) |r| if (alive and r.get(.unit).alive and r.get(.unit).team != ear.side and r.get(.tower).target.eql(g.player)) {
            by = r.e;
        };
        if (!by.isNone() and !by.eql(s.warned)) s.ui(.tower_warn);
        s.warned = by;
    }
};

/// Loudness, side and dullness of a point heard from above the camera's focus.
fn place(ear: Ear, p: Vec2, far: f32) struct { gain: f32, pan: f32, dull: f32 } {
    const d = p.sub(ear.at);
    const near: f32 = 500;
    const f = std.math.clamp((d.len() - near) / (far - near), 0, 1);
    const turn: f32 = if (ear.side == 0) 1 else -1;
    return .{ .gain = (1 - f) * (1 - f), .pan = std.math.clamp(d.x * turn / 1500, -1, 1) * 0.7, .dull = f };
}

test "sounds fade with distance and follow the viewer's side" {
    const a = place(.{}, .{ .x = 400, .y = 0 }, 2000);
    try std.testing.expect(a.gain == 1 and a.pan > 0 and a.dull == 0);
    try std.testing.expect(place(.{ .side = 1 }, .{ .x = 400, .y = 0 }, 2000).pan < 0);
    try std.testing.expect(place(.{}, .{ .x = 2100, .y = 0 }, 2000).gain == 0);
}
test "a match with sound attached stays identical" {
    const hash = @import("../sim/hash.zig");
    const gpa = std.testing.allocator;
    const a = try Game.create(gpa, .{ .seed = 3, .autoplay = true });
    defer a.destroy();
    const b = try Game.create(gpa, .{ .seed = 3, .autoplay = true });
    defer b.destroy();
    var s: Sound = .{};
    for (0..1800) |_| {
        a.tick();
        b.tick();
        s.match(b, .{ .at = b.w.get(b.player, .pos).?.p }, game.dt);
        a.events.clearRetainingCapacity();
        b.events.clearRetainingCapacity();
    }
    try std.testing.expectEqual(hash.of(a), hash.of(b));
}
