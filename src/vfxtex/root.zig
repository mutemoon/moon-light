//! Procedural VFX textures: every effect texture is painted here by code at startup, none ship as images.
//! One 256x256 RGBA8 layer per texture in a mipmapped 2D array: R shape, G core heat, B erosion order, A flow detail.
//! Sets: `shared` (recipes.zig, recipes_hit.zig) then one per hero in data.HeroKind order. Rules: docs/art.md#特效贴图.
const std = @import("std");
pub const field = @import("field.zig");
pub const motif = @import("motif.zig");
pub const atlas = @import("atlas.zig");
pub const runtime = @import("runtime.zig");

pub const size: u32 = 256;
pub const mips: u32 = 9;

pub const Slot = enum { shared, A, P, Q, W, E, R, hit };
pub const Entry = struct {
    name: []const u8,
    slot: Slot,
    gen: motif.Gen,
    /// Flipbook / variant sheet: grid x grid cells.
    grid: u8 = 1,
    /// Cells are variants picked at random per particle, not frames over time.
    variants: bool = false,
    /// Shape repeats along u (cords, chains): no edge fade in x.
    tile_u: bool = false,
    /// Repeats on both axes (masks that scroll through another texture): no edge fade at all.
    tile: bool = false,
};

pub const shared = @import("shared.zig");
pub const warden = @import("warden.zig");
pub const ash = @import("ash.zig");
pub const aatrox = @import("aatrox.zig");
pub const riven = @import("riven.zig");
pub const fiora = @import("fiora.zig");
pub const irelia = @import("irelia.zig");
pub const camille = @import("camille.zig");
pub const darius = @import("darius.zig");
pub const mordekaiser = @import("mordekaiser.zig");
pub const volibear = @import("volibear.zig");
pub const sett = @import("sett.zig");

const set_types = .{ shared, warden, ash, aatrox, riven, fiora, irelia, camille, darius, mordekaiser, volibear, sett };
pub const Set = struct { id: []const u8, title: []const u8, base: u16, entries: []const Entry };

fn entriesOf(comptime S: type) []const Entry {
    const fields = std.meta.fieldNames(S.T);
    var out: [fields.len]Entry = undefined;
    for (fields, 0..) |name, i| out[i] = @field(S.list, name);
    const final = out;
    return &final;
}

pub const sets: [set_types.len]Set = blk: {
    @setEvalBranchQuota(100000);
    var out: [set_types.len]Set = undefined;
    var base: u16 = 0;
    for (set_types, 0..) |S, i| {
        const e = entriesOf(S);
        out[i] = .{ .id = S.id, .title = S.title, .base = base, .entries = e };
        base += @intCast(e.len);
    }
    break :blk out;
};
pub const count: u32 = blk: {
    var n: u32 = 0;
    for (sets) |s| n += @intCast(s.entries.len);
    break :blk n;
};

fn setIndex(comptime S: type) usize {
    for (set_types, 0..) |T, i| if (T == S) return i;
    @compileError("not a texture set");
}
/// Layer of texture `t` in set `S`, e.g. `id(vfxtex.warden, .cleave)`.
pub fn id(comptime S: type, comptime t: S.T) u16 {
    return comptime sets[setIndex(S)].base + @intFromEnum(t);
}
/// Entry for a global layer index.
pub fn entry(layer: u32) struct { set: *const Set, e: *const Entry } {
    for (&sets) |*s| if (layer >= s.base and layer < s.base + s.entries.len) return .{ .set = s, .e = &s.entries[layer - s.base] };
    unreachable;
}
/// Set for a hero by its data.HeroKind tag name.
pub fn heroSet(tag: []const u8) ?*const Set {
    for (&sets) |*s| if (std.mem.eql(u8, s.id, tag)) return s;
    return null;
}
