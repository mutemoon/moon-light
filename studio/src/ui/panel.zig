const std = @import("std");
const params_mod = @import("../core/params.zig");
const jobs = @import("../core/jobs.zig");
const pose_mod = @import("../anatomy/pose.zig");
const trace_mod = @import("../anatomy/trace.zig");
const ba = @import("../anatomy/anchors.zig");
const character = @import("../pipeline/character.zig");
const async_worker = @import("../pipeline/async_worker.zig");
const stage3d = @import("../render/stage3d.zig");
const vfx_page = @import("vfx_page.zig");
const widgets = @import("widgets.zig");
const state_mod = @import("state.zig");

const StudioUi = widgets.StudioUi;
const Rect = widgets.Rect;
const Color = widgets.Color;
const StudioState = state_mod.StudioState;
const ParamTab = state_mod.ParamTab;
const SculptStage = trace_mod.SculptStage;

pub const TelemetryView = struct { trace_stats: trace_mod.TraceStats = .{}, timing: character.RebuildTiming = .{}, attach_audit: ba.AttachmentAudit = .{}, wrap_pen_mm: f32 = 0.0, non_manifold_edges: usize = 0, skin_stale: bool = false, worker_busy: bool = false, is_preview_lod1: bool = false, thread_count: usize = 1, gpu_ready: bool = false };

pub fn telemetryFromPipeline(pipe: *const character.CharacterPipeline) TelemetryView {
    const b = pipe.built;
    return .{ .trace_stats = pipe.trace.stats, .timing = pipe.last_timing, .attach_audit = if (b) |ch| ch.attach_audit else pipe.muscle_audit, .wrap_pen_mm = if (b) |ch| ch.wrap.max_penetration_mm else pipe.wrap_stats_cache.max_penetration_mm, .non_manifold_edges = if (b) |ch| ch.manifold.non_manifold_edges else pipe.manifold.non_manifold_edges, .skin_stale = pipe.skin_stale, .thread_count = jobs.threadCount() };
}
pub fn telemetryFromWorker(w: *const async_worker.AsyncSculptWorker) TelemetryView {
    const s = w.snapshot();
    return .{ .trace_stats = s.trace_stats, .timing = s.timing, .attach_audit = s.attach_audit, .wrap_pen_mm = s.wrap_pen_mm, .non_manifold_edges = s.non_manifold_edges, .skin_stale = s.skin_stale, .worker_busy = w.isBusy(), .is_preview_lod1 = s.is_preview_lod1, .thread_count = jobs.threadCount(), .gpu_ready = s.gpu_ready };
}

const acc_bone: Color = .{ 0.92, 0.80, 0.46, 1.0 };
const acc_muscle: Color = .{ 0.92, 0.42, 0.36, 1.0 };
const acc_fat: Color = .{ 0.94, 0.72, 0.28, 1.0 };
const acc_vessel: Color = .{ 0.42, 0.72, 0.98, 1.0 };
const acc_skin = widgets.col_sprout;
const acc_proc = widgets.col_honey;
const tab_accents = [5]Color{ widgets.col_sprout, acc_bone, acc_muscle, acc_fat, acc_skin };

fn pillSelect(su: *StudioUi, x: f32, y: f32, bw: f32, h: f32, step: f32, comptime T: type, items: []const struct { T, []const u8 }, cur: *T, acc: Color, font_sz: f32, dirty: ?*bool) void {
    for (items, 0..) |it, i| if (su.pillButton(.{ .x = x + @as(f32, @floatFromInt(i)) * step, .y = y, .w = bw, .h = h }, it[1], cur.* == it[0], acc, font_sz) and cur.* != it[0]) {
        cur.* = it[0];
        if (dirty) |d| d.* = true;
    };
}

pub fn draw(su: *StudioUi, st: *StudioState, tel: *const TelemetryView) void {
    drawTopBar(su, st);
    if (st.page == .vfx) return vfx_page.draw(su, st, su.u.s.uniform.sun[3]);
    if (st.left_open) drawLeftInspector(su, st);
    if (st.right_open) drawRightTelemetry(su, st, tel);
    if (st.process.active) drawProcessDock(su, st);
}

