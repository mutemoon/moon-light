//! Blanks the system pointer while the game window has focus and the pointer is over it (pointer.zig draws ours).
//! It is restored when the pointer leaves the window or the window loses focus. Only changes call GLFW, so nothing flashes.
//! macOS and Linux get a fully transparent cursor in GLFW_CURSOR_NORMAL mode instead of GLFW_CURSOR_HIDDEN:
//! remote-desktop and streaming tools (UU, Parsec, ...) switch to relative mouse input when the host cursor is hidden,
//! and then the absolute position the game reads never moves. A transparent cursor still counts as visible.
const c = @import("c");
const is_windows = @import("builtin").os.tag == .windows;

var hidden = false;
var blank: ?*c.GLFWcursor = null;

pub fn sync(window: *c.GLFWwindow) void {
    const want = c.glfwGetWindowAttrib(window, c.GLFW_FOCUSED) != 0 and c.glfwGetWindowAttrib(window, c.GLFW_HOVERED) != 0;
    if (want == hidden) return;
    hidden = want;
    if (is_windows) {
        c.glfwSetInputMode(window, c.GLFW_CURSOR, if (want) c.GLFW_CURSOR_HIDDEN else c.GLFW_CURSOR_NORMAL);
        return;
    }
    if (blank == null) {
        var px: [2 * 2 * 4]u8 = @splat(0);
        const img: c.GLFWimage = .{ .width = 2, .height = 2, .pixels = &px };
        blank = c.glfwCreateCursor(&img, 0, 0);
    }
    c.glfwSetCursor(window, if (want) blank else null);
}

/// GLFW callback for both pointer enter/leave and focus changes.
pub fn onChange(window: ?*c.GLFWwindow, _: c_int) callconv(.c) void {
    sync(window.?);
}
