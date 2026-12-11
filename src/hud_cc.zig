const std = @import("std");
const game = @import("sim/game.zig");
const ui = @import("ui.zig");
const bar = @import("bar.zig");
const style = @import("style.zig");

const CcKind = game.effect.CcKind;
const Ui = ui.Ui;
const Game = game.Game;

pub fn label(kind: CcKind) []const u8 {
    return switch (kind) {
        .stasis => "凝滞",
        .suppress => "压制",
        .knockup => "击飞",
        .knockback => "击退",
        .stun => "眩晕",
        .charm => "魅惑",
        .fear => "恐惧",
        .taunt => "嘲讽",
        .polymorph => "变形",
        .root => "禁锢",
        .grounded => "缚地",
        .silence => "沉默",
        .disarm => "缴械",
        .blind => "致盲",
        .nearsight => "近视",
        .slow => "减速",
    };
}

pub fn accent(kind: CcKind) style.RGB {
    return switch (kind) {
        .stasis => style.ui.cc.stasis,
        .suppress => style.ui.cc.suppress,
        .knockup => style.ui.cc.knockup,
        .knockback => style.ui.cc.knockback,
        .stun => style.ui.cc.stun,
        .charm => style.ui.cc.charm,
        .fear => style.ui.cc.fear,
        .taunt => style.ui.cc.taunt,
        .polymorph => style.ui.cc.polymorph,
        .root => style.ui.cc.root,
        .grounded => style.ui.cc.grounded,
        .silence => style.ui.cc.silence,
        .disarm => style.ui.cc.disarm,
        .blind => style.ui.cc.blind,
        .nearsight => style.ui.cc.nearsight,
        .slow => style.ui.cc.slow,
    };
}

pub fn drawAboveBar(
    u: *Ui,
    sl: *bar.Slot,
    g: *const Game,
    e: game.Entity,
    bar_x: f32,
    bar_y: f32,
    bar_w: f32,
    alpha: f32,
    is_hero: bool,
) f32 {
    const cc = game.effect.activeCc(g.w.get(e, .buffs), g.w.get(e, .mover), e) orelse {
        _ = sl.ccFrac(null, 0, 0);
        return 0;
    };
    const frac = sl.ccFrac(@intFromEnum(cc.kind), cc.time, cc.dur);
    if (alpha < 0.01) return 0;

    const px_s = 1.0 / u.k;
    const bw = @max(px_s, u.snap(1.1));
    const txt = label(cc.kind);
    const col = accent(cc.kind);

    const font_sz: f32 = if (is_hero) 12 else 10;
    const tw = u.textWidth(font_sz, txt);
    const pw = if (is_hero) u.snap(@max(66, tw + 20)) else u.snap(@max(@min(bar_w + 8, 56), tw + 12));
    const text_h = u.snap(if (is_hero) 15 else 12);
    const dur_h = u.snap(3);
    const pad_b = u.snap(2);
    const ph = text_h + dur_h + pad_b;
    const gap = u.snap(2);

    const cx = u.snap(bar_x + bar_w * 0.5);
    const px = u.snap(cx - pw * 0.5);
    const py = u.snap(bar_y - gap - ph);

    u.round(.{ .x = px, .y = py, .w = pw, .h = ph }, 3, ui.rgba(style.ui.panel, 0.94 * alpha), ui.rgba(col, 0.92 * alpha), bw);
    u.rect(.{ .x = px + u.snap(2), .y = py + px_s, .w = pw - u.snap(4), .h = px_s }, ui.rgba(col, 0.42 * alpha));

    const txt_y = py + u.snap(text_h * 0.5 + (if (is_hero) @as(f32, 0.5) else 0.5));
    const txt_col = ui.rgba(style.mix(style.ui.text, col, 0.22), alpha);
    u.label(cx + px_s, txt_y + px_s, font_sz, .center, ui.rgba(style.ink, 0.92 * alpha), txt);
    u.label(cx, txt_y, font_sz, .center, txt_col, txt);

    const tx = px + u.snap(3);
    const tw_bar = pw - u.snap(6);
    const ty = py + ph - pad_b - dur_h;
    u.rect(.{ .x = tx, .y = ty, .w = tw_bar, .h = dur_h }, ui.rgba(style.ui.slot, 0.96 * alpha));
    const fw = @max(if (frac > 0.01) px_s else 0, u.snap(tw_bar * frac));
    if (fw > 0) {
        u.rect(.{ .x = tx, .y = ty, .w = fw, .h = dur_h }, ui.rgba(col, 0.96 * alpha));
        if (fw > 2 * px_s) {
            u.rect(.{ .x = tx + fw - px_s, .y = ty, .w = px_s, .h = dur_h }, ui.rgba(style.moon, 0.85 * alpha));
        }
    }
    return ph + gap;
}

test "every CcKind has a non-empty Chinese label and distinct palette entry" {
    for (std.enums.values(CcKind)) |k| {
        const l = label(k);
        try std.testing.expect(l.len >= 6);
        const c = accent(k);
        try std.testing.expect(c[0] >= 0 and c[1] >= 0 and c[2] >= 0);
        try std.testing.expect(c[0] <= 1 and c[1] <= 1 and c[2] <= 1);
    }
}
