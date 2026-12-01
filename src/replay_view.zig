//! Watching a recorded match (net/replay.zig): a background scan replays the whole tape once, leaving a snapshot every
//! `every` ticks and the kills and fallen buildings for the timeline, so a drag lands anywhere within a frame or two.
//! Playback re-runs the simulation from the tape; orders from the screen are sealed off (`Game.sealed`).
const std = @import("std");
const game = @import("sim/game.zig");
const replay = @import("net/replay.zig");
const state_hash = @import("sim/hash.zig");
const ui_mod = @import("ui.zig");
const style = @import("style.zig");
const view_state = @import("view_state.zig");
const Game = game.Game;
const Ui = ui_mod.Ui;
const Rect = ui_mod.Rect;

/// Ticks between snapshots: a jump re-simulates at most this many (15 s, about 15 ms).
pub const every: u32 = 450;
pub const speeds = [_]f32{ 0.25, 0.5, 1, 2, 4, 8, 16 };
/// Most ticks one frame may run; beyond it playback slows rather than stalls the screen.
const frame_budget = 160;
const max_marks = 4096;

pub const Mark = struct {
    tick: u32,
    /// Team that lost the unit.
    team: u8,
    building: bool,
};

const gpa = std.heap.smp_allocator;

pub const Viewer = struct {
    tape: replay.Tape,
    /// File name without folders, for the panel.
    name: []u8,
    cur: replay.Cursor = .{},
    speed: usize = 2,
    paused: bool = false,
    /// Simulated seconds owed to the next tick.
    acc: f32 = 0,
    /// Seat whose hero the camera and HUD follow.
    follow: u8 = 0,
    dragging: bool = false,
    /// Set by the panel when time jumped, so the caller can drop effects that belong to the old moment.
    jumped: bool = false,

    // Written by the scan thread, published through the atomics.
    snaps: [][]u8,
    ready: std.atomic.Value(u32) = .init(0),
    marks: [max_marks]Mark = undefined,
    mark_n: std.atomic.Value(u32) = .init(0),
    scanned: std.atomic.Value(u32) = .init(0),
    /// First checkpoint whose digest differs (the tape was made by another build), or maxInt.
    diverged: std.atomic.Value(u32) = .init(std.math.maxInt(u32)),
    stop: std.atomic.Value(bool) = .init(false),
    thread: ?std.Thread = null,

    /// Takes the recording's bytes (may free them after). `g` must be a fresh game made by `options`.
    pub fn open(bytes: []const u8, path: []const u8) !*Viewer {
        var tape = try replay.Tape.parse(gpa, bytes);
        errdefer tape.deinit(gpa);
        const v = try gpa.create(Viewer);
        errdefer gpa.destroy(v);
        const n = tape.end / every + 1;
        const snaps = try gpa.alloc([]u8, n);
        @memset(snaps, &.{});
        const base = std.fs.path.basename(path);
        v.* = .{ .tape = tape, .name = try gpa.dupe(u8, base), .snaps = snaps };
        v.follow = for (0..2 * game.team_size) |k| {
            if (tape.header.roster[k / game.team_size][k % game.team_size].control == .human) break @intCast(k);
        } else 0;
        v.thread = try std.Thread.spawn(.{}, scan, .{v});
        return v;
    }

    pub fn options(v: *const Viewer) game.Options {
        return .{ .seed = v.tape.header.seed, .roster = v.tape.header.roster, .lanes = v.tape.header.lanes, .side = v.follow / game.team_size };
    }

    pub fn close(v: *Viewer) void {
        v.stop.store(true, .release);
        if (v.thread) |t| t.join();
        for (v.snaps) |s| gpa.free(s);
        gpa.free(v.snaps);
        gpa.free(v.name);
        v.tape.deinit(gpa);
        gpa.destroy(v);
    }

    /// Replays the tape once on its own game, leaving snapshots and timeline marks behind.
    fn scan(v: *Viewer) void {
        const g = v.tape.create(gpa) catch return;
        defer g.destroy();
        var c: replay.Cursor = .{};
        var check: usize = 0;
        var buf: std.ArrayList(u8) = .empty;
        defer buf.deinit(gpa);
        while (!v.stop.load(.acquire)) {
            if (c.tick % every == 0) {
                buf.clearRetainingCapacity();
                g.save(gpa, &buf) catch return;
                v.snaps[c.tick / every] = gpa.dupe(u8, buf.items) catch return;
                v.ready.store(c.tick / every + 1, .release);
            }
            if (c.tick >= v.tape.end) break;
            c.step(&v.tape, g);
            for (g.events.items) |ev| switch (ev) {
                .kill => |k| {
                    const building = switch (k.victim_kind) {
                        .tower, .barracks, .core => true,
                        .hero => false,
                        else => continue,
                    };
                    const n = v.mark_n.load(.monotonic);
                    if (n < max_marks) {
                        v.marks[n] = .{ .tick = c.tick, .team = k.team, .building = building };
                        v.mark_n.store(n + 1, .release);
                    }
                },
                else => {},
            };
            g.events.clearRetainingCapacity();
            while (check < v.tape.checks.len and v.tape.checks[check].tick <= c.tick) : (check += 1) {
                const ch = v.tape.checks[check];
                if (ch.tick == c.tick and ch.hash != state_hash.of(g) and v.diverged.load(.monotonic) == std.math.maxInt(u32)) v.diverged.store(c.tick, .release);
            }
            v.scanned.store(c.tick, .release);
        }
    }

    pub fn done(v: *const Viewer) bool {
        return v.scanned.load(.acquire) >= v.tape.end;
    }

    /// Latest tick a jump can reach without re-simulating from far away.
    fn reach(v: *const Viewer) u32 {
        if (v.done()) return v.tape.end;
        const r = v.ready.load(.acquire);
        return @max(v.cur.tick, if (r == 0) 0 else (r - 1) * every);
    }

    /// Runs the ticks `dt` of real time owes at the current speed; returns the simulated seconds left over.
    pub fn advance(v: *Viewer, g: *Game, dt: f32) f32 {
        v.point(g);
        if (v.paused or v.dragging) {
            v.acc = 0;
            return 0;
        }
        v.acc += dt * speeds[v.speed];
        var n: u32 = 0;
        while (v.acc >= game.dt and v.cur.tick < v.tape.end) : (n += 1) {
            if (n == frame_budget) {
                v.acc = 0;
                break;
            }
            v.cur.step(&v.tape, g);
            v.acc -= game.dt;
        }
        if (v.cur.tick >= v.tape.end) {
            v.paused = true;
            v.acc = 0;
        }
        return v.acc;
    }

    /// The camera and HUD look through the followed hero.
    pub fn point(v: *const Viewer, g: *Game) void {
        g.player = g.seatHero(v.follow);
    }

    /// Puts `g` at `tick` (clamped to what the scan has reached): from the nearest snapshot behind it, or from where it
    /// stands when that is closer.
    pub fn seek(v: *Viewer, g: *Game, tick_in: u32) void {
        const tick = @min(tick_in, v.reach());
        if (tick == v.cur.tick) return;
        const ready = v.ready.load(.acquire);
        if (ready == 0) return;
        const k = @min(tick / every, ready - 1);
        const base = k * every;
        if (!(v.cur.tick <= tick and v.cur.tick >= base)) {
            g.load(v.snaps[k]);
            v.cur.jump(&v.tape, base);
        }
        while (v.cur.tick < tick) {
            v.cur.step(&v.tape, g);
            g.events.clearRetainingCapacity();
        }
        v.acc = 0;
        v.jumped = true;
        v.point(g);
    }

    pub fn nudge(v: *Viewer, g: *Game, seconds: f32) void {
        const d: i64 = @intFromFloat(seconds / game.dt);
        v.seek(g, @intCast(std.math.clamp(@as(i64, v.cur.tick) + d, 0, v.tape.end)));
    }

    pub fn toggle(v: *Viewer, g: *Game) void {
        if (v.paused and v.cur.tick >= v.tape.end) v.seek(g, 0);
        v.paused = !v.paused;
    }

    pub fn faster(v: *Viewer, up: bool) void {
        if (up and v.speed + 1 < speeds.len) v.speed += 1;
        if (!up and v.speed > 0) v.speed -= 1;
    }

    // ------------------------------------------------------------------ panel

    const white = ui_mod.rgba(style.ui.text, 1);
    const dim = ui_mod.rgba(style.ui.dim, 1);
    const leaf = ui_mod.rgba(style.ui.sprout, 1);
    const bad = ui_mod.rgba(style.ui.bad, 1);

    pub const panel_w: f32 = 620;
    pub const panel_h: f32 = 84;

    /// Under the top bar; once the match is over, above the button that leaves, clear of the result.
    pub fn rect(u: *const Ui, over: bool) Rect {
        const y = if (over) u.h - 68 - u.safe_bottom - panel_h else 52 + u.safe_top;
        return .{ .x = u.w / 2 - panel_w / 2, .y = y, .w = panel_w, .h = panel_h };
    }

    /// The transport bar: play, speed, followed hero, and the timeline to drag. `down`: left button held.
    pub fn panel(v: *Viewer, u: *Ui, g: *Game, down: bool, reveal: *bool) void {
        const r = rect(u, g.winner != null);
        u.panel(r);
        const x0 = r.x + 16;
        const row = r.y + 22;
        if (button(u, .{ .x = x0, .y = row - 13, .w = 60, .h = 26 }, if (v.paused) "播放" else "暂停", true)) v.toggle(g);
        u.print(x0 + 74, row, 15, .left, white, "{f} / {f}", .{ clock(v.cur.tick), clock(v.tape.end) });

        // Speed: one cut per setting, the live one lit.
        var sx = r.x + 236;
        for (speeds, 0..) |s, i| {
            var buf: [8]u8 = undefined;
            const t = if (s < 1) (std.fmt.bufPrint(&buf, "{d}", .{s}) catch "") else (std.fmt.bufPrint(&buf, "{d}×", .{s}) catch "");
            const w: f32 = if (s < 1) 36 else 30;
            const b: Rect = .{ .x = sx, .y = row - 11, .w = w, .h = 22 };
            if (i == v.speed) u.round(b, 3, ui_mod.rgba(style.ui.moss, 0.9), ui_mod.rgba(style.ui.moss_hi, 1), 1) else if (u.hover(b)) u.slab(b, 1);
            u.label(b.x + w / 2, row, 12, .center, if (i == v.speed) white else dim, t);
            if (u.button(b)) v.speed = i;
            sx += w + 2;
        }
        const vb: Rect = .{ .x = r.x + r.w - 16 - 104, .y = row - 13, .w = 104, .h = 26 };
        if (button(u, vb, if (reveal.*) "全图视野  V" else "一方视野  V", true)) reveal.* = !reveal.*;

        // Timeline: scanned stretch, played stretch, kills above, buildings taller, the head.
        const track: Rect = .{ .x = x0, .y = r.y + 56, .w = r.w - 32, .h = 8 };
        const end: f32 = @floatFromInt(@max(v.tape.end, 1));
        const fx = struct {
            fn at(t: Rect, tick: u32, e: f32) f32 {
                return t.x + t.w * @as(f32, @floatFromInt(tick)) / e;
            }
        }.at;
        u.slot(track);
        const sc = v.scanned.load(.acquire);
        u.rect(.{ .x = track.x + 1, .y = track.y + 1, .w = fx(track, sc, end) - track.x - 1, .h = track.h - 2 }, ui_mod.rgba(style.ui.moss, 0.55));
        const head = fx(track, v.cur.tick, end);
        u.rect(.{ .x = track.x + 1, .y = track.y + 1, .w = @max(0, head - track.x - 1), .h = track.h - 2 }, ui_mod.rgba(style.ui.moss_hi, 1));
        const n = v.mark_n.load(.acquire);
        for (v.marks[0..n]) |m| {
            const mx = fx(track, m.tick, end);
            const col = ui_mod.rgba(view_state.color(m.team ^ 1), 0.95); // the team that scored
            if (m.building) {
                u.rect(.{ .x = mx - 1.5, .y = track.y - 13, .w = 3, .h = 11 }, col);
            } else u.rect(.{ .x = mx - 1, .y = track.y - 7, .w = 2, .h = 5 }, col);
        }
        const dv = v.diverged.load(.acquire);
        if (dv != std.math.maxInt(u32)) {
            u.rect(.{ .x = fx(track, dv, end) - 1, .y = track.y - 4, .w = 2, .h = track.h + 8 }, bad);
            u.label(r.x + r.w / 2, r.y - 10, 12, .center, bad, "这份回放来自别的版本，红线之后与原局不同");
        }
        u.round(.{ .x = head - 5, .y = track.y - 5, .w = 10, .h = track.h + 10 }, 3, white, ui_mod.rgba(style.ui.bark, 1), 1.5);

        const grab: Rect = .{ .x = track.x - 6, .y = track.y - 16, .w = track.w + 12, .h = track.h + 26 };
        if (u.hover(grab)) {
            u.captured = true;
            const t = tickAt(track, u.mx, v.tape.end);
            u.print(u.mx, track.y - 24, 12, .center, dim, "{f}", .{clock(t)});
            if (u.clicked) v.dragging = true;
        }
        if (v.dragging) {
            if (!down) v.dragging = false else v.seek(g, tickAt(track, u.mx, v.tape.end));
            u.captured = true;
        }
        const hero = g.w.get(g.player, .hero).?;
        const ctl = v.tape.header.roster[v.follow / game.team_size][v.follow % game.team_size].control;
        u.print(r.x + r.w / 2, r.y + r.h - 9, 11, .center, dim, "{s} · 跟随{s}{s}（{s}方 {d} 号）  数字键换人  ← → 十秒  ↑ ↓ 变速  空格暂停", .{
            v.name,                        game.data.hero(hero.kind).name,
            if (ctl == .human) "·智能体" else "",
            if (v.follow < game.team_size) "蓝" else "红",
            v.follow % game.team_size + 1,
        });
    }

    fn tickAt(track: Rect, mx: f32, end: u32) u32 {
        const k = std.math.clamp((mx - track.x) / track.w, 0, 1);
        return @intFromFloat(k * @as(f32, @floatFromInt(end)));
    }

    fn button(u: *Ui, r: Rect, label: []const u8, enabled: bool) bool {
        u.slab(r, if (u.hover(r)) 1 else 0);
        u.label(r.x + r.w / 2, r.y + r.h / 2, 13, .center, if (enabled) leaf else dim, label);
        return enabled and u.button(r);
    }
};

