//! What a blow does to whoever takes it: damage-type base plus each hero's attack/skill hit signature. Rules: docs/art.md 受击, docs/heroes.md.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const vfx = @import("vfx.zig");
const zon_play = @import("vfx_zon_play.zig");
const style = @import("style.zig");
const fx_riven = @import("recipes_riven.zig");
const fx_fiora = @import("recipes_fiora.zig");
const fx_irelia = @import("recipes_irelia.zig");
const fx_camille = @import("recipes_camille.zig");
const fx_darius = @import("recipes_darius.zig");
const fx_mordekaiser = @import("recipes_mordekaiser.zig");
const fx_volibear = @import("recipes_volibear.zig");
const fx_sett = @import("recipes_sett.zig");
const data = game.data;
const map = game.map;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;
const toM: f32 = 1.0 / map.unit_per_m;
const warden_col = style.hue[@intFromEnum(data.HeroKind.warden)];
const ash_col = style.hue[@intFromEnum(data.HeroKind.ash)];
const aatrox_col = style.hue[@intFromEnum(data.HeroKind.aatrox)];

/// Small blows closer together than this share one shape.
const merge = 0.07;

pub fn damage(v: *Vfx, g: *game.Game, d: anytype) void {
    const u = g.w.get(d.dst, .unit) orelse return;
    const max = g.w.get(d.dst, .health).?.max;
    const p = d.p.mul(toM);
    const s = v.anims.get(d.dst);
    const sh = g.w.get(d.src, .hero);
    const by_hero = sh != null;
    const is_hero = u.kind == .hero;
    const built = u.kind.structure();

    if (d.dst.eql(g.player)) {
        v.hurt = @min(1, v.hurt + d.amount / max * 3);
        if (d.amount > max * 0.08) v.shake = @min(1, v.shake + 0.18);
    }
    if (!v.visible(p)) return;

    // Pushed away from the source; with none (fountain, own burn) straight back off its feet.
    const face = if (g.w.get(d.dst, .pos)) |ps| ps.face else 0;
    var push = face + pi;
    var gap: f32 = 1e9;
    if (g.w.get(d.src, .pos)) |sp| {
        const w = p.sub(sp.p.mul(toM));
        gap = w.dist(.{});
        if (gap > 0.05) push = w.angle();
    }
    // A tenth of the bar is already a solid blow.
    const share = d.amount / @max(max, 1);
    const power = std.math.clamp(@sqrt(share / 0.16), 0.12, 1) * (if (d.crit) @as(f32, 1.15) else 1);
    s.hit.take(if (built) 0.35 else power * 0.42, push, d.dtype);

    // Crits and heavy blows hang for a moment, on both sides if they are touching.
    const heavy = by_hero and !built and (d.crit or ((!d.basic or d.style != null) and (share > 0.06 or d.dtype == .true_damage)));
    if (heavy) {
        const hang: f32 = if (d.crit) 0.045 else std.math.clamp(0.03 + share * 0.2, 0.04, 0.07);
        s.stop = @max(s.stop, hang);
        if (gap < 6) {
            const a = v.anims.get(d.src);
            a.stop = @max(a.stop, hang);
        }
    }

    if (s.hit.last < merge and !d.crit and share < 0.06) return;
    s.hit.last = 0;

    const surface = targetSurface(g, d.dst, u);
    const tall: f32 = if (is_hero) 1.25 else if (u.kind == .core) 2.2 else if (built) 1.7 else @max(0.65, surface * 1.15);
    const fwd = dir3(push);
    const has_dir = g.w.get(d.src, .pos) != null and gap > 0.05;
    // Anchor on the side facing the attacker by the target's visual radius, clamped so overlapping dashes stay between them.
    const reach: f32 = if (has_dir) @min(surface * 0.92, gap * 0.55) else 0;
    const hit_p = p.sub(Vec2.fromAngle(push).mul(reach));
    const hit = at(hit_p, tall);
    const full = by_hero or is_hero;
    const big = is_hero or built;
    const size = (if (big) @as(f32, 1) else 0.6) * (0.35 + 0.85 * power);

    v.overlay = true;
    defer v.overlay = false;
    var zon_handled = false;
    if (by_hero) {
        const hk = sh.?.kind;
        zon_handled = @intFromEnum(hk) >= data.core_hero_count and zon_play.onHit(v, g, hk, d.dst, hit, hit_p, push, size, d.crit, d.basic and d.style == null, d.style, d.variant);
        if (!zon_handled) signature(v, hk, hit, size, d.crit, d.basic and d.style == null);
    }
    if (built and by_hero) {
        chips(v, hit_p, push, 2, style.slate, 0.14);
        v.emit(.{ .kind = .smoke, .n = 2, .p = hit, .dir = fwd, .speed = .{ 0.6, 1.8 }, .spread = 0.55, .up = 0.45, .drag = 3.2, .life = .{ 0.25, 0.45 }, .s0 = 0.20 * size, .s1 = 0.52 * size, .col = k3(style.mist, 0.65), .alpha = 0.26, .add = 0, .over = false });
    }
    if (d.style) |st| {
        if (by_hero) {
            if (sh.?.kind == .aatrox and st == .aatrox_q and d.dtype == .magic) {
                aatroxPassive(v, g, d.src, hit, hit_p, fwd, push, size, d.crit);
                return;
            }
            heroSkillHit(v, sh.?, st, hit, hit_p, fwd, push, size, power, big, d.crit, zon_handled);
            return;
        }
    }
    switch (d.dtype) {
        .physical => if (d.basic and by_hero) switch (@intFromEnum(sh.?.kind)) {
            0 => wardenBasic(v, hit, hit_p, fwd, push, size, power, d.crit, big),
            1 => ashBasic(v, hit, hit_p, push, size, power, d.crit, big),
            2 => aatroxBasic(v, hit, hit_p, fwd, push, size, power, d.crit, big),
            3 => fx_riven.hit(v, .riven_q, hit, hit_p, fwd, push, size * 0.85, d.crit),
            4 => fx_fiora.hit(v, .fiora_q, hit, fwd, push, size * 0.85, d.crit),
            5 => {
                fx_irelia.hit(v, .irelia_q, hit, fwd, push, size * 0.85);
                if (d.crit) critBurst(v, hit, hit_p, push, if (v.rnd() < 0.5) -1 else 1, size);
            },
            6 => {
                fx_camille.hit(v, .camille_w, hit, fwd, push, size * 0.85);
                if (d.crit) critBurst(v, hit, hit_p, push, if (v.rnd() < 0.5) -1 else 1, size);
            },
            7 => {
                fx_darius.hit(v, .darius_w, hit, hit_p, fwd, push, size * 0.90);
                if (d.crit) critBurst(v, hit, hit_p, push, if (v.rnd() < 0.5) -1 else 1, size);
            },
            8 => {
                fx_mordekaiser.hit(v, .mordekaiser_w, hit, fwd, size * 0.85);
                if (d.crit) critBurst(v, hit, hit_p, push, if (v.rnd() < 0.5) -1 else 1, size);
            },
            9 => {
                fx_volibear.hit(v, .volibear_q, hit, fwd, push, size * 0.85);
                if (d.crit) critBurst(v, hit, hit_p, push, if (v.rnd() < 0.5) -1 else 1, size);
            },
            10 => {
                fx_sett.hit(v, .sett_q, hit, hit_p, fwd, push, size * 0.90);
                if (d.crit) critBurst(v, hit, hit_p, push, if (v.rnd() < 0.5) -1 else 1, size);
            },
            else => physical(v, hit, hit_p, fwd, push, size, power, full, d.crit, big),
        } else physical(v, hit, hit_p, fwd, push, size, power, full, d.crit, big),
        .magic => {
            v.halo(hit, 0.95 * size, k3(style.ui.magic, 1.1), 0.22);
            if (full) v.emit(.{ .kind = .star, .n = 4, .p = hit, .jitter = 0.4 * size, .up = 1.3, .drag = 2, .life = .{ 0.25, 0.55 }, .s0 = 0.17 * size, .col = k3(style.moon, 1.3), .col2 = style.ui.magic });
        },
        .true_damage => {
            // Moon cut tinted toward gold: true damage reads pale, never a white flash.
            slashCut(v, hit, push + 0.65, 0.72, 1.95 * size, 0.24 * size, k3(m3(style.moon, style.gold, 0.7), 0.95), 0.26);
            slashCut(v, hit, push - 0.85, -0.58, 1.45 * size, 0.14 * size, k3(style.gold, 1.25), 0.22);
            v.flash(hit, 0.6 * size, k3(style.gold, 0.7), 0.14);
        },
    }
}

