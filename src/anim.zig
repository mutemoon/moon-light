//! Per-entity animation state. Heroes: clips (clips_*.zig) over procedural locomotion, solved by rig.zig. Dolls and structures: joint matrices.
//! Local space: +x forward, +y up, +z right. Positive rotZ swings a hanging limb forward.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const map = game.map;
const style = @import("style.zig");
const assets = @import("assets.zig");
const rig = @import("rig.zig");
const gait = @import("gait.zig");
const sk = @import("skeleton.zig");
const hero_look = @import("hero_look.zig");
const hero_anim = @import("hero_anim.zig");

pub fn heroRig(k: data.HeroKind) usize {
    return hero_look.of(k).rig_idx;
}

/// World scale of a hero: the shared rig scale times its body size (docs/art.md 体型与步态).
pub fn heroScale(k: data.HeroKind) f32 {
    return hero_scale * sk.size(heroRig(k)) * hero_look.of(k).scale_h;
}

/// Top of the head above the ground, in metres.
pub fn heroTop(k: data.HeroKind) f32 {
    return hero_scale * sk.height(heroRig(k)) * hero_look.of(k).scale_h;
}

pub fn heroAsset(k: data.HeroKind) assets.Asset {
    return hero_look.of(k).body;
}

pub fn clips(k: data.HeroKind) *const rig.Set {
    return hero_anim.setOf(k);
}
const Builder = @import("gfx/builder.zig").Builder;
const state = @import("view_state.zig");
const data = game.data;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const pi = std.math.pi;

pub const State = struct {
    gen: u16 = 0,
    phase: f32 = 0,
    run: f32 = 0, // 0 idle .. 1 full stride
    stride: f32 = gait.stride(0),
    prev_speed: f32 = 0,
    accel: f32 = 0, // smoothed acceleration -1..1 for start/stop lean
    face: f32 = 0,
    turn: f32 = 0, // smoothed yaw rate, for banking
    hit: Hit = .{},
    stop: f32 = 0, // hit-stop left, presentation only
    crack: f32 = 0,
    age: f32 = 0,
    frozen_time: f32 = 0,
    still: f32 = 0, // seconds without moving or acting
    clip: ?*const rig.Clip = null,
    clip_t: f32 = 0,
    clip_rate: f32 = 1.0,
    chan_pose: ?rig.Pose = null,
    chan_w: f32 = 0,
    set: *const rig.Set = hero_anim.setOf(.warden),
    perch: f32 = 0, // eased 0..1 toward crouching on a trunk or wall
    seen_t: f32 = 0,
    beat: u8 = 0, // attack chain position
    open: f32 = 0, // shell openness
    orbit: f32 = 0,
    heat: f32 = 0, prev_anim: f32 = 0, // lingering glow after a cast
    cape: [5][2]f32 = @splat(.{ 0, 0 }), // spring angle, velocity
    sway: [2]f32 = .{ 0, 0 },
    /// Last frame's attachment points, for effects.
    out: ?rig.Out = null,
    trail: [64][2]Vec3 = undefined, // weapon head, grip
    nt: usize = 0,
    trail_l: [64][2]Vec3 = undefined, // offhand / kick trail
    nt_l: usize = 0,

    /// Keep the swing clip in step with the simulated windup, whatever the attack speed.
    fn attackClip(s: *State, at: *const game.comp.Attack, windup: f32) void {
        const swinging = s.clip == s.set.attack_a or s.clip == s.set.attack_b;
        if (at.windup > 0) {
            const c: *const rig.Clip = if (s.beat == 0) s.set.attack_a else s.set.attack_b;
            if (s.clip != c or s.clip_t > c.hit) s.play(c);
            s.clip_t = @min(@max(s.clip_t, std.math.clamp(1 - at.windup / @max(windup, 1e-4), 0, 1) * c.hit), c.hit);
        } else if (windup <= 0 and at.anim > s.prev_anim + 0.2) {
            const c: *const rig.Clip = if (s.beat == 0) s.set.attack_a else s.set.attack_b;
            s.play(c); s.clip_t = c.hit + 0.002; s.beat ^= 1;
        } else if (swinging and s.clip_t < s.clip.?.hit + 0.001) {
            if (at.anim > 0.6) { s.clip_t = s.clip.?.hit + 0.002; s.beat ^= 1; } else s.clip = null;
        }
        s.prev_anim = at.anim;
    }

    fn mark(s: *State, o: rig.Out) void {
        if (s.nt < s.trail.len) s.nt += 1;
        std.mem.copyBackwards([2]Vec3, s.trail[1..s.nt], s.trail[0 .. s.nt - 1]);
        s.trail[0] = .{ o.head, o.grip };
        if (s.set.dual_trail or s.set.kick_trail) {
            if (s.nt_l < s.trail_l.len) s.nt_l += 1;
            std.mem.copyBackwards([2]Vec3, s.trail_l[1..s.nt_l], s.trail_l[0 .. s.nt_l - 1]);
            if (s.set.kick_trail) {
                const foot = if (o.foot_r.y >= o.foot_l.y) o.foot_r else o.foot_l;
                const inner = foot.mul(0.62).add(o.chest.mul(0.38));
                s.trail_l[0] = .{ foot, inner };
            } else {
                s.trail_l[0] = .{ o.off_head, o.off_grip };
            }
        }
    }

    pub fn snapFace(s: *State, dir: f32) void { s.face = dir; s.turn = 0; }

    pub fn play(s: *State, c: *const rig.Clip) void {
        s.playTimed(c, 1.0);
    }

    pub fn playTimed(s: *State, c: *const rig.Clip, rate: f32) void {
        s.clip = c;
        s.clip_rate = rate;
        s.clip_t = 0;
        s.seen_t = 0;
        s.still = 0;
    }
};

