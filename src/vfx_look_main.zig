//! Standalone VFX + character stage renderer: only assets.bin and 3D/VFX/bloom shaders (no ground/ui/terrain/audio).
//! `zig build look-vfx -- <hero>:<A|Q|W|E|R|hit> [mp4|png]` -> zig-out/look/vfx_<hero>_<skill>.<mp4|png>
const std = @import("std");
const c = @import("c");
const math = @import("math");
const style = @import("style.zig");
const assets = @import("assets.zig");
const sk = @import("skeleton.zig");
const game = @import("sim/game.zig");
const state = @import("view_state.zig");
const anim = @import("anim.zig");
const vfx = @import("vfx.zig");
const vfx_zon = @import("vfx_zon.zig");
const zon_play = @import("vfx_zon_play.zig");
const vfx_sim_fx = @import("vfx_sim_fx.zig");
const scene = @import("gfx/scene.zig");
const Builder = @import("gfx/builder.zig").Builder;
const sync = @import("gfx/sync.zig");
const vk = @import("gfx/vk.zig");
const offscreen = @import("gfx/offscreen.zig");
const vfx_pass = @import("gfx/vfx_pass.zig");
const VfxTex = @import("gfx/vfxtex_gpu.zig").Gpu;
const skin_pass = @import("gfx/skin_pass.zig");
const png = @import("gfx/png.zig");
const Video = @import("gfx/video.zig").Video;

const W: u32 = 1280;
const H: u32 = 720;
const samples: u32 = c.VK_SAMPLE_COUNT_4_BIT;
const shadow_size: u32 = 2048;
const bloom_levels: usize = skin_pass.bloom_levels;
const ground_w: u32 = 592;
const ground_h: u32 = 1184;
const dt: f32 = 1.0 / 60.0;
const arena: f32 = 39;

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Kind = game.data.HeroKind;

fn u(x: f32, y: f32) Vec2 {
    const k: f32 = 14000.0 / 106.0;
    return .{ .x = x * k, .y = y * k };
}

const Skill = enum { A, Q, W, E, R, hit };
const Mode = enum { mp4, png };

const CliOpts = struct {
    mode: Mode = .mp4,
    dur: ?f32 = null,
    zoom: ?f32 = null,
    cam: ?Vec2 = null,
    aim: ?Vec2 = null,
    tgt: [2]Vec2 = .{ .{}, .{} },
    n_tgt: usize = 0,
    recasts: [8]f32 = @splat(0),
    n_recast: usize = 0,
    slow: f32 = 1.0,
    ss: ?f32 = null,
    to: ?f32 = null,
    out: ?[]const u8 = null,
    attack_t: ?f32 = null,
    kill_summon_t: ?f32 = null,
    lethal_t: ?f32 = null,
    lethal_ally_t: ?f32 = null,
    ally: ?Vec2 = null,
    form: ?u8 = null,
    target_hp: ?f32 = null,
    combos: [8]struct { slot: u8 = 0, t: f32 = 0 } = @splat(.{}),
    n_combo: usize = 0,
};

fn parsePair(s: []const u8) !Vec2 {
    var it = std.mem.splitScalar(u8, s, ',');
    const x = try std.fmt.parseFloat(f32, std.mem.trim(u8, it.first(), " "));
    const y = if (it.next()) |ys| try std.fmt.parseFloat(f32, std.mem.trim(u8, ys, " ")) else 0.0;
    return .{ .x = x, .y = y };
}

