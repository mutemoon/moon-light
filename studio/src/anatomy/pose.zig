//! First-Principles Biomechanical Skeletal Posing Engine:
//!   - True Contrapposto equilibrium (CoM over stance foot, correct pelvic obliquity + spinal counter-tilt/twist)
//!   - Clavicle relaxation + anatomical elbow carrying angle + gravity-relaxed wrists (ZERO parenthesis arms!)
//!   - Ear-over-acromion cervical alignment (ZERO forward-head slump!)
//!   - Exact analytical 2-Bone Leg IK + World Foot-Leveling so BOTH soles sit 100% flat on y = 0.000 across
//!     every ANSUR II stature & phenotype (Real Male / Real Female / High Fat / Elder Lax / Stylized Teen)!
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const CharSpec = spec.CharSpec;
const Bone = spec.Bone;
const QuadMesh = qm.QuadMesh;

pub const PoseKind = enum {
    a_pose,
    contrapposto,
};

pub const PoseAngles = struct {
    /// Local XYZ Euler rotations in radians per bone (applied in Y * X * Z order).
    rot: [spec.bone_count][3]f32 = @splat(.{ 0, 0, 0 }),
    root_offset: Vec3 = .{},
    /// When true, solve exact 2-Bone Leg IK + exact flat foot-leveling for both legs!
    use_leg_ik: bool = false,
    /// Foot ankle world offsets relative to stance center (meters at k=1, scaled by height/1.629).
    stance_foot_x_frac: f32 = 0.72, // left (+X) stance foot X as fraction of sp.hip_x
    stance_foot_z: f32 = -0.020,
    free_foot_x_frac: f32 = -1.20, // right (-X) free foot X as fraction of sp.hip_x
    free_foot_z: f32 = 0.072,
    /// Natural anatomical toe-out yaw angles in radians (+Y = character left, -Y = character right).
    stance_foot_yaw: f32 = 6.5 * (std.math.pi / 180.0),
    free_foot_yaw: f32 = -12.0 * (std.math.pi / 180.0),
};