const Clock = struct {
    s: u32,
    pub fn format(c: Clock, w: *std.Io.Writer) std.Io.Writer.Error!void {
        try w.print("{d:0>2}:{d:0>2}", .{ c.s / 60, c.s % 60 });
    }
};
fn clock(tick: u32) Clock {
    return .{ .s = @intFromFloat(@as(f32, @floatFromInt(tick)) * game.dt) };
}

/// Replay files under `replays/` and `python/runs/*/replays/`, newest first.
pub const Found = struct {
    path: []u8,
    mtime: i96,
};

pub fn find(io: std.Io, out: *std.ArrayList(Found)) void {
    for ([_][]const u8{ "replays", "python/runs", "zig-out/replays-check" }) |root| {
        var dir = std.Io.Dir.cwd().openDir(io, root, .{ .iterate = true }) catch continue;
        defer dir.close(io);
        var walk = dir.walk(gpa) catch continue;
        defer walk.deinit();
        while (walk.next(io) catch null) |e| {
            if (e.kind != .file or !std.mem.endsWith(u8, e.basename, ".moonrep")) continue;
            const st = e.dir.statFile(io, e.basename, .{}) catch continue;
            const path = std.fs.path.join(gpa, &.{ root, e.path }) catch continue;
            out.append(gpa, .{ .path = path, .mtime = st.mtime.toNanoseconds() }) catch gpa.free(path);
        }
    }
    std.mem.sort(Found, out.items, {}, struct {
        fn newer(_: void, a: Found, b: Found) bool {
            return if (a.mtime != b.mtime) a.mtime > b.mtime else std.mem.order(u8, a.path, b.path) == .lt;
        }
    }.newer);
}

