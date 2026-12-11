const std = @import("std");
const rep = @import("rep.zig");
const game = @import("../sim/game.zig");
const Vec2 = @import("math").Vec2;
const map = game.map;
const dt = game.dt;

const history = 64;
const pull = 0.12;
const give_up: f32 = 400;

pub const Predictor = struct {
    on: bool = false,
    pos: Vec2 = .{},
    slack: Vec2 = .{},
    raw: ?Vec2 = null,
    path: [map.max_path]Vec2 = undefined,
    len: usize = 0,
    i: usize = 0,
    face: f32 = 0,
    hist: [history]Vec2 = @splat(.{}),
    step_no: u32 = 0,
    error_sum: f64 = 0,
    error_n: u64 = 0,
    snaps: u32 = 0,

    pub fn order(p: *Predictor, m: *const rep.Mirror, me: *const rep.Unit, cmd: game.Command) void {
        const g = m.g;
        switch (cmd) {
            .move => |to| {
                if (!free(me)) return;
                const at = g.w.get(g.player, .pos).?;
                if (!p.on) {
                    p.on = true;
                    p.pos = at.p;
                    p.face = at.face;
                    p.slack = .{};
                    p.hist = @splat(at.p);
                }
                p.len = g.nav.findPath(p.pos, to, &p.path);
                p.i = 0;
            },
            .stop => p.len = 0,
            .level, .buy, .sell, .undo, .use_item, .place_ward, .surrender => {},
            .attack, .attack_move, .cast, .blink, .recall => p.release(),
            .aim => {},
        }
    }

    fn release(p: *Predictor) void {
        if (!p.on) return;
        p.on = false;
        p.len = 0;
        p.slack = p.pos.sub(p.raw orelse p.pos);
    }

    fn free(u: *const rep.Unit) bool {
        if (u.state.cc) |cc| if (cc.kind.blocksMove()) return false;
        return u.vital.alive and u.state.dash == null and u.state.cast == null and
            !u.state.flags[@intFromEnum(rep.Flag.stun)] and !u.state.flags[@intFromEnum(rep.Flag.root)];
    }

    pub fn step(p: *Predictor, m: *const rep.Mirror, me: *const rep.Unit, ms: f32, lag: u32, drawn_before: Vec2) void {
        const g = m.g;
        const at = g.w.get(g.player, .pos).?;
        p.step_no +%= 1;
        p.raw = at.p;
        if (p.on and !free(me)) p.release();
        if (!p.on) {
            p.slack = p.slack.mul(@exp(-dt * 14));
            if (p.slack.len() > give_up or p.slack.len() < 0.5) p.slack = .{};
            at.p = at.p.add(p.slack);
            if (at.p.dist(drawn_before) < 250) at.prev = drawn_before;
            return;
        }
        const was = p.pos;
        var left = ms * dt;
        while (left > 0 and p.i < p.len) {
            const d = p.path[p.i].sub(p.pos);
            const l = d.len();
            if (l < 5) {
                p.i += 1;
                continue;
            }
            const s = @min(left, l);
            const next = p.pos.add(d.mul(s / l));
            if (!g.nav.walkable(next)) {
                p.len = 0;
                break;
            }
            p.pos = next;
            p.face = d.angle();
            left -= s;
        }
        const back = @min(lag, history - 1);
        const then = p.hist[(p.step_no +% history -% back) % history];
        const off = me.place.pos.vec().sub(then);
        p.error_sum += off.len();
        p.error_n += 1;
        if (off.len() > give_up) {
            p.snaps += 1;
            p.pos = me.place.pos.vec();
            p.hist = @splat(p.pos);
            p.len = 0;
            at.p = p.pos;
            at.prev = p.pos;
            return;
        }
        const fix = off.mul(pull);
        p.pos = p.pos.add(fix);
        for (&p.hist) |*h| h.* = h.add(fix);
        p.hist[p.step_no % history] = p.pos;
        at.prev = if (drawn_before.dist(was) < 250) drawn_before else was;
        at.p = p.pos;
        at.prev_face = at.face;
        at.face = p.face;
    }
};
