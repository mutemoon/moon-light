//! Data-driven .zon VFX asset schema, std.zon parser, 16-slot LRU cache, hot-reloader & validator.
const std = @import("std");
const game = @import("sim/game.zig");
const style = @import("style.zig");
const vfx = @import("vfx.zig");
const vfx_mesh = @import("vfx_mesh.zig");
const rt = @import("vfxtex/root.zig").runtime;
const sh_vt = @import("vfxtex/root.zig").shared;

const data = game.data;

pub const PalColor = enum { gold, moon, ink, sprout, flame, ice, void_c, mist, blood, storm };
pub const ColSlot = enum { a, b, c, d, t };
pub const RampKind = enum { strike, bloom, mark, smoke, ember };
pub const Pt = enum { ground, chest, head, grip, off_head };

pub fn palRgb(p: PalColor) [3]f32 {
    return switch (p) {
        .gold => style.gold,
        .moon => style.moon,
        .ink => style.ink,
        .sprout => style.ui.sprout,
        .flame => style.ember,
        .ice => style.lumen,
        .void_c => style.ui.magic,
        .mist => style.celadon,
        .blood => style.ui.bad,
        .storm => style.ui.mp,
    };
}

pub fn pickCol(col: ColSlot, hue: [3]f32, accent: [3]f32, team_col: [3]f32) [3]f32 {
    return switch (col) {
        .a => hue,
        .b => accent,
        .c => style.moon,
        .d => style.ink,
        .t => team_col,
    };
}

pub fn pickRamp(k: RampKind) *const vfx.Ramp {
    return switch (k) {
        .strike => &vfx.ramp.strike,
        .bloom => &vfx.ramp.bloom,
        .mark => &vfx.ramp.mark,
        .smoke => &vfx.ramp.smoke,
        .ember => &vfx.ramp.ember,
    };
}

pub const BeatKind = enum { shell, stamp, sprite, emit, flash, shock, light, fissure, afterimage };

pub const BeatDef = struct {
    what: BeatKind = .sprite,
    pt: Pt = .ground,
    at: f32 = 0,
    col: ColSlot = .a,
    col2: ?ColSlot = null,
    k: f32 = 1.0,
    a: f32 = 0.9,
    r: f32 = 1.0,
    r_mul: f32 = 0,
    h: f32 = 1.0,
    h_mul: f32 = 0,
    dur: f32 = 0.35,
    dur_mul: f32 = 0,
    fwd: f32 = 0,
    up: f32 = 0,
    right: f32 = 0,
    tex: []const u8 = "",
    mask: []const u8 = "",
    flow: f32 = 0,
    erode: f32 = 0.5,
    scroll: [2]f32 = .{ 0.6, 0.2 },
    mscale: f32 = 1.5,
    toon: bool = false,
    distort: bool = false,
    ramp: RampKind = .bloom,
    shake: f32 = 0,
    // shell extras
    shell_kind: vfx_mesh.Kind = .dome,
    half: f32 = 1.2,
    tilt: f32 = 0,
    spin: f32 = 0,
    wrap: f32 = 2,
    rim: f32 = 1,
    s0: f32 = 0.7,
    s1: f32 = 1.5,
    ink: bool = false,
    // stamp / sprite / emit extras
    rot_rel: f32 = 0,
    add: f32 = 1,
    over: bool = true,
    pk: vfx.PK = .glow,
    count: u16 = 8,
    speed: [2]f32 = .{ 1, 3 },
    jitter: f32 = 0.3,
    spread: f32 = 0.8,
    life: [2]f32 = .{ 0.3, 0.6 },
    // afterimage extras
    after_count: u8 = 0,
};

pub const ProjVfx = struct {
    tex: []const u8 = "",
    mask: []const u8 = "",
    shell_kind: ?vfx_mesh.Kind = null,
    r: f32 = 0.55,
    h: f32 = 0.9,
    spin: f32 = 2.0,
    ink: bool = false,
    toon: bool = false,
    distort: bool = false,
    col: ColSlot = .a,
    trail_w: f32 = 0.55,
    trail_l: f32 = 1.6,
};

pub const FieldVfx = struct {
    tex: []const u8 = "",
    mask: []const u8 = "",
    shell_kind: vfx_mesh.Kind = .curtain,
    ground_tex: []const u8 = "",
    h: f32 = 2.6,
    spin: f32 = 0.8,
    scroll: [2]f32 = .{ 1.2, 0.3 },
    mscale: f32 = 1.8,
    ink: bool = false,
    toon: bool = false,
    distort: bool = true,
    col: ColSlot = .a,
    col2: ColSlot = .b,
};

