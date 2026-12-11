const std = @import("std");

const Id = ?*anyopaque;
const Sel = ?*anyopaque;
const Class = ?*anyopaque;
const Method = ?*anyopaque;
const Imp = ?*const fn () callconv(.c) void;

extern "c" fn glfwGetCocoaWindow(window: *anyopaque) Id;
extern "c" fn glfwGetCocoaView(window: *anyopaque) Id;

extern "c" fn objc_getClass(name: [*:0]const u8) Class;
extern "c" fn object_getClass(obj: Id) Class;
extern "c" fn class_getSuperclass(cls: Class) Class;
extern "c" fn class_getInstanceMethod(cls: Class, sel: Sel) Method;
extern "c" fn class_getMethodImplementation(cls: Class, sel: Sel) Imp;
extern "c" fn class_addMethod(cls: Class, sel: Sel, imp: Imp, types: [*:0]const u8) i8;
extern "c" fn method_setImplementation(m: Method, imp: Imp) Imp;
extern "c" fn sel_registerName(name: [*:0]const u8) Sel;
extern "c" fn objc_msgSend() void;

const Slot = struct {
    view: Id = null,
    ctx: Id = null,
    enabled: bool = false,
};

var slots: [8]Slot = @splat(.{});
var hooked = false;

var sel_input_context: Sel = null;
var sel_interpret_key_events: Sel = null;
var sel_has_marked_text: Sel = null;
var sel_unmark_text: Sel = null;
var sel_discard_marked_text: Sel = null;
var sel_activate: Sel = null;
var sel_deactivate: Sel = null;
var sel_client: Sel = null;
var sel_current_input_context: Sel = null;
var sel_is_key_window: Sel = null;
var sel_first_responder: Sel = null;
var sel_make_first_responder: Sel = null;
var sel_responds_to_selector: Sel = null;
var cls_text_input_context: Class = null;

var orig_input_context: ?*const fn (Id, Sel) callconv(.c) Id = null;
var orig_interpret_key_events: ?*const fn (Id, Sel, Id) callconv(.c) void = null;
var orig_has_marked_text: ?*const fn (Id, Sel) callconv(.c) i8 = null;

fn msgId(obj: Id, sel: Sel) Id {
    const f: *const fn (Id, Sel) callconv(.c) Id = @ptrCast(&objc_msgSend);
    return f(obj, sel);
}

fn msgVoid(obj: Id, sel: Sel) void {
    const f: *const fn (Id, Sel) callconv(.c) void = @ptrCast(&objc_msgSend);
    f(obj, sel);
}

fn msgBool(obj: Id, sel: Sel) bool {
    const f: *const fn (Id, Sel) callconv(.c) i8 = @ptrCast(&objc_msgSend);
    return f(obj, sel) != 0;
}

fn msgBoolSel(obj: Id, sel: Sel, arg: Sel) bool {
    const f: *const fn (Id, Sel, Sel) callconv(.c) i8 = @ptrCast(&objc_msgSend);
    return f(obj, sel, arg) != 0;
}

fn msgSetId(obj: Id, sel: Sel, arg: Id) void {
    const f: *const fn (Id, Sel, Id) callconv(.c) i8 = @ptrCast(&objc_msgSend);
    _ = f(obj, sel, arg);
}

fn findSlot(view: Id) ?*Slot {
    for (&slots) |*s| if (s.view == view) return s;
    return null;
}

fn getOrAllocSlot(view: Id) *Slot {
    if (findSlot(view)) |s| return s;
    for (&slots) |*s| if (s.view == null) {
        s.* = .{ .view = view };
        return s;
    };
    slots[0] = .{ .view = view };
    return &slots[0];
}

fn isViewEnabled(view: Id) bool {
    return if (findSlot(view)) |s| s.enabled else false;
}

fn hkInputContext(self: Id, cmd: Sel) callconv(.c) Id {
    if (!isViewEnabled(self)) return null;
    if (orig_input_context) |f| return f(self, cmd);
    return null;
}

fn hkInterpretKeyEvents(self: Id, cmd: Sel, events: Id) callconv(.c) void {
    if (!isViewEnabled(self)) return;
    if (orig_interpret_key_events) |f| f(self, cmd, events);
}

fn hkHasMarkedText(self: Id, cmd: Sel) callconv(.c) i8 {
    if (!isViewEnabled(self)) return 0;
    if (orig_has_marked_text) |f| return f(self, cmd);
    return 0;
}

fn hookMethod(cls: Class, super_cls: Class, sel: Sel, imp: Imp, types: [*:0]const u8) Imp {
    if (class_addMethod(cls, sel, imp, types) != 0) {
        return class_getMethodImplementation(super_cls, sel);
    }
    const m = class_getInstanceMethod(cls, sel) orelse return null;
    return method_setImplementation(m, imp);
}

