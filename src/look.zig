//! Dev contact sheets: deterministic, fixed-step, hidden window, one PNG per topic plus metrics.
//! `zig build look -- <topic>` writes zig-out/look/<topic>.png. Topics: replay:FILE smoke map props glow brush bars ui hero:K anim:K walk:K fx:K cast:K:A|Q|W|E|R hit:K metrics:K train tower bench
const std = @import("std");
const gait = @import("gait.zig");
const math = @import("math");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const metrics = @import("metrics.zig");
const sk = @import("skeleton.zig");
const png = @import("gfx/png.zig");
const online_sheets = @import("look_online.zig");
const App = @import("app.zig").App;
const Vec2 = math.Vec2;
/// Points written in the 106-unit layout frame (map centre 53,53) -> simulation units.
pub fn u(x: f32, y: f32) Vec2 {
    const k: f32 = 14000.0 / 106.0;
    return .{ .x = x * k, .y = y * k };
}
const Vec3 = math.Vec3;
const Kind = game.data.HeroKind;
const step: f32 = 1.0 / 60.0;
/// Clear stretch of lane where heroes are reviewed (open_x/open_y = open river mouth).
pub const arena: f32 = 39;
const open_x: f32 = 53;
const open_y: f32 = 53;

pub fn levelTo(g: *game.Game, lv: u8) void {
    const h = g.w.get(g.player, .hero).?;
    while (h.level < @min(lv, game.data.max_level)) g.giveXp(g.player, game.data.xpForNext(h.level));
    for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
}

pub const Sheet = struct {
    app: *App,
    cols: u32,
    tw: u32,
    th: u32,
    tiles: std.ArrayList([]u8) = .empty,

    pub fn add(s: *Sheet, name: []const u8) !void {
        const a = s.app;
        const px = try a.r.gpa.alloc(u8, @as(usize, a.r.extent.width) * a.r.extent.height * 4);
        defer a.gpa.free(px);
        a.r.capture = px;
        try a.frame(step, true);
        const out = try a.gpa.alloc(u8, s.tw * s.th * 3);
        shrink(px, a.r.extent.width, a.r.extent.height, out, s.tw, s.th, a.stage == null);
        report(name, out);
        try s.tiles.append(a.gpa, out);
    }

    pub fn finish(s: *Sheet, topic: []const u8) !void {
        const gpa = s.app.gpa;
        const n: u32 = @intCast(s.tiles.items.len);
        const rows = (n + s.cols - 1) / s.cols;
        const w = s.cols * (s.tw + 2);
        const h = rows * (s.th + 2);
        const img = try gpa.alloc(u8, w * h * 3);
        defer gpa.free(img);
        @memset(img, 0);
        for (s.tiles.items, 0..) |t, i| {
            const x0 = (i % s.cols) * (s.tw + 2);
            const y0 = (i / s.cols) * (s.th + 2);
            for (0..s.th) |y| @memcpy(img[((y0 + y) * w + x0) * 3 ..][0 .. s.tw * 3], t[y * s.tw * 3 ..][0 .. s.tw * 3]);
            gpa.free(t);
        }
        s.tiles.deinit(gpa);
        std.Io.Dir.cwd().createDirPath(s.app.io, "zig-out/look") catch {};
        const path = try std.fmt.allocPrint(gpa, "zig-out/look/{s}.png", .{topic});
        defer gpa.free(path);
        std.mem.replaceScalar(u8, path["zig-out/look/".len..], ':', '-');
        try png.write(gpa, s.app.io, path, img, w, h);
        std.debug.print("{s} {d}x{d}\n", .{ path, w, h });
    }
};

/// BGRA box downsample to RGB, centre-cropped to the tile's aspect (close-ups render pre-squeezed and use the full width).
fn shrink(px: []const u8, w: u32, h: u32, out: []u8, tw: u32, th: u32, crop: bool) void {
    const cw = if (crop) @min(w, h * tw / th) else w;
    const ox = (w - cw) / 2;
    for (0..th) |y| for (0..tw) |x| {
        const x0 = ox + x * cw / tw;
        const x1 = @max(x0 + 1, ox + (x + 1) * cw / tw);
        const y0 = y * h / th;
        const y1 = @max(y0 + 1, (y + 1) * h / th);
        var sum: [3]u32 = .{ 0, 0, 0 };
        for (y0..y1) |yy| for (x0..x1) |xx| {
            const p = px[(yy * w + xx) * 4 ..][0..3];
            sum[0] += p[2];
            sum[1] += p[1];
            sum[2] += p[0];
        };
        const n: u32 = @intCast((x1 - x0) * (y1 - y0));
        for (0..3) |k| out[(y * tw + x) * 3 + k] = @intCast(sum[k] / n);
    };
}