/// Every hero's blow leaves its own textured mark on the target (src/vfxtex/<hero>.zig `.hit`).
const hit_tex = blk: {
    var t: [data.core_hero_count]vfx.Tex = undefined;
    for (0..data.core_hero_count) |i| {
        const k: data.HeroKind = @enumFromInt(i);
        t[i] = vfx.tex(@field(vfx.vt, @tagName(k)), .hit, .{ .erode = 0.55 });
    }
    break :blk t;
};
/// Each hero's basic-attack silhouette (crescent, claw, needle, fist...), flashed where the blow lands.
const strike_tex = blk: {
    var t: [data.core_hero_count]vfx.Tex = undefined;
    for (0..data.core_hero_count) |i| {
        const k: data.HeroKind = @enumFromInt(i);
        const S = @field(vfx.vt, @tagName(k));
        t[i] = if (@hasField(S.T, "strike")) vfx.tex(S, .strike, .{ .erode = 0.5 }) else vfx.tex(S, .slash, .{ .erode = 0.5 });
    }
    break :blk t;
};
fn signature(v: *Vfx, k: data.HeroKind, hit: Vec3, size: f32, crit: bool, basic: bool) void {
    const base = @intFromEnum(data.visualBase(k));
    const col = data.hero(k).color;
    const big: f32 = if (crit) 1.4 else 1;
    if (basic) v.sprite(hit, strike_tex[base], 0.6 * size * big, 1.3 * size * big, 0.16, k3(col, 1.1), 0.85, (v.rnd() - 0.5) * 2);
    v.sprite(hit, hit_tex[base], 0.45 * size * big, 1.15 * size * big, 0.17, k3(col, 1.15), 0.95, 0.3);
    // A crit shatters a skin of light around the point of impact.
    if (crit) v.shell(.{ .kind = .sphere, .c = hit, .r = 0.62 * size, .h = 0, .dur = 0.24, .col = k3(col, 1.1), .tex = vfx.tex(vfx.vt.shared, .veil, .{ .erode = 0.6, .flow = 1.2 }).masked(vfx.tex(vfx.vt.shared, .pan_grain, .{}), .{ .scroll = .{ 0.4, 0.8 } }), .ramp = &vfx.ramp.strike, .s0 = 0.3, .spin = 0.6, .wrap = 2, .rim = 1.4, .seed = v.rnd() });
    v.emit(.{ .kind = .smoke, .n = 1, .p = hit, .up = 0.3, .drag = 3, .life = .{ 0.3, 0.45 }, .s0 = 0.25 * size, .s1 = 0.7 * size, .col = k3(style.mist, 0.7), .alpha = 0.3, .add = 0, .spin = 1, .over = false, .tex = vfx.tex(vfx.vt.shared, .dust, .{ .erode = 0.6 }) });
}

