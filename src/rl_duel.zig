const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const ai = @import("sim/ai.zig");
const replay = @import("net/replay.zig");
const rl_env = @import("rl/env.zig");
const policy_mod = @import("rl/policy.zig");
const weights_mod = @import("rl/weights.zig");
const duel_setup = @import("duel_setup.zig");
const draft_mod = @import("client_draft.zig");
const style = @import("style.zig");
const icons = @import("icons.zig");
const ui_mod = @import("ui.zig");
const plat_mod = @import("platform.zig");
const App = @import("app.zig").App;
const Game = game.Game;
const map = game.map;
const Vec2 = math.Vec2;
const Rect = ui_mod.Rect;
const is_ios = plat_mod.is_ios;

pub const Mode = duel_setup.Mode;
pub const Backend = enum { local, tcp };
pub const PanelAction = enum { none, to_setup, to_home };
pub const cross9_heroes = duel_setup.cross9_heroes;

fn heroName(h: game.data.HeroKind) []const u8 {
    return game.data.hero(h).name;
}

pub const Duel = struct {
    backend: Backend = .tcp,
    stream: ?std.Io.net.Stream = null,
    loaded: ?*weights_mod.Loaded = null,
    pstate: ?policy_mod.State = null,
    waiting_weights: bool = false,
    port: u16 = 17777,
    human_idx: usize = 0,
    ai_idx: usize = 1,
    mode: Mode = .fair_lv6,
    greedy: bool = true,
    rng: std.Random.DefaultPrng = .init(0x9E3779B97F4A7C15),
    round: u32 = 0,
    human_wins: u32 = 0,
    ai_wins: u32 = 0,
    round_over: bool = false,
    human_won_last: bool = false,
    tick_acc: u32 = 0,
    frameskip: u32 = 2,
    need_reset: bool = true,
    connected: bool = false,
    countdown: f32 = 0,
    go_flash: f32 = 0,
    round_time: f32 = 0,
    end_delay: f32 = 0,
    drawer_open: bool = false,
    drawer_h: usize = 0,
    drawer_a: usize = 1,
    drawer_mode: Mode = .fair_lv6,
    drawer_greedy: bool = true,
    human_dmg: f32 = 0,
    ai_dmg: f32 = 0,
    winner_hp: f32 = 0,
    winner_max: f32 = 1,
    winner_hp_pct: f32 = 0,
    history: [10]bool = @splat(false),
    history_n: usize = 0,
    structs: [2][rl_env.struct_n]game.Entity = @splat(@splat(.none)),
    agent: rl_env.Agent = .{ .seat = 5, .team = 1 },
};

fn bindLocalWeights(a: *App, d: *Duel) void {
    const store = a.ai_weights orelse return;
    const next = store.acquire() orelse return;
    if (d.loaded) |cur| {
        if (cur == next) {
            next.release();
            return;
        }
    }
    const need_state = if (d.pstate) |*ps|
        ps.h_dim != next.policy.header.h_dim or ps.d_ent != next.policy.header.d_ent or ps.self_in != next.policy.header.selfIn()
    else
        true;
    if (need_state) {
        const ns = policy_mod.State.init(a.gpa, &next.policy) catch {
            next.release();
            return;
        };
        if (d.pstate) |*old_ps| old_ps.deinit(a.gpa);
        d.pstate = ns;
    } else if (d.pstate) |*ps| {
        ps.reset();
    }
    if (d.loaded) |old_l| old_l.release();
    d.loaded = next;
    d.frameskip = @max(1, next.policy.header.frameskip);
    d.waiting_weights = false;
    d.connected = true;
}

pub fn startLocalCfg(a: *App, cfg: duel_setup.Launch) !void {
    stop(a);
    a.training = null;
    if (a.ai_weights) |w| w.recheck();
    const d = try a.gpa.create(Duel);
    const hi = cfg.human_idx % cross9_heroes.len;
    const ai_i = if (cfg.ai_idx % cross9_heroes.len == hi) (hi + 1) % cross9_heroes.len else cfg.ai_idx % cross9_heroes.len;
    d.* = .{
        .backend = .local,
        .human_idx = hi,
        .ai_idx = ai_i,
        .mode = cfg.mode,
        .greedy = cfg.greedy,
        .waiting_weights = true,
        .connected = false,
        .rng = .init(a.seed ^ 0xA5A5A5A55A5A5A5A),
    };
    bindLocalWeights(a, d);
    a.duel = d;
    try resetRound(a, d);
}

pub fn startLocal(a: *App, hero: game.data.HeroKind) !void {
    const hi = duel_setup.heroIdx(hero);
    try startLocalCfg(a, .{
        .human_idx = hi,
        .ai_idx = (hi + 1) % cross9_heroes.len,
        .mode = .fair_lv6,
        .greedy = true,
    });
}

pub fn pollWeights(a: *App, d: *Duel) void {
    if (d.backend != .local or !d.waiting_weights) return;
    bindLocalWeights(a, d);
    if (!d.waiting_weights) resetRound(a, d) catch {};
}

pub fn start(a: *App, hero: game.data.HeroKind, port: u16) !void {
    stop(a);
    a.training = null;
    const d = try a.gpa.create(Duel);
    const hi = duel_setup.heroIdx(hero);
    d.* = .{
        .backend = .tcp,
        .port = port,
        .human_idx = hi,
        .ai_idx = (hi + 1) % cross9_heroes.len,
        .frameskip = 4,
    };
    const addr: std.Io.net.IpAddress = .{ .ip4 = .loopback(port) };
    d.stream = addr.connect(a.io, .{ .mode = .stream }) catch null;
    if (d.stream) |s| {
        var rbuf: [16]u8 = undefined;
        var rd = std.Io.net.Stream.Reader.init(s, a.io, &rbuf);
        var fs_byte: [1]u8 = .{4};
        if (rd.interface.readSliceAll(&fs_byte)) |_| {
            d.frameskip = @max(1, @as(u32, fs_byte[0]));
        } else |_| {
            failConn(d, a.io);
        }
    }
    d.connected = d.stream != null;
    a.duel = d;
    try resetRound(a, d);
}