pub const OrbitItem = struct {
    pt: Pt = .chest,
    tex: []const u8 = "",
    count: u8 = 1,
    orbit_r: f32 = 0.9,
    up: f32 = 0.2,
    speed: f32 = 1.5,
    size: f32 = 0.38,
    spin: f32 = 1.0,
    col: ColSlot = .a,
    min_stacks: u16 = 0,
    shell_kind: ?vfx_mesh.Kind = null,
    ink: bool = false,
    toon: bool = false,
};

pub const SkillVfx = struct {
    cast: []const BeatDef = &.{},
    release: []const BeatDef = &.{},
    area: []const BeatDef = &.{},
    on_hit: []const BeatDef = &.{},
    proj: ?ProjVfx = null,
    field: ?FieldVfx = null,
};

pub const HitVfx = struct {
    tex: []const u8 = "",
    slash_tex: []const u8 = "",
    scale: f32 = 1.0,
    toon: bool = false,
    col: ColSlot = .a,
};

pub const HeroVfx = struct {
    accent: PalColor = .gold,
    textures: []const rt.TexDef,
    signature: []const OrbitItem = &.{},
    skills: [4]SkillVfx = .{ .{}, .{}, .{}, .{} },
    hit: HitVfx = .{},
};

pub const TexEntry = struct {
    name: []const u8,
    layer: u16,
    grid: u8,
    variants: bool,
    toon: bool,
};

pub const Slot = struct {
    active: bool = false,
    kind: data.HeroKind = .warden,
    slot_idx: u32 = 0,
    last_use: u64 = 0,
    mtime: i96 = 0,
    dirty: bool = false,
    arena: ?std.heap.ArenaAllocator = null,
    def: HeroVfx = undefined,
    mip_bytes: []u8 = &.{},
    mip_offsets: [vfx.vt.mips]usize = @splat(0),
};

pub const Manager = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    slots: [rt.dyn_slots]Slot = @splat(.{}),
    missing: [data.hero_count]bool = @splat(false),
    tick_id: u64 = 1,
    reload_acc: f32 = 0,
    err_buf: [192]u8 = @splat(0),
    err_len: usize = 0,

    pub fn init(gpa: std.mem.Allocator, io: std.Io) Manager {
        var m: Manager = .{ .gpa = gpa, .io = io };
        for (&m.slots, 0..) |*s, i| s.slot_idx = @intCast(i);
        return m;
    }

    pub fn deinit(m: *Manager) void {
        for (&m.slots) |*s| {
            if (s.arena) |*a| a.deinit();
            if (s.mip_bytes.len > 0) m.gpa.free(s.mip_bytes);
        }
        m.* = undefined;
    }

    pub fn lastError(m: *const Manager) []const u8 {
        return m.err_buf[0..m.err_len];
    }

    fn setError(m: *Manager, comptime fmt: []const u8, args: anytype) void {
        const s = std.fmt.bufPrint(&m.err_buf, fmt, args) catch &m.err_buf;
        m.err_len = s.len;
    }

    pub fn ensureLoaded(m: *Manager, kind: data.HeroKind) ?*const Slot {
        m.tick_id +%= 1;
        for (&m.slots) |*s| if (s.active and s.kind == kind) {
            s.last_use = m.tick_id;
            return s;
        };
        if (m.missing[@intFromEnum(kind)]) return null;
        var path_buf: [96]u8 = undefined;
        const path = std.fmt.bufPrint(&path_buf, "assets/vfx/{s}.zon", .{@tagName(kind)}) catch return null;
        const st = std.Io.Dir.cwd().statFile(m.io, path, .{}) catch {
            m.missing[@intFromEnum(kind)] = true;
            return null;
        };
        const target = m.allocSlot();
        m.loadIntoSlot(target, kind, path, st.mtime.toNanoseconds()) catch return null;
        return target;
    }

    fn allocSlot(m: *Manager) *Slot {
        for (&m.slots) |*s| if (!s.active) return s;
        var best = &m.slots[0];
        for (&m.slots) |*s| if (s.last_use < best.last_use) {
            best = s;
        };
        return best;
    }

    fn loadIntoSlot(m: *Manager, s: *Slot, kind: data.HeroKind, path: []const u8, mtime: i96) !void {
        var new_arena = std.heap.ArenaAllocator.init(m.gpa);
        errdefer new_arena.deinit();
        const def = parseFile(m.gpa, new_arena.allocator(), m.io, path, &m.err_buf, &m.err_len) catch |e| return e;
        _ = validateHeroVfx(&def, path, &m.err_buf, &m.err_len) catch return error.InvalidVfxZon;
        m.err_len = 0;

        if (s.mip_bytes.len == 0) {
            const bytes = rt.slotMipOffsets(&s.mip_offsets);
            s.mip_bytes = try m.gpa.alloc(u8, bytes);
        }
        rt.buildSlotMips(def.textures, s.mip_bytes, s.mip_offsets);
        if (s.arena) |*old| old.deinit();
        s.arena = new_arena;
        s.def = def;
        s.kind = kind;
        s.mtime = mtime;
        s.last_use = m.tick_id;
        s.active = true;
        s.dirty = true;
    }

    /// Checks active resident `.zon` files every 0.25s and hot-reloads modified ones cleanly.
    pub fn pollHotReload(m: *Manager, dt: f32) void {
        m.reload_acc += dt;
        if (m.reload_acc < 0.25) return;
        m.reload_acc = 0;
        var path_buf: [96]u8 = undefined;
        for (&m.slots) |*s| {
            if (!s.active) continue;
            const path = std.fmt.bufPrint(&path_buf, "assets/vfx/{s}.zon", .{@tagName(s.kind)}) catch continue;
            const st = std.Io.Dir.cwd().statFile(m.io, path, .{}) catch continue;
            const mt = st.mtime.toNanoseconds();
            if (mt != s.mtime) {
                // Keep old valid slot alive if parse fails; just update mtime so we don't spam error parses.
                m.loadIntoSlot(s, s.kind, path, mt) catch {
                    s.mtime = mt;
                };
            }
        }
    }

    pub const DirtyUpload = struct { slot: u32, bytes: []const u8 };
    pub fn collectDirty(m: *Manager, out: *[rt.dyn_slots]DirtyUpload) []const DirtyUpload {
        var n: usize = 0;
        for (&m.slots) |*s| {
            if (s.active and s.dirty and s.mip_bytes.len > 0) {
                s.dirty = false;
                out[n] = .{ .slot = s.slot_idx, .bytes = s.mip_bytes };
                n += 1;
            }
        }
        return out[0..n];
    }
};