fn targetSurface(g: *game.Game, dst: game.Entity, u: *const game.comp.Unit) f32 {
    if (g.w.get(dst, .hero)) |h| return switch (@intFromEnum(h.kind)) {
        0, 9, 10 => 0.90,
        1, 3, 4, 5, 6 => 0.48,
        2, 7, 8 => 0.62,
        else => 0.58,
    };
    return u.radius * toM;
}

fn heroSkillHit(v: *Vfx, sh: *const game.comp.Hero, st: data.Style, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, power: f32, big: bool, crit: bool, zon_handled: bool) void {
    switch (st) {
        .cleave => wardenQ(v, hit, p, fwd, push, size, power, big),
        .charge => wardenE(v, hit, p, fwd, push, size),
        .sunder => wardenR(v, hit, p, fwd, push, size, sh.kit.shell <= 0),
        .whet => ashQ(v, hit, p, fwd, push, size, crit, big),
        .whirl => ashW(v, hit, p, push, size, crit, big),
        .vault => ashE(v, hit, p, fwd, push, size),
        .grove => ashR(v, hit, p, push, size, sh.kit.ash.seg),
        .aatrox_q => pyreQ(v, hit, p, fwd, push, size, crit, big),
        .aatrox_w, .aatrox_e, .aatrox_r => pyreW(v, hit, p, fwd, push, size),
        .riven_q, .riven_w, .riven_e, .riven_r => fx_riven.hit(v, st, hit, p, fwd, push, size, crit),
        .fiora_q, .fiora_w, .fiora_e, .fiora_r => fx_fiora.hit(v, st, hit, fwd, push, size, crit),
        .irelia_q, .irelia_w, .irelia_e, .irelia_r => {
            fx_irelia.hit(v, st, hit, fwd, push, size);
            if (crit) critBurst(v, hit, p, push, if (v.rnd() < 0.5) -1 else 1, size);
        },
        .camille_q, .camille_w, .camille_e, .camille_r => {
            fx_camille.hit(v, st, hit, fwd, push, size);
            if (crit) critBurst(v, hit, p, push, if (v.rnd() < 0.5) -1 else 1, size);
        },
        .darius_q, .darius_w, .darius_e, .darius_r => {
            fx_darius.hit(v, st, hit, p, fwd, push, size);
            if (crit) critBurst(v, hit, p, push, if (v.rnd() < 0.5) -1 else 1, size);
        },
        .mordekaiser_q, .mordekaiser_w, .mordekaiser_e, .mordekaiser_r => {
            fx_mordekaiser.hit(v, st, hit, fwd, size);
            if (crit) critBurst(v, hit, p, push, if (v.rnd() < 0.5) -1 else 1, size);
        },
        .volibear_q, .volibear_w, .volibear_e, .volibear_r => {
            fx_volibear.hit(v, st, hit, fwd, push, size);
            if (crit) critBurst(v, hit, p, push, if (v.rnd() < 0.5) -1 else 1, size);
        },
        .sett_q, .sett_w, .sett_e, .sett_r => {
            fx_sett.hit(v, st, hit, p, fwd, push, size);
            if (crit) critBurst(v, hit, p, push, if (v.rnd() < 0.5) -1 else 1, size);
        },
        .mend => physical(v, hit, p, fwd, push, size, power, true, crit, big),
        .arc_slash, .bolt_magic, .bolt_phys, .zone_magic, .zone_phys, .dash_strike, .buff_shield, .buff_haste, .wall_field, .summon_cast, .ult_burst, .ult_control => {
            if (!zon_handled) {
                signature(v, sh.kind, hit, size, crit, false);
                physical(v, hit, p, fwd, push, size, power, true, crit, big);
            }
        },
    }
}

