//! Shared game engine & UI kit re-exported for Moon Studio (single module root for shared src/ utilities).
pub const math = @import("math");
pub const png = @import("gfx/png.zig");
pub const ui = @import("ui.zig");
pub const style = @import("style.zig");
pub const scene = @import("gfx/scene.zig");
pub const text = @import("gfx/text.zig");
pub const vk = @import("gfx/vk.zig");
pub const sync = @import("gfx/sync.zig");
pub const ui_pass = @import("gfx/ui_pass.zig");
pub const vfxtex = @import("vfxtex/root.zig");
pub const vfxtex_gpu = @import("gfx/vfxtex_gpu.zig");
