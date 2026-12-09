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
    /// Full replay path (used to highlight the active match in the switcher list).
    path: []u8,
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
        const full_path = try gpa.dupe(u8, path);
        errdefer gpa.free(full_path);
        const base = std.fs.path.basename(path);
        v.* = .{ .tape = tape, .path = full_path, .name = try gpa.dupe(u8, base), .snaps = snaps };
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
        gpa.free(v.path);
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

    pub const panel_w: f32 = 668;
    pub const panel_h: f32 = 84;

    /// Under the top bar; once the match is over, above the button that leaves, clear of the result.
    pub fn rect(u: *const Ui, over: bool) Rect {
        const y = if (over) u.h - 68 - u.safe_bottom - panel_h else 52 + u.safe_top;
        return .{ .x = u.w / 2 - panel_w / 2, .y = y, .w = panel_w, .h = panel_h };
    }

    /// The transport bar: play, speed, followed hero, and the timeline to drag. `down`: left button held.
    pub fn panel(v: *Viewer, u: *Ui, g: *Game, down: bool, reveal: *bool, drawer_open: *bool) void {
        const r = rect(u, g.winner != null);
        u.panel(r);
        const x0 = r.x + 14;
        const row = r.y + 22;
        if (button(u, .{ .x = x0, .y = row - 13, .w = 52, .h = 26 }, if (v.paused) "播放" else "暂停", true)) v.toggle(g);
        u.print(x0 + 62, row, 15, .left, white, "{f} / {f}", .{ clock(v.cur.tick), clock(v.tape.end) });

        // Speed: one cut per setting, the live one lit.
        var sx = r.x + 190;
        for (speeds, 0..) |s, i| {
            var buf: [8]u8 = undefined;
            const t = if (s < 1) (std.fmt.bufPrint(&buf, "{d}", .{s}) catch "") else (std.fmt.bufPrint(&buf, "{d}×", .{s}) catch "");
            const w: f32 = if (s < 1) 34 else if (s >= 10) 32 else 28;
            const b: Rect = .{ .x = sx, .y = row - 11, .w = w, .h = 22 };
            if (i == v.speed) u.round(b, 3, ui_mod.rgba(style.ui.moss, 0.9), ui_mod.rgba(style.ui.moss_hi, 1), 1) else if (u.hover(b)) u.slab(b, 1);
            u.label(b.x + w / 2, row, 12, .center, if (i == v.speed) white else dim, t);
            if (u.button(b)) v.speed = i;
            sx += w + 2;
        }
        const lb: Rect = .{ .x = r.x + r.w - 14 - 82, .y = row - 13, .w = 82, .h = 26 };
        if (drawer_open.*) {
            u.round(lb, 3, ui_mod.rgba(style.ui.moss, 0.9), ui_mod.rgba(style.ui.moss_hi, 1), 1);
            u.label(lb.x + lb.w / 2, lb.y + lb.h / 2, 13, .center, white, "列表  L");
            if (u.button(lb)) drawer_open.* = false;
        } else if (button(u, lb, "列表  L", true)) drawer_open.* = true;

        const vb: Rect = .{ .x = lb.x - 8 - 98, .y = row - 13, .w = 98, .h = 26 };
        if (button(u, vb, if (reveal.*) "全图视野  V" else "一方视野  V", true)) reveal.* = !reveal.*;

        // Timeline: scanned stretch, played stretch, kills above, buildings taller, the head.
        const track: Rect = .{ .x = x0, .y = r.y + 56, .w = r.w - 28, .h = 8 };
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
        u.print(r.x + r.w / 2, r.y + r.h - 9, 11, .center, dim, "{s} · 跟随{s}{s}（{s}方 {d} 号）  L 列表  数字换人  ← → 十秒  ↑ ↓ 变速  空格暂停", .{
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

const Outcome = enum { none, win, loss, draw };

fn isSep(ch: u8) bool {
    return ch == '/' or ch == '\\';
}

fn nextSep(s: []const u8, start: usize) ?usize {
    for (s[start..], start..) |ch, i| if (isSep(ch)) return i;
    return null;
}

/// Group label for a replay path: `<run_id>` under `python/runs/` or `replays/<group>/`, else root name.
pub fn groupOf(path: []const u8) []const u8 {
    var s = path;
    if (s.len >= 2 and s[0] == '.' and isSep(s[1])) s = s[2..];
    if (s.len > 12 and std.mem.eql(u8, s[0..6], "python") and isSep(s[6]) and std.mem.eql(u8, s[7..11], "runs") and isSep(s[11])) {
        const rest = s[12..];
        return if (nextSep(rest, 0)) |sep| rest[0..sep] else rest;
    }
    if (s.len > 8 and std.mem.eql(u8, s[0..7], "replays") and isSep(s[7])) {
        const rest = s[8..];
        return if (nextSep(rest, 0)) |sep| rest[0..sep] else "replays";
    }
    if (s.len > 21 and std.mem.eql(u8, s[0..7], "zig-out") and isSep(s[7]) and std.mem.eql(u8, s[8..21], "replays-check")) {
        return "replays-check";
    }
    if (std.fs.path.dirname(s)) |d| {
        const b = std.fs.path.basename(d);
        if (b.len > 0) return b;
    }
    return "其他";
}

fn baseName(path: []const u8) []const u8 {
    const b = std.fs.path.basename(path);
    return if (std.mem.endsWith(u8, b, ".moonrep")) b[0 .. b.len - 8] else b;
}

fn outcomeOf(path: []const u8) Outcome {
    if (std.mem.indexOf(u8, path, "-win") != null or std.mem.indexOf(u8, path, "_win_") != null or std.mem.indexOf(u8, path, "_win.") != null) return .win;
    if (std.mem.indexOf(u8, path, "-loss") != null or std.mem.indexOf(u8, path, "_loss_") != null or std.mem.indexOf(u8, path, "_loss.") != null) return .loss;
    if (std.mem.indexOf(u8, path, "-draw") != null or std.mem.indexOf(u8, path, "_draw_") != null or std.mem.indexOf(u8, path, "_draw.") != null) return .draw;
    return .none;
}

fn clipLabel(u: *Ui, x: f32, y: f32, size: f32, max_w: f32, col: ui_mod.Color, str: []const u8) void {
    if (max_w <= 8 or u.textWidth(size, str) <= max_w) {
        u.label(x, y, size, .left, col, str);
        return;
    }
    var buf: [256]u8 = undefined;
    var best_end: usize = 0;
    var pos: usize = 0;
    var it = (std.unicode.Utf8View.init(str) catch {
        u.label(x, y, size, .left, col, str);
        return;
    }).iterator();
    while (it.nextCodepointSlice()) |cp| {
        const next = pos + cp.len;
        if (next + 3 > buf.len) break;
        @memcpy(buf[0..next], str[0..next]);
        @memcpy(buf[next .. next + 3], "…");
        if (u.textWidth(size, buf[0 .. next + 3]) > max_w) break;
        best_end = next;
        pos = next;
    }
    @memcpy(buf[0..best_end], str[0..best_end]);
    @memcpy(buf[best_end .. best_end + 3], "…");
    u.label(x, y, size, .left, col, buf[0 .. best_end + 3]);
}

pub const Group = struct {
    name: []const u8,
    start: usize,
    len: usize,
    newest: i96,
};

pub const BrowserAction = union(enum) {
    none,
    close,
    refresh,
    prev,
    next,
    open: []const u8,
};

/// Grouped replay catalog driving both the front-menu modal (`R`) and the in-replay switcher drawer (`L`).
pub const Browser = struct {
    items: std.ArrayList(Found) = .empty,
    groups: std.ArrayList(Group) = .empty,
    modal_open: bool = false,
    drawer_open: bool = true,
    loaded: bool = false,
    selected_group: usize = 0,
    group_scroll: usize = 0,
    item_scroll: usize = 0,
    scroll_acc: f32 = 0,

    pub fn deinit(b: *Browser) void {
        freeFound(&b.items);
        b.groups.deinit(gpa);
        b.* = .{};
    }

    pub fn refresh(b: *Browser, io: std.Io, active_path: ?[]const u8) void {
        var prev_buf: [128]u8 = undefined;
        var prev_name: []const u8 = "";
        if (b.selected_group < b.groups.items.len) {
            const src = b.groups.items[b.selected_group].name;
            const n = @min(src.len, prev_buf.len);
            @memcpy(prev_buf[0..n], src[0..n]);
            prev_name = prev_buf[0..n];
        }

        for (b.items.items) |f| gpa.free(f.path);
        b.items.clearRetainingCapacity();
        b.groups.clearRetainingCapacity();

        find(io, &b.items);
        b.loaded = true;
        if (b.items.items.len == 0) {
            b.selected_group = 0;
            b.group_scroll = 0;
            b.item_scroll = 0;
            return;
        }

        for (b.items.items) |f| {
            const gname = groupOf(f.path);
            for (b.groups.items) |*g| {
                if (std.mem.eql(u8, g.name, gname)) {
                    g.len += 1;
                    g.newest = @max(g.newest, f.mtime);
                    break;
                }
            } else {
                b.groups.append(gpa, .{ .name = gname, .start = 0, .len = 1, .newest = f.mtime }) catch {};
            }
        }
        std.mem.sort(Group, b.groups.items, {}, struct {
            fn newer(_: void, a: Group, c: Group) bool {
                return if (a.newest != c.newest) a.newest > c.newest else std.mem.order(u8, a.name, c.name) == .gt;
            }
        }.newer);

        var off: usize = 0;
        for (b.groups.items) |*g| {
            g.start = off;
            off += g.len;
            g.len = 0; // temporarily used as write cursor
        }
        if (gpa.alloc(Found, b.items.items.len)) |ordered| {
            defer gpa.free(ordered);
            for (b.items.items) |f| {
                const gname = groupOf(f.path);
                for (b.groups.items) |*g| {
                    if (std.mem.eql(u8, g.name, gname)) {
                        ordered[g.start + g.len] = f;
                        g.len += 1;
                        break;
                    }
                }
            }
            @memcpy(b.items.items, ordered);
            for (b.groups.items) |*g| {
                const slice = b.items.items[g.start .. g.start + g.len];
                std.mem.sort(Found, slice, {}, struct {
                    fn byName(_: void, x: Found, y: Found) bool {
                        return std.mem.order(u8, baseName(x.path), baseName(y.path)) == .lt;
                    }
                }.byName);
                g.name = groupOf(slice[0].path);
            }
        } else |_| {}

        if (active_path) |ap| {
            if (b.syncActive(ap)) return;
        }
        b.selected_group = 0;
        if (prev_name.len > 0) {
            for (b.groups.items, 0..) |g, gi| if (std.mem.eql(u8, g.name, prev_name)) {
                b.selected_group = gi;
                break;
            };
        }
        b.group_scroll = 0;
        b.item_scroll = 0;
    }

    pub fn syncActive(b: *Browser, active_path: []const u8) bool {
        const want_g = groupOf(active_path);
        const want_b = baseName(active_path);
        for (b.groups.items, 0..) |g, gi| {
            const slice = b.items.items[g.start .. g.start + g.len];
            for (slice, 0..) |f, ii| {
                if (std.mem.eql(u8, f.path, active_path) or
                    (std.mem.eql(u8, g.name, want_g) and std.mem.eql(u8, baseName(f.path), want_b)))
                {
                    b.selected_group = gi;
                    b.group_scroll = if (gi >= 5) gi - 4 else 0;
                    b.item_scroll = if (ii >= 10) ii - 9 else 0;
                    return true;
                }
            }
        }
        return false;
    }

    pub fn step(b: *const Browser, active_path: []const u8, delta: i32) ?[]const u8 {
        if (b.groups.items.len == 0) return null;
        var gi = @min(b.selected_group, b.groups.items.len - 1);
        var cur_ii: ?usize = null;
        for (b.groups.items, 0..) |g, idx| {
            const slice = b.items.items[g.start .. g.start + g.len];
            for (slice, 0..) |f, ii| {
                if (std.mem.eql(u8, f.path, active_path)) {
                    gi = idx;
                    cur_ii = ii;
                    break;
                }
            }
            if (cur_ii != null) break;
        }
        const g = b.groups.items[gi];
        if (g.len == 0) return null;
        const len_i: i64 = @intCast(g.len);
        const next_i: usize = if (cur_ii) |ii|
            @intCast(@mod(@as(i64, @intCast(ii)) + delta, len_i))
        else if (delta >= 0)
            0
        else
            g.len - 1;
        return b.items.items[g.start + next_i].path;
    }

    fn takeScroll(b: *Browser, scroll: f32) isize {
        if (scroll == 0) return 0;
        b.scroll_acc += scroll;
        if (b.scroll_acc >= 0.6) {
            b.scroll_acc = 0;
            return -1;
        }
        if (b.scroll_acc <= -0.6) {
            b.scroll_acc = 0;
            return 1;
        }
        return 0;
    }

    fn applyScroll(off: *usize, total: usize, vis: usize, dir: isize) void {
        if (total <= vis) {
            off.* = 0;
            return;
        }
        const max_off = total - vis;
        if (dir < 0) off.* -|= 1 else if (dir > 0) off.* = @min(max_off, off.* + 1);
        off.* = @min(off.*, max_off);
    }

    fn drawReplayRow(u: *Ui, r: Rect, f: Found, active: bool) bool {
        const white = ui_mod.rgba(style.ui.text, 1);
        const dim = ui_mod.rgba(style.ui.dim, 1);
        const sprout = ui_mod.rgba(style.ui.sprout, 1);
        if (active) {
            u.round(r, 3, ui_mod.rgba(style.ui.moss, 0.9), ui_mod.rgba(style.ui.moss_hi, 1), 1);
        } else if (u.hover(r)) u.slab(r, 1);
        const out = outcomeOf(f.path);
        const badge_w: f32 = if (out == .none) 8 else 26;
        const txt_col = if (active) sprout else white;
        const label = baseName(f.path);
        if (active) {
            var buf: [256]u8 = undefined;
            const s = std.fmt.bufPrint(&buf, "▶ {s}", .{label}) catch label;
            clipLabel(u, r.x + 8, r.y + r.h / 2, 12, r.w - 14 - badge_w, txt_col, s);
        } else {
            clipLabel(u, r.x + 8, r.y + r.h / 2, 12, r.w - 14 - badge_w, txt_col, label);
        }
        switch (out) {
            .win => u.label(r.x + r.w - 8, r.y + r.h / 2, 12, .right, ui_mod.rgba(style.ui.good, 1), "胜"),
            .loss => u.label(r.x + r.w - 8, r.y + r.h / 2, 12, .right, ui_mod.rgba(style.ui.bad, 1), "负"),
            .draw => u.label(r.x + r.w - 8, r.y + r.h / 2, 12, .right, dim, "平"),
            .none => {},
        }
        return u.button(r);
    }

    fn scrollPills(u: *Ui, x_right: f32, y_mid: f32, off: *usize, total: usize, vis: usize) void {
        if (total <= vis) return;
        const up: Rect = .{ .x = x_right - 44, .y = y_mid - 9, .w = 20, .h = 18 };
        const dn: Rect = .{ .x = x_right - 20, .y = y_mid - 9, .w = 20, .h = 18 };
        if (Viewer.button(u, up, "▲", off.* > 0)) applyScroll(off, total, vis, -1);
        if (Viewer.button(u, dn, "▼", off.* + vis < total)) applyScroll(off, total, vis, 1);
    }

    /// Left-side in-replay switcher drawer: grouped runs on top, replays below, click any item to play.
    pub fn drawDrawer(b: *Browser, u: *Ui, active_path: []const u8, scroll: f32) BrowserAction {
        const white = ui_mod.rgba(style.ui.text, 1);
        const dim = ui_mod.rgba(style.ui.dim, 1);
        const sprout = ui_mod.rgba(style.ui.sprout, 1);
        const r: Rect = .{
            .x = 12 + u.safe_left,
            .y = 52 + u.safe_top,
            .w = 276,
            .h = @min(560, u.h - 118 - u.safe_top - u.safe_bottom),
        };
        u.panel(r);

        var out: BrowserAction = .none;
        u.label(r.x + 12, r.y + 22, 15, .left, white, "回放列表");
        const b_close: Rect = .{ .x = r.x + r.w - 10 - 44, .y = r.y + 11, .w = 44, .h = 22 };
        const b_ref: Rect = .{ .x = b_close.x - 6 - 44, .y = r.y + 11, .w = 44, .h = 22 };
        if (Viewer.button(u, b_ref, "刷新", true)) return .refresh;
        if (Viewer.button(u, b_close, "收起", true)) return .close;

        if (b.groups.items.len == 0) {
            u.label(r.x + 14, r.y + 62, 12, .left, dim, "暂无回放。放到 replays/ 或 runs/");
            return out;
        }
        if (b.selected_group >= b.groups.items.len) b.selected_group = 0;

        // Groups box
        const g_vis: usize = 5;
        applyScroll(&b.group_scroll, b.groups.items.len, g_vis, 0);
        u.print(r.x + 12, r.y + 48, 12, .left, sprout, "训练分组 ({d})", .{b.groups.items.len});
        scrollPills(u, r.x + r.w - 10, r.y + 48, &b.group_scroll, b.groups.items.len, g_vis);

        const g_box: Rect = .{ .x = r.x + 10, .y = r.y + 60, .w = r.w - 20, .h = 136 };
        u.slot(g_box);
        if (u.hover(g_box)) applyScroll(&b.group_scroll, b.groups.items.len, g_vis, b.takeScroll(scroll));
        const g_end = @min(b.groups.items.len, b.group_scroll + g_vis);
        for (b.groups.items[b.group_scroll..g_end], b.group_scroll..) |grp, gi| {
            const row: Rect = .{
                .x = g_box.x + 4,
                .y = g_box.y + 4 + @as(f32, @floatFromInt(gi - b.group_scroll)) * 26,
                .w = g_box.w - 8,
                .h = 24,
            };
            const sel = gi == b.selected_group;
            if (sel) {
                u.round(row, 3, ui_mod.rgba(style.ui.moss, 0.9), ui_mod.rgba(style.ui.moss_hi, 1), 1);
            } else if (u.hover(row)) u.slab(row, 1);
            clipLabel(u, row.x + 8, row.y + 12, 12, row.w - 50, if (sel) sprout else white, grp.name);
            u.print(row.x + row.w - 8, row.y + 12, 11, .right, dim, "{d} 局", .{grp.len});
            if (u.button(row)) {
                b.selected_group = gi;
                b.item_scroll = 0;
            }
        }

        // Replays in selected group
        const grp = b.groups.items[b.selected_group];
        const i_top = g_box.y + g_box.h + 28;
        const i_bot = r.y + r.h - 42;
        const i_box: Rect = .{ .x = r.x + 10, .y = i_top, .w = r.w - 20, .h = @max(60, i_bot - i_top) };
        const i_vis: usize = @max(1, @as(usize, @intFromFloat(@max(0, i_box.h - 6) / 27)));
        applyScroll(&b.item_scroll, grp.len, i_vis, 0);

        u.print(r.x + 12, g_box.y + g_box.h + 15, 12, .left, sprout, "该组回放 ({d})", .{grp.len});
        scrollPills(u, r.x + r.w - 10, g_box.y + g_box.h + 15, &b.item_scroll, grp.len, i_vis);

        u.slot(i_box);
        if (u.hover(i_box)) applyScroll(&b.item_scroll, grp.len, i_vis, b.takeScroll(scroll));
        const slice = b.items.items[grp.start .. grp.start + grp.len];
        const i_end = @min(slice.len, b.item_scroll + i_vis);
        for (slice[b.item_scroll..i_end], 0..) |f, idx| {
            const row: Rect = .{
                .x = i_box.x + 4,
                .y = i_box.y + 4 + @as(f32, @floatFromInt(idx)) * 27,
                .w = i_box.w - 8,
                .h = 24,
            };
            const active = std.mem.eql(u8, f.path, active_path);
            if (drawReplayRow(u, row, f, active)) out = .{ .open = f.path };
        }

        // Prev / Next match buttons
        const fw = (r.w - 28) / 2;
        const b_prev: Rect = .{ .x = r.x + 10, .y = r.y + r.h - 34, .w = fw, .h = 24 };
        const b_next: Rect = .{ .x = r.x + 18 + fw, .y = r.y + r.h - 34, .w = fw, .h = 24 };
        if (Viewer.button(u, b_prev, "上一局", grp.len > 1) and out == .none) out = .prev;
        if (Viewer.button(u, b_next, "下一局", grp.len > 1) and out == .none) out = .next;
        return out;
    }

    /// Two-column grouped replay picker for the front menu (`R`).
    pub fn drawModal(b: *Browser, u: *Ui, scroll: f32) BrowserAction {
        const white = ui_mod.rgba(style.ui.text, 1);
        const dim = ui_mod.rgba(style.ui.dim, 1);
        const sprout = ui_mod.rgba(style.ui.sprout, 1);
        const r: Rect = .{ .x = u.w / 2 - 410, .y = u.h / 2 - 260, .w = 820, .h = 520 };
        u.captured = true;
        u.rect(.{ .x = 0, .y = 0, .w = u.w, .h = u.h }, ui_mod.rgba(style.ink, 0.6));
        u.panel(r);
        u.label(r.x + 22, r.y + 28, 20, .left, white, "看回放");
        u.print(r.x + r.w - 22, r.y + 28, 12, .right, dim, "{d} 组 · {d} 份，最新训练在上面", .{ b.groups.items.len, b.items.items.len });

        var out: BrowserAction = .none;
        if (b.items.items.len == 0) {
            u.label(r.x + 24, r.y + 84, 13, .left, dim, "没有找到回放。放进 replays/ 或 python/runs/*/replays/；");
            u.label(r.x + 24, r.y + 110, 13, .left, dim, "训练结束会自动录至少 10 局到本次分组目录。");
        } else {
            if (b.selected_group >= b.groups.items.len) b.selected_group = 0;
            const m_vis: usize = 13;
            applyScroll(&b.group_scroll, b.groups.items.len, m_vis, 0);

            const g_box: Rect = .{ .x = r.x + 18, .y = r.y + 70, .w = 290, .h = 390 };
            u.print(g_box.x, r.y + 54, 12, .left, sprout, "训练分组 ({d})", .{b.groups.items.len});
            scrollPills(u, g_box.x + g_box.w, r.y + 54, &b.group_scroll, b.groups.items.len, m_vis);
            u.slot(g_box);
            if (u.hover(g_box)) applyScroll(&b.group_scroll, b.groups.items.len, m_vis, b.takeScroll(scroll));
            const g_end = @min(b.groups.items.len, b.group_scroll + m_vis);
            for (b.groups.items[b.group_scroll..g_end], b.group_scroll..) |grp, gi| {
                const row: Rect = .{
                    .x = g_box.x + 4,
                    .y = g_box.y + 6 + @as(f32, @floatFromInt(gi - b.group_scroll)) * 29,
                    .w = g_box.w - 8,
                    .h = 26,
                };
                const sel = gi == b.selected_group;
                if (sel) {
                    u.round(row, 3, ui_mod.rgba(style.ui.moss, 0.9), ui_mod.rgba(style.ui.moss_hi, 1), 1);
                } else if (u.hover(row)) u.slab(row, 1);
                clipLabel(u, row.x + 8, row.y + 13, 12, row.w - 54, if (sel) sprout else white, grp.name);
                u.print(row.x + row.w - 8, row.y + 13, 12, .right, dim, "{d} 局", .{grp.len});
                if (u.button(row)) {
                    b.selected_group = gi;
                    b.item_scroll = 0;
                }
            }

            const grp = b.groups.items[b.selected_group];
            const i_box: Rect = .{ .x = g_box.x + g_box.w + 14, .y = r.y + 70, .w = r.w - 36 - g_box.w - 14, .h = 390 };
            applyScroll(&b.item_scroll, grp.len, m_vis, 0);
            clipLabel(u, i_box.x, r.y + 54, 12, i_box.w - 60, sprout, grp.name);
            scrollPills(u, i_box.x + i_box.w, r.y + 54, &b.item_scroll, grp.len, m_vis);
            u.slot(i_box);
            if (u.hover(i_box)) applyScroll(&b.item_scroll, grp.len, m_vis, b.takeScroll(scroll));
            const slice = b.items.items[grp.start .. grp.start + grp.len];
            const i_end = @min(slice.len, b.item_scroll + m_vis);
            for (slice[b.item_scroll..i_end], 0..) |f, idx| {
                const row: Rect = .{
                    .x = i_box.x + 4,
                    .y = i_box.y + 6 + @as(f32, @floatFromInt(idx)) * 29,
                    .w = i_box.w - 8,
                    .h = 26,
                };
                if (drawReplayRow(u, row, f, false)) out = .{ .open = f.path };
            }
        }

        const ref: Rect = .{ .x = r.x + r.w / 2 - 126, .y = r.y + r.h - 46, .w = 112, .h = 32 };
        const close: Rect = .{ .x = r.x + r.w / 2 + 14, .y = r.y + r.h - 46, .w = 120, .h = 32 };
        if (Viewer.button(u, ref, "刷新列表", true) and out == .none) out = .refresh;
        if (Viewer.button(u, close, "关闭  Esc", true) and out == .none) out = .close;
        return out;
    }
};
