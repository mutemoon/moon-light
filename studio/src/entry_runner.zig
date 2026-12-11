const std = @import("std");
const runner_main = @import("app/runner_main.zig");

pub fn main(init: std.process.Init) !void {
    return runner_main.main(init);
}
