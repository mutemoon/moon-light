//! `.zon` beats: cast / release / area / on-hit lists turned into Vfx calls, with delayed beats queued.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const hero_anim = @import("hero_anim.zig");
const style = @import("style.zig");
const vfx = @import("vfx.zig");
const zon = @import("vfx_zon.zig");
const kit = @import("vfx_zon_kit.zig");

const data = game.data;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Game = game.Game;
const Vfx = vfx.Vfx;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const toM: f32 = 1.0 / game.map.unit_per_m;
const BeatCtx = kit.BeatCtx;
const ensureMgr = kit.ensureMgr;
const heroPrimary = kit.heroPrimary;
const ringAngle = kit.ringAngle;
const ringRadius = kit.ringRadius;

fn hasNativeDelay(what: zon.BeatKind) bool {
    return switch (what) {
        .shell, .stamp, .tiles => true,
        else => false,
    };
}

fn execBeat(s: *const zon.Slot, v: *Vfx, g: *Game, b: zon.BeatDef, c: BeatCtx) void {
    if (b.when_variant) |wv| if (wv != c.variant) return;
    const e = c.e;
    if (b.when_target_buff) |bk| {
        if (e.isNone()) return;
        const bf = g.w.get(e, .buffs) orelse return;
        if (!bf.has(bk)) return;
    }
    const dir = c.dir;
    const sim_r = c.sim_r;
    const pal: kit.Pal = .{ .hue = c.hue, .accent = zon.palRgb(s.def.accent), .team = c.team_col };
    const col = k3(pal.pick(b.col, b.pal), b.k);
    const col2 = pal.second(b.col, b.col2, b.pal2, col);
    const radius = @max(0.15, b.r + @min(sim_r, 8.5) * b.r_mul);
    const height = b.h + @min(c.sim_range, 16.0) * b.h_mul;
    const dur = @max(0.06, b.dur + c.sim_dur * b.dur_mul);
    const aim = dir + b.rot_rel;
    const w = kit.slotPoint(v, b.pt, c.p, if (b.what == .beam_fx) aim else dir, e, b.fwd, b.up, b.right);
    const g2: Vec2 = .{ .x = w.x, .y = -w.z };
    const tex_opt = zon.resolveTex(s, b.tex, b.flow, b.erode, b.toon, b.mask, b.scroll, b.mscale, b.distort);
    if (b.shake > 0) v.shake = @max(v.shake, b.shake);
    if (b.what != .afterimage and b.after_count > 0 and !e.isNone()) kit.spawnAfterimage(v, g, e, col, dur);
    switch (b.what) {
        .shell => if (tex_opt) |tx| {
            const radial = b.radial and b.count > 1;
            const cnt: usize = if (radial) @min(b.count, 16) else 1;
            const rr = ringRadius(b.ring_r, b.ring_r_mul, sim_r, radius);
            for (0..cnt) |ri| {
                const ang = if (radial) ringAngle(aim, ri, cnt) else aim;
                v.shell(.{
                    .kind = b.shell_kind,
                    .c = if (radial) w.add(.init(@cos(ang) * rr, 0, -@sin(ang) * rr)) else w,
                    .r = radius,
                    .h = height,
                    .dir = ang,
                    .half = b.half,
                    .tilt = b.tilt,
                    .roll = b.roll,
                    .delay = b.at,
                    .dur = dur,
                    .col = col,
                    .col2 = col2,
                    .a = b.a,
                    .tex = tx,
                    .ramp = zon.pickRamp(b.ramp orelse .bloom),
                    .s0 = b.s0,
                    .spin = b.spin,
                    .wrap = b.wrap,
                    .rim = b.rim,
                    .ink = b.ink,
                    .dark_core = b.dark_core,
                    .seed = v.rnd(),
                });
            }
        },
        .stamp => {
            const cnt: usize = if (b.radial and b.count > 1) @min(b.count, 16) else 1;
            const rr = ringRadius(b.ring_r, b.ring_r_mul, sim_r, radius);
            for (0..cnt) |ri| {
                const ang = if (cnt > 1) ringAngle(aim, ri, cnt) else aim;
                var mk: vfx.Mark = .{
                    .p = if (cnt > 1) g2.add(Vec2.fromAngle(ang).mul(rr)) else g2,
                    .r = radius,
                    .ry = if (b.h > 0.01 and b.h != 1.0) b.h else radius,
                    .rot = ang,
                    .delay = b.at,
                    .dur = dur,
                    .col = col,
                    .col2 = col2,
                    .a = b.a,
                    .kind = b.dk orelse .shock,
                    .param = if (b.half != 1.2) b.half else b.spin,
                    .height = b.height,
                    .add = b.add,
                    .grow = b.grow,
                    .ramp = zon.pickRamp(b.ramp orelse .mark),
                };
                if (tex_opt) |tx| textured(&mk, tx, b.spin);
                v.mark(mk);
            }
        },
        .sprite => if (tex_opt) |tx| v.emit(.{
            .kind = .glow,
            .n = 1,
            .p = w,
            .life = .{ dur, dur },
            .s0 = b.s0 * radius * 0.65,
            .s1 = (b.s1 orelse 0.95) * radius,
            .col = col,
            .col2 = col2,
            .alpha = b.a,
            .add = b.add,
            .spin = b.spin,
            .over = b.over,
            .tex = tx,
            .ramp = zon.pickRamp(b.ramp orelse .bloom),
        }),
        .emit => {
            const smoke = b.pk == .smoke;
            const es0 = @min(b.s0, 0.55);
            const stretch: f32 = if (b.stretch > 0.12) @min(b.stretch * 0.045, 0.09) else if (b.stretch > 0) b.stretch else if (tex_opt == null and b.pk == .spark) 0.035 else 0;
            var eo: vfx.Emit = .{
                .kind = b.pk,
                .n = 1,
                .p = w,
                .flat = b.flat,
                .speed = b.speed,
                .spread = b.spread,
                .up = b.up_vel,
                .grav = b.grav,
                .drag = if (b.drag > 0) b.drag else if (smoke) 2.4 else 1.8,
                .life = b.life,
                .s0 = es0,
                .s1 = if (b.s1) |s1| @min(s1, 0.95) else if (smoke) es0 * 2.1 else es0 * 0.25,
                .col = col,
                .col2 = col2,
                .alpha = b.a,
                .add = b.add,
                .stretch = stretch,
                .spin = b.spin,
                .over = b.over,
                .tex = tex_opt,
                .ramp = if (b.ramp) |rk| zon.pickRamp(rk) else if (smoke) &vfx.ramp.smoke else &vfx.ramp.ember,
            };
            if (b.radial) {
                // One particle per spoke, flung outward (or inward with a swirl).
                const cnt = @max(b.count, 1);
                const rr = ringRadius(b.ring_r, b.ring_r_mul, sim_r, b.jitter);
                eo.spread = @min(b.spread, 0.35);
                for (0..cnt) |ri| {
                    const ang = ringAngle(aim, ri, cnt);
                    const d_raw = if (b.inward) dir3(ang + std.math.pi).add(dir3(ang + std.math.pi * 0.5).mul(b.swirl_tan)) else dir3(ang);
                    const dl = d_raw.len();
                    eo.p = w.add(.init(@cos(ang) * rr, 0, -@sin(ang) * rr));
                    eo.dir = if (dl > 0.01) d_raw.mul(1.0 / dl) else dir3(ang);
                    v.emit(eo);
                }
            } else {
                const f2 = Vec2.fromAngle(aim);
                eo.n = b.count;
                eo.jitter = b.jitter * @min(radius, 1.8);
                eo.dir = .init(f2.x, 0.35, -f2.y);
                v.emit(eo);
            }
        },
        .flash => v.flash(w, radius, col, dur),
        .shock => v.shock(g2, radius, dur, col),
        .light => v.light(w, k3(col, 2.2), radius, dur),
        .fissure => v.fissure(g2, aim, radius, b.h * 0.2, dur, col),
        .afterimage => if (!e.isNone()) {
            const wtex = if (b.wake_tex.len > 0) kit.plainTex(s, b.wake_tex, 0.6, 0.3, b.toon) else null;
            const ph: kit.Phantom = .{ .wake_tex = wtex, .hold_strip_a = b.hold_strip_a, .tint_override = b.dark_tint, .wake_ink = b.wake_ink or b.dark_tint or b.ink };
            if (b.radial and b.after_count > 1) {
                // A ring of copies that all converge on the centre.
                const cnt: usize = @min(b.after_count, 8);
                const rr = ringRadius(b.ring_r, b.ring_r_mul, sim_r, @max(radius, 3.0));
                for (0..cnt) |ri| {
                    const ang = ringAngle(aim, ri, cnt);
                    var o = ph;
                    o.pos = g2.add(Vec2.fromAngle(ang).mul(rr));
                    o.dest = g2;
                    o.face = ang + std.math.pi;
                    o.inward_dash = true;
                    kit.spawnPhantom(v, g, e, col, dur, o);
                }
            } else if (b.to_dest and b.after_count > 1) {
                // Copies strung along the path to the destination.
                const cnt: usize = @min(b.after_count, 8);
                const hp = if (g.w.get(e, .pos)) |ps| ps.p.mul(toM) else c.p;
                const dest2 = if (b.fwd > 0.01 or g2.dist(hp) > 0.3) g2 else hp.add(Vec2.fromAngle(aim).mul(@max(radius, c.sim_range)));
                for (0..cnt) |ri| {
                    const frac = @as(f32, @floatFromInt(ri + 1)) / @as(f32, @floatFromInt(cnt));
                    var o = ph;
                    o.pos = hp.lerp(dest2, frac);
                    o.dest = o.pos;
                    o.face = aim;
                    kit.spawnPhantom(v, g, e, col, dur, o);
                }
            } else if (b.hold_dur > 0 or b.return_dur > 0) {
                var o = ph;
                o.hold_dur = b.hold_dur;
                o.return_dur = b.return_dur;
                o.return_only_wake = b.return_only_wake;
                kit.spawnPhantom(v, g, e, col, b.hold_dur + b.return_dur, o);
            } else {
                for (0..@max(b.after_count, 1)) |_| kit.spawnPhantom(v, g, e, col, dur, .{ .tint_override = ph.tint_override, .wake_ink = ph.wake_ink });
            }
        },
        .arc => v.mark(.{
            .p = g2,
            .r = radius,
            .ry = 0,
            .dur = dur,
            .col = col,
            .col2 = col2,
            .a = b.a,
            .kind = .arc,
            .rot = aim,
            .param = b.half,
            .height = b.height,
            .add = b.add,
            .grow = b.grow,
            .ramp = zon.pickRamp(b.ramp orelse .strike),
        }),
        .sweep => if (tex_opt) |tx| {
            var mk: vfx.Mark = .{
                .p = g2,
                .r = radius,
                .ry = radius,
                .rot = aim - std.math.pi * 0.5,
                .dur = dur,
                .col = col,
                .col2 = col2,
                .a = b.a,
                .kind = .scorch,
                .height = b.height,
                .add = b.add,
                .grow = b.grow,
                .ramp = zon.pickRamp(b.ramp orelse .strike),
            };
            textured(&mk, tx, b.spin);
            v.mark(mk);
        },
        .splinter => v.splinter(w, dir3(aim), radius, @max(height * 0.25, 0.14), col, dur, b.pk),
        .bolt => if (tex_opt) |tx| v.bolt(w, dir3(aim), @max(b.speed[1], 6.0), radius, @max(height * 0.35, 0.22), tx, dur, col),
        .shards => v.shards(g2, radius, b.count, col, @max(b.speed[1], 4.0), @max(b.s0, 0.14)),
        .teeth => v.teeth(g2, radius, b.count, col, @max(b.s0, 0.18), dur, b.tilt),
        .tiles => v.tiles(g2, radius, aim, b.half, b.count, col, @max(b.s0, 0.18), dur, b.at),
        .recall => v.recall(g2, radius, b.count, col, @max(b.s0, 0.15)),
        .halo => v.halo(w, radius, col, dur),
        .dial => v.dial(g2, radius, dur, col, b.half),
        .ripple => v.ripple(g2, radius, dur, col, if (b.spin == 0) 1.0 else b.spin),
        .seam => v.seam(g2, radius, dur, col),
        .mist => v.mist(g2, radius, b.count, @max(b.speed[1], 2.5)),
        .flecks => v.flecks(w, dir3(aim), b.count, col, @max(b.speed[1], 5.0)),
        .motes => v.motes(w, b.count, radius, col, @max(b.up_vel, 2.0)),
        .beam_fx => if (tex_opt) |tx| {
            const raw_len = if (b.h_mul > 0) (if (sim_r > 1.5) sim_r else c.sim_range) * b.h_mul else 0;
            const beam_len = @max(b.h + raw_len, 1.0);
            kit.beams.push(.{
                .origin = w,
                .dir = aim,
                .len = beam_len,
                .r = radius,
                .t = 0,
                .dur = dur,
                .tex = tx,
                .col_mid = col,
                .col_cool = col2,
                .seed = v.rnd() * 10.0,
                .ink = b.ink,
                .dark_core = b.dark_core,
                .ground_strip = b.ground_strip,
                .no_white_core = b.no_white_core,
            });
            if (b.count > 0) {
                const fwd3 = dir3(aim);
                const cnt: usize = @min(b.count, 8);
                const star_tx = if (s.def.hit.tex.len > 0) (kit.plainTex(s, s.def.hit.tex, 0, 0.45, true) orelse tx) else tx;
                for (0..cnt) |ni| {
                    const frac = if (cnt == 1) 0.5 else 0.15 + 0.75 * (@as(f32, @floatFromInt(ni)) / @as(f32, @floatFromInt(cnt - 1)));
                    const np = w.add(fwd3.mul(beam_len * frac));
                    v.sprite(np, star_tx, 0.55, 1.35, 0.22, k3(style.moon, 1.35), 0.92, @as(f32, @floatFromInt(ni)) * 0.7);
                    v.emit(.{
                        .kind = .spark,
                        .n = 4,
                        .p = np,
                        .jitter = 0.25,
                        .dir = fwd3,
                        .speed = .{ 2.0, 5.2 },
                        .spread = 1.4,
                        .up = 0.8,
                        .grav = 3.5,
                        .drag = 2.0,
                        .life = .{ 0.16, 0.30 },
                        .s0 = 0.20,
                        .s1 = 0.06,
                        .col = k3(style.moon, 1.25),
                        .col2 = col,
                        .alpha = 0.88,
                        .tex = tx,
                        .ramp = &vfx.ramp.strike,
                    });
                }
            }
        },
        .erupt_prop => if (b.prop_asset) |pa| {
            const tinted = b.pal != null or b.dark_tint or b.pal2 != null;
            const pcol = if (b.dark_tint and b.pal == null) style.ink else col;
            const wtx = if (b.wake_tex.len > 0) zon.resolveTex(s, b.wake_tex, 0.4, 0, b.toon, "", .{ 1.0, 0.2 }, 1.2, false) else tex_opt;
            if (b.formation_v) {
                const cnt: usize = @min(@max(b.count, 4), 6);
                const ang = aim;
                const fwd = Vec2.fromAngle(ang);
                const perp = Vec2.init(-fwd.y, fwd.x);
                const dist = @max(height, 6.0);
                const pf = if (b.prop_fade > 0.01) b.prop_fade else 0.42;
                for (0..cnt) |ri| {
                    if (kit.prop_anims.full()) break;
                    const side: f32 = if ((ri & 1) == 0) 1.0 else -1.0;
                    const rk = @as(f32, @floatFromInt(ri / 2 + 1));
                    const sp = g2.sub(fwd.mul(0.85 * rk)).add(perp.mul(side * 1.35 * rk));
                    kit.prop_anims.push(.{
                        .asset = pa,
                        .start_p = sp,
                        .end_p = sp.add(fwd.mul(dist)),
                        .face = ang,
                        .scale = b.prop_scale,
                        .max_h = height,
                        .col = pcol,
                        .tinted = tinted,
                        .t = 0,
                        .dur = dur,
                        .fade = pf,
                        .glow = b.prop_glow,
                        .wake_tex = wtx,
                        .wake_ink = b.wake_ink,
                    });
                }
            } else {
                kit.prop_anims.push(.{
                    .asset = pa,
                    .start_p = g2,
                    .end_p = g2,
                    .face = aim,
                    .scale = b.prop_scale,
                    .max_h = height,
                    .col = pcol,
                    .tinted = tinted,
                    .t = 0,
                    .dur = dur,
                    .fall_from_y = b.fall_from_y,
                    .linger_dur = b.linger_dur,
                    .pitch0 = b.pitch0,
                    .pitch1 = b.pitch1,
                    .fade = b.prop_fade,
                    .glow = b.prop_glow,
                    .wake_tex = wtx,
                    .wake_ink = b.wake_ink,
                });
            }
        },
    }
}