fn drawTopBar(su: *StudioUi, st: *StudioState) void {
    const bar: Rect = .{ .x = 8, .y = 6, .w = su.u.w - 16, .h = 38 };
    su.woodPanel(bar);
    var x: f32 = bar.x + 10;
    const by = bar.y + 7;
    su.u.label(x, bar.y + bar.h * 0.5, 13.5, .left, widgets.col_text, "月光 · 解剖雕刻台");
    x += 126;
    if (su.pillButton(.{ .x = x, .y = by, .w = 56, .h = 24 }, if (st.left_open) "参数◀" else "参数▶", st.left_open, widgets.col_sprout, 11.0)) st.left_open = !st.left_open;
    x += 62;

    for ([4]struct { lbl: []const u8, ptr: *bool, acc: Color }{ .{ .lbl = "骨", .ptr = &st.layers.bone, .acc = acc_bone }, .{ .lbl = "肌", .ptr = &st.layers.muscle, .acc = acc_muscle }, .{ .lbl = "脂", .ptr = &st.layers.fat, .acc = acc_fat }, .{ .lbl = "脉", .ptr = &st.layers.vessel, .acc = acc_vessel } }, 0..) |lb, i| {
        if (su.pillButton(.{ .x = x, .y = by, .w = 34, .h = 24 }, lb.lbl, lb.ptr.*, lb.acc, 11.5)) lb.ptr.* = !lb.ptr.*;
        x += if (i == 3) @as(f32, 42) else 38;
    }

    if (su.pillButton(.{ .x = x, .y = by, .w = 78, .h = 24 }, ([4][]const u8{ "隐藏表皮", "实体表皮", "透视玻璃皮", "对半剥皮" })[@backingInt(st.layers.skin)], st.layers.skin != .none, acc_skin, 11.0)) {
        st.layers.skin = @fromBackingInt(@intCast((@backingInt(st.layers.skin) + 1) % 4));
    }
    x += 86;

    pillSelect(su, x, by, 44, 24, 47, stage3d.ViewMode, &.{ .{ .toon, "3渲2" }, .{ .clay, "泥塑" }, .{ .zebra, "斑马" }, .{ .wire_clay, "线框" }, .{ .shade_normal, "法线" }, .{ .silhouette, "剪影" } }, &st.mode, widgets.col_sprout, 11.0, null);
    x += 6 * 47;
    if (su.pillButton(.{ .x = x + 6, .y = by, .w = 72, .h = 24 }, "特效贴图", st.page == .vfx, widgets.col_honey, 11.0)) st.page = if (st.page == .vfx) .anatomy else .vfx;

    const right_x = bar.x + bar.w - 62;
    if (su.pillButton(.{ .x = right_x, .y = by, .w = 54, .h = 24 }, if (st.right_open) "审计▶" else "审计◀", st.right_open, widgets.col_sprout, 11.0)) st.right_open = !st.right_open;
    if (su.pillButton(.{ .x = right_x - 122, .y = by, .w = 114, .h = 24 }, if (st.process.active) "✦ 雕刻过程:开" else "✦ 雕刻过程:关", st.process.active, acc_proc, 11.5)) {
        st.process.active = !st.process.active;
        if (st.process.active) {
            st.process_playing = false;
            if (st.process.stage == .styled_final) st.process.stage = .bones;
            st.process.progress = 1.0;
        }
        st.dirty_overlay = true;
    }
}

const ItemSpec = struct { kind: enum { sec, sld, tog }, key: []const u8 = "", lbl: []const u8, field: []const u8 = "", lo: f32 = 0, hi: f32 = 1, fmt: []const u8 = "{d:.2}x", mult: f32 = 1.0 };
const RowCur = struct { su: *StudioUi, y: *f32, cx: f32, cw: f32, top: f32, bot: f32 };

fn rowVis(r: RowCur, h: f32) bool {
    return r.y.* >= r.top - 2 and r.y.* + h <= r.bot + 2;
}
fn rowSec(r: RowCur, title: []const u8, acc: Color) void {
    if (rowVis(r, 18)) r.su.sectionHeader(.{ .x = r.cx, .y = r.y.*, .w = r.cw, .h = 18 }, title, acc);
    r.y.* += 20;
}
fn rowSld(r: RowCur, key: []const u8, lbl: []const u8, val: *f32, lo: f32, hi: f32, comptime fmt: []const u8, mult: f32, acc: Color) void {
    if (rowVis(r, 31)) _ = r.su.slider(.{ .x = r.cx, .y = r.y.*, .w = r.cw, .h = 31 }, key, lbl, val, lo, hi, fmt, mult, acc);
    r.y.* += 34;
}
fn emitItems(r: RowCur, grp: anytype, comptime items: []const ItemSpec, acc: Color, tog_acc: Color, imm: *bool) void {
    inline for (items) |it| switch (it.kind) {
        .sec => rowSec(r, it.lbl, acc),
        .sld => rowSld(r, it.key, it.lbl, &@field(grp.*, it.field), it.lo, it.hi, it.fmt, it.mult, acc),
        .tog => {
            if (rowVis(r, 26) and r.su.toggleRow(.{ .x = r.cx, .y = r.y.*, .w = r.cw, .h = 26 }, it.lbl, &@field(grp.*, it.field), tog_acc)) imm.* = true;
            r.y.* += 31;
        },
    };
}