fn slashCut(v: *Vfx, hit: Vec3, yaw: f32, pitch: f32, len: f32, w: f32, col: [3]f32, dur: f32) void {
    const raw = dir3(yaw).add(.init(0, pitch, 0));
    const l = @sqrt(raw.x * raw.x + raw.y * raw.y + raw.z * raw.z);
    const d = raw.mul(1 / @max(l, 1e-4));
    v.splinter(hit.sub(d.mul(len * 0.45)), d, len, w, col, dur, .cut);
}

fn critBurst(v: *Vfx, hit: Vec3, p: Vec2, push: f32, lean: f32, size: f32) void {
    const d = dir3(push - lean * 0.9).add(.init(0, 0.8, 0)).mul(0.75);
    v.splinter(hit, d, 2.1 * size, 0.30 * size, k3(style.gold, 1.5), 0.24, .sliver);
    v.splinter(hit, d.mul(-1), 0.8 * size, 0.22 * size, k3(style.gold, 1.5), 0.18, .sliver);
    v.light(hit, k3(style.gold, 1.6), 3.5, 0.18);
    chips(v, p, push, 2, style.porcelain, 0.13);
}

fn physical(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, power: f32, full: bool, crit: bool, big: bool) void {
    const col = k3(style.ui.physical, 1.2);
    // One long, the rest short and uneven; the fan leans to one side, chosen per blow.
    const lean: f32 = if (v.rnd() < 0.5) -1 else 1;
    const fan = [_][3]f32{ .{ 0.45, 1.00, 0.55 }, .{ -1.25, 0.62, 0.30 }, .{ 2.10, 0.42, 0.50 }, .{ -2.6, 0.30, 0.90 } };
    const n: usize = if (!full) 1 else if (power > 0.45) 4 else 2;
    for (fan[0..n]) |f| {
        const d = dir3(push + lean * f[0]).add(.init(0, f[2], 0));
        const l = @sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
        v.splinter(hit, d.mul(1 / l), 1.5 * size * f[1], 0.20 * size * (0.4 + 0.6 * f[1]), col, 0.16 + 0.05 * f[1], .sliver);
    }
    if (full) v.flecks(hit, fwd, 2 + @as(usize, @intFromFloat(power * 4)), style.ui.physical, 5);
    if (full and big and power > 0.35) chips(v, p, push, 1 + @as(usize, @intFromFloat(power * 4)), style.clay, 0.12);
    if (crit) critBurst(v, hit, p, push, lean, size);
}