fn parseCliOpts(args: anytype) !CliOpts {
    var o: CliOpts = .{};
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "png")) {
            o.mode = .png;
        } else if (std.mem.eql(u8, arg, "mp4")) {
            o.mode = .mp4;
        } else if (std.mem.startsWith(u8, arg, "--dur=")) {
            o.dur = try std.fmt.parseFloat(f32, arg["--dur=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--zoom=")) {
            o.zoom = try std.fmt.parseFloat(f32, arg["--zoom=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--cam=")) {
            o.cam = try parsePair(arg["--cam=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--aim=")) {
            o.aim = try parsePair(arg["--aim=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--slow=")) {
            o.slow = try std.fmt.parseFloat(f32, arg["--slow=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--ss=")) {
            o.ss = try std.fmt.parseFloat(f32, arg["--ss=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--to=")) {
            o.to = try std.fmt.parseFloat(f32, arg["--to=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--out=")) {
            o.out = arg["--out=".len..];
        } else if (std.mem.startsWith(u8, arg, "--attack=")) {
            o.attack_t = try std.fmt.parseFloat(f32, arg["--attack=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--kill-summon=")) {
            o.kill_summon_t = try std.fmt.parseFloat(f32, arg["--kill-summon=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--lethal=")) {
            o.lethal_t = try std.fmt.parseFloat(f32, arg["--lethal=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--lethal-ally=")) {
            o.lethal_ally_t = try std.fmt.parseFloat(f32, arg["--lethal-ally=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--ally=")) {
            o.ally = try parsePair(arg["--ally=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--form=")) {
            o.form = try std.fmt.parseInt(u8, arg["--form=".len..], 10);
        } else if (std.mem.startsWith(u8, arg, "--target-hp=")) {
            o.target_hp = try std.fmt.parseFloat(f32, arg["--target-hp=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--combo=")) {
            var it = std.mem.splitScalar(u8, arg["--combo=".len..], ',');
            while (it.next()) |part| {
                if (part.len == 0 or o.n_combo >= 8) break;
                var sep = std.mem.splitScalar(u8, std.mem.trim(u8, part, " "), '@');
                const ss = sep.first();
                const ts = sep.next() orelse return error.InvalidComboArg;
                const slot: u8 = if (std.ascii.eqlIgnoreCase(ss, "Q")) 0 else if (std.ascii.eqlIgnoreCase(ss, "W")) 1 else if (std.ascii.eqlIgnoreCase(ss, "E")) 2 else if (std.ascii.eqlIgnoreCase(ss, "R")) 3 else try std.fmt.parseInt(u8, ss, 10);
                const ct = try std.fmt.parseFloat(f32, std.mem.trim(u8, ts, " "));
                o.combos[o.n_combo] = .{ .slot = slot, .t = ct };
                o.n_combo += 1;
            }
        } else if (std.mem.startsWith(u8, arg, "--target=")) {
            var it = std.mem.splitScalar(u8, arg["--target=".len..], ';');
            o.n_tgt = 0;
            while (it.next()) |part| {
                if (part.len == 0 or o.n_tgt >= 2) break;
                o.tgt[o.n_tgt] = try parsePair(part);
                o.n_tgt += 1;
            }
        } else if (std.mem.startsWith(u8, arg, "--recast=")) {
            var it = std.mem.splitScalar(u8, arg["--recast=".len..], ',');
            o.n_recast = 0;
            while (it.next()) |part| {
                if (part.len == 0 or o.n_recast >= 8) break;
                o.recasts[o.n_recast] = try std.fmt.parseFloat(f32, std.mem.trim(u8, part, " "));
                o.n_recast += 1;
            }
        }
    }
    return o;
}

fn parseSpec(spec: []const u8) !struct { kind: Kind, skill: Skill, name: []const u8 } {
    var it = std.mem.splitScalar(u8, spec, ':');
    const hs = it.first();
    const ss = it.next() orelse "Q";
    const kind = std.meta.stringToEnum(Kind, hs) orelse return error.UnknownHero;
    const skill: Skill = if (std.ascii.eqlIgnoreCase(ss, "A")) .A else if (std.ascii.eqlIgnoreCase(ss, "Q")) .Q else if (std.ascii.eqlIgnoreCase(ss, "W")) .W else if (std.ascii.eqlIgnoreCase(ss, "E")) .E else if (std.ascii.eqlIgnoreCase(ss, "R")) .R else if (std.ascii.eqlIgnoreCase(ss, "hit")) .hit else return error.UnknownSkill;
    return .{ .kind = kind, .skill = skill, .name = ss };
}

fn loadAssets(gpa: std.mem.Allocator, io: std.Io) ![]u8 {
    const dir = try std.process.executableDirPathAlloc(io, gpa);
    defer gpa.free(dir);
    for ([_][]const u8{ "", ".." }) |up| {
        const p = try std.fs.path.join(gpa, &.{ dir, up, "assets.bin" });
        defer gpa.free(p);
        return std.Io.Dir.cwd().readFileAlloc(io, p, gpa, .unlimited) catch continue;
    }
    return std.Io.Dir.cwd().readFileAlloc(io, "zig-out/assets.bin", gpa, .unlimited);
}

fn u8c(x: f32) u8 {
    return @intFromFloat(std.math.clamp(x, 0, 1) * 255);
}

const Gpu = struct {
    off: *offscreen.Offscreen,
    dsl: c.VkDescriptorSetLayout,
    post_dsl: c.VkDescriptorSetLayout,
    layout: c.VkPipelineLayout,
    dpool: c.VkDescriptorPool,
    post_pool: c.VkDescriptorPool,
    dset: c.VkDescriptorSet,
    post_sets: [bloom_levels + 2]c.VkDescriptorSet,
    smp: c.VkSampler,
    shadow_smp: c.VkSampler,
    shadow: vk.Image,
    msaa: vk.Image,
    hdr: vk.Image,
    depth: vk.Image,
    bloom: [bloom_levels]vk.Image,
    ground: vk.Image,
    fog: vk.Image,
    font: vk.Image,
    vfxtex: VfxTex,
    geo: vk.Buffer,
    heads: [assets.named * 2]sk.Header,
    stage_head: sk.Header,
    index_off: u64,
    uniform: vk.Buffer,
    decals: vk.Buffer,
    particles: vk.Buffer,
    ribbons: vk.Buffer,
    skinned: vk.Buffer,
    bones: vk.Buffer,
    stage_inst: vk.Buffer,
    vfx: vfx_pass.Pipelines,
    skin: skin_pass.Pipelines,

    fn init(gpa: std.mem.Allocator, io: std.Io, off: *offscreen.Offscreen) !Gpu {
        const dev = off.dev;
        const mp = off.mp;
        var g: Gpu = undefined;
        g.off = off;

        const blob = try loadAssets(gpa, io);
        defer gpa.free(blob);
        const hs = assets.named * 2 * @sizeOf(sk.Header);
        @memcpy(std.mem.sliceAsBytes(&g.heads), blob[0..hs]);
        var nv: u32 = 0;
        var ni: u32 = 0;
        for (g.heads) |h| {
            nv += h.vertex_count;
            ni += h.index_count;
        }
        const vs = @sizeOf(sk.Vertex);
        const sv = style.night;
        const col_u8 = [4]u8{ u8c(sv[0]), u8c(sv[1]), u8c(sv[2]), 0 };
        const fam_porcelain: u8 = @intFromEnum(style.Family.porcelain);
        const mat_u8 = [4]u8{ 0, 230, 255, 128 };
        const quad_verts = [_]sk.Vertex{
            .{ .p = .{ -20, 0, 20 }, .n = .{ 0, 1, 0 }, .color = col_u8, .mat = mat_u8, .bones = .{ 0, 0, 0, fam_porcelain }, .weights = .{ 255, 0, 0, 0 } },
            .{ .p = .{ 170, 0, 20 }, .n = .{ 0, 1, 0 }, .color = col_u8, .mat = mat_u8, .bones = .{ 0, 0, 0, fam_porcelain }, .weights = .{ 255, 0, 0, 0 } },
            .{ .p = .{ 170, 0, -170 }, .n = .{ 0, 1, 0 }, .color = col_u8, .mat = mat_u8, .bones = .{ 0, 0, 0, fam_porcelain }, .weights = .{ 255, 0, 0, 0 } },
            .{ .p = .{ -20, 0, -170 }, .n = .{ 0, 1, 0 }, .color = col_u8, .mat = mat_u8, .bones = .{ 0, 0, 0, fam_porcelain }, .weights = .{ 255, 0, 0, 0 } },
        };
        const quad_idx = [_]u32{ nv + 0, nv + 1, nv + 2, nv + 0, nv + 2, nv + 3 };
        g.stage_head = .{ .first_index = ni, .index_count = 6, .first_vertex = nv, .vertex_count = 4 };
        g.index_off = @as(u64, nv + 4) * vs;
        g.geo = try vk.createBuffer(dev, mp, blob.len - hs + @sizeOf(@TypeOf(quad_verts)) + @sizeOf(@TypeOf(quad_idx)), c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT | c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT);
        const vbytes = blob[hs..][0 .. nv * vs];
        const ibytes = blob[hs + nv * vs ..];
        var o: usize = 0;
        for ([_][]const u8{ vbytes, std.mem.asBytes(&quad_verts), ibytes, std.mem.asBytes(&quad_idx) }) |part| {
            @memcpy(g.geo.ptr[o..][0..part.len], part);
            o += part.len;
        }

        const col = c.VK_IMAGE_ASPECT_COLOR_BIT;
        g.shadow = try vk.createImage(dev, mp, shadow_size, shadow_size, skin_pass.depth_format, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT, 1, c.VK_IMAGE_ASPECT_DEPTH_BIT);
        const rt = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT;
        g.hdr = try vk.createImage(dev, mp, W, H, skin_pass.hdr_format, rt, 1, col);
        g.msaa = try vk.createImage(dev, mp, W, H, skin_pass.hdr_format, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, samples, col);
        g.depth = try vk.createImage(dev, mp, W, H, skin_pass.depth_format, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT, samples, c.VK_IMAGE_ASPECT_DEPTH_BIT);
        const ext = c.VkExtent2D{ .width = W, .height = H };
        for (0..bloom_levels) |i| {
            const be = skin_pass.bloomExtent(ext, i);
            g.bloom[i] = try vk.createImage(dev, mp, be.width, be.height, skin_pass.hdr_format, rt, 1, col);
        }
        g.ground = try vk.createImage(dev, mp, ground_w, ground_h, c.VK_FORMAT_R8G8B8A8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col);
        g.fog = try vk.createImage(dev, mp, scene.fog_side, scene.fog_side, c.VK_FORMAT_R8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col);
        g.font = try vk.createImage(dev, mp, 1, 1, c.VK_FORMAT_R8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col);

        var si: c.VkSamplerCreateInfo = .{
            .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO,
            .magFilter = c.VK_FILTER_LINEAR,
            .minFilter = c.VK_FILTER_LINEAR,
            .addressModeU = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
            .addressModeV = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
            .addressModeW = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
        };
        try vk.check(c.vkCreateSampler(dev, &si, null, &g.smp));
        si.compareEnable = 1;
        si.compareOp = c.VK_COMPARE_OP_LESS_OR_EQUAL;
        try vk.check(c.vkCreateSampler(dev, &si, null, &g.shadow_smp));

        g.vfxtex = try VfxTex.init(gpa, dev, mp);
        var binds: [7]c.VkDescriptorSetLayoutBinding = undefined;
        for (&binds, 0..) |*b, i| b.* = .{
            .binding = @intCast(i),
            .descriptorType = if (i == 0) c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER else if (i == 4) c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER else c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        };
        try vk.check(c.vkCreateDescriptorSetLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = binds.len, .pBindings = &binds }, null, &g.dsl));
        var pb: [2]c.VkDescriptorSetLayoutBinding = undefined;
        for (&pb, 0..) |*b, i| b.* = .{ .binding = @intCast(i), .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT };
        try vk.check(c.vkCreateDescriptorSetLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = 2, .pBindings = &pb }, null, &g.post_dsl));

        const layouts = [_]c.VkDescriptorSetLayout{ g.dsl, g.post_dsl };
        const range: c.VkPushConstantRange = .{ .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT, .offset = 0, .size = 4 };
        try vk.check(c.vkCreatePipelineLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 2, .pSetLayouts = &layouts, .pushConstantRangeCount = 1, .pPushConstantRanges = &range }, null, &g.layout));

        const sizes = [_]c.VkDescriptorPoolSize{
            .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1 },
            .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 5 },
            .{ .type = c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 1 },
        };
        try vk.check(c.vkCreateDescriptorPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = 1, .poolSizeCount = sizes.len, .pPoolSizes = &sizes }, null, &g.dpool));
        try vk.check(c.vkAllocateDescriptorSets(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = g.dpool, .descriptorSetCount = 1, .pSetLayouts = &g.dsl }, &g.dset));
        const ps_sz: c.VkDescriptorPoolSize = .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = g.post_sets.len * 2 };
        try vk.check(c.vkCreateDescriptorPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = g.post_sets.len, .poolSizeCount = 1, .pPoolSizes = &ps_sz }, null, &g.post_pool));
        for (&g.post_sets) |*s| try vk.check(c.vkAllocateDescriptorSets(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = g.post_pool, .descriptorSetCount = 1, .pSetLayouts = &g.post_dsl }, s));

        g.uniform = try vk.createBuffer(dev, mp, @sizeOf(scene.FrameUniform), c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT);
        g.decals = try vk.createBuffer(dev, mp, @sizeOf(scene.Decal) * vfx_pass.max_decals, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
        g.particles = try vk.createBuffer(dev, mp, @sizeOf(scene.Particle) * vfx_pass.max_particles, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
        g.ribbons = try vk.createBuffer(dev, mp, @sizeOf(scene.Ribbon) * vfx_pass.max_ribbons, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
        g.skinned = try vk.createBuffer(dev, mp, @sizeOf(scene.Skinned) * skin_pass.max_skinned, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
        g.bones = try vk.createBuffer(dev, mp, @sizeOf(Mat4) * skin_pass.max_bones, c.VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
        g.stage_inst = try vk.createBuffer(dev, mp, @sizeOf(scene.Skinned), c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);

        const bi: c.VkDescriptorBufferInfo = .{ .buffer = g.uniform.buf, .range = @sizeOf(scene.FrameUniform) };
        const bb: c.VkDescriptorBufferInfo = .{ .buffer = g.bones.buf, .range = @sizeOf(Mat4) * skin_pass.max_bones };
        const ro = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
        const ii = [_]c.VkDescriptorImageInfo{
            .{ .sampler = g.smp, .imageView = g.ground.view, .imageLayout = ro },
            .{ .sampler = g.shadow_smp, .imageView = g.shadow.view, .imageLayout = ro },
            .{ .sampler = g.smp, .imageView = g.font.view, .imageLayout = ro },
            .{ .sampler = g.smp, .imageView = g.fog.view, .imageLayout = ro },
            g.vfxtex.info(),
        };
        var ws: [7]c.VkWriteDescriptorSet = undefined;
        for (&ws, 0..) |*w, i| w.* = .{
            .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
            .dstSet = g.dset,
            .dstBinding = @intCast(i),
            .descriptorCount = 1,
            .descriptorType = binds[i].descriptorType,
            .pBufferInfo = if (i == 0) &bi else if (i == 4) &bb else null,
            .pImageInfo = if (i > 0 and i < 4) &ii[i - 1] else if (i == 5) &ii[3] else if (i == 6) &ii[4] else null,
        };
        c.vkUpdateDescriptorSets(dev, 7, &ws, 0, null);
        skin_pass.updatePostSets(dev, g.smp, g.hdr, &g.bloom, &g.post_sets);

        g.vfx = try vfx_pass.createPipelines(dev, g.layout, skin_pass.hdr_format, skin_pass.depth_format, samples, .{
            .decal_vs = @embedFile("decal.vert"),
            .decal_fs = @embedFile("decal.frag"),
            .particle_vs = @embedFile("particle.vert"),
            .particle_fs = @embedFile("particle.frag"),
            .ribbon_vs = @embedFile("ribbon.vert"),
            .ribbon_fs = @embedFile("ribbon.frag"),
        });
        g.skin = try skin_pass.createPipelines(dev, g.layout, offscreen.format, samples, false, .{
            .skin_vs = @embedFile("skin.vert"),
            .skin_fs = @embedFile("skin.frag"),
            .shadow_vs = @embedFile("skin_shadow.vert"),
            .full_vs = @embedFile("full.vert"),
            .down_fs = @embedFile("down.frag"),
            .up_fs = @embedFile("up.frag"),
            .composite_fs = @embedFile("composite.frag"),
        });

        // Upload flat y=0 ground height field (64,0 -> 0x4000 -> 0.0m) + full-sight fog + 1x1 dummy font.
        const g_st = try vk.createBuffer(dev, mp, ground_w * ground_h * 4, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        defer vk.destroyBuffer(dev, g_st);
        const half = ground_w * ground_w * 4;
        @memset(g_st.ptr[0..half], 0);
        for (0..ground_w * ground_w) |i| g_st.ptr[half + i * 4 ..][0..4].* = .{ 64, 0, 255, 0 };
        const fog_st = try vk.createBuffer(dev, mp, scene.fog_side * scene.fog_side, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        defer vk.destroyBuffer(dev, fog_st);
        @memset(fog_st.ptr[0 .. scene.fog_side * scene.fog_side], 255);
        const fnt_st = try vk.createBuffer(dev, mp, 1, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        defer vk.destroyBuffer(dev, fnt_st);
        fnt_st.ptr[0] = 0;

        const cmd = try off.begin();
        sync.toDst(cmd, g.ground.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
        sync.copyToImage(cmd, g_st.buf, g.ground.img, ground_w, 0, ground_h);
        sync.toRead(cmd, g.ground.img);
        sync.toDst(cmd, g.fog.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
        sync.copyToImage(cmd, fog_st.buf, g.fog.img, scene.fog_side, 0, scene.fog_side);
        sync.toRead(cmd, g.fog.img);
        sync.toDst(cmd, g.font.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
        sync.copyToImage(cmd, fnt_st.buf, g.font.img, 1, 0, 1);
        sync.toRead(cmd, g.font.img);
        g.vfxtex.record(cmd);
        try off.submit();
        _ = c.vkDeviceWaitIdle(dev);
        g.vfxtex.dropStaging(dev);
        return g;
    }

    fn deinit(g: *Gpu) void {
        const dev = g.off.dev;
        _ = c.vkDeviceWaitIdle(dev);
        g.vfx.deinit(dev);
        g.skin.deinit(dev);
        for ([_]vk.Buffer{ g.geo, g.uniform, g.decals, g.particles, g.ribbons, g.skinned, g.bones, g.stage_inst }) |b| vk.destroyBuffer(dev, b);
        for ([_]vk.Image{ g.shadow, g.msaa, g.hdr, g.depth, g.ground, g.fog, g.font }) |im| vk.destroyImage(dev, im);
        for (g.bloom) |im| vk.destroyImage(dev, im);
        g.vfxtex.deinit(dev);
        c.vkDestroySampler(dev, g.smp, null);
        c.vkDestroySampler(dev, g.shadow_smp, null);
        c.vkDestroyDescriptorPool(dev, g.dpool, null);
        c.vkDestroyDescriptorPool(dev, g.post_pool, null);
        c.vkDestroyDescriptorSetLayout(dev, g.dsl, null);
        c.vkDestroyDescriptorSetLayout(dev, g.post_dsl, null);
        c.vkDestroyPipelineLayout(dev, g.layout, null);
    }

    fn render(g: *Gpu, s: *scene.Scene, pending_vfx: []const vfx_zon.Manager.DirtyUpload, bgra: []u8) !void {
        @memcpy(g.uniform.ptr[0..@sizeOf(scene.FrameUniform)], std.mem.asBytes(&s.uniform));
        const nd = @min(s.decals.items.len, vfx_pass.max_decals);
        const db = std.mem.sliceAsBytes(s.decals.items[0..nd]);
        @memcpy(g.decals.ptr[0..db.len], db);
        var ns: usize = 0;
        const sp: [*]scene.Skinned = @ptrCast(@alignCast(g.skinned.ptr));
        for (&s.skinned) |*l| {
            l.items.len = @min(l.items.len, skin_pass.max_skinned - ns);
            @memcpy(sp[ns..][0..l.items.len], l.items);
            ns += l.items.len;
        }
        const nb = @min(s.bones.items.len, skin_pass.max_bones - 1);
        const bn = std.mem.sliceAsBytes(s.bones.items[0..nb]);
        @memcpy(g.bones.ptr[0..bn.len], bn);
        const id_m = Mat4.identity;
        @memcpy((g.bones.ptr + bn.len)[0..@sizeOf(Mat4)], std.mem.asBytes(&id_m));
        const st_inst: scene.Skinned = .{ .inst = .{ @floatFromInt(nb), 0, 0, 0 }, .team = .{ 1, 1, 1, 1 } };
        @memcpy(g.stage_inst.ptr[0..@sizeOf(scene.Skinned)], std.mem.asBytes(&st_inst));

        const pn = vfx_pass.uploadParticles(g.particles.ptr, s);
        const nr = @min(s.ribbons.items.len, vfx_pass.max_ribbons);
        const rb = std.mem.sliceAsBytes(s.ribbons.items[0..nr]);
        @memcpy(g.ribbons.ptr[0..rb.len], rb);

        const cmd = try g.off.begin();
        for (pending_vfx) |pv| g.vfxtex.recordSlotUpload(cmd, pv.slot, pv.bytes);
        c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, g.layout, 0, 1, &g.dset, 0, null);

        sync.barrier(cmd, g.shadow.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, .{ .stage = sync.s_frag.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, sync.s_depth);
        {
            const da: c.VkRenderingAttachmentInfo = .{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO, .imageView = g.shadow.view, .imageLayout = sync.s_depth.layout, .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR, .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE, .clearValue = .{ .depthStencil = .{ .depth = 1, .stencil = 0 } } };
            const ri: c.VkRenderingInfo = .{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO, .renderArea = .{ .extent = .{ .width = shadow_size, .height = shadow_size } }, .layerCount = 1, .pDepthAttachment = &da };
            c.vkCmdBeginRendering(cmd, &ri);
            sync.setViewport(cmd, shadow_size, shadow_size);
            skin_pass.drawSkinned(cmd, g.skin.shadow, g.geo.buf, g.index_off, g.skinned.buf, &g.heads, s, true);
            c.vkCmdEndRendering(cmd);
        }
        sync.barrier(cmd, g.shadow.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, sync.s_depth, sync.s_frag);

        const se = c.VkExtent2D{ .width = W, .height = H };
        sync.barrier(cmd, g.hdr.img, c.VK_IMAGE_ASPECT_COLOR_BIT, .{ .stage = sync.s_frag.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, sync.s_color);
        sync.barrier(cmd, g.msaa.img, c.VK_IMAGE_ASPECT_COLOR_BIT, sync.undef(sync.s_color), sync.s_color);
        sync.barrier(cmd, g.depth.img, c.VK_IMAGE_ASPECT_DEPTH_BIT, sync.undef(sync.s_depth), sync.s_depth);
        {
            const ca: c.VkRenderingAttachmentInfo = .{
                .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
                .imageView = g.msaa.view,
                .imageLayout = sync.s_color.layout,
                .resolveMode = c.VK_RESOLVE_MODE_AVERAGE_BIT,
                .resolveImageView = g.hdr.view,
                .resolveImageLayout = sync.s_color.layout,
                .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
                .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
                .clearValue = .{ .color = .{ .float32 = style.clear_col } },
            };
            const da: c.VkRenderingAttachmentInfo = .{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO, .imageView = g.depth.view, .imageLayout = sync.s_depth.layout, .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR, .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE, .clearValue = .{ .depthStencil = .{ .depth = 1, .stencil = 0 } } };
            const ri: c.VkRenderingInfo = .{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO, .renderArea = .{ .extent = se }, .layerCount = 1, .colorAttachmentCount = 1, .pColorAttachments = &ca, .pDepthAttachment = &da };
            c.vkCmdBeginRendering(cmd, &ri);
            sync.setViewport(cmd, W, H);
            skin_pass.drawMesh(cmd, g.skin.skin, g.geo.buf, g.index_off, g.stage_inst.buf, 0, g.stage_head, 1);
            skin_pass.drawSkinned(cmd, g.skin.skin, g.geo.buf, g.index_off, g.skinned.buf, &g.heads, s, false);
            vfx_pass.draw(cmd, g.vfx, g.decals.buf, nd, g.ribbons.buf, nr, g.particles.buf, pn.base, pn.top);
            c.vkCmdEndRendering(cmd);
        }

        skin_pass.drawBloom(cmd, g.skin, g.layout, &g.post_sets, g.hdr, &g.bloom, bloom_levels, se);
        sync.barrier(cmd, g.off.target.img, c.VK_IMAGE_ASPECT_COLOR_BIT, .{ .stage = sync.s_color.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, sync.s_blend);
        skin_pass.beginComposite(cmd, g.skin.composite, g.layout, g.post_sets[bloom_levels + 1], g.off.target.view, se);
        c.vkCmdEndRendering(cmd);
        try g.off.endAndReadback(bgra);
    }
};

fn fxHash(a: usize) f32 {
    var x: u64 = a *% 0x9E3779B97F4A7C15;
    x ^= x >> 31;
    x *%= 0xBF58476D1CE4E5B9;
    x ^= x >> 29;
    return @as(f32, @floatFromInt(x % 4096)) / 4096;
}

fn buildStageScene(g: *game.Game, sc: *scene.Scene, gpa: std.mem.Allocator, fx: *vfx.Vfx, cam_at: Vec2, zoom: f32, pitch: f32, up0: f32, time: f32, alpha: f32) void {
    sc.clear();
    const b: Builder = .{ .gpa = gpa, .s = sc };
    const to_m: f32 = 1.0 / game.map.unit_per_m;
    const t = Vec3.init(cam_at.x * to_m, up0, -cam_at.y * to_m);
    const eye = t.add(.init(0, @sin(pitch) * zoom, @cos(pitch) * zoom));
    const vp = Mat4.perspective(0.72, @as(f32, W) / @as(f32, H), 1, 320).mul(Mat4.lookAt(eye, t, .init(0, 1, 0)));

    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |row| {
        const un = row.get(.unit);
        if (!un.alive or un.kind.structure()) continue;
        const ps = row.get(.pos);
        const p = ps.prev.lerp(ps.p, alpha).mul(to_m);
        if (p.dist(cam_at.mul(to_m)) > zoom * 1.5) continue;
        var pose, const face = fx.anims.pose(g, row.e, ps.face, dt, time);
        if (un.kind == .hero) {
            const h = g.w.get(row.e, .hero).?;
            const ov = zon_play.unitOverrides(g, row.e);
            pose.lift_y += ov.submerge_y + ov.bounce_y;
            pose.tint_col = ov.body_tint;
            pose.tint_alpha = ov.body_tint_alpha;
            pose.rim_col = ov.body_rim_col;
            pose.rim_k = ov.body_rim_k;
            pose.scale *= ov.body_scale;
            pose.scale_xz = ov.scale_xz;
            pose.scale_y = ov.scale_y;
            pose.whirl = ov.whirl_pose;
            pose.whirl_tilt = ov.whirl_tilt;
            const draw_face = if (ov.body_spin != 0) face + @mod(time * ov.body_spin, std.math.tau) else face;
            const draw_p = if (ov.pull_back > 0.001) p.sub(Vec2.fromAngle(face).mul(ov.pull_back)) else p;
            const hidden = ov.hide_body or (if (g.w.get(row.e, .mover)) |mv| mv.dash_t > 0 and mv.dash_hide_body else false);
            if (!hidden) {
                b.ring(p, 0.95 * ov.body_scale, if (row.e.eql(g.player)) 0.10 else 0.07, if (row.e.eql(g.player)) style.ui.good else state.color(un.team), 0.7);
                if (ov.pet_body) |pb| {
                    if (ov.pet_tint_override) pose.tint_col = ov.pet_col;
                    anim.pet(b, pb, ov.pet_col, ov.pet_scale, ov.pet_glow, draw_p, draw_face, pose);
                    zon_play.syncPetOut(fx.anims.get(row.e), draw_p, draw_face, ov.pet_scale, pose.lift_y);
                } else {
                    anim.hero(b, h.kind, un.team, draw_p, draw_face, pose, fx.anims.get(row.e), dt, ov.body_fade);
                }
            } else {
                fx.anims.get(row.e).out = null;
            }
            if (ov.surf_prop) |sp| {
                if (ov.surf_vertical) {
                    b.propTinted(sp.toAsset(), Mat4.trs(.init(p.x, state.gy(p), -p.y), face, 0, .init(1.0, 1.0, 1.0)), ov.surf_tint);
                } else {
                    b.propTinted(sp.toAsset(), Mat4.trs(.init(p.x, state.gy(p) + @max(0, pose.lift_y - 0.14), -p.y), face, 0, .init(0.75, 0.28, 0.58)), ov.surf_tint);
                }
            }
        } else if (un.kind == .summon) {
            if (g.w.get(row.e, .summon)) |sm| {
                if (!zon_play.drawSummon(g, b, row.e, sm, p, face, pose, fx.anims.get(row.e), dt)) {
                    b.ring(p, 0.52, 0.07, state.color(un.team), 0.7);
                    anim.minion(b, .melee, un.team, true, p, face, pose);
                }
            } else anim.minion(b, .melee, un.team, false, p, face, pose);
        } else anim.minion(b, un.kind, un.team, un.empowered, p, face, pose);
    }
    vfx_sim_fx.draw(g, b, alpha, true);
    fx.update(g, b, cam_at, zoom, alpha, dt);

    const sun = Vec3.init(style.sun_dir[0], style.sun_dir[1], style.sun_dir[2]).norm();
    const center = Vec3.init(cam_at.x * to_m, 0, -cam_at.y * to_m + zoom * 0.12);
    const extent = zoom * 1.35;
    sc.uniform = .{
        .view_proj = vp,
        .light_proj = Mat4.ortho(extent, extent, 1, 120).mul(Mat4.lookAt(center.add(sun.mul(60)), center, .init(0, 1, 0))),
        .eye = .{ eye.x, eye.y, eye.z, 1 },
        .sun = .{ sun.x, sun.y, sun.z, time },
        .screen = .{ @floatFromInt(W), @floatFromInt(H), @floatFromInt(@min(sc.lights.items.len, scene.max_lights)), -zon_play.globalParanoia(g) },
        .light_pos = @splat(@splat(0)),
        .light_col = @splat(@splat(0)),
        .style = scene.defaultStyle(),
    };
    for (sc.lights.items, 0..) |l, i| {
        if (i == scene.max_lights) break;
        sc.uniform.light_pos[i] = l[0];
        sc.uniform.light_col[i] = l[1];
    }
}

fn setupSkill(g: *game.Game, kind: Kind, skill: Skill, opt: *const CliOpts) struct { cam: Vec2, aim: Vec2 } {
    const k = &g.w.get(g.player, .hero).?.kit;
    switch (kind) {
        .warden => k.cracks = game.kits.crackCap(g.w.get(g.player, .health).?.max) * 0.8,
        .ash => k.ash.stacks = 90,
        .pyre => k.pyre.passive_cd = 0,
        .shard => k.shard.passive_stacks = 3,
        .glint => k.glint.vital_t = 4,
        .plume => k.plume.stacks = 4,
        .cord => k.cord.shield_cd = 0,
        .grit => k.grit.wrath_t = 5,
        .soot => k.soot.aura_t = 4,
        .storm => k.storm.passive_icd = 0,
        .brawl => k.brawl.grit = 500,
        else => {},
    }
    const want_mega = (opt.form != null and opt.form.? == 1) or (kind == .gnar and opt.form == null and (skill == .W or skill == .R));
    if (want_mega) {
        const ph = g.w.get(g.player, .hero).?;
        if (ph.spell.form == 0) {
            ph.mp = 100;
            if (kind == .gnar) {
                ph.kit.dyn.f[1] = 15.0;
                ph.kit.dyn.u[7] = 1;
            }
            game.spellbook.toggleForm(g, g.player);
        }
    }
    if (opt.n_tgt > 0) {
        g.teleport(g.heroes[1][0], u(arena + opt.tgt[0].x, 39 + opt.tgt[0].y));
        if (opt.n_tgt > 1) g.teleport(g.heroes[1][1], u(arena + opt.tgt[1].x, 39 + opt.tgt[1].y));
    } else if (opt.attack_t != null) {
        g.teleport(g.heroes[1][0], u(arena + 2.4, 39));
    }
    if (opt.ally) |ap| {
        if (g.heroes[0].len > 1) {
            const ally_e = g.heroes[0][1];
            g.teleport(ally_e, u(arena + ap.x, 39 + ap.y));
            if (g.w.get(ally_e, .attack)) |at| at.cd = 1e9;
            if (g.w.get(ally_e, .buffs)) |bf| bf.add(.{ .kind = .regen, .value = 3000, .time = 1e9 });
        }
    }
    const default_target = if (opt.n_tgt > 0) u(arena + opt.tgt[0].x, 39 + opt.tgt[0].y) else u(arena + 5, 39);
    const aim_pt = if (opt.aim) |ap| u(arena + ap.x, 39 + ap.y) else default_target;
    var cam_at = if (skill == .E) u(arena + 2.6, 39) else u(arena + 1.6, 39);
    var out_aim = aim_pt;

    switch (skill) {
        .A => {
            if (opt.n_tgt == 0) g.teleport(g.heroes[1][0], u(arena + 2, 39));
            g.command(g.player, .{ .attack = g.heroes[1][0] });
        },
        .Q, .W, .E, .R => {
            const slot: u8 = switch (skill) { .Q => 0, .W => 1, .E => 2, .R => 3, else => unreachable };
            if (kind == .ash and slot == 0) {
                if (opt.n_tgt == 0) g.teleport(g.heroes[1][0], u(arena + 1.4, 39));
                g.command(g.player, .{ .cast = .{ .slot = 0, .at = aim_pt } });
                g.command(g.player, .{ .attack = g.heroes[1][0] });
            } else if (kind == .ash and slot == 1) {
                if (opt.n_tgt == 0) {
                    g.teleport(g.heroes[1][0], u(arena + 2.0, 40.0));
                    g.teleport(g.heroes[1][1], u(arena + 1.8, 37.6));
                }
                g.command(g.player, .{ .cast = .{ .slot = 1, .at = aim_pt } });
            } else if (kind == .ash and slot == 3) {
                const d0 = g.w.get(g.heroes[1][0], .pos).?.p;
                const d1 = g.w.get(g.heroes[1][1], .pos).?.p;
                for ([_]Vec2{ d1.add(.{ .x = 120, .y = -180 }), d0.add(.{ .x = 260, .y = 260 }), d0.add(.{ .x = -60, .y = -40 }) }) |p| g.command(g.player, .{ .cast = .{ .slot = 3, .at = p } });
            } else if (kind == .ash and slot == 2) {
                const me = g.w.get(g.player, .pos).?.p;
                var used_wall = false;
                for (0..64) |i| {
                    const dir = Vec2.fromAngle(@as(f32, @floatFromInt(i)) * 0.098);
                    if (game.kits.ash.wallAhead(g, me, me.add(dir.mul(600)), 600)) |w| {
                        const aim_at = w.p.add(w.n.mul(800)).add(aim_pt.sub(w.p).norm().mul(300));
                        g.command(g.player, .{ .cast = .{ .slot = 2, .at = me.add(dir.mul(600)) } });
                        g.command(g.player, .{ .aim = aim_at });
                        const launch_dir = game.kits.ash.vaultDir(&g.w.get(g.player, .hero).?.kit.ash, w.p);
                        g.teleport(g.heroes[1][0], w.p.add(launch_dir.mul(360)));
                        cam_at = w.p.add(launch_dir.mul(320));
                        used_wall = true;
                        break;
                    }
                }
                if (!used_wall) g.command(g.player, .{ .cast = .{ .slot = 2, .at = aim_pt } });
            } else if (kind == .xerath and slot == 0 and opt.n_tgt == 0 and opt.aim == null) {
                g.teleport(g.heroes[1][0], u(arena + 4.2, 39));
                g.teleport(g.heroes[1][1], u(arena + 7.2, 39));
                out_aim = u(arena + 9.0, 39);
                g.command(g.player, .{ .cast = .{ .slot = 0, .at = out_aim } });
                cam_at = u(arena + 4.4, 39);
            } else if (kind == .twitch and slot == 2) {
                const th = g.w.get(g.player, .hero).?;
                const td = &th.kit.dyn;
                for (0..2) |ti| {
                    const foe = g.heroes[1][ti];
                    if (g.aliveUnit(foe) == null) continue;
                    td.ent[ti] = foe;
                    td.u[ti] = 6;
                    td.f[ti] = 6.0;
                    if (g.w.get(foe, .buffs)) |bf| {
                        bf.add(.{ .kind = .stats, .value = 6.0, .time = 6.0, .dur = 6.0, .src = g.player });
                    }
                }
                g.command(g.player, .{ .cast = .{ .slot = 2, .at = aim_pt } });
            } else if (kind == .belveth and slot == 3) {
                const bh = g.w.get(g.player, .hero).?;
                const bteam = g.w.get(g.player, .unit).?.team;
                bh.kit.dyn.pt[0] = aim_pt;
                bh.kit.dyn.f[7] = 15.0;
                if (g.fields.spawnGroundZone(g.player, bteam, aim_pt, 85.0, 15.0, 0, 0, .true_damage)) |zi| {
                    g.fields.list[zi].slot = 3;
                }
                g.command(g.player, .{ .cast = .{ .slot = 3, .at = aim_pt } });
            } else if (kind == .tahm_kench and slot == 2) {
                const th = g.w.get(g.player, .hero).?;
                const thp = g.w.get(g.player, .health).?;
                th.kit.dyn.f[4] = thp.max * 0.45;
                th.kit.dyn.f[5] = 4.0;
                g.command(g.player, .{ .cast = .{ .slot = 2, .at = aim_pt } });
            } else g.command(g.player, .{ .cast = .{ .slot = slot, .at = aim_pt } });
        },
        .hit => if (opt.n_tgt == 0) g.teleport(g.heroes[1][0], u(arena + 2.2, 39)),
    }
    if (opt.cam) |cp| cam_at = u(arena + cp.x, 39 + cp.y);
    return .{ .cam = cam_at, .aim = out_aim };
}

fn copyTile(bgra: []const u8, out: []u8, tw: u32, th: u32) void {
    for (0..th) |y| for (0..tw) |x| {
        const x0 = x * W / tw;
        const x1 = @max(x0 + 1, (x + 1) * W / tw);
        const y0 = y * H / th;
        const y1 = @max(y0 + 1, (y + 1) * H / th);
        var sum: [3]u32 = .{ 0, 0, 0 };
        for (y0..y1) |yy| for (x0..x1) |xx| {
            const p = bgra[(yy * W + xx) * 4 ..][0..3];
            sum[0] += p[2];
            sum[1] += p[1];
            sum[2] += p[0];
        };
        const n: u32 = @intCast((x1 - x0) * (y1 - y0));
        for (0..3) |c_i| out[(y * tw + x) * 3 + c_i] = @intCast(sum[c_i] / n);
    };
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    var args = try init.minimal.args.iterateAllocator(gpa);
    defer args.deinit();
    _ = args.next();
    const spec_arg = args.next() orelse "warden:Q";
    var opt = try parseCliOpts(&args);
    const mode: Mode = opt.mode;
    const spec = try parseSpec(spec_arg);
    if (spec.kind == .xerath and spec.skill == .Q and opt.n_recast == 0) {
        opt.recasts[0] = 1.4;
        opt.n_recast = 1;
    }

    state.flat_ground = true;
    state.side = 0;

    var off = try offscreen.Offscreen.init("look-vfx", W, H);
    defer off.deinit();
    var gpu = try Gpu.init(gpa, io, &off);
    defer gpu.deinit();
    zon_play.initGlobal(gpa, io);
    defer zon_play.deinitGlobal();

    const g = try game.Game.create(gpa, .{ .seed = 7, .player = spec.kind, .sandbox = true, .fog = false });
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    while (h.level < game.data.max_level) g.giveXp(g.player, game.data.xpForNext(h.level));
    for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
    g.next_wave = 1e9;
    var tq = g.w.query(&.{ .tower, .attack });
    while (tq.next()) |tw| tw.get(.attack).cd = 1e9;
    g.teleport(g.player, u(arena, 39));
    g.w.get(g.player, .pos).?.face = 0;
    const eff_tgt_hp: ?f32 = opt.target_hp orelse if (spec.kind == .urgot and spec.skill == .R) @as(?f32, 0.42) else null;
    for (g.heroes[1], 0..) |e, i| {
        g.teleport(e, switch (i) { 0 => u(arena + 4.2, 40.6), 1 => u(arena + 4.6, 37.2), else => u(110, 60) });
        g.w.get(e, .attack).?.cd = 1e9;
        if (eff_tgt_hp == null or i != 0) {
            g.w.get(e, .buffs).?.add(.{ .kind = .regen, .value = 3000, .time = 1e9 });
        } else if (g.w.get(e, .hero)) |dh| {
            while (dh.level < game.data.max_level) g.giveXp(e, game.data.xpForNext(dh.level));
        }
    }
    g.events.clearRetainingCapacity();
    var fx = try gpa.create(vfx.Vfx);
    defer gpa.destroy(fx);
    fx.* = .{};
    var sc: scene.Scene = .{};
    defer sc.deinit(gpa);

    var acc: f32 = 0;
    var time: f32 = 0;
    const zoom: f32 = opt.zoom orelse if (spec.skill == .R) 14 else if (spec.kind == .xerath and spec.skill == .Q) 14.5 else 10.5;
    const pitch: f32 = 0.80;
    const up0: f32 = 0.6;
    var cam_at = if (opt.cam) |cp| u(arena + cp.x, 39 + cp.y) else u(arena + 1.6, 39);

    for (0..90) |_| { // let initial teleport markers and spawn settle cleanly
        time += dt;
        acc += dt;
        while (acc >= game.dt) : (acc -= game.dt) {
            g.tick();
            fx.consume(g);
            g.events.clearRetainingCapacity();
        }
        buildStageScene(g, &sc, gpa, fx, cam_at, zoom, pitch, up0, time, acc / game.dt);
    }
    fx.np = 0;
    fx.nm = 0;
    fx.npr = 0;
    fx.nl = 0;
    fx.nc = 0;
    fx.shake = 0;
    fx.hurt = 0;
    g.events.clearRetainingCapacity();
    for (0..10) |_| {
        time += dt;
        acc += dt;
        while (acc >= game.dt) : (acc -= game.dt) {
            g.tick();
            fx.consume(g);
            g.events.clearRetainingCapacity();
        }
        buildStageScene(g, &sc, gpa, fx, cam_at, zoom, pitch, up0, time, acc / game.dt);
    }

    if (eff_tgt_hp) |frac| {
        const thp = g.w.get(g.heroes[1][0], .health).?;
        thp.hp = @max(1.0, thp.max * std.math.clamp(frac, 0.01, 1.0));
    }
    const setup = setupSkill(g, spec.kind, spec.skill, &opt);
    cam_at = setup.cam;
    const aim_pt = setup.aim;
    fx.consume(g);
    g.events.clearRetainingCapacity();
    const total_secs: f32 = opt.dur orelse if (spec.kind == .xerath and spec.skill == .Q) 2.9 else switch (spec.skill) {
        .R => 4.2,
        .hit => 2.4,
        .A => 1.4,
        else => 1.8,
    };
    const total_frames: usize = @intFromFloat(@round(total_secs * 60.0));

    const out_path = if (opt.out) |op| try gpa.dupe(u8, op) else try std.fmt.allocPrint(gpa, "zig-out/look/vfx_{s}_{s}.{s}", .{ @tagName(spec.kind), spec.name, @tagName(mode) });
    defer gpa.free(out_path);
    if (std.fs.path.dirname(out_path)) |dir| std.Io.Dir.cwd().createDirPath(io, dir) catch {};

    const bgra = try gpa.alloc(u8, @as(usize, W) * H * 4);
    defer gpa.free(bgra);
    const out_fps: f32 = 60.0 / @max(opt.slow, 1.0);
    var video: ?Video = if (mode == .mp4) try Video.initFps(gpa, io, out_path, W, H, out_fps) else null;
    errdefer if (video) |*v| v.abort();

    const cols: u32 = 4;
    const rows: u32 = 3;
    const tw: u32 = 420;
    const th: u32 = 236;
    const sheet: []u8 = if (mode == .png) try gpa.alloc(u8, cols * (tw + 2) * rows * (th + 2) * 3) else &.{};
    defer if (mode == .png) gpa.free(sheet);
    if (mode == .png) @memset(sheet, 0);

    var hit_idx: usize = 0;
    const hit_times = [_]f32{ 0.05, 0.55, 1.05, 1.55, 2.05 };
    const HitRow = struct { amt: f32, dtype: game.data.DamageType, flags: game.comp.DamageFlags, style: ?game.data.Style };
    const hit_rows: [5]HitRow = switch (spec.kind) {
        .warden => .{
            .{ .amt = 160, .dtype = .physical, .flags = .{ .basic = true }, .style = null },
            .{ .amt = 380, .dtype = .physical, .flags = .{ .basic = true, .crit = true }, .style = null },
            .{ .amt = 340, .dtype = .physical, .flags = .{ .ability = true }, .style = .cleave },
            .{ .amt = 320, .dtype = .physical, .flags = .{ .ability = true }, .style = .charge },
            .{ .amt = 520, .dtype = .physical, .flags = .{ .ability = true }, .style = .sunder },
        },
        .ash => .{
            .{ .amt = 160, .dtype = .physical, .flags = .{ .basic = true }, .style = null },
            .{ .amt = 340, .dtype = .physical, .flags = .{ .basic = true }, .style = .whet },
            .{ .amt = 300, .dtype = .physical, .flags = .{ .basic = true }, .style = .whirl },
            .{ .amt = 320, .dtype = .physical, .flags = .{ .ability = true }, .style = .vault },
            .{ .amt = 520, .dtype = .physical, .flags = .{ .ability = true }, .style = .grove },
        },
        .pyre => .{
            .{ .amt = 160, .dtype = .physical, .flags = .{ .basic = true }, .style = null },
            .{ .amt = 380, .dtype = .physical, .flags = .{ .basic = true, .crit = true }, .style = null },
            .{ .amt = 340, .dtype = .physical, .flags = .{ .ability = true }, .style = .pyre_q },
            .{ .amt = 240, .dtype = .physical, .flags = .{ .ability = true }, .style = .pyre_w },
            .{ .amt = 480, .dtype = .physical, .flags = .{ .ability = true }, .style = .pyre_r },
        },
        else => blk: {
            const ab = &game.data.hero(spec.kind).abilities;
            break :blk .{
                .{ .amt = 160, .dtype = .physical, .flags = .{ .basic = true }, .style = null },
                .{ .amt = 360, .dtype = .physical, .flags = .{ .basic = true, .crit = true }, .style = null },
                .{ .amt = 300, .dtype = ab[0].dtype, .flags = .{ .ability = true }, .style = ab[0].style },
                .{ .amt = 260, .dtype = ab[1].dtype, .flags = .{ .ability = true }, .style = ab[1].style },
                .{ .amt = 460, .dtype = ab[3].dtype, .flags = .{ .ability = true }, .style = ab[3].style },
            };
        },
    };

    var t_clip: f32 = 0;
    var tile_i: usize = 0;
    var recast_idx: usize = 0;
    var pushed_frames: usize = 0;
    var attack_sent: bool = false;
    var kill_summon_done: bool = false;
    var lethal_done: bool = false;
    var lethal_ally_done: bool = false;
    var combo_sent: [8]bool = @splat(false);
    const cast_slot: ?u8 = switch (spec.skill) { .Q => 0, .W => 1, .E => 2, .R => 3, else => null };
    for (0..total_frames) |fi| {
        t_clip += dt;
        time += dt;
        while (recast_idx < opt.n_recast and t_clip >= opt.recasts[recast_idx]) {
            if (cast_slot) |slot| g.command(g.player, .{ .cast = .{ .slot = slot, .at = aim_pt } });
            recast_idx += 1;
        }
        for (0..opt.n_combo) |ci| {
            if (!combo_sent[ci] and t_clip >= opt.combos[ci].t) {
                g.command(g.player, .{ .cast = .{ .slot = opt.combos[ci].slot, .at = aim_pt } });
                combo_sent[ci] = true;
            }
        }
        if (opt.attack_t) |at_t| if (!attack_sent and t_clip >= at_t) {
            g.command(g.player, .{ .attack = g.heroes[1][0] });
            attack_sent = true;
        };
        if (opt.kill_summon_t) |ks_t| if (!kill_summon_done and t_clip >= ks_t) {
            var sq = g.w.query(&.{ .summon, .unit, .health });
            while (sq.next()) |sr| {
                if (sr.get(.summon).owner.eql(g.player) and sr.get(.unit).alive) {
                    sr.get(.health).hp = 0;
                    sr.get(.unit).alive = false;
                    break;
                }
            }
            kill_summon_done = true;
        };
        if (opt.lethal_t) |lt| if (!lethal_done and t_clip >= lt) {
            const attacker = if (g.heroes[1].len > 0) g.heroes[1][0] else g.player;
            g.hit(.{ .src = attacker, .dst = g.player, .amount = 99999, .dtype = .true_damage });
            lethal_done = true;
        };
        if (opt.lethal_ally_t) |lt| if (!lethal_ally_done and t_clip >= lt) {
            if (g.heroes[0].len > 1) {
                const attacker = if (g.heroes[1].len > 0) g.heroes[1][0] else g.player;
                g.hit(.{ .src = attacker, .dst = g.heroes[0][1], .amount = 99999, .dtype = .true_damage });
            }
            lethal_ally_done = true;
        };
        if (spec.skill == .hit and hit_idx < hit_times.len and t_clip >= hit_times[hit_idx]) {
            const hr = hit_rows[hit_idx];
            g.hit(.{ .src = g.player, .dst = g.heroes[1][0], .amount = hr.amt, .dtype = hr.dtype, .flags = hr.flags, .style = hr.style });
            hit_idx += 1;
        }
        acc += dt;
        while (acc >= game.dt) : (acc -= game.dt) {
            g.tick();
            fx.consume(g);
            g.events.clearRetainingCapacity();
        }
        buildStageScene(g, &sc, gpa, fx, cam_at, zoom, pitch, up0, time, acc / game.dt);
        var pv_buf: [16]vfx_zon.Manager.DirtyUpload = undefined;
        const pending_vfx = zon_play.collectDirtyRaw(&pv_buf);
        try gpu.render(&sc, pending_vfx, bgra);

        if (video) |*v| {
            const in_win = (opt.ss == null or t_clip >= opt.ss.?) and (opt.to == null or t_clip <= opt.to.?);
            if (in_win) {
                try v.pushFrame(bgra);
                pushed_frames += 1;
            }
        }
        if (mode == .png and tile_i < cols * rows) {
            const want_fi = (tile_i * (total_frames - 1)) / (cols * rows - 1);
            if (fi == want_fi) {
                const tile = try gpa.alloc(u8, tw * th * 3);
                defer gpa.free(tile);
                copyTile(bgra, tile, tw, th);
                const x0 = (tile_i % cols) * (tw + 2);
                const y0 = (tile_i / cols) * (th + 2);
                const sw = cols * (tw + 2);
                for (0..th) |y| @memcpy(sheet[((y0 + y) * sw + x0) * 3 ..][0 .. tw * 3], tile[y * tw * 3 ..][0 .. tw * 3]);
                tile_i += 1;
            }
        }
    }
    if (video) |*v| {
        try v.finish();
        std.debug.print("{s} {d}x{d} {d:.2}fps {d} frames\n", .{ out_path, W, H, out_fps, pushed_frames });
    } else {
        try png.write(gpa, io, out_path, sheet, cols * (tw + 2), rows * (th + 2));
        std.debug.print("{s} {d}x{d}\n", .{ out_path, cols * (tw + 2), rows * (th + 2) });
    }
}