/// Numbers to hold against docs/art.md instead of trusting the eye alone.
fn report(name: []const u8, rgb: []const u8) void {
    var luma: f64 = 0;
    var sat: f64 = 0;
    var dark: f64 = 0;
    var clip: f64 = 0;
    const n: f64 = @floatFromInt(rgb.len / 3);
    var i: usize = 0;
    while (i < rgb.len) : (i += 3) {
        const r: f64 = @as(f64, @floatFromInt(rgb[i])) / 255;
        const g: f64 = @as(f64, @floatFromInt(rgb[i + 1])) / 255;
        const b: f64 = @as(f64, @floatFromInt(rgb[i + 2])) / 255;
        const l = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        const mx = @max(r, @max(g, b));
        luma += l;
        if (mx > 0.02) sat += (mx - @min(r, @min(g, b))) / mx;
        if (l < 0.04) dark += 1;
        if (mx > 0.985) clip += 1;
    }
    std.debug.print("{s:<18} luma {d:.2} sat {d:.2} black {d:.0}% clip {d:.1}%\n", .{ name, luma / n, sat / n, dark / n * 100, clip / n * 100 });
}

pub fn run(gpa: std.mem.Allocator, io: std.Io, topic: []const u8, validate: bool, env: *const std.process.Environ.Map) !void {
    const is_trailer = std.mem.eql(u8, topic, "trailer") or std.mem.startsWith(u8, topic, "trailer:");
    const a = try App.init(gpa, io, .{ .hidden = true, .no_retina = is_trailer, .validate = validate, .seed = 7, .env = env });
    defer a.deinit();
    while (a.sculpting) |f| { // a package sculpts first
        if (f.state.load(.acquire) == .failed) return error.ForgeFailed;
        try a.frame(step, false);
        a.io.sleep(.fromMilliseconds(50), .awake) catch {};
    }
    if (is_trailer) return @import("look_trailer.zig").run(a, topic);
    if (std.mem.startsWith(u8, topic, "lobby:")) return online_sheets.lobbySheet(a, topic["lobby:".len..]);
    if (std.mem.startsWith(u8, topic, "net:")) return online_sheets.netSheet(a, topic["net:".len..]);
    if (std.mem.startsWith(u8, topic, "replay:")) return @import("look_replay.zig").replaySheet(a, "replay", topic[7..]);
    if (std.mem.startsWith(u8, topic, "zoom:")) return zoomSheet(a, topic, try std.fmt.parseFloat(f32, topic["zoom:".len..]));
    if (std.mem.startsWith(u8, topic, "lineup")) return @import("look_lineup.zig").lineupSheet(a, topic);
    var it = std.mem.splitScalar(u8, topic, ':');
    const t = it.first();
    const kind: Kind = if (it.next()) |k| std.meta.stringToEnum(Kind, k) orelse return error.UnknownHero else .warden;
    const eq = std.mem.eql;
    if (eq(u8, t, "hero")) return hero(a, topic, kind);
    if (eq(u8, t, "anim")) return animSheet(a, topic, kind);
    if (eq(u8, t, "walk")) return walkSheet(a, topic, kind);
    if (eq(u8, t, "fx")) return fx(a, topic, kind);
    if (eq(u8, t, "cast")) return castSheet(a, topic, kind, if (it.next()) |x| x[0] else @as(u8, 'Q'));
    if (eq(u8, t, "hit")) return hitSheet(a, topic, kind);
    if (eq(u8, t, "map")) return mapSheet(a, topic);
    if (eq(u8, t, "road")) return roadSheet(a, topic);
    if (eq(u8, t, "props")) return props(a, topic);
    if (eq(u8, t, "glow")) return glowSheet(a, topic);
    if (eq(u8, t, "camps") or eq(u8, t, "wild")) return if (eq(u8, t, "wild")) @import("look_camps.zig").wildSheet(a, topic) else @import("look_camps.zig").campSheet(a, topic);
    if (eq(u8, t, "brush")) return @import("look_brush.zig").brushSheet(a, topic);
    if (eq(u8, t, "bars") or eq(u8, t, "barflow") or eq(u8, t, "barpanel") or eq(u8, t, "floats")) return @import("look_bars.zig").barsSheet(a, topic);
    if (eq(u8, t, "fog")) return @import("look_fog.zig").fogSheet(a, topic);
    if (eq(u8, t, "fade")) return @import("look_fog.zig").fadeSheet(a, topic);
    if (eq(u8, t, "minimap")) return @import("look_fog.zig").minimapSheet(a, topic);
    if (eq(u8, t, "lan")) return online_sheets.lanSheet(a, topic);
    if (eq(u8, t, "ui") or eq(u8, t, "hud")) return if (eq(u8, t, "hud")) @import("look_bars.zig").hudSheet(a, topic) else uiSheet(a, topic);
    if (eq(u8, t, "pointer")) return @import("look_pointer.zig").pointerSheet(a, topic);
    if (eq(u8, t, "metrics")) {
        const i = @import("anim.zig").heroRig(kind);
        const h = a.r.heads[i * 2 + 1];
        const all: [*]const sk.Vertex = @ptrCast(@alignCast(a.r.geo.ptr));
        const ix: [*]const u32 = @ptrCast(@alignCast(a.r.geo.ptr + a.r.index_off));
        // Indices are absolute in the shared buffer; hero vertices are one contiguous run.
        const idx = try a.gpa.alloc(u32, h.index_count);
        defer a.gpa.free(idx);
        for (idx, ix[h.first_index..][0..h.index_count]) |*d, v| d.* = v - h.first_vertex;
        return metrics.run(a.gpa, all[h.first_vertex..][0..h.vertex_count], idx, i);
    }
    if (eq(u8, t, "train")) return train(a, topic);
    if (eq(u8, t, "smoke")) return smoke(a, topic);
    if (eq(u8, t, "tower")) return tower(a, topic);
    if (eq(u8, t, "bench")) return bench(a);
    return error.UnknownTopic;
}

