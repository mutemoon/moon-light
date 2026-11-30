//! Manifold Quad Control Mesh with first-principles topological operators (ring bridging,
//! concentric patch insetting, manifold verification, smooth vertex weights).
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("spec.zig");
pub const Vec3 = math.Vec3;
pub const Region = spec.Region;

pub const Vertex = struct {
    pos: Vec3,
    uv: [2]f32 = .{ 0.5, 0.5 },
    outline_w: f32 = 0.0022,
    spec: f32 = 0.5,
    extra: f32 = 0.0, // face blush / nose mask
    bones: [4]u8 = .{ 0, 0, 0, 0 },
    weights: [4]f32 = .{ 1, 0, 0, 0 },
};

pub const Quad = struct {
    v: [4]u32,
    crease: [4]f32 = .{ 0, 0, 0, 0 }, // edge i = (v[i], v[(i+1)%4])
    region: Region = .body_skin,
};

pub const ManifoldReport = struct {
    verts: usize,
    quads: usize,
    boundary_edges: usize,
    non_manifold_edges: usize,
    degenerate_quads: usize,
};

pub const QuadMesh = struct {
    gpa: std.mem.Allocator,
    verts: std.ArrayList(Vertex) = .empty,
    quads: std.ArrayList(Quad) = .empty,

    pub fn init(gpa: std.mem.Allocator) QuadMesh {
        return .{ .gpa = gpa };
    }

    pub fn deinit(m: *QuadMesh) void {
        m.verts.deinit(m.gpa);
        m.quads.deinit(m.gpa);
    }

    pub fn addVert(m: *QuadMesh, v: Vertex) !u32 {
        const id: u32 = @intCast(m.verts.items.len);
        try m.verts.append(m.gpa, v);
        return id;
    }

    pub fn addQuad(m: *QuadMesh, q: Quad) !u32 {
        const id: u32 = @intCast(m.quads.items.len);
        try m.quads.append(m.gpa, q);
        return id;
    }

    /// Connects two closed rings of identical length N into N outward CCW quads.
    /// Ring orientation: from +Y looking down, index k increases CCW (+Z -> +X -> -Z -> -X).
    /// So quad (r0[k], r0[k+1], r1[k+1], r1[k]) faces outward when r1 is above r0.
    pub fn bridgeClosed(m: *QuadMesh, r0: []const u32, r1: []const u32, region: Region) !void {
        std.debug.assert(r0.len == r1.len and r0.len >= 3);
        const n = r0.len;
        for (0..n) |i| {
            const j = (i + 1) % n;
            _ = try m.addQuad(.{ .v = .{ r0[i], r0[j], r1[j], r1[i] }, .region = region });
        }
    }

    /// Connects two open strips of identical length N into N-1 quads.
    pub fn bridgeOpen(m: *QuadMesh, r0: []const u32, r1: []const u32, region: Region) !void {
        std.debug.assert(r0.len == r1.len and r0.len >= 2);
        for (0..r0.len - 1) |i| {
            _ = try m.addQuad(.{ .v = .{ r0[i], r0[i + 1], r1[i + 1], r1[i] }, .region = region });
        }
    }

    /// Merges another QuadMesh into this mesh (independent connected component like eyes, lashes, hair).
    pub fn appendMesh(dst: *QuadMesh, src: *const QuadMesh) !void {
        const base: u32 = @intCast(dst.verts.items.len);
        try dst.verts.appendSlice(dst.gpa, src.verts.items);
        try dst.quads.ensureUnusedCapacity(dst.gpa, src.quads.items.len);
        for (src.quads.items) |q| {
            var nq = q;
            for (&nq.v) |*idx| idx.* += base;
            dst.quads.appendAssumeCapacity(nq);
        }
    }

    /// Topological manifold inset on a contiguous set of quad indices:
    /// shrinks the patch boundary inward toward its centroid by `scale`, pushes along average
    /// normal by `push`, creates a clean concentric ring of quads connecting old boundary to new,
    /// and updates the interior quads (or removes them if `delete_center` is true, e.g. eye aperture).
    /// Returns the newly created inner boundary ring vertex indices (ordered along boundary).
    pub fn insetPatch(
        m: *QuadMesh,
        patch_quads: []const u32,
        scale: f32,
        push: f32,
        ring_region: Region,
        center_region: Region,
        ring_crease: f32,
        delete_center: bool,
    ) !std.ArrayList(u32) {
        var in_patch = std.AutoHashMap(u32, void).init(m.gpa);
        defer in_patch.deinit();
        for (patch_quads) |qid| try in_patch.put(qid, {});

        // Count directed edges inside the patch: boundary directed edges have no reverse edge in patch.
        const DirEdge = struct { a: u32, b: u32 };
        var edge_set = std.AutoHashMap(DirEdge, void).init(m.gpa);
        defer edge_set.deinit();
        for (patch_quads) |qid| {
            const q = m.quads.items[qid];
            for (0..4) |e| try edge_set.put(.{ .a = q.v[e], .b = q.v[(e + 1) % 4] }, {});
        }

        // Collect boundary edges & map old vertex -> new inner vertex for every vertex in the patch.
        var b_edges: std.ArrayList(DirEdge) = .empty;
        defer b_edges.deinit(m.gpa);
        var b_verts = std.AutoHashMap(u32, void).init(m.gpa);
        defer b_verts.deinit();
        var all_verts = std.AutoHashMap(u32, void).init(m.gpa);
        defer all_verts.deinit();

        var centroid = Vec3{};
        var avg_n = Vec3{};
        for (patch_quads) |qid| {
            const q = m.quads.items[qid];
            const p0 = m.verts.items[q.v[0]].pos;
            const p1 = m.verts.items[q.v[1]].pos;
            const p2 = m.verts.items[q.v[2]].pos;
            const p3 = m.verts.items[q.v[3]].pos;
            avg_n = avg_n.add(p1.sub(p0).cross(p2.sub(p0))).add(p2.sub(p0).cross(p3.sub(p0)));
            for (0..4) |e| {
                const a = q.v[e];
                const b = q.v[(e + 1) % 4];
                try all_verts.put(a, {});
                if (!edge_set.contains(.{ .a = b, .b = a })) {
                    try b_edges.append(m.gpa, .{ .a = a, .b = b });
                    try b_verts.put(a, {});
                    try b_verts.put(b, {});
                }
            }
        }
        avg_n = avg_n.norm();
        var b_count: f32 = 0;
        var bit = b_verts.keyIterator();
        while (bit.next()) |vk| {
            centroid = centroid.add(m.verts.items[vk.*].pos);
            b_count += 1;
        }
        if (b_count > 0) centroid = centroid.mul(1.0 / b_count);

        // Duplicate boundary vertices as inner ring; also pull purely interior vertices along.
        var remap = std.AutoHashMap(u32, u32).init(m.gpa);
        defer remap.deinit();
        var ait = all_verts.keyIterator();
        while (ait.next()) |vk| {
            const ov = m.verts.items[vk.*];
            var nv = ov;
            nv.pos = centroid.add(ov.pos.sub(centroid).mul(scale)).add(avg_n.mul(push));
            if (b_verts.contains(vk.*)) {
                const nid = try m.addVert(nv);
                try remap.put(vk.*, nid);
            } else {
                // Interior vertex: move in place!
                m.verts.items[vk.*] = nv;
                try remap.put(vk.*, vk.*);
            }
        }

        // Remap or mark center quads for deletion.
        if (delete_center) {
            // Sort descending to swapRemove safely, or rebuild quads without patch_quads
            var new_quads: std.ArrayList(Quad) = .empty;
            try new_quads.ensureTotalCapacity(m.gpa, m.quads.items.len + b_edges.items.len);
            for (m.quads.items, 0..) |q, qi| {
                if (!in_patch.contains(@intCast(qi))) new_quads.appendAssumeCapacity(q);
            }
            m.quads.deinit(m.gpa);
            m.quads = new_quads;
        } else {
            for (patch_quads) |qid| {
                const q = &m.quads.items[qid];
                for (&q.v) |*idx| idx.* = remap.get(idx.*).?;
                q.region = center_region;
            }
        }

        // Create concentric bridge quads along every boundary edge (a, b) -> (na, nb)
        for (b_edges.items) |be| {
            const na = remap.get(be.a).?;
            const nb = remap.get(be.b).?;
            _ = try m.addQuad(.{
                .v = .{ be.a, be.b, nb, na },
                .crease = .{ 0, 0, ring_crease, 0 },
                .region = ring_region,
            });
        }

        // Return ordered inner ring vertices by walking directed boundary edges.
        var next_map = std.AutoHashMap(u32, u32).init(m.gpa);
        defer next_map.deinit();
        for (b_edges.items) |be| try next_map.put(be.a, be.b);
        var ring: std.ArrayList(u32) = .empty;
        if (b_edges.items.len > 0) {
            const start = b_edges.items[0].a;
            var cur = start;
            for (0..b_edges.items.len) |_| {
                try ring.append(m.gpa, remap.get(cur).?);
                cur = next_map.get(cur) orelse break;
                if (cur == start) break;
            }
        }
        return ring;
    }

    pub fn verifyManifold(m: *const QuadMesh) !ManifoldReport {
        const Undir = struct { a: u32, b: u32 };
        var counts = std.AutoHashMap(Undir, u32).init(m.gpa);
        defer counts.deinit();
        var degen: usize = 0;
        for (m.quads.items) |q| {
            if (q.v[0] == q.v[1] or q.v[1] == q.v[2] or q.v[2] == q.v[3] or q.v[3] == q.v[0] or q.v[0] == q.v[2] or q.v[1] == q.v[3]) {
                degen += 1;
            }
            for (0..4) |e| {
                const u = q.v[e];
                const w = q.v[(e + 1) % 4];
                const key: Undir = if (u < w) .{ .a = u, .b = w } else .{ .a = w, .b = u };
                const gop = try counts.getOrPut(key);
                if (!gop.found_existing) gop.value_ptr.* = 0;
                gop.value_ptr.* += 1;
            }
        }
        var boundary: usize = 0;
        var non_man: usize = 0;
        var it = counts.valueIterator();
        while (it.next()) |cnt| {
            if (cnt.* == 1) boundary += 1 else if (cnt.* > 2) non_man += 1;
        }
        return .{
            .verts = m.verts.items.len,
            .quads = m.quads.items.len,
            .boundary_edges = boundary,
            .non_manifold_edges = non_man,
            .degenerate_quads = degen,
        };
    }
};

/// Smooths bone weight blending cleanly for two bone indices.
pub fn setBone2(v: *Vertex, b0: spec.Bone, w0: f32, b1: spec.Bone, w1: f32) void {
    const sum = @max(w0 + w1, 1e-6);
    v.bones = .{ @intFromEnum(b0), @intFromEnum(b1), 0, 0 };
    v.weights = .{ w0 / sum, w1 / sum, 0, 0 };
}

pub fn setBone1(v: *Vertex, b0: spec.Bone) void {
    v.bones = .{ @intFromEnum(b0), 0, 0, 0 };
    v.weights = .{ 1, 0, 0, 0 };
}