pub fn stop(a: *App) void {
    const d = a.duel orelse return;
    if (d.stream) |s| s.close(a.io);
    if (d.pstate) |*ps| ps.deinit(a.gpa);
    if (d.loaded) |l| l.release();
    a.gpa.destroy(d);
    a.duel = null;
}

pub fn isPaused(d: *const Duel) bool {
    return d.waiting_weights or d.countdown > 0 or d.drawer_open;
}

pub fn update(d: *Duel, dt: f32, skip_countdown: bool) void {
    if (d.go_flash > 0) d.go_flash = @max(0, d.go_flash - dt);
    if (d.waiting_weights or d.drawer_open) return;
    if (d.countdown > 0) {
        if (skip_countdown) {
            d.countdown = 0;
            d.go_flash = 0.7;
        } else {
            d.countdown -= dt;
            if (d.countdown <= 0) {
                d.countdown = 0;
                d.go_flash = 0.7;
            }
        }
        return;
    }
    if (d.round_over) {
        d.end_delay += dt;
    } else {
        d.round_time += dt;
    }
}

pub fn consumeEvents(d: *Duel, g: *const Game) void {
    if (d.round_over) return;
    for (g.events.items) |ev| switch (ev) {
        .damage => |dmg| {
            if (dmg.src.eql(g.player)) d.human_dmg += dmg.amount else if (dmg.src.eql(d.agent.e)) d.ai_dmg += dmg.amount;
        },
        else => {},
    };
}

pub fn resetRound(a: *App, d: *Duel) !void {
    d.round += 1;
    if (d.backend == .local) {
        bindLocalWeights(a, d);
        if (d.pstate) |*ps| ps.reset();
    }
    const seed = a.seed ^ (@as(u64, d.round) *% 0x9E3779B97F4A7C15);
    const human_h = cross9_heroes[d.human_idx];
    const ai_h = cross9_heroes[d.ai_idx];
    var roster: game.Roster = @splat(@splat(.{ .control = .none, .hero = .riven }));
    roster[0][0] = .{ .hero = human_h, .control = .human };
    roster[1][0] = .{ .hero = ai_h, .control = .human };
    try a.newGame(.{ .seed = seed, .roster = roster, .fog = true, .lanes = 0, .side = 0 });

    var setup: replay.Setup = .{
        .seat_mask = (1 << 0) | (1 << 5),
        .no_tower_attack = true,
        .start_gold = 1200,
    };
    if (d.mode == .fair_lv6) {
        setup.start_level = 6;
        setup.arena_radius = 1000;
        setup.arena_min = 260;
        setup.arena_rate = 35;
        setup.arena_delay_ds = 40;
        setup.spawn_mid = 420;
    } else {
        var rng = std.Random.DefaultPrng.init(seed ^ 0x517cc1b727220a95);
        const rand = rng.random();
        var cx: f32 = map.wf * 0.5;
        var cy: f32 = map.hf * 0.5;
        var tries: usize = 0;
        while (tries < 32) : (tries += 1) {
            const tx = 2200.0 + rand.float(f32) * (map.wf - 4400.0);
            const ty = 2200.0 + rand.float(f32) * (map.hf - 4400.0);
            const cand = Vec2.init(tx, ty);
            if (!a.g.nav.walkable(cand)) continue;
            var ok_n: usize = 0;
            for (0..8) |k| {
                const p8 = cand.add(Vec2.fromAngle(@as(f32, @floatFromInt(k)) * std.math.tau / 8.0).mul(200.0));
                if (a.g.nav.walkable(p8)) ok_n += 1;
            }
            if (ok_n >= 4) {
                cx = tx;
                cy = ty;
                break;
            }
        }
        setup.arena_cx = @intFromFloat(@round(cx));
        setup.arena_cy = @intFromFloat(@round(cy));
        setup.spawn_angle_deg = rand.intRangeLessThan(u16, 0, 360);
        setup.start_level = rand.intRangeAtMost(u8, 3, 6);
        setup.spawn_mid = rand.intRangeAtMost(u16, 200, 750);
        setup.arena_radius = 1000;
        setup.arena_min = 240;
        setup.arena_rate = 45;
        setup.arena_delay_ds = 25;
        setup.hp_bp[0] = rand.intRangeAtMost(u16, 1500, 10000);
        setup.hp_bp[5] = rand.intRangeAtMost(u16, 1500, 10000);
        for ([_]usize{ 0, 5 }) |si| {
            for (0..4) |slot| {
                if (rand.float(f32) < 0.30) setup.skill_cd_ds[si][slot] = @intCast(rand.intRangeAtMost(u16, 5, 50));
                if (rand.float(f32) < 0.15) setup.skill_cd_ds[si][slot] = 255;
            }
            if (rand.float(f32) < 0.45) {
                setup.skill_cd_ds[si][4] = if (rand.boolean()) 255 else @intCast(rand.intRangeAtMost(u16, 20, 80));
            }
        }
    }

    const bots = replay.applySetup(a.g, setup);
    d.structs = rl_env.Batch.scanStructs(a.g);
    d.agent = .{ .seat = 5, .team = 1, .e = a.g.heroes[1][0], .up = bots[5] };
    d.tick_acc = 0;
    d.need_reset = true;
    d.round_over = false;
    d.countdown = if (d.waiting_weights) 0 else 1.4;
    d.go_flash = 0;
    d.round_time = 0;
    d.end_delay = 0;
    d.drawer_open = false;
    d.drawer_h = d.human_idx;
    d.drawer_a = d.ai_idx;
    d.drawer_mode = d.mode;
    d.drawer_greedy = d.greedy;
    d.human_dmg = 0;
    d.ai_dmg = 0;
    d.winner_hp = 0;
    d.winner_max = 1;
    d.winner_hp_pct = 0;
    a.g.events.clearRetainingCapacity();
    a.selecting = false;
    a.cam.locked = true;
    a.cam.at = a.g.w.get(a.g.player, .pos).?.p;
    a.cam.zoom = 13.5;
    a.ui.captured = true;
}

