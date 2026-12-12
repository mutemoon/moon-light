const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const sys = @import("system.zig");
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const CharSpec = spec.CharSpec;
const Bone = spec.Bone;
const QuadMesh = qm.QuadMesh;

pub const PoseKind = enum { a_pose, contrapposto };

pub const PoseAngles = struct {
    rot: [spec.bone_count][3]f32 = @splat(.{ 0, 0, 0 }),
    root_offset: Vec3 = .{},
    use_leg_ik: bool = false,
    stance_foot_x_frac: f32 = 0.72,
    stance_foot_z: f32 = -0.020,
    free_foot_x_frac: f32 = -1.20,
    free_foot_z: f32 = 0.072,
    stance_foot_yaw: f32 = 6.5 * (std.math.pi / 180.0),
    free_foot_yaw: f32 = -12.0 * (std.math.pi / 180.0),
};

pub fn presetPose(kind: PoseKind) PoseAngles {
    var p: PoseAngles = .{};
    if (kind == .a_pose) return p;
    const d2r = std.math.pi / 180.0;
    const rots = [_]struct { b: Bone, d: [3]f32 }{ .{ .b = .pelvis, .d = .{ 1.8, 5.5, 4.2 } }, .{ .b = .spine_low, .d = .{ -2.6, -2.4, -2.4 } }, .{ .b = .spine_mid, .d = .{ -1.2, -2.8, -2.4 } }, .{ .b = .chest, .d = .{ 1.4, -2.4, -1.4 } }, .{ .b = .neck, .d = .{ -1.6, 1.4, 1.2 } }, .{ .b = .head, .d = .{ 1.8, 3.2, 2.0 } }, .{ .b = .clavicle_l, .d = .{ 0.0, 2.4, -2.2 } }, .{ .b = .clavicle_r, .d = .{ 0.0, -2.4, 1.6 } }, .{ .b = .upper_arm_l, .d = .{ 3.5, 3.5, -6.0 } }, .{ .b = .forearm_l, .d = .{ -11.0, -3.0, 1.5 } }, .{ .b = .hand_l, .d = .{ -2.0, 0.0, -8.0 } }, .{ .b = .upper_arm_r, .d = .{ -4.0, -3.5, 11.5 } }, .{ .b = .forearm_r, .d = .{ -15.0, 4.0, -2.0 } }, .{ .b = .hand_r, .d = .{ -3.0, 0.0, 8.5 } } };
    for (rots) |r| p.rot[@backingInt(r.b)] = .{ r.d[0] * d2r, r.d[1] * d2r, r.d[2] * d2r };
    p.root_offset = Vec3.init(0.026, -0.008, 0.0);
    p.use_leg_ik = true;
    p.stance_foot_x_frac = 0.78;
    p.stance_foot_z = -0.018;
    p.free_foot_x_frac = -1.10;
    p.free_foot_z = 0.062;
    p.stance_foot_yaw = 6.5 * d2r;
    p.free_foot_yaw = -11.0 * d2r;
    return p;
}

pub const PoseResult = struct {
    skin_mats: [spec.bone_count]Mat4,
    head_fwd: Vec3,
    head_right: Vec3,
    head_up: Vec3,
    head_center: Vec3,
    y_shift: f32 = 0,
    foot_height_diff_mm: f32 = 0,
};