fn drawLeftInspector(su: *StudioUi, st: *StudioState) void {
    const px: f32 = 8;
    const py: f32 = 50;
    const pw: f32 = 286;
    const ph: f32 = su.u.h - py - 8;
    su.woodPanel(.{ .x = px, .y = py, .w = pw, .h = ph });

    const tab_w = (pw - 36) / 5.0;
    for ([5][]const u8{ "全局", "骨骼", "肌肉", "脂肪", "皮肤" }, 0..) |tlbl, ti| {
        const tb: ParamTab = @fromBackingInt(@intCast(ti));
        if (su.pillButton(.{ .x = px + 10 + @as(f32, @floatFromInt(ti)) * (tab_w + 4), .y = py + 10, .w = tab_w, .h = 24 }, tlbl, st.active_tab == tb, tab_accents[ti], 11.5)) st.active_tab = tb;
    }
    const banner: Rect = .{ .x = px + 10, .y = py + 40, .w = pw - 20, .h = 24 };
    su.subCard(banner);
    const hints = [5][]const u8{
        "ANSUR II 人体基线 -> 驱动 L1–L5 全链路",
        "改骨骼 -> 新骨皮质锚点 -> 重附 L2 肌与 L3 脂",
        "改肌肉 -> 锁附 L1 骨面 -> 更新 L3 脂肪外表面",
        "改脂肪 -> 采样 L1骨+L2肌外表面沿法线抬升",
        "改皮肤 -> 仅重跑 L5 弹性真皮膜物理包覆",
    };
    const tab_i = @backingInt(st.active_tab);
    su.u.label(banner.x + 8, banner.y + 12, 10.5, .left, tab_accents[tab_i], hints[tab_i]);

    const body_top: f32 = py + 70;
    const body_bot: f32 = py + ph - 40;
    if (su.u.hover(.{ .x = px + 8, .y = body_top, .w = pw - 16, .h = body_bot - body_top }) and @abs(su.in.scroll_y) > 1e-4) {
        st.tab_scroll[tab_i] -= su.in.scroll_y * 28.0;
        su.in.scroll_y = 0.0;
    }

    var y = body_top - st.tab_scroll[tab_i];
    const cx = px + 12;
    const cw = pw - 24;
    const prev_commit = su.in.slider_committed;
    var immediate_dirty = false;
    const rh: RowCur = .{ .su = su, .y = &y, .cx = cx, .cw = cw, .top = body_top, .bot = body_bot };

    switch (st.active_tab) {
        .global => {
            rowSec(rh, "ANSUR II 体型预设", widgets.col_sprout);
            const presets = [8]params_mod.PresetId{ .anime_teen, .real_female, .real_male, .high_fat, .elder_lax, .real_child, .anime_male, .anime_petite };
            const btn_w = (cw - 6) * 0.5;
            for (presets, 0..) |pr, pi| {
                if (rowVis(rh, 24) and su.pillButton(.{ .x = cx + @as(f32, @floatFromInt(pi % 2)) * (btn_w + 6), .y = y, .w = btn_w, .h = 24 }, pr.label(), st.params.preset == pr, widgets.col_honey, 11.0)) st.selectPreset(pr);
                if (pi % 2 == 1) y += 28;
            }
            y += 2;
            rowSec(rh, "姿态与比例", widgets.col_sprout);
            if (rowVis(rh, 24)) pillSelect(su, cx, y, btn_w, 24, btn_w + 6, pose_mod.PoseKind, &.{ .{ .contrapposto, "古典站姿 (IK)" }, .{ .a_pose, "标准 A-Pose" } }, &st.pose, widgets.col_sprout, 11.0, &immediate_dirty);
            y += 30;
            emitItems(rh, &st.params.global, &.{
                .{ .kind = .sld, .key = "g_sex", .lbl = "性别骨相 (女→男)", .field = "sex", .lo = 0.0, .hi = 1.0, .fmt = "{d:.0}%", .mult = 100.0 },
                .{ .kind = .sld, .key = "g_sty", .lbl = "写实 → 二次元风格", .field = "stylize_anime", .lo = 0.0, .hi = 1.0, .fmt = "{d:.0}%", .mult = 100.0 },
                .{ .kind = .sld, .key = "g_ht", .lbl = "身高缩放倍率", .field = "height_scale", .lo = 0.85, .hi = 1.20 },
                .{ .kind = .sld, .key = "g_hd", .lbl = "头身大小倍率", .field = "head_scale", .lo = 0.80, .hi = 1.28 },
                .{ .kind = .sld, .key = "g_leg", .lbl = "下肢长度比例", .field = "leg_ratio", .lo = 0.85, .hi = 1.18 },
                .{ .kind = .sld, .key = "g_arm", .lbl = "上肢长度比例", .field = "arm_ratio", .lo = 0.85, .hi = 1.18 },
                .{ .kind = .sld, .key = "g_ap", .lbl = "手臂 A-Pose 外展角", .field = "arm_a_pose_deg", .lo = 10.0, .hi = 48.0, .fmt = "{d:.0}°" },
            }, widgets.col_sprout, widgets.col_sprout, &immediate_dirty);
        },
        .bone => emitItems(rh, &st.params.bone, &.{
            .{ .kind = .sec, .lbl = "骨量与躯干骨架" },
            .{ .kind = .sld, .key = "b_rob", .lbl = "骨皮质粗壮度 / 骨量", .field = "robustness", .lo = 0.65, .hi = 1.50 },
            .{ .kind = .sld, .key = "b_sh", .lbl = "肩宽 / 锁骨与肩胛展幅", .field = "shoulder_width", .lo = 0.75, .hi = 1.35 },
            .{ .kind = .sld, .key = "b_rw", .lbl = "胸廓横向宽度 (12肋)", .field = "ribcage_width", .lo = 0.75, .hi = 1.35 },
            .{ .kind = .sld, .key = "b_rd", .lbl = "胸廓前后厚度", .field = "ribcage_depth", .lo = 0.75, .hi = 1.35 },
            .{ .kind = .sld, .key = "b_pw", .lbl = "骨盆宽度 / 髂嵴与髋距", .field = "pelvis_width", .lo = 0.75, .hi = 1.35 },
            .{ .kind = .sld, .key = "b_pt", .lbl = "骨盆前倾角", .field = "pelvis_tilt_deg", .lo = -5.0, .hi = 20.0, .fmt = "{d:.1}°" },
            .{ .kind = .sld, .key = "b_sp", .lbl = "脊柱生理 S 曲度", .field = "spine_lordosis", .lo = 0.35, .hi = 1.85 },
            .{ .kind = .sld, .key = "b_cl", .lbl = "锁骨 S 弧度与凸显", .field = "clavicle_curve", .lo = 0.35, .hi = 1.85 },
            .{ .kind = .sec, .lbl = "颅颈与关节骨骺" },
            .{ .kind = .sld, .key = "b_cw", .lbl = "颅骨宽窄倍率", .field = "cranium_width", .lo = 0.80, .hi = 1.25 },
            .{ .kind = .sld, .key = "b_jw", .lbl = "下颌角宽度", .field = "jaw_width", .lo = 0.70, .hi = 1.30 },
            .{ .kind = .sld, .key = "b_nl", .lbl = "颈椎长度 (C1–C7)", .field = "neck_length", .lo = 0.72, .hi = 1.35 },
            .{ .kind = .sld, .key = "b_ni", .lbl = "颈椎前倾", .field = "neck_incline_deg", .lo = 0.0, .hi = 18.0, .fmt = "{d:.1}°" },
            .{ .kind = .sld, .key = "b_jf", .lbl = "关节骨骺 / 髁踝膨大", .field = "joint_flare", .lo = 0.75, .hi = 1.40 },
        }, acc_bone, acc_bone, &immediate_dirty),
        .muscle => emitItems(rh, &st.params.muscle, &.{
            .{ .kind = .sec, .lbl = "L1→L2 骨面吸附约束" },
            .{ .kind = .tog, .lbl = "骨皮质自动吸附 (BVH)", .field = "snap_to_bone" },
            .{ .kind = .sld, .key = "m_clr", .lbl = "绕凸骨包裹防穿间隙", .field = "bone_clearance_mm", .lo = 0.2, .hi = 5.5, .fmt = "{d:.1}mm" },
            .{ .kind = .sec, .lbl = "肌腹与肌腱形态" },
            .{ .kind = .sld, .key = "m_mass", .lbl = "全局肌肉量 (PCSA)", .field = "mass", .lo = 0.45, .hi = 1.75 },
            .{ .kind = .sld, .key = "m_blg", .lbl = "肌腹外凸饱满度", .field = "belly_bulge", .lo = 0.50, .hi = 1.65 },
            .{ .kind = .sld, .key = "m_wid", .lbl = "肌腹横向展宽", .field = "belly_width", .lo = 0.65, .hi = 1.45 },
            .{ .kind = .sld, .key = "m_def", .lbl = "肌肉分块棱角刻画", .field = "definition", .lo = 0.0, .hi = 1.0, .fmt = "{d:.0}%", .mult = 100.0 },
            .{ .kind = .sld, .key = "m_mtj", .lbl = "肌腱移行带 MTJ 偏移", .field = "tendon_bias", .lo = -0.14, .hi = 0.16, .fmt = "{d:.2}" },
            .{ .kind = .sld, .key = "m_tsc", .lbl = "肌腱粗细倍率", .field = "tendon_scale", .lo = 0.65, .hi = 1.45 },
            .{ .kind = .sld, .key = "m_fas", .lbl = "羽状肌纤维浮雕深度", .field = "fascicle_relief", .lo = 0.0, .hi = 2.0 },
            .{ .kind = .sec, .lbl = "分区肌群独立调节" },
            .{ .kind = .sld, .key = "m_rhn", .lbl = "颅颈肌群倍率", .field = "region_head_neck", .lo = 0.50, .hi = 1.65 },
            .{ .kind = .sld, .key = "m_rtr", .lbl = "胸背躯干肌群倍率", .field = "region_torso", .lo = 0.50, .hi = 1.65 },
            .{ .kind = .sld, .key = "m_rar", .lbl = "肩臂肌群倍率", .field = "region_arm", .lo = 0.50, .hi = 1.65 },
            .{ .kind = .sld, .key = "m_rlg", .lbl = "臀腿肌群倍率", .field = "region_leg", .lo = 0.50, .hi = 1.65 },
        }, acc_muscle, widgets.col_good, &immediate_dirty),
        .fat => emitItems(rh, &st.params.fat, &.{
            .{ .kind = .sec, .lbl = "L2→L3 肌膜表面附着" },
            .{ .kind = .tog, .lbl = "吸附新肌肉/骨骼外表面", .field = "snap_to_muscle" },
            .{ .kind = .sld, .key = "f_off", .lbl = "浅筋膜外法线抬升偏置", .field = "surface_offset_mm", .lo = 0.0, .hi = 12.0, .fmt = "{d:.1}mm" },
            .{ .kind = .sec, .lbl = "全身脂肪分布" },
            .{ .kind = .sld, .key = "f_pct", .lbl = "体脂率 Body Fat %", .field = "body_fat_pct", .lo = 0.06, .hi = 0.45, .fmt = "{d:.1}%", .mult = 100.0 },
            .{ .kind = .sld, .key = "f_gyn", .lbl = "雌雄分布倾向 (男→女)", .field = "gynoid_bias", .lo = 0.0, .hi = 1.0, .fmt = "{d:.0}%", .mult = 100.0 },
            .{ .kind = .sld, .key = "f_sft", .lbl = "脂肪垫摊展柔和度", .field = "pad_softness", .lo = 0.50, .hi = 1.65 },
            .{ .kind = .sec, .lbl = "分区脂肪垫独立调节" },
            .{ .kind = .sld, .key = "f_buc", .lbl = "面颊 / 颧部颊脂垫", .field = "buccal", .lo = 0.0, .hi = 2.0 },
            .{ .kind = .sld, .key = "f_mam", .lbl = "乳腺与胸部脂肪囊", .field = "mammary", .lo = 0.0, .hi = 2.0 },
            .{ .kind = .sld, .key = "f_abd", .lbl = "腹部与侧腰脂肪垫", .field = "abdominal", .lo = 0.0, .hi = 2.0 },
            .{ .kind = .sld, .key = "f_glu", .lbl = "臀部皮下脂肪垫", .field = "gluteal", .lo = 0.0, .hi = 2.0 },
            .{ .kind = .sld, .key = "f_lmb", .lbl = "大腿与上臂脂肪垫", .field = "limb", .lo = 0.0, .hi = 2.0 },
        }, acc_fat, widgets.col_good, &immediate_dirty),
        .skin => {
            emitItems(rh, &st.params.skin, &.{
                .{ .kind = .sec, .lbl = "L5 弹性真皮膜物理" },
                .{ .kind = .sld, .key = "s_tig", .lbl = "真皮张紧度 / 真空贴合", .field = "tightness", .lo = 0.0, .hi = 1.0, .fmt = "{d:.0}%", .mult = 100.0 },
                .{ .kind = .sld, .key = "s_lax", .lbl = "真皮松弛与重力垂坠", .field = "laxity", .lo = 0.0, .hi = 1.0, .fmt = "{d:.0}%", .mult = 100.0 },
                .{ .kind = .sld, .key = "s_bnd", .lbl = "真皮抗弯刚度 (皱→平)", .field = "bend_stiffness", .lo = 0.12, .hi = 0.95, .fmt = "{d:.0}%", .mult = 100.0 },
            }, acc_skin, widgets.col_sprout, &immediate_dirty);
            rowSld(rh, "s_xr", "X-Ray 玻璃皮透明度", &st.layers.xray_alpha, 0.15, 0.95, "{d:.0}%", 100.0, acc_vessel);
            rowSec(rh, "表现与毛发", acc_skin);
            if (rowVis(rh, 26) and su.toggleRow(.{ .x = cx, .y = y, .w = cw, .h = 26 }, "包含 3D 导引毛发", &st.params.skin.include_hair, widgets.col_sprout)) immediate_dirty = true;
            y += 31;
            if (rowVis(rh, 24)) {
                const bw = (cw - 8) / 3.0;
                pillSelect(su, cx, y, bw, 24, bw + 4, params_mod.StyleMode, &.{ .{ .anatomy_pure, "解剖裸皮" }, .{ .anatomy_study, "训练素模" }, .{ .anime_base, "二次元色" } }, &st.params.skin.style_mode, acc_skin, 10.5, &immediate_dirty);
            }
            y += 30;
        },
    }

    const content_h = (y + st.tab_scroll[tab_i]) - body_top;
    const max_scroll = @max(0.0, content_h - (body_bot - body_top));
    st.tab_scroll[tab_i] = std.math.clamp(st.tab_scroll[tab_i], 0.0, max_scroll);
    if (max_scroll > 2.0) {
        const sb_h = body_bot - body_top;
        const thumb_h = sb_h * std.math.clamp(sb_h / @max(content_h, 1.0), 0.14, 1.0);
        const thumb_y = body_top + (sb_h - thumb_h) * (st.tab_scroll[tab_i] / max_scroll);
        su.u.round(.{ .x = px + pw - 7, .y = body_top, .w = 3, .h = sb_h }, 1.5, widgets.col_slot, .{ 0, 0, 0, 0 }, 0);
        su.u.round(.{ .x = px + pw - 7, .y = thumb_y, .w = 3, .h = thumb_h }, 1.5, widgets.col_bark_hi, .{ 0, 0, 0, 0 }, 0);
    }

    if (immediate_dirty or (!prev_commit and su.in.slider_committed)) {
        st.dirty_mesh = true;
        st.dirty_overlay = true;
    } else if (st.live_drag_preview and su.in.any_slider_changed) st.dirty_preview = true;

    const foot_y = py + ph - 32;
    if (su.actionButton(.{ .x = px + 10, .y = foot_y, .w = 128, .h = 24 }, "重置本页参数", false)) st.resetCurrentTab();
    if (su.actionButton(.{ .x = px + pw - 138, .y = foot_y, .w = 128, .h = 24 }, "立即重雕管线", st.dirty_mesh)) {
        st.dirty_mesh = true;
        st.dirty_overlay = true;
    }
}