fn failConn(d: *Duel, io: std.Io) void {
    if (d.stream) |s| s.close(io);
    d.stream = null;
    d.connected = false;
}

pub fn onTick(d: *Duel, g: *Game, io: std.Io) void {
    if (d.backend == .local and d.waiting_weights) return;
    const h_alive = g.w.get(g.player, .unit).?.alive;
    const a_alive = g.w.get(d.agent.e, .unit).?.alive;
    if (!d.round_over and (!h_alive or !a_alive)) {
        d.round_over = true;
        d.human_won_last = h_alive;
        d.end_delay = 0;
        const win_e = if (h_alive) g.player else d.agent.e;
        if (g.w.get(win_e, .health)) |whp| {
            d.winner_hp = @max(0, whp.hp);
            d.winner_max = @max(1, whp.max);
            d.winner_hp_pct = std.math.clamp(d.winner_hp * 100.0 / d.winner_max, 0, 100);
        }
        if (h_alive) d.human_wins += 1 else d.ai_wins += 1;
        if (d.history_n < d.history.len) {
            d.history[d.history_n] = h_alive;
            d.history_n += 1;
        } else {
            std.mem.copyForwards(bool, d.history[0 .. d.history.len - 1], d.history[1..]);
            d.history[d.history.len - 1] = h_alive;
        }
        return;
    }
    if (d.round_over) return;
    d.tick_acc += 1;
    if ((d.tick_acc - 1) % d.frameskip != 0) return;

    ai.upkeep(g, d.agent.e, &d.agent.up, g.w.get(d.agent.e, .hero).?);
    var obs: [rl_env.obs_n]f32 = undefined;
    var mask: [rl_env.mask_n]u8 = undefined;
    rl_env.observeGame(g, &d.structs, &d.agent, 2000, 0, &obs, &mask);

    if (d.backend == .local) {
        const l = d.loaded orelse return;
        const ps = &(d.pstate orelse return);
        if (d.need_reset) {
            ps.reset();
            d.need_reset = false;
        }
        const act_out = policy_mod.act(&l.policy, ps, &obs, &mask, d.greedy, if (d.greedy) null else &d.rng);
        rl_env.applyAction(g, &d.agent, act_out);
        return;
    }

    const s = d.stream orelse return;
    var pkt: [1 + rl_env.obs_n * 4 + rl_env.mask_n]u8 = undefined;
    pkt[0] = @intFromBool(d.need_reset);
    @memcpy(pkt[1..][0 .. rl_env.obs_n * 4], std.mem.sliceAsBytes(&obs));
    @memcpy(pkt[1 + rl_env.obs_n * 4 ..][0..rl_env.mask_n], &mask);

    var wbuf: [128]u8 = undefined;
    var rbuf: [64]u8 = undefined;
    var wr = std.Io.net.Stream.Writer.init(s, io, &wbuf);
    wr.interface.writeAll(&pkt) catch return failConn(d, io);
    wr.interface.flush() catch return failConn(d, io);

    var rd = std.Io.net.Stream.Reader.init(s, io, &rbuf);
    var act_out: [4]i32 = undefined;
    rd.interface.readSliceAll(std.mem.asBytes(&act_out)) catch return failConn(d, io);
    d.need_reset = false;
    rl_env.applyAction(g, &d.agent, act_out);
}