fn rotXYZ(r: [3]f32) Mat4 {
    return Mat4.rotY(r[1]).mul(Mat4.rotX(r[0])).mul(Mat4.rotZ(r[2]));
}
fn transformPt(m: Mat4, p: Vec3) Vec3 {
    const h = m.apply(p);
    return Vec3.init(h[0], h[1], h[2]);
}
fn transformDir(m: Mat4, d: Vec3) Vec3 {
    return Vec3.init(m.m[0] * d.x + m.m[4] * d.y + m.m[8] * d.z, m.m[1] * d.x + m.m[5] * d.y + m.m[9] * d.z, m.m[2] * d.x + m.m[6] * d.y + m.m[10] * d.z).norm();
}
fn buildLimbBasis(dir: Vec3, fwd_hint: Vec3) struct { bx: Vec3, by: Vec3, bz: Vec3 } {
    const by = sys.safeNorm(dir.mul(-1.0), Vec3.init(0, 1, 0));
    const bz = sys.safeNorm(fwd_hint.sub(by.mul(fwd_hint.dot(by))), Vec3.init(0, 0, 1));
    return .{ .bx = sys.safeNorm(by.cross(bz), Vec3.init(1, 0, 0)), .by = by, .bz = bz };
}
fn basisTransitionMat(pos: Vec3, s: anytype, d: anytype) Mat4 {
    const c0 = d.bx.mul(s.bx.x).add(d.by.mul(s.by.x)).add(d.bz.mul(s.bz.x));
    const c1 = d.bx.mul(s.bx.y).add(d.by.mul(s.by.y)).add(d.bz.mul(s.bz.y));
    const c2 = d.bx.mul(s.bx.z).add(d.by.mul(s.by.z)).add(d.bz.mul(s.bz.z));
    return .{ .m = .{ c0.x, c0.y, c0.z, 0.0, c1.x, c1.y, c1.z, 0.0, c2.x, c2.y, c2.z, 0.0, pos.x, pos.y, pos.z, 1.0 } };
}
fn solveLegIK(hip_world: Vec3, ankle_target: Vec3, knee_fwd_world: Vec3, foot_yaw: f32, bind_hip: Vec3, bind_knee: Vec3, bind_ankle: Vec3, world_thigh: *Mat4, world_shin: *Mat4, world_foot: *Mat4) void {
    const v1_bind = bind_knee.sub(bind_hip);
    const v2_bind = bind_ankle.sub(bind_knee);
    const l1 = @max(sys.vecLen(v1_bind), 1e-4);
    const l2 = @max(sys.vecLen(v2_bind), 1e-4);
    const raw_vec = ankle_target.sub(hip_world);
    const raw_dist = @max(sys.vecLen(raw_vec), 1e-4);
    const d = std.math.clamp(raw_dist, @abs(l1 - l2) + 0.01, (l1 + l2) * 0.9992);
    const axis_ha = raw_vec.mul(1.0 / raw_dist);
    const ankle_final = hip_world.add(axis_ha.mul(d));
    const cos_a = std.math.clamp((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0);
    const sin_a = @sqrt(@max(0.0, 1.0 - cos_a * cos_a));
    const bend_dir = sys.safeNorm(knee_fwd_world.sub(axis_ha.mul(knee_fwd_world.dot(axis_ha))), Vec3.init(0, 0, 1));
    const knee_world = hip_world.add(axis_ha.mul(l1 * cos_a)).add(bend_dir.mul(l1 * sin_a));
    world_thigh.* = basisTransitionMat(hip_world, buildLimbBasis(v1_bind, Vec3.init(0, 0, 1)), buildLimbBasis(knee_world.sub(hip_world), knee_fwd_world));
    world_shin.* = basisTransitionMat(knee_world, buildLimbBasis(v2_bind, Vec3.init(0, 0, 1)), buildLimbBasis(ankle_final.sub(knee_world), knee_fwd_world));
    world_foot.* = Mat4.translate(ankle_final.x, ankle_final.y, ankle_final.z).mul(Mat4.rotY(foot_yaw));
}

pub fn solvePose(sp: CharSpec, pose_in: PoseAngles) PoseResult {
    var pose = pose_in;
    const incline = std.math.clamp(sp.bone_params.neck_incline_deg, 0.0, 18.0) * (std.math.pi / 180.0);
    pose.rot[@backingInt(Bone.neck)][0] += incline;
    pose.rot[@backingInt(Bone.head)][0] -= incline;
    const bind = sp.joints();
    const k = sp.height / 1.629;
    var world: [spec.bone_count]Mat4 = undefined;
    var skin: [spec.bone_count]Mat4 = undefined;
    var root_off = Vec3.init(if (pose.use_leg_ik) sp.hip_x * 0.34 else pose.root_offset.x * k, pose.root_offset.y * k, pose.root_offset.z * k);
    const y_an = bind[@backingInt(Bone.foot_l)].y;
    const leg_chains = [2][3]usize{ .{ @backingInt(Bone.thigh_l), @backingInt(Bone.shin_l), @backingInt(Bone.foot_l) }, .{ @backingInt(Bone.thigh_r), @backingInt(Bone.shin_r), @backingInt(Bone.foot_r) } };
    const ankle_tgts = [2]Vec3{ Vec3.init(sp.hip_x * pose.stance_foot_x_frac, y_an, pose.stance_foot_z * k), Vec3.init(sp.hip_x * pose.free_foot_x_frac, y_an, pose.free_foot_z * k) };
    const foot_yaws = [2]f32{ pose.stance_foot_yaw, pose.free_foot_yaw };
    if (pose.use_leg_ik) {
        const pelv_rot = rotXYZ(pose.rot[@backingInt(Bone.pelvis)]);
        for (0..4) |_| {
            const p0 = bind[0].add(root_off);
            const m0 = Mat4.translate(p0.x, p0.y, p0.z).mul(pelv_rot);
            var drop: f32 = 0.0;
            for (0..2) |si| {
                const lc = leg_chains[si];
                const max_len = (sys.vecLen(bind[lc[1]].sub(bind[lc[0]])) + sys.vecLen(bind[lc[2]].sub(bind[lc[1]]))) * 0.996;
                const d_cur = sys.vecLen(ankle_tgts[si].sub(transformPt(m0, bind[lc[0]].sub(bind[0]))));
                if (d_cur > max_len) drop = @max(drop, d_cur - max_len + 0.002);
            }
            if (drop <= 1e-5) break;
            root_off.y -= drop;
        }
    }
    for (0..spec.bone_count) |i| {
        const local_rot = rotXYZ(pose.rot[i]);
        if (i == 0) {
            const p0 = bind[0].add(root_off);
            world[0] = Mat4.translate(p0.x, p0.y, p0.z).mul(local_rot);
        } else {
            const par = CharSpec.bone_parent[i];
            const rel = bind[i].sub(bind[par]);
            world[i] = world[par].mul(Mat4.translate(rel.x, rel.y, rel.z)).mul(local_rot);
        }
    }
    if (pose.use_leg_ik) {
        for (0..2) |si| {
            const lc = leg_chains[si];
            const h_w = transformPt(world[0], bind[lc[0]].sub(bind[0]));
            const k_fwd = Vec3.init(@sin(foot_yaws[si]), 0.0, @cos(foot_yaws[si]));
            solveLegIK(h_w, ankle_tgts[si], k_fwd, foot_yaws[si], bind[lc[0]], bind[lc[1]], bind[lc[2]], &world[lc[0]], &world[lc[1]], &world[lc[2]]);
        }
    }
    for (0..spec.bone_count) |i| skin[i] = world[i].mul(Mat4.translate(-bind[i].x, -bind[i].y, -bind[i].z));
    const sole_l_y = transformPt(skin[@backingInt(Bone.foot_l)], Vec3.init(bind[@backingInt(Bone.foot_l)].x, 0.0, 0.03)).y;
    const sole_r_y = transformPt(skin[@backingInt(Bone.foot_r)], Vec3.init(bind[@backingInt(Bone.foot_r)].x, 0.0, 0.03)).y;
    const head_mat = skin[@backingInt(Bone.head)];
    return .{ .skin_mats = skin, .head_fwd = transformDir(head_mat, Vec3.init(0, 0, 1)), .head_right = transformDir(head_mat, Vec3.init(1, 0, 0)), .head_up = transformDir(head_mat, Vec3.init(0, 1, 0)), .head_center = transformPt(head_mat, Vec3.init(0, sp.headCenterY(), 0.008)), .foot_height_diff_mm = @abs(sole_l_y - sole_r_y) * 1000.0 };
}

pub fn applyPose(mesh: *QuadMesh, sp: CharSpec, kind: PoseKind) PoseResult {
    var res = solvePose(sp, presetPose(kind));
    if (kind == .a_pose and sp.bone_params.neck_incline_deg <= 0.0) return res;
    var min_y: f32 = 999.0;
    for (mesh.verts.items) |*v| {
        var acc = Vec3{};
        for (0..4) |k| {
            const w = v.weights[k];
            if (w <= 1e-5) continue;
            acc = acc.add(transformPt(res.skin_mats[v.bones[k]], v.pos).mul(w));
        }
        v.pos = acc;
        min_y = @min(min_y, v.pos.y);
    }
    if (min_y < 900.0) {
        for (mesh.verts.items) |*v| v.pos.y -= min_y;
        res.head_center.y -= min_y;
        res.y_shift = -min_y;
    }
    return res;
}