fn drawAuditCard(su: *StudioUi, x: f32, y: *f32, w: f32, h: f32, title: []const u8, tcol: Color, bcol: Color, comptime r_fmt: []const u8, r_args: anytype, sub_col: Color, comptime s_fmt: []const u8, s_args: anytype) void {
    su.subCard(.{ .x = x, .y = y.*, .w = w, .h = h });
    su.u.label(x + 8, y.* + 13, 10.5, .left, tcol, title);
    su.u.print(x + w - 8, y.* + 13, 10.0, .right, bcol, r_fmt, r_args);
    su.u.print(x + 8, y.* + 31, 10.5, .left, sub_col, s_fmt, s_args);
    y.* += h + 5;
}

fn drawRightTelemetry(su: *StudioUi, st: *StudioState, tel: *const TelemetryView) void {
    const rw: f32 = 248;
    const rx: f32 = su.u.w - rw - 8;
    const ry: f32 = 50;
    su.woodPanel(.{ .x = rx, .y = ry, .w = rw, .h = 432 });
    const x = rx + 10;
    const w = rw - 20;
    var y = ry + 12;

    su.sectionHeader(.{ .x = x, .y = y, .w = w, .h = 18 }, "因果依赖实测审计", widgets.col_honey);
    y += 22;
    const ts = tel.trace_stats;
    drawAuditCard(su, x, &y, w, 44, "L1 骨骼重雕锚点位移", acc_bone, if (ts.max_anchor_shift_mm > 0.5) widgets.col_honey else widgets.col_dim, "{d} 个骨标", .{ts.anchor_count}, widgets.col_text, "均移 {d:.1}mm  最大 {d:.1}mm", .{ ts.mean_anchor_shift_mm, ts.max_anchor_shift_mm });

    const m_ok = st.params.muscle.snap_to_bone and tel.attach_audit.max_gap_mm < 1.2;
    drawAuditCard(su, x, &y, w, 44, "L1→L2 肌肉骨皮质附着", acc_muscle, if (m_ok) widgets.col_good else widgets.col_bad, "{s}", .{if (st.params.muscle.snap_to_bone) "BVH锁定" else "吸附已关"}, if (m_ok) widgets.col_text else widgets.col_bad, "骨隙 均{d:.2}mm / 峰{d:.2}mm", .{ tel.attach_audit.meanGapMm(), tel.attach_audit.max_gap_mm });
    drawAuditCard(su, x, &y, w, 44, "L2→L3 脂肪肌膜外附着", acc_fat, if (st.params.fat.snap_to_muscle) widgets.col_good else widgets.col_bad, "{s}", .{if (st.params.fat.snap_to_muscle) "肌表锁定" else "吸附已关"}, widgets.col_text, "肌撑 {d} / 骨撑 {d} · 迁{d:.1}mm", .{ ts.fat_muscle_supported, ts.fat_bone_supported, ts.mean_fat_shift_mm });

    const tm = tel.timing;
    var pen_buf: [24]u8 = undefined;
    const l5: struct { Color, []const u8 } = if (tel.worker_busy) .{ widgets.col_honey, "◐ 后台雕刻中" } else if (tel.is_preview_lod1) .{ acc_vessel, "⚡ LOD1 预览" } else if (tel.skin_stale) .{ widgets.col_honey, "懒算极速中" } else .{ if (tel.wrap_pen_mm <= 0.01) widgets.col_good else widgets.col_bad, std.fmt.bufPrint(&pen_buf, "穿透 {d:.3}mm", .{tel.wrap_pen_mm}) catch "" };
    const card_y = y;
    drawAuditCard(su, x, &y, w, 56, "L5 真皮零穿与增量缓存", acc_skin, l5[0], "{s}", .{l5[1]}, widgets.col_dim, "最近重建: {s} ({d:.1}ms)", .{ @tagName(tm.stage_rebuilt), tm.total_ms });
    su.u.print(x + 8, card_y + 44, 10.0, .left, widgets.col_dim, "骨{d:.0} 肌{d:.0} 脂{d:.1} 皮{d:.0}ms · 边{d}", .{ tm.bone_ms, tm.muscle_ms, tm.fat_ms, tm.skin_ms, tel.non_manifold_edges });

    su.sectionHeader(.{ .x = x, .y = y, .w = w, .h = 18 }, "并行加速引擎", acc_vessel);
    y += 22;
    const half_w = (w - 6) * 0.5;
    var cpu_lbl_buf: [24]u8 = undefined;
    const cpu_lbl = std.fmt.bufPrint(&cpu_lbl_buf, "{d}核 CPU (极速)", .{tel.thread_count}) catch "多核 CPU";
    pillSelect(su, x, y, half_w, 22, half_w + 6, state_mod.ComputeBackend, &.{ .{ .cpu24, cpu_lbl }, .{ .gpu_compute, "Vulkan GPU" } }, &st.backend, widgets.col_good, 10.0, &st.dirty_mesh);
    y += 26;
    _ = su.toggleRow(.{ .x = x, .y = y, .w = w, .h = 24 }, "拖拽实时 LOD1 预览", &st.live_drag_preview, widgets.col_sprout);
    y += 30;

    su.sectionHeader(.{ .x = x, .y = y, .w = w, .h = 18 }, "视角聚焦与导出", widgets.col_sprout);
    y += 22;
    const bw = (w - 8) / 3.0;
    for ([6]struct { StudioState.FocusTarget, []const u8, Color }{ .{ .body, "全身", widgets.col_sprout }, .{ .face, "面部", widgets.col_sprout }, .{ .shoulder, "肩胸", widgets.col_sprout }, .{ .wrist, "手腕", widgets.col_sprout }, .{ .sole, "足踝", widgets.col_sprout }, .{ .reset, "重置", widgets.col_honey } }, 0..) |fc, fi| {
        if (su.pillButton(.{ .x = x + @as(f32, @floatFromInt(fi % 3)) * (bw + 4), .y = y + @as(f32, @floatFromInt(fi / 3)) * 26.0, .w = bw, .h = 22 }, fc[1], false, fc[2], 10.5)) st.focusCamera(fc[0]);
    }
    su.u.label(x + 2, y + 60, 9.5, .left, widgets.col_dim, "左拖环绕 · 右拖光源 · 滚轮缩放");
}