pub fn warm(a: *App, secs: f32) !void {
    var t: f32 = 0;
    while (t < secs) : (t += step) try a.frame(step, false);
}
/// A live bot match around the player.
pub fn match(a: *App, kind: Kind, secs: f32, at: ?Vec2) !void { return matchFog(a, kind, secs, at, true); }

/// A live bot match with explicit fog-of-war toggle (e.g. `fog = false` for terrain/road inspection).
pub fn matchFog(a: *App, kind: Kind, secs: f32, at: ?Vec2, fog: bool) !void {
    a.selecting = false;
    try a.newGame(.{ .seed = 7, .player = kind, .autoplay = true, .fog = fog });
    // Stop at the time limit or when the match ends: a finished game no longer advances its clock.
    while (a.g.time < secs and a.g.winner == null) {
        a.g.tick();
        a.g.events.clearRetainingCapacity();
    }
    a.cam = .{};
    if (at) |p| {
        a.cam.locked = false;
        a.cam.at = p;
    } else a.cam.at = a.g.w.get(a.g.player, .pos).?.p;
    try warm(a, 1.5);
}

fn hero(a: *App, topic: []const u8, kind: Kind) !void {
    var s: Sheet = .{ .app = a, .cols = 4, .tw = 520, .th = 520 };
    for ([_]f32{ -1.2, -0.3, pi * 0.5, pi }) |spin| {
        a.stage = .{ .kind = kind, .spin = spin, .fy = 1.55, .fd = 6.6 };
        try s.add("turn");
    }
    a.stage = .{ .kind = kind, .spin = -1.35, .fy = 1.62, .fd = 2.2, .pan = -0.12 };
    try s.add("head");
    a.stage = .{ .kind = kind, .spin = -1.1, .fy = 1.5, .fd = 3.4, .pose = .{ .time = 1, .crack = 0.8 } };
    try s.add("cracked");
    try silhouettes(a, &s, kind);
    // In-game scale and lighting, which is what players actually see.
    a.stage = null;
    a.hide_ui = true;
    try sandbox(a, kind);
    a.cam.zoom = 12;
    try warm(a, 0.6);
    try s.add("gameplay");
    try s.finish(topic);
}

/// Four 64px silhouettes (stance, run, hit, side), enlarged: if you cannot name the hero here, the model fails.
fn silhouettes(a: *App, s: *Sheet, kind: Kind) !void {
    const gpa = a.gpa;
    const px = try gpa.alloc(u8, @as(usize, a.r.extent.width) * a.r.extent.height * 4);
    defer gpa.free(px);
    const small = 64;
    const bg = try gpa.alloc(u8, small * small * 3);
    defer gpa.free(bg);
    const fg = try gpa.alloc(u8, small * small * 3);
    defer gpa.free(fg);
    const out = try gpa.alloc(u8, s.tw * s.th * 3);
    const half = s.tw / 2;
    @memset(out, 235);
    for (0..4) |i| {
        var st: view.Stage = .{ .kind = kind, .spin = ([_]f32{ -1.0, -0.4, -0.9, 0.1 })[i], .fd = 6.8, .fy = 1.5, .lod = 1 };
        if (i == 1) st.pose = .{ .run = 1, .phase = 1.0, .time = 1 };
        if (i == 2) st.rig = @import("anim.zig").clips(kind).casts[3].sample(0.50);
        st.pose.flash = 6; // light everything: only the outline matters
        for (0..2) |k| {
            st.hidden = k == 0;
            a.stage = st;
            a.r.capture = px;
            try a.frame(step, true);
            shrink(px, a.r.extent.width, a.r.extent.height, if (k == 0) bg else fg, small, small, false);
        }
        for (0..half) |y| for (0..half) |x| {
            const j = (y * small / half * small + x * small / half) * 3;
            var d: u32 = 0;
            for (0..3) |k| d = @max(d, @abs(@as(i32, bg[j + k]) - @as(i32, fg[j + k])));
            const o = ((y + (i / 2) * half) * s.tw + x + (i % 2) * half) * 3;
            if (d > 70) @memset(out[o..][0..3], 20);
        };
    }
    try s.tiles.append(gpa, out);
}