/// The last blow taken: what it looks like on the body and how far it knocks the torso.
pub const Hit = struct {
    t: f32 = 9, // since the blow
    last: f32 = 9, // since a blow last drew its shape
    power: f32 = 0,
    dir: f32 = 0, // world angle the body is pushed toward
    dtype: data.DamageType = .physical,

    /// A weaker blow never cuts short a stronger one still showing.
    pub fn take(h: *Hit, power: f32, dir: f32, dtype: data.DamageType) void {
        if (h.t < 0.14 and h.power * h.glow() > power) return;
        h.* = .{ .t = 0, .last = h.last, .power = power, .dir = dir, .dtype = dtype };
    }
    fn glow(h: *const Hit) f32 {
        const x = std.math.clamp(1 - (h.t - 0.05) / 0.28, 0, 1);
        return x * x;
    }
    /// Shader input: direction toward the blow in world x, z; strength; type.
    fn mark(h: *const Hit) [4]f32 {
        return .{ -@cos(h.dir), @sin(h.dir), h.glow() * @min(1, 0.45 + h.power), @floatFromInt(@backingInt(h.dtype)) };
    }
    /// Out in 0.04 s, back through zero once, settled by 0.35 s.
    fn knock(h: *const Hit) f32 {
        if (h.t > 0.5) return 0;
        const out = ease(h.t / 0.04);
        const t = @max(0, h.t - 0.04);
        return h.power * out * @exp(-t * 11) * @cos(t * 15);
    }
};

pub const Pose = struct {
    phase: f32 = 0,
    run: f32 = 0,
    stride: f32 = gait.stride(3.25), // half-stride, rig units
    turn: f32 = 0,
    accel: f32 = 0,
    windup: f32 = 0, // 0..1 while preparing a swing
    strike: f32 = 0, // 1 -> 0 after release
    stun: bool = false,
    recall: bool = false,
    dash: bool = false,
    /// 0..1 crouched on a trunk or wall (隙); `perch_at` lifts him onto it.
    perch: f32 = 0,
    perch_lift: f32 = 0,
    set: *const rig.Set = hero_anim.setOf(.warden),
    time: f32 = 0,
    flash: f32 = 0, // outline checks only
    hit: [4]f32 = .{ 0, 0, 0, 0 },
    lean: [2]f32 = .{ 0, 0 }, // knock from a blow: forward, left
    frozen: bool = false,
    stasis: bool = false,
    petrify: bool = false,
    freeze_pose: bool = false,
    lift_y: f32 = 0,
    dead: f32 = 0, // 0 alive .. 1 on the ground, >1 sinking
    spawn: f32 = 1,
    scale_xz: f32 = 1,
    scale_y: f32 = 1,
    tint_alpha: f32 = 1, rim_col: ?[3]f32 = null, rim_k: f32 = 0,
    shield: bool = false,
    crack: f32 = 0, // 0..1 damage seams
    scale: f32 = 1,
    knockup_y: f32 = 0,
    stealth: bool = false,
    tint_col: ?[3]f32 = null,
    whirl: bool = false,
    whirl_tilt: f32 = 0,

    /// -1 fully drawn back, +1 fully extended, 0 at rest.
    fn swing(p: Pose) f32 {
        if (p.strike > 0) {
            const x = 1 - p.strike;
            if (x < 0.3) return -1 + 2 * ease(x / 0.3);
            return 1 - ease((x - 0.3) / 0.7);
        }
        return -ease(p.windup);
    }
};

pub fn ease(x: f32) f32 {
    const t = std.math.clamp(x, 0, 1);
    return t * t * (3 - 2 * t);
}