fn drawProcessDock(su: *StudioUi, st: *StudioState) void {
    const dx: f32 = if (st.left_open) 302 else 16;
    const dock_w = @max(580.0, su.u.w - dx - 16);
    const dy = su.u.h - 112;
    su.woodPanel(.{ .x = dx, .y = dy, .w = dock_w, .h = 104 });

    const cur_i = @backingInt(st.process.stage);
    const pill_w = (dock_w - 48) / 8.0;
    for (0..8) |si| {
        const sg: SculptStage = @fromBackingInt(@intCast(si));
        const acc = if (si == cur_i) acc_proc else if (si < cur_i) widgets.col_good else widgets.col_dim;
        if (su.pillButton(.{ .x = dx + 10 + @as(f32, @floatFromInt(si)) * (pill_w + 4), .y = dy + 8, .w = pill_w, .h = 24 }, sg.shortLabel(), si <= cur_i, acc, 10.0)) st.setProcessStage(sg, if (si == cur_i) st.process.progress else 1.0);
    }

    const r2_y = dy + 38;
    var x = dx + 10;
    if (su.pillButton(.{ .x = x, .y = r2_y, .w = 62, .h = 24 }, if (st.process_playing) "⏸ 暂停" else "▶ 播放", st.process_playing, acc_proc, 11.0)) {
        st.process_playing = !st.process_playing;
        if (st.process_playing and st.process.stage == .styled_final and st.process.progress >= 0.99) st.setProcessStage(.blueprint, 0.05);
    }
    x += 66;
    for ([2]struct { []const u8, usize }{ .{ "上一步", cur_i -| 1 }, .{ "下一步", @min(cur_i + 1, SculptStage.count - 1) } }) |nav| {
        if (su.pillButton(.{ .x = x, .y = r2_y, .w = 48, .h = 24 }, nav[0], false, widgets.col_sprout, 10.5)) {
            st.process_playing = false;
            st.setProcessStage(@fromBackingInt(@intCast(nav[1])), 1.0);
        }
        x += 52;
    }
    const spd_lbl = if (st.process_speed < 0.35) "0.5x" else if (st.process_speed > 0.85) "2.0x" else "1.0x";
    if (su.pillButton(.{ .x = x + 2, .y = r2_y, .w = 42, .h = 24 }, spd_lbl, false, widgets.col_sprout, 10.5)) st.process_speed = if (st.process_speed < 0.35) 0.55 else if (st.process_speed > 0.85) 0.28 else 1.15;
    x += 52;

    const xray_x = dx + dock_w - 86;
    const guide_x = xray_x - 88;
    if (su.pillButton(.{ .x = guide_x, .y = r2_y, .w = 82, .h = 24 }, "因果示意线", st.process.show_guides, widgets.col_good, 10.5)) {
        st.process.show_guides = !st.process.show_guides;
        st.dirty_overlay = true;
    }
    if (su.pillButton(.{ .x = xray_x, .y = r2_y, .w = 76, .h = 24 }, "透视叠加", st.process.xray_guides, acc_vessel, 10.5)) st.process.xray_guides = !st.process.xray_guides;

    const old_prog = st.process.progress;
    _ = su.slider(.{ .x = x, .y = r2_y - 4, .w = @max(110.0, guide_x - x - 12), .h = 28 }, "proc_prog", "本步雕刻进度", &st.process.progress, 0.02, 1.0, "{d:.0}%", 100.0, acc_proc);
    if (@abs(st.process.progress - old_prog) > 1e-4) {
        st.process_playing = false;
        st.dirty_overlay = true;
    }

    const r3_y = dy + 68;
    su.subCard(.{ .x = dx + 10, .y = r3_y, .w = dock_w - 20, .h = 28 });
    su.u.label(dx + 18, r3_y + 14, 10.5, .left, widgets.col_text, st.process.stage.causalNote());
    if (dock_w > 860) {
        var lx = dx + dock_w - 318;
        for ([5]struct { Color, []const u8 }{ .{ .{ 0.22, 0.82, 0.95, 1 }, "基准/纠偏" }, .{ acc_bone, "新骨锚" }, .{ .{ 0.18, 0.92, 0.46, 1 }, "肌起" }, .{ .{ 1.0, 0.46, 0.16, 1 }, "肌止" }, .{ acc_fat, "肌表→脂" } }) |dot| lx = su.colorDotLabel(lx, r3_y + 14, dot[0], dot[1]) + 4;
    }
}
