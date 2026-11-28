//! Each frame: work out what the pointer is over, then draw it last in the UI layer (see pointer.zig).
const app_mod = @import("app.zig");
const pointer = @import("pointer.zig");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const hud_mod = @import("hud.zig");
const math = @import("math.zig");
const c = @import("c");

const App = app_mod.App;

/// `hover_t` is the enemy under the pointer (none outside the match); `space` is the held camera-hold key.
pub fn run(a: *App, cam: *view.Camera, hover_t: game.Entity, cursor: math.Vec2, dt: f32, space: bool) void {
    if (@import("platform.zig").is_ios) return;
    const ui = &a.ui;
    const edge = pointer.edgeAt(ui.mx, ui.my, ui.w, ui.h, 3);
    // Scripted and look runs (fake_mouse set) have no window focus; they show the chevron as if focused.
    const focused = a.fake_mouse != null or a.plat.isFocused();
    const scrolls = !a.selecting and !cam.locked and !space and focused;
    var hv: pointer.Hover = .{ .over_ui = ui.captured or hud_mod.Hud.mapPick(ui) != null, .over_ui_button = ui.hot != null, .attack_mode = a.attack_mode and !a.selecting };
    if (!hv.over_ui and !a.selecting) {
        hv.enemy = !hover_t.isNone();
        hv.ally = hover_t.isNone() and pointer.friendAt(a.g, cursor, @import("view_state.zig").side, view.turnSign());
        hv.edge_x = if (scrolls) edge.x else 0;
        hv.edge_y = if (scrolls) edge.y else 0;
    }
    const w = a.plat.glfwWindow();
    const held = c.glfwGetMouseButton(w, c.GLFW_MOUSE_BUTTON_LEFT) == c.GLFW_PRESS or c.glfwGetMouseButton(w, c.GLFW_MOUSE_BUTTON_RIGHT) == c.GLFW_PRESS;
    a.pointer.update(dt, held);
    a.pointer_kind = pointer.choose(hv);
    pointer.draw(ui, &a.pointer, a.pointer_kind, ui.mx, ui.my, pointer.edgeAngle(hv.edge_x, hv.edge_y));
}
