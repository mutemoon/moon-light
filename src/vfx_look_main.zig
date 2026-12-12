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
const ArchTex = @import("gfx/archtex_gpu.zig").Gpu;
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
const Combo = struct { slot: u8 = 0, t: f32 = 0 };
const CliOpts = struct { mode: Mode = .mp4, dur: ?f32 = null, zoom: ?f32 = null, cam: ?Vec2 = null, aim: ?Vec2 = null, tgt: [2]Vec2 = .{ .{}, .{} }, n_tgt: usize = 0, recasts: [8]f32 = @splat(0), n_recast: usize = 0, slow: f32 = 1.0, ss: ?f32 = null, to: ?f32 = null, out: ?[]const u8 = null, attack_t: ?f32 = null, kill_summon_t: ?f32 = null, lethal_t: ?f32 = null, lethal_ally_t: ?f32 = null, ally: ?Vec2 = null, form: ?u8 = null, target_hp: ?f32 = null, combos: [8]Combo = @splat(.{}), n_combo: usize = 0 };

fn parseF32(s: []const u8) !f32 {
    return std.fmt.parseFloat(f32, std.mem.trim(u8, s, " "));
}
fn parsePair(s: []const u8) !Vec2 {
    var it = std.mem.splitScalar(u8, s, ',');
    return .{ .x = try parseF32(it.first()), .y = if (it.next()) |ys| try parseF32(ys) else 0 };
}
fn splitList(s: []const u8, delim: u8, out: anytype, count: *usize) !void {
    var it = std.mem.splitScalar(u8, s, delim);
    count.* = 0;
    while (it.next()) |raw| {
        const part = std.mem.trim(u8, raw, " ");
        if (part.len == 0 or count.* >= out.len) break;
        out[count.*] = switch (@TypeOf(out[0])) {
            f32 => try parseF32(part),
            Vec2 => try parsePair(part),
            Combo => blk: {
                var sep = std.mem.splitScalar(u8, part, '@');
                const slot: u8 = for ([_][]const u8{ "Q", "W", "E", "R" }, 0..) |nm, idx| {
                    if (std.ascii.eqlIgnoreCase(sep.first(), nm)) break @intCast(idx);
                } else try std.fmt.parseInt(u8, sep.first(), 10);
                break :blk .{ .slot = slot, .t = try parseF32(sep.next() orelse return error.InvalidComboArg) };
            },
            else => unreachable,
        };
        count.* += 1;
    }
}
fn parseCliOpts(args: anytype) !CliOpts {
    var o: CliOpts = .{};
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "png")) o.mode = .png else if (std.mem.eql(u8, arg, "mp4")) o.mode = .mp4 else if (std.mem.startsWith(u8, arg, "--out=")) o.out = arg["--out=".len..] else if (std.mem.startsWith(u8, arg, "--form=")) o.form = try std.fmt.parseInt(u8, arg["--form=".len..], 10) else if (std.mem.startsWith(u8, arg, "--combo=")) try splitList(arg["--combo=".len..], ',', &o.combos, &o.n_combo) else if (std.mem.startsWith(u8, arg, "--target=")) try splitList(arg["--target=".len..], ';', &o.tgt, &o.n_tgt) else if (std.mem.startsWith(u8, arg, "--recast=")) try splitList(arg["--recast=".len..], ',', &o.recasts, &o.n_recast) else {
            inline for (.{
                .{ "--dur=", &o.dur },                   .{ "--zoom=", &o.zoom },       .{ "--slow=", &o.slow },
                .{ "--ss=", &o.ss },                     .{ "--to=", &o.to },           .{ "--attack=", &o.attack_t },
                .{ "--kill-summon=", &o.kill_summon_t }, .{ "--lethal=", &o.lethal_t }, .{ "--lethal-ally=", &o.lethal_ally_t },
                .{ "--target-hp=", &o.target_hp },
            }) |ff| if (std.mem.startsWith(u8, arg, ff[0])) {
                ff[1].* = try parseF32(arg[ff[0].len..]);
            };
            inline for (.{ .{ "--cam=", &o.cam }, .{ "--aim=", &o.aim }, .{ "--ally=", &o.ally } }) |pf| if (std.mem.startsWith(u8, arg, pf[0])) {
                pf[1].* = try parsePair(arg[pf[0].len..]);
            };
        }
    }
    return o;
}
fn parseSpec(spec: []const u8) !struct { kind: Kind, skill: Skill, name: []const u8 } {
    var it = std.mem.splitScalar(u8, spec, ':');
    const kind = std.meta.stringToEnum(Kind, it.first()) orelse return error.UnknownHero;
    const ss = it.next() orelse "Q";
    return .{ .kind = kind, .skill = inline for (.{ .{ "A", .A }, .{ "Q", .Q }, .{ "W", .W }, .{ "E", .E }, .{ "R", .R }, .{ "hit", .hit } }) |kv| {
        if (std.ascii.eqlIgnoreCase(ss, kv[0])) break kv[1];
    } else return error.UnknownSkill, .name = ss };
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
fn depthAtt(view: c.VkImageView, store: c.VkAttachmentStoreOp) c.VkRenderingAttachmentInfo {
    return .{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO, .imageView = view, .imageLayout = sync.s_depth.layout, .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR, .storeOp = store, .clearValue = .{ .depthStencil = .{ .depth = 1, .stencil = 0 } } };
}
fn createLayout(dev: c.VkDevice, types: []const c.VkDescriptorType, stages: c.VkShaderStageFlags) !c.VkDescriptorSetLayout {
    var binds: [8]c.VkDescriptorSetLayoutBinding = undefined;
    for (types, 0..) |t, i| binds[i] = .{ .binding = @intCast(i), .descriptorType = t, .descriptorCount = 1, .stageFlags = stages };
    var out: c.VkDescriptorSetLayout = undefined;
    try vk.check(c.vkCreateDescriptorSetLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = @intCast(types.len), .pBindings = &binds }, null, &out));
    return out;
}
fn allocSets(dev: c.VkDevice, sizes: []const c.VkDescriptorPoolSize, dsl: c.VkDescriptorSetLayout, out: []c.VkDescriptorSet) !c.VkDescriptorPool {
    var pool: c.VkDescriptorPool = undefined;
    try vk.check(c.vkCreateDescriptorPool(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = @intCast(out.len), .poolSizeCount = @intCast(sizes.len), .pPoolSizes = sizes.ptr }, null, &pool));
    for (out) |*s| try vk.check(c.vkAllocateDescriptorSets(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = pool, .descriptorSetCount = 1, .pSetLayouts = &dsl }, s));
    return pool;
}
const I = enum(usize) { shadow, msaa, hdr, depth, ground, fog, font };
const B = enum(usize) { geo, uniform, decals, particles, ribbons, skinned, bones, stage_inst };
const Gpu = struct { off: *offscreen.Offscreen, dsl: c.VkDescriptorSetLayout, post_dsl: c.VkDescriptorSetLayout, layout: c.VkPipelineLayout, dpool: c.VkDescriptorPool, post_pool: c.VkDescriptorPool, dset: c.VkDescriptorSet, post_sets: [bloom_levels + 2]c.VkDescriptorSet, smp: c.VkSampler, shadow_smp: c.VkSampler, imgs: [7]vk.Image, bloom: [bloom_levels]vk.Image, bufs: [8]vk.Buffer, vfxtex: VfxTex, archtex: ArchTex, heads: [assets.named * 2]sk.Header, stage_head: sk.Header, index_off: u64, vfx: vfx_pass.Pipelines, skin: skin_pass.Pipelines };
fn gi(g: *const Gpu, id: I) vk.Image {
    return g.imgs[@backingInt(id)];
}
fn gb(g: *const Gpu, id: B) vk.Buffer {
    return g.bufs[@backingInt(id)];
}
fn initGpu(gpa: std.mem.Allocator, io: std.Io, off: *offscreen.Offscreen) !Gpu {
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
    var quad_verts: [4]sk.Vertex = undefined;
    for ([_][2]f32{ .{ -20, 20 }, .{ 170, 20 }, .{ 170, -170 }, .{ -20, -170 } }, 0..) |xz, qi| quad_verts[qi] = .{ .p = .{ xz[0], 0, xz[1] }, .n = sk.packNormal(0, 1, 0), .color = .{ @intFromFloat(std.math.clamp(style.night[0], 0, 1) * 255), @intFromFloat(std.math.clamp(style.night[1], 0, 1) * 255), @intFromFloat(std.math.clamp(style.night[2], 0, 1) * 255), 0 }, .mat = .{ 0, 230, 255, 128 }, .bones = .{ 0, 0, 0, @backingInt(style.Family.porcelain) }, .weights = .{ 255, 0, 0, 0 } };
    const quad_idx = [_]u32{ nv + 0, nv + 1, nv + 2, nv + 0, nv + 2, nv + 3 };
    g.stage_head = .{ .first_index = ni, .index_count = 6, .first_vertex = nv, .vertex_count = 4 };
    g.index_off = @as(u64, nv + 4) * vs;
    g.bufs[0] = try vk.createBuffer(dev, mp, blob.len - hs + @sizeOf(@TypeOf(quad_verts)) + @sizeOf(@TypeOf(quad_idx)), c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT | c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT);
    var o: usize = 0;
    for ([_][]const u8{ blob[hs..][0 .. nv * vs], std.mem.asBytes(&quad_verts), blob[hs + nv * vs ..], std.mem.asBytes(&quad_idx) }) |part| {
        @memcpy(g.bufs[0].ptr[o..][0..part.len], part);
        o += part.len;
    }
    const col = c.VK_IMAGE_ASPECT_COLOR_BIT;
    const rt = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT;
    const sd = c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT;
    for ([_]struct { u32, u32, c.VkFormat, c.VkImageUsageFlags, u32, c.VkImageAspectFlags }{
        .{ shadow_size, shadow_size, skin_pass.depth_format, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT, 1, c.VK_IMAGE_ASPECT_DEPTH_BIT },
        .{ W, H, skin_pass.hdr_format, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, samples, col },
        .{ W, H, skin_pass.hdr_format, rt, 1, col },
        .{ W, H, skin_pass.depth_format, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT, samples, c.VK_IMAGE_ASPECT_DEPTH_BIT },
        .{ ground_w, ground_h, c.VK_FORMAT_R8G8B8A8_UNORM, sd, 1, col },
        .{ scene.fog_side, scene.fog_side, c.VK_FORMAT_R8_UNORM, sd, 1, col },
        .{ 1, 1, c.VK_FORMAT_R8_UNORM, sd, 1, col },
    }, 0..) |sp, i| g.imgs[i] = try vk.createImage(dev, mp, sp[0], sp[1], sp[2], sp[3], sp[4], sp[5]);
    for (&g.bloom, 0..) |*bm, i| bm.* = try vk.createImage(dev, mp, skin_pass.bloomExtent(.{ .width = W, .height = H }, i).width, skin_pass.bloomExtent(.{ .width = W, .height = H }, i).height, skin_pass.hdr_format, rt, 1, col);
    var si: c.VkSamplerCreateInfo = .{ .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, .magFilter = c.VK_FILTER_LINEAR, .minFilter = c.VK_FILTER_LINEAR, .addressModeU = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE, .addressModeV = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE, .addressModeW = c.VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE };
    try vk.check(c.vkCreateSampler(dev, &si, null, &g.smp));
    si.compareEnable = 1;
    si.compareOp = c.VK_COMPARE_OP_LESS_OR_EQUAL;
    try vk.check(c.vkCreateSampler(dev, &si, null, &g.shadow_smp));
    g.vfxtex = try VfxTex.init(gpa, dev, mp);
    g.archtex = try ArchTex.init(gpa, dev, mp, off.max_aniso);
    const btypes = [_]c.VkDescriptorType{ c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER };
    const ci = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER;
    g.dsl = try createLayout(dev, &btypes, c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT);
    g.post_dsl = try createLayout(dev, &.{ ci, ci }, c.VK_SHADER_STAGE_FRAGMENT_BIT);
    try vk.check(c.vkCreatePipelineLayout(dev, &.{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 2, .pSetLayouts = &[2]c.VkDescriptorSetLayout{ g.dsl, g.post_dsl }, .pushConstantRangeCount = 1, .pPushConstantRanges = &c.VkPushConstantRange{ .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT, .offset = 0, .size = 4 } }, null, &g.layout));
    g.dpool = try allocSets(dev, &.{ .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1 }, .{ .type = ci, .descriptorCount = 6 }, .{ .type = c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 1 } }, g.dsl, (&g.dset)[0..1]);
    g.post_pool = try allocSets(dev, &.{.{ .type = ci, .descriptorCount = g.post_sets.len * 2 }}, g.post_dsl, &g.post_sets);
    for ([_]struct { usize, c.VkBufferUsageFlags }{
        .{ @sizeOf(scene.FrameUniform), c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT },
        .{ @sizeOf(scene.Decal) * vfx_pass.max_decals, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT },
        .{ @sizeOf(scene.Particle) * vfx_pass.max_particles, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT },
        .{ @sizeOf(scene.Ribbon) * vfx_pass.max_ribbons, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT },
        .{ @sizeOf(scene.Skinned) * skin_pass.max_skinned, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT },
        .{ @sizeOf(Mat4) * skin_pass.max_bones, c.VK_BUFFER_USAGE_STORAGE_BUFFER_BIT },
        .{ @sizeOf(scene.Skinned), c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT },
    }, 1..) |sp, i| g.bufs[i] = try vk.createBuffer(dev, mp, sp[0], sp[1]);
    const bi = [_]c.VkDescriptorBufferInfo{ .{ .buffer = gb(&g, .uniform).buf, .range = @sizeOf(scene.FrameUniform) }, .{ .buffer = gb(&g, .bones).buf, .range = @sizeOf(Mat4) * skin_pass.max_bones } };
    const ro = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
    const ii = [_]c.VkDescriptorImageInfo{ .{ .sampler = g.smp, .imageView = gi(&g, .ground).view, .imageLayout = ro }, .{ .sampler = g.shadow_smp, .imageView = gi(&g, .shadow).view, .imageLayout = ro }, .{ .sampler = g.smp, .imageView = gi(&g, .font).view, .imageLayout = ro }, .{ .sampler = g.smp, .imageView = gi(&g, .fog).view, .imageLayout = ro }, g.vfxtex.info(), g.archtex.info() };
    var ws: [8]c.VkWriteDescriptorSet = undefined;
    for (&ws, 0..) |*w, i| w.* = .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = g.dset, .dstBinding = @intCast(i), .descriptorCount = 1, .descriptorType = btypes[i], .pBufferInfo = if (i == 0) &bi[0] else if (i == 4) &bi[1] else null, .pImageInfo = if (i > 0 and i < 4) &ii[i - 1] else if (i >= 5) &ii[i - 2] else null };
    c.vkUpdateDescriptorSets(dev, 8, &ws, 0, null);
    skin_pass.updatePostSets(dev, g.smp, gi(&g, .hdr), &g.bloom, &g.post_sets);
    g.vfx = try vfx_pass.createPipelines(dev, g.layout, skin_pass.hdr_format, skin_pass.depth_format, samples, .{ .decal_vs = @embedFile("decal.vert"), .decal_fs = @embedFile("decal.frag"), .particle_vs = @embedFile("particle.vert"), .particle_fs = @embedFile("particle.frag"), .ribbon_vs = @embedFile("ribbon.vert"), .ribbon_fs = @embedFile("ribbon.frag") });
    g.skin = try skin_pass.createPipelines(dev, g.layout, offscreen.format, samples, false, .{ .skin_vs = @embedFile("skin.vert"), .skin_fs = @embedFile("skin.frag"), .shadow_vs = @embedFile("skin_shadow.vert"), .full_vs = @embedFile("full.vert"), .down_fs = @embedFile("down.frag"), .up_fs = @embedFile("up.frag"), .composite_fs = @embedFile("composite.frag") });
    var st_bufs: [3]vk.Buffer = undefined;
    for (&st_bufs, [_]usize{ ground_w * ground_h * 4, scene.fog_side * scene.fog_side, 1 }) |*b, sz| b.* = try vk.createBuffer(dev, mp, sz, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
    defer for (st_bufs) |b| vk.destroyBuffer(dev, b);
    const half = ground_w * ground_w * 4;
    @memset(st_bufs[0].ptr[0..half], 0);
    for (0..ground_w * ground_w) |i| st_bufs[0].ptr[half + i * 4 ..][0..4].* = .{ 64, 0, 255, 0 };
    @memset(st_bufs[1].ptr[0 .. scene.fog_side * scene.fog_side], 255);
    st_bufs[2].ptr[0] = 0;
    const cmd = try off.begin();
    for (st_bufs, [_]I{ .ground, .fog, .font }, [_][2]u32{ .{ ground_w, ground_h }, .{ scene.fog_side, scene.fog_side }, .{ 1, 1 } }) |b, id, wh| {
        sync.toDst(cmd, gi(&g, id).img, c.VK_IMAGE_LAYOUT_UNDEFINED);
        sync.copyToImage(cmd, b.buf, gi(&g, id).img, wh[0], 0, wh[1]);
        sync.toRead(cmd, gi(&g, id).img);
    }
    g.vfxtex.record(cmd);
    g.archtex.record(cmd);
    try off.submit();
    _ = c.vkDeviceWaitIdle(dev);
    g.vfxtex.dropStaging(dev);
    g.archtex.dropStaging(dev);
    return g;
}
fn deinitGpu(g: *Gpu) void {
    const dev = g.off.dev;
    _ = c.vkDeviceWaitIdle(dev);
    g.vfx.deinit(dev);
    g.skin.deinit(dev);
    for (g.bufs) |b| vk.destroyBuffer(dev, b);
    for ([_][]const vk.Image{ &g.imgs, &g.bloom }) |sl| for (sl) |im| vk.destroyImage(dev, im);
    g.vfxtex.deinit(dev);
    g.archtex.deinit(dev);
    for ([_]c.VkSampler{ g.smp, g.shadow_smp }) |sp| c.vkDestroySampler(dev, sp, null);
    for ([_]c.VkDescriptorPool{ g.dpool, g.post_pool }) |dp| c.vkDestroyDescriptorPool(dev, dp, null);
    for ([_]c.VkDescriptorSetLayout{ g.dsl, g.post_dsl }) |dl| c.vkDestroyDescriptorSetLayout(dev, dl, null);
    c.vkDestroyPipelineLayout(dev, g.layout, null);
}
fn copySlice(g: *Gpu, id: B, bytes: []const u8) void {
    @memcpy(gb(g, id).ptr[0..bytes.len], bytes);
}
fn renderGpu(g: *Gpu, s: *scene.Scene, pending_vfx: []const vfx_zon.Manager.DirtyUpload, bgra: []u8) !void {
    copySlice(g, .uniform, std.mem.asBytes(&s.uniform));
    const nd = @min(s.decals.items.len, vfx_pass.max_decals);
    copySlice(g, .decals, std.mem.sliceAsBytes(s.decals.items[0..nd]));
    var ns: usize = 0;
    const sp: [*]scene.Skinned = @ptrCast(@alignCast(gb(g, .skinned).ptr));
    for (&s.skinned) |*l| {
        l.items.len = @min(l.items.len, skin_pass.max_skinned - ns);
        @memcpy(sp[ns..][0..l.items.len], l.items);
        ns += l.items.len;
    }
    const nb = @min(s.bones.items.len, skin_pass.max_bones - 1);
    const bn = std.mem.sliceAsBytes(s.bones.items[0..nb]);
    copySlice(g, .bones, bn);
    @memcpy((gb(g, .bones).ptr + bn.len)[0..@sizeOf(Mat4)], std.mem.asBytes(&Mat4.identity));
    copySlice(g, .stage_inst, std.mem.asBytes(&scene.Skinned{ .inst = .{ @floatFromInt(nb), 0, 0, 0 }, .team = .{ 1, 1, 1, 1 } }));
    const pn = vfx_pass.uploadParticles(gb(g, .particles).ptr, s);
    const nr = @min(s.ribbons.items.len, vfx_pass.max_ribbons);
    copySlice(g, .ribbons, std.mem.sliceAsBytes(s.ribbons.items[0..nr]));
    const cmd = try g.off.begin();
    for (pending_vfx) |pv| g.vfxtex.recordSlotUpload(cmd, pv.slot, pv.bytes);
    c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, g.layout, 0, 1, &g.dset, 0, null);
    sync.barrier(cmd, gi(g, .shadow).img, c.VK_IMAGE_ASPECT_DEPTH_BIT, .{ .stage = sync.s_frag.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, sync.s_depth);
    c.vkCmdBeginRendering(cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO, .renderArea = .{ .extent = .{ .width = shadow_size, .height = shadow_size } }, .layerCount = 1, .pDepthAttachment = &depthAtt(gi(g, .shadow).view, c.VK_ATTACHMENT_STORE_OP_STORE) });
    sync.setViewport(cmd, shadow_size, shadow_size);
    skin_pass.drawSkinned(cmd, g.skin.shadow, gb(g, .geo).buf, g.index_off, gb(g, .skinned).buf, &g.heads, s, true);
    c.vkCmdEndRendering(cmd);
    sync.barrier(cmd, gi(g, .shadow).img, c.VK_IMAGE_ASPECT_DEPTH_BIT, sync.s_depth, sync.s_frag);
    const se = c.VkExtent2D{ .width = W, .height = H };
    for ([_]struct { vk.Image, c.VkImageAspectFlags, sync.Sync }{
        .{ gi(g, .hdr), c.VK_IMAGE_ASPECT_COLOR_BIT, sync.s_color },
        .{ gi(g, .msaa), c.VK_IMAGE_ASPECT_COLOR_BIT, sync.s_color },
        .{ gi(g, .depth), c.VK_IMAGE_ASPECT_DEPTH_BIT, sync.s_depth },
    }) |br| sync.barrier(cmd, br[0].img, br[1], sync.undef(br[2]), br[2]);
    c.vkCmdBeginRendering(cmd, &.{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO, .renderArea = .{ .extent = se }, .layerCount = 1, .colorAttachmentCount = 1, .pColorAttachments = &c.VkRenderingAttachmentInfo{ .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO, .imageView = gi(g, .msaa).view, .imageLayout = sync.s_color.layout, .resolveMode = c.VK_RESOLVE_MODE_AVERAGE_BIT, .resolveImageView = gi(g, .hdr).view, .resolveImageLayout = sync.s_color.layout, .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR, .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE, .clearValue = .{ .color = .{ .float32 = style.clear_col } } }, .pDepthAttachment = &depthAtt(gi(g, .depth).view, c.VK_ATTACHMENT_STORE_OP_DONT_CARE) });
    sync.setViewport(cmd, W, H);
    skin_pass.drawMesh(cmd, g.skin.skin, gb(g, .geo).buf, g.index_off, gb(g, .stage_inst).buf, 0, g.stage_head, 1);
    skin_pass.drawSkinned(cmd, g.skin.skin, gb(g, .geo).buf, g.index_off, gb(g, .skinned).buf, &g.heads, s, false);
    vfx_pass.draw(cmd, g.vfx, gb(g, .decals).buf, nd, gb(g, .ribbons).buf, nr, gb(g, .particles).buf, pn.base, pn.top);
    c.vkCmdEndRendering(cmd);
    skin_pass.drawBloom(cmd, g.skin, g.layout, &g.post_sets, gi(g, .hdr), &g.bloom, bloom_levels, se);
    sync.barrier(cmd, g.off.target.img, c.VK_IMAGE_ASPECT_COLOR_BIT, .{ .stage = sync.s_color.stage, .access = 0, .layout = c.VK_IMAGE_LAYOUT_UNDEFINED }, sync.s_blend);
    skin_pass.beginComposite(cmd, g.skin.composite, g.layout, g.post_sets[bloom_levels + 1], g.off.target.view, se);
    c.vkCmdEndRendering(cmd);
    try g.off.endAndReadback(bgra);
}
fn buildStageScene(g: *game.Game, sc: *scene.Scene, gpa: std.mem.Allocator, fx: *vfx.Vfx, cam_at: Vec2, zoom: f32, time: f32, alpha: f32) void {
    sc.clear();
    const b: Builder = .{ .gpa = gpa, .s = sc };
    const t = Vec3.init(vfx.mm(cam_at.x), 0.6, -vfx.mm(cam_at.y));
    const eye = t.add(.init(0, @sin(0.80) * zoom, @cos(0.80) * zoom));
    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |row| {
        const un = row.get(.unit);
        if (!un.alive or un.kind.structure()) continue;
        const ps = row.get(.pos);
        const p = vfx.wm(ps.prev.lerp(ps.p, alpha));
        if (p.dist(vfx.wm(cam_at)) > zoom * 1.5) continue;
        var pose, const face = fx.anims.pose(g, row.e, ps.face, game.dt, time);
        if (un.kind == .hero) {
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
            if (!ov.hide_body and !(if (g.w.get(row.e, .mover)) |mv| mv.dash_t > 0 and mv.dash_hide_body else false)) {
                b.ring(p, 0.95 * ov.body_scale, if (row.e.eql(g.player)) 0.10 else 0.07, if (row.e.eql(g.player)) style.ui.good else state.color(un.team), 0.7);
                if (ov.pet_body) |pb| {
                    if (ov.pet_tint_override) pose.tint_col = ov.pet_col;
                    anim.pet(b, pb, ov.pet_col, ov.pet_scale, ov.pet_glow, draw_p, draw_face, pose);
                    zon_play.syncPetOut(fx.anims.get(row.e), draw_p, draw_face, ov.pet_scale, pose.lift_y);
                } else anim.hero(b, g.w.get(row.e, .hero).?.kind, un.team, draw_p, draw_face, pose, fx.anims.get(row.e), game.dt, ov.body_fade);
            } else fx.anims.get(row.e).out = null;
            if (ov.surf_prop) |sp| b.propTinted(sp.toAsset(), Mat4.trs(.init(p.x, state.gy(p) + (if (ov.surf_vertical) @as(f32, 0) else @max(0, pose.lift_y - 0.14)), -p.y), face, 0, if (ov.surf_vertical) Vec3.init(1, 1, 1) else Vec3.init(0.75, 0.28, 0.58)), ov.surf_tint);
        } else if (un.kind == .summon) {
            if (g.w.get(row.e, .summon)) |sm| {
                if (!zon_play.drawSummon(g, b, row.e, sm, p, face, pose, fx.anims.get(row.e), game.dt)) {
                    b.ring(p, 0.52, 0.07, state.color(un.team), 0.7);
                    anim.minion(b, .melee, un.team, true, p, face, pose);
                }
            } else anim.minion(b, .melee, un.team, false, p, face, pose);
        } else anim.minion(b, un.kind, un.team, un.empowered, p, face, pose);
    }
    vfx_sim_fx.draw(g, b, alpha, true);
    fx.update(g, b, cam_at, zoom, alpha, game.dt);
    const sun = Vec3.init(style.sun_dir[0], style.sun_dir[1], style.sun_dir[2]).norm();
    const center = Vec3.init(vfx.mm(cam_at.x), 0, -vfx.mm(cam_at.y) + zoom * 0.12);
    sc.uniform = .{ .view_proj = Mat4.perspective(0.72, @as(f32, W) / @as(f32, H), 1, 320).mul(Mat4.lookAt(eye, t, .init(0, 1, 0))), .light_proj = Mat4.ortho(zoom * 1.35, zoom * 1.35, 1, 120).mul(Mat4.lookAt(center.add(sun.mul(60)), center, .init(0, 1, 0))), .eye = .{ eye.x, eye.y, eye.z, 1 }, .sun = .{ sun.x, sun.y, sun.z, time }, .screen = .{ @floatFromInt(W), @floatFromInt(H), @floatFromInt(@min(sc.lights.items.len, scene.max_lights)), -zon_play.globalParanoia(g) }, .light_pos = @splat(@splat(0)), .light_col = @splat(@splat(0)), .style = scene.defaultStyle() };
    for (sc.lights.items[0..@min(sc.lights.items.len, scene.max_lights)], 0..) |l, i| {
        sc.uniform.light_pos[i] = l[0];
        sc.uniform.light_col[i] = l[1];
    }
}

