//! 3D Causal Provenance & Sculpt Process Overlay Geometry Generator (`pipeline/overlay_gen.zig`).
//! Turns `SculptTrace` + `(stage, progress)` into crisp 3D line/marker geometry illustrating
//! how EVERY step is geometrically derived from the previous sculpted result:
//!   - Step 0: ANSUR II 20-joint skeleton & stature/breadth rulers (+ baseline ghost)
//!   - Step 1: L1 Bone region sculpting + parameter shift arrows (baseline -> new bone)
//!   - Step 2: L1 Cortical OsteoAnchors extracted from sculpted bones (+ parameter displacement vectors)
//!   - Step 3: L2 Muscle origin/insertion BVH snaps onto NEW bone anchors + bone-wrapped trajectories
//!   - Step 4: Active-front muscle bone attachments highlighted as 232 muscles sculpt along Step 3 paths
//!   - Step 5: L3 Fat pads sampling NEW L2 muscle / L1 bone outer surface + outward fascia lift arrows
//!   - Step 6: L4/L5 Skin wrap osteo-support landmarks & containment envelope
//!   - Step 7: Clean final presentation (optional subtle key landmarks)
const std = @import("std");
const math = @import("ui_kit").math;
const trace_mod = @import("../anatomy/trace.zig");
const Vec3 = math.Vec3;
const SculptStage = trace_mod.SculptStage;
const SculptTrace = trace_mod.SculptTrace;

pub const OverlayVertex = extern struct {
    pos: [3]f32,
    color: [4]f32,
};