pub fn freeFound(list: *std.ArrayList(Found)) void {
    for (list.items) |f| gpa.free(f.path);
    list.deinit(gpa);
}

/// Newest replay inside a folder, or null.
pub fn newestIn(io: std.Io, dir_path: []const u8) ?[]u8 {
    var dir = std.Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true }) catch return null;
    defer dir.close(io);
    var best: ?Found = null;
    var walk = dir.walk(gpa) catch return null;
    defer walk.deinit();
    while (walk.next(io) catch null) |e| {
        if (e.kind != .file or !std.mem.endsWith(u8, e.basename, ".moonrep")) continue;
        const st = e.dir.statFile(io, e.basename, .{}) catch continue;
        const t = st.mtime.toNanoseconds();
        if (best != null and best.?.mtime >= t) continue;
        const path = std.fs.path.join(gpa, &.{ dir_path, e.path }) catch continue;
        if (best) |b| gpa.free(b.path);
        best = .{ .path = path, .mtime = t };
    }
    return if (best) |b| b.path else null;
}

pub const Pick = union(enum) { none, close, open: usize };
const shown = 12;

/// The list of replays found on disk, from the front menu.
pub fn picker(u: *Ui, list: []const Found) Pick {
    const white = ui_mod.rgba(style.ui.text, 1);
    const dim = ui_mod.rgba(style.ui.dim, 1);
    const n = @min(list.len, shown);
    const h: f32 = 112 + @as(f32, @floatFromInt(@max(n, 2))) * 34;
    const r: Rect = .{ .x = u.w / 2 - 300, .y = u.h / 2 - h / 2, .w = 600, .h = h };
    u.captured = true;
    u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui_mod.rgba(style.ink, 0.6));
    u.panel(r);
    u.label(r.x + 24, r.y + 32, 20, .left, white, "看回放");
    u.print(r.x + r.w - 24, r.y + 32, 12, .right, dim, "{d} 份，最新的在上面", .{list.len});
    var out: Pick = .none;
    if (list.len == 0) {
        u.label(r.x + 24, r.y + 76, 13, .left, dim, "没有找到回放。放进 replays/ 或 python/runs/*/replays/；");
        u.label(r.x + 24, r.y + 100, 13, .left, dim, "评测时加 --record 目录，训练结束的评测会自动录到本次 runs 目录。");
    }
    for (list[0..n], 0..) |f, i| {
        const b: Rect = .{ .x = r.x + 16, .y = r.y + 58 + @as(f32, @floatFromInt(i)) * 34, .w = r.w - 32, .h = 30 };
        if (u.hover(b)) u.slab(b, 1);
        const win = std.mem.indexOf(u8, f.path, "-win") != null;
        const loss = std.mem.indexOf(u8, f.path, "-loss") != null;
        u.label(b.x + 12, b.y + 15, 13, .left, white, f.path);
        if (win or loss) u.label(b.x + b.w - 12, b.y + 15, 13, .right, ui_mod.rgba(if (win) style.ui.good else style.ui.bad, 1), if (win) "胜" else "负");
        if (u.button(b)) out = .{ .open = i };
    }
    const close: Rect = .{ .x = r.x + r.w / 2 - 60, .y = r.y + r.h - 46, .w = 120, .h = 32 };
    u.slab(close, if (u.hover(close)) 1 else 0);
    u.label(close.x + 60, close.y + 16, 13, .center, ui_mod.rgba(style.ui.sprout, 1), "关闭  Esc");
    if (u.button(close)) out = .close;
    return out;
}