/// Every action as played in the sim, close up, no dummies: 10 frames per row (run, A, A2, Q, W, E, R, return).
fn animSheet(a: *App, topic: []const u8, kind: Kind) !void {
    var s: Sheet = .{ .app = a, .cols = 10, .tw = 220, .th = 220 };
    a.hide_ui = true;
    for (0..7) |row| {
        try sandbox(a, kind);
        const g = a.g;
        const far = row == 1 or row == 2;
        for (g.heroes[1], 0..) |e, i| g.teleport(e, if (far and i == 0) u(open_x + 1.9, open_y - 1.0) else u(100, 60));
        closeUp(a);
        try warm(a, 0.3);
        var span: f32 = 1.0;
        switch (row) {
            0 => g.command(g.player, .{ .move = u(open_x + 16, open_y - 9) }),
            1, 2 => {
                g.command(g.player, .{ .attack = g.heroes[1][0] });
                span = 0.8;
                const st = a.fx.anims.get(g.player);
                const set = @import("anim.zig").clips(kind);
                const c = if (row == 1) set.attack_a else set.attack_b;
                var guard: usize = 0;
                while ((st.clip != c or st.clip_t > 0.05) and guard < 400) : (guard += 1) try a.frame(step, false);
            },
            else => {
                span = if (row == 6) 1.1 else 0.9;
                g.command(g.player, .{ .cast = .{ .slot = @intCast(row - 3), .at = u(open_x + 6, open_y - 1.0) } });
            },
        }
        var t: f32 = 0;
        for (0..10) |i| {
            const want = span * @as(f32, @floatFromInt(i)) / 9 + 0.02;
            while (t < want) : (t += step) {
                a.cam.at = a.g.w.get(a.g.player, .pos).?.p;
                try a.frame(step, false);
            }
            a.cam.at = a.g.w.get(a.g.player, .pos).?.p;
            try s.add(([_][]const u8{ "run", "A1", "A2", "Q", "W", "E", "R" })[row]);
            t += step;
        }
    }
    try s.finish(topic);
}

/// One stride cycle from the side at jog and stroll speed: rhythm, reach, weight.
fn walkSheet(a: *App, topic: []const u8, kind: Kind) !void {
    var s: Sheet = .{ .app = a, .cols = 8, .tw = 260, .th = 300 };
    a.hide_ui = true;
    for ([_]f32{ 3.25, 1.2 }) |speed| {
        const half = gait.stride(speed);
        for (0..8) |i| {
            const ph = 2 * pi * @as(f32, @floatFromInt(i)) / 8;
            a.stage = .{ .kind = kind, .spin = pi + 0.3, .fy = 1.2, .fd = 6.0, .pose = .{ .time = 1, .run = speed / 4.5, .stride = half, .phase = ph } };
            try s.add(if (speed > 2) "jog" else "stroll");
        }
    }
    a.stage = null;
    try s.finish(topic);
}

fn closeUp(a: *App) void {
    a.cam.zoom = 6.4;
    a.cam.pitch = 0.36;
    a.cam.up0 = 1.35;
    a.cam.locked = false;
    a.cam.at = a.g.w.get(a.g.player, .pos).?.p;
}

/// One ability in 15 frames at a readable distance, with effects and real targets. The sheet to iterate on.
fn castSheet(a: *App, topic: []const u8, kind: Kind, key: u8) !void {
    var s: Sheet = .{ .app = a, .cols = 5, .tw = 440, .th = 300 };
    a.hide_ui = true;
    try sandbox(a, kind);
    const g = a.g;
    const slot: u8 = switch (key) {
        'Q' => 0,
        'W' => 1,
        'E' => 2,
        'R' => 3,
        else => 255,
    };
    a.cam.zoom = if (slot == 3) 14 else 10.5;
    a.cam.pitch = 0.80;
    a.cam.up0 = 0.6;
    a.cam.at = if (slot == 2) u(open_x + 2.6, open_y) else u(open_x + 1.6, open_y);
    primeKit(g, kind);
    try warm(a, 0.25);
    if (slot < 4 and kind == .ash) @import("look_ash.zig").cast(a, slot, u(open_x + 5, open_y)) else if (slot < 4) g.command(g.player, .{ .cast = .{ .slot = slot, .at = u(open_x + 5, open_y) } }) else {
        g.teleport(g.heroes[1][0], u(open_x + 2, open_y));
        g.command(g.player, .{ .attack = g.heroes[1][0] });
    }
    const times: [15]f32 = if (slot == 3)
        .{ 0.10, 0.25, 0.42, 0.54, 0.60, 0.66, 0.74, 0.86, 1.05, 1.5, 2.6, 3.4, 3.62, 3.7, 4.0 }
    else
        .{ 0.04, 0.10, 0.17, 0.23, 0.28, 0.33, 0.38, 0.43, 0.49, 0.56, 0.64, 0.75, 0.9, 1.15, 1.6 };
    var t: f32 = 0;
    for (times) |want| {
        while (t < want) : (t += step) try a.frame(step, false);
        try s.add(&.{key});
        t += step;
    }
    try s.finish(topic);
}