/// Turns an analytic ground mark into a textured scorch; `param` then turns the texture over its life.
fn textured(mk: *vfx.Mark, tx: vfx.Tex, param: f32) void {
    mk.kind = .scorch;
    mk.param = param;
    mk.tex = tx.layer + 1;
    mk.tex2 = tx.pack2();
}

pub fn stepPending(v: *Vfx, g: *Game, dt: f32) void {
    const m = ensureMgr() orelse return;
    var i: usize = 0;
    while (i < kit.pending.n) {
        const pb = &kit.pending.items[i];
        pb.delay -= dt;
        if (pb.delay > 0) {
            i += 1;
            continue;
        }
        const item = pb.*;
        kit.pending.swapRemove(i);
        const s = m.ensureLoaded(item.kind) orelse continue;
        if (s.mtime != item.mtime) continue;
        var b = item.beat;
        b.at = 0;
        execBeat(s, v, g, b, item.ctx);
    }
}

/// Plays `beats` now, queueing those with `at > 0` unless the primitive delays itself.
fn playBeats(kind: data.HeroKind, s: *const zon.Slot, v: *Vfx, g: *Game, beats: []const zon.BeatDef, c: BeatCtx) void {
    for (beats) |b| {
        if (b.when_variant) |wv| if (wv != c.variant) continue;
        if (b.at > 0.001 and !hasNativeDelay(b.what)) {
            kit.pending.push(.{ .kind = kind, .mtime = s.mtime, .beat = b, .ctx = c, .delay = b.at });
        } else execBeat(s, v, g, b, c);
    }
}

