//! Hero-accurate ability aim previews: matches each ability's true hitbox shape from kits & data.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const style = @import("style.zig");
const Builder = @import("gfx/builder.zig").Builder;

const data = game.data;
const map = game.map;
const Vec2 = math.Vec2;
const to_m: f32 = 1.0 / map.unit_per_m;
const pi: f32 = std.math.pi;

pub fn draw(b: Builder, p0: Vec2, cursor0: Vec2, a: *const data.Ability, hero_opt: ?*const game.comp.Hero) void {
    const p = p0.mul(to_m);
    const d = cursor0.sub(p0).mul(to_m);
    const dir = d.norm();
    const ang = dir.angle();
    const range = a.range * to_m;
    const radius = a.radius * to_m;
    const col = style.moon;
    const accent = a.color;

    switch (a.kind) {
        .bolt => b.decalX(p.add(dir.mul(range * 0.5)), range * 0.5, radius, col, 0.45, .strip, ang, 0, 0.06, 0, 0, 0),
        .cone => b.decalX(p, range, range, col, 0.45, .cone, ang, a.radius, 0.06, 0, 0, 0),
        .nova => b.decalX(p, radius, radius, col, 0.35, .disc, 0, 0, 0.06, 0, 0, 0),
        .zone => {
            b.ring(p, range, 0.10, col, 0.60);
            b.decalX(p.add(dir.mul(@min(d.len(), range))), radius, radius, col, 0.40, .disc, 0, 0, 0.06, 0, 0, 0);
        },
        .dash => {
            b.ring(p, range, 0.10, col, 0.60);
            const r = @max(radius, 0.7);
            b.decalX(p.add(dir.mul(@min(d.len(), range))), r, r, col, 0.40, .disc, 0, 0, 0.06, 0, 0, 0);
        },
        .self_buff => {},
        .special => drawSpecial(b, p, d, dir, ang, range, radius, col, accent, a, hero_opt),
    }
}