fn wardenBasic(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, power: f32, crit: bool, big: bool) void {
    const lean: f32 = if (v.rnd() < 0.5) -1 else 1;
    for ([_][3]f32{ .{ 0.35, 0.95, 0.25 }, .{ -1.10, 0.65, 0.65 }, .{ 2.40, 0.45, 0.20 } }) |f| {
        const d = dir3(push + lean * f[0]).add(.init(0, f[2], 0));
        const l = @sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
        v.splinter(hit, d.mul(1 / l), 1.2 * size * f[1], 0.24 * size * (0.5 + 0.5 * f[1]), k3(warden_col, 1.2), 0.18, .sliver);
    }
    v.flecks(hit, fwd, 3 + @as(usize, @intFromFloat(power * 4)), warden_col, 5.5);
    v.emit(.{ .kind = .smoke, .n = 2, .p = hit, .dir = fwd, .speed = .{ 0.8, 2.0 }, .spread = 0.5, .up = 0.4, .drag = 3.5, .life = .{ 0.28, 0.48 }, .s0 = 0.22 * size, .s1 = 0.58 * size, .col = k3(style.mist, 0.7), .alpha = 0.28, .add = 0, .over = false });
    if (big) chips(v, p, push, 2 + @as(usize, @intFromFloat(power * 3)), style.clay, 0.14);
    if (crit) critBurst(v, hit, p, push, lean, size);
}

fn wardenQ(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, power: f32, big: bool) void {
    const lean: f32 = if (v.rnd() < 0.5) -1 else 1;
    for ([_][3]f32{ .{ 0.20, 1.25, 0.40 }, .{ -0.85, 0.85, 0.70 }, .{ 1.55, 0.55, 0.25 } }) |f| {
        const d = dir3(push + lean * f[0]).add(.init(0, f[2], 0));
        const l = @sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
        v.splinter(hit, d.mul(1 / l), 1.65 * size * f[1], 0.26 * size * f[1], k3(warden_col, 1.45), 0.22, .sliver);
    }
    v.flash(hit, 0.85 * size, warden_col, 0.15);
    v.flecks(hit, fwd, 5 + @as(usize, @intFromFloat(power * 5)), style.gold, 6.5);
    if (big) {
        chips(v, p, push, 4, style.clay, 0.15);
        chips(v, p, push, 1, style.porcelain, 0.14);
    }
}

fn wardenE(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32) void {
    v.halo(hit, 1.15 * size, k3(warden_col, 1.4), 0.20);
    v.flash(hit, 1.05 * size, warden_col, 0.18);
    v.light(hit, k3(warden_col, 2.5), 4.5, 0.22);
    v.flecks(hit, fwd, 9, warden_col, 8);
    v.emit(.{ .kind = .smoke, .n = 4, .p = hit, .dir = fwd, .speed = .{ 2.0, 4.5 }, .spread = 0.35, .up = 0.6, .drag = 3, .life = .{ 0.35, 0.6 }, .s0 = 0.32 * size, .s1 = 0.85 * size, .col = k3(style.mist, 0.75), .alpha = 0.32, .add = 0, .over = false });
    chips(v, p, push, 5, style.clay, 0.16);
    v.prop(.{ .kind = .rubble, .p = at(p, 0.6), .v = fwd.mul(4.0).add(.init(0, 3.8, 0)), .s = .init(0.24, 0.24, 0.24), .col = style.slate, .yaw = push, .roll = v.rnd() * 6, .spin = 9, .dur = 0.85, .spike = false });
}

fn wardenR(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, pulling: bool) void {
    if (pulling) {
        v.halo(hit, 1.35 * size, k3(style.gold, 1.6), 0.24);
        v.flash(hit, 0.9 * size, style.gold, 0.16);
        v.flecks(hit, fwd.mul(-1), 6, style.gold, 6);
        chips(v, p, push + pi, 3, style.clay, 0.13);
        return;
    }
    slashCut(v, hit, push + 0.6, 0.7, 2.1 * size, 0.28 * size, k3(style.gold, 1.6), 0.24);
    slashCut(v, hit, push - 0.8, -0.5, 1.7 * size, 0.24 * size, k3(warden_col, 1.5), 0.22);
    v.halo(hit, 1.3 * size, k3(warden_col, 1.4), 0.22);
    v.flash(hit, 1.2 * size, style.gold, 0.20);
    v.flecks(hit, fwd, 10, style.gold, 9);
    chips(v, p, push, 5, style.clay, 0.16);
    chips(v, p, push, 2, style.porcelain, 0.15);
}