pub fn panel(d: *Duel, a: *App, u: *ui_mod.Ui, pressed: []const bool, allow_hotkeys: bool) PanelAction {
    const g = a.g;
    const is_local = d.backend == .local;
    const snap: ?weights_mod.Snapshot = if (is_local and a.ai_weights != null) a.ai_weights.?.snapshot() else null;
    const white = ui_mod.rgba(style.ui.text, 1);
    const dim = ui_mod.rgba(style.ui.dim, 1);
    const acc = ui_mod.rgba(style.ui.obs_accent, 1);
    const acc_hi = ui_mod.rgba(style.ui.obs_accent_hi, 1);
    const rim = ui_mod.rgba(style.ui.obs_rim, 0.9);
    const ally_c = ui_mod.rgba(style.team[0], 1);
    const enemy_c = ui_mod.rgba(style.team[1], 1);
    const good = ui_mod.rgba(style.ui.good, 1);
    const bad = ui_mod.rgba(style.ui.bad, 1);
    const honey = ui_mod.rgba(style.ui.honey, 1);

    drawVersusHeader(d, g, u, snap, white, dim, acc, rim, ally_c, enemy_c, honey, bad, good);

    const pills_x: f32 = if (is_ios) u.w - 14 - u.safe_right - 222 else 10;
    const pills_y: f32 = 66 + u.safe_top;
    const pill_w: f32 = 70;
    const pill_h: f32 = 26;
    const labels = if (is_ios)
        [_][]const u8{ "重开", "换阵", "模式" }
    else
        [_][]const u8{ "F1 重开", "F2 换阵", "F4 模式" };
    const can_pill = allow_hotkeys and !d.waiting_weights and !d.drawer_open and !(d.round_over and d.end_delay >= 0.45);

    var trig_restart = false;
    var trig_drawer = false;
    var trig_mode = false;
    var trig_ai_cycle = false;

    for (labels, 0..) |txt, i| {
        const pr: Rect = .{ .x = pills_x + @as(f32, @floatFromInt(i)) * (pill_w + 6), .y = pills_y, .w = pill_w, .h = pill_h };
        const hov = can_pill and u.hover(pr);
        const lit_on = (i == 1 and d.drawer_open);
        u.slate(pr, 4, ui_mod.rgba(if (lit_on) style.ui.obs_hi else style.ui.obs_bg, 0.90), if (lit_on or hov) acc else rim, if (hov) 0.85 else 0.05);
        u.label(pr.x + pill_w * 0.5, pr.y + pill_h * 0.5, 11, .center, if (lit_on or hov) acc_hi else white, txt);
        if (can_pill and u.button(pr)) switch (i) {
            0 => trig_restart = true,
            1 => trig_drawer = true,
            else => trig_mode = true,
        };
    }

    if (snap) |sn| if (sn.state == .ready_hot and !d.waiting_weights) {
        const hr: Rect = .{ .x = pills_x, .y = pills_y + 32, .w = 222, .h = 22 };
        const hhov = can_pill and u.hover(hr);
        u.slate(hr, 4, ui_mod.rgba(style.ui.obs_hi, 0.92), acc, if (hhov) 0.9 else 0.15);
        u.print(hr.x + hr.w * 0.5, hr.y + 11, 10.5, .center, honey, "新版 v{d} 已就绪 · 下局生效", .{sn.latest_version});
        if (can_pill and u.button(hr)) trig_restart = true;
    };

    if (allow_hotkeys and !d.waiting_weights) {
        if (pressed[@intCast(plat_mod.Key.f2)]) trig_drawer = true;
        if (!d.drawer_open) {
            if (pressed[@intCast(plat_mod.Key.f1)]) trig_restart = true;
            if (pressed[@intCast(plat_mod.Key.f3)]) trig_ai_cycle = true;
            if (pressed[@intCast(plat_mod.Key.f4)]) trig_mode = true;
        }
    }

    if (d.waiting_weights) {
        if (drawWaitingCard(a, u, snap, white, dim, acc, acc_hi, rim, bad)) |ret| return ret;
    } else if (d.drawer_open) {
        drawSwapDrawer(d, a, u, snap, white, dim, acc, acc_hi, rim, ally_c, enemy_c, good);
    } else if (d.round_over and d.end_delay >= 0.45) {
        if (allow_hotkeys and pressed[@intCast(plat_mod.Key.space)]) trig_restart = true;
        const modal_act = drawResultModal(d, u, snap, white, dim, acc, rim, ally_c, enemy_c, good, bad, honey);
        switch (modal_act) {
            .rematch => trig_restart = true,
            .drawer => trig_drawer = true,
            .setup => {
                a.client.duel_setup.human_idx = d.human_idx;
                a.client.duel_setup.ai_idx = d.ai_idx;
                a.client.duel_setup.mode = d.mode;
                a.client.duel_setup.greedy = d.greedy;
                return .to_setup;
            },
            .home => return .to_home,
            .none => {},
        }
    } else if (d.countdown > 0) {
        drawCountdownBanner(d, u, white, dim, acc, acc_hi);
    } else if (d.go_flash > 0) {
        const alpha = @min(@as(f32, 1.0), d.go_flash * 2.0);
        u.outlinedSmooth(u.w * 0.5, 138 + u.safe_top, 30, .center, ui_mod.rgba(style.ui.obs_accent_hi, alpha), ui_mod.rgba(style.ink, alpha * 0.9), true, "开始", .{});
    }

    if (trig_restart) {
        resetRound(a, d) catch {};
    } else if (trig_drawer) {
        d.drawer_open = !d.drawer_open;
        if (d.drawer_open) {
            d.drawer_h = d.human_idx;
            d.drawer_a = d.ai_idx;
            d.drawer_mode = d.mode;
            d.drawer_greedy = d.greedy;
        }
    } else if (trig_mode) {
        d.mode = if (d.mode == .fair_lv6) .uni_rand else .fair_lv6;
        resetRound(a, d) catch {};
    } else if (trig_ai_cycle) {
        d.ai_idx = (d.ai_idx + 1) % cross9_heroes.len;
        if (d.ai_idx == d.human_idx) d.ai_idx = (d.ai_idx + 1) % cross9_heroes.len;
        resetRound(a, d) catch {};
    }
    return .none;
}