/// The context for an ability event `c` (cast, release or area) fired by `c.src`.
fn abilityCtx(g: *Game, s: *const zon.Slot, kind: data.HeroKind, c: anytype, radius: f32, sim_dur: f32, variant: u8) BeatCtx {
    return .{
        .e = c.src,
        .p = c.p.mul(toM),
        .dir = c.dir,
        .sim_r = radius * toM,
        .sim_range = c.a.range * toM,
        .sim_dur = sim_dur,
        .hue = heroPrimary(s, kind),
        .team_col = kit.teamColor(g, c.src),
        .variant = variant,
    };
}

pub fn cast(v: *Vfx, g: *Game, kind: data.HeroKind, c: anytype) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    const clip = hero_anim.castClip(kind, c.slot);
    const rate = hero_anim.clipRateFor(clip, c.a.windup);
    v.anims.get(c.src).playTimed(clip, rate);
    var sq = g.w.query(&.{ .summon, .unit });
    while (sq.next()) |sr| {
        if (sr.get(.unit).alive and sr.get(.summon).kind == .clone and sr.get(.summon).owner.eql(c.src)) {
            v.anims.get(sr.e).playTimed(clip, rate);
        }
    }
    if (c.slot >= 4) return true;
    playBeats(kind, s, v, g, s.def.skills[c.slot].cast, abilityCtx(g, s, kind, c, c.a.radius, c.a.windup, c.variant));
    return true;
}