/// Every kind of blow on the body that takes it: basic, crit, heavy ability, magic, true, then a minion and a blow from behind.
fn hitSheet(a: *App, topic: []const u8, kind: Kind) !void {
    var s: Sheet = .{ .app = a, .cols = 6, .tw = 360, .th = 270 };
    a.hide_ui = true;
    const Row = struct { n: []const u8, amount: f32, dtype: game.data.DamageType = .physical, flags: game.comp.DamageFlags = .{}, from: f32 = -2.2, minion: bool = false };
    for ([_]Row{
        .{ .n = "basic", .amount = 160, .flags = .{ .basic = true } },
        .{ .n = "crit", .amount = 420, .flags = .{ .basic = true, .crit = true } },
        .{ .n = "ability", .amount = 520, .flags = .{ .ability = true } },
        .{ .n = "magic", .amount = 320, .dtype = .magic, .flags = .{ .ability = true } },
        .{ .n = "true", .amount = 260, .dtype = .true_damage, .flags = .{ .ability = true } },
        .{ .n = "minion", .amount = 120, .flags = .{ .basic = true }, .minion = true },
        .{ .n = "behind", .amount = 420, .flags = .{ .basic = true }, .from = 2.2 },
    }) |row| {
        try sandbox(a, kind);
        const g = a.g;
        var tq = g.w.query(&.{ .tower, .attack });
        while (tq.next()) |tw| tw.get(.attack).cd = 1e9; // nobody else joins in
        for (g.heroes[1]) |e| g.teleport(e, u(110, 60));
        const mid = u(open_x + 2, open_y);
        var dst = g.heroes[1][0];
        if (row.minion) {
            dst = g.spawnMinion(.melee, 1, 1, mid, false);
            g.w.get(dst, .stats).?.ms = 0;
        } else g.teleport(dst, mid);
        const hp = g.w.get(dst, .health).?;
        hp.hp = 1e4;
        hp.max = if (row.minion) 600 else 3000;
        g.w.get(dst, .pos).?.face = pi;
        g.teleport(g.player, mid.add(.{ .x = row.from * 100, .y = 0 }));
        g.command(g.player, .stop);
        g.w.get(g.player, .attack).?.cd = 1e9;
        g.w.get(g.player, .pos).?.face = if (row.from < 0) 0 else pi;
        a.cam.zoom = 7.5;
        a.cam.pitch = 0.80;
        a.cam.up0 = 0.8;
        a.cam.at = mid;
        try warm(a, 1.4); // the teleport marks have to fade first
        a.fx.reset();
        try warm(a, 0.6);
        g.w.get(dst, .pos).?.* = .{ .p = mid, .prev = mid, .face = pi };
        g.hit(.{ .src = g.player, .dst = dst, .amount = row.amount, .dtype = row.dtype, .flags = row.flags });
        while (g.damage.items.len > 0) try a.frame(step, false);
        var t: f32 = 0;
        for ([_]f32{ 0.015, 0.05, 0.10, 0.18, 0.32, 0.6 }) |want| {
            while (t + step * 0.5 < want) : (t += step) try a.frame(step, false);
            try s.add(row.n);
            t += step;
        }
    }
    try s.finish(topic);
}

/// Empty lane, no bots, no waves: the player at max level facing three training dummies.
pub fn sandbox(a: *App, kind: Kind) !void {
    a.selecting = false;
    try a.newGame(.{ .seed = 7, .player = kind, .sandbox = true });
    const g = a.g;
    levelTo(g, 18);
    g.teleport(g.player, u(open_x, open_y));
    g.w.get(g.player, .pos).?.face = 0;
    for (g.heroes[1], 0..) |e, i| g.teleport(e, switch (i) {
        0 => u(open_x + 4.2, open_y + 1.6),
        1 => u(open_x + 4.6, open_y - 1.8),
        else => u(110, 60),
    });
    for (g.heroes[1]) |e| {
        g.w.get(e, .attack).?.cd = 1e9;
        g.w.get(e, .buffs).?.add(.{ .kind = .regen, .value = 3000, .time = 1e9 });
    }
    a.cam = .{ .at = u(open_x + 2, open_y), .locked = false, .zoom = 17 };
    for (0..45) |_| {
        g.tick();
        g.events.clearRetainingCapacity();
    }
}