fn mix(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

pub const Anim = struct {
    states: [2048]State = @splat(.{}),

    pub fn get(a: *Anim, e: game.Entity) *State {
        const s = &a.states[e.index];
        if (s.gen != e.gen) s.* = .{ .gen = e.gen };
        return s;
    }

    /// Advance blend state for one visible unit and return its pose.
    pub fn pose(a: *Anim, g: *game.Game, e: game.Entity, face: f32, dt: f32, time: f32) struct { Pose, f32 } {
        const s = a.get(e);
        if (s.age == 0) s.face = face;
        s.age += dt;
        const ov = @import("vfx_zon_play.zig").unitOverrides(g, e);
        const has_stasis = if (g.w.get(e, .buffs)) |b| b.has(.stasis) else false;
        const freeze_pose = has_stasis or ov.freeze_pose;
        const prev = s.face;
        const snap_q = if (g.w.get(e, .hero)) |h| (h.kind == .fiora and (h.cast.slot == 0 or (if (g.w.get(e, .mover)) |m| m.dash_t > 0 and m.dash_slot == 0 else false))) else false;
        if (!freeze_pose) { if (snap_q) { s.face = face; s.turn = 0; } else s.face = math.lerpAngle(s.face, face, 1 - @exp(-dt * 16)); }
        const rate = if (freeze_pose or snap_q) 0 else math.lerpAngle(0, s.face - prev, 1) / @max(dt, 1e-3);
        if (!freeze_pose and !snap_q) s.turn += (std.math.clamp(rate * 0.06, -0.35, 0.35) - s.turn) * (1 - @exp(-dt * 10));
        const raw_time = time + @as(f32, @floatFromInt(e.index)) * 0.37;
        if (!freeze_pose) s.frozen_time = raw_time;
        var p: Pose = .{ .time = if (freeze_pose) s.frozen_time else raw_time, .stasis = has_stasis, .petrify = ov.petrify, .freeze_pose = freeze_pose, .lift_y = ov.surf_y };
        var speed: f32 = 0;
        if (!freeze_pose) if (g.w.get(e, .pos)) |ps| { speed = ps.p.dist(ps.prev) / map.unit_per_m / game.dt; };
        if (g.w.get(e, .mover)) |m| {
            p.dash = m.dash_t > 0 and (m.dash_slot < 4 or (if (g.w.get(e, .hero)) |h| h.kind == .ash else false));
            if (m.dash_t > 0) {
                const prg = if (m.dash_dur > 0) std.math.clamp(1 - m.dash_t / m.dash_dur, 0, 1) else 0;
                p.lift_y += m.dash_surf_y + @sin(prg * pi) * m.dash_arc_h;
            }
        }
        if (g.w.get(e, .hero)) |h| {
            s.set = clips(h.kind);
            p.set = s.set;
            s.chan_pose = if (h.kit.dyn.channel.active) hero_anim.channelPose(h.kind, h.kit.dyn.channel.slot) else null;
            if (!freeze_pose) {
                const cw_tgt: f32 = if (s.chan_pose != null) 1 else 0;
                s.chan_w += (cw_tgt - s.chan_w) * (1 - @exp(-dt * 12));
            }
            const k = &h.kit.ash;
            const perched = (h.kind == .ash and (k.phase == .run or k.phase == .vault) and k.t > 0) or (h.kind == .camille and h.kit.camille.e_wall_t > 0);
            s.perch += ((if (perched) @as(f32, 1) else 0) - s.perch) * (1 - @exp(-dt * (if (perched) @as(f32, 30) else 14)));
            p.perch = s.perch;
            p.perch_lift = if (h.kind == .ash and k.phase == .vault) 0.55 else 0.85;
            if (h.kind == .aatrox and h.kit.aatrox.ult_t > 0) { p.scale = 1.08; p.rim_col = style.vfx_pal.blood; p.rim_k = 0.90; } else if (h.kind == .riven and h.kit.riven.ult_t > 0) p.scale = 1.05;
            if (h.kind == .darius and h.kit.darius.wrath_t > 0) p.scale = 1.04;
            if (h.kind == .mordekaiser and h.kit.mordekaiser.realm_t > 0) p.scale = 1.07;
            if (h.kind == .volibear and h.kit.volibear.r_t > 0) p.scale = 1.12;
        } else if (g.w.get(e, .summon)) |sm| if (sm.kind == .clone) if (g.w.get(sm.owner, .hero)) |oh| { s.set = clips(oh.kind); p.set = s.set; };
        const raw_a = std.math.clamp((speed - s.prev_speed) / @max(dt, 1e-3) / 14.0, -1, 1);
        if (!freeze_pose) {
            s.accel += (raw_a - s.accel) * (1 - @exp(-dt * 12));
            s.prev_speed = speed;
            s.run += (std.math.clamp(speed / 4.5, 0, 1.15) - s.run) * (1 - @exp(-dt * 12));
            if (g.w.get(e, .hero)) |h| {
                s.stride += (gait.stride(speed) - s.stride) * (1 - @exp(-dt * 8));
                s.phase += dt * speed * gait.rateStyled(s.stride, heroScale(h.kind), clips(h.kind).gait);
            } else s.phase += dt * speed * 1.9;
            s.stop = @max(0, s.stop - dt);
            s.hit.last += dt;
            if (s.stop <= 0 or s.hit.t < 0.04) s.hit.t += dt;
        }
        p.accel = s.accel;
        const kn = s.hit.knock();
        p.lean = .{ @cos(s.hit.dir - s.face) * kn, @sin(s.hit.dir - s.face) * kn };
        p.hit = s.hit.mark();
        if (g.w.get(e, .attack)) |at| {
            const wu_pct: f32 = if (g.w.get(e, .hero)) |h| game.data.hero(h.kind).attack_windup_pct else 0.22;
            const wu = g.w.get(e, .stats).?.attackPeriod() * wu_pct;
            if (at.windup > 0) p.windup = std.math.clamp(1 - at.windup / @max(wu, 1e-4), 0.01, 1);
            p.strike = at.anim;
            if (!freeze_pose and (g.w.has(e, .hero) or (if (g.w.get(e, .summon)) |sm| sm.kind == .clone else false))) s.attackClip(at, wu);
        }
        if (g.w.get(e, .buffs)) |b| {
            p.stun = !freeze_pose and (b.has(.stun) or b.has(.knockup));
            p.frozen = b.has(.root);
            p.shield = b.has(.shield);
            p.stealth = b.has(.stealth);
            if (b.has(.knockup)) {
                for (b.list) |x| if (x.kind == .knockup) {
                    const dur = @max(x.dur, 0.2);
                    const frac = std.math.clamp(1.0 - x.time / dur, 0, 1);
                    p.knockup_y = @sin(frac * pi) * std.math.clamp(1.3 + dur * 0.9, 1.3, 2.6);
                    break;
                };
            }
        }
        if (g.w.get(e, .unit)) |un| {
            if (un.stealth != .none) p.stealth = true;
        }
        if (g.w.get(e, .hero)) |h| {
            p.recall = h.recall > 0;
            s.crack += (game.kits.crackFraction(h, g.w.get(e, .health).?.max) - s.crack) * (1 - @exp(-dt * 6));
            p.crack = s.crack;
            const want_open: f32 = if (h.kind == .irelia) @min(1.0, @as(f32, @floatFromInt(h.kit.irelia.stacks)) * 0.14 + (if (h.kit.irelia.w_t > 0) @as(f32, 0.35) else 0)) else if (h.kit.shell > 0.12) 1 else 0;
            s.open += (want_open - s.open) * (1 - @exp(-dt * (if (want_open > s.open) @as(f32, 9) else 16)));
            s.orbit += dt * (1.4 + 2.2 * s.open);
        }
        p.phase = s.phase;
        p.run = s.run;
        p.stride = s.stride;
        p.turn = s.turn;
        p.spawn = if (g.w.get(e, .summon)) |sm| (if (sm.kind == .clone) @as(f32, 1.0) else ease(s.age * 2.5)) else ease(s.age * 2.5);
        return .{ p, s.face };
    }
};

fn joint(m: Mat4, at: Vec3, rz: f32, rx: f32, ry: f32) Mat4 {
    return m.mul(Mat4.translate(at.x, at.y, at.z)).mul(Mat4.rotY(ry)).mul(Mat4.rotX(rx)).mul(Mat4.rotZ(rz));
}

fn root(p: Vec2, face: f32, lift: f32, k: f32, ps: Pose) Mat4 {
    const fall = ease(ps.dead);
    const sink: f32 = if (ps.dead > 2) (ps.dead - 2) * 0.5 else 0;
    var m = Mat4.translate(p.x, state.gy(p) + lift + ps.knockup_y + ps.lift_y - sink + fall * 0.22, -p.y).mul(Mat4.rotY(face)).mul(Mat4.rotX(ps.turn));
    m = m.mul(Mat4.rotX(-ps.lean[1])).mul(Mat4.rotZ(fall * 1.48 - ps.lean[0]));
    const s = k * (0.2 + 0.8 * ps.spawn);
    return m.mul(Mat4.scale(s * ps.scale_xz, s * ps.scale_y, s * ps.scale_xz));
}

/// Feet cycle on the ground, hips ride the stride, weapon trails: delegates to `gait.locomotion`.
fn locomotion(p: Pose) rig.Pose {
    return gait.locomotion(p.set, p.phase, p.run, p.stride, p.turn, p.accel, p.time, p.dash, p.stun, p.recall);
}

fn loose(p: Pose, st: ?*State, dt: f32) rig.Loose {
    var l: rig.Loose = .{};
    const gust = 0.5 + 0.5 * @sin(p.time * 0.8);
    const s = gait.lowerStyled(p.phase, p.stride, p.set.gait).lead;
    for (0..5) |i| {
        const f: f32 = @floatFromInt(i);
        const wave = @sin(p.time * (2.2 + p.run * 5) - f * 0.9) * (0.03 + 0.06 * p.run + 0.02 * gust);
        const want: f32 = (if (i == 0) -0.04 - 0.40 * p.run - (if (p.dash) @as(f32, 0.55) else 0) else -0.015 - 0.07 * p.run * (1.5 - f * 0.4)) + wave;
        if (st) |x| { // each segment is a damped spring chasing the one above
            const c = &x.cape[i];
            const drive = want + (if (i > 0) (x.cape[i - 1][0] - want) * 0.25 else x.sway[0]);
            c[1] += ((drive - c[0]) * (150 - f * 18) - c[1] * 13) * dt;
            c[0] = std.math.clamp(c[0] + c[1] * dt, -1.5, 0.5);
            l.cape[i] = .{ c[0], @sin(p.time * 1.6 - f * 0.7) * 0.03 - p.turn * 0.25 + x.sway[1] * 0.2, 0 };
        } else l.cape[i] = .{ want, @sin(p.time * 1.6 - f * 0.7) * 0.03, 0 };
    }
    l.skirt = .{
        .{ @max(0.03, 0.32 * p.run * @abs(s)) + @sin(p.time * 3) * 0.02 + (if (p.dash) @as(f32, 0.3) else 0), 0, 0 },
        .{ -0.04 - 0.30 * p.run - 0.06 * p.run * @abs(s) + @sin(p.time * 2.6) * 0.025, 0, 0 },
        .{ -0.06 * p.run, 0.05 + 0.10 * p.run * @abs(s) + @sin(p.time * 2.3) * 0.02, 0 },
        .{ -0.06 * p.run, -0.05 - 0.10 * p.run * @abs(s) - @sin(p.time * 2.4) * 0.02, 0 },
    };
    return l;
}

fn blend(base: rig.Pose, c: *const rig.Clip, t: f32, p: Pose) rig.Pose {
    var act = c.sample(t);
    // Recovering on the move: legs go back to the run first.
    if (t > c.hit and p.run > 0.1) {
        const k = @min(p.run, 1);
        act.foot_r = mix3(act.foot_r, base.foot_r, k);
        act.foot_l = mix3(act.foot_l, base.foot_l, k);
        act.hip = mix3(act.hip, base.hip, k);
        act.toe = mix3(act.toe, base.toe, k);
    }
    return rig.lerp(base, act, c.weight(t));
}

/// Live hero: advances its clip, solves the rig, records attachment points.
pub fn hero(b: Builder, kind: data.HeroKind, team: u8, pos: Vec2, face: f32, pose: Pose, st: *State, dt: f32, fade: f32) void {
    // Heroes keep their feet: the knock bends the torso, not the root.
    var p = pose;
    p.lean = .{ 0, 0 };
    const base = locomotion(p);
    var q = base;
    const m0 = root(pos, face, 0, heroScale(kind), p);
    if (st.clip) |c| {
        const swinging = c == st.set.attack_a or c == st.set.attack_b;
        const t0 = st.seen_t;
        if (!p.freeze_pose and (!swinging or st.clip_t > c.hit + 0.001)) st.clip_t += if (st.stop > 0 and st.clip_t >= c.hit) dt * 0.06 else dt * st.clip_rate;
        st.seen_t = st.clip_t;
        if (st.clip_t >= c.length()) {
            st.clip = null;
        } else {
            // Fast swings cross a metre per frame: sample in between so trails curve.
            const n: usize = if (@abs(st.clip_t - c.hit) < 0.2 and st.clip_t > t0) 4 else 1;
            for (1..n) |k| {
                const tk = t0 + (st.clip_t - t0) * @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(n));
                const o = rig.solveEx(heroRig(kind), m0, blend(base, c, tk, p), .{}, st.set.weapon_tip, st.set.offhand_tip);
                st.mark(o);
            }
            q = blend(base, c, st.clip_t, p);
        }
    }
    if (st.chan_pose) |cp| if (st.chan_w > 0.01 and (st.clip == null or st.clip_t >= st.clip.?.hit)) {
        q = rig.lerp(q, cp, st.chan_w);
    };
    if (p.whirl) {
        q.hand_r = rig.V{ 0.28, 0.08, 0.44 };
        q.hand_l = rig.V{ 0.14, -0.18, -0.34 };
        q.weapon = rig.V{ -1.55, 0.0, 0.25 };
        q.chest[0] -= p.whirl_tilt;
    }
    const give: f32 = if (p.dash) 0 else if (st.clip != null) 0.4 else 1;
    const fwd = pose.lean[0] * give;
    const left = pose.lean[1] * give;
    q.hip[0] += fwd * 0.10;
    q.hip[2] -= left * 0.10;
    inline for (.{ "spine", "chest", "head" }, .{ 0.45, 0.65, -0.5 }) |n, k| { // the head whips the other way
        @field(q, n)[0] -= fwd * k;
        @field(q, n)[1] -= left * k;
    }
    q.chest[2] += left * 0.5;
    const adv_dt = if (p.freeze_pose) 0 else dt;
    const moving = p.run > 0.05 or p.stun or p.dash;
    st.still = if (p.freeze_pose or moving or st.clip != null) 0 else st.still + adv_dt;
    if (!p.freeze_pose and st.still > 7) st.play(st.set.fidget);
    // Crouched on a trunk or a wall: the soles press the surface behind him, the body near level.
    var perch_m = Mat4.identity;
    if (p.perch > 0.01) if (st.set.perch) |pp| {
        q = rig.lerp(q, pp, p.perch);
        perch_m = Mat4.translate(-0.30 * p.perch, p.perch_lift * p.perch, 0).mul(Mat4.rotZ(-0.75 * p.perch));
    };
    if (!p.freeze_pose) {
        st.heat += (q.fx[0] + st.open * 0.7 - st.heat) * (1 - @exp(-adv_dt * 10));
        st.sway[0] += ((-q.chest[0] - q.spine[0] - q.hip_r[0]) * 0.8 - st.sway[0]) * (1 - @exp(-adv_dt * 8));
        st.sway[1] += ((q.chest[2] + q.hip_r[2]) - st.sway[1]) * (1 - @exp(-adv_dt * 8));
    }
    q.fx[2] = st.open;
    q.fx[1] = st.orbit;
    const bob = if (st.open > 0.01) st.open * (0.10 + 0.03 * @sin(p.time * 3)) else 0;
    const lk = hero_look.of(kind);
    const xr = lk.scale_xz / lk.scale_h;
    const m = root(pos, face, bob, heroScale(kind) * p.scale, p).mul(perch_m);
    var o = rig.solveEx(heroRig(kind), if (@abs(xr - 1.0) > 0.005) Mat4.identity else m, q, loose(p, st, if (p.freeze_pose) 0 else @min(adv_dt, 0.033)), st.set.weapon_tip, st.set.offhand_tip);
    if (@abs(xr - 1.0) > 0.005) rig.applyRoot(&o, m.mul(Mat4.scale(xr, 1, xr)));
    st.out = o;
    st.mark(o);
    const pal_base = if (lk.use_palette) b.pushPalette(style.heroModelPal(@intFromEnum(kind))) else -1;
    const bl: Builder.Look = .{ .team = p.tint_col orelse state.color(team), .tint_override = p.tint_col != null, .tint_alpha = p.tint_alpha, .rim_k = p.rim_k, .hit = p.hit, .frozen = p.frozen, .stasis = p.stasis, .petrify = p.petrify, .glow = st.heat, .hue = p.rim_col orelse data.hero(kind).color, .crack = if (st.set.burst != null and st.clip == st.set.burst.?) @max(p.crack, @min(1, st.clip_t / st.clip.?.hit)) else p.crack, .fade = @max(fade, if (p.stealth) @as(f32, 0.56) else 0), .pal_base = pal_base };
    b.draw(heroAsset(kind), &o.skin, bl);
    hero_look.drawAttachments(b, kind, &o, bl, p.time, p.run);
}
pub const hero_scale: f32 = 1.36;