fn tp(g: *game.Game, team: usize, idx: usize, dx: f32, dy: f32) void {
    g.teleport(g.heroes[team][idx], u(arena + dx, 39 + dy));
}
fn castSlot(g: *game.Game, slot: u8, pt: Vec2) void {
    g.command(g.player, .{ .cast = .{ .slot = slot, .at = pt } });
}

fn setupSkill(g: *game.Game, kind: Kind, skill: Skill, opt: *const CliOpts) struct { cam: Vec2, aim: Vec2 } {
    const ph = g.w.get(g.player, .hero).?;
    const k = &ph.kit;
    switch (kind) {
        .warden => k.cracks = game.kits.crackCap(g.w.get(g.player, .health).?.max) * 0.8,
        .ash => k.ash.stacks = 90,
        .aatrox => k.aatrox.passive_cd = 0,
        .riven => k.riven.passive_stacks = 3,
        .fiora => k.fiora.vital_t = 4,
        .irelia => k.irelia.stacks = 4,
        .camille => k.camille.shield_cd = 0,
        .darius => k.darius.wrath_t = 5,
        .mordekaiser => k.mordekaiser.aura_t = 4,
        .volibear => k.volibear.passive_icd = 0,
        .sett => k.sett.grit = 500,
        else => {},
    }
    if ((opt.form == @as(?u8, 1) or (kind == .gnar and opt.form == null and (skill == .W or skill == .R))) and ph.spell.form == 0) {
        ph.mp = 100;
        if (kind == .gnar) {
            k.dyn.f[1] = 15.0;
            k.dyn.u[7] = 1;
        }
        game.spellbook.toggleForm(g, g.player);
    }
    if (opt.n_tgt > 0) for (0..opt.n_tgt) |ti| tp(g, 1, ti, opt.tgt[ti].x, opt.tgt[ti].y) else if (opt.attack_t != null) tp(g, 1, 0, 2.4, 0);
    if (opt.ally) |ap| if (g.heroes[0].len > 1) {
        const ally_e = g.heroes[0][1];
        tp(g, 0, 1, ap.x, ap.y);
        if (g.w.get(ally_e, .attack)) |at| at.cd = 1e9;
        if (g.w.get(ally_e, .buffs)) |bf| bf.add(.{ .kind = .regen, .value = 3000, .time = 1e9 });
    };
    const aim_pt = if (opt.aim) |ap| u(arena + ap.x, 39 + ap.y) else if (opt.n_tgt > 0) u(arena + opt.tgt[0].x, 39 + opt.tgt[0].y) else u(arena + 5, 39);
    var cam_at = if (skill == .E) u(arena + 2.6, 39) else u(arena + 1.6, 39);
    var out_aim = aim_pt;
    switch (skill) {
        .A => {
            if (opt.n_tgt == 0) tp(g, 1, 0, 2, 0);
            g.command(g.player, .{ .attack = g.heroes[1][0] });
        },
        .Q, .W, .E, .R => {
            const slot: u8 = @intCast(@backingInt(skill) - 1);
            var do_cast = true;
            if (kind == .ash) switch (slot) {
                0 => {
                    if (opt.n_tgt == 0) tp(g, 1, 0, 1.4, 0);
                    castSlot(g, 0, aim_pt);
                    g.command(g.player, .{ .attack = g.heroes[1][0] });
                    do_cast = false;
                },
                1 => if (opt.n_tgt == 0) {
                    tp(g, 1, 0, 2.0, 1.0);
                    tp(g, 1, 1, 1.8, -1.4);
                },
                2 => for (0..64) |i| if (game.kits.ash.wallAhead(g, g.w.get(g.player, .pos).?.p, g.w.get(g.player, .pos).?.p.add(Vec2.fromAngle(@as(f32, @floatFromInt(i)) * 0.098).mul(600)), 600)) |w| {
                    castSlot(g, 2, g.w.get(g.player, .pos).?.p.add(Vec2.fromAngle(@as(f32, @floatFromInt(i)) * 0.098).mul(600)));
                    g.command(g.player, .{ .aim = w.p.add(w.n.mul(800)).add(aim_pt.sub(w.p).norm().mul(300)) });
                    const ld = game.kits.ash.vaultDir(&k.ash, w.p);
                    g.teleport(g.heroes[1][0], w.p.add(ld.mul(360)));
                    cam_at = w.p.add(ld.mul(320));
                    do_cast = false;
                    break;
                },
                3 => {
                    const d0 = g.w.get(g.heroes[1][0], .pos).?.p;
                    for ([_]Vec2{ g.w.get(g.heroes[1][1], .pos).?.p.add(.{ .x = 120, .y = -180 }), d0.add(.{ .x = 260, .y = 260 }), d0.add(.{ .x = -60, .y = -40 }) }) |p| castSlot(g, 3, p);
                    do_cast = false;
                },
                else => {},
            } else if (kind == .xerath and slot == 0 and opt.n_tgt == 0 and opt.aim == null) {
                tp(g, 1, 0, 4.2, 0);
                tp(g, 1, 1, 7.2, 0);
                out_aim = u(arena + 9.0, 39);
                castSlot(g, 0, out_aim);
                cam_at = u(arena + 4.4, 39);
                do_cast = false;
            } else if (kind == .twitch and slot == 2) {
                for (0..2) |ti| if (g.aliveUnit(g.heroes[1][ti]) != null) {
                    k.dyn.ent[ti] = g.heroes[1][ti];
                    k.dyn.u[ti] = 6;
                    k.dyn.f[ti] = 6.0;
                    if (g.w.get(g.heroes[1][ti], .buffs)) |bf| bf.add(.{ .kind = .stats, .value = 6.0, .time = 6.0, .dur = 6.0, .src = g.player });
                };
            } else if (kind == .belveth and slot == 3) {
                k.dyn.pt[0] = aim_pt;
                k.dyn.f[7] = 15.0;
                if (g.fields.spawnGroundZone(g.player, g.w.get(g.player, .unit).?.team, aim_pt, 85.0, 15.0, 0, 0, .true_damage)) |zi| g.fields.list[zi].slot = 3;
            } else if (kind == .tahm_kench and slot == 2) {
                k.dyn.f[4] = g.w.get(g.player, .health).?.max * 0.45;
                k.dyn.f[5] = 4.0;
            }
            if (do_cast) castSlot(g, slot, aim_pt);
        },
        .hit => if (opt.n_tgt == 0) tp(g, 1, 0, 2.2, 0),
    }
    if (opt.cam) |cp| cam_at = u(arena + cp.x, 39 + cp.y);
    return .{ .cam = cam_at, .aim = out_aim };
}
fn stepTicks(g: *game.Game, sc: *scene.Scene, gpa: std.mem.Allocator, fx: *vfx.Vfx, cam_at: Vec2, zoom: f32, acc: *f32, time: f32) void {
    while (acc.* >= game.dt) : (acc.* -= game.dt) {
        g.tick();
        fx.consume(g);
        g.events.clearRetainingCapacity();
    }
    buildStageScene(g, sc, gpa, fx, cam_at, zoom, time, acc.* / game.dt);
}
fn copyTile(bgra: []const u8, sheet: []u8, sw: u32, x0: u32, y0: u32, tw: u32, th: u32) void {
    for (0..th) |y| for (0..tw) |x| {
        const sx0 = x * W / tw;
        const sx1 = @max(sx0 + 1, (x + 1) * W / tw);
        const sy0 = y * H / th;
        const sy1 = @max(sy0 + 1, (y + 1) * H / th);
        var sum: [3]u32 = .{ 0, 0, 0 };
        for (sy0..sy1) |yy| for (sx0..sx1) |xx| for (0..3) |c_i| {
            sum[c_i] += bgra[(yy * W + xx) * 4 + 2 - c_i];
        };
        for (0..3) |c_i| sheet[((y0 + y) * sw + x0 + x) * 3 + c_i] = @intCast(sum[c_i] / @as(u32, @intCast((sx1 - sx0) * (sy1 - sy0))));
    };
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    var args = try init.minimal.args.iterateAllocator(gpa);
    defer args.deinit();
    _ = args.next();
    const spec = try parseSpec(args.next() orelse "warden:Q");
    var opt = try parseCliOpts(&args);
    if (spec.kind == .xerath and spec.skill == .Q and opt.n_recast == 0) {
        opt.recasts[0] = 1.4;
        opt.n_recast = 1;
    }
    state.flat_ground = true;
    state.side = 0;
    var off = try offscreen.Offscreen.init("look-vfx", W, H);
    defer off.deinit();
    var gpu = try initGpu(gpa, io, &off);
    defer deinitGpu(&gpu);
    zon_play.initGlobal(gpa, io, "");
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
        g.teleport(e, ([3]Vec2{ u(arena + 4.2, 40.6), u(arena + 4.6, 37.2), u(110, 60) })[@min(i, 2)]);
        g.w.get(e, .attack).?.cd = 1e9;
        if (eff_tgt_hp == null or i != 0)
            g.w.get(e, .buffs).?.add(.{ .kind = .regen, .value = 3000, .time = 1e9 })
        else if (g.w.get(e, .hero)) |dh| while (dh.level < game.data.max_level) g.giveXp(e, game.data.xpForNext(dh.level));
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
    var cam_at = if (opt.cam) |cp| u(arena + cp.x, 39 + cp.y) else u(arena + 1.6, 39);
    for (0..100) |wi| {
        if (wi == 90) {
            fx.reset();
            g.events.clearRetainingCapacity();
        }
        time += game.dt;
        acc += game.dt;
        stepTicks(g, &sc, gpa, fx, cam_at, zoom, &acc, time);
    }
    if (eff_tgt_hp) |frac| {
        const thp = g.w.get(g.heroes[1][0], .health).?;
        thp.hp = @max(1.0, thp.max * std.math.clamp(frac, 0.01, 1.0));
    }
    const setup = setupSkill(g, spec.kind, spec.skill, &opt);
    cam_at = setup.cam;
    fx.consume(g);
    g.events.clearRetainingCapacity();
    const total_frames: usize = @intFromFloat(@round((opt.dur orelse if (spec.kind == .xerath and spec.skill == .Q) @as(f32, 2.9) else ([6]f32{ 1.4, 1.8, 1.8, 1.8, 4.2, 2.4 })[@backingInt(spec.skill)]) * 60.0));
    const out_path = if (opt.out) |op| try gpa.dupe(u8, op) else try std.fmt.allocPrint(gpa, "zig-out/look/vfx_{s}_{s}.{s}", .{ @tagName(spec.kind), spec.name, @tagName(opt.mode) });
    defer gpa.free(out_path);
    if (std.fs.path.dirname(out_path)) |dir| std.Io.Dir.cwd().createDirPath(io, dir) catch {};
    const bgra = try gpa.alloc(u8, @as(usize, W) * H * 4);
    defer gpa.free(bgra);
    const out_fps: f32 = 60.0 / @max(opt.slow, 1.0);
    var video: ?Video = if (opt.mode == .mp4) try Video.initFps(gpa, io, out_path, W, H, out_fps) else null;
    errdefer if (video) |*v| v.abort();
    const tw: u32 = 420;
    const th: u32 = 236;
    const sw = 4 * (tw + 2);
    const sheet: []u8 = if (opt.mode == .png) try gpa.alloc(u8, sw * 3 * (th + 2) * 3) else &.{};
    defer if (sheet.len > 0) gpa.free(sheet);
    if (sheet.len > 0) @memset(sheet, 0);
    const ab = &game.data.hero(spec.kind).abilities;
    const hit_rows: [5]struct { f32, game.data.DamageType, bool, bool, ?game.data.Style } = switch (spec.kind) {
        .warden => .{ .{ 160, .physical, true, false, null }, .{ 380, .physical, true, true, null }, .{ 340, .physical, false, false, .cleave }, .{ 320, .physical, false, false, .charge }, .{ 520, .physical, false, false, .sunder } },
        .ash => .{ .{ 160, .physical, true, false, null }, .{ 340, .physical, true, false, .whet }, .{ 300, .physical, true, false, .whirl }, .{ 320, .physical, false, false, .vault }, .{ 520, .physical, false, false, .grove } },
        .aatrox => .{ .{ 160, .physical, true, false, null }, .{ 380, .physical, true, true, null }, .{ 340, .physical, false, false, .aatrox_q }, .{ 240, .physical, false, false, .aatrox_w }, .{ 480, .physical, false, false, .aatrox_r } },
        else => .{ .{ 160, .physical, true, false, null }, .{ 360, .physical, true, true, null }, .{ 300, ab[0].dtype, false, false, ab[0].style }, .{ 260, ab[1].dtype, false, false, ab[1].style }, .{ 460, ab[3].dtype, false, false, ab[3].style } },
    };
    var hit_idx: usize = 0;
    var tile_i: usize = 0;
    var recast_idx: usize = 0;
    var pushed_frames: usize = 0;
    var done: [4]bool = @splat(false);
    var combo_sent: [8]bool = @splat(false);
    for (0..total_frames) |fi| {
        const t_clip = @as(f32, @floatFromInt(fi + 1)) * game.dt;
        time += game.dt;
        while (recast_idx < opt.n_recast and t_clip >= opt.recasts[recast_idx]) : (recast_idx += 1) if (spec.skill != .A and spec.skill != .hit) castSlot(g, @intCast(@backingInt(spec.skill) - 1), setup.aim);
        for (0..opt.n_combo) |ci| if (!combo_sent[ci] and t_clip >= opt.combos[ci].t) {
            castSlot(g, opt.combos[ci].slot, setup.aim);
            combo_sent[ci] = true;
        };
        for ([_]?f32{ opt.attack_t, opt.kill_summon_t, opt.lethal_t, opt.lethal_ally_t }, 0..) |t_opt, ti| if (t_opt) |tt| if (!done[ti] and t_clip >= tt) {
            done[ti] = true;
            if (ti == 0) g.command(g.player, .{ .attack = g.heroes[1][0] }) else if (ti == 1) {
                var sq = g.w.query(&.{ .summon, .unit, .health });
                while (sq.next()) |sr| if (sr.get(.summon).owner.eql(g.player) and sr.get(.unit).alive) {
                    sr.get(.health).hp = 0;
                    sr.get(.unit).alive = false;
                    break;
                };
            } else if (ti == 2 or g.heroes[0].len > 1) g.hit(.{ .src = if (g.heroes[1].len > 0) g.heroes[1][0] else g.player, .dst = if (ti == 2) g.player else g.heroes[0][1], .amount = 99999, .dtype = .true_damage });
        };
        if (spec.skill == .hit and hit_idx < 5 and t_clip >= ([_]f32{ 0.05, 0.55, 1.05, 1.55, 2.05 })[hit_idx]) {
            const hr = hit_rows[hit_idx];
            g.hit(.{ .src = g.player, .dst = g.heroes[1][0], .amount = hr[0], .dtype = hr[1], .flags = .{ .basic = hr[2], .ability = !hr[2], .crit = hr[3] }, .style = hr[4] });
            hit_idx += 1;
        }
        acc += game.dt;
        stepTicks(g, &sc, gpa, fx, cam_at, zoom, &acc, time);
        var pv_buf: [16]vfx_zon.Manager.DirtyUpload = undefined;
        try renderGpu(&gpu, &sc, zon_play.collectDirtyRaw(&pv_buf), bgra);
        if (video) |*v| if ((opt.ss == null or t_clip >= opt.ss.?) and (opt.to == null or t_clip <= opt.to.?)) {
            try v.pushFrame(bgra);
            pushed_frames += 1;
        };
        if (sheet.len > 0 and tile_i < 12 and fi == (tile_i * (total_frames - 1)) / 11) {
            copyTile(bgra, sheet, sw, @intCast((tile_i % 4) * (tw + 2)), @intCast((tile_i / 4) * (th + 2)), tw, th);
            tile_i += 1;
        }
    }
    if (video) |*v| {
        try v.finish();
        std.debug.print("{s} {d}x{d} {d:.2}fps {d} frames\n", .{ out_path, W, H, out_fps, pushed_frames });
    } else {
        try png.write(gpa, io, out_path, sheet, sw, 3 * (th + 2));
        std.debug.print("{s} {d}x{d}\n", .{ out_path, sw, 3 * (th + 2) });
    }
}
