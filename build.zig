const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const default_prefix = if (b.graph.host.result.os.tag == .windows)
        (b.graph.environ_map.get("VULKAN_SDK") orelse "C:/VulkanSDK/1.4.350.0")
    else
        "/opt/homebrew";
    const prefix = b.option([]const u8, "deps-prefix", "Where GLFW and the Vulkan loader live") orelse default_prefix;
    const inc: std.Build.LazyPath = .{ .cwd_relative = b.fmt("{s}/include", .{prefix}) };
    const lib: std.Build.LazyPath = .{ .cwd_relative = b.fmt("{s}/lib", .{prefix}) };

    // Windows needs no libraries: src/win finds Vulkan at run time and speaks Win32 itself. Only the Vulkan headers come
    // from the host, staged so that the host's other headers stay out.
    const windows = target.result.os.tag == .windows;
    const ios = target.result.os.tag == .ios;

    const c = b.addTranslateC(.{
        .root_source_file = b.path("src/c.h"),
        .target = target,
        .optimize = optimize,
    });
    if (ios) c.defineCMacro("MOON_IOS", "1");
    if (windows or ios) {
        const headers = b.addWriteFiles();
        for ([_][]const u8{ "vulkan", "vk_video" }) |d| _ = headers.addCopyDirectory(inc.path(b, d), d, .{});
        if (windows) c.addIncludePath(b.path("src/win/include"));
        c.addIncludePath(headers.getDirectory());
    } else c.addIncludePath(inc);

    // A package carries no meshes: the client sculpts them itself on first start (src/forge.zig).
    const forged = b.option(bool, "forge", "Leave the meshes out and sculpt them on first start") orelse false;
    const stripped = b.option(bool, "strip", "Strip debug symbols from release binaries") orelse false;
    const mod = b.createModule(.{
        .root_source_file = b.path(if (ios) "src/ios_entry.zig" else "src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .strip = if (stripped) true else null,
    });
    mod.addImport("c", c.createModule());
    const config = b.addOptions();
    config.addOption([]const u8, "control", b.option([]const u8, "control", "Control plane address built into the client; empty = no lobby") orelse "https://117.72.214.5/light");
    config.addOption([]const u8, "update_url", b.option([]const u8, "update-url", "Where packaged clients look for updates; empty = never") orelse "");
    config.addOption([]const u8, "update_key", b.option([]const u8, "update-key", "Release public key, hex") orelse "");
    config.addOption(u32, "build", b.option(u32, "build", "Build number of a packaged client") orelse 0);
    config.addOption(bool, "forge", forged);
    mod.addOptions("config", config);
    if (windows) {
        for ([_][]const u8{ "kernel32", "user32", "gdi32", "imm32", "ws2_32" }) |l| mod.linkSystemLibrary(l, .{ .use_pkg_config = .no });
    } else if (!ios) {
        mod.addLibraryPath(lib);
        mod.addRPath(lib);
        mod.linkSystemLibrary("glfw", .{ .use_pkg_config = .no });
        mod.linkSystemLibrary("vulkan", .{ .use_pkg_config = .no });
        for ([_][]const u8{ "CoreFoundation", "CoreGraphics", "CoreText", "AudioToolbox" }) |f| mod.linkFramework(f, .{});
    }

    const host = b.graph.host;
    const math_tgt = b.createModule(.{ .root_source_file = b.path("src/math.zig"), .target = target, .optimize = optimize });
    const math_tgt_fast = b.createModule(.{ .root_source_file = b.path("src/math.zig"), .target = target, .optimize = .fast });
    const math_tgt_safe = b.createModule(.{ .root_source_file = b.path("src/math.zig"), .target = target, .optimize = .safe });
    const math_host_fast = b.createModule(.{ .root_source_file = b.path("src/math.zig"), .target = host, .optimize = .fast });
    const math_host_dbg = b.createModule(.{ .root_source_file = b.path("src/math.zig"), .target = host });
    const mkBake = struct {
        fn make(bb: *std.Build, tgt: std.Build.ResolvedTarget, opt: std.builtin.OptimizeMode, math_mod: *std.Build.Module) *std.Build.Module {
            const kit = bb.createModule(.{ .root_source_file = bb.path("studio/src/core/math_only_kit.zig"), .target = tgt, .optimize = opt });
            kit.addImport("math", math_mod);
            const bk = bb.createModule(.{ .root_source_file = bb.path("studio/src/mod_bake.zig"), .target = tgt, .optimize = opt });
            bk.addImport("ui_kit", kit);
            return bk;
        }
    };
    const bake_tgt = mkBake.make(b, target, optimize, math_tgt);
    const bake_tgt_fast = mkBake.make(b, target, .fast, math_tgt_fast);
    const bake_host_fast = mkBake.make(b, host, .fast, math_host_fast);
    mod.addImport("math", math_tgt);
    mod.addImport("studio_bake", bake_tgt);
    const gen = b.addExecutable(.{ .name = "style_glsl", .root_module = b.createModule(.{ .root_source_file = b.path("src/style_glsl.zig"), .target = host }) });
    const run_gen = b.addRunArtifact(gen);
    const style_glsl = run_gen.addOutputFileArg("style.glsl");
    _ = run_gen.addOutputFileArg("style_ui.glsl");
    var ui_vert_spv: std.Build.LazyPath = undefined;
    var ui_frag_spv: std.Build.LazyPath = undefined;
    const vfx_shader_names = [_][]const u8{ "skin.vert", "skin.frag", "skin_shadow.vert", "decal.vert", "decal.frag", "particle.vert", "particle.frag", "ribbon.vert", "ribbon.frag", "full.vert", "down.frag", "up.frag", "composite.frag" };
    var vfx_spvs: [vfx_shader_names.len]std.Build.LazyPath = undefined;
    for ([_][]const u8{ "ground.vert", "ground.frag", "decal.vert", "decal.frag", "ui.vert", "ui.frag", "particle.vert", "particle.frag", "ribbon.vert", "ribbon.frag", "full.vert", "down.frag", "up.frag", "composite.frag", "skin.vert", "skin.frag", "skin_shadow.vert" }) |name| {
        const run = b.addSystemCommand(&.{ b.fmt("{s}/bin/glslc", .{prefix}), "--target-env=vulkan1.3", "-O", "-MD", "-MF" });
        _ = run.addDepFileOutputArg(b.fmt("{s}.d", .{name}));
        run.addPrefixedDirectoryArg("-I", style_glsl.dirname());
        run.addFileArg(b.path(b.fmt("shaders/{s}", .{name})));
        run.addArg("-o");
        const spv = run.addOutputFileArg(b.fmt("{s}.spv", .{name}));
        mod.addAnonymousImport(name, .{ .root_source_file = spv });
        if (std.mem.eql(u8, name, "ui.vert")) ui_vert_spv = spv;
        if (std.mem.eql(u8, name, "ui.frag")) ui_frag_spv = spv;
        for (vfx_shader_names, 0..) |vn, vi| if (std.mem.eql(u8, name, vn)) {
            vfx_spvs[vi] = spv;
        };
    }

    // Every hero is baked from Moon Studio high-res -> low-poly; props/flora/stone/wild are sculpted from SDFs.
    const sculpt_mod = b.createModule(.{
        .root_source_file = b.path("src/sculpt_main.zig"),
        .target = host,
        .optimize = .fast,
    });
    sculpt_mod.addImport("math", math_host_fast);
    sculpt_mod.addImport("studio_bake", bake_host_fast);
    const sculpt = b.addExecutable(.{ .name = "sculpt", .root_module = sculpt_mod });
    const run_sculpt = b.addRunArtifact(sculpt);
    const blob = run_sculpt.addOutputFileArg("assets.bin");
    const install_assets = b.addInstallFile(blob, "assets.bin");
    if (!forged) b.getInstallStep().dependOn(&install_assets.step);
    const land_mod = b.createModule(.{ .root_source_file = b.path("src/terrain_main.zig"), .target = host, .optimize = .fast });
    land_mod.addImport("math", math_host_fast);
    land_mod.addImport("studio_bake", bake_host_fast);
    const land = b.addExecutable(.{ .name = "terrain", .root_module = land_mod });
    const run_land = b.addRunArtifact(land);
    const land_blob = run_land.addOutputFileArg("terrain.bin");
    const install_terrain = b.addInstallFile(land_blob, "terrain.bin");
    if (!forged) b.getInstallStep().dependOn(&install_terrain.step);
    const keyer = b.addExecutable(.{ .name = "asset_key", .root_module = b.createModule(.{ .root_source_file = b.path("src/asset_key.zig"), .target = host }) });
    const run_keyer = b.addRunArtifact(keyer);
    run_keyer.has_side_effects = true;
    const asset_key = run_keyer.addOutputFileArg("asset_key");
    for ([_][]const u8{ "src/sculpt", "studio/src" }) |d| {
        run_keyer.addArg("-d");
        run_keyer.addArg(d);
    }
    for ([_][]const u8{ "src/sim/navgrid.dat", "src/sim/terrain.zig", "src/assets.zig", "src/style.zig", "src/skeleton.zig", "src/math.zig", "src/sculpt_main.zig", "src/terrain_main.zig" }) |f| run_keyer.addArg(f);
    if (forged) mod.addAnonymousImport("asset_key", .{ .root_source_file = asset_key });
    // Recorded clips, edited into every cue (src/audio/cues.zig).
    const bake = b.addExecutable(.{ .name = "bake", .root_module = b.createModule(.{ .root_source_file = b.path("src/audio/bake.zig"), .target = host, .optimize = .fast }) });
    const run_bake = b.addRunArtifact(bake);
    run_bake.addDirectoryArg(b.path("src/audio/clips"));
    const sounds = run_bake.addOutputFileArg("sounds.bin");
    const install_sounds = b.addInstallFile(sounds, "sounds.bin");
    b.getInstallStep().dependOn(&install_sounds.step);
    const run_sfx = b.addRunArtifact(bake);
    run_sfx.has_side_effects = true;
    run_sfx.addDirectoryArg(b.path("src/audio/clips"));
    _ = run_sfx.addOutputFileArg("sounds.bin");
    run_sfx.addArg("zig-out/sfx");
    const scene_mod = b.createModule(.{ .root_source_file = b.path("src/sfx_main.zig"), .target = host, .optimize = .fast });
    scene_mod.addImport("math", math_host_fast);
    const scene = b.addExecutable(.{ .name = "sfx-scene", .root_module = scene_mod });
    const run_scene = b.addRunArtifact(scene);
    run_scene.has_side_effects = true;
    run_scene.addFileArg(sounds);
    run_scene.addPassthruArgs();
    run_scene.step.dependOn(&run_sfx.step);
    b.step("sfx", "Every sound and a bot match as heard -> zig-out/sfx/*.wav; -- [seconds] [skip] [seed]").dependOn(&run_scene.step);

    if (ios) {
        const ios_lib = b.addLibrary(.{ .linkage = .static, .name = "moba", .root_module = mod });
        ios_lib.bundle_compiler_rt = true;
        b.installArtifact(ios_lib);
        b.step("client", "Only compile the iOS static library, without sculpting assets").dependOn(&ios_lib.step);
    } else {
        const exe = b.addExecutable(.{ .name = "moba", .root_module = mod });
        if (windows) exe.subsystem = .windows; // no console window
        b.installArtifact(exe);
        b.step("client", "Only compile the client, without sculpting assets").dependOn(&exe.step);
        const run = b.addRunArtifact(exe);
        run.step.dependOn(b.getInstallStep());
        run.addPassthruArgs();
        b.step("run", "Play the game").dependOn(&run.step);

        const look = b.addRunArtifact(exe);
        look.step.dependOn(&install_assets.step);
        look.step.dependOn(&install_terrain.step);
        look.step.dependOn(&install_sounds.step);
        look.addArg("--look");
        look.addPassthruArgs();
        b.step("look", "Render a contact sheet: -- smoke|map|props|ui|hero:K|anim:K|fx:K").dependOn(&look.step);

        const look_ui_mod = b.createModule(.{
            .root_source_file = b.path("src/ui_look_main.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        });
        look_ui_mod.addImport("c", c.createModule());
        look_ui_mod.addImport("math", math_tgt);
        look_ui_mod.addAnonymousImport("ui.vert", .{ .root_source_file = ui_vert_spv });
        look_ui_mod.addAnonymousImport("ui.frag", .{ .root_source_file = ui_frag_spv });
        if (windows) {
            for ([_][]const u8{ "kernel32", "user32", "gdi32" }) |l| look_ui_mod.linkSystemLibrary(l, .{ .use_pkg_config = .no });
        } else if (!ios) {
            look_ui_mod.addLibraryPath(lib);
            look_ui_mod.addRPath(lib);
            look_ui_mod.linkSystemLibrary("vulkan", .{ .use_pkg_config = .no });
        }
        const look_ui_exe = b.addExecutable(.{ .name = "look-ui", .root_module = look_ui_mod });
        const run_look_ui = b.addRunArtifact(look_ui_exe);
        run_look_ui.has_side_effects = true;
        run_look_ui.addPassthruArgs();
        b.step("look-ui", "Render pure UI offscreen (only ui.vert/frag, no 3D/assets) -> zig-out/look/ui_only.png").dependOn(&run_look_ui.step);

        const look_vfx_mod = b.createModule(.{
            .root_source_file = b.path("src/vfx_look_main.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        });
        look_vfx_mod.addImport("c", c.createModule());
        look_vfx_mod.addImport("math", math_tgt);
        look_vfx_mod.addImport("studio_bake", bake_tgt);
        for (vfx_shader_names, vfx_spvs) |vn, spv| look_vfx_mod.addAnonymousImport(vn, .{ .root_source_file = spv });
        if (windows) {
            for ([_][]const u8{ "kernel32", "user32", "gdi32" }) |l| look_vfx_mod.linkSystemLibrary(l, .{ .use_pkg_config = .no });
        } else if (!ios) {
            look_vfx_mod.addLibraryPath(lib);
            look_vfx_mod.addRPath(lib);
            look_vfx_mod.linkSystemLibrary("vulkan", .{ .use_pkg_config = .no });
        }
        const look_vfx_exe = b.addExecutable(.{ .name = "look-vfx", .root_module = look_vfx_mod });
        const run_look_vfx = b.addRunArtifact(look_vfx_exe);
        run_look_vfx.has_side_effects = true;
        run_look_vfx.step.dependOn(&install_assets.step);
        run_look_vfx.addPassthruArgs();
        b.step("look-vfx", "Render VFX offscreen on dark stage (no ground/ui/terrain/audio): -- <hero>:<A|Q|W|E|R|hit> [mp4|png]").dependOn(&run_look_vfx.step);

        // Agent-native character anatomy & Genshin 3-render-2 studio (clean layered architecture under studio/).
        const studio_shader_names = [_][]const u8{ "toon.vert", "toon.frag", "outline.vert", "outline.frag", "overlay3d.vert", "overlay3d.frag", "skin_wrap.comp" };
        var studio_spvs: [studio_shader_names.len]std.Build.LazyPath = undefined;
        for (studio_shader_names, 0..) |sname, si| {
            const srun = b.addSystemCommand(&.{ b.fmt("{s}/bin/glslc", .{prefix}), "--target-env=vulkan1.3", "-O", "-MD", "-MF" });
            _ = srun.addDepFileOutputArg(b.fmt("studio_{s}.d", .{sname}));
            srun.addFileArg(b.path(b.fmt("studio/shaders/{s}", .{sname})));
            srun.addArg("-o");
            studio_spvs[si] = srun.addOutputFileArg(b.fmt("studio_{s}.spv", .{sname}));
        }
        const studio_c_mod = c.createModule();
        const win_vk_mod = b.createModule(.{ .root_source_file = b.path("src/win/vulkan.zig"), .target = target, .optimize = optimize });
        const ui_kit_mod = b.createModule(.{
            .root_source_file = b.path("src/ui_kit.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        });
        ui_kit_mod.addImport("c", studio_c_mod);
        ui_kit_mod.addImport("math", math_tgt);

        const studio_look_mod = b.createModule(.{
            .root_source_file = b.path("studio/src/entry_look.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        });
        studio_look_mod.addImport("c", studio_c_mod);
        studio_look_mod.addImport("win_vk", win_vk_mod);
        studio_look_mod.addImport("ui_kit", ui_kit_mod);
        studio_look_mod.addAnonymousImport("ui.vert", .{ .root_source_file = ui_vert_spv });
        studio_look_mod.addAnonymousImport("ui.frag", .{ .root_source_file = ui_frag_spv });
        for (studio_shader_names, studio_spvs) |sname, spv| studio_look_mod.addAnonymousImport(sname, .{ .root_source_file = spv });
        if (windows) {
            for ([_][]const u8{ "kernel32", "user32", "gdi32" }) |l| studio_look_mod.linkSystemLibrary(l, .{ .use_pkg_config = .no });
        } else if (!ios) {
            studio_look_mod.addLibraryPath(lib);
            studio_look_mod.addRPath(lib);
            studio_look_mod.linkSystemLibrary("vulkan", .{ .use_pkg_config = .no });
            for ([_][]const u8{ "CoreFoundation", "CoreGraphics", "CoreText" }) |f| studio_look_mod.linkFramework(f, .{});
        }
        const studio_look_exe = b.addExecutable(.{ .name = "studio-look", .root_module = studio_look_mod });
        const run_studio_look = b.addRunArtifact(studio_look_exe);
        run_studio_look.has_side_effects = true;
        run_studio_look.addPassthruArgs();
        b.step("studio-look", "Render character anatomy & 3-render-2 diagnostics -> zig-out/studio/*.png").dependOn(&run_studio_look.step);

        const win_win_mod = b.createModule(.{ .root_source_file = b.path("src/win/window.zig"), .target = target, .optimize = optimize });
        win_win_mod.addImport("c", studio_c_mod);
        const studio_view_mod = b.createModule(.{
            .root_source_file = b.path("studio/src/entry_view.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        });
        studio_view_mod.addImport("c", studio_c_mod);
        studio_view_mod.addImport("win_win", win_win_mod);
        studio_view_mod.addImport("ui_kit", ui_kit_mod);
        studio_view_mod.addAnonymousImport("ui.vert", .{ .root_source_file = ui_vert_spv });
        studio_view_mod.addAnonymousImport("ui.frag", .{ .root_source_file = ui_frag_spv });
        for (studio_shader_names, studio_spvs) |sname, spv| studio_view_mod.addAnonymousImport(sname, .{ .root_source_file = spv });
        if (windows) {
            for ([_][]const u8{ "kernel32", "user32", "gdi32", "imm32" }) |l| studio_view_mod.linkSystemLibrary(l, .{ .use_pkg_config = .no });
        } else if (!ios) {
            studio_view_mod.addLibraryPath(lib);
            studio_view_mod.addRPath(lib);
            studio_view_mod.linkSystemLibrary("glfw", .{ .use_pkg_config = .no });
            studio_view_mod.linkSystemLibrary("vulkan", .{ .use_pkg_config = .no });
            for ([_][]const u8{ "CoreFoundation", "CoreGraphics", "CoreText" }) |f| studio_view_mod.linkFramework(f, .{});
        }
        const studio_view_exe = b.addExecutable(.{ .name = "studio", .root_module = studio_view_mod });
        b.step("studio-build", "Compile interactive director viewer without launching GUI").dependOn(&studio_view_exe.step);
        const run_studio_view = b.addRunArtifact(studio_view_exe);
        run_studio_view.has_side_effects = true;
        run_studio_view.addPassthruArgs();
        b.step("studio", "Open interactive Genshin 3-render-2 director viewer").dependOn(&run_studio_view.step);

        // =====================================================================
        // Extreme-Performance Multi-Agent Micro-DLL Workbench:
        //   1) `zig build studio-host`: Builds ReleaseFast `studio-runner` + `studio-look` ONCE -> `zig-out/bin/`
        //   2) `zig build part -Dpart=<name> [-- preset --ref=... --quick --fast-img]`:
        //      Compiles ONLY 1 tiny single-part Debug DLL (zero Vulkan/c.h/shaders/UI/other parts -> ~1s!)
        //      and executes it inside the pre-built ReleaseFast `studio-runner` with cached L1/L2 BVH snapshots!
        // =====================================================================
        const host_opt: std.builtin.OptimizeMode = .fast;
        const host_win_vk_mod = b.createModule(.{ .root_source_file = b.path("src/win/vulkan.zig"), .target = target, .optimize = host_opt });
        const host_ui_kit_mod = b.createModule(.{
            .root_source_file = b.path("src/ui_kit.zig"),
            .target = target,
            .optimize = host_opt,
            .link_libc = true,
        });
        host_ui_kit_mod.addImport("c", studio_c_mod);
        host_ui_kit_mod.addImport("math", math_tgt_fast);

        const studio_runner_mod = b.createModule(.{
            .root_source_file = b.path("studio/src/entry_runner.zig"),
            .target = target,
            .optimize = host_opt,
            .link_libc = true,
        });
        studio_runner_mod.addImport("c", studio_c_mod);
        studio_runner_mod.addImport("win_vk", host_win_vk_mod);
        studio_runner_mod.addImport("ui_kit", host_ui_kit_mod);
        studio_runner_mod.addAnonymousImport("ui.vert", .{ .root_source_file = ui_vert_spv });
        studio_runner_mod.addAnonymousImport("ui.frag", .{ .root_source_file = ui_frag_spv });
        for (studio_shader_names, studio_spvs) |sname, spv| studio_runner_mod.addAnonymousImport(sname, .{ .root_source_file = spv });
        if (windows) {
            for ([_][]const u8{ "kernel32", "user32", "gdi32" }) |l| studio_runner_mod.linkSystemLibrary(l, .{ .use_pkg_config = .no });
        } else if (!ios) {
            studio_runner_mod.addLibraryPath(lib);
            studio_runner_mod.addRPath(lib);
            studio_runner_mod.linkSystemLibrary("vulkan", .{ .use_pkg_config = .no });
            for ([_][]const u8{ "CoreFoundation", "CoreGraphics", "CoreText" }) |f| studio_runner_mod.linkFramework(f, .{});
        }
        const studio_runner_exe = b.addExecutable(.{ .name = "studio-runner", .root_module = studio_runner_mod });
        const install_studio_runner = b.addInstallArtifact(studio_runner_exe, .{});

        // Also install ReleaseFast `studio-look` so `studio-runner` can auto-generate missing binary snapshots!
        const host_look_mod = b.createModule(.{
            .root_source_file = b.path("studio/src/entry_look.zig"),
            .target = target,
            .optimize = host_opt,
            .link_libc = true,
        });
        host_look_mod.addImport("c", studio_c_mod);
        host_look_mod.addImport("win_vk", host_win_vk_mod);
        host_look_mod.addImport("ui_kit", host_ui_kit_mod);
        host_look_mod.addAnonymousImport("ui.vert", .{ .root_source_file = ui_vert_spv });
        host_look_mod.addAnonymousImport("ui.frag", .{ .root_source_file = ui_frag_spv });
        for (studio_shader_names, studio_spvs) |sname, spv| host_look_mod.addAnonymousImport(sname, .{ .root_source_file = spv });
        if (windows) {
            for ([_][]const u8{ "kernel32", "user32", "gdi32" }) |l| host_look_mod.linkSystemLibrary(l, .{ .use_pkg_config = .no });
        } else if (!ios) {
            host_look_mod.addLibraryPath(lib);
            host_look_mod.addRPath(lib);
            host_look_mod.linkSystemLibrary("vulkan", .{ .use_pkg_config = .no });
            for ([_][]const u8{ "CoreFoundation", "CoreGraphics", "CoreText" }) |f| host_look_mod.linkFramework(f, .{});
        }
        const host_look_exe = b.addExecutable(.{ .name = "studio-look", .root_module = host_look_mod });
        const install_host_look = b.addInstallArtifact(host_look_exe, .{});

        const studio_host_step = b.step("studio-host", "Build & install ReleaseFast studio-runner + studio-look host binaries ONCE");
        studio_host_step.dependOn(&install_studio_runner.step);
        studio_host_step.dependOn(&install_host_look.step);

        // Single-Part Hot-Reload Micro-DLL (`zig build part -Dpart=muscle_arm -- male --ref=...`)
        const part_name = b.option([]const u8, "part", "Single anatomy/skin part for micro-DLL fast iteration") orelse "bone_skull";
        const default_part_opt: std.builtin.OptimizeMode = if (std.mem.startsWith(u8, part_name, "bone_") or std.mem.eql(u8, part_name, "skeleton")) .fast else .debug;
        const part_opt = b.option(std.builtin.OptimizeMode, "part-opt", "Optimize mode for micro-DLL (auto: fast for bone_* voxel SDF, debug for others)") orelse default_part_opt;
        const part_opts = b.addOptions();
        part_opts.addOption([]const u8, "part", part_name);

        const math_only_src = b.createModule(.{ .root_source_file = b.path("src/math.zig"), .target = target, .optimize = part_opt });
        const math_only_kit = b.createModule(.{ .root_source_file = b.path("studio/src/core/math_only_kit.zig"), .target = target, .optimize = part_opt });
        math_only_kit.addImport("math", math_only_src);

        const part_dll_mod = b.createModule(.{
            .root_source_file = b.path("studio/src/entry_part_dll.zig"),
            .target = target,
            .optimize = part_opt,
            .link_libc = true,
        });
        part_dll_mod.addImport("ui_kit", math_only_kit);
        part_dll_mod.addOptions("part_options", part_opts);

        const part_dll = b.addLibrary(.{
            .linkage = .dynamic,
            .name = b.fmt("part_{s}", .{part_name}),
            .root_module = part_dll_mod,
        });

        const host_exe_rel = if (windows) "zig-out/bin/studio-runner.exe" else "zig-out/bin/studio-runner";
        const look_exe_rel = if (windows) "zig-out/bin/studio-look.exe" else "zig-out/bin/studio-look";
        const run_part = b.addSystemCommand(&.{host_exe_rel});
        run_part.has_side_effects = true;
        run_part.addPrefixedFileArg("--dll=", part_dll.getEmittedBin());
        run_part.addArg(b.fmt("--part={s}", .{part_name}));
        run_part.addPassthruArgs();
        // Short-circuit: once `studio-runner` + `studio-look` are installed, `zig build part` NEVER touches c.h, shaders, or host!
        const host_exists = (if (std.Io.Dir.cwd().statFile(b.graph.io, host_exe_rel, .{})) |_| true else |_| false) and
            (if (std.Io.Dir.cwd().statFile(b.graph.io, look_exe_rel, .{})) |_| true else |_| false);
        if (!host_exists) {
            run_part.step.dependOn(studio_host_step);
        }
        b.step("part", "Ultra-fast single-part DLL build & inspect (zero Vulkan/host recompile): -Dpart=<name> -- [preset] [--ref=...]").dependOn(&run_part.step);
    }

    const sketch_mod = b.createModule(.{ .root_source_file = b.path("src/sketch.zig"), .target = host, .optimize = .fast });
    sketch_mod.addImport("math", math_host_fast);
    const sketch = b.addExecutable(.{ .name = "sketch", .root_module = sketch_mod });
    b.step("sketch", "Silhouette proposals -> zig-out/look/sketch.png").dependOn(&b.addRunArtifact(sketch).step);

    const vfxtex_mod = b.createModule(.{ .root_source_file = b.path("src/vfxtex_main.zig"), .target = host, .optimize = .fast });
    const vfxtex_exe = b.addExecutable(.{ .name = "vfxtex", .root_module = vfxtex_mod });
    const run_vfxtex = b.addRunArtifact(vfxtex_exe);
    run_vfxtex.addPassthruArgs();
    b.step("vfxtex", "Procedural VFX textures -> zig-out/look/vfxtex_<set>.png: -- [set|all]").dependOn(&run_vfxtex.step);

    const plan_mod = b.createModule(.{ .root_source_file = b.path("src/plan.zig"), .target = host, .optimize = .fast });
    plan_mod.addImport("math", math_host_fast);
    const plan = b.addExecutable(.{ .name = "plan", .root_module = plan_mod });
    const run_plan = b.addRunArtifact(plan);
    run_plan.has_side_effects = true;
    b.step("plan", "Map plan in flat values -> zig-out/look/plan.png").dependOn(&run_plan.step);

    const sim_mod = b.createModule(.{
        .root_source_file = b.path("src/headless.zig"),
        .target = target,
        .optimize = .fast,
    });
    sim_mod.addImport("math", math_tgt_fast);
    const sim = b.addExecutable(.{ .name = "moba-sim", .root_module = sim_mod });
    const run_sim = b.addRunArtifact(sim);
    run_sim.addPassthruArgs();
    b.step("sim", "Run headless bot matches: -- [seeds] [max_minutes]").dependOn(&run_sim.step);

    const simbench_mod = b.createModule(.{
        .root_source_file = b.path("src/simbench.zig"),
        .target = target,
        .optimize = .fast,
    });
    simbench_mod.addImport("math", math_tgt_fast);
    const simbench = b.addExecutable(.{ .name = "moba-simbench", .root_module = simbench_mod });
    const run_simbench = b.addRunArtifact(simbench);
    run_simbench.addPassthruArgs();
    b.step("simbench", "Sim throughput: -- [threads] [ticks_per_thread] [verify]").dependOn(&run_simbench.step);

    // RL environment: a shared library for python/moonrl (docs/rl.md) and its Zig-side benchmark.
    const rl_lib_mod = b.createModule(.{
        .root_source_file = b.path("src/rl_capi.zig"),
        .target = target,
        .optimize = .fast,
        .link_libc = true,
    });
    rl_lib_mod.addImport("math", math_tgt_fast);
    const rl_lib = b.addLibrary(.{ .linkage = .dynamic, .name = "moonrl", .root_module = rl_lib_mod });
    b.step("rl", "RL environment library -> zig-out/lib/libmoonrl.{dylib,so}").dependOn(&b.addInstallArtifact(rl_lib, .{}).step);
    const rl_bench_mod = b.createModule(.{
        .root_source_file = b.path("src/rl_bench.zig"),
        .target = target,
        .optimize = .fast,
        .link_libc = true,
    });
    rl_bench_mod.addImport("math", math_tgt_fast);
    const rl_bench = b.addExecutable(.{ .name = "moba-rl-bench", .root_module = rl_bench_mod });
    const run_rl_bench = b.addRunArtifact(rl_bench);
    run_rl_bench.addPassthruArgs();
    b.step("rl-bench", "RL SOLO (riven vs darius) throughput & replay check: -- [envs] [threads] [steps] [frameskip]; -- replay [envs] [minutes]").dependOn(&run_rl_bench.step);

    const test_fast_cfg = b.addOptions();
    test_fast_cfg.addOption(bool, "slow", false);
    const test_mod = b.createModule(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    test_mod.addOptions("test_config", test_fast_cfg);
    test_mod.addImport("math", math_tgt);
    test_mod.addImport("studio_bake", bake_tgt);
    const tests = b.addTest(.{ .root_module = test_mod });
    const run_tests = b.addRunArtifact(tests);
    b.step("test", "Run fast unit tests").dependOn(&run_tests.step);

    const test_slow_cfg = b.addOptions();
    test_slow_cfg.addOption(bool, "slow", true);
    const test_slow_mod = b.createModule(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = .fast,
    });
    test_slow_mod.addOptions("test_config", test_slow_cfg);
    test_slow_mod.addImport("math", math_tgt_fast);
    test_slow_mod.addImport("studio_bake", bake_tgt_fast);
    const tests_slow = b.addTest(.{ .root_module = test_slow_mod });
    const run_tests_slow = b.addRunArtifact(tests_slow);
    b.step("test-slow", "Run heavy simulation, replay and fuzz tests (fast build)").dependOn(&run_tests_slow.step);

    const lint = b.addExecutable(.{ .name = "lint", .root_module = b.createModule(.{ .root_source_file = b.path("src/lint.zig"), .target = host }) });
    const run_lint = b.addRunArtifact(lint);
    run_lint.has_side_effects = true;
    b.step("lint", "Style and docs consistency rules").dependOn(&run_lint.step);

    const deps = b.addExecutable(.{ .name = "deps", .root_module = b.createModule(.{ .root_source_file = b.path("src/deps.zig"), .target = host }) });
    const run_deps = b.addRunArtifact(deps);
    run_deps.has_side_effects = true;
    run_deps.addPassthruArgs();
    b.step("deps", "src/sim import cycles: -- [edges]").dependOn(&run_deps.step);

    const vfx_check_mod = b.createModule(.{ .root_source_file = b.path("src/vfx_check.zig"), .target = host });
    vfx_check_mod.addImport("math", math_host_dbg);
    const vfx_check = b.addExecutable(.{ .name = "vfx-check", .root_module = vfx_check_mod });
    const install_vfx_check = b.addInstallArtifact(vfx_check, .{});
    const run_vfx_check = b.addRunArtifact(vfx_check);
    run_vfx_check.has_side_effects = true;
    const check_vfx_step = b.step("check-vfx", "Validate all assets/vfx/*.zon recipes and motif uniqueness");
    check_vfx_step.dependOn(&install_vfx_check.step);
    check_vfx_step.dependOn(&run_vfx_check.step);

    const symbols = b.addExecutable(.{ .name = "symbols", .root_module = b.createModule(.{ .root_source_file = b.path("src/symbols.zig"), .target = host }) });
    const run_symbols = b.addRunArtifact(symbols);
    run_symbols.has_side_effects = true;
    b.step("symbols", "Regenerate docs/symbols.md").dependOn(&run_symbols.step);
    const run_symbols_check = b.addRunArtifact(symbols);
    run_symbols_check.has_side_effects = true;
    run_symbols_check.addArgs(&.{ "--check", "docs/symbols.md" });

    const net_mod = b.createModule(.{ .root_source_file = b.path("src/net_main.zig"), .target = target, .optimize = .safe });
    net_mod.addImport("math", math_tgt_safe);
    const net = b.addExecutable(.{ .name = "moba-net", .root_module = net_mod });
    const run_net = b.addRunArtifact(net);
    run_net.addPassthruArgs();
    b.step("net", "Protocol tools, JSON on stdout: -- fingerprint|record|verify|bench").dependOn(&run_net.step);

    const release = b.addExecutable(.{ .name = "moba-release", .root_module = b.createModule(.{ .root_source_file = b.path("src/release_main.zig"), .target = host, .optimize = .safe }) });
    const run_release = b.addRunArtifact(release);
    run_release.addPassthruArgs();
    b.step("release", "Signing key and update packages: -- keygen|pack").dependOn(&run_release.step);

    const gamed_mod = b.createModule(.{ .root_source_file = b.path("src/gamed_main.zig"), .target = target, .optimize = .safe, .strip = if (stripped) true else null });
    gamed_mod.addImport("math", math_tgt_safe);
    const gamed = b.addExecutable(.{ .name = "moba-gamed", .root_module = gamed_mod });
    const install_gamed = b.addInstallArtifact(gamed, .{});
    b.step("gamed", "Build the dedicated game server (add -Dtarget=x86_64-linux-musl for the VPS)").dependOn(&install_gamed.step);
    b.step("net-tools", "Install moba-net for scripts that run it directly").dependOn(&b.addInstallArtifact(net, .{}).step);

    const proto_mod = b.createModule(.{ .root_source_file = b.path("src/proto_main.zig"), .target = host });
    proto_mod.addImport("math", math_host_dbg);
    const proto = b.addExecutable(.{ .name = "proto", .root_module = proto_mod });
    const run_proto = b.addRunArtifact(proto);
    run_proto.has_side_effects = true;
    const argon2 = b.addExecutable(.{ .name = "argon2", .root_module = b.createModule(.{ .root_source_file = b.path("src/argon2_wasm.zig"), .target = b.resolveTargetQuery(.{ .cpu_arch = .wasm32, .os_tag = .freestanding }), .optimize = .small }) });
    argon2.entry = .disabled;
    argon2.rdynamic = true;
    const copy_argon2 = b.addUpdateSourceFiles();
    copy_argon2.addCopyFileToSource(argon2.getEmittedBin(), "web/server/src/auth/argon2.wasm");
    run_proto.step.dependOn(&copy_argon2.step);
    b.step("proto", "Regenerate web/proto/gen.ts from src/net/api.zig").dependOn(&run_proto.step);
    const run_proto_check = b.addRunArtifact(proto);
    run_proto_check.has_side_effects = true;
    run_proto_check.addArg("--check");
    const run_proto_ts = b.addSystemCommand(&.{ "node", "--test", "web/proto/proto.test.ts" });
    run_proto_ts.has_side_effects = true;
    run_proto_ts.step.dependOn(&run_proto_check.step);

    // Everything that builds without a GPU toolchain: what Linux CI and the game server need.
    const core = b.step("check-core", "Simulation, protocol and docs checks; no graphics dependencies");
    core.dependOn(&run_tests.step);
    core.dependOn(&run_lint.step);
    core.dependOn(&run_symbols_check.step);
    core.dependOn(&run_proto_ts.step);
    core.dependOn(&net.step);
    core.dependOn(&gamed.step);
    core.dependOn(&release.step);
    core.dependOn(&run_vfx_check.step);

    const check = b.step("check", "Everything cheap: build + fast test + lint");
    check.dependOn(b.getInstallStep());
    check.dependOn(core);

    const check_ui = b.step("check-ui", "Client build + lint + symbols + check-vfx; skip sim/net tests");
    check_ui.dependOn(b.getInstallStep());
    check_ui.dependOn(&run_lint.step);
    check_ui.dependOn(&run_vfx_check.step);
    check_ui.dependOn(&run_symbols_check.step);
}