fn drawVersusHeader(
    d: *const Duel,
    g: *const Game,
    u: *ui_mod.Ui,
    snap: ?weights_mod.Snapshot,
    white: ui_mod.Color,
    dim: ui_mod.Color,
    acc: ui_mod.Color,
    rim: ui_mod.Color,
    ally_c: ui_mod.Color,
    enemy_c: ui_mod.Color,
    honey: ui_mod.Color,
    bad: ui_mod.Color,
    good: ui_mod.Color,
) void {
    const hw: f32 = @min(@as(f32, 560), @max(@as(f32, 380), u.w - 320));
    const hx = u.w * 0.5 - hw * 0.5;
    const hy: f32 = 6 + u.safe_top;
    const hr: Rect = .{ .x = hx, .y = hy, .w = hw, .h = 54 };
    u.slateBar(hr, 8, ui_mod.rgba(style.ui.obs_bg, 0.92), rim, 0, 0.08);
    if (u.hover(hr)) u.captured = true;
    u.hairline(.{ .x = hx + 2, .y = hy + 6, .w = 3, .h = 42 }, ally_c);
    u.hairline(.{ .x = hx + hw - 5, .y = hy + 6, .w = 3, .h = 42 }, enemy_c);

    const hk = cross9_heroes[d.human_idx];
    const ak = cross9_heroes[d.ai_idx];
    const hd_h = game.data.hero(hk);
    const hd_a = game.data.hero(ak);
    const bar_w = @min(@as(f32, 118), hw * 0.21);

    u.icon(.{ .x = hx + 12, .y = hy + 9, .w = 36, .h = 36 }, 18, icons.hero(hk), hd_h.color, 1, ally_c);
    draft_mod.fitLabel(u, hx + 54, hy + 16, bar_w, 13, .left, white, heroName(hk));
    if (g.w.get(g.player, .health)) |php| {
        const frac = std.math.clamp(php.hp / @max(1.0, php.max), 0, 1);
        const br: Rect = .{ .x = hx + 54, .y = hy + 28, .w = bar_w, .h = 12 };
        u.rect(br, ui_mod.rgba(style.ui.slot, 0.95));
        if (frac > 0) u.rect(.{ .x = br.x + 1, .y = br.y + 1, .w = (br.w - 2) * frac, .h = br.h - 2 }, good);
        u.shadowed(br.x + br.w * 0.5, br.y + 6, 9.5, .center, white, "{d:.0}", .{@max(0, php.hp)});
    }
    u.print(u.w * 0.5 - 76, hy + 27, 22, .center, ally_c, "{d}", .{d.human_wins});

    const cx = u.w * 0.5;
    const mode_short = if (d.mode == .fair_lv6) "标准 6 级" else "随机遭遇";
    u.print(cx, hy + 13, 11, .center, white, "第 {d} 局 · {s}", .{ d.round, mode_short });
    if (d.waiting_weights) {
        u.label(cx, hy + 29, 11, .center, honey, "下载模型中");
    } else if (d.countdown > 0) {
        u.label(cx, hy + 29, 11, .center, acc, "准备中");
    } else if (d.round_time < g.arena_delay) {
        u.print(cx, hy + 29, 11, .center, honey, "缩圈 {d:.1}s", .{@max(0, g.arena_delay - d.round_time)});
    } else {
        const rm = g.arena_radius / map.unit_per_m;
        u.print(cx, hy + 29, 11, .center, if (rm <= 4.0) bad else honey, "安全区 {d:.1}m", .{rm});
    }
    if (d.backend == .local) {
        const ver: u32 = if (snap) |sn| sn.active_version else if (d.loaded) |l| l.policy.header.version else 0;
        if (ver > 0) {
            u.print(cx, hy + 44, 9.5, .center, dim, "v{d} · {s}", .{ ver, if (d.greedy) "稳定" else "随机" });
        } else {
            u.label(cx, hy + 44, 9.5, .center, dim, "本地模型");
        }
    } else {
        const ms = (d.frameskip * 1000 + 15) / 30;
        if (d.connected) {
            u.print(cx, hy + 44, 9.5, .center, dim, "TCP · {d}ms", .{ms});
        } else {
            u.label(cx, hy + 44, 9.5, .center, bad, "TCP 未连接");
        }
    }

    u.print(cx + 76, hy + 27, 22, .center, enemy_c, "{d}", .{d.ai_wins});
    u.icon(.{ .x = hx + hw - 48, .y = hy + 9, .w = 36, .h = 36 }, 18, icons.hero(ak), hd_a.color, 1, enemy_c);
    draft_mod.fitLabel(u, hx + hw - 54, hy + 16, bar_w, 13, .right, white, heroName(ak));
    if (g.w.get(d.agent.e, .health)) |ahp| {
        const frac = std.math.clamp(ahp.hp / @max(1.0, ahp.max), 0, 1);
        const br: Rect = .{ .x = hx + hw - 54 - bar_w, .y = hy + 28, .w = bar_w, .h = 12 };
        u.rect(br, ui_mod.rgba(style.ui.slot, 0.95));
        if (frac > 0) u.rect(.{ .x = br.x + 1 + (br.w - 2) * (1.0 - frac), .y = br.y + 1, .w = (br.w - 2) * frac, .h = br.h - 2 }, bad);
        u.shadowed(br.x + br.w * 0.5, br.y + 6, 9.5, .center, white, "{d:.0}", .{@max(0, ahp.hp)});
    }
}

fn drawCountdownBanner(d: *Duel, u: *ui_mod.Ui, white: ui_mod.Color, dim: ui_mod.Color, acc: ui_mod.Color, acc_hi: ui_mod.Color) void {
    const bw: f32 = 360;
    const bh: f32 = 74;
    const br: Rect = .{ .x = u.w * 0.5 - bw * 0.5, .y = 74 + u.safe_top, .w = bw, .h = bh };
    u.slateBar(br, 8, ui_mod.rgba(style.ui.obs_bg, 0.94), acc, 0, 0.15);
    u.print(br.x + 18, br.y + 21, 14, .left, white, "第 {d} 局 · 准备", .{d.round});
    u.print(br.x + bw - 18, br.y + 21, 22, .right, acc_hi, "{d:.0}", .{@ceil(d.countdown)});
    u.bar(.{ .x = br.x + 18, .y = br.y + 38, .w = bw - 36, .h = 8 }, std.math.clamp(d.countdown / 1.4, 0, 1), acc);
    const hint = if (is_ios) "点击跳过" else "按 Space 或点击跳过";
    u.label(br.x + bw * 0.5, br.y + 59, 11, .center, if (u.hover(br)) acc_hi else dim, hint);
    if (u.button(br)) {
        d.countdown = 0;
        d.go_flash = 0.7;
    }
}