fn drawSpecial(
    b: Builder,
    p: Vec2,
    d: Vec2,
    dir: Vec2,
    ang: f32,
    range: f32,
    radius: f32,
    col: [3]f32,
    accent: [3]f32,
    a: *const data.Ability,
    hero_opt: ?*const game.comp.Hero,
) void {
    const cl = @min(d.len(), range);
    switch (a.style) {
        .sunder, .whirl, .riven_w => b.ring(p, radius, 0.10, col, 0.55),
        .whet, .fiora_e, .camille_q, .darius_w, .mordekaiser_w, .volibear_q, .sett_q => {},
        .vault => {
            b.ring(p, range, 0.10, col, 0.50);
            b.decalX(p.add(dir.mul(range * 0.5)), range * 0.5, radius, col, 0.35, .strip, ang, 0, 0.06, 0, 0, 0);
        },
        .grove => {
            b.ring(p, range, 0.10, col, 0.50);
            const tip = p.add(dir.mul(@max(1.2, cl)));
            b.decalX(p.lerp(tip, 0.5), p.dist(tip) * 0.5, radius, col, 0.40, .strip, ang, 0, 0.06, 0, 0, 0);
        },
        .aatrox_q => {
            const stage: u8 = if (hero_opt) |h| (if (h.kind == .aatrox) h.kit.aatrox.q_stage else 0) else 0;
            if (stage == 0) {
                b.decalX(p.add(dir.mul(3.125)), 3.125, 0.90, col, 0.42, .strip, ang, 0, 0.06, 0, 0, 0);
                b.decalX(p.add(dir.mul(5.25)), 1.00, 0.90, style.gold, 0.55, .strip, ang, 0, 0.06, 1, 0, 0);
            } else if (stage == 1) {
                b.decalX(p.add(dir.mul(0.20)), 4.80, 4.80, col, 0.42, .cone, ang, 0.52, 0.06, 0, 0, 0);
                b.decalX(p.add(dir.mul(4.10)), 0.85, 2.40, style.gold, 0.55, .strip, ang, 0, 0.06, 1, 0, 0);
            } else {
                const c = p.add(dir.mul(2.0));
                b.ring(c, 3.0, 0.10, col, 0.55);
                b.ring(c, 1.4, 0.08, style.gold, 0.70);
            }
        },
        .aatrox_e, .riven_e => {
            const l = if (d.len() < 1.0) range else cl;
            b.decalX(p.add(dir.mul(l * 0.5)), l * 0.5, 0.55, col, 0.40, .strip, ang, 0, 0.06, 0, 0, 0);
            b.ring(p.add(dir.mul(l)), 0.7, 0.08, col, 0.55);
        },
        .aatrox_r => b.ring(p, radius, 0.10, accent, 0.55),
        .riven_q => {
            const stage: u8 = if (hero_opt) |h| (if (h.kind == .riven) h.kit.riven.q_stage else 0) else 0;
            const r = radius + (if (stage == 2) @as(f32, 0.60) else 0);
            const l = range + (if (stage == 2) @as(f32, 0.40) else 0);
            b.decalX(p.add(dir.mul(l * 0.5)), l * 0.5, r, col, 0.42, .strip, ang, 0, 0.06, 0, 0, 0);
        },
        .riven_r => {
            const ult = if (hero_opt) |h| (h.kind == .riven and h.kit.riven.ult_t > 0) else false;
            if (ult) {
                b.decalX(p, range, range, accent, 0.45, .cone, ang, data.riven.r_angle, 0.06, 1, 0, 0);
            } else {
                b.ring(p, 1.8, 0.10, accent, 0.60);
            }
        },
        .fiora_q => {
            b.decalX(p.add(dir.mul(cl * 0.5)), cl * 0.5, 0.45, col, 0.35, .strip, ang, 0, 0.06, 0, 0, 0);
            b.ring(p.add(dir.mul(cl)), radius, 0.10, col, 0.55);
        },
        .fiora_w => b.decalX(p.add(dir.mul(range * 0.5)), range * 0.5, 0.85, col, 0.45, .strip, ang, 0, 0.06, 0, 0, 0),
        .fiora_r, .mordekaiser_r, .camille_r => b.ring(p, range, 0.10, accent, 0.55),
        .irelia_q, .volibear_w => b.ring(p, range, 0.10, col, 0.50),
        .irelia_w => b.decalX(p.add(dir.mul(range * 0.5)), range * 0.5, 1.20, col, 0.42, .strip, ang, 0, 0.06, 0, 0, 0),
        .irelia_e => {
            b.ring(p, range, 0.09, col, 0.45);
            const pt = p.add(dir.mul(cl));
            b.ring(pt, radius, 0.09, accent, 0.60);
            if (hero_opt) |h| if (h.kind == .irelia and h.kit.irelia.e1_t > 0) {
                const p1 = h.kit.irelia.e1_p.mul(to_m);
                const seg = pt.sub(p1);
                if (seg.len() > 0.1) b.decalX(p1.lerp(pt, 0.5), seg.len() * 0.5, radius, accent, 0.48, .strip, seg.angle(), 0, 0.06, 1, 0, 0);
            };
        },
        .camille_w => {
            b.decalX(p, range, range, col, 0.42, .cone, ang, a.radius, 0.06, 0, 0, 0);
            b.decalX(p, data.camille.w_inner_r * to_m, data.camille.w_inner_r * to_m, col, 0.25, .cone, ang, a.radius, 0.06, 0, 0, 0);
        },
        .camille_e => {
            b.ring(p, range, 0.09, col, 0.45);
            b.decalX(p.add(dir.mul(range * 0.5)), range * 0.5, radius, col, 0.38, .strip, ang, 0, 0.06, 0, 0, 0);
        },
        .darius_q => {
            b.ring(p, radius, 0.10, col, 0.55);
            b.ring(p, data.darius.q_inner_r * to_m, 0.08, style.gold, 0.45);
        },
        .darius_e => b.decalX(p, range, range, col, 0.45, .cone, ang, a.radius, 0.06, 0, 0, 0),
        .mordekaiser_q, .mordekaiser_e => b.decalX(p.add(dir.mul(range * 0.5)), range * 0.5, radius * 0.5, col, 0.42, .strip, ang, 0, 0.06, 0, 0, 0),
        .volibear_e => {
            b.ring(p, range, 0.09, col, 0.45);
            b.decalX(p.add(dir.mul(cl)), radius, radius, col, 0.40, .disc, 0, 0, 0.06, 0, 0, 0);
        },
        .volibear_r => {
            b.ring(p, range, 0.09, col, 0.45);
            b.ring(p.add(dir.mul(cl)), radius, 0.10, accent, 0.55);
        },
        .sett_w => {
            b.decalX(p.add(dir.mul(range * 0.5)), range * 0.5, radius, col, 0.40, .strip, ang, 0, 0.06, 0, 0, 0);
            b.decalX(p.add(dir.mul(range * 0.5)), range * 0.5, data.sett.w_center_w * to_m, style.gold, 0.55, .strip, ang, 0, 0.06, 1, 0, 0);
        },
        .sett_e => {
            b.decalX(p.add(dir.mul(range * 0.5)), range * 0.5, radius, col, 0.40, .strip, ang, 0, 0.06, 0, 0, 0);
            b.decalX(p.sub(dir.mul(range * 0.5)), range * 0.5, radius, col, 0.40, .strip, ang + pi, 0, 0.06, 0, 0, 0);
        },
        .sett_r => {
            b.ring(p, range, 0.10, col, 0.50);
            b.ring(p.add(dir.mul(cl)), radius, 0.10, accent, 0.55);
        },
        .bolt_magic, .bolt_phys => {
            const l = if (range > 0.1) range else 7.0;
            const w = @max(radius, 0.55);
            b.decalX(p.add(dir.mul(l * 0.5)), l * 0.5, w, col, 0.45, .strip, ang, 0, 0.06, 0, 0, 0);
        },
        .arc_slash, .cleave => {
            if (range > radius * 1.1 and range > 0.5) {
                b.decalX(p, range, range, col, 0.42, .cone, ang, @min(@max(radius, 0.45), 1.3), 0.06, 0, 0, 0);
            } else {
                const r = @max(radius, 2.2);
                b.ring(p, r, 0.10, col, 0.55);
            }
        },
        .dash_strike, .charge => {
            const l = @max(range, 3.0);
            const r = @max(radius, 0.9);
            b.ring(p, l, 0.10, col, 0.50);
            b.decalX(p.add(dir.mul(cl * 0.5)), @max(cl * 0.5, 0.5), @min(r, 0.9), col, 0.35, .strip, ang, 0, 0.06, 0, 0, 0);
            b.ring(p.add(dir.mul(cl)), r, 0.10, accent, 0.55);
        },
        .zone_magic, .zone_phys, .ult_burst, .ult_control, .summon_cast => {
            const r = @max(radius, 1.8);
            if (range > radius * 1.1 and range > 0.5) {
                b.ring(p, range, 0.10, col, 0.50);
                b.decalX(p.add(dir.mul(cl)), r, r, accent, 0.36, .disc, 0, 0, 0.06, 0, 0, 0);
                b.ring(p.add(dir.mul(cl)), r, 0.10, accent, 0.60);
            } else {
                b.ring(p, r, 0.12, accent, 0.60);
            }
        },
        .wall_field => {
            const r = @max(range, 4.0);
            const hw = @max(radius, 2.0);
            const perp = Vec2.init(-dir.y, dir.x);
            const c = p.add(dir.mul(@min(d.len(), r)));
            b.ring(p, r, 0.09, col, 0.45);
            b.decalX(c, hw, 0.45, accent, 0.55, .strip, perp.angle(), 0, 0.06, 1, 0, 0);
        },
        .buff_shield, .buff_haste, .mend => b.ring(p, @max(radius, 1.6), 0.09, accent, 0.45),
        else => b.ring(p, @max(radius, 2.0), 0.10, col, 0.50),
    }
}
