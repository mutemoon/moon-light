const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const prefix = b.option([]const u8, "deps-prefix", "Where GLFW and the Vulkan loader live") orelse "/opt/homebrew";
    const inc: std.Build.LazyPath = .{ .cwd_relative = b.fmt("{s}/include", .{prefix}) };
    const lib: std.Build.LazyPath = .{ .cwd_relative = b.fmt("{s}/lib", .{prefix}) };

    const c = b.addTranslateC(.{
        .root_source_file = b.path("src/c.h"),
        .target = target,
        .optimize = optimize,
    });
    c.addIncludePath(inc);

    const mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    mod.addImport("c", c.createModule());
    mod.addLibraryPath(lib);
    mod.addRPath(lib);
    mod.linkSystemLibrary("glfw", .{ .use_pkg_config = .no });
    mod.linkSystemLibrary("vulkan", .{ .use_pkg_config = .no });
    for ([_][]const u8{ "CoreFoundation", "CoreGraphics", "CoreText" }) |f| mod.linkFramework(f, .{});

    const host = b.graph.host;
    const gen = b.addExecutable(.{ .name = "style_glsl", .root_module = b.createModule(.{ .root_source_file = b.path("src/style_glsl.zig"), .target = host }) });
    const run_gen = b.addRunArtifact(gen);
    const style_glsl = run_gen.addOutputFileArg("style.glsl");
    for ([_][]const u8{ "ground.vert", "ground.frag", "decal.vert", "decal.frag", "ui.vert", "ui.frag", "particle.vert", "particle.frag", "ribbon.vert", "ribbon.frag", "full.vert", "down.frag", "up.frag", "composite.frag", "skin.vert", "skin.frag", "skin_shadow.vert" }) |name| {
        const run = b.addSystemCommand(&.{ b.fmt("{s}/bin/glslc", .{prefix}), "--target-env=vulkan1.3", "-O", "-MD", "-MF" });
        _ = run.addDepFileOutputArg(b.fmt("{s}.d", .{name}));
        run.addPrefixedDirectoryArg("-I", style_glsl.dirname());
        run.addFileArg(b.path(b.fmt("shaders/{s}", .{name})));
        run.addArg("-o");
        const spv = run.addOutputFileArg(b.fmt("{s}.spv", .{name}));
        mod.addAnonymousImport(name, .{ .root_source_file = spv });
    }

    // Every mesh is sculpted from SDFs at build time, cached, and loaded at run time (so code edits never relink it).
    const sculpt = b.addExecutable(.{ .name = "sculpt", .root_module = b.createModule(.{
        .root_source_file = b.path("src/sculpt_main.zig"),
        .target = host,
        .optimize = .fast,
    }) });
    const run_sculpt = b.addRunArtifact(sculpt);
    const blob = run_sculpt.addOutputFileArg("assets.bin");
    b.getInstallStep().dependOn(&b.addInstallFile(blob, "assets.bin").step);
    const land = b.addExecutable(.{ .name = "terrain", .root_module = b.createModule(.{ .root_source_file = b.path("src/terrain_main.zig"), .target = host, .optimize = .fast }) });
    const run_land = b.addRunArtifact(land);
    const land_blob = run_land.addOutputFileArg("terrain.bin");
    b.getInstallStep().dependOn(&b.addInstallFile(land_blob, "terrain.bin").step);
    const exe = b.addExecutable(.{ .name = "moba", .root_module = mod });
    b.installArtifact(exe);
    const run = b.addRunArtifact(exe);
    run.step.dependOn(b.getInstallStep());
    run.addPassthruArgs();
    b.step("run", "Play the game").dependOn(&run.step);

    const look = b.addRunArtifact(exe);
    look.step.dependOn(b.getInstallStep());
    look.addArg("--look");
    look.addPassthruArgs();
    b.step("look", "Render a contact sheet: -- smoke|map|props|ui|hero:K|anim:K|fx:K").dependOn(&look.step);

    const sketch = b.addExecutable(.{ .name = "sketch", .root_module = b.createModule(.{ .root_source_file = b.path("src/sketch.zig"), .target = host, .optimize = .fast }) });
    b.step("sketch", "Silhouette proposals -> zig-out/look/sketch.png").dependOn(&b.addRunArtifact(sketch).step);

    const plan = b.addExecutable(.{ .name = "plan", .root_module = b.createModule(.{ .root_source_file = b.path("src/plan.zig"), .target = host, .optimize = .fast }) });
    const run_plan = b.addRunArtifact(plan);
    run_plan.has_side_effects = true;
    b.step("plan", "Map plan in flat values -> zig-out/look/plan.png").dependOn(&run_plan.step);

    const sim = b.addExecutable(.{ .name = "moba-sim", .root_module = b.createModule(.{
        .root_source_file = b.path("src/headless.zig"),
        .target = target,
        .optimize = .fast,
    }) });
    const run_sim = b.addRunArtifact(sim);
    run_sim.addPassthruArgs();
    b.step("sim", "Run headless bot matches: -- [seeds] [max_minutes]").dependOn(&run_sim.step);

    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = optimize,
    }) });
    const run_tests = b.addRunArtifact(tests);
    b.step("test", "Run unit tests").dependOn(&run_tests.step);

    const lint = b.addExecutable(.{ .name = "lint", .root_module = b.createModule(.{ .root_source_file = b.path("src/lint.zig"), .target = host }) });
    const run_lint = b.addRunArtifact(lint);
    run_lint.has_side_effects = true;
    b.step("lint", "Style and docs consistency rules").dependOn(&run_lint.step);

    const symbols = b.addExecutable(.{ .name = "symbols", .root_module = b.createModule(.{ .root_source_file = b.path("src/symbols.zig"), .target = host }) });
    const run_symbols = b.addRunArtifact(symbols);
    run_symbols.has_side_effects = true;
    b.step("symbols", "Regenerate docs/symbols.md").dependOn(&run_symbols.step);
    const run_symbols_check = b.addRunArtifact(symbols);
    run_symbols_check.has_side_effects = true;
    run_symbols_check.addArgs(&.{ "--check", "docs/symbols.md" });

    const check = b.step("check", "Everything cheap: build + test + lint");
    check.dependOn(b.getInstallStep());
    check.dependOn(&run_tests.step);
    check.dependOn(&run_lint.step);
    check.dependOn(&run_symbols_check.step);
}