fn drawWaitingCard(a: *App, u: *ui_mod.Ui, snap: ?weights_mod.Snapshot, white: ui_mod.Color, dim: ui_mod.Color, acc: ui_mod.Color, acc_hi: ui_mod.Color, rim: ui_mod.Color, bad: ui_mod.Color) ?PanelAction {
    const r: Rect = .{ .x = u.w * 0.5 - 210, .y = u.h * 0.5 - 88, .w = 420, .h = 176 };
    u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui_mod.rgba(style.ink, 0.5));
    u.captured = true;
    u.slateBar(r, 8, ui_mod.rgba(style.ui.obs_bg, 0.96), acc, 0, 0.1);
    u.label(r.x + 210, r.y + 28, 17, .center, white, "下载 AI 模型");
    if (snap) |sn| {
        if (sn.state == .downloading) {
            const total = @max(@as(u64, 1), sn.total);
            const frac = @as(f32, @floatFromInt(@min(total, sn.done))) / @as(f32, @floatFromInt(total));
            u.bar(.{ .x = r.x + 30, .y = r.y + 62, .w = 360, .h = 12 }, frac, acc);
            u.print(r.x + 210, r.y + 92, 13, .center, acc_hi, "{d:.1} / {d:.1} MB", .{ @as(f32, @floatFromInt(sn.done)) / 1e6, @as(f32, @floatFromInt(total)) / 1e6 });
        } else {
            const msg = switch (sn.state) {
                .checking => "检查更新中...",
                .offline => "当前离线，无法下载模型",
                .incompatible => "模型版本不兼容",
                .failed => "下载失败，请重试",
                else => "加载模型中...",
            };
            u.label(r.x + 210, r.y + 72, 13, .center, if (sn.state == .checking) dim else bad, msg);
        }
    }
    const retry_r: Rect = .{ .x = r.x + 36, .y = r.y + 118, .w = 160, .h = 36 };
    const home_r: Rect = .{ .x = r.x + 224, .y = r.y + 118, .w = 160, .h = 36 };
    u.slate(retry_r, 5, ui_mod.rgba(style.ui.obs_hi, 0.92), acc, if (u.hover(retry_r)) 0.85 else 0.05);
    u.label(retry_r.x + 80, retry_r.y + 18, 13, .center, acc_hi, "重试");
    if (u.button(retry_r)) if (a.ai_weights) |w| w.recheck();
    u.slate(home_r, 5, ui_mod.rgba(style.ui.obs_hi, 0.92), rim, if (u.hover(home_r)) 0.85 else 0.0);
    u.label(home_r.x + 80, home_r.y + 18, 13, .center, white, "返回");
    if (u.button(home_r)) return .to_home;
    return null;
}

const ModalAct = enum { none, rematch, drawer, setup, home };

