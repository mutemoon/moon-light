//! Standalone pure-UI offscreen renderer: no 3D world, no assets.bin, only ui.vert + ui.frag.
const std = @import("std");
const c = @import("c");
const math = @import("math");
const style = @import("style.zig");
const game = @import("sim/game.zig");
const scene = @import("gfx/scene.zig");
const sync = @import("gfx/sync.zig");
const vk = @import("gfx/vk.zig");
const offscreen = @import("gfx/offscreen.zig");
const ui_pass = @import("gfx/ui_pass.zig");
const VfxTex = @import("gfx/vfxtex_gpu.zig").Gpu;
const text = @import("gfx/text.zig");
const ui_mod = @import("ui.zig");
const hud_mod = @import("hud.zig");

const W: u32 = 1280;
const H: u32 = 720;

const FakeCam = struct {
    at: math.Vec2 = .{ .x = 1800, .y = 1800 },
    zoom: f32 = 21,
    pub fn project(cam: *const FakeCam, p: math.Vec2, _: f32, w: f32, h: f32) ?math.Vec2 {
        return .{ .x = w * 0.5 + (p.x - cam.at.x) * 0.45, .y = h * 0.36 - (p.y - cam.at.y) * 0.45 };
    }
};

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    var off = try offscreen.Offscreen.init("look-ui", W, H);
    defer off.deinit();

    var font = try text.Font.init(gpa);
    defer font.deinit();
    var sc: scene.Scene = .{};
    defer sc.deinit(gpa);
    sc.uniform = .{
        .view_proj = .identity,
        .light_proj = .identity,
        .eye = .{ 0, 0, 0, 1 },
        .sun = .{ 0, 1, 0, 1.0 },
        .screen = .{ @floatFromInt(W), @floatFromInt(H), 0, 0 },
        .light_pos = @splat(@splat(0)),
        .light_col = @splat(@splat(0)),
        .style = scene.defaultStyle(),
    };

    const g = try game.Game.create(gpa, .{ .seed = 7, .player = .warden, .sandbox = true, .fog = false });
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    while (h.level < 18) g.giveXp(g.player, game.data.xpForNext(h.level));
    const php = g.w.get(g.player, .health).?;
    php.hp = php.max * 0.62;
    php.shield = 260;
    h.gold = 1425;
    h.cs = 37;
    h.mp = 260;
    h.items[0] = .dorans_blade;
    h.items[1] = .boots;
    g.teleport(g.player, .{ .x = 1400, .y = 1950 });
    _ = g.spawnMinion(.melee, 1, 1, .{ .x = 1800, .y = 1950 }, false);
    const foe = g.spawnMinion(.siege, 1, 1, .{ .x = 2200, .y = 1950 }, false);
    g.w.get(foe, .health).?.hp = 1100;

    var hud: hud_mod.Hud = .{};
    var args = try init.minimal.args.iterateAllocator(gpa);
    defer args.deinit();
    _ = args.next();
    if (args.next()) |arg| if (std.mem.eql(u8, arg, "shop")) {
        hud.shop_open = true;
    };
    var cam: FakeCam = .{};
    var ui: ui_mod.Ui = .{ .gpa = gpa, .s = &sc, .font = &font, .w = @floatFromInt(W), .h = @floatFromInt(H), .k = 1 };
    for (0..3) |_| {
        sc.clear();
        hud.draw(&ui, g, &cam, 1, 0.016);
    }

    const bindings = [_]c.VkDescriptorSetLayoutBinding{
        .{ .binding = 0, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_ALL_GRAPHICS },
        .{ .binding = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
        .{ .binding = 2, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
        .{ .binding = 3, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
        .{ .binding = 5, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_FRAGMENT_BIT },
        VfxTex.layoutBinding(),
    };
    var vfxtex = try VfxTex.init(gpa, off.dev, off.mp);
    defer vfxtex.deinit(off.dev);
    var dsl: c.VkDescriptorSetLayout = undefined;
    try vk.check(c.vkCreateDescriptorSetLayout(off.dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = bindings.len, .pBindings = &bindings }, null, &dsl));
    defer c.vkDestroyDescriptorSetLayout(off.dev, dsl, null);
    var layout: c.VkPipelineLayout = undefined;
    try vk.check(c.vkCreatePipelineLayout(off.dev, &.{ .sType = c.VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 1, .pSetLayouts = &dsl }, null, &layout));
    defer c.vkDestroyPipelineLayout(off.dev, layout, null);
    const pipe = try ui_pass.createPipeline(off.dev, layout, offscreen.format, @embedFile("ui.vert"), @embedFile("ui.frag"));
    defer c.vkDestroyPipeline(off.dev, pipe, null);

    var smp: c.VkSampler = undefined;
    try vk.check(c.vkCreateSampler(off.dev, &.{ .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, .magFilter = c.VK_FILTER_LINEAR, .minFilter = c.VK_FILTER_LINEAR }, null, &smp));
    defer c.vkDestroySampler(off.dev, smp, null);

    const col = c.VK_IMAGE_ASPECT_COLOR_BIT;
    const dummy = try vk.createImage(off.dev, off.mp, 1, 1, c.VK_FORMAT_R8G8B8A8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col);
    defer vk.destroyImage(off.dev, dummy);
    const font_im = try vk.createImage(off.dev, off.mp, text.atlas_size, text.atlas_size, c.VK_FORMAT_R8_UNORM, c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT, 1, col);
    defer vk.destroyImage(off.dev, font_im);

    const ubo = try vk.createBuffer(off.dev, off.mp, @sizeOf(scene.FrameUniform), c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT);
    defer vk.destroyBuffer(off.dev, ubo);
    @memcpy(ubo.ptr[0..@sizeOf(scene.FrameUniform)], std.mem.asBytes(&sc.uniform));
    const vbuf = try vk.createBuffer(off.dev, off.mp, @sizeOf(ui_pass.UiQuad) * ui_pass.max_ui, c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT);
    defer vk.destroyBuffer(off.dev, vbuf);
    const nu = @min(sc.ui.items.len, ui_pass.max_ui);
    const ub = std.mem.sliceAsBytes(sc.ui.items[0..nu]);
    @memcpy(vbuf.ptr[0..ub.len], ub);

    const dum_st = try vk.createBuffer(off.dev, off.mp, 4, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
    defer vk.destroyBuffer(off.dev, dum_st);
    @memset(dum_st.ptr[0..4], 0);
    const font_st = try vk.createBuffer(off.dev, off.mp, font.pixels.len, c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
    defer vk.destroyBuffer(off.dev, font_st);
    @memcpy(font_st.ptr[0..font.pixels.len], font.pixels);

    const ps = [_]c.VkDescriptorPoolSize{
        .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1 },
        .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 5 },
    };
    var dpool: c.VkDescriptorPool = undefined;
    try vk.check(c.vkCreateDescriptorPool(off.dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = 1, .poolSizeCount = ps.len, .pPoolSizes = &ps }, null, &dpool));
    defer c.vkDestroyDescriptorPool(off.dev, dpool, null);
    var dset: c.VkDescriptorSet = undefined;
    try vk.check(c.vkAllocateDescriptorSets(off.dev, &.{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = dpool, .descriptorSetCount = 1, .pSetLayouts = &dsl }, &dset));
    const bi: c.VkDescriptorBufferInfo = .{ .buffer = ubo.buf, .range = @sizeOf(scene.FrameUniform) };
    const di: c.VkDescriptorImageInfo = .{ .sampler = smp, .imageView = dummy.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
    const fi: c.VkDescriptorImageInfo = .{ .sampler = smp, .imageView = font_im.view, .imageLayout = c.VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
    const vti = vfxtex.info();
    const ws = [_]c.VkWriteDescriptorSet{
        VfxTex.write(dset, &vti),
        .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 0, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .pBufferInfo = &bi },
        .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 1, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &di },
        .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 2, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &di },
        .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 3, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &fi },
        .{ .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = dset, .dstBinding = 5, .descriptorCount = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &di },
    };
    c.vkUpdateDescriptorSets(off.dev, ws.len, &ws, 0, null);

    const cmd = try off.begin();
    sync.toDst(cmd, dummy.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
    sync.copyToImage(cmd, dum_st.buf, dummy.img, 1, 0, 1);
    sync.toRead(cmd, dummy.img);

    sync.toDst(cmd, font_im.img, c.VK_IMAGE_LAYOUT_UNDEFINED);
    sync.copyToImage(cmd, font_st.buf, font_im.img, text.atlas_size, 0, text.atlas_size);
    sync.toRead(cmd, font_im.img);
    vfxtex.record(cmd);

    sync.barrier(cmd, off.target.img, col, sync.undef(sync.s_color), sync.s_blend);
    const ca: c.VkRenderingAttachmentInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
        .imageView = off.target.view,
        .imageLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
        .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
        .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
        .clearValue = .{ .color = .{ .float32 = .{ style.ink[0], style.ink[1], style.ink[2], 1 } } },
    };
    const ri: c.VkRenderingInfo = .{
        .sType = c.VK_STRUCTURE_TYPE_RENDERING_INFO,
        .renderArea = .{ .extent = .{ .width = W, .height = H } },
        .layerCount = 1,
        .colorAttachmentCount = 1,
        .pColorAttachments = &ca,
    };
    c.vkCmdBeginRendering(cmd, &ri);
    sync.setViewport(cmd, W, H);
    c.vkCmdBindDescriptorSets(cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, layout, 0, 1, &dset, 0, null);
    ui_pass.draw(cmd, pipe, vbuf.buf, nu);
    c.vkCmdEndRendering(cmd);

    const bgra = try gpa.alloc(u8, @as(usize, W) * H * 4);
    defer gpa.free(bgra);
    try off.endAndReadback(bgra);
    std.Io.Dir.cwd().createDirPath(init.io, "zig-out/look") catch {};
    try offscreen.writePng(gpa, init.io, "zig-out/look/ui_only.png", bgra, W, H);
    std.debug.print("zig-out/look/ui_only.png {d}x{d}\n", .{ W, H });
}