fn ashBasic(v: *Vfx, hit: Vec3, p: Vec2, push: f32, size: f32, power: f32, crit: bool, big: bool) void {
    const lean: f32 = if (v.rnd() < 0.5) -1 else 1;
    slashCut(v, hit, push + lean * 1.1, 0.65, 1.65 * size, 0.14 * size, k3(style.moon, 1.4), 0.18);
    slashCut(v, hit, push + lean * 1.15, 0.65, 1.35 * size, 0.08 * size, k3(ash_col, 1.3), 0.20);
    v.emit(.{ .kind = .spark, .n = 4 + @as(usize, @intFromFloat(power * 3)), .p = hit, .jitter = 0.22, .dir = dir3(push + lean * 1.2), .speed = .{ 0.6, 2.2 }, .spread = 0.45, .grav = 3.5, .drag = 1.8, .life = .{ 0.30, 0.65 }, .s0 = 0.035, .col = k3(style.ash, 1.15) });
    if (big and power > 0.45) chips(v, p, push, 1, style.clay, 0.10);
    if (crit) critBurst(v, hit, p, push, lean, size);
}

fn ashQ(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, crit: bool, big: bool) void {
    const lean: f32 = if (v.rnd() < 0.5) -1 else 1;
    slashCut(v, hit, push + lean * 0.95, 0.75, 2.15 * size, 0.18 * size, k3(style.moon, 1.6), 0.22);
    slashCut(v, hit, push + lean * 1.0, 0.75, 2.35 * size, 0.26 * size, k3(ash_col, 1.5), 0.25);
    v.flash(hit, 0.85 * size, ash_col, 0.15);
    v.flecks(hit, fwd, 6, ash_col, 6.5);
    v.emit(.{ .kind = .spark, .n = 8, .p = hit, .jitter = 0.28, .dir = dir3(push + lean * 1.1), .speed = .{ 0.8, 2.8 }, .spread = 0.5, .grav = 3.2, .drag = 1.6, .life = .{ 0.4, 0.8 }, .s0 = 0.04, .col = k3(style.ash, 1.25) });
    if (big) chips(v, p, push, 2, style.clay, 0.11);
    if (crit) critBurst(v, hit, p, push, lean, size * 1.1);
}

fn ashW(v: *Vfx, hit: Vec3, p: Vec2, push: f32, size: f32, crit: bool, big: bool) void {
    const tang = push + pi * 0.5;
    slashCut(v, hit, tang, 0.18, 1.95 * size, 0.16 * size, k3(style.moon, 1.5), 0.20);
    slashCut(v, hit, tang + 0.12, -0.15, 1.65 * size, 0.12 * size, k3(ash_col, 1.5), 0.22);
    v.flecks(hit, dir3(tang), 6, m3(ash_col, style.moon, 0.4), 7);
    v.emit(.{ .kind = .spark, .n = 6, .p = hit, .jitter = 0.25, .dir = dir3(tang), .speed = .{ 1.0, 3.0 }, .spread = 0.4, .grav = 3.0, .drag = 1.8, .life = .{ 0.35, 0.7 }, .s0 = 0.035, .col = k3(style.ash, 1.2) });
    if (crit) critBurst(v, hit, p, push, 1, size);
    _ = big;
}

fn ashE(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32) void {
    slashCut(v, hit, push + 0.25, 0.45, 2.0 * size, 0.16 * size, k3(style.moon, 1.55), 0.22);
    slashCut(v, hit, push - 0.35, -0.40, 1.8 * size, 0.14 * size, k3(ash_col, 1.55), 0.24);
    v.flash(hit, 0.9 * size, ash_col, 0.16);
    v.emit(.{ .kind = .sliver, .n = 7, .p = hit, .jitter = 0.2, .dir = fwd, .speed = .{ 5, 9 }, .spread = 0.25, .drag = 6, .life = .{ 0.14, 0.24 }, .s0 = 0.045, .col = k3(m3(ash_col, style.moon, 0.5), 1.7), .stretch = 0.05 });
    v.emit(.{ .kind = .spark, .n = 8, .p = at(p, 0.8), .jitter = 0.25, .dir = fwd, .speed = .{ 1.5, 4.0 }, .spread = 0.35, .grav = 3.5, .drag = 2.0, .life = .{ 0.35, 0.65 }, .s0 = 0.035, .col = k3(style.ash, 1.2) });
}