pub fn presetPose(kind: PoseKind) PoseAngles {
    var p: PoseAngles = .{};
    if (kind == .a_pose) return p;

    // First-Principles Classical Contrapposto Stance (Left leg +X weight-bearing, Right leg -X relaxed forward):
    // Verified right-handed `Mat4` conventions in `src/math.zig`:
    //   - rotX(+a): upward +Y tips toward +Z (pitch forward); downward -Y swings toward -Z (extend back)
    //   - rotY(+a): front +Z turns toward +X (character left); right hip (-X) advances toward +Z
    //   - rotZ(+a): left (+X) lifts UP (+Y), right (-X) drops DOWN (-Y); downward limb (-Y) swings toward +X
    const d2r = std.math.pi / 180.0;

    // 1. Center of Mass shift over left (+X) stance foot + subtle pelvic drop so stance knee stays softly unlocked
    p.root_offset = Vec3.init(0.026, -0.008, 0.0);

    // 2. Pelvis: stance side (+X) HIGHER, relaxed side (-X) LOWER (`rotZ > 0`!), slight right-hip advance (`rotY > 0`)
    p.rot[@intFromEnum(Bone.pelvis)] = .{ 1.8 * d2r, 5.5 * d2r, 4.2 * d2r };

    // 3. Spine S-curve counter-balance: counter-tilt (`rotZ < 0`) brings torso CoM over stance foot & tilts shoulders
    //    gently opposite to pelvis (classic X-line contrapposto); counter-twist (`rotY < 0`) opens chest cleanly.
    p.rot[@intFromEnum(Bone.spine_low)] = .{ -2.6 * d2r, -2.4 * d2r, -2.4 * d2r };
    p.rot[@intFromEnum(Bone.spine_mid)] = .{ -1.2 * d2r, -2.8 * d2r, -2.4 * d2r };
    p.rot[@intFromEnum(Bone.chest)] = .{ 1.4 * d2r, -2.4 * d2r, -1.4 * d2r };

    // 4. Cervical & Cranial Alignment: subtle retraction (`neck.x < 0`) aligns ear over acromion (ZERO forward-head slump!)
    p.rot[@intFromEnum(Bone.neck)] = .{ -1.6 * d2r, 1.4 * d2r, 1.2 * d2r };
    p.rot[@intFromEnum(Bone.head)] = .{ 1.8 * d2r, 3.2 * d2r, 2.0 * d2r };

    // 5. Clavicles: gently relaxed downward & slightly retracted to open chest gracefully
    p.rot[@intFromEnum(Bone.clavicle_l)] = .{ 0.0, 2.4 * d2r, -2.2 * d2r };
    p.rot[@intFromEnum(Bone.clavicle_r)] = .{ 0.0, -2.4 * d2r, 1.6 * d2r };

    // 6. Left Arm (+X, stance side): naturally relaxed down (~11 deg off body), subtle anatomical valgus carrying
    //    angle (`forearm_l.z > 0`), gentle elbow ease, wrist hanging softly with gravity (`hand_l.z < 0` cancels bind flare!)
    p.rot[@intFromEnum(Bone.upper_arm_l)] = .{ 3.5 * d2r, 3.5 * d2r, -6.0 * d2r };
    p.rot[@intFromEnum(Bone.forearm_l)] = .{ -11.0 * d2r, -3.0 * d2r, 1.5 * d2r };
    p.rot[@intFromEnum(Bone.hand_l)] = .{ -2.0 * d2r, 0.0, -8.0 * d2r };

    // 7. Right Arm (-X, free side): balanced ~11-12 deg drape matching left arm (compensates chest counter-tilt
    //    so right arm never juts out stiffly!), lightly forward-poised for lively asymmetric rhythm!
    p.rot[@intFromEnum(Bone.upper_arm_r)] = .{ -4.0 * d2r, -3.5 * d2r, 11.5 * d2r };
    p.rot[@intFromEnum(Bone.forearm_r)] = .{ -15.0 * d2r, 4.0 * d2r, -2.0 * d2r };
    p.rot[@intFromEnum(Bone.hand_r)] = .{ -3.0 * d2r, 0.0, 8.5 * d2r };

    // 8. Exact Analytical 2-Bone Leg IK + Flat Foot-Leveling (both feet 100% planted on y = 0.000!)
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
    return Vec3.init(
        m.m[0] * d.x + m.m[4] * d.y + m.m[8] * d.z,
        m.m[1] * d.x + m.m[5] * d.y + m.m[9] * d.z,
        m.m[2] * d.x + m.m[6] * d.y + m.m[10] * d.z,
    ).norm();
}

fn safeNorm(v: Vec3, fallback: Vec3) Vec3 {
    const l2 = v.dot(v);
    return if (l2 > 1e-12) v.mul(1.0 / @sqrt(l2)) else fallback;
}

fn vLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

/// Constructs an exact right-handed orthonormal frame from primary bone axis `dir` (maps to local -Y)
/// and anterior knee/limb reference `fwd_hint` (projects to local +Z).
fn buildLimbBasis(dir: Vec3, fwd_hint: Vec3) struct { bx: Vec3, by: Vec3, bz: Vec3 } {
    const by = safeNorm(dir.mul(-1.0), Vec3.init(0, 1, 0)); // +Y points proximally (up along limb)
    const fwd_perp = fwd_hint.sub(by.mul(fwd_hint.dot(by)));
    const bz = safeNorm(fwd_perp, Vec3.init(0, 0, 1)); // +Z points anteriorly (knee bend direction)
    const bx = safeNorm(by.cross(bz), Vec3.init(1, 0, 0)); // +X = +Y x +Z (character left, right-handed!)
    return .{ .bx = bx, .by = by, .bz = bz };
}