pub const OverlayBuffers = struct {
    gpa: std.mem.Allocator,
    lines: std.ArrayList(OverlayVertex) = .empty,
    tris: std.ArrayList(OverlayVertex) = .empty,

    pub fn init(gpa: std.mem.Allocator) OverlayBuffers {
        return .{ .gpa = gpa };
    }

    pub fn deinit(self: *OverlayBuffers) void {
        self.lines.deinit(self.gpa);
        self.tris.deinit(self.gpa);
    }

    pub fn clear(self: *OverlayBuffers) void {
        self.lines.clearRetainingCapacity();
        self.tris.clearRetainingCapacity();
    }

    fn addLine(self: *OverlayBuffers, a: Vec3, b: Vec3, col_a: [4]f32, col_b: [4]f32) !void {
        try self.lines.append(self.gpa, .{ .pos = .{ a.x, a.y, a.z }, .color = col_a });
        try self.lines.append(self.gpa, .{ .pos = .{ b.x, b.y, b.z }, .color = col_b });
    }

    fn addSeg(self: *OverlayBuffers, a: Vec3, b: Vec3, col: [4]f32) !void {
        try self.addLine(a, b, col, col);
    }

    /// Emits a crisp 3D octahedron marker (8 triangles, zero pointSize hardware issues!).
    fn addMarker(self: *OverlayBuffers, c: Vec3, r: f32, col: [4]f32) !void {
        const px = Vec3.init(c.x + r, c.y, c.z);
        const nx = Vec3.init(c.x - r, c.y, c.z);
        const py = Vec3.init(c.x, c.y + r, c.z);
        const ny = Vec3.init(c.x, c.y - r, c.z);
        const pz = Vec3.init(c.x, c.y, c.z + r);
        const nz = Vec3.init(c.x, c.y, c.z - r);
        const hi = [4]f32{ @min(col[0] * 1.18, 1.0), @min(col[1] * 1.18, 1.0), @min(col[2] * 1.18, 1.0), col[3] };
        const lo = [4]f32{ col[0] * 0.68, col[1] * 0.68, col[2] * 0.68, col[3] };

        const faces_top = [4][3]Vec3{
            .{ py, pz, px },
            .{ py, px, nz },
            .{ py, nz, nx },
            .{ py, nx, pz },
        };
        const faces_bot = [4][3]Vec3{
            .{ ny, px, pz },
            .{ ny, nz, px },
            .{ ny, nx, nz },
            .{ ny, pz, nx },
        };
        for (faces_top) |f| {
            for (f) |p| try self.tris.append(self.gpa, .{ .pos = .{ p.x, p.y, p.z }, .color = hi });
        }
        for (faces_bot) |f| {
            for (f) |p| try self.tris.append(self.gpa, .{ .pos = .{ p.x, p.y, p.z }, .color = lo });
        }
    }

    /// Emits a solid 3D directional arrow (4-sided thin prism shaft + solid 4-sided pyramid tip)
    /// so causal displacement & fascia-normal lift vectors read razor-sharp at any DPI!
    fn addArrow(self: *OverlayBuffers, a: Vec3, b: Vec3, col_a: [4]f32, col_b: [4]f32, head_r: f32) !void {
        const d = b.sub(a);
        const l2 = d.dot(d);
        if (l2 < 1e-10) return;
        const len = @sqrt(l2);
        const dir = d.mul(1.0 / len);
        try self.addLine(a, b, col_a, col_b);

        const hl = @min(head_r * 2.6, len * 0.48);
        const shaft_r = @min(head_r * 0.30, 0.0022);
        const head_w = hl * 0.42;
        const alt = if (@abs(dir.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
        const u = dir.cross(alt).norm();
        const v = dir.cross(u).norm();
        const neck = b.sub(dir.mul(hl));

        const dirs = [4]Vec3{ u, v, u.mul(-1.0), v.mul(-1.0) };
        for (0..4) |i| {
            const j = (i + 1) % 4;
            // Solid pyramid arrowhead facet
            const hb0 = neck.add(dirs[i].mul(head_w));
            const hb1 = neck.add(dirs[j].mul(head_w));
            try self.tris.append(self.gpa, .{ .pos = .{ b.x, b.y, b.z }, .color = col_b });
            try self.tris.append(self.gpa, .{ .pos = .{ hb0.x, hb0.y, hb0.z }, .color = col_b });
            try self.tris.append(self.gpa, .{ .pos = .{ hb1.x, hb1.y, hb1.z }, .color = col_b });
            // Thin 3D shaft prism (2 tris per side)
            const sa0 = a.add(dirs[i].mul(shaft_r));
            const sa1 = a.add(dirs[j].mul(shaft_r));
            const sn0 = neck.add(dirs[i].mul(shaft_r));
            const sn1 = neck.add(dirs[j].mul(shaft_r));
            try self.tris.append(self.gpa, .{ .pos = .{ sa0.x, sa0.y, sa0.z }, .color = col_a });
            try self.tris.append(self.gpa, .{ .pos = .{ sa1.x, sa1.y, sa1.z }, .color = col_a });
            try self.tris.append(self.gpa, .{ .pos = .{ sn1.x, sn1.y, sn1.z }, .color = col_b });
            try self.tris.append(self.gpa, .{ .pos = .{ sa0.x, sa0.y, sa0.z }, .color = col_a });
            try self.tris.append(self.gpa, .{ .pos = .{ sn1.x, sn1.y, sn1.z }, .color = col_b });
            try self.tris.append(self.gpa, .{ .pos = .{ sn0.x, sn0.y, sn0.z }, .color = col_b });
        }
    }
};

// Linear RGB semantic palette for 3D causal overlays
const COL_CYAN_DIM = [4]f32{ 0.14, 0.55, 0.68, 0.45 };
const COL_CYAN = [4]f32{ 0.22, 0.82, 0.95, 0.95 };
const COL_GOLD = [4]f32{ 1.00, 0.78, 0.20, 0.98 };
const COL_GOLD_SOFT = [4]f32{ 0.95, 0.72, 0.18, 0.55 };
const COL_ORIGIN = [4]f32{ 0.18, 0.92, 0.46, 0.98 };
const COL_INSERT = [4]f32{ 1.00, 0.46, 0.16, 0.98 };
const COL_SPINE = [4]f32{ 0.98, 0.34, 0.42, 0.88 };
const COL_SPINE_SOFT = [4]f32{ 0.98, 0.36, 0.44, 0.36 };
const COL_SNAP = [4]f32{ 0.25, 0.92, 0.98, 0.95 };
const COL_FAT_SURF = [4]f32{ 0.26, 0.88, 0.68, 0.98 };
const COL_FAT_BONE = [4]f32{ 0.75, 0.84, 1.00, 0.98 };
const COL_FAT_LIFT = [4]f32{ 1.00, 0.72, 0.14, 0.98 };
const COL_FAT_CENTER = [4]f32{ 1.00, 0.86, 0.22, 0.98 };

pub fn buildOverlay(
    out: *OverlayBuffers,
    tr: *const SculptTrace,
    stage: SculptStage,
    progress_in: f32,
    show_guides: bool,
) !void {
    out.clear();
    if (!show_guides) return;
    const prog = std.math.clamp(progress_in, 0.0, 1.0);

    switch (stage) {
        .blueprint => {
            // Baseline ghost skeleton (if shifted by parameters) + current active ANSUR II skeleton
            for (tr.joint_links.items) |jl| {
                const dp = jl.child.sub(jl.base_child);
                if (dp.dot(dp) > 1e-6) {
                    try out.addSeg(jl.base_parent, jl.base_child, COL_CYAN_DIM);
                    try out.addArrow(jl.base_child, jl.child, COL_CYAN_DIM, COL_GOLD, 0.008);
                }
                try out.addSeg(jl.parent, jl.child, COL_CYAN);
            }
            for (tr.joints) |j| {
                try out.addMarker(j, 0.011, COL_GOLD);
            }
        },
        .bones => {
            // Show active skeleton axis + parameter displacement arrows for bone regions sculpted so far!
            const active_regions: usize = @min(5, @max(1, @as(usize, @intFromFloat(@ceil(prog * 5.0)))));
            for (tr.joint_links.items) |jl| {
                try out.addSeg(jl.parent, jl.child, COL_CYAN_DIM);
            }
            for (tr.anchors.items) |a| {
                if (@intFromEnum(a.group) >= active_regions) continue;
                const is_front = (@intFromEnum(a.group) + 1 == active_regions);
                if (a.shift_mm > 0.8) {
                    try out.addMarker(a.baseline, 0.0038, COL_CYAN_DIM);
                    try out.addArrow(a.baseline, a.pos, COL_CYAN, COL_GOLD, 0.0055);
                }
                if (is_front) {
                    try out.addMarker(a.pos, 0.0055, COL_GOLD);
                }
            }
        },
        .bone_anchors => {
            // Highlight ALL newly extracted cortical OsteoAnchors + displacement vectors from preset baseline!
            const n_anc = tr.anchors.items.len;
            const show_n = @max(1, @as(usize, @intFromFloat(@ceil(prog * @as(f32, @floatFromInt(n_anc))))));
            for (tr.anchors.items[0..@min(show_n, n_anc)]) |a| {
                const moved = a.shift_mm > 0.6;
                try out.addMarker(a.pos, if (moved) 0.0068 else 0.0052, COL_GOLD);
                if (moved) {
                    try out.addMarker(a.baseline, 0.0038, COL_CYAN_DIM);
                    try out.addArrow(a.baseline, a.pos, COL_CYAN, COL_GOLD, 0.006);
                }
            }
        },
        .muscle_paths => {
            // Show newly extracted bone anchors (soft gold) + muscle Origin/Insertion cortex snaps & wrapped trajectories!
            for (tr.anchors.items) |a| {
                try out.addMarker(a.pos, 0.0036, COL_GOLD_SOFT);
            }
            const nm = tr.muscles.items.len;
            const show_m = @min(nm, @max(1, @as(usize, @intFromFloat(@ceil(prog * @as(f32, @floatFromInt(nm)))))));
            for (tr.muscles.items[0..show_m], 0..) |m, mi| {
                const is_recent = (mi + 14 >= show_m);
                const col_sp = if (is_recent) COL_SPINE else COL_SPINE_SOFT;
                if (m.spine_n >= 2) {
                    for (0..m.spine_n - 1) |si| {
                        try out.addSeg(m.spine[si], m.spine[si + 1], col_sp);
                    }
                }
                if (is_recent or (mi % 3 == 0)) {
                    try out.addMarker(m.snapped_origin, if (is_recent) 0.0052 else 0.0032, COL_ORIGIN);
                    try out.addMarker(m.snapped_insert, if (is_recent) 0.0052 else 0.0032, COL_INSERT);
                    // Draw actual BVH snap correction vectors (raw landmark -> newly sculpted bone cortex)!
                    if (m.raw_origin.sub(m.snapped_origin).dot(m.raw_origin.sub(m.snapped_origin)) > 1e-7) {
                        try out.addArrow(m.raw_origin, m.snapped_origin, COL_CYAN_DIM, COL_SNAP, 0.004);
                    }
                    if (m.raw_insert.sub(m.snapped_insert).dot(m.raw_insert.sub(m.snapped_insert)) > 1e-7) {
                        try out.addArrow(m.raw_insert, m.snapped_insert, COL_CYAN_DIM, COL_SNAP, 0.004);
                    }
                }
            }
        },
        .muscles => {
            // Highlight bone attachments for the frontier muscles currently being sculpted!
            const nm = tr.muscles.items.len;
            const show_m = @min(nm, @max(1, @as(usize, @intFromFloat(@ceil(prog * @as(f32, @floatFromInt(nm)))))));
            const front_lo = if (show_m > 12) show_m - 12 else 0;
            for (tr.muscles.items[front_lo..show_m]) |m| {
                try out.addMarker(m.snapped_origin, 0.0058, COL_ORIGIN);
                try out.addMarker(m.snapped_insert, 0.0058, COL_INSERT);
                if (m.spine_n >= 2) {
                    for (0..m.spine_n - 1) |si| {
                        try out.addSeg(m.spine[si], m.spine[si + 1], COL_GOLD);
                    }
                }
            }
        },
        .fat_attach => {
            // Show TRUE L2 Muscle / L1 Bone outer surface samples + outward normal lift arrows -> seated fat centers!
            const nf = tr.fats.items.len;
            const show_f = @min(nf, @max(1, @as(usize, @intFromFloat(@ceil(prog * @as(f32, @floatFromInt(nf)))))));
            for (tr.fats.items[0..show_f]) |f| {
                // Connect the 3 seated fat spine stations
                try out.addSeg(f.final_pts[0], f.final_pts[1], COL_FAT_CENTER);
                try out.addSeg(f.final_pts[1], f.final_pts[2], COL_FAT_CENTER);
                for (0..3) |si| {
                    const surf_col = if (f.support_kind[si] == 1) COL_FAT_SURF else COL_FAT_BONE;
                    // Mark where the BVH sampled the newly sculpted muscle/bone outer surface
                    try out.addMarker(f.surface_pts[si], 0.0062, surf_col);
                    // Draw outward lift arrow from muscle outer surface -> seated adipose depot!
                    const lift_end = f.final_pts[si];
                    const diff = lift_end.sub(f.surface_pts[si]);
                    if (diff.dot(diff) > 1e-7) {
                        try out.addArrow(f.surface_pts[si], lift_end, surf_col, COL_FAT_LIFT, 0.0065);
                    } else {
                        const n_tip = f.surface_pts[si].add(f.surface_normals[si].mul(0.018));
                        try out.addArrow(f.surface_pts[si], n_tip, surf_col, COL_FAT_LIFT, 0.006);
                    }
                    // Also draw faint guide from raw candidate -> new snapped surface if shifted
                    const rdiff = f.surface_pts[si].sub(f.raw_pts[si]);
                    if (rdiff.dot(rdiff) > 1e-6) {
                        try out.addLine(f.raw_pts[si], f.surface_pts[si], COL_CYAN_DIM, surf_col);
                    }
                    try out.addMarker(f.final_pts[si], 0.0052, COL_FAT_CENTER);
                }
            }
        },
        .skin_wrap => {
            // Highlight key bony prominence support points & fat pads supporting the shrinking elastic skin shell
            for (tr.anchors.items) |a| {
                try out.addMarker(a.pos, 0.0038, COL_GOLD_SOFT);
            }
            for (tr.fats.items) |f| {
                try out.addMarker(f.final_pts[1], 0.0048, COL_FAT_CENTER);
            }
        },
        .styled_final => {
            // Subtle key osteological landmarks only when guides explicitly enabled in final view
            for (tr.anchors.items, 0..) |a, ai| {
                if (ai % 4 == 0) try out.addMarker(a.pos, 0.0036, COL_GOLD_SOFT);
            }
        },
    }
}
