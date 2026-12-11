const std = @import("std");

pub const Action = enum { press, repeat, release };

pub const Keys = struct {
    held: [512]bool = @splat(false),
    pressed: [512]bool = @splat(false),
    released: [512]bool = @splat(false),
    ctrl_at_press: [512]bool = @splat(false),

    pub fn event(s: *Keys, key: c_int, action: Action, ctrl: bool) void {
        if (key < 0 or key >= 512) return;
        const k: usize = @intCast(key);
        switch (action) {
            .press => if (!s.held[k]) {
                s.held[k] = true;
                s.pressed[k] = true;
                s.ctrl_at_press[k] = ctrl;
            },
            .repeat => {},
            .release => {
                s.held[k] = false;
                s.released[k] = true;
            },
        }
    }

    pub fn repeatHit(s: *Keys, key: c_int) void {
        if (key < 0 or key >= 512) return;
        s.pressed[@intCast(key)] = true;
    }

    pub fn endFrame(s: *Keys) void {
        s.pressed = @splat(false);
        s.released = @splat(false);
    }
};

pub const TextFocus = struct {
    settings_open: bool = false,
    selecting: bool = false,
    hide_ui: bool = false,
    stage_open: bool = false,
    net_open: bool = false,
    feedback_open: bool = false,
    pause_open: bool = false,
    training_focus: bool = false,
    lobby_focus: bool = false,
    picker_focus: bool = false,
};

pub fn wantsTextInput(s: TextFocus) bool {
    if (s.settings_open) return false;
    if (!s.selecting) return !s.hide_ui and !s.stage_open and (s.feedback_open or (!s.pause_open and s.training_focus));
    if (s.stage_open or s.net_open) return false;
    return s.feedback_open or s.lobby_focus or s.picker_focus;
}

pub const SkillAction = enum { none, level, cast };

pub fn skillAction(s: *const Keys, key: c_int) SkillAction {
    if (key < 0 or key >= 512) return .none;
    const k: usize = @intCast(key);
    if (!s.pressed[k]) return .none;
    return if (s.ctrl_at_press[k]) .level else .cast;
}

test "a skill casts on the press, not on the release" {
    const Q: c_int = 'Q';
    var s: Keys = .{};
    s.event(Q, .press, false);
    try std.testing.expectEqual(SkillAction.cast, skillAction(&s, Q));
    s.endFrame();
    s.event(Q, .release, false);
    try std.testing.expectEqual(SkillAction.none, skillAction(&s, Q));
}

test "ctrl plus a skill key levels it up and never casts, even when released later" {
    const Q: c_int = 'Q';
    var s: Keys = .{};
    s.event(341, .press, false);
    s.event(Q, .press, s.held[341]);
    try std.testing.expectEqual(SkillAction.level, skillAction(&s, Q));
    s.endFrame();
    s.event(Q, .release, s.held[341]);
    s.event(341, .release, false);
    try std.testing.expectEqual(SkillAction.none, skillAction(&s, Q));
}

test "pressing the skill key before ctrl is a plain cast" {
    const Q: c_int = 'Q';
    var s: Keys = .{};
    s.event(Q, .press, false);
    s.event(341, .press, false);
    try std.testing.expectEqual(SkillAction.cast, skillAction(&s, Q));
}

test "holding a skill key never fires again on key repeat" {
    const W: c_int = 'W';
    var s: Keys = .{};
    s.event(W, .press, false);
    s.endFrame();
    s.event(W, .repeat, false);
    try std.testing.expectEqual(SkillAction.none, skillAction(&s, W));
    try std.testing.expect(s.held[W]);
}

test "losing focus releases held keys without casting" {
    const E: c_int = 'E';
    var s: Keys = .{};
    s.event(E, .press, false);
    s.endFrame();
    s.event(E, .release, false);
    try std.testing.expectEqual(SkillAction.none, skillAction(&s, E));
    try std.testing.expect(!s.held[E]);
}

test "a duplicate press while held does not re-fire" {
    const R: c_int = 'R';
    var s: Keys = .{};
    s.event(R, .press, false);
    s.endFrame();
    s.event(R, .press, false);
    try std.testing.expectEqual(SkillAction.none, skillAction(&s, R));
}

test "backspace repeat is the only repeat that counts as a press" {
    const back: c_int = 8;
    var s: Keys = .{};
    s.event(back, .press, false);
    s.endFrame();
    s.repeatHit(back);
    try std.testing.expect(s.pressed[@intCast(back)]);
}

test "IME text input stays disabled during gameplay and settings, enabled only for active text fields" {
    try std.testing.expect(!wantsTextInput(.{}));
    try std.testing.expect(!wantsTextInput(.{ .training_focus = false }));
    try std.testing.expect(wantsTextInput(.{ .training_focus = true }));
    try std.testing.expect(!wantsTextInput(.{ .pause_open = true, .training_focus = true }));
    try std.testing.expect(!wantsTextInput(.{ .settings_open = true, .feedback_open = true, .lobby_focus = true, .picker_focus = true }));
    try std.testing.expect(wantsTextInput(.{ .feedback_open = true }));
    try std.testing.expect(!wantsTextInput(.{ .feedback_open = true, .hide_ui = true }));
    try std.testing.expect(!wantsTextInput(.{ .selecting = true }));
    try std.testing.expect(wantsTextInput(.{ .selecting = true, .picker_focus = true }));
    try std.testing.expect(wantsTextInput(.{ .selecting = true, .lobby_focus = true }));
    try std.testing.expect(!wantsTextInput(.{ .selecting = true, .net_open = true, .lobby_focus = true }));
}
