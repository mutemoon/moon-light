const k = @import("vfx_zon_kit.zig");
const hero_anim = @import("hero_anim.zig");

fn execBeat(s: *const k.zon.Slot, v: *k.Vfx, g: *k.Game, b: k.zon.BeatDef, c: k.BeatCtx) void {
    if (b.when_variant) |wv| if (wv != c.variant) return;
    if (b.when_target_buff) |bk| if (c.e.isNone() or !(g.w.get(c.e, .buffs) orelse return).has(bk)) return;
    const pal: k.Pal = .{ .hue = c.hue, .accent = k.zon.palRgb(s.def.accent), .team = c.team_col };
    const col = k.k3(pal.pick(b.col, b.pal), b.k);
    const col2 = pal.second(b.col, b.col2, b.pal2, col);
    const radius = @max(0.15, b.r + @min(c.sim_r, 8.5) * b.r_mul);
    const height = b.h + @min(c.sim_range, 16.0) * b.h_mul;
    const dur = @max(0.06, b.dur + c.sim_dur * b.dur_mul);
    const aim = c.dir + b.rot_rel;
    const w = k.slotPoint(v, b.pt, c.p, if (b.what == .beam_fx) aim else c.dir, c.e, b.fwd, b.up, b.right);
    const g2: k.Vec2 = .{ .x = w.x, .y = -w.z };
    const tex_opt = k.zon.resolveTex(s, b.tex, b.flow, b.erode, b.toon, b.mask, b.scroll, b.mscale, b.distort);
    if (b.shake > 0) v.shake = @max(v.shake, b.shake);
    if (b.what != .afterimage and b.after_count > 0 and !c.e.isNone()) k.spawnPhantom(v, g, c.e, col, dur, .{});
    switch (b.what) {
        .shell, .stamp => {
            const cnt: usize = if (b.radial and b.count > 1) @min(b.count, 16) else 1;
            const rr = k.ringRadius(b.ring_r, b.ring_r_mul, c.sim_r, radius);
            for (0..cnt) |ri| {
                const ang = if (cnt > 1) k.ringAngle(aim, ri, cnt) else aim;
                if (b.what == .shell) {
                    if (tex_opt) |tx| v.shell(.{ .kind = b.shell_kind, .c = if (cnt > 1) k.polar3(w, ang, rr, 0) else w, .r = radius, .h = height, .dir = ang, .half = b.half, .tilt = b.tilt, .roll = b.roll, .delay = b.at, .dur = dur, .col = col, .col2 = col2, .a = b.a, .tex = tx, .ramp = k.zon.pickRamp(b.ramp orelse .bloom), .s0 = b.s0, .spin = b.spin, .wrap = b.wrap, .rim = b.rim, .ink = b.ink, .dark_core = b.dark_core, .seed = v.rnd() });
                } else v.mark(.{ .p = if (cnt > 1) g2.add(k.Vec2.fromAngle(ang).mul(rr)) else g2, .r = radius, .ry = if (b.h > 0.01 and b.h != 1.0) b.h else radius, .rot = ang, .delay = b.at, .dur = dur, .col = col, .col2 = col2, .a = b.a, .kind = if (tex_opt != null) .scorch else b.dk orelse .disc, .param = if (tex_opt != null) b.spin else if (b.half != 1.2) b.half else b.spin, .height = b.height, .add = b.add, .grow = b.grow, .tex = if (tex_opt) |tx| tx.layer + 1 else 0, .tex2 = k.vfx.txPack2(tex_opt), .ramp = k.zon.pickRamp(b.ramp orelse .mark) });
            }
        },
        .sprite => if (tex_opt) |tx| v.emit(.{ .kind = .glow, .n = 1, .p = w, .life = .{ dur, dur }, .s0 = b.s0 * radius * 0.65, .s1 = (b.s1 orelse 0.95) * radius, .col = col, .col2 = col2, .alpha = b.a, .add = b.add, .spin = b.spin, .over = b.over, .tex = tx, .ramp = k.zon.pickRamp(b.ramp orelse .bloom) }),
        .emit => {
            const smoke = b.pk == .smoke;
            const es0 = @min(b.s0, 0.55);
            var eo: k.vfx.Emit = .{ .kind = b.pk, .n = 1, .p = w, .flat = b.flat, .speed = b.speed, .spread = b.spread, .up = b.up_vel, .grav = b.grav, .drag = if (b.drag > 0) b.drag else if (smoke) 2.4 else 1.8, .life = b.life, .s0 = es0, .s1 = if (b.s1) |s1| @min(s1, 0.95) else if (smoke) es0 * 2.1 else es0 * 0.25, .col = col, .col2 = col2, .alpha = b.a, .add = b.add, .stretch = if (b.stretch > 0.12) @min(b.stretch * 0.045, 0.09) else if (b.stretch > 0) b.stretch else if (tex_opt == null and b.pk == .spark) 0.035 else 0, .spin = b.spin, .over = b.over, .tex = tex_opt, .ramp = if (b.ramp) |rk| k.zon.pickRamp(rk) else if (smoke) &k.vfx.ramp.smoke else &k.vfx.ramp.ember };
            if (b.radial) {
                const cnt = @max(b.count, 1);
                const rr = k.ringRadius(b.ring_r, b.ring_r_mul, c.sim_r, b.jitter);
                eo.spread = @min(b.spread, 0.35);
                for (0..cnt) |ri| {
                    const ang = k.ringAngle(aim, ri, cnt);
                    const d_raw = if (b.inward) k.dir3(ang + k.std.math.pi).add(k.dir3(ang + k.std.math.pi * 0.5).mul(b.swirl_tan)) else k.dir3(ang);
                    eo.p = k.polar3(w, ang, rr, 0);
                    eo.dir = if (d_raw.len() > 0.01) d_raw.mul(1.0 / d_raw.len()) else k.dir3(ang);
                    v.emit(eo);
                }
            } else {
                eo.n = b.count;
                eo.jitter = b.jitter * @min(radius, 1.8);
                eo.dir = .init(@cos(aim), 0.35, -@sin(aim));
                v.emit(eo);
            }
        },
        .flash => v.flash(w, radius, col, dur),
        .shock => v.shock(g2, radius, dur, col),
        .light => v.light(w, k.k3(col, 2.2), radius, dur),
        .fissure => v.fissure(g2, aim, radius, b.h * 0.2, dur, col),
        .afterimage => if (!c.e.isNone()) {
            const wtx = if (b.wake_tex.len > 0) k.plainTex(s, b.wake_tex, 0.6, 0.3, b.toon) else null;
            const wink = b.wake_ink or b.dark_tint or b.ink;
            const cnt: usize = @min(b.after_count, 8);
            if (b.radial and b.after_count > 1) {
                const rr = k.ringRadius(b.ring_r, b.ring_r_mul, c.sim_r, @max(radius, 3.0));
                for (0..cnt) |ri| {
                    const ang = k.ringAngle(aim, ri, cnt);
                    k.spawnPhantom(v, g, c.e, col, dur, .{ .wake_tex = wtx, .hold_strip_a = b.hold_strip_a, .tint_override = b.dark_tint, .wake_ink = wink, .pos = g2.add(k.Vec2.fromAngle(ang).mul(rr)), .dest = g2, .face = ang + k.std.math.pi, .inward_dash = true });
                }
            } else if (b.to_dest and b.after_count > 1) {
                const hp = k.posM(g, c.e, c.p);
                const dest2 = if (b.fwd > 0.01 or g2.dist(hp) > 0.3) g2 else hp.add(k.Vec2.fromAngle(aim).mul(@max(radius, c.sim_range)));
                for (0..cnt) |ri| k.spawnPhantom(v, g, c.e, col, dur, .{ .wake_tex = wtx, .hold_strip_a = b.hold_strip_a, .tint_override = b.dark_tint, .wake_ink = wink, .pos = hp.lerp(dest2, k.stepFrac(ri + 1, cnt)), .dest = hp.lerp(dest2, k.stepFrac(ri + 1, cnt)), .face = aim });
            } else if (b.hold_dur > 0 or b.return_dur > 0)
                k.spawnPhantom(v, g, c.e, col, b.hold_dur + b.return_dur, .{ .wake_tex = wtx, .hold_strip_a = b.hold_strip_a, .tint_override = b.dark_tint, .wake_ink = wink, .hold_dur = b.hold_dur, .return_dur = b.return_dur, .return_only_wake = b.return_only_wake })
            else for (0..@max(b.after_count, 1)) |_| k.spawnPhantom(v, g, c.e, col, dur, .{ .tint_override = b.dark_tint, .wake_ink = wink });
        },
        .arc => v.mark(.{ .p = g2, .r = radius, .ry = 0, .dur = dur, .col = col, .col2 = col2, .a = b.a, .kind = .arc, .rot = aim, .param = b.half, .height = b.height, .add = b.add, .grow = b.grow, .ramp = k.zon.pickRamp(b.ramp orelse .strike) }),
        .sweep => if (tex_opt) |tx| v.mark(.{ .p = g2, .r = radius, .ry = radius, .rot = aim - k.std.math.pi * 0.5, .dur = dur, .col = col, .col2 = col2, .a = b.a, .kind = .scorch, .param = b.spin, .height = b.height, .add = b.add, .grow = b.grow, .tex = tx.layer + 1, .tex2 = tx.pack2(), .ramp = k.zon.pickRamp(b.ramp orelse .strike) }),
        .splinter => v.splinter(w, k.dir3(aim), radius, @max(height * 0.25, 0.14), col, dur, b.pk),
        .bolt => if (tex_opt) |tx| v.bolt(w, k.dir3(aim), @max(b.speed[1], 6.0), radius, @max(height * 0.35, 0.22), tx, dur, col),
        .shards => v.shards(g2, radius, b.count, col, @max(b.speed[1], 4.0), @max(b.s0, 0.14)),
        .teeth => v.teeth(g2, radius, b.count, col, @max(b.s0, 0.18), dur, b.tilt),
        .tiles => v.tiles(g2, radius, aim, b.half, b.count, col, @max(b.s0, 0.18), dur, b.at),
        .recall => v.recall(g2, radius, b.count, col, @max(b.s0, 0.15)),
        .halo => v.halo(w, radius, col, dur),
        .dial => v.dial(g2, radius, dur, col, b.half),
        .ripple => v.ripple(g2, radius, dur, col, if (b.spin == 0) 1.0 else b.spin),
        .seam => v.seam(g2, radius, dur, col),
        .mist => v.mist(g2, radius, b.count, @max(b.speed[1], 2.5)),
        .flecks => v.flecks(w, k.dir3(aim), b.count, col, @max(b.speed[1], 5.0)),
        .motes => v.motes(w, b.count, radius, col, @max(b.up_vel, 2.0)),
        .beam_fx => if (tex_opt) |tx| {
            const beam_len = @max(b.h + (if (b.h_mul > 0) (if (c.sim_r > 1.5) c.sim_r else c.sim_range) * b.h_mul else 0), 1.0);
            k.beams.push(.{ .origin = w, .dir = aim, .len = beam_len, .r = radius, .dur = dur, .tex = tx, .col_mid = col, .col_cool = col2, .seed = v.rnd() * 10.0, .ink = b.ink, .dark_core = b.dark_core, .ground_strip = b.ground_strip, .no_white_core = b.no_white_core });
            if (b.count > 0) {
                const fwd3 = k.dir3(aim);
                const cnt: usize = @min(b.count, 8);
                const star_tx = k.plainOr(s, s.def.hit.tex, 0, 0.45, true, tx).?;
                for (0..cnt) |ni| {
                    const np = w.add(fwd3.mul(beam_len * (if (cnt == 1) 0.5 else 0.15 + 0.75 * k.stepFrac(ni, cnt - 1))));
                    v.sprite(np, star_tx, 0.55, 1.35, 0.22, k.k3(k.style.moon, 1.35), 0.92, @as(f32, @floatFromInt(ni)) * 0.7);
                    v.emit(.{ .kind = .spark, .n = 4, .p = np, .jitter = 0.25, .dir = fwd3, .speed = .{ 2.0, 5.2 }, .spread = 1.4, .up = 0.8, .grav = 3.5, .drag = 2.0, .life = .{ 0.16, 0.30 }, .s0 = 0.20, .s1 = 0.06, .col = k.k3(k.style.moon, 1.25), .col2 = col, .alpha = 0.88, .tex = tx, .ramp = &k.vfx.ramp.strike });
                }
            }
        },
        .erupt_prop => if (b.prop_asset) |pa| {
            const tinted = b.pal != null or b.dark_tint or b.pal2 != null;
            const pcol = if (b.dark_tint and b.pal == null) k.style.ink else col;
            const wtx = if (b.wake_tex.len > 0) k.zon.resolveTex(s, b.wake_tex, 0.4, 0, b.toon, "", .{ 1.0, 0.2 }, 1.2, false) else tex_opt;
            if (b.formation_v) {
                const fwd = k.Vec2.fromAngle(aim);
                const perp = k.Vec2.init(-fwd.y, fwd.x);
                for (0..@min(@max(b.count, 4), 6)) |ri| {
                    if (k.prop_anims.full()) break;
                    const rk: f32 = @floatFromInt(ri / 2 + 1);
                    const sp = g2.sub(fwd.mul(0.85 * rk)).add(perp.mul((if ((ri & 1) == 0) @as(f32, 1.0) else -1.0) * 1.35 * rk));
                    k.prop_anims.push(.{ .asset = pa, .start_p = sp, .end_p = sp.add(fwd.mul(@max(height, 6.0))), .face = aim, .scale = b.prop_scale, .max_h = height, .col = pcol, .tinted = tinted, .dur = dur, .fade = if (b.prop_fade > 0.01) b.prop_fade else 0.42, .glow = b.prop_glow, .wake_tex = wtx, .wake_ink = b.wake_ink });
                }
            } else k.prop_anims.push(.{ .asset = pa, .start_p = g2, .end_p = g2, .face = aim, .scale = b.prop_scale, .max_h = height, .col = pcol, .tinted = tinted, .dur = dur, .fall_from_y = b.fall_from_y, .linger_dur = b.linger_dur, .pitch0 = b.pitch0, .pitch1 = b.pitch1, .fade = b.prop_fade, .glow = b.prop_glow, .wake_tex = wtx, .wake_ink = b.wake_ink });
        },
    }
}
pub fn stepPending(v: *k.Vfx, g: *k.Game, dt: f32) void {
    if (k.g_mgr == null) return;
    k.pending.step(.{ .v = v, .g = g, .dt = dt }, struct {
        fn f(cx: anytype, pb: anytype) bool {
            if (k.vfx.delayed(&pb.delay, cx.dt)) return true;
            if (k.slot(pb.kind)) |s| if (s.mtime == pb.mtime) {
                var b = pb.beat;
                b.at = 0;
                execBeat(s, cx.v, cx.g, b, pb.ctx);
            };
            return false;
        }
    }.f);
}
fn playBeats(kind: k.data.HeroKind, s: *const k.zon.Slot, v: *k.Vfx, g: *k.Game, beats: []const k.zon.BeatDef, c: k.BeatCtx) void {
    for (beats) |b| if (b.when_variant == null or b.when_variant.? == c.variant) if (b.at > 0.001 and !(b.what == .shell or b.what == .stamp or b.what == .tiles)) k.pending.push(.{ .kind = kind, .mtime = s.mtime, .beat = b, .ctx = c, .delay = b.at }) else execBeat(s, v, g, b, c);
}
fn abilityCtx(g: *k.Game, s: *const k.zon.Slot, kind: k.data.HeroKind, c: anytype, radius: f32, sim_dur: f32, variant: u8) k.BeatCtx {
    return .{ .e = c.src, .p = c.p.mul(k.toM), .dir = c.dir, .sim_r = radius * k.toM, .sim_range = c.a.range * k.toM, .sim_dur = sim_dur, .hue = k.heroPrimary(s, kind), .team_col = k.state.color(@intCast(k.unitTeam(g, c.src))), .variant = variant };
}
pub fn cast(v: *k.Vfx, g: *k.Game, kind: k.data.HeroKind, c: anytype) bool {
    const s = k.slot(kind) orelse return false;
    const clip = hero_anim.castClip(kind, c.slot);
    const rate = hero_anim.clipRateFor(clip, c.a.windup);
    v.anims.get(c.src).playTimed(clip, rate);
    var sq = g.w.query(&.{ .summon, .unit });
    while (sq.next()) |sr| if (sr.get(.unit).alive and sr.get(.summon).kind == .clone and sr.get(.summon).owner.eql(c.src)) v.anims.get(sr.e).playTimed(clip, rate);
    if (c.slot < 4) playBeats(kind, s, v, g, s.def.skills[c.slot].cast, abilityCtx(g, s, kind, c, c.a.radius, c.a.windup, c.variant));
    return true;
}
pub fn release(v: *k.Vfx, g: *k.Game, kind: k.data.HeroKind, c: anytype) bool {
    const s = k.slot(kind) orelse return false;
    if (c.slot < 4) playBeats(kind, s, v, g, s.def.skills[c.slot].release, abilityCtx(g, s, kind, c, c.a.radius, 0.35, c.variant));
    return true;
}
pub fn area(v: *k.Vfx, g: *k.Game, kind: k.data.HeroKind, a: anytype) bool {
    const s = k.slot(kind) orelse return false;
    const hit = k.matchAbility(k.data.hero(kind), a.a.name);
    playBeats(kind, s, v, g, s.def.skills[hit.slot].area, abilityCtx(g, s, kind, a, a.radius, 0.35, if (a.variant > 0) a.variant else if (hit.is_alt) 1 else 0));
    return true;
}
fn onHitSlot(s: *const k.zon.Slot, list: [4]k.data.Ability, hs: k.data.Style) ?usize {
    for (list, 0..) |ab, idx| if (ab.style == hs and s.def.skills[idx].on_hit.len > 0) return idx;
    return null;
}
pub fn onHit(v: *k.Vfx, g: *k.Game, kind: k.data.HeroKind, dst: k.game.Entity, hit: k.Vec3, p: k.Vec2, push: f32, size: f32, crit: bool, basic: bool, hit_style: ?k.data.Style, variant: u8) bool {
    const s = k.slot(kind) orelse return false;
    const hue = k.heroPrimary(s, kind);
    const col = k.k3(k.zon.pickCol(s.def.hit.col, hue, k.zon.palRgb(s.def.accent), hue), s.def.hit.k);
    const big = (if (crit) @as(f32, 1.45) else 1.0) * s.def.hit.scale;
    if (basic) if (k.plainTex(s, s.def.hit.slash_tex, 0, 0.5, s.def.hit.toon)) |tx| v.sprite(hit, tx, 0.65 * size * big, 1.35 * size * big, 0.16, k.k3(col, 1.15), 0.9, (v.rnd() - 0.5) * 2.2);
    if (k.plainTex(s, s.def.hit.tex, 0, 0.55, s.def.hit.toon)) |tx| v.sprite(hit, tx, 0.50 * size * big, 1.25 * size * big, 0.18, k.k3(col, 1.2), 0.95, 0.35);
    if (basic) return true;
    var c: k.BeatCtx = .{ .e = dst, .p = p, .dir = push, .sim_r = size, .sim_range = 1.0, .sim_dur = 0.35, .hue = hue, .team_col = col, .variant = variant };
    const slot: ?usize = if (hit_style) |hs| blk: {
        const d = k.data.hero(kind);
        if (onHitSlot(s, d.abilities, hs)) |i| break :blk i;
        if (d.alt_abilities) |alts| if (onHitSlot(s, alts, hs)) |i| {
            if (variant == 0) c.variant = 1;
            break :blk i;
        };
        break :blk null;
    } else null;
    if (slot) |i| playBeats(kind, s, v, g, s.def.skills[i].on_hit, c) else for (&s.def.skills) |*sk| if (sk.on_hit.len > 0) {
        playBeats(kind, s, v, g, sk.on_hit, c);
        break;
    };
    return true;
}