fn fx(a: *App, topic: []const u8, kind: Kind) !void {
    var s: Sheet = .{ .app = a, .cols = 6, .tw = 400, .th = 225 };
    a.hide_ui = true;
    const times = [_]f32{ 0.08, 0.25, 0.45, 0.8, 1.4, 3.3 };
    for (0..5) |row| {
        try sandbox(a, kind);
        const g = a.g;
        try warm(a, 0.2);
        // Row 0 is the basic attack.
        if (row == 0) g.command(g.player, .{ .attack = g.heroes[1][0] }) else {
            primeKit(g, kind);
            g.command(g.player, .{ .cast = .{ .slot = @intCast(row - 1), .at = u(open_x + 4.5, open_y) } });
        }
        var t: f32 = 0;
        for (times) |at| {
            while (t < at) : (t += step) try a.frame(step, false);
            try s.add(([_][]const u8{ "attack", "Q", "W", "E", "R" })[row]);
            t += step;
        }
    }
    try s.finish(topic);
}

fn primeKit(g: *game.Game, kind: Kind) void {
    const k = &g.w.get(g.player, .hero).?.kit;
    switch (@intFromEnum(kind)) { 0 => k.cracks = game.kits.crackCap(g.w.get(g.player, .health).?.max) * 0.8, 1 => k.ash.stacks = 90, 2 => k.aatrox.passive_cd = 0, 3 => k.riven.passive_stacks = 3, 4 => k.fiora.vital_t = 4, 5 => k.irelia.stacks = 4, 6 => k.camille.shield_cd = 0, 7 => k.darius.wrath_t = 5, 8 => k.mordekaiser.aura_t = 4, 9 => k.volibear.passive_icd = 0, 10 => k.sett.grit = 500, else => k.dyn.stacks.count = 3 }
}

/// The ground alone: lanes, embankments, the ford, the court.
fn roadSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 3, .tw = 800, .th = 450 };
    a.hide_ui = true;
    try matchFog(a, .warden, 3, null, false);
    a.cam.locked = false;
    a.cam.pitch = 0.98;
    a.cam.lift = 0;
    const V = struct { n: []const u8, x: f32, y: f32, z: f32 };
    for ([_]V{ .{ .n = "top lane", .x = 15, .y = 68, .z = 30 }, .{ .n = "mid lane", .x = 48, .y = 48, .z = 30 }, .{ .n = "ford", .x = 70, .y = 69, .z = 34 }, .{ .n = "embankment", .x = 52, .y = 92, .z = 30 }, .{ .n = "corner", .x = 22, .y = 118, .z = 34 }, .{ .n = "bottom lane", .x = 90, .y = 15, .z = 22 } }) |v| {
        a.cam.at = .{ .x = v.x * 100, .y = v.y * 100 };
        a.cam.zoom = v.z;
        try s.add(v.n);
    }
    try s.finish(topic);
}

fn mapSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 4, .tw = 640, .th = 360 };
    a.hide_ui = true;
    try matchFog(a, .warden, 45, null, false);
    a.cam.locked = false;
    const V = struct { n: []const u8, x: f32, y: f32, z: f32 };
    a.cam.pitch = 1.45;
    // Metres. The first tile is the whole map from above.
    for ([_]V{ .{ .n = "overview", .x = 70, .y = 68, .z = 205 }, .{ .n = "blue zone", .x = 34, .y = 70, .z = 26 }, .{ .n = "red zone", .x = 72, .y = 34, .z = 26 }, .{ .n = "base", .x = 24, .y = 24, .z = 30 }, .{ .n = "river", .x = 56, .y = 84, .z = 24 }, .{ .n = "corner", .x = 17, .y = 122, .z = 26 } }) |v| {
        if (v.z < 100) a.cam.pitch = 0.98;
        a.cam.at = .{ .x = v.x * 100, .y = v.y * 100 };
        a.cam.lift = 0;
        a.cam.zoom = v.z;
        try s.add(v.n);
    }
    // The far side must read exactly like the near one: own base bottom-left, own colour blue.
    try a.newGame(.{ .seed = 7, .player = .warden, .autoplay = true, .side = 1, .fog = false });
    for (0..30 * 60) |_| { a.g.tick(); a.g.events.clearRetainingCapacity(); }
    a.cam.at = .{ .x = 11600, .y = 11600 };
    a.cam.zoom = 30;
    try warm(a, 0.2);
    try s.add("red side: base");
    a.hide_ui = false;
    a.cam.at = .{ .x = 8200, .y = 8200 };
    a.cam.zoom = 22;
    try warm(a, 0.2);
    try s.add("red side: mid");
    @import("view_state.zig").side = 0;
    try s.finish(topic);
}