fn ensureHooks(view: Id) void {
    if (hooked) return;
    hooked = true;
    cls_text_input_context = objc_getClass("NSTextInputContext");
    sel_input_context = sel_registerName("inputContext");
    sel_interpret_key_events = sel_registerName("interpretKeyEvents:");
    sel_has_marked_text = sel_registerName("hasMarkedText");
    sel_unmark_text = sel_registerName("unmarkText");
    sel_discard_marked_text = sel_registerName("discardMarkedText");
    sel_activate = sel_registerName("activate");
    sel_deactivate = sel_registerName("deactivate");
    sel_client = sel_registerName("client");
    sel_current_input_context = sel_registerName("currentInputContext");
    sel_is_key_window = sel_registerName("isKeyWindow");
    sel_first_responder = sel_registerName("firstResponder");
    sel_make_first_responder = sel_registerName("makeFirstResponder:");
    sel_responds_to_selector = sel_registerName("respondsToSelector:");

    const cls = object_getClass(view) orelse return;
    const super_cls = class_getSuperclass(cls);
    orig_input_context = @ptrCast(@alignCast(hookMethod(cls, super_cls, sel_input_context, @ptrCast(&hkInputContext), "@@:")));
    orig_interpret_key_events = @ptrCast(@alignCast(hookMethod(cls, super_cls, sel_interpret_key_events, @ptrCast(&hkInterpretKeyEvents), "v@:@")));
    orig_has_marked_text = @ptrCast(@alignCast(hookMethod(cls, super_cls, sel_has_marked_text, @ptrCast(&hkHasMarkedText), "c@:")));
}

fn clearMarkedText(view: Id) void {
    if (msgBoolSel(view, sel_responds_to_selector, sel_unmark_text)) {
        msgVoid(view, sel_unmark_text);
    }
}

fn refreshFirstResponder(ns_win: Id, view: Id) void {
    if (ns_win == null or !msgBool(ns_win, sel_is_key_window)) return;
    if (msgId(ns_win, sel_first_responder) == view) {
        msgSetId(ns_win, sel_make_first_responder, null);
        msgSetId(ns_win, sel_make_first_responder, view);
    }
}

pub fn setTextInput(window: *anyopaque, on: bool) void {
    const view = glfwGetCocoaView(window) orelse return;
    ensureHooks(view);
    const slot = getOrAllocSlot(view);
    const ns_win = glfwGetCocoaWindow(window);

    if (!on) {
        slot.enabled = false;
        const cur_ctx = if (cls_text_input_context != null) msgId(cls_text_input_context, sel_current_input_context) else null;
        if (cur_ctx != null and msgId(cur_ctx, sel_client) == view) {
            msgVoid(cur_ctx, sel_discard_marked_text);
            msgVoid(cur_ctx, sel_deactivate);
        }
        if (slot.ctx != null and slot.ctx != cur_ctx) {
            msgVoid(slot.ctx, sel_discard_marked_text);
            msgVoid(slot.ctx, sel_deactivate);
        }
        clearMarkedText(view);
        refreshFirstResponder(ns_win, view);
        return;
    }

    clearMarkedText(view);
    slot.enabled = true;
    const ctx = if (orig_input_context) |f| f(view, sel_input_context) else null;
    slot.ctx = ctx;
    refreshFirstResponder(ns_win, view);
    if (ns_win != null and msgBool(ns_win, sel_is_key_window) and ctx != null) {
        if (msgId(cls_text_input_context, sel_current_input_context) != ctx) {
            msgVoid(ctx, sel_activate);
        }
    }
}

pub fn detach(window: *anyopaque) void {
    setTextInput(window, false);
    const view = glfwGetCocoaView(window) orelse return;
    if (findSlot(view)) |slot| slot.* = .{};
}