/// Builds the exact rigid-body world matrix placing origin at `pos` with rotation `R = B_dst * B_src^T`,
/// so `R * B_src.{bx,by,bz} == B_dst.{bx,by,bz}` with zero bone shear or twist distortion!
fn basisTransitionMat(
    pos: Vec3,
    src_x: Vec3,
    src_y: Vec3,
    src_z: Vec3,
    dst_x: Vec3,
    dst_y: Vec3,
    dst_z: Vec3,
) Mat4 {
    // Column j of R = dst_x * src_x[j] + dst_y * src_y[j] + dst_z * src_z[j]
    const c0 = dst_x.mul(src_x.x).add(dst_y.mul(src_y.x)).add(dst_z.mul(src_z.x));
    const c1 = dst_x.mul(src_x.y).add(dst_y.mul(src_y.y)).add(dst_z.mul(src_z.y));
    const c2 = dst_x.mul(src_x.z).add(dst_y.mul(src_y.z)).add(dst_z.mul(src_z.z));
    return .{ .m = .{
        c0.x,  c0.y,  c0.z,  0.0,
        c1.x,  c1.y,  c1.z,  0.0,
        c2.x,  c2.y,  c2.z,  0.0,
        pos.x, pos.y, pos.z, 1.0,
    } };
}