fn props(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 3, .tw = 560, .th = 420 };
    a.hide_ui = true;
    try match(a, .warden, 45, null);
    a.cam.locked = false;
    const V = struct { n: []const u8, x: f32, y: f32, z: f32 };
    for ([_]V{ .{ .n = "tower", .x = 44, .y = 48, .z = 12 }, .{ .n = "guard", .x = 16, .y = 19, .z = 12 }, .{ .n = "core", .x = 14, .y = 14, .z = 14 }, .{ .n = "grove", .x = 30, .y = 52, .z = 12 }, .{ .n = "trees", .x = 28, .y = 55, .z = 8 }, .{ .n = "gate top", .x = 11, .y = 27, .z = 20 }, .{ .n = "gate mid", .x = 27, .y = 26, .z = 20 }, .{ .n = "barracks", .x = 25, .y = 20, .z = 11 }, .{ .n = "blue camp", .x = 32.6, .y = 55.3, .z = 9 }, .{ .n = "red camp", .x = 55.3, .y = 32.6, .z = 9 }, .{ .n = "fallen trunk", .x = 38.8, .y = 29.9, .z = 8 }, .{ .n = "split stone", .x = 30.1, .y = 52.6, .z = 6 } }) |v| {
        a.cam.at = u(v.x, v.y);
        a.cam.zoom = v.z;
        try s.add(v.n);
    }
    try sandbox(a, .warden);
    const g = a.g;
    for ([_]game.data.UnitKind{ .melee, .ranged, .siege, .siege }, 0..) |k, i| {
        for (0..2) |t| _ = g.spawnMinion(k, @intCast(t), 1, u(26 + @as(f32, @floatFromInt(i)) * 1.9 - @as(f32, @floatFromInt(t)) * 1.56, 26 + @as(f32, @floatFromInt(i)) * 1.9 + @as(f32, @floatFromInt(t)) * 1.56), i == 3);
    }
    a.cam.at = u(30, 30);
    a.cam.zoom = 9;
    try a.frame(step, false);
    a.acc = -10; // hold still
    for (0..30) |_| try a.frame(step, false);
    try s.add("minions");
    a.cam.at = u(45, 51);
    a.cam.zoom = 21;
    try s.add("grove far");
    try s.finish(topic);
}

/// Glows breathe: one camp stone, moon caps and a lantern across one breath (about 4.7 s), four frames.
fn glowSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 4, .tw = 480, .th = 360 };
    a.hide_ui = true;
    try match(a, .warden, 45, null);
    a.cam.locked = false;
    a.cam.at = u(33.9, 55.6);
    a.cam.zoom = 7;
    for ([_][]const u8{ "0.0 s", "1.2 s", "2.3 s", "3.5 s" }, 0..) |n, i| {
        if (i > 0) try warm(a, 1.17);
        try s.add(n);
    }
    try s.finish(topic);
}

fn uiSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 2, .tw = 960, .th = 540 };
    try warm(a, 0.5);
    try s.add("home");
    a.client.page = .draft; try warm(a, 0.2); try s.add("draft");
    a.client.page = .heroes; try warm(a, 0.2); try s.add("heroes");
    try match(a, .warden, 300, null);
    try s.add("hud");
    a.hud.shop_open = true; try warm(a, 0.1); try s.add("shop");
    a.hud.shop_open = false; a.hold_board = true; try warm(a, 0.1); try s.add("board");
    a.hold_board = false; a.pause.open = true; try warm(a, 0.1); try s.add("menu");
    a.pause = .{}; a.feedback.open = true; a.feedback.msg.set("测试反馈：高地青石古廷与操作手感都很顺畅！");
    try warm(a, 0.1); try s.add("feedback"); a.feedback.close();
    a.pause = .{ .open = true, .ask = .surrender }; try warm(a, 0.1); try s.add("surrender");
    a.pause = .{}; a.g.surrender[0] = .{ .left = 48, .yes = 2, .voters = 7 }; try warm(a, 0.1); try s.add("vote");
    a.g.surrender[0] = .{}; a.g.winner = 1; try warm(a, 0.1); try s.add("end");
    var f: @import("forge.zig").Forge = .{ .gpa = a.gpa, .io = a.io, .folder = null };
    f.meter.total.raw = 322; f.meter.done.raw = 140; a.sculpting = &f;
    try warm(a, 0.1); try s.add("first start");
    a.sculpting = null;
    try s.finish(topic);
}