fn ashR(v: *Vfx, hit: Vec3, p: Vec2, push: f32, size: f32, seg: u8) void {
    const sk: f32 = 1.0 + 0.22 * @as(f32, @floatFromInt(@min(seg, 2)));
    const lean: f32 = if (seg % 2 == 0) 1 else -1;
    // Signature: a diagonal cut-seam right across the struck body, heavier on each leg.
    slashCut(v, hit, push + lean * 0.75, 0.85, 2.25 * size * sk, 0.20 * size * sk, k3(style.moon, 1.6 + 0.2 * sk), 0.26);
    slashCut(v, hit, push + lean * 0.78, 0.85, 2.50 * size * sk, 0.28 * size * sk, k3(ash_col, 1.5 + 0.2 * sk), 0.30);
    v.halo(hit, 1.05 * size * sk, k3(ash_col, 1.4), 0.22);
    v.flash(hit, 0.95 * size * sk, ash_col, 0.16);
    v.light(hit, k3(ash_col, 2.2 * sk), 4.5, 0.24);
    v.emit(.{ .kind = .star, .n = 5, .p = hit, .jitter = 0.35 * size, .up = 1.1, .drag = 2.5, .life = .{ 0.22, 0.48 }, .s0 = 0.15 * size, .col = k3(style.moon, 1.5), .col2 = ash_col });
    v.emit(.{ .kind = .spark, .n = 7, .p = at(p, 0.9), .jitter = 0.3, .up = 0.4, .grav = 3.0, .drag = 1.6, .life = .{ 0.4, 0.8 }, .s0 = 0.04, .col = k3(style.ash, 1.25) });
}

fn aatroxBasic(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, power: f32, crit: bool, big: bool) void {
    const lean: f32 = if (v.rnd() < 0.5) -1 else 1;
    const blood = style.vfx_pal.blood;
    const orange_fire = style.vfx_pal.orange_fire;
    slashCut(v, hit, push + lean * 0.9, 0.55, 1.95 * size, 0.24 * size, k3(style.ink, 0.9), 0.22);
    slashCut(v, hit, push + lean * 0.9, 0.55, 1.85 * size, 0.18 * size, k3(blood, 1.5), 0.20);
    v.flecks(hit, fwd, 5 + @as(usize, @intFromFloat(power * 4)), orange_fire, 7);
    if (big) chips(v, p, push, 2, style.soot, 0.12);
    if (crit) critBurst(v, hit, p, push, lean, size);
}

fn aatroxPassive(v: *Vfx, g: *game.Game, src: game.Entity, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, crit: bool) void {
    const blood = style.vfx_pal.blood;
    const dark_red = style.vfx_pal.dark_red;
    const orange_fire = style.vfx_pal.orange_fire;
    const emerald = style.vfx_pal.emerald;
    const jade = style.vfx_pal.jade;
    // Crimson-black deathbringer stab + fiery impact flash.
    slashCut(v, hit, push + 0.15, 0.35, 2.35 * size, 0.30 * size, k3(style.ink, 0.95), 0.24);
    slashCut(v, hit, push + 0.15, 0.35, 2.25 * size, 0.22 * size, k3(blood, 1.75), 0.22);
    slashCut(v, hit, push - 0.55, -0.35, 1.65 * size, 0.14 * size, k3(orange_fire, 1.6), 0.18);
    v.flash(hit, 1.1 * size, orange_fire, 0.18);
    // Dark crimson blood splatter sprayed behind victim along strike direction.
    v.emit(.{ .kind = .sliver, .n = 7, .p = hit, .jitter = 0.22, .dir = fwd, .speed = .{ 4.5, 8.5 }, .spread = 0.48, .grav = 9.0, .drag = 2.0, .life = .{ 0.22, 0.38 }, .s0 = 0.085, .col = k3(dark_red, 1.4), .col2 = blood, .stretch = 0.04, .add = 0 });
    v.flecks(hit, fwd, 8, blood, 7.5);
    v.emit(.{ .kind = .smoke, .n = 3, .p = hit, .dir = fwd, .speed = .{ 1.5, 3.0 }, .spread = 0.4, .drag = 2.8, .life = .{ 0.24, 0.45 }, .s0 = 0.26, .s1 = 0.68, .col = k3(style.ink, 0.95), .alpha = 0.45, .add = 0 });
    // Emerald heal siphon orb + wisps flying from victim back to Aatrox.
    if (g.w.get(src, .pos)) |sp| {
        const dst_p = at(sp.p.mul(toM), 1.25);
        const to_src = dst_p.sub(hit);
        const dist = to_src.len();
        if (dist > 0.15) {
            const dn = to_src.mul(1.0 / dist);
            const fly_t = std.math.clamp(dist / 10.5, 0.20, 0.36);
            const spd = dist / fly_t;
            v.emit(.{ .kind = .glow, .n = 1, .p = hit, .dir = dn, .speed = .{ spd, spd }, .spread = 0, .drag = 0.1, .life = .{ fly_t, fly_t }, .s0 = 0.28, .s1 = 0.14, .col = k3(emerald, 2.0), .col2 = jade, .stretch = 0.04 });
            v.emit(.{ .kind = .spark, .n = 8, .p = hit, .jitter = 0.20, .dir = dn, .speed = .{ spd * 0.85, spd * 1.15 }, .spread = 0.10, .drag = 0.2, .life = .{ fly_t * 0.85, fly_t * 1.05 }, .s0 = 0.075, .s1 = 0.02, .col = k3(jade, 1.9), .col2 = emerald, .stretch = 0.045 });
        }
        v.flash(dst_p, 0.85, emerald, 0.24);
        v.motes(dst_p, 6, 0.45, jade, 1.9);
    }
    if (crit) critBurst(v, hit, p, push, 1, size);
}