/// Fixed pose at an arbitrary transform (body size applied here): select screen, dev sheets, corpses, or tinted holograms.
pub fn heroPosed(b: Builder, kind: data.HeroKind, team: [3]f32, m: Mat4, q: rig.Pose, p: Pose, lod: u8) void {
    heroPosedTint(b, kind, team, m, q, p, lod, false);
}
pub fn heroPosedTint(b: Builder, kind: data.HeroKind, team: [3]f32, m: Mat4, q: rig.Pose, p: Pose, lod: u8, tint_override: bool) void {
    const lk = hero_look.of(kind);
    const s = clips(kind);
    const k = sk.size(heroRig(kind)) * lk.scale_h;
    const kx = sk.size(heroRig(kind)) * lk.scale_xz;
    var o = rig.solveEx(heroRig(kind), if (@abs(lk.scale_xz - lk.scale_h) > 0.005) Mat4.identity else m.mul(Mat4.scale(k, k, k)), q, loose(p, null, 0), s.weapon_tip, s.offhand_tip);
    if (@abs(lk.scale_xz - lk.scale_h) > 0.005) rig.applyRoot(&o, m.mul(Mat4.scale(kx, k, kx)));
    const pal_base = if (lk.use_palette) b.pushPalette(style.heroModelPal(@intFromEnum(kind))) else -1;
    const bl: Builder.Look = .{ .team = team, .tint_override = tint_override, .flash = p.flash, .glow = q.fx[0], .hue = data.hero(kind).color, .crack = p.crack, .lod = lod, .pal_base = pal_base };
    b.draw(heroAsset(kind), &o.skin, bl);
    hero_look.drawAttachments(b, kind, &o, bl, p.time, p.run);
}
pub fn idlePose(kind: data.HeroKind, p: Pose) rig.Pose {
    var q = p;
    q.set = clips(kind);
    return locomotion(q);
}
pub fn corpse(b: Builder, kind: data.HeroKind, team: u8, pos: Vec2, face: f32, t: f32) void {
    const sink = @max(0, t - 3.3) * 0.5;
    const m = Mat4.translate(pos.x, state.gy(pos) - sink, -pos.y).mul(Mat4.rotY(face)).mul(Mat4.scale(hero_scale, hero_scale, hero_scale));
    heroPosed(b, kind, state.color(team), m, clips(kind).death.sample(t), .{ .time = t, .crack = @min(1, t * 3) * std.math.clamp(2.6 - t, 0.25, 1) }, 1);
}
fn mix3(a: [3]f32, b: [3]f32, t: f32) [3]f32 {
    return .{ mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t) };
}