pub fn resolveTex(s: *const Slot, name: []const u8, flow: f32, erode: f32, toon: bool, mask_name: []const u8, scroll: [2]f32, mscale: f32, distort: bool) ?vfx.Tex {
    if (name.len == 0) return null;
    var base = resolveSingle(s, name) orelse return null;
    base.flow = flow;
    base.erode = erode;
    base.toon = base.toon or toon;
    if (mask_name.len > 0) {
        if (resolveSingle(s, mask_name)) |msk| {
            base = base.masked(msk, .{ .scroll = scroll, .scale = mscale, .distort = distort });
        }
    }
    return base;
}

fn resolveSingle(s: *const Slot, name: []const u8) ?vfx.Tex {
    if (std.mem.startsWith(u8, name, "shared.")) {
        const sub = name["shared.".len..];
        inline for (std.enums.values(sh_vt.T)) |ev| {
            if (std.mem.eql(u8, @tagName(ev), sub)) return vfx.tex(sh_vt, ev, .{});
        }
        return null;
    }
    for (s.def.textures, 0..) |*td, i| {
        if (std.mem.eql(u8, td.name, name)) {
            return .{
                .layer = rt.slotLayer(s.slot_idx, @intCast(i)),
                .grid = td.grid,
                .variants = td.variants,
                .toon = td.toon,
            };
        }
    }
    return null;
}

fn hasTexName(def: *const HeroVfx, name: []const u8) bool {
    if (name.len == 0) return true;
    if (std.mem.startsWith(u8, name, "shared.")) {
        const sub = name["shared.".len..];
        inline for (std.enums.values(sh_vt.T)) |ev| {
            if (std.mem.eql(u8, @tagName(ev), sub)) return true;
        }
        return false;
    }
    for (def.textures) |*td| if (std.mem.eql(u8, td.name, name)) return true;
    return false;
}

pub fn parseFile(gpa: std.mem.Allocator, arena: std.mem.Allocator, io: std.Io, path: []const u8, err_buf: *[192]u8, err_len: *usize) !HeroVfx {
    const raw = std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(512 * 1024)) catch return error.FileOpenFailed;
    defer gpa.free(raw);
    const src_buf = try gpa.alloc(u8, raw.len + 1);
    defer gpa.free(src_buf);
    @memcpy(src_buf[0..raw.len], raw);
    src_buf[raw.len] = 0;
    const src_z: [:0]const u8 = src_buf[0..raw.len :0];
    var diag: std.zon.parse.Diagnostics = undefined;
    @setEvalBranchQuota(25000);
    return std.zon.parse.fromSlice(HeroVfx, .{
        .gpa = gpa,
        .arena = arena,
        .source = src_z,
        .diagnostics = &diag,
    }) catch |e| {
        if (e == error.ParseZon) {
            if (diag.errors.len > 0) {
                const er = diag.errors[0];
                const msg = std.fmt.bufPrint(err_buf, "VFX热重载错误 {s}:{d}:{d} {s}", .{ path, er.loc.line + 1, er.loc.column + 1, er.msg }) catch err_buf[0..0];
                err_len.* = msg.len;
            }
        }
        return e;
    };
}