fn pyreQ(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, crit: bool, big: bool) void {
    const blood = style.vfx_pal.blood;
    const orange_fire = style.vfx_pal.orange_fire;
    slashCut(v, hit, push + 0.7, 0.85, 2.4 * size, 0.34 * size, k3(style.ink, 0.95), 0.26);
    slashCut(v, hit, push + 0.7, 0.85, 2.3 * size, 0.26 * size, k3(blood, 1.7), 0.24);
    slashCut(v, hit, push - 0.6, -0.45, 1.9 * size, 0.18 * size, k3(orange_fire, 1.6), 0.22);
    v.flash(hit, 1.15 * size, orange_fire, 0.18);
    v.flecks(hit, fwd, 10, blood, 8.5);
    v.emit(.{ .kind = .smoke, .n = 3, .p = hit, .dir = fwd, .speed = .{ 1.5, 3.0 }, .drag = 2.8, .life = .{ 0.25, 0.45 }, .s0 = 0.28, .s1 = 0.72, .col = k3(style.ink, 0.95), .alpha = 0.44, .add = 0 });
    if (big) chips(v, p, push, 3, style.soot, 0.14);
    if (crit) critBurst(v, hit, p, push, 1, size * 1.15);
}

fn pyreW(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32) void {
    const blood = style.vfx_pal.blood;
    const orange_fire = style.vfx_pal.orange_fire;
    v.halo(hit, 1.05 * size, k3(blood, 1.5), 0.22);
    v.flash(hit, 0.95 * size, orange_fire, 0.18);
    v.flecks(hit, fwd, 8, orange_fire, 7);
    v.emit(.{ .kind = .smoke, .n = 3, .p = hit, .dir = fwd, .speed = .{ 1.2, 2.5 }, .drag = 2.8, .life = .{ 0.25, 0.45 }, .s0 = 0.26, .s1 = 0.68, .col = k3(style.ink, 0.95), .alpha = 0.45, .add = 0 });
    chips(v, p, push, 2, style.soot, 0.12);
}

/// Ware knocked off in the direction of the blow.
fn chips(v: *Vfx, p: Vec2, push: f32, n: usize, col: [3]f32, size: f32) void {
    for (0..n) |_| {
        const a = push + (v.rnd() - 0.5) * 1.5;
        const s = size * (0.45 + v.rnd());
        const sp = 1.6 + 2.6 * v.rnd();
        v.prop(.{ .kind = .sherd, .p = at(p, 0.9), .v = dir3(a).mul(sp).add(.init(0, 1.5 + 2 * v.rnd(), 0)), .s = .init(s, s, s), .col = col, .yaw = a, .roll = v.rnd() * 6, .spin = (v.rnd() - 0.5) * 16, .dur = 0.8 + v.rnd() * 0.4, .spike = false });
    }
}