fn xf(m: Mat4, x: f32, y: f32, z: f32) Mat4 {
    return m.mul(Mat4.translate(x, y, z));
}
/// Rotate about a pivot given in the asset's own space.
fn about(m: Mat4, x: f32, y: f32, z: f32, rz: f32, rx: f32, ry: f32) Mat4 {
    return xf(joint(m, .init(x, y, z), rz, rx, ry), -x, -y, -z);
}

pub fn minion(b: Builder, kind: data.UnitKind, team: u8, empowered: bool, pos: Vec2, face: f32, p: Pose) void {
    const sw = p.swing();
    const o: Builder.Look = .{ .team = state.color(team), .hit = p.hit, .frozen = p.frozen, .stasis = p.stasis, .petrify = p.petrify, .glow = p.windup, .crack = std.math.clamp(p.dead, 0, 1) };
    if (kind == .siege) {
        const k: f32 = if (empowered) 1.4 else 1.1;
        const recoil = if (p.strike > 0) p.strike * p.strike else 0;
        const m = xf(root(pos, face, @abs(@sin(p.phase * 0.8)) * 0.03 * p.run, k, .{ .lean = .{ p.lean[0] * 0.4, p.lean[1] * 0.4 }, .dead = p.dead * 0.5, .spawn = p.spawn, .turn = p.turn * 0.4 }), -recoil * 0.12, 0, 0);
        var bones: [6]Mat4 = undefined;
        bones[0] = m;
        bones[1] = joint(m, .init(0.05 - recoil * 0.1, 0.74, 0), -0.95 + p.windup * 0.15 + recoil * 0.2, 0, 0);
        for ([_][2]f32{ .{ 0.46, 0.47 }, .{ -0.46, 0.47 }, .{ 0.46, -0.47 }, .{ -0.46, -0.47 } }, 2..) |w, i| bones[i] = xf(m, w[0], 0.30, w[1]).mul(Mat4.rotZ(-p.phase * 1.4));
        b.draw(.siege, &bones, o);
        return;
    }
    const ph = p.phase * 1.3;
    const bob = @abs(@sin(ph)) * 0.07 * p.run;
    const wob: f32 = if (p.stun) @sin(p.time * 10) * 0.15 else 0;
    const m = root(pos, face, bob, 1.2, p);
    // Pot-bellied dolls waddle: body rolls with the stride.
    const body = about(m, 0, 0.3, 0, -0.12 * p.run - sw * 0.22, wob + @sin(ph) * 0.10 * p.run, @sin(ph) * 0.2 * p.run + sw * 0.35);
    var bones: [6]Mat4 = undefined;
    bones[0] = body;
    bones[1] = about(body, 0, 0.78, 0, 0.08 * p.run + @sin(p.time * 2) * 0.02, -@sin(ph) * 0.08 * p.run, @sin(p.time * 0.7) * 0.15);
    const armr = if (kind == .melee) (if (sw < 0) mix(0.35, 2.2, -sw) else mix(0.35, -0.5, sw)) else (if (sw < 0) mix(0.1, -0.5, -sw) else mix(0.1, 1.0, sw));
    bones[2] = about(body, 0, 0.66, 0.30, armr - @sin(ph) * 0.35 * p.run, 0.08, 0);
    bones[3] = about(body, 0, 0.66, -0.30, 0.1 + @sin(ph) * 0.35 * p.run, -0.08, 0);
    bones[4] = about(m, 0, 0.34, 0.13, @sin(ph) * 0.75 * p.run, 0, 0);
    bones[5] = about(m, 0, 0.34, -0.13, -@sin(ph) * 0.75 * p.run, 0, 0);
    b.draw(if (kind == .melee) .melee else .ranged, &bones, o);
}