pub fn release(v: *Vfx, g: *Game, kind: data.HeroKind, c: anytype) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    if (c.slot >= 4) return true;
    playBeats(kind, s, v, g, s.def.skills[c.slot].release, abilityCtx(g, s, kind, c, c.a.radius, 0.35, c.variant));
    return true;
}

pub fn area(v: *Vfx, g: *Game, kind: data.HeroKind, a: anytype) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    const hit = kit.matchAbility(data.hero(kind), a.a.name);
    const eff_var: u8 = if (a.variant > 0) a.variant else if (hit.is_alt) 1 else 0;
    playBeats(kind, s, v, g, s.def.skills[hit.slot].area, abilityCtx(g, s, kind, a, a.radius, 0.35, eff_var));
    return true;
}

/// The first ability in `list` with hit style `hs` whose skill has on-hit beats.
fn onHitSlot(s: *const zon.Slot, list: [4]data.Ability, hs: data.Style) ?usize {
    for (list, 0..) |ab, idx| if (ab.style == hs and s.def.skills[idx].on_hit.len > 0) return idx;
    return null;
}

pub fn onHit(v: *Vfx, g: *Game, kind: data.HeroKind, dst: game.Entity, hit: Vec3, p: Vec2, push: f32, size: f32, crit: bool, basic: bool, hit_style: ?data.Style, variant: u8) bool {
    const m = ensureMgr() orelse return false;
    const s = m.ensureLoaded(kind) orelse return false;
    const hue = heroPrimary(s, kind);
    const accent = zon.palRgb(s.def.accent);
    const col = k3(zon.pickCol(s.def.hit.col, hue, accent, hue), s.def.hit.k);
    const big = (if (crit) @as(f32, 1.45) else 1.0) * s.def.hit.scale;
    if (basic) {
        if (kit.plainTex(s, s.def.hit.slash_tex, 0, 0.5, s.def.hit.toon)) |tx| {
            v.sprite(hit, tx, 0.65 * size * big, 1.35 * size * big, 0.16, k3(col, 1.15), 0.9, (v.rnd() - 0.5) * 2.2);
        }
    }
    if (kit.plainTex(s, s.def.hit.tex, 0, 0.55, s.def.hit.toon)) |tx| {
        v.sprite(hit, tx, 0.50 * size * big, 1.25 * size * big, 0.18, k3(col, 1.2), 0.95, 0.35);
    }
    if (basic) return true;
    // On-hit beats play on the unit hit; the hit colour stands in for the team colour.
    var c: BeatCtx = .{ .e = dst, .p = p, .dir = push, .sim_r = size, .sim_range = 1.0, .sim_dur = 0.35, .hue = hue, .team_col = col, .variant = variant };
    const slot: ?usize = if (hit_style) |hs| blk: {
        const d = data.hero(kind);
        if (onHitSlot(s, d.abilities, hs)) |i| break :blk i;
        if (d.alt_abilities) |alts| if (onHitSlot(s, alts, hs)) |i| {
            if (variant == 0) c.variant = 1;
            break :blk i;
        };
        break :blk null;
    } else null;
    if (slot) |i| {
        playBeats(kind, s, v, g, s.def.skills[i].on_hit, c);
    } else for (&s.def.skills) |*sk| if (sk.on_hit.len > 0) {
        playBeats(kind, s, v, g, sk.on_hit, c);
        break;
    };
    return true;
}