fn drawResultModal(
    d: *Duel,
    u: *ui_mod.Ui,
    snap: ?weights_mod.Snapshot,
    white: ui_mod.Color,
    dim: ui_mod.Color,
    acc: ui_mod.Color,
    rim: ui_mod.Color,
    ally_c: ui_mod.Color,
    enemy_c: ui_mod.Color,
    good: ui_mod.Color,
    bad: ui_mod.Color,
    honey: ui_mod.Color,
) ModalAct {
    u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui_mod.rgba(style.ink, 0.54));
    u.captured = true;
    const mw: f32 = 500;
    const mh: f32 = 366;
    const mr: Rect = .{ .x = u.w * 0.5 - mw * 0.5, .y = u.h * 0.5 - mh * 0.5, .w = mw, .h = mh };
    const edge_c = if (d.human_won_last) good else bad;
    u.slateBar(mr, 10, ui_mod.rgba(style.ui.obs_bg, 0.96), edge_c, 0, 0.12);

    const cx = u.w * 0.5;
    u.label(cx, mr.y + 34, 28, .center, edge_c, if (d.human_won_last) "胜利" else "失败");
    u.print(cx, mr.y + 62, 12, .center, dim, "第 {d} 局 · {d:.1}s · {s}", .{ d.round, d.round_time, if (d.mode == .fair_lv6) "标准 6 级" else "随机遭遇" });
    u.hairline(.{ .x = mr.x + 28, .y = mr.y + 78, .w = mw - 56, .h = 1 }, rim);

    const hk = cross9_heroes[d.human_idx];
    const ak = cross9_heroes[d.ai_idx];
    const hd_h = game.data.hero(hk);
    const hd_a = game.data.hero(ak);
    u.icon(.{ .x = mr.x + 36, .y = mr.y + 92, .w = 48, .h = 48 }, 24, icons.hero(hk), hd_h.color, 1, ally_c);
    u.label(mr.x + 94, mr.y + 108, 15, .left, white, hd_h.name);
    u.label(mr.x + 94, mr.y + 128, 11, .left, ally_c, "我方");

    u.print(cx, mr.y + 108, 26, .center, white, "{d}  :  {d}", .{ d.human_wins, d.ai_wins });
    if (d.history_n > 0) {
        const dot_w: f32 = 10;
        const dgap: f32 = 5;
        const tot_w = @as(f32, @floatFromInt(d.history_n)) * dot_w + @as(f32, @floatFromInt(d.history_n - 1)) * dgap;
        var dx = cx - tot_w * 0.5;
        for (0..d.history_n) |hi| {
            u.round(.{ .x = dx, .y = mr.y + 130, .w = dot_w, .h = 6 }, 3, if (d.history[hi]) good else bad, @splat(0), 0);
            dx += dot_w + dgap;
        }
    }

    u.icon(.{ .x = mr.x + mw - 84, .y = mr.y + 92, .w = 48, .h = 48 }, 24, icons.hero(ak), hd_a.color, 1, enemy_c);
    u.label(mr.x + mw - 94, mr.y + 108, 15, .right, white, hd_a.name);
    u.label(mr.x + mw - 94, mr.y + 128, 11, .right, enemy_c, "AI");

    const box_r: Rect = .{ .x = mr.x + 28, .y = mr.y + 154, .w = mw - 56, .h = 74 };
    u.slate(box_r, 6, ui_mod.rgba(style.ui.slot, 0.88), rim, 0.04);
    u.print(box_r.x + 14, box_r.y + 20, 12, .left, ally_c, "我方伤害 {d:.0}", .{d.human_dmg});
    u.print(cx, box_r.y + 20, 11, .center, dim, "胜方余血 {d:.0}%", .{d.winner_hp_pct});
    u.print(box_r.x + box_r.w - 14, box_r.y + 20, 12, .right, enemy_c, "AI 伤害 {d:.0}", .{d.ai_dmg});

    const tot_dmg = @max(@as(f32, 1.0), d.human_dmg + d.ai_dmg);
    const ratio = if (d.human_dmg + d.ai_dmg < 1.0) 0.5 else std.math.clamp(d.human_dmg / tot_dmg, 0.05, 0.95);
    const bar_r: Rect = .{ .x = box_r.x + 14, .y = box_r.y + 40, .w = box_r.w - 28, .h = 12 };
    u.rect(bar_r, enemy_c);
    u.rect(.{ .x = bar_r.x, .y = bar_r.y, .w = bar_r.w * ratio, .h = bar_r.h }, ally_c);
    u.rect(.{ .x = bar_r.x + bar_r.w * ratio - 1, .y = bar_r.y - 2, .w = 2, .h = bar_r.h + 4 }, white);

    if (snap) |sn| {
        if (sn.state == .ready_hot) {
            u.print(cx, mr.y + 252, 12, .center, honey, "新版模型 v{d} 已就绪，再来一局即可生效", .{sn.latest_version});
        } else if (sn.state == .downloading) {
            u.label(cx, mr.y + 252, 12, .center, acc, "后台正在下载新版模型");
        } else if (sn.has_policy) {
            u.print(cx, mr.y + 252, 11.5, .center, dim, "模型 v{d} · 出招：{s}", .{ sn.active_version, if (d.greedy) "稳定" else "随机" });
        }
    }

    const by = mr.y + 286;
    const go_r: Rect = .{ .x = mr.x + 28, .y = by, .w = 180, .h = 44 };
    if (u.cta(go_r, 8, if (is_ios) "再来一局" else "再来一局 Space", true)) return .rematch;

    const sec = [_]struct { act: ModalAct, txt: []const u8 }{
        .{ .act = .drawer, .txt = "换阵容" },
        .{ .act = .setup, .txt = "选人界面" },
        .{ .act = .home, .txt = "返回首页" },
    };
    const sw: f32 = 82;
    for (sec, 0..) |item, i| {
        const sr: Rect = .{ .x = go_r.x + go_r.w + 10 + @as(f32, @floatFromInt(i)) * (sw + 8), .y = by + 3, .w = sw, .h = 38 };
        u.slate(sr, 5, ui_mod.rgba(style.ui.obs_hi, 0.92), rim, if (u.hover(sr)) 0.85 else 0.0);
        u.label(sr.x + sw * 0.5, sr.y + 19, 12, .center, white, item.txt);
        if (u.button(sr)) return item.act;
    }
    return .none;
}