pub fn tower(b: Builder, team: u8, tier: u8, pos: Vec2, time: f32, vulnerable: bool, hurt: f32, strike: f32, aim: f32, hit: [4]f32, stasis: bool) void {
    const k: f32 = if (tier == 3) 1.14 else if (tier == 2) 0.9 else if (tier == 1) 1.05 else 1.0;
    const m = Mat4.translate(pos.x, state.gy(pos), -pos.y).mul(Mat4.scale(k, k, k));
    const bob = @sin(time * 1.6 + pos.x) * 0.06;
    const s = 1 + strike * 0.25;
    const bones = [_]Mat4{
        m,
        xf(m, 0, 4.42 + bob, 0).mul(Mat4.rotY(aim)).mul(Mat4.scale(s, s, s)),
        // The crescent turns to face its target and tips when it fires.
        xf(m, 0, 4.42 + bob, 0).mul(Mat4.rotY(if (strike > 0) aim else time * 0.5)).mul(Mat4.rotZ(strike * 0.4)),
    };
    b.draw(.tower, &bones, .{ .team = state.color(team), .hit = hit, .stasis = stasis, .glow = if (vulnerable) strike * 1.2 else -0.3, .hue = style.gold, .crack = hurt * 0.9 });
}

/// The mouth faces the lane's gate; a cold kiln is cracked through and dark.
pub fn barracks(b: Builder, team: u8, pos: Vec2, face: f32, lit: bool, hurt: f32, hit: [4]f32, stasis: bool) void {
    const m = Mat4.translate(pos.x, state.gy(pos), -pos.y).mul(Mat4.rotY(face));
    b.draw(.barracks, &.{m}, .{ .team = if (lit) state.color(team) else style.soot, .hit = hit, .stasis = stasis, .hue = style.gold, .crack = if (lit) hurt else 1 });
}

pub fn core(b: Builder, team: u8, pos: Vec2, time: f32, hurt: f32, hit: [4]f32, stasis: bool) void {
    const m = Mat4.translate(pos.x, state.gy(pos), -pos.y);
    const y = 2.75 + @sin(time * 0.9) * 0.10;
    const bones = [_]Mat4{
        m,
        xf(m, 0, y, 0).mul(Mat4.rotY(time * 0.25)),
        xf(m, 0, y, 0).mul(Mat4.rotY(-time * 0.5)).mul(Mat4.rotX(0.35)),
    };
    b.draw(.core, &bones, .{ .team = state.color(team), .hit = hit, .stasis = stasis, .hue = style.gold, .crack = hurt });
}

// ------------------------------------------------------------------ jungle
/// Like `root`, but a fallen monster rolls onto its side instead of pitching over.
fn wroot(p: Vec2, face: f32, lift: f32, k: f32, ps: Pose) Mat4 {
    const fall = ease(ps.dead);
    const sink: f32 = if (ps.dead > 2) (ps.dead - 2) * 0.5 else 0;
    var m = Mat4.translate(p.x, state.gy(p) + lift + ps.knockup_y + ps.lift_y - sink, -p.y).mul(Mat4.rotY(face)).mul(Mat4.rotX(ps.turn * 0.6));
    m = m.mul(Mat4.rotX(fall * 1.35 - ps.lean[1] * 0.5)).mul(Mat4.rotZ(-ps.lean[0] * 0.5));
    const s = k * (0.2 + 0.8 * ps.spawn);
    return m.mul(Mat4.scale(s * ps.scale_xz, s * ps.scale_y, s * ps.scale_xz));
}

/// Four legs on a trot (diagonal pairs together); the body lunges and the head snaps on the blow.
const Quad = struct { asset: assets.Asset, k: f32, fore: [2]f32, hind: [2]f32, z: f32, neck: [2]f32, stride: f32, bob: f32, bite: f32, lunge: f32 };
fn quad(b: Builder, q: Quad, pos: Vec2, face: f32, p: Pose, o: Builder.Look) void {
    const sw = p.swing();
    const ph = p.phase * 1.1;
    const lunge = if (sw > 0) sw * q.lunge else sw * q.lunge * 0.35;
    const m = xf(wroot(pos, face, @abs(@sin(ph)) * q.bob * p.run, q.k, p), lunge, 0, 0);
    const wob: f32 = if (p.stun) @sin(p.time * 10) * 0.10 else 0;
    const breathe = @sin(p.time * 1.6) * 0.015 * (1 - @min(p.run, 1));
    var bones: [6]Mat4 = undefined;
    bones[0] = about(m, 0, q.fore[1], 0, -sw * 0.06 + @sin(ph * 2) * 0.03 * p.run, wob, 0).mul(Mat4.scale(1, 1 + breathe, 1));
    bones[1] = about(bones[0], q.neck[0], q.neck[1], 0, -sw * q.bite - 0.05 * p.run + @sin(p.time * 0.9) * 0.03, 0, @sin(p.time * 0.45) * 0.18 * (1 - @min(p.run, 1)));
    const a = @sin(ph) * q.stride * p.run;
    bones[2] = about(m, q.fore[0], q.fore[1], q.z, a, 0, 0);
    bones[3] = about(m, q.fore[0], q.fore[1], -q.z, -a, 0, 0);
    bones[4] = about(m, q.hind[0], q.hind[1], q.z, -a, 0, 0);
    bones[5] = about(m, q.hind[0], q.hind[1], -q.z, a, 0, 0);
    b.draw(q.asset, &bones, o);
}