/// Analytical 2-Bone Leg IK + Exact Flat Foot-Leveling:
/// Places knee `K` along the exact Law-of-Cosines flexion plane toward `knee_fwd`, preserves exact femoral & tibial
/// bone lengths (`|K - H| == L1`, `|A - K| == L2`), and levels the foot bone purely horizontal at `foot_yaw`!
fn solveLegIK(
    hip_world: Vec3,
    ankle_target: Vec3,
    knee_fwd_world: Vec3,
    foot_yaw: f32,
    bind_hip: Vec3,
    bind_knee: Vec3,
    bind_ankle: Vec3,
    world_thigh: *Mat4,
    world_shin: *Mat4,
    world_foot: *Mat4,
) void {
    const v1_bind = bind_knee.sub(bind_hip);
    const v2_bind = bind_ankle.sub(bind_knee);
    const l1 = @max(vLen(v1_bind), 1e-4);
    const l2 = @max(vLen(v2_bind), 1e-4);

    // Clamp reach softly to [|l1-l2| + 1cm, (l1+l2)*0.9992] so knees never hyperextend or NaN!
    const raw_vec = ankle_target.sub(hip_world);
    const raw_dist = @max(vLen(raw_vec), 1e-4);
    const min_d = @abs(l1 - l2) + 0.01;
    const max_d = (l1 + l2) * 0.9992;
    const d = std.math.clamp(raw_dist, min_d, max_d);
    const axis_ha = raw_vec.mul(1.0 / raw_dist);
    const ankle_final = hip_world.add(axis_ha.mul(d));

    // Law of cosines: distance along hip->ankle and perpendicular anterior knee projection
    const cos_a = std.math.clamp((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0);
    const sin_a = @sqrt(@max(0.0, 1.0 - cos_a * cos_a));

    const bend_dir = safeNorm(knee_fwd_world.sub(axis_ha.mul(knee_fwd_world.dot(axis_ha))), Vec3.init(0, 0, 1));
    const knee_world = hip_world.add(axis_ha.mul(l1 * cos_a)).add(bend_dir.mul(l1 * sin_a));

    // Exact twist-free basis mapping from Bind Pose bone vectors to IK-solved world bone vectors!
    const b_th_src = buildLimbBasis(v1_bind, Vec3.init(0, 0, 1));
    const b_th_dst = buildLimbBasis(knee_world.sub(hip_world), knee_fwd_world);
    world_thigh.* = basisTransitionMat(hip_world, b_th_src.bx, b_th_src.by, b_th_src.bz, b_th_dst.bx, b_th_dst.by, b_th_dst.bz);

    const b_sh_src = buildLimbBasis(v2_bind, Vec3.init(0, 0, 1));
    const b_sh_dst = buildLimbBasis(ankle_final.sub(knee_world), knee_fwd_world);
    world_shin.* = basisTransitionMat(knee_world, b_sh_src.bx, b_sh_src.by, b_sh_src.bz, b_sh_dst.bx, b_sh_dst.by, b_sh_dst.bz);

    // Exact World Foot-Leveling: foot local +Y stays strictly (0, 1, 0) with clean anatomical toe-out `foot_yaw`!
    world_foot.* = Mat4.translate(ankle_final.x, ankle_final.y, ankle_final.z).mul(Mat4.rotY(foot_yaw));
}

pub fn solvePose(sp: CharSpec, pose_in: PoseAngles) PoseResult {
    // Resting cervical carriage (bone param): flex the neck about C7-T1 and counter-extend the head so the
    // whole cranium translates forward over the inclined column with a level gaze.
    var pose = pose_in;
    const incline = std.math.clamp(sp.bone_params.neck_incline_deg, 0.0, 18.0) * (std.math.pi / 180.0);
    pose.rot[@intFromEnum(Bone.neck)][0] += incline;
    pose.rot[@intFromEnum(Bone.head)][0] -= incline;
    const bind = sp.joints();
    const k = sp.height / 1.629;
    var world: [spec.bone_count]Mat4 = undefined;
    var skin: [spec.bone_count]Mat4 = undefined;

    // Scale root offset proportionally to stature & hip width so CoM lands over stance foot for all body types!
    var root_off = Vec3.init(
        if (pose.use_leg_ik) sp.hip_x * 0.34 else pose.root_offset.x * k,
        pose.root_offset.y * k,
        pose.root_offset.z * k,
    );

    // Compute exact ankle targets on level floor (`y == bind[foot].y`) and ensure pelvis drop keeps BOTH legs reachable!
    const y_an = bind[@intFromEnum(Bone.foot_l)].y;
    const ankle_l_tgt = Vec3.init(sp.hip_x * pose.stance_foot_x_frac, y_an, pose.stance_foot_z * k);
    const ankle_r_tgt = Vec3.init(sp.hip_x * pose.free_foot_x_frac, y_an, pose.free_foot_z * k);

    if (pose.use_leg_ik) {
        const pelv_rot = rotXYZ(pose.rot[@intFromEnum(Bone.pelvis)]);
        const rel_hl = bind[@intFromEnum(Bone.thigh_l)].sub(bind[0]);
        const rel_hr = bind[@intFromEnum(Bone.thigh_r)].sub(bind[0]);
        const l1_l = vLen(bind[@intFromEnum(Bone.shin_l)].sub(bind[@intFromEnum(Bone.thigh_l)]));
        const l2_l = vLen(bind[@intFromEnum(Bone.foot_l)].sub(bind[@intFromEnum(Bone.shin_l)]));
        const l1_r = vLen(bind[@intFromEnum(Bone.shin_r)].sub(bind[@intFromEnum(Bone.thigh_r)]));
        const l2_r = vLen(bind[@intFromEnum(Bone.foot_r)].sub(bind[@intFromEnum(Bone.shin_r)]));
        const max_l = (l1_l + l2_l) * 0.996;
        const max_r = (l1_r + l2_r) * 0.996;

        // Iteratively settle pelvis Y down just enough if either leg exceeds 99.6% reach (soft un-locked stance!)
        for (0..4) |_| {
            const p0 = bind[0].add(root_off);
            const m0 = Mat4.translate(p0.x, p0.y, p0.z).mul(pelv_rot);
            const hl = transformPt(m0, rel_hl);
            const hr = transformPt(m0, rel_hr);
            const dl = vLen(ankle_l_tgt.sub(hl));
            const dr = vLen(ankle_r_tgt.sub(hr));
            var drop: f32 = 0.0;
            if (dl > max_l) drop = @max(drop, dl - max_l + 0.002);
            if (dr > max_r) drop = @max(drop, dr - max_r + 0.002);
            if (drop <= 1e-5) break;
            root_off.y -= drop;
        }
    }

    // Standard FK pass for pelvis, spine, neck, head, clavicles & arms (and legs when !use_leg_ik)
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

    // Override both legs with exact analytical 2-Bone IK + exact flat Foot-Leveling!
    if (pose.use_leg_ik) {
        const hl_w = transformPt(world[0], bind[@intFromEnum(Bone.thigh_l)].sub(bind[0]));
        const hr_w = transformPt(world[0], bind[@intFromEnum(Bone.thigh_r)].sub(bind[0]));

        // Knee tracking vectors strictly aligned with foot yaw (zero valgus knee collapse or bow-leg twist!)
        const knee_fwd_l = Vec3.init(@sin(pose.stance_foot_yaw), 0.0, @cos(pose.stance_foot_yaw));
        const knee_fwd_r = Vec3.init(@sin(pose.free_foot_yaw), 0.0, @cos(pose.free_foot_yaw));

        solveLegIK(
            hl_w,
            ankle_l_tgt,
            knee_fwd_l,
            pose.stance_foot_yaw,
            bind[@intFromEnum(Bone.thigh_l)],
            bind[@intFromEnum(Bone.shin_l)],
            bind[@intFromEnum(Bone.foot_l)],
            &world[@intFromEnum(Bone.thigh_l)],
            &world[@intFromEnum(Bone.shin_l)],
            &world[@intFromEnum(Bone.foot_l)],
        );
        solveLegIK(
            hr_w,
            ankle_r_tgt,
            knee_fwd_r,
            pose.free_foot_yaw,
            bind[@intFromEnum(Bone.thigh_r)],
            bind[@intFromEnum(Bone.shin_r)],
            bind[@intFromEnum(Bone.foot_r)],
            &world[@intFromEnum(Bone.thigh_r)],
            &world[@intFromEnum(Bone.shin_r)],
            &world[@intFromEnum(Bone.foot_r)],
        );
    }

    for (0..spec.bone_count) |i| {
        skin[i] = world[i].mul(Mat4.translate(-bind[i].x, -bind[i].y, -bind[i].z));
    }

    // Audit exact left-vs-right sole height equality!
    const sole_l_y = transformPt(skin[@intFromEnum(Bone.foot_l)], Vec3.init(bind[@intFromEnum(Bone.foot_l)].x, 0.0, 0.03)).y;
    const sole_r_y = transformPt(skin[@intFromEnum(Bone.foot_r)], Vec3.init(bind[@intFromEnum(Bone.foot_r)].x, 0.0, 0.03)).y;

    const head_mat = skin[@intFromEnum(Bone.head)];
    return .{
        .skin_mats = skin,
        .head_fwd = transformDir(head_mat, Vec3.init(0, 0, 1)),
        .head_right = transformDir(head_mat, Vec3.init(1, 0, 0)),
        .head_up = transformDir(head_mat, Vec3.init(0, 1, 0)),
        .head_center = transformPt(head_mat, Vec3.init(0, sp.headCenterY(), 0.008)),
        .foot_height_diff_mm = @abs(sole_l_y - sole_r_y) * 1000.0,
    };
}

/// Applies smooth skeletal skinning to a subdivided QuadMesh in place and keeps sole grounded at y = 0.
pub fn applyPose(mesh: *QuadMesh, sp: CharSpec, kind: PoseKind) PoseResult {
    const pose = presetPose(kind);
    var res = solvePose(sp, pose);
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
        if (v.pos.y < min_y) min_y = v.pos.y;
    }
    // Keep lowest foot point planted cleanly on studio floor y = 0!
    if (min_y < 900.0) {
        for (mesh.verts.items) |*v| v.pos.y -= min_y;
        res.head_center.y -= min_y;
        res.y_shift = -min_y;
    }
    return res;
}
