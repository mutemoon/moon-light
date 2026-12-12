const std = @import("std"); const c = @import("c"); const math = @import("math"); const game = @import("sim/game.zig");
const view = @import("view.zig"); const view_state = @import("view_state.zig");
const scatter = @import("scatter.zig"); const hud_mod = @import("hud.zig"); const ui_mod = @import("ui.zig");
const rnd = @import("gfx/renderer.zig"); const vfx = @import("vfx.zig"); const zon_play = @import("vfx_zon_play.zig"); const text = @import("gfx/text.zig");
const style = @import("style.zig"); const Training = @import("training.zig").Training; const rl_duel = @import("rl_duel.zig"); const client_ui = @import("client_ui.zig"); const replay_view = @import("replay_view.zig"); const app_replay = @import("app_replay.zig");
const net_play = @import("net_play.zig"); const lan_play = @import("lan_play.zig");
const menu = @import("menu.zig"); const settings_mod = @import("settings.zig"); const ping_mod = @import("ping.zig");
const lobby_mod = @import("lobby.zig"); const online_mod = @import("online.zig"); const update_mod = @import("update.zig"); const feedback_mod = @import("feedback.zig");
const Sound = @import("audio/sound.zig").Sound; const forge = @import("forge.zig"); const keyinput = @import("keyinput.zig"); const ai_weights_mod = @import("rl/weights.zig");
const pointer = @import("pointer.zig"); const cursor_win = @import("cursor.zig"); const pointer_frame = @import("pointer_frame.zig");
const plat_mod = @import("platform.zig"); const touch_mod = @import("touch.zig"); const config = @import("config");
const Key = plat_mod.Key; const Vec2 = math.Vec2; const Game = game.Game; const map = game.map;

const Input = struct {
    keys: keyinput.Keys = .{},
    click: bool = false,
    rclick: bool = false,
    scroll: f32 = 0,
    chars: [32]u21 = undefined,
    chars_n: usize = 0,

    fn endFrame(in: *Input) void { in.keys.endFrame(); in.click = false; in.rclick = false; in.scroll = 0; in.chars_n = 0; }
    fn down(in: *const Input, k: c_int) bool { return in.keys.held[@intCast(k)]; }
    fn hit(in: *const Input, k: c_int) bool { return in.keys.pressed[@intCast(k)]; }
};

var input: Input = .{};
var resized = false;

fn onKey(_: ?*anyopaque, key: c_int, _: c_int, action: c_int, _: c_int) callconv(.c) void {
    const ctrl = input.down(Key.left_ctrl) or input.down(Key.left_super);
    if (action == 1) input.keys.event(key, .press, ctrl) else if (action == 0) input.keys.event(key, .release, ctrl) else if (action == 2 and key == Key.backspace) input.keys.repeatHit(key);
}
fn onChar(_: ?*anyopaque, cp: c_uint) callconv(.c) void {
    if (input.chars_n < input.chars.len and cp <= 0x10FFFF) { input.chars[input.chars_n] = @intCast(cp); input.chars_n += 1; }
}
fn onMouse(_: ?*anyopaque, button: c_int, action: c_int, _: c_int) callconv(.c) void {
    if (action == 1) { if (button == 0) input.click = true; if (button == 1) input.rclick = true; }
}
fn onScroll(_: ?*anyopaque, _: f64, y: f64) callconv(.c) void { input.scroll += @floatCast(y); }
fn onResize(_: ?*anyopaque, _: c_int, _: c_int) callconv(.c) void { resized = true; }
fn onError(code: c_int, msg: [*c]const u8) callconv(.c) void { std.debug.print("glfw {d}: {s}\n", .{ code, std.mem.span(msg) }); }