pub fn wild(b: Builder, kind: data.UnitKind, pos: Vec2, face: f32, p: Pose) void {
    const sw = p.swing();
    const fire: [3]f32 = switch (kind) {
        .blue_buff => style.team[0],
        .red_buff => style.team[1],
        .dragon => style.gold,
        .baron => style.ui.magic,
        else => style.wild,
    };
    const boss = kind == .blue_buff or kind == .red_buff or kind == .dragon or kind == .baron;
    const o: Builder.Look = .{ .team = fire, .hit = p.hit, .frozen = p.frozen, .stasis = p.stasis, .petrify = p.petrify, .glow = if (boss) p.windup * 0.8 else -0.4, .crack = std.math.clamp(p.dead, 0, 1) };
    const ph = p.phase;
    switch (kind) {
        .wolf_big, .wolf => quad(b, .{ .asset = .wolf, .k = if (kind == .wolf) 0.8 else 1.15, .fore = .{ 0.27, 0.56 }, .hind = .{ -0.30, 0.56 }, .z = 0.13, .neck = .{ 0.48, 0.76 }, .stride = 0.75, .bob = 0.05, .bite = 0.45, .lunge = 0.22 }, pos, face, p, o),
        .turtle => quad(b, .{ .asset = .turtle, .k = 1.05, .fore = .{ 0.44, 0.30 }, .hind = .{ -0.46, 0.30 }, .z = 0.42, .neck = .{ 0.62, 0.36 }, .stride = 0.45, .bob = 0.02, .bite = 0.35, .lunge = 0.10 }, pos, face, p, o),
        .red_buff, .dragon => quad(b, .{ .asset = .furnace, .k = if (kind == .dragon) 1.55 else 1.05, .fore = .{ 0.50, 0.66 }, .hind = .{ -0.52, 0.66 }, .z = 0.40, .neck = .{ 0.66, 0.84 }, .stride = 0.40, .bob = 0.04, .bite = 0.30, .lunge = 0.16 }, pos, face, p, o),
        .hen_big, .hen => {
            const small = kind == .hen;
            const k: f32 = if (small) 0.75 else 1.05;
            const hop = @abs(@sin(ph * 1.6)) * @as(f32, if (small) 0.08 else 0.05) * p.run;
            const m = wroot(pos, face, hop, k, p);
            const body = about(m, 0, 0.3, 0, -0.10 * p.run - sw * 0.25, @sin(ph * 1.6) * 0.10 * p.run, @sin(ph * 1.6) * 0.18 * p.run);
            // Pecks: head bobs forward at a walk, stabs on the blow.
            const neck: [2]f32 = if (small) .{ 0.08, 0.46 } else .{ 0.16, 0.78 };
            const head = about(body, neck[0], neck[1], 0, -sw * 0.8 - @max(0, @sin(ph * 3.2)) * 0.25 * p.run + @sin(p.time * 3.1) * 0.05, 0, @sin(p.time * 1.3 + pos.x) * 0.3);
            const hip: f32 = if (small) 0.15 else 0.33;
            const legs = [2]Mat4{ about(m, 0.02, hip, 0.1, @sin(ph * 1.6) * 0.7 * p.run, 0, 0), about(m, 0.02, hip, -0.1, -@sin(ph * 1.6) * 0.7 * p.run, 0, 0) };
            b.draw(if (small) .chick else .hen, &.{ body, head, legs[0], legs[1] }, o);
        },
        .bug_big, .bug => {
            const k: f32 = if (kind == .bug) 1.05 else 1.7;
            const m = wroot(pos, face, @abs(@sin(ph * 2.2)) * 0.012 * p.run, k, p);
            // Plates ripple as it scuttles; on the blow it rears the front half and slams it down.
            const front = about(m, -0.05, 0.12, 0, @sin(ph * 2.2) * 0.04 * p.run - sw * 0.22, @sin(ph * 2.2) * 0.04 * p.run, 0);
            const rear = about(m, -0.05, 0.12, 0, -@sin(ph * 2.2 + 1) * 0.05 * p.run + sw * 0.08, 0, @sin(ph * 1.1) * 0.08 * p.run);
            const head = about(front, 0.52, 0.24, 0, -sw * 0.3 + @sin(p.time * 2.3) * 0.04, 0, @sin(p.time * 0.8) * 0.15);
            b.draw(.beetle, &.{ front, head, rear }, o);
        },
        .blue_buff, .baron => drawGolem(b, if (kind == .baron) 1.90 else 1.15, pos, face, p, o),
        else => unreachable,
    }
}

fn drawGolem(b: Builder, scale: f32, pos: Vec2, face: f32, p: Pose, o: Builder.Look) void {
    const sw = p.swing();
    const m = wroot(pos, face, @abs(@sin(p.phase * 0.8)) * 0.05 * p.run, scale, p);
    const sway = @sin(p.phase * 0.8) * p.run;
    const body = about(m, -0.1, 0.8, 0, -0.08 * p.run + sw * 0.10 + @sin(p.time * 1.1) * 0.02, sway * 0.06, sway * 0.10);
    const head = about(body, 0.45, 1.5, 0, sw * 0.15, 0, @sin(p.time * 0.4) * 0.12);
    const raise = if (sw < 0) -sw * 1.9 else -sw * 0.35;
    const arm_r = about(body, 0.10, 1.62, 0.66, sway * 0.35 + raise, 0, 0);
    const arm_l = about(body, 0.10, 1.62, -0.60, -sway * 0.35 + (if (sw < 0) -sw * 0.3 else 0), 0, 0);
    const legs = [2]Mat4{ about(m, -0.25, 0.7, 0.34, -sway * 0.45, 0, 0), about(m, -0.25, 0.7, -0.34, sway * 0.45, 0, 0) };
    b.draw(.golem, &.{ body, head, arm_r, arm_l, legs[0], legs[1] }, o);
}