/// Training ground driven like a player: idle, Q on the dummies, kill one, reset.
fn train(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 2, .tw = 800, .th = 450 };
    try warm(a, 0.3);
    try s.add("select");
    try a.startTraining(.warden);
    const g = a.g;
    const foe = g.heroes[1][0];
    try warm(a, 1);
    try s.add("ready");
    const hp = g.w.get(foe, .health).?.hp;
    const foe_p = g.w.get(foe, .pos).?.p;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = foe_p } });
    try warm(a, 0.5);
    try s.add("Q");
    std.debug.print("Q dealt {d:.0}, cd after {d:.1}\n", .{ hp - g.w.get(foe, .health).?.hp, g.w.get(g.player, .hero).?.cd[0] });
    g.hit(.{ .src = g.player, .dst = foe, .amount = 1e5, .dtype = .true_damage });
    try warm(a, 0.6);
    const died = !g.w.get(foe, .unit).?.alive;
    try warm(a, 2);
    std.debug.print("dummy died {}, back {}\n", .{ died, g.w.get(foe, .unit).?.alive });
    a.training.?.fight = true;
    g.teleport(g.player, foe_p.add(.{ .x = -120, .y = -60 }));
    try warm(a, 3);
    std.debug.print("cracks from dummies {d:.0}\n", .{g.w.get(g.player, .hero).?.kit.cracks});
    try s.add("fight");
    try s.finish(topic);
}

fn zoomSheet(a: *App, topic: []const u8, z: f32) !void {
    var s: Sheet = .{ .app = a, .cols = 1, .tw = 1200, .th = 675 };
    try match(a, .warden, 3, null);
    a.cam = .{ .at = u(48, 48), .locked = false, .zoom = z };
    try s.add("max zoom");
    try s.finish(topic);
}

fn smoke(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 2, .tw = 800, .th = 450 };
    try warm(a, 0.5);
    try s.add("select");
    try match(a, .warden, 240, null);
    try s.add("laning");
    try match(a, .warden, 700, null);
    try s.add("mid game");
    a.hide_ui = true;
    a.cam.locked = false;
    a.cam.at = u(14, 14);
    a.cam.zoom = 24;
    try s.add("base");
    try s.finish(topic);
}

fn tower(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 2, .tw = 800, .th = 450 };
    try sandbox(a, .warden);
    a.hide_ui = false;
    const g = a.g;
    const spot = game.map.turned(game.map.tower(1, 0));
    const reach = game.data.tower_stats.range + 65;
    const dir = Vec2.init(-1, -1).norm();
    g.teleport(g.player, spot.add(dir.mul(reach + 60)));
    g.w.get(g.player, .health).?.hp = g.w.get(g.player, .health).?.max;
    a.cam.locked = false;
    a.cam.at = spot.add(dir.mul(reach * 0.6));
    a.cam.zoom = 30;
    try warm(a, 0.6);
    try s.add("outside");
    const hp = g.w.get(g.player, .health).?.hp;
    g.teleport(g.player, spot.add(dir.mul(reach - 120)));
    try warm(a, 0.3);
    try s.add("in flight");
    try warm(a, 0.4);
    try s.add("hit");
    std.debug.print("tower dealt {d:.0}\n", .{hp - g.w.get(g.player, .health).?.hp});
    const from = g.w.get(g.player, .pos).?.p;
    g.command(g.player, .{ .blink = from.add(dir.mul(2000)) });
    try warm(a, 0.15);
    try s.add("blink");
    std.debug.print("blink moved {d:.0}\n", .{from.dist(g.w.get(g.player, .pos).?.p)});
    try s.finish(topic);
}

fn bench(a: *App) !void {
    try match(a, .warden, 780, u(53, 53));
    const V = struct { n: []const u8, x: f32, y: f32 };
    for ([_]V{ .{ .n = "mid", .x = 70, .y = 70 }, .{ .n = "blue zone", .x = 36, .y = 70 }, .{ .n = "border", .x = 14, .y = 120 } }) |v| {
        a.cam.at = .{ .x = v.x * 100, .y = v.y * 100 };
        const clock = std.Io.Clock.awake;
        for (0..60) |_| try a.frame(step, true);
        const t0 = clock.now(a.io);
        const n = 240;
        for (0..n) |_| try a.frame(step, true);
        const ms = @as(f64, @floatFromInt(t0.durationTo(clock.now(a.io)).nanoseconds)) / 1e6 / n;
        var inst: usize = 0;
        var verts: usize = 0;
        for (a.scene.skinned, 0..) |l, i| { inst += l.items.len; verts += l.items.len * a.r.heads[i].vertex_count; }
        std.debug.print("bench {s:<10} {d:.2} ms/frame, {d} instances, {d}k vertices, {d} particles, {d} decals\n", .{ v.n, ms, inst, verts / 1000, a.scene.particles.items.len, a.scene.decals.items.len });
    }
}
const pi: f32 = std.math.pi;