pub fn validateHeroVfx(def: *const HeroVfx, path: []const u8, err_buf: *[192]u8, err_len: *usize) !u64 {
    if (def.textures.len == 0 or def.textures.len > rt.max_per_hero) {
        const msg = std.fmt.bufPrint(err_buf, "{s}: textures 数量须在 1..{d} 之间", .{ path, rt.max_per_hero }) catch err_buf[0..0];
        err_len.* = msg.len;
        return error.BadTextureCount;
    }
    for (def.textures) |*td| {
        if (td.layers.len == 0) {
            const msg = std.fmt.bufPrint(err_buf, "{s}: texture '{s}' 缺少 layers", .{ path, td.name }) catch err_buf[0..0];
            err_len.* = msg.len;
            return error.EmptyLayers;
        }
    }
    const chk = struct {
        fn ref(d: *const HeroVfx, nm: []const u8, p: []const u8, eb: *[192]u8, el: *usize) !void {
            if (!hasTexName(d, nm)) {
                const msg = std.fmt.bufPrint(eb, "{s}: 未定义贴图引用 '{s}'", .{ p, nm }) catch eb[0..0];
                el.* = msg.len;
                return error.UnknownTexture;
            }
        }
    }.ref;
    try chk(def, def.hit.tex, path, err_buf, err_len);
    try chk(def, def.hit.slash_tex, path, err_buf, err_len);
    for (def.signature) |*sg| try chk(def, sg.tex, path, err_buf, err_len);
    for (&def.skills) |*sk| {
        if (sk.proj) |pr| {
            try chk(def, pr.tex, path, err_buf, err_len);
            try chk(def, pr.mask, path, err_buf, err_len);
        }
        if (sk.field) |fd| {
            try chk(def, fd.tex, path, err_buf, err_len);
            try chk(def, fd.mask, path, err_buf, err_len);
            try chk(def, fd.ground_tex, path, err_buf, err_len);
        }
        for (&[_][]const BeatDef{ sk.cast, sk.release, sk.area, sk.on_hit }) |beats| {
            for (beats) |*b| {
                try chk(def, b.tex, path, err_buf, err_len);
                try chk(def, b.mask, path, err_buf, err_len);
            }
        }
    }
    var h: u64 = 0xcbf29ce484222325;
    const mixU64 = struct {
        fn f(acc: *u64, val: u64) void {
            acc.* = (acc.* ^ val) *% 0x100000001b3;
        }
    }.f;
    mixU64(&h, @intFromEnum(def.accent));
    for (def.textures) |*td| {
        for (td.layers) |*ly| {
            mixU64(&h, @intFromEnum(ly.prim));
            mixU64(&h, @intFromEnum(ly.op));
            mixU64(&h, @as(u32, @bitCast(ly.scale)));
            mixU64(&h, @as(u32, @bitCast(ly.rot)));
            mixU64(&h, @as(u32, @bitCast(ly.weight)));
            mixU64(&h, @as(u32, @bitCast(ly.warp)));
            switch (ly.prim) {
                inline else => |pl| inline for (@typeInfo(@TypeOf(pl)).@"struct".field_names) |fname| {
                    const v = @field(pl, fname);
                    switch (@TypeOf(v)) {
                        f32 => mixU64(&h, @as(u32, @bitCast(v))),
                        u32, i32 => mixU64(&h, @as(u32, @bitCast(v))),
                        bool => mixU64(&h, @intFromBool(v)),
                        else => mixU64(&h, @intFromEnum(v)),
                    }
                },
            }
        }
    }
    return h;
}

test "vfx_zon: parses, validates, and hashes unique .zon recipe" {
    const sample: [:0]const u8 =
        \\.{
        \\    .accent = .moon,
        \\    .textures = .{
        \\        .{ .name = "wind", .toon = true, .layers = .{
        \\            .{ .prim = .{ .wind_spiral = .{ .arms = 4, .blades = 3 } } },
        \\        } },
        \\        .{ .name = "hit", .layers = .{
        \\            .{ .prim = .{ .shuriken = .{ .blades = 4 } } },
        \\        } },
        \\    },
        \\    .hit = .{ .tex = "hit" },
        \\}
    ;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var diag: std.zon.parse.Diagnostics = undefined;
    @setEvalBranchQuota(25000);
    const def = try std.zon.parse.fromSlice(HeroVfx, .{ .gpa = std.testing.allocator, .arena = arena.allocator(), .source = sample, .diagnostics = &diag });
    var eb: [192]u8 = undefined;
    var el: usize = 0;
    const fp = try validateHeroVfx(&def, "mem.zon", &eb, &el);
    try std.testing.expect(fp != 0);
    try std.testing.expectEqual(@as(usize, 2), def.textures.len);
}