test "mac_ime gates NSTextInputContext, interpretKeyEvents:, and clears marked text on blur" {
    if (@import("builtin").os.tag != .macos) return;
    const glfw = struct {
        extern "c" fn glfwInit() c_int;
        extern "c" fn glfwWindowHint(c_int, c_int) void;
        extern "c" fn glfwCreateWindow(c_int, c_int, [*:0]const u8, ?*anyopaque, ?*anyopaque) ?*anyopaque;
        extern "c" fn glfwDestroyWindow(?*anyopaque) void;
        extern "c" fn glfwSetKeyCallback(?*anyopaque, ?*const fn (?*anyopaque, c_int, c_int, c_int, c_int) callconv(.c) void) ?*anyopaque;
        extern "c" fn glfwSetCharCallback(?*anyopaque, ?*const fn (?*anyopaque, c_uint) callconv(.c) void) ?*anyopaque;
    };
    const rec = struct {
        var last_key: c_int = 0;
        var key_count: usize = 0;
        var char_count: usize = 0;
        fn onKey(_: ?*anyopaque, k: c_int, _: c_int, action: c_int, _: c_int) callconv(.c) void {
            if (action == 1) {
                last_key = k;
                key_count += 1;
            }
        }
        fn onChar(_: ?*anyopaque, _: c_uint) callconv(.c) void {
            char_count += 1;
        }
    };

    try std.testing.expectEqual(@as(c_int, 1), glfw.glfwInit());
    glfw.glfwWindowHint(0x00022001, 0);
    glfw.glfwWindowHint(0x00020004, 0);
    const win = glfw.glfwCreateWindow(320, 240, "ime-test", null, null) orelse return error.WindowFailed;
    defer glfw.glfwDestroyWindow(win);
    _ = glfw.glfwSetKeyCallback(win, rec.onKey);
    _ = glfw.glfwSetCharCallback(win, rec.onChar);

    const view = glfwGetCocoaView(win).?;
    const ns_win = glfwGetCocoaWindow(win).?;

    const CGPoint = extern struct { x: f64, y: f64 };
    const NSRange = extern struct { loc: usize, len: usize };
    const sel_win_num = sel_registerName("windowNumber");
    const sel_str = sel_registerName("stringWithUTF8String:");
    const sel_key_ev = sel_registerName("keyEventWithType:location:modifierFlags:timestamp:windowNumber:context:characters:charactersIgnoringModifiers:isARepeat:keyCode:");
    const sel_key_down = sel_registerName("keyDown:");
    const sel_set_marked = sel_registerName("setMarkedText:selectedRange:replacementRange:");

    const win_num = @as(*const fn (Id, Sel) callconv(.c) isize, @ptrCast(&objc_msgSend))(ns_win, sel_win_num);
    const ns_q = @as(*const fn (Class, Sel, [*:0]const u8) callconv(.c) Id, @ptrCast(&objc_msgSend))(objc_getClass("NSString"), sel_str, "q");
    const ns_w = @as(*const fn (Class, Sel, [*:0]const u8) callconv(.c) Id, @ptrCast(&objc_msgSend))(objc_getClass("NSString"), sel_str, "w");
    const ns_e = @as(*const fn (Class, Sel, [*:0]const u8) callconv(.c) Id, @ptrCast(&objc_msgSend))(objc_getClass("NSString"), sel_str, "e");
    const make_ev: *const fn (Class, Sel, usize, CGPoint, usize, f64, isize, Id, Id, Id, i8, u16) callconv(.c) Id = @ptrCast(&objc_msgSend);
    const ev_q = make_ev(objc_getClass("NSEvent"), sel_key_ev, 10, .{ .x = 0, .y = 0 }, 0, 0, win_num, null, ns_q, ns_q, 0, 12);
    const ev_w = make_ev(objc_getClass("NSEvent"), sel_key_ev, 10, .{ .x = 0, .y = 0 }, 0, 0, win_num, null, ns_w, ns_w, 0, 13);
    const ev_e = make_ev(objc_getClass("NSEvent"), sel_key_ev, 10, .{ .x = 0, .y = 0 }, 0, 0, win_num, null, ns_e, ns_e, 0, 14);

    setTextInput(win, false);
    try std.testing.expect(msgId(view, sel_input_context) == null);
    try std.testing.expect(!msgBool(view, sel_has_marked_text));
    @as(*const fn (Id, Sel, Id) callconv(.c) void, @ptrCast(&objc_msgSend))(view, sel_key_down, ev_q);
    try std.testing.expectEqual(@as(usize, 1), rec.key_count);
    try std.testing.expectEqual(@as(c_int, 'Q'), rec.last_key);
    try std.testing.expectEqual(@as(usize, 0), rec.char_count);

    setTextInput(win, true);
    try std.testing.expect(msgId(view, sel_input_context) != null);
    const ns_ya = @as(*const fn (Class, Sel, [*:0]const u8) callconv(.c) Id, @ptrCast(&objc_msgSend))(objc_getClass("NSString"), sel_str, "ya");
    @as(*const fn (Id, Sel, Id, NSRange, NSRange) callconv(.c) void, @ptrCast(&objc_msgSend))(
        view,
        sel_set_marked,
        ns_ya,
        .{ .loc = 0, .len = 2 },
        .{ .loc = std.math.maxInt(usize), .len = 0 },
    );
    try std.testing.expect(msgBool(view, sel_has_marked_text));
    @as(*const fn (Id, Sel, Id) callconv(.c) void, @ptrCast(&objc_msgSend))(view, sel_key_down, ev_w);
    try std.testing.expectEqual(@as(usize, 2), rec.key_count);
    try std.testing.expectEqual(@as(c_int, 'W'), rec.last_key);
    try std.testing.expect(rec.char_count > 0);

    const prev_chars = rec.char_count;
    setTextInput(win, false);
    try std.testing.expect(msgId(view, sel_input_context) == null);
    try std.testing.expect(!msgBool(view, sel_has_marked_text));
    try std.testing.expectEqual(@as(i8, 0), orig_has_marked_text.?(view, sel_has_marked_text));
    @as(*const fn (Id, Sel, Id) callconv(.c) void, @ptrCast(&objc_msgSend))(view, sel_key_down, ev_e);
    try std.testing.expectEqual(@as(usize, 3), rec.key_count);
    try std.testing.expectEqual(@as(c_int, 'E'), rec.last_key);
    try std.testing.expectEqual(prev_chars, rec.char_count);

    detach(win);
}