fn drawSwapDrawer(
    d: *Duel,
    a: *App,
    u: *ui_mod.Ui,
    snap: ?weights_mod.Snapshot,
    white: ui_mod.Color,
    dim: ui_mod.Color,
    acc: ui_mod.Color,
    acc_hi: ui_mod.Color,
    rim: ui_mod.Color,
    ally_c: ui_mod.Color,
    enemy_c: ui_mod.Color,
    good: ui_mod.Color,
) void {
    u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui_mod.rgba(style.ink, 0.56));
    u.captured = true;
    const dw: f32 = 600;
    const dh: f32 = 434;
    const dr: Rect = .{ .x = u.w * 0.5 - dw * 0.5, .y = u.h * 0.5 - dh * 0.5, .w = dw, .h = dh };
    u.slateBar(dr, 10, ui_mod.rgba(style.ui.obs_bg, 0.96), acc, 0, 0.08);
    u.label(dr.x + 22, dr.y + 26, 17, .left, acc_hi, "切换阵容");
    const close_r: Rect = .{ .x = dr.x + dw - 40, .y = dr.y + 12, .w = 28, .h = 28 };
    u.slate(close_r, 4, ui_mod.rgba(style.ui.obs_hi, 0.9), rim, if (u.hover(close_r)) 0.85 else 0.0);
    u.label(close_r.x + 14, close_r.y + 14, 15, .center, white, "×");
    if (u.button(close_r)) {
        d.drawer_open = false;
        return;
    }
    u.hairline(.{ .x = dr.x + 18, .y = dr.y + 46, .w = dw - 36, .h = 1 }, rim);

    const col_w: f32 = 270;
    for ([_]struct { is_h: bool, x: f32 }{
        .{ .is_h = true, .x = dr.x + 20 },
        .{ .is_h = false, .x = dr.x + dw - 20 - col_w },
    }) |col| {
        const cur = if (col.is_h) d.drawer_h else d.drawer_a;
        const team_c = if (col.is_h) ally_c else enemy_c;
        u.label(col.x, dr.y + 64, 13, .left, team_c, if (col.is_h) "我方英雄" else "AI 英雄");
        u.label(col.x + col_w, dr.y + 64, 13, .right, white, heroName(cross9_heroes[cur]));
        const cell_w: f32 = 86;
        const cell_h: f32 = 58;
        const gap: f32 = 6;
        for (cross9_heroes, 0..) |hk, i| {
            const cx_i: f32 = @floatFromInt(i % 3);
            const cy_i: f32 = @floatFromInt(i / 3);
            const cr: Rect = .{ .x = col.x + cx_i * (cell_w + gap), .y = dr.y + 78 + cy_i * (cell_h + gap), .w = cell_w, .h = cell_h };
            const sel = cur == i;
            const hov = u.hover(cr);
            const hd = game.data.hero(hk);
            u.slate(cr, 5, ui_mod.rgba(if (sel or hov) style.ui.obs_hi else style.ui.slot, 0.9), if (sel) acc else rim, if (sel) 1.0 else if (hov) 0.7 else 0.0);
            u.icon(.{ .x = cr.x + (cell_w - 28) * 0.5, .y = cr.y + 6, .w = 28, .h = 28 }, 14, icons.hero(hk), hd.color, 1, if (sel) acc else ui_mod.rgba(hd.color, 0.6));
            draft_mod.fitLabel(u, cr.x + cell_w * 0.5, cr.y + 44, cell_w - 6, 11, .center, if (sel or hov) white else dim, hd.name);
            if (u.button(cr)) {
                if (col.is_h) {
                    if (i == d.drawer_a) d.drawer_a = d.drawer_h;
                    d.drawer_h = i;
                } else {
                    if (i == d.drawer_h) d.drawer_h = d.drawer_a;
                    d.drawer_a = i;
                }
            }
        }
    }

    const opt_y = dr.y + 278;
    const mode_r: Rect = .{ .x = dr.x + 20, .y = opt_y, .w = 180, .h = 36 };
    const st_r: Rect = .{ .x = dr.x + 210, .y = opt_y, .w = 140, .h = 36 };
    const upd_r: Rect = .{ .x = dr.x + 360, .y = opt_y, .w = 220, .h = 36 };
    u.slateBar(mode_r, 5, ui_mod.rgba(style.ui.obs_hi, 0.9), acc, 1, if (u.hover(mode_r)) 0.8 else 0.05);
    u.label(mode_r.x + 12, mode_r.y + 18, 12, .left, white, if (d.drawer_mode == .fair_lv6) "模式：标准 6 级" else "模式：随机遭遇");
    if (u.button(mode_r)) d.drawer_mode = if (d.drawer_mode == .fair_lv6) .uni_rand else .fair_lv6;

    u.slateBar(st_r, 5, ui_mod.rgba(style.ui.obs_hi, 0.9), acc, 1, if (u.hover(st_r)) 0.8 else 0.05);
    u.label(st_r.x + 12, st_r.y + 18, 12, .left, white, if (d.drawer_greedy) "出招：稳定" else "出招：随机");
    if (u.button(st_r)) d.drawer_greedy = !d.drawer_greedy;

    if (a.ai_weights) |w| {
        const busy = if (snap) |sn| sn.state == .checking or sn.state == .downloading else false;
        u.slate(upd_r, 5, ui_mod.rgba(style.ui.slot, 0.92), if (busy) rim else acc, if (!busy and u.hover(upd_r)) 0.85 else 0.05);
        if (snap) |sn| {
            var vbuf: [32]u8 = undefined;
            const label = if (sn.state == .downloading)
                "下载中..."
            else if (sn.state == .checking)
                "检查更新中..."
            else if (sn.state == .ready_hot)
                (std.fmt.bufPrint(&vbuf, "新版 v{d} · 立即应用", .{sn.latest_version}) catch "新版已就绪")
            else if (sn.has_policy)
                (std.fmt.bufPrint(&vbuf, "v{d} · 检查更新", .{sn.active_version}) catch "检查更新")
            else
                "检查更新";
            u.label(upd_r.x + upd_r.w * 0.5, upd_r.y + 18, 11.5, .center, if (sn.state == .ready_hot) good else acc_hi, label);
        }
        if (!busy and u.button(upd_r)) {
            if (snap != null and snap.?.state == .ready_hot) {
                d.human_idx = d.drawer_h;
                d.ai_idx = d.drawer_a;
                d.mode = d.drawer_mode;
                d.greedy = d.drawer_greedy;
                resetRound(a, d) catch {};
                return;
            }
            w.recheck();
        }
    } else {
        u.slate(upd_r, 5, ui_mod.rgba(style.ui.slot, 0.7), rim, 0);
        u.label(upd_r.x + upd_r.w * 0.5, upd_r.y + 18, 11.5, .center, dim, "TCP 连接模式");
    }

    const bot_y = dr.y + 372;
    const cancel_r: Rect = .{ .x = dr.x + 20, .y = bot_y, .w = 136, .h = 40 };
    u.slate(cancel_r, 6, ui_mod.rgba(style.ui.obs_hi, 0.9), rim, if (u.hover(cancel_r)) 0.85 else 0.0);
    u.label(cancel_r.x + 68, cancel_r.y + 20, 13, .center, white, "继续对局");
    if (u.button(cancel_r)) {
        d.drawer_open = false;
        return;
    }

    const apply_r: Rect = .{ .x = dr.x + dw - 240, .y = bot_y - 2, .w = 220, .h = 44 };
    if (u.cta(apply_r, 8, "应用并重开", true)) {
        d.human_idx = d.drawer_h;
        d.ai_idx = d.drawer_a;
        d.mode = d.drawer_mode;
        d.greedy = d.drawer_greedy;
        resetRound(a, d) catch {};
    }
}