pub const PetBody = enum { melee, ranged, beetle, wolf, hen, turret, apex_turret, golem, jack_box, critter, dragon };

/// Custom summon/pet renderer sharing sculpted meshes with custom palette color, scale, and glow.
pub fn pet(b: Builder, body: PetBody, col: [3]f32, scale: f32, glow: f32, pos: Vec2, face: f32, p: Pose) void {
    const sw = p.swing();
    const ph = p.phase;
    const o: Builder.Look = .{ .team = col, .tint_override = p.tint_col != null, .tint_alpha = p.tint_alpha, .rim_k = p.rim_k, .hit = p.hit, .frozen = p.frozen, .stasis = p.stasis, .petrify = p.petrify, .glow = glow + p.windup * 0.4, .hue = p.rim_col orelse col, .crack = std.math.clamp(p.dead, 0, 1) };
    switch (body) {
        .dragon => {
            const lift = 0.25 + @sin(p.time * 4.5) * 0.08 + (if (p.dash) @as(f32, 0.35) else 0);
            const m = root(pos, face, lift, scale, p);
            const flap = -0.22 + @sin(p.time * (if (p.dash) @as(f32, 11.0) else 5.5)) * (if (p.dash) @as(f32, 0.52) else 0.28);
            const bm = about(m, 0, 0.72, 0, -0.10 * p.run - sw * 0.22, 0, @sin(ph) * 0.08 * p.run);
            b.draw(.dragon, &.{ bm, about(bm, 0.72, 0.96, 0, -sw * 0.45, 0, @sin(p.time * 1.4) * 0.14), about(bm, 0.12, 0.95, 0.26, 0, flap, 0), about(bm, 0.12, 0.95, -0.26, 0, -flap, 0), about(bm, -0.75, 0.62, 0, 0, 0, @sin(p.time * 3.8) * 0.24) }, o);
        },
        .critter => {
            const hop = @abs(@sin(ph * 2.4 + p.time * 4.5)) * (0.08 + 0.14 * p.run);
            b.draw(.critter, &.{root(pos, face, hop, scale, p)}, .{ .team = col, .tint_override = true, .hit = p.hit, .glow = glow });
        },
        .jack_box => {
            const hop = @abs(@sin(p.time * 6.5)) * 0.14;
            b.draw(.jack_box, &.{xf(root(pos, face, hop, scale, p), if (p.strike > 0) -p.strike * 0.1 else 0, 0, 0)}, o);
        },
        .beetle => {
            const m = wroot(pos, face, @abs(@sin(ph * 2.2)) * 0.015 * p.run, scale, p);
            const front = about(m, -0.05, 0.12, 0, @sin(ph * 2.2) * 0.05 * p.run - sw * 0.22, @sin(ph * 2.2) * 0.05 * p.run, 0);
            const rear = about(m, -0.05, 0.12, 0, -@sin(ph * 2.2 + 1) * 0.06 * p.run + sw * 0.08, 0, @sin(ph * 1.1) * 0.09 * p.run);
            const head = about(front, 0.52, 0.24, 0, -sw * 0.35 + @sin(p.time * 2.6) * 0.05, 0, @sin(p.time * 0.9) * 0.16);
            b.draw(.beetle, &.{ front, head, rear }, o);
        },
        .wolf => quad(b, .{ .asset = .wolf, .k = scale, .fore = .{ 0.27, 0.56 }, .hind = .{ -0.30, 0.56 }, .z = 0.13, .neck = .{ 0.48, 0.76 }, .stride = 0.75, .bob = 0.05, .bite = 0.45, .lunge = 0.22 }, pos, face, p, o),
        .hen => {
            const hop = @abs(@sin(ph * 1.6)) * 0.08 * p.run;
            const m = wroot(pos, face, hop, scale, p);
            const body_m = about(m, 0, 0.3, 0, -0.10 * p.run - sw * 0.25, @sin(ph * 1.6) * 0.10 * p.run, @sin(ph * 1.6) * 0.18 * p.run);
            const head = about(body_m, 0.08, 0.46, 0, -sw * 0.8 + @sin(p.time * 3.1) * 0.05, 0, @sin(p.time * 1.3 + pos.x) * 0.3);
            const legs = [2]Mat4{ about(m, 0.02, 0.15, 0.1, @sin(ph * 1.6) * 0.7 * p.run, 0, 0), about(m, 0.02, 0.15, -0.1, -@sin(ph * 1.6) * 0.7 * p.run, 0, 0) };
            b.draw(.chick, &.{ body_m, head, legs[0], legs[1] }, o);
        },
        .golem => drawGolem(b, scale, pos, face, p, o),
        .turret, .apex_turret => {
            const recoil = if (p.strike > 0) p.strike * p.strike * 0.12 else 0;
            b.draw(if (body == .apex_turret) .apex_turret else .turret, &.{xf(root(pos, face, 0, scale, p), -recoil, 0, 0)}, o);
        },
        .melee, .ranged => {
            const phm = ph * 1.3;
            const m = root(pos, face, @abs(@sin(phm)) * 0.07 * p.run, scale, p);
            const body_m = about(m, 0, 0.3, 0, -0.12 * p.run - sw * 0.22, @sin(phm) * 0.10 * p.run, @sin(phm) * 0.2 * p.run + sw * 0.35);
            const head = about(body_m, 0, 0.78, 0, 0.08 * p.run + @sin(p.time * 2) * 0.02, -@sin(phm) * 0.08 * p.run, @sin(p.time * 0.7) * 0.15);
            const armr = if (body == .melee) (if (sw < 0) mix(0.35, 2.2, -sw) else mix(0.35, -0.5, sw)) else (if (sw < 0) mix(0.1, -0.5, -sw) else mix(0.1, 1.0, sw));
            b.draw(if (body == .melee) .melee else .ranged, &.{ body_m, head, about(body_m, 0, 0.66, 0.30, armr - @sin(phm) * 0.35 * p.run, 0.08, 0), about(body_m, 0, 0.66, -0.30, 0.1 + @sin(phm) * 0.35 * p.run, -0.08, 0), about(m, 0, 0.34, 0.13, @sin(phm) * 0.75 * p.run, 0, 0), about(m, 0, 0.34, -0.13, -@sin(phm) * 0.75 * p.run, 0, 0) }, o);
        },
    }
}