var aim_sent: math.Vec2 = .{}; var map_drag = false;
pub const App = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    plat: *plat_mod.Platform,
    touch: touch_mod.Touch = .{},
    r: *rnd.Renderer,
    style: rnd.StyleUniform = rnd.defaultStyle(),
    font: text.Font,
    scene: rnd.Scene = .{},
    ui: ui_mod.Ui = undefined,
    g: *Game,
    hud: hud_mod.Hud = .{ .shop_open = false, .scoreboard = false },
    fx: *vfx.Vfx,
    snd: Sound = .{},
    cam: view.Camera = .{},
    seed: u64,
    side: u8 = 0,
    selecting: bool,
    autoplay: bool = false,
    acc: f32 = 0, time_scale: f32 = 1,
    time: f32 = 0,
    frame_no: u64 = 0,
    attack_mode: bool = false,
    pointer: pointer.State = .{},
    pointer_kind: pointer.Kind = .arrow,
    fake_mouse: ?Vec2 = null,
    client: client_ui.State = .{},
    script: ?[]const u8 = null,
    hold_board: bool = false,
    stage: ?view.Stage = null,
    hide_ui: bool = false,
    training: ?Training = null,
    duel: ?*rl_duel.Duel = null,
    ai_weights: ?*ai_weights_mod.Store = null,
    replay: ?*replay_view.Viewer = null,
    replays: replay_view.Browser = .{},
    net: ?*net_play.NetPlay = null,
    ident: u64 = 1,
    notice: []const u8 = "",
    hosted: ?*lan_play.Hosted = null,
    scan: ?lan_play.Scan = null,
    online: ?*online_mod.Online = null,
    lobby: lobby_mod.Screen = .{},
    lobby_open: bool = false,
    typing: bool = false,
    updater: ?*update_mod.Updater = null,
    sculpting: ?*forge.Forge = null,
    pause: menu.Pause = .{},
    settings: settings_mod.Panel = .{}, feedback: feedback_mod.Panel = .{},
    pings: ping_mod.System = .{},
    voting: bool = false, copied: f32 = 0, next_rooms: f32 = 0,
    in_match: online_mod.Id = .{},

    pub fn init(gpa: std.mem.Allocator, io: std.Io, opt: struct { validate: bool = false, hidden: bool = false, no_retina: bool = false, seed: u64 = 1, hero: ?game.data.HeroKind = null, autoplay: bool = false, env: ?*const std.process.Environ.Map = null, metal_layer: ?*anyopaque = null, fb_w: u32 = 1280, fb_h: u32 = 720, bundle_path: []const u8 = "", cache_path: []const u8 = "" }) !*App {
        const plat = try gpa.create(plat_mod.Platform);
        errdefer gpa.destroy(plat);
        plat.* = .{ .handle = opt.metal_layer, .fb_w = opt.fb_w, .fb_h = opt.fb_h, .bundle_path = opt.bundle_path, .cache_path = opt.cache_path };
        if (!plat_mod.is_ios) {
            _ = c.glfwSetErrorCallback(onError);
            if (c.glfwInit() == 0) return error.GlfwInit;
            c.glfwWindowHint(c.GLFW_CLIENT_API, c.GLFW_NO_API);
            if (opt.hidden) c.glfwWindowHint(c.GLFW_VISIBLE, c.GLFW_FALSE);
            if (!plat_mod.is_windows) if (opt.no_retina) c.glfwWindowHint(c.GLFW_COCOA_RETINA_FRAMEBUFFER, c.GLFW_FALSE);
            const window = c.glfwCreateWindow(1280, 720, "月光", null, null) orelse return error.Window;
            plat.handle = window; plat.setTextInput(false);
            _ = c.glfwSetKeyCallback(window, @ptrCast(&onKey)); _ = c.glfwSetCursorEnterCallback(window, cursor_win.onChange);
            _ = c.glfwSetWindowFocusCallback(window, cursor_win.onChange); cursor_win.sync(window);
            _ = c.glfwSetCharCallback(window, @ptrCast(&onChar)); _ = c.glfwSetMouseButtonCallback(window, @ptrCast(&onMouse));
            _ = c.glfwSetScrollCallback(window, @ptrCast(&onScroll)); _ = c.glfwSetFramebufferSizeCallback(window, @ptrCast(&onResize));
        }
        const ground = try view.groundMask(gpa);
        try scatter.build(gpa);
        defer gpa.free(ground);
        const a = try gpa.create(App);
        a.* = .{
            .gpa = gpa, .io = io, .plat = plat,
            .r = try rnd.Renderer.init(gpa, io, plat, ground, view.ground_w, view.ground_h, opt.validate),
            .font = try text.Font.init(gpa),
            .g = try Game.create(gpa, .{ .seed = opt.seed, .player = opt.hero orelse .warden, .autoplay = opt.autoplay or opt.hero == null }),
            .fx = try gpa.create(vfx.Vfx),
            .seed = opt.seed, .selecting = opt.hero == null, .autoplay = opt.autoplay,
        };
        if (config.forge) {
            if (opt.env == null and opt.cache_path.len == 0) return error.NoEnvironment;
            a.sculpting = try forge.Forge.start(gpa, io, opt.env, opt.cache_path);
        } else {
            const b = try forge.built(gpa, io, opt.bundle_path);
            defer b.free(gpa);
            try a.r.setMeshes(b.meshes, b.land);
        }
        a.fx.* = .{};
        zon_play.initGlobal(gpa, io, opt.bundle_path);
        a.settings.cfg = if (opt.hidden) .{} else settings_mod.Config.load(io, gpa);
        a.cam.zoom = a.settings.cfg.cam_zoom;
        a.ui = .{ .gpa = gpa, .s = &a.scene, .font = &a.font };
        a.cam.at = if (a.selecting) .{ .x = 7000, .y = 7000 } else a.g.w.get(a.g.player, .pos).?.p;
        return a;
    }

    pub fn deinit(a: *App) void {
        a.settings.flushSave(a.io);
        a.snd.deinit(a.gpa);
        if (a.online) |o| o.finish();
        if (a.sculpting) |f| f.finish();
        if (a.updater) |u| u.finish();
        if (a.hosted) |h| h.finish();
        if (a.scan) |*s| s.deinit();
        if (a.net) |n| n.deinit();
        app_replay.stop(a); rl_duel.stop(a);
        if (a.ai_weights) |w| w.finish();
        a.replays.deinit();
        a.g.destroy();
        zon_play.deinitGlobal();
        a.gpa.destroy(a.fx);
        scatter.deinit(a.gpa);
        a.scene.deinit(a.gpa);
        a.font.deinit();
        a.r.deinit();
        if (!plat_mod.is_ios) {
            const w = a.plat.glfwWindow();
            a.plat.detachTextInput();
            cursor_win.deinit();
            c.glfwDestroyWindow(w);
            c.glfwTerminate();
        }
        a.gpa.destroy(a.plat);
        a.gpa.destroy(a);
    }

    pub fn newGame(a: *App, opt: game.Options) !void {
        const next = try Game.create(a.gpa, opt);
        view_state.side = opt.side; a.g.destroy(); a.g = next;
        a.fx.reset(); a.snd.reset(); a.pings.reset();
        a.hud = .{ .shop_open = false, .scoreboard = false };
        a.cam.pitch = 0.98; a.cam.zoom = a.settings.cfg.cam_zoom; a.cam.up0 = 0; a.cam.yaw = 0; a.cam.roll = 0; a.cam.fov = 0.72; a.time_scale = 1; a.acc = 0;
    }

    pub const watch = app_replay.watch; pub const startDuel = rl_duel.start; pub const startLocalDuel = rl_duel.startLocal; pub const startLocalDuelCfg = rl_duel.startLocalCfg;

    pub fn startTraining(a: *App, k: game.data.HeroKind) !void {
        try a.newGame(.{ .seed = a.seed, .player = k, .sandbox = true });
        a.training = .{};
        a.training.?.start(a.g);
        a.g.events.clearRetainingCapacity();
        a.enter();
    }
    pub fn join(a: *App, invite: []const u8) void {
        const inv = net_play.parseInvite(invite) catch {
            const code = std.mem.trim(u8, invite, " \t\r\n");
            if (a.scan) |*s| for (s.rooms[0..s.n]) |*r| if (r.same_version and std.mem.eql(u8, r.code[0..r.code_len], code)) return a.joinAt(.{ .addr = r.at, .entry = .{ .code = r.code[0..r.code_len] } });
            a.notice = "剪贴板里没有邀请码";
            const o = a.online orelse return;
            if (lobby_mod.Screen.codeIn(code) == null) return;
            a.notice = "";
            a.lobby_open = true;
            o.view(&a.lobby.v);
            if (a.lobby.v.state == .live) _ = a.lobby.pasteCode(o, code);
            return;
        };
        a.joinAt(inv);
    }
    fn joinAt(a: *App, invite: net_play.Invite) void {
        if (!a.mayGoOnline()) return;
        a.net = net_play.NetPlay.init(a.gpa, a.io, invite, a.ident) catch {
            a.notice = "无法打开网络";
            return;
        };
        a.notice = "";
    }
    fn lanRooms(a: *App, out: *[16]client_ui.LanRoomInfo) []const client_ui.LanRoomInfo {
        if (a.script != null) return &.{};
        if (a.scan == null) a.scan = lan_play.Scan.init(a.io) catch return &.{};
        const s = &a.scan.?;
        s.update(a.time);
        const n = @min(s.n, out.len);
        for (s.rooms[0..n], 0..) |r, i| out[i] = .{ .humans = r.humans, .same_version = r.same_version };
        return out[0..n];
    }
    pub fn hostLan(a: *App) void {
        a.hosted = lan_play.Hosted.start(a.gpa, a.io) catch {
            a.notice = "无法开房间";
            return;
        };
        a.joinAt(.{ .addr = .{ .ip4 = .loopback(@import("net/lan.zig").port) }, .entry = .{ .code = &a.hosted.?.code } });
    }
    fn mayGoOnline(a: *App) bool {
        const u = a.updater orelse return true;
        if (u.state.load(.acquire) == .current) return true;
        a.notice = "正在确认版本，连上更新服务器后才能联机";
        return false;
    }
    pub fn injectChar(cp: u21) void {
        if (input.chars_n < input.chars.len and cp <= 0x10FFFF) {
            input.chars[input.chars_n] = cp;
            input.chars_n += 1;
        }
    }
    pub fn injectBackspace() void {
        input.keys.repeatHit(Key.backspace);
    }
    pub fn onTouch(a: *App, id: u64, phase: touch_mod.Phase, px: f32, py: f32) void {
        const k = if (a.ui.k > 0) a.ui.k else 1;
        const in_match = !a.selecting and !a.pause.open and !a.hud.shop_open and !a.hud.scoreboard and a.g.winner == null;
        a.touch.event(id, phase, px / k, py / k, &a.ui, in_match);
    }
    fn textInput(a: *App, on: bool) void { if (on == a.typing) return; a.typing = on; a.plat.setTextInput(on); }
    fn clearTextFocus(a: *App) void { a.client.hero_picker.focused = false; a.client.draft.picker.focused = false; a.lobby.focus = null; a.textInput(false); }
    fn wantsTextInput(a: *App) bool {
        return keyinput.wantsTextInput(.{
            .settings_open = a.settings.open, .selecting = a.selecting, .hide_ui = a.hide_ui,
            .stage_open = a.stage != null, .net_open = a.net != null, .feedback_open = a.feedback.open,
            .pause_open = a.pause.open, .training_focus = if (a.training) |*tr| tr.picker.drawer_open and tr.picker.focused else false,
            .lobby_focus = a.client.page == .lobby and a.online != null and a.lobby.focus != null,
            .picker_focus = if (a.client.activePicker()) |pk| pk.focused else false,
        });
    }
    fn makeTyping(a: *App) lobby_mod.Typing {
        const ctrl = input.down(Key.left_ctrl) or input.down(Key.left_super);
        var t: lobby_mod.Typing = .{ .chars = input.chars, .n = input.chars_n, .backspace = input.hit(Key.backspace), .tab = input.hit(Key.tab), .enter = input.hit(Key.enter) };
        if (ctrl) t.n = 0;
        if (ctrl and input.hit(Key.v)) if (a.plat.clipboardGet()) |p| { t.paste = p; };
        return t;
    }
    fn fbCtx(a: *const App, mode: []const u8) feedback_mod.Context {
        if (a.selecting) return .{ .build = config.build, .mode = mode };
        const hk = if (a.g.w.get(a.g.player, .hero)) |h| game.data.hero(h.kind).name else "";
        return .{ .build = config.build, .mode = mode, .hero = hk, .match_s = @intFromFloat(@max(0, a.g.time)) };
    }
    fn enterMatch(a: *App) void {
        const o = a.online orelse return;
        o.view(&a.lobby.v);
        const l = &a.lobby.v.lobby;
        if (l.invite.len == 0) return;
        const invite = net_play.parseInvite(l.invite.str()) catch {
            a.notice = "服务器给的入场券看不懂，请更新客户端";
            return;
        };
        a.in_match = l.match; a.lobby_open = false; a.clearTextFocus();
        a.joinAt(invite);
    }
    fn followLobby(a: *App) !void {
        const o = a.online orelse return;
        o.view(&a.lobby.v);
        const l = &a.lobby.v.lobby;
        if (a.net == null) {
            if (a.selecting and a.lobby.v.state == .live and a.time >= a.next_rooms) {
                a.next_rooms = a.time + 3;
                o.poll("rooms", .{});
            }
            if (a.lobby_open and l.invite.len > 0 and !l.match.is(a.in_match.str())) a.enterMatch();
            return;
        }
        if (a.in_match.len == 0 or a.g.winner != null) return;
        if (l.result) |r| if (r.match.is(a.in_match.str())) {
            try a.leaveNet();
            a.lobby_open = true;
        };
    }
    pub fn leaveNet(a: *App) !void {
        if (a.net) |n| n.deinit();
        a.net = null;
        if (a.in_match.len > 0) a.lobby_open = true;
        if (a.hosted) |h| h.finish();
        a.hosted = null;
        a.pause = .{};
        try a.newGame(.{ .seed = a.seed, .autoplay = true });
        a.selecting = true; a.client.page = .home; a.clearTextFocus();
    }
    pub fn leave(a: *App) !void {
        a.pause = .{};
        a.training = null;
        app_replay.stop(a); rl_duel.stop(a);
        if (a.ai_weights) |w| w.finish();
        if (a.net != null) return a.leaveNet();
        a.seed +%= 1;
        try a.newGame(.{ .seed = a.seed, .autoplay = true });
        a.selecting = true; a.client.page = .home; a.clearTextFocus();
    }
    fn copy(a: *App, words: []const u8) void {
        a.plat.clipboardSet(words);
    }
    fn matchKind(a: *const App) menu.Pause.Kind {
        if (a.replay != null) return .replay;
        if (a.training != null or a.duel != null) return .training;
        if (a.net == null) return .alone;
        if (a.hosted != null) return .lan_host;
        return if (a.in_match.len > 0) .arranged else .guest;
    }
    fn matchPanels(a: *App, ui: *ui_mod.Ui, dt: f32) !void {
        a.copied = @max(0, a.copied - dt);
        const g = a.g;
        a.pause.corner(ui);
        if (a.hosted) |h| if (!h.gate.started.load(.acquire)) switch (menu.lanRoom(ui, &h.code, h.gate.taken.load(.acquire), h.gate.bots.load(.monotonic), a.copied > 0)) {
            .none => {},
            .copy => {
                a.copy(&h.code);
                a.copied = 2;
            },
            .bots => |b| h.gate.bots.store(b, .monotonic),
            .start => h.gate.begin.store(true, .release),
        };
        const open = g.surrender[view_state.side].left > 0;
        if (a.voting and !open and g.winner == null) a.hud.say("投降没有通过", .{});
        a.voting = open;
        if (a.replay == null) if (menu.vote(ui, g, view_state.side)) |yes| g.command(g.player, .{ .surrender = yes });
        if (g.winner != null and !a.pause.open and (menu.endButton(ui, a.in_match.len > 0) or input.hit(Key.enter))) return a.leave();
        switch (a.pause.draw(ui, a.matchKind(), g, view_state.side)) {
            .none => {},
            .settings => { a.pause.open = false; a.settings.open = true; },
            .feedback => { a.pause.open = false; a.feedback.toggle(); },
            .surrender => g.command(g.player, .{ .surrender = true }),
            .leave => return a.leave(),
        }
        a.settings.draw(ui, a.io, &a.snd, &input.keys.pressed);
        if (a.feedback.open) { const t = a.makeTyping(); a.feedback.draw(ui, a.io, a.online, &t, a.fbCtx("match"), dt); }
    }
    fn mirrorGame(a: *App) anyerror!*Game {
        const n = a.net.?;
        a.training = null;
        try a.newGame(.{ .sandbox = true, .side = n.client.seat / game.team_size });
        a.g.remote = .{ .ctx = n, .send = net_play.NetPlay.send };
        a.side = n.client.seat / game.team_size;
        a.cam.at = game.Game.spawnPoint(a.side, 2);
        a.cam.locked = true; map_drag = false;
        a.selecting = false; a.ui.captured = true; a.clearTextFocus();
        return a.g;
    }

    fn enter(a: *App) void {
        a.selecting = false; a.cam.locked = true; map_drag = false;
        a.cam.at = a.g.w.get(a.g.player, .pos).?.p;
        a.cam.lift = @max(view.gy(a.cam.at.mul(1.0 / game.map.unit_per_m)), game.map.terrain.water_level);
        a.ui.captured = true; a.clearTextFocus();
    }

    pub fn frame(a: *App, dt: f32, draw: bool) !void {
        const sim_dt = dt * a.time_scale;
        a.time += sim_dt; a.settings.tickSave(a.io, dt);
        const time = a.time;
        const r = a.r;
        const ui = &a.ui;
        const cam = &a.cam;
        const fx = a.fx;
        const hud = &a.hud;
        const fb = a.plat.framebufferSize();
        const fw = fb.w;
        const fh = fb.h;
        if (fw == 0 or fh == 0) {
            if (a.net) |n| n.pump();
            a.plat.waitEvents();
            return;
        }
        if (resized) {
            r.needs_resize = true;
            resized = false;
        }
        const ws = a.plat.windowSize(); const cp = a.plat.cursorPos();
        ui.k = @as(f32, @floatFromInt(fh)) / 720; ui.h = 720; ui.w = @as(f32, @floatFromInt(fw)) / ui.k;
        ui.safe_top = a.plat.safe_insets[0] / ui.k; ui.safe_left = a.plat.safe_insets[1] / ui.k;
        ui.safe_right = a.plat.safe_insets[3] / ui.k; ui.safe_bottom = a.plat.safe_insets[2] / ui.k;
        ui.mx = @as(f32, @floatCast(cp.x)) / @as(f32, @floatFromInt(ws.w)) * ui.w;
        ui.my = @as(f32, @floatCast(cp.y)) / @as(f32, @floatFromInt(ws.h)) * ui.h;
        if (plat_mod.is_ios) {
            if (a.touch.pending_tap) |tp| {
                ui.mx = tp.x;
                ui.my = tp.y;
                ui.clicked = true;
                a.touch.pending_tap = null;
            } else ui.clicked = false;
            ui.rclicked = false;
        } else {
            if (a.script) |sc| try plat_mod.playScript(sc, a.frame_no, &a.fake_mouse, &onKey, &onMouse);
            if (a.fake_mouse) |m| {
                ui.mx = m.x;
                ui.my = m.y;
            }
            ui.clicked = input.click;
            ui.rclicked = input.rclick;
        }
        if (a.sculpting) |f| if (f.state.load(.acquire) == .done) {
            const b = f.result.?;
            try a.r.setMeshes(b.meshes, b.land);
            f.finish();
            a.sculpting = null;
        };
        const gated = a.sculpting != null or if (a.updater) |u| switch (u.state.load(.acquire)) {
            .fetching, .installing, .ready, .failed => true,
            else => false,
        } else false;
        if (gated) {
            ui.clicked = false;
            ui.rclicked = false;
            input.endFrame();
        }
        const over_ui = ui.captured or hud_mod.Hud.mapPick(ui) != null;

        try a.followLobby();
        const paused = a.pause.open or a.feedback.open;
        if (a.duel) |d| { rl_duel.pollWeights(a, d); if (!paused) rl_duel.update(d, dt, input.hit(Key.space) or input.rclick); }
        const duel_paused = if (a.duel) |d| rl_duel.isPaused(d) else false;
        if (a.training) |*t| if (!a.selecting and !paused) t.update(a.g, sim_dt);
        a.acc += sim_dt;
        if (a.net) |n| n.pump();
        if (a.replay) |v| a.acc = v.advance(a.g, if (paused) 0 else sim_dt) else while (a.acc >= game.dt) : (a.acc -= game.dt) {
            if (a.net) |n| try n.client.advance(a, mirrorGame) else if (!paused and !duel_paused) { a.g.tick(); if (a.duel) |d| rl_duel.onTick(d, a.g, a.io); }
        }
        const alpha = a.acc / game.dt;
        var g = a.g;

        cam.update(ui.w / ui.h);
        const cursor = cam.pick(ui.mx, ui.my, ui.w, ui.h);
        zon_play.pollHotReload(dt);
        if (a.duel) |d| rl_duel.consumeEvents(d, g);
        fx.consume(g);
        if (a.selecting) a.snd.lobby(dt) else a.snd.match(g, .{ .at = cam.at, .side = view_state.side }, sim_dt);
        if (!a.selecting) hud.consume(g);
        if (!a.selecting and input.hit(Key.escape)) {
            const train_modal = if (a.training) |*tr| tr.picker.drawer_open or tr.picker.focused else false;
            if (a.feedback.open) {
                a.feedback.close();
            } else if (train_modal) {
            } else if (a.duel != null and a.duel.?.drawer_open) {
                a.duel.?.drawer_open = false;
            } else if (a.settings.open) { a.settings.open = false; a.settings.listening = null; } else if (a.pings.wheel_open) a.pings.wheel_open = false else if (hud.shop_open) hud.shop_open = false else if (a.attack_mode) a.attack_mode = false else a.pause.toggle();
        }
        const watching = a.replay != null;
        const train_ui_busy = (if (a.training) |*tr| tr.picker.drawer_open or tr.picker.focused else false) or duel_paused;
        if (a.selecting or paused or a.settings.open or !a.plat.mouseDownLeft()) map_drag = false;
        if (!a.selecting) a.pings.tick(sim_dt);
        if (!a.selecting and !paused and !a.settings.open and !train_ui_busy) {
            const p = g.player;
            const cfg = &a.settings.cfg;
            const mini = hud_mod.Hud.mapPick(ui);
            if (input.hit(cfg.keyOf(.shop)) and !watching and !hud.duel_mode) hud.shop_open = !hud.shop_open;
            if (input.hit(cfg.keyOf(.cam_lock))) cam.locked = !cam.locked;
            if (input.hit('M')) hud.say("音量 {d:.0}%", .{a.snd.cycleVolume() * 100});
            hud.scoreboard = input.down(Key.tab) or a.hold_board;
            if (a.replay) |v| app_replay.keys(a, v, &input.keys.pressed) else for (cfg.keys[0..4], 0..) |k, i| switch (keyinput.skillAction(&input.keys, k)) {
                .none => {},
                .level => g.command(p, .{ .level = @intCast(i) }),
                .cast => {
                    const h = g.w.get(p, .hero).?;
                    if (!game.abilities.ready(h, @intCast(i)) and !game.kits.ash.busy(h)) a.snd.ui(.ui_deny);
                    g.command(p, .{ .cast = .{ .slot = @intCast(i), .at = cursor } });
                },
            };
            if (!watching) if (g.w.get(p, .hero)) |h| if (((h.kind == .ash and h.kit.ash.phase == .vault and h.kit.ash.t > 0) or (h.kind == .camille and h.kit.camille.e_wall_t > 0) or h.kit.dyn.channel.active or h.cast.slot < 4) and cursor.dist(aim_sent) > 30) {
                aim_sent = cursor;
                g.command(p, .{ .aim = cursor });
            };
            if (input.hit(cfg.keyOf(.atk_move))) a.attack_mode = !watching;
            if (input.hit(cfg.keyOf(.stop))) g.command(p, .stop);
            if (input.hit(cfg.keyOf(.blink))) g.command(p, .{ .blink = cursor });
            if (input.hit(cfg.keyOf(.ward)) and !watching) g.command(p, .{ .place_ward = cursor });
            if (input.hit(cfg.keyOf(.recall))) g.command(p, .recall);
            if (!watching and (input.hit(cfg.keyOf(.ping)) or (input.down(Key.left_alt) and input.click))) a.pings.openWheel(ui.mx, ui.my, mini orelse cursor);
            if (!watching) for (cfg.item_keys, 0..) |ik, i| if (input.hit(ik)) g.command(p, .{ .use_item = @intCast(i) });
            if (mini != null and input.click and !ui.captured) map_drag = true;
            if (watching) {
                if (mini) |m| if (map_drag) { cam.locked = false; cam.at = m; };
            } else if (plat_mod.is_ios) {
                if (!hud.shop_open and !hud.scoreboard and g.winner == null and !a.pause.open) a.touch.applyMatch(g, cam, ui, dt);
            } else {
                if (input.click and mini == null and !over_ui and a.attack_mode) {
                    a.attack_mode = false;
                    const t = pointer_frame.hoverTarget(g, cursor);
                    g.command(p, if (!t.isNone()) .{ .attack = t } else .{ .attack_move = cursor });
                    g.fx(cursor, .{ .kind = .ring, .dur = 0.3, .radius = 80, .color = style.ui.bad });
                } else if (input.click and mini == null and !over_ui and cursor.dist(view.merchantPos(view_state.side)) < 220) a.hud.shop_open = !a.hud.shop_open;
                if (mini) |m| {
                    if (map_drag) {
                        cam.locked = false;
                        cam.at = m;
                    }
                    if (input.rclick) g.command(p, .{ .move = m });
                } else if (input.rclick and !over_ui) {
                    a.attack_mode = false;
                    const t = pointer_frame.hoverTarget(g, cursor);
                    if (!t.isNone()) {
                        g.command(p, .{ .attack = t });
                    } else {
                        g.command(p, .{ .move = cursor });
                        g.fx(cursor, .{ .kind = .ring, .dur = 0.3, .radius = 70, .color = style.ui.good });
                        a.pointer.splash(ui.mx, ui.my);
                    }
                }
            }
            if (input.scroll != 0 and !over_ui) {
                const step = std.math.clamp(input.scroll, -2.0, 2.0) * 0.6;
                cam.zoom = std.math.clamp(cam.zoom - step, view.Camera.zoom_min, view.Camera.zoom_max);
                a.settings.setZoom(cam.zoom);
            }
            if (cam.locked or (!watching and input.down(Key.space))) {
                const ps = g.w.get(g.player, .pos).?;
                cam.at = cam.at.lerp(ps.prev.lerp(ps.p, alpha), 1 - @exp(-dt * 14));
                if (cam.at.dist(ps.p) > 2000) cam.at = ps.p;
            } else if (!plat_mod.is_ios and a.plat.isFocused()) {
                const sp = dt * cam.zoom * 1.3 * a.settings.cfg.cam_speed * game.map.unit_per_m * view.turnSign();
                if (ui.mx <= 3) cam.at.x -= sp;
                if (ui.mx >= ui.w - 3) cam.at.x += sp;
                if (ui.my <= 3) cam.at.y += sp;
                if (ui.my >= ui.h - 3) cam.at.y -= sp;
            }
        }
        const sh = fx.shake * fx.shake * 0.45;
        cam.shake = .{ .x = sh * @sin(time * 71), .y = sh * @sin(time * 83 + 1.7) };
        cam.lift += (@max(view.gy(cam.at.mul(1.0 / game.map.unit_per_m)), game.map.terrain.water_level) - cam.lift) * (1 - @exp(-dt * 6));
        cam.update(ui.w / ui.h);

        const scene = &a.scene;
        scene.clear();
        ui.captured = false;
        ui.hot = null;
        ui.pressed = false;
        const b: view.Builder = .{ .gpa = a.gpa, .s = scene };
        var hover_t: game.Entity = .none;
        if (a.selecting) {
            if (a.lobby_open and a.client.page != .lobby) a.client.page = .lobby;
            if (a.replays.modal_open and a.client.page != .replays) a.client.page = .replays;
            if (a.stage) |st| {
                cam.studio(ui.w / ui.h, st);
                view.single(b, st, time);
            } else {
                a.client.tick(dt);
                a.client.renderBackdrop(g, b, cam, fx, alpha, time, dt, ui.w / ui.h, a.side);
            }
        } else view.build(g, b, cam, fx, alpha, time, sim_dt);
        if (!a.selecting) {
            const pp = g.w.get(g.player, .pos).?;
            const pos = pp.prev.lerp(pp.p, alpha);
            if (a.attack_mode and !cam.cinematic) b.ring(pos, g.w.get(g.player, .stats).?.range + 0.65, 0.1, style.ui.physical, 0.7);
            hover_t = if (cam.cinematic) .none else pointer_frame.hoverTarget(g, cursor);
            if (!hover_t.isNone()) b.ring(g.w.get(hover_t, .pos).?.p.mul(1.0 / map.unit_per_m), g.w.get(hover_t, .unit).?.radius / map.unit_per_m + 0.35, 0.12, style.ui.bad, 0.9);
            if (!a.hide_ui) {
                hud.side = view_state.side;
                hud.duel_mode = a.duel != null;
                a.pings.drawWorld(b);
                hud.draw(ui, g, cam, alpha, dt);
                a.pings.drawUi(ui, cam, hud_mod.Hud.mapRect(ui), view_state.side, &a.snd);
                if (plat_mod.is_ios and !hud.shop_open and !hud.scoreboard and g.winner == null and !a.pause.open and (a.duel == null or (!a.duel.?.isPaused() and !a.duel.?.round_over))) a.touch.drawOverlay(ui, g, &hud.shop_open, cam);
                if (!a.feedback.open) if (a.training) |*tr| if (tr.panel(ui, g, &input.keys.pressed, input.chars[0..input.chars_n], input.hit(Key.backspace), input.hit(Key.escape), input.scroll)) |ch| tr.applyChoice(g, &a.fx.anims, &a.hud.store, ch);
                if (a.duel) |d| switch (rl_duel.panel(d, a, ui, &input.keys.pressed, !a.pause.open and !a.settings.open and !a.feedback.open)) {
                    .none => {},
                    .to_setup => { try a.leave(); a.client.page = .duel; g = a.g; },
                    .to_home => { try a.leave(); g = a.g; },
                };
                if (a.replay) |v| app_replay.panel(a, v, input.scroll);
            }
        } else if (a.stage == null and a.net == null) {
            g.events.clearRetainingCapacity();
            if (input.hit(Key.escape)) {
                if (a.feedback.open) a.feedback.close() else if (a.settings.open) { a.settings.open = false; a.settings.listening = null; } else if (a.client.page == .duel) { a.client.page = .home; }
            }
            if (a.client.page == .lobby and a.online != null and !a.settings.open) {
                const empty_t: lobby_mod.Typing = .{};
                const typing = if (a.feedback.open) empty_t else a.makeTyping();
                switch (a.lobby.draw(ui, a.online.?, &typing, dt)) {
                    .none => {},
                    .close => { a.lobby_open = false; a.client.page = .home; },
                    .enter_match => a.enterMatch(),
                    .copy => a.copy(a.lobby.code.str()),
                    .paste => if (a.plat.clipboardGet()) |p| { _ = a.lobby.pasteCode(a.online.?, p); },
                    .website => online_mod.openSite(a.io, a.online.?.base),
                }
                if (input.hit(Key.escape) and !a.feedback.open) { a.lobby_open = false; a.client.page = .home; a.lobby.focus = null; }
            } else {
                const modal = a.settings.open or a.feedback.open;
                if (!modal) if (a.client.activePicker()) |pk| pk.handleTyping(input.chars[0..input.chars_n], input.hit(Key.backspace), input.hit(Key.escape));
                var lan_buf: [16]client_ui.LanRoomInfo = undefined;
                const lan_slice = if (a.client.page == .home and a.client.lan_open) a.lanRooms(&lan_buf) else &.{};
                const l_rooms = if (a.online != null and a.lobby.v.state == .live) @as(?usize, a.lobby.v.rooms_n) else null;
                switch (a.client.draw(ui, &a.side, input.scroll, a.plat.mouseDownLeft(), a.online != null, l_rooms, lan_slice, a.notice, a.settings.open, a.feedback.open, if (a.ai_weights) |w| w.snapshot() else null)) {
                    .none => {},
                    .launch_match => |m| { try a.newGame(.{ .seed = a.seed, .player = m.roster[m.side][0].hero, .side = m.side, .autoplay = a.autoplay, .roster = m.roster }); g = a.g; a.training = null; a.enter(); },
                    .start_training => |k| { try a.startTraining(k); g = a.g; },
                    .start_duel => |cfg| { try a.startLocalDuelCfg(cfg); g = a.g; },
                    .recheck_ai => if (a.ai_weights) |w| w.recheck(),
                    .host_lan => a.hostLan(),
                    .join_clipboard => a.join(a.plat.clipboardGet() orelse ""),
                    .join_lan_idx => |idx| if (a.scan) |*sc| if (idx < sc.n) a.joinAt(.{ .addr = sc.rooms[idx].at, .entry = .{ .code = sc.rooms[idx].code[0..sc.rooms[idx].code_len] } }),
                    .open_replays => app_replay.openList(a),
                    .toggle_settings => { a.feedback.close(); a.settings.open = !a.settings.open; a.settings.listening = null; },
                    .toggle_feedback => { a.settings.open = false; a.settings.listening = null; a.feedback.toggle(); },
                }
                if (a.client.page == .lobby and a.online != null) a.lobby_open = true;
                if (a.client.page != .replays) a.replays.modal_open = false;
                if (a.client.page == .replays and !modal) switch (a.replays.drawModal(ui, input.scroll)) {
                    .open => |p| { a.replays.modal_open = false; try app_replay.watch(a, p); g = a.g; },
                    .refresh => a.replays.refresh(a.io, null),
                    .close => { a.replays.modal_open = false; a.client.page = .home; },
                    .none, .prev, .next => if (input.hit(Key.escape)) { a.replays.modal_open = false; a.client.page = .home; },
                };
                a.settings.draw(ui, a.io, &a.snd, &input.keys.pressed);
            }
            if (a.feedback.open) { const t = a.makeTyping(); a.feedback.draw(ui, a.io, a.online, &t, a.fbCtx(@tagName(a.client.page)), dt); }
        }
        if (a.net) |n| if (n.client.state == .wrong_version) if (a.updater) |u| u.recheck();
        if (a.sculpting) |f| menu.forgeGate(ui, f.progress(), f.state.load(.acquire) == .failed);
        if (a.ai_weights) |w| w.hold.store(a.net != null, .release);
        if (a.updater) |u| {
            u.hold.store(a.net != null and a.net.?.client.state != .wrong_version, .release);
            if (!a.hide_ui) menu.updateGate(ui, u);
        }
        a.snd.interface(ui.pressed, if (ui.hot) |h| .{ h.x, h.y } else null, hud.shop_open);
        if (a.net) |n| if (!a.hide_ui) {
            var line: [64]u8 = undefined;
            if (a.hosted == null or a.hosted.?.gate.started.load(.acquire)) if (a.g.winner == null) if (n.status(&line)) |x| menu.status(ui, x);
            if (a.selecting) {
                if (menu.button(ui, .{ .x = ui.w / 2 - 60, .y = 140, .w = 120, .h = 34 }, "取消", true)) try a.leaveNet();
            } else menu.latency(ui, n.client.rtt);
        };
        if (!a.selecting and !a.hide_ui and a.stage == null) try a.matchPanels(ui, dt);
        a.textInput(a.wantsTextInput());
        g = a.g;
        const um = 1.0 / game.map.unit_per_m;
        const ts = view.turnSign();
        const studio_view = a.selecting and (a.stage != null or a.client.isStudioPage());
        const focus = if (studio_view) Vec2.init(view.Camera.stage.x, -view.Camera.stage.z) else if (cam.cinematic) cam.at.mul(um) else Vec2.init(cam.at.x * um, cam.at.y * um + cam.zoom * 0.12 * ts);
        const sun = if (studio_view) math.Vec3.init(-0.5, 0.75, 0.75).norm() else math.Vec3.init(style.sun_dir[0] * ts, style.sun_dir[1], style.sun_dir[2] * ts).norm();
        const center = math.Vec3.init(focus.x, 0, -focus.y);
        const extent = if (studio_view) 7.5 else if (cam.cinematic) @max(cam.zoom * 1.4, 14.0) else cam.zoom * 1.35;
        const s_depth = @max(120.0, extent * 1.45);
        const php = g.w.get(g.player, .health).?;
        const low = if (php.hp <= 0) 0 else std.math.clamp(0.3 - php.hp / php.max, 0, 0.3) * (1.6 + 0.6 * @sin(time * 5));
        const hurt = zon_play.screenHurtW(g, fx.hurt * 0.6 + low);
        if (!plat_mod.is_ios and !cam.cinematic) pointer_frame.run(a, cam, hover_t, cursor, dt, input.down(Key.space));
        scene.uniform = .{
            .view_proj = cam.vp,
            .light_proj = math.Mat4.ortho(extent, extent, 1, s_depth).mul(math.Mat4.lookAt(center.add(sun.mul(s_depth * 0.5)), center, .init(0, 1, 0))),
            .eye = .{ cam.eye.x, cam.eye.y, cam.eye.z, 1 },
            .sun = .{ sun.x, sun.y, sun.z, time },
            .screen = .{ @floatFromInt(fw), @floatFromInt(fh), @floatFromInt(@min(scene.lights.items.len, rnd.max_lights)), if (a.selecting or a.hide_ui) 0 else hurt },
            .light_pos = @splat(@splat(0)), .light_col = @splat(@splat(0)), .style = a.style,
        };
        for (scene.lights.items, 0..) |l, i| {
            if (i == rnd.max_lights) break;
            scene.uniform.light_pos[i] = l[0];
            scene.uniform.light_col[i] = l[1];
        }
        var pv_buf: [16]rnd.Renderer.PendingVfx = undefined;
        if (!a.hide_ui and zon_play.lastError().len > 0) ui.label(ui.w - 16, 62 + ui.safe_top, 12, .right, ui_mod.rgba(style.ui.bad, 1), zon_play.lastError());
        if (draw) { r.pending_vfx = zon_play.collectDirty(&pv_buf); try r.draw(scene, .{ .pixels = a.font.pixels, .dirty_lo = &a.font.dirty_lo, .dirty_hi = &a.font.dirty_hi }); }
        input.endFrame();
        a.frame_no += 1;
    }
};
