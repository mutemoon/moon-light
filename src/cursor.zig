//! Hides the system pointer while the game window has focus and the pointer is over it (pointer.zig draws ours).
//! It is restored when the pointer leaves the window or the window loses focus. Only changes call GLFW, so nothing flashes.
const c = @import("c");

var hidden = false;

pub fn sync(window: *c.GLFWwindow) void {
    const want = c.glfwGetWindowAttrib(window, c.GLFW_FOCUSED) != 0 and c.glfwGetWindowAttrib(window, c.GLFW_HOVERED) != 0;
    if (want == hidden) return;
    hidden = want;
    c.glfwSetInputMode(window, c.GLFW_CURSOR, if (want) c.GLFW_CURSOR_HIDDEN else c.GLFW_CURSOR_NORMAL);
}

/// GLFW callback for both pointer enter/leave and focus changes.
pub fn onChange(window: ?*c.GLFWwindow, _: c_int) callconv(.c) void {
    sync(window.?);
}
