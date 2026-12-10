//! Studio Interactive Director Panels (`ui/panel.zig`).
//! Renders ALL controls using the main game's native UI engine (`ui_kit` + `ui/widgets.zig`):
//!   1. Top Compact Toolbar: Layer Toggles, Skin Peel Mode, View Mode, and [Sculpt Process] Master Switch
//!   2. Left Parametric Sculpting Workbench: Full Global / L1 Bone / L2 Muscle / L3 Fat / L5 Skin controls
//!   3. Right Live Causal Audit HUD: Real-time Anchor Displacement, Bone-Muscle Gap, Muscle-Fat Attachment & Timings
//!   4. Bottom Sculpt-Process Timeline & Causal Explainer: 8-Stage Playback, Sub-Progress Scrubber, Provenance Legend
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

pub const TelemetryView = struct {
    trace_stats: trace_mod.TraceStats = .{},
    timing: character.RebuildTiming = .{},
    attach_audit: ba.AttachmentAudit = .{},
    wrap_pen_mm: f32 = 0.0,
    non_manifold_edges: usize = 0,
    skin_stale: bool = false,
    worker_busy: bool = false,
    is_preview_lod1: bool = false,
    thread_count: usize = 1,
    gpu_ready: bool = false,

    pub fn fromPipeline(pipe: *const character.CharacterPipeline) TelemetryView {
        const b = pipe.built;
        return .{
            .trace_stats = pipe.trace.stats,
            .timing = pipe.last_timing,
            .attach_audit = if (b) |ch| ch.attach_audit else pipe.muscle_audit,
            .wrap_pen_mm = if (b) |ch| ch.wrap.max_penetration_mm else pipe.wrap_stats_cache.max_penetration_mm,
            .non_manifold_edges = if (b) |ch| ch.manifold.non_manifold_edges else pipe.manifold.non_manifold_edges,
            .skin_stale = pipe.skin_stale,
            .thread_count = jobs.threadCount(),
        };
    }

    pub fn fromWorker(w: *const async_worker.AsyncSculptWorker) TelemetryView {
        const s = w.snapshot();
        return .{
            .trace_stats = s.trace_stats,
            .timing = s.timing,
            .attach_audit = s.attach_audit,
            .wrap_pen_mm = s.wrap_pen_mm,
            .non_manifold_edges = s.non_manifold_edges,
            .skin_stale = s.skin_stale,
            .worker_busy = w.isBusy(),
            .is_preview_lod1 = s.is_preview_lod1,
            .thread_count = jobs.threadCount(),
            .gpu_ready = s.gpu_ready,
        };
    }
};

// Semantic accent hues harmonised with the game's forest UI palette
const acc_bone: Color = .{ 0.92, 0.80, 0.46, 1.0 };
const acc_muscle: Color = .{ 0.92, 0.42, 0.36, 1.0 };
const acc_fat: Color = .{ 0.94, 0.72, 0.28, 1.0 };
const acc_vessel: Color = .{ 0.42, 0.72, 0.98, 1.0 };
const acc_skin: Color = widgets.col_sprout;
const acc_proc: Color = widgets.col_honey;

pub fn draw(
    su: *StudioUi,
    st: *StudioState,
    tel: *const TelemetryView,
) void {
    drawTopBar(su, st);
    if (st.page == .vfx) return vfx_page.draw(su, st, su.u.s.uniform.sun[3]);
    if (st.left_open) drawLeftInspector(su, st);
    if (st.right_open) drawRightTelemetry(su, st, tel);
    if (st.process.active) drawProcessDock(su, st);
}

fn drawTopBar(su: *StudioUi, st: *StudioState) void {
    const bar_h: f32 = 38;
    const bar: Rect = .{ .x = 8, .y = 6, .w = su.u.w - 16, .h = bar_h };
    su.woodPanel(bar);

    var x: f32 = bar.x + 10;
    const cy = bar.y + bar.h * 0.5;
    su.u.label(x, cy, 13.5, .left, widgets.col_text, "月光 · 解剖雕刻台");
    x += 126;

    // Left panel toggle
    if (su.pillButton(.{ .x = x, .y = bar.y + 7, .w = 56, .h = 24 }, if (st.left_open) "参数◀" else "参数▶", st.left_open, widgets.col_sprout, 11.0)) {
        st.left_open = !st.left_open;
    }
    x += 62;

    // Layer peel toggles (Q/W/E/T + Y)
    if (su.pillButton(.{ .x = x, .y = bar.y + 7, .w = 34, .h = 24 }, "骨", st.layers.bone, acc_bone, 11.5)) st.layers.bone = !st.layers.bone;
    x += 38;
    if (su.pillButton(.{ .x = x, .y = bar.y + 7, .w = 34, .h = 24 }, "肌", st.layers.muscle, acc_muscle, 11.5)) st.layers.muscle = !st.layers.muscle;
    x += 38;
    if (su.pillButton(.{ .x = x, .y = bar.y + 7, .w = 34, .h = 24 }, "脂", st.layers.fat, acc_fat, 11.5)) st.layers.fat = !st.layers.fat;
    x += 38;
    if (su.pillButton(.{ .x = x, .y = bar.y + 7, .w = 34, .h = 24 }, "脉", st.layers.vessel, acc_vessel, 11.5)) st.layers.vessel = !st.layers.vessel;
    x += 42;

    if (su.pillButton(.{ .x = x, .y = bar.y + 7, .w = 78, .h = 24 }, st.layers.skin.label(), st.layers.skin != .none, acc_skin, 11.0)) {
        st.layers.skin = switch (st.layers.skin) {
            .opaque_skin => .xray_glass,
            .xray_glass => .split_ecorche,
            .split_ecorche => .none,
            .none => .opaque_skin,
        };
    }
    x += 86;

    // View mode quick selector
    const modes = [_]struct { m: stage3d.ViewMode, lbl: []const u8 }{
        .{ .m = .toon, .lbl = "3渲2" },
        .{ .m = .clay, .lbl = "泥塑" },
        .{ .m = .zebra, .lbl = "斑马" },
        .{ .m = .wire_clay, .lbl = "线框" },
        .{ .m = .shade_normal, .lbl = "法线" },
        .{ .m = .silhouette, .lbl = "剪影" },
    };
    for (modes) |it| {
        if (su.pillButton(.{ .x = x, .y = bar.y + 7, .w = 44, .h = 24 }, it.lbl, st.mode == it.m, widgets.col_sprout, 11.0)) {
            st.mode = it.m;
        }
        x += 47;
    }

    if (su.pillButton(.{ .x = x + 6, .y = bar.y + 7, .w = 72, .h = 24 }, "特效贴图", st.page == .vfx, widgets.col_honey, 11.0)) {
        st.page = if (st.page == .vfx) .anatomy else .vfx;
    }

    // Right side: Master [Sculpt Process] switch + Right Audit HUD toggle
    const right_btn_w: f32 = 54;
    const right_x = bar.x + bar.w - right_btn_w - 8;
    if (su.pillButton(.{ .x = right_x, .y = bar.y + 7, .w = right_btn_w, .h = 24 }, if (st.right_open) "审计▶" else "审计◀", st.right_open, widgets.col_sprout, 11.0)) {
        st.right_open = !st.right_open;
    }

    const proc_w: f32 = 114;
    const proc_x = right_x - proc_w - 8;
    const proc_lbl = if (st.process.active) "✦ 雕刻过程:开" else "✦ 雕刻过程:关";
    if (su.pillButton(.{ .x = proc_x, .y = bar.y + 7, .w = proc_w, .h = 24 }, proc_lbl, st.process.active, acc_proc, 11.5)) {
        st.process.active = !st.process.active;
        if (st.process.active) {
            st.process_playing = false;
            if (st.process.stage == .styled_final) st.process.stage = .bones;
            st.process.progress = 1.0;
        }
        st.dirty_overlay = true;
    }
}

fn drawLeftInspector(su: *StudioUi, st: *StudioState) void {
    const px: f32 = 8;
    const py: f32 = 50;
    const pw: f32 = 286;
    const ph: f32 = su.u.h - py - 8;
    const panel: Rect = .{ .x = px, .y = py, .w = pw, .h = ph };
    su.woodPanel(panel);

    // 5 Category Tabs across top of inspector
    const tabs = [_]ParamTab{ .global, .bone, .muscle, .fat, .skin };
    const tab_gap: f32 = 4;
    const tab_w = (pw - 20 - tab_gap * 4) / 5.0;
    const tab_accents = [5]Color{ widgets.col_sprout, acc_bone, acc_muscle, acc_fat, acc_skin };
    for (tabs, 0..) |tb, ti| {
        const tx = px + 10 + @as(f32, @floatFromInt(ti)) * (tab_w + tab_gap);
        if (su.pillButton(.{ .x = tx, .y = py + 10, .w = tab_w, .h = 24 }, tb.label(), st.active_tab == tb, tab_accents[ti], 11.5)) {
            st.active_tab = tb;
        }
    }

    // Causal reminder banner for active layer
    const banner: Rect = .{ .x = px + 10, .y = py + 40, .w = pw - 20, .h = 24 };
    su.subCard(banner);
    const hint = switch (st.active_tab) {
        .global => "ANSUR II 人体基线 -> 驱动 L1–L5 全链路",
        .bone => "改骨骼 -> 新骨皮质锚点 -> 重附 L2 肌与 L3 脂",
        .muscle => "改肌肉 -> 锁附 L1 骨面 -> 更新 L3 脂肪外表面",
        .fat => "改脂肪 -> 采样 L1骨+L2肌外表面沿法线抬升",
        .skin => "改皮肤 -> 仅重跑 L5 弹性真皮膜物理包覆",
    };
    su.u.label(banner.x + 8, banner.y + banner.h * 0.5, 10.5, .left, tab_accents[@intFromEnum(st.active_tab)], hint);

    // Scrollable parameter body (clipped cleanly by skipping rows outside [body_top, body_bot])
    const body_top: f32 = py + 70;
    const body_bot: f32 = py + ph - 40;
    const body_rect: Rect = .{ .x = px + 8, .y = body_top, .w = pw - 16, .h = body_bot - body_top };
    const tab_i = @intFromEnum(st.active_tab);

    // Handle mouse wheel scroll inside left panel
    if (su.u.hover(body_rect) and @abs(su.in.scroll_y) > 1e-4) {
        st.tab_scroll[tab_i] -= su.in.scroll_y * 28.0;
        su.in.scroll_y = 0.0;
    }

    var y = body_top - st.tab_scroll[tab_i];
    const cx = px + 12;
    const cw = pw - 24;
    const prev_commit = su.in.slider_committed;
    var immediate_dirty = false;

    const RowHelper = struct {
        su: *StudioUi,
        y: *f32,
        cx: f32,
        cw: f32,
        top: f32,
        bot: f32,

        fn visible(self: @This(), h: f32) bool {
            return self.y.* >= self.top - 2 and self.y.* + h <= self.bot + 2;
        }
        fn section(self: @This(), title: []const u8, acc: Color) void {
            const h: f32 = 18;
            if (self.visible(h)) self.su.sectionHeader(.{ .x = self.cx, .y = self.y.*, .w = self.cw, .h = h }, title, acc);
            self.y.* += h + 2;
        }
        fn slider(self: @This(), key: []const u8, lbl: []const u8, val: *f32, lo: f32, hi: f32, comptime fmt: []const u8, mult: f32, acc: Color) void {
            const h: f32 = 31;
            if (self.visible(h)) {
                _ = self.su.slider(.{ .x = self.cx, .y = self.y.*, .w = self.cw, .h = h }, key, lbl, val, lo, hi, fmt, mult, acc);
            }
            self.y.* += h + 3;
        }
        fn toggle(self: @This(), lbl: []const u8, val: *bool, acc: Color) bool {
            const h: f32 = 26;
            var hit = false;
            if (self.visible(h)) {
                hit = self.su.toggleRow(.{ .x = self.cx, .y = self.y.*, .w = self.cw, .h = h }, lbl, val, acc);
            }
            self.y.* += h + 5;
            return hit;
        }
    };

    const rh: RowHelper = .{ .su = su, .y = &y, .cx = cx, .cw = cw, .top = body_top, .bot = body_bot };

    switch (st.active_tab) {
        .global => {
            rh.section("ANSUR II 体型预设", widgets.col_sprout);
            const presets = [_]params_mod.PresetId{ .anime_teen, .real_female, .real_male, .high_fat, .elder_lax, .real_child, .anime_male, .anime_petite };
            for (presets, 0..) |pr, pi| {
                const col = pi % 2;
                const btn_w = (cw - 6) * 0.5;
                if (col == 0 and rh.visible(24)) {
                    const bx = cx;
                    if (su.pillButton(.{ .x = bx, .y = y, .w = btn_w, .h = 24 }, pr.label(), st.params.preset == pr, widgets.col_honey, 11.0)) {
                        st.selectPreset(pr);
                    }
                    if (pi + 1 < presets.len) {
                        const pr2 = presets[pi + 1];
                        if (su.pillButton(.{ .x = bx + btn_w + 6, .y = y, .w = btn_w, .h = 24 }, pr2.label(), st.params.preset == pr2, widgets.col_honey, 11.0)) {
                            st.selectPreset(pr2);
                        }
                    }
                }
                if (col == 1 or pi + 1 == presets.len) y += 28;
            }
            y += 2;
            rh.section("姿态与比例", widgets.col_sprout);
            if (rh.visible(24)) {
                const bw = (cw - 6) * 0.5;
                if (su.pillButton(.{ .x = cx, .y = y, .w = bw, .h = 24 }, "古典站姿 (IK)", st.pose == .contrapposto, widgets.col_sprout, 11.0)) {
                    if (st.pose != .contrapposto) {
                        st.pose = .contrapposto;
                        immediate_dirty = true;
                    }
                }
                if (su.pillButton(.{ .x = cx + bw + 6, .y = y, .w = bw, .h = 24 }, "标准 A-Pose", st.pose == .a_pose, widgets.col_sprout, 11.0)) {
                    if (st.pose != .a_pose) {
                        st.pose = .a_pose;
                        immediate_dirty = true;
                    }
                }
            }
            y += 30;
            rh.slider("g_sex", "性别骨相 (女→男)", &st.params.global.sex, 0.0, 1.0, "{d:.0}%", 100.0, widgets.col_sprout);
            rh.slider("g_sty", "写实 → 二次元风格", &st.params.global.stylize_anime, 0.0, 1.0, "{d:.0}%", 100.0, widgets.col_sprout);
            rh.slider("g_ht", "身高缩放倍率", &st.params.global.height_scale, 0.85, 1.20, "{d:.2}x", 1.0, widgets.col_sprout);
            rh.slider("g_hd", "头身大小倍率", &st.params.global.head_scale, 0.80, 1.28, "{d:.2}x", 1.0, widgets.col_sprout);
            rh.slider("g_leg", "下肢长度比例", &st.params.global.leg_ratio, 0.85, 1.18, "{d:.2}x", 1.0, widgets.col_sprout);
            rh.slider("g_arm", "上肢长度比例", &st.params.global.arm_ratio, 0.85, 1.18, "{d:.2}x", 1.0, widgets.col_sprout);
            rh.slider("g_ap", "手臂 A-Pose 外展角", &st.params.global.arm_a_pose_deg, 10.0, 48.0, "{d:.0}°", 1.0, widgets.col_sprout);
        },
        .bone => {
            rh.section("骨量与躯干骨架", acc_bone);
            rh.slider("b_rob", "骨皮质粗壮度 / 骨量", &st.params.bone.robustness, 0.65, 1.50, "{d:.2}x", 1.0, acc_bone);
            rh.slider("b_sh", "肩宽 / 锁骨与肩胛展幅", &st.params.bone.shoulder_width, 0.75, 1.35, "{d:.2}x", 1.0, acc_bone);
            rh.slider("b_rw", "胸廓横向宽度 (12肋)", &st.params.bone.ribcage_width, 0.75, 1.35, "{d:.2}x", 1.0, acc_bone);
            rh.slider("b_rd", "胸廓前后厚度", &st.params.bone.ribcage_depth, 0.75, 1.35, "{d:.2}x", 1.0, acc_bone);
            rh.slider("b_pw", "骨盆宽度 / 髂嵴与髋距", &st.params.bone.pelvis_width, 0.75, 1.35, "{d:.2}x", 1.0, acc_bone);
            rh.slider("b_pt", "骨盆前倾角", &st.params.bone.pelvis_tilt_deg, -5.0, 20.0, "{d:.1}°", 1.0, acc_bone);
            rh.slider("b_sp", "脊柱生理 S 曲度", &st.params.bone.spine_lordosis, 0.35, 1.85, "{d:.2}x", 1.0, acc_bone);
            rh.slider("b_cl", "锁骨 S 弧度与凸显", &st.params.bone.clavicle_curve, 0.35, 1.85, "{d:.2}x", 1.0, acc_bone);
            rh.section("颅颈与关节骨骺", acc_bone);
            rh.slider("b_cw", "颅骨宽窄倍率", &st.params.bone.cranium_width, 0.80, 1.25, "{d:.2}x", 1.0, acc_bone);
            rh.slider("b_jw", "下颌角宽度", &st.params.bone.jaw_width, 0.70, 1.30, "{d:.2}x", 1.0, acc_bone);
            rh.slider("b_nl", "颈椎长度 (C1–C7)", &st.params.bone.neck_length, 0.72, 1.35, "{d:.2}x", 1.0, acc_bone);
            rh.slider("b_ni", "颈椎前倾", &st.params.bone.neck_incline_deg, 0.0, 18.0, "{d:.1}°", 1.0, acc_bone);
            rh.slider("b_jf", "关节骨骺 / 髁踝膨大", &st.params.bone.joint_flare, 0.75, 1.40, "{d:.2}x", 1.0, acc_bone);
        },
        .muscle => {
            rh.section("L1→L2 骨面吸附约束", acc_muscle);
            if (rh.toggle("骨皮质自动吸附 (BVH)", &st.params.muscle.snap_to_bone, widgets.col_good)) immediate_dirty = true;
            rh.slider("m_clr", "绕凸骨包裹防穿间隙", &st.params.muscle.bone_clearance_mm, 0.2, 5.5, "{d:.1}mm", 1.0, acc_muscle);
            rh.section("肌腹与肌腱形态", acc_muscle);
            rh.slider("m_mass", "全局肌肉量 (PCSA)", &st.params.muscle.mass, 0.45, 1.75, "{d:.2}x", 1.0, acc_muscle);
            rh.slider("m_blg", "肌腹外凸饱满度", &st.params.muscle.belly_bulge, 0.50, 1.65, "{d:.2}x", 1.0, acc_muscle);
            rh.slider("m_wid", "肌腹横向展宽", &st.params.muscle.belly_width, 0.65, 1.45, "{d:.2}x", 1.0, acc_muscle);
            rh.slider("m_def", "肌肉分块棱角刻画", &st.params.muscle.definition, 0.0, 1.0, "{d:.0}%", 100.0, acc_muscle);
            rh.slider("m_mtj", "肌腱移行带 MTJ 偏移", &st.params.muscle.tendon_bias, -0.14, 0.16, "{d:.2}", 1.0, acc_muscle);
            rh.slider("m_tsc", "肌腱粗细倍率", &st.params.muscle.tendon_scale, 0.65, 1.45, "{d:.2}x", 1.0, acc_muscle);
            rh.slider("m_fas", "羽状肌纤维浮雕深度", &st.params.muscle.fascicle_relief, 0.0, 2.0, "{d:.2}x", 1.0, acc_muscle);
            rh.section("分区肌群独立调节", acc_muscle);
            rh.slider("m_rhn", "颅颈肌群倍率", &st.params.muscle.region_head_neck, 0.50, 1.65, "{d:.2}x", 1.0, acc_muscle);
            rh.slider("m_rtr", "胸背躯干肌群倍率", &st.params.muscle.region_torso, 0.50, 1.65, "{d:.2}x", 1.0, acc_muscle);
            rh.slider("m_rar", "肩臂肌群倍率", &st.params.muscle.region_arm, 0.50, 1.65, "{d:.2}x", 1.0, acc_muscle);
            rh.slider("m_rlg", "臀腿肌群倍率", &st.params.muscle.region_leg, 0.50, 1.65, "{d:.2}x", 1.0, acc_muscle);
        },
        .fat => {
            rh.section("L2→L3 肌膜表面附着", acc_fat);
            if (rh.toggle("吸附新肌肉/骨骼外表面", &st.params.fat.snap_to_muscle, widgets.col_good)) immediate_dirty = true;
            rh.slider("f_off", "浅筋膜外法线抬升偏置", &st.params.fat.surface_offset_mm, 0.0, 12.0, "{d:.1}mm", 1.0, acc_fat);
            rh.section("全身脂肪分布", acc_fat);
            rh.slider("f_pct", "体脂率 Body Fat %", &st.params.fat.body_fat_pct, 0.06, 0.45, "{d:.1}%", 100.0, acc_fat);
            rh.slider("f_gyn", "雌雄分布倾向 (男→女)", &st.params.fat.gynoid_bias, 0.0, 1.0, "{d:.0}%", 100.0, acc_fat);
            rh.slider("f_sft", "脂肪垫摊展柔和度", &st.params.fat.pad_softness, 0.50, 1.65, "{d:.2}x", 1.0, acc_fat);
            rh.section("分区脂肪垫独立调节", acc_fat);
            rh.slider("f_buc", "面颊 / 颧部颊脂垫", &st.params.fat.buccal, 0.0, 2.0, "{d:.2}x", 1.0, acc_fat);
            rh.slider("f_mam", "乳腺与胸部脂肪囊", &st.params.fat.mammary, 0.0, 2.0, "{d:.2}x", 1.0, acc_fat);
            rh.slider("f_abd", "腹部与侧腰脂肪垫", &st.params.fat.abdominal, 0.0, 2.0, "{d:.2}x", 1.0, acc_fat);
            rh.slider("f_glu", "臀部皮下脂肪垫", &st.params.fat.gluteal, 0.0, 2.0, "{d:.2}x", 1.0, acc_fat);
            rh.slider("f_lmb", "大腿与上臂脂肪垫", &st.params.fat.limb, 0.0, 2.0, "{d:.2}x", 1.0, acc_fat);
        },
        .skin => {
            rh.section("L5 弹性真皮膜物理", acc_skin);
            rh.slider("s_tig", "真皮张紧度 / 真空贴合", &st.params.skin.tightness, 0.0, 1.0, "{d:.0}%", 100.0, acc_skin);
            rh.slider("s_lax", "真皮松弛与重力垂坠", &st.params.skin.laxity, 0.0, 1.0, "{d:.0}%", 100.0, acc_skin);
            rh.slider("s_bnd", "真皮抗弯刚度 (皱→平)", &st.params.skin.bend_stiffness, 0.12, 0.95, "{d:.0}%", 100.0, acc_skin);
            rh.slider("s_xr", "X-Ray 玻璃皮透明度", &st.layers.xray_alpha, 0.15, 0.95, "{d:.0}%", 100.0, acc_vessel);
            rh.section("表现与毛发", acc_skin);
            if (rh.toggle("包含 3D 导引毛发", &st.params.skin.include_hair, widgets.col_sprout)) immediate_dirty = true;
            if (rh.visible(24)) {
                const bw = (cw - 8) / 3.0;
                const smodes = [_]struct { m: params_mod.StyleMode, lbl: []const u8 }{
                    .{ .m = .anatomy_pure, .lbl = "解剖裸皮" },
                    .{ .m = .anatomy_study, .lbl = "训练素模" },
                    .{ .m = .anime_base, .lbl = "二次元色" },
                };
                for (smodes, 0..) |sm, si| {
                    if (su.pillButton(.{ .x = cx + @as(f32, @floatFromInt(si)) * (bw + 4), .y = y, .w = bw, .h = 24 }, sm.lbl, st.params.skin.style_mode == sm.m, acc_skin, 10.5)) {
                        if (st.params.skin.style_mode != sm.m) {
                            st.params.skin.style_mode = sm.m;
                            immediate_dirty = true;
                        }
                    }
                }
            }
            y += 30;
        },
    }

    // Clamp scroll offset cleanly to content height
    const content_h = (y + st.tab_scroll[tab_i]) - body_top;
    const max_scroll = @max(0.0, content_h - (body_bot - body_top));
    st.tab_scroll[tab_i] = std.math.clamp(st.tab_scroll[tab_i], 0.0, max_scroll);

    // Subtle scroll indicator bar on right edge when scrollable
    if (max_scroll > 2.0) {
        const sb_h = body_bot - body_top;
        const frac = std.math.clamp(sb_h / @max(content_h, 1.0), 0.14, 1.0);
        const thumb_h = sb_h * frac;
        const thumb_y = body_top + (sb_h - thumb_h) * (st.tab_scroll[tab_i] / max_scroll);
        su.u.round(.{ .x = px + pw - 7, .y = body_top, .w = 3, .h = sb_h }, 1.5, widgets.col_slot, .{ 0, 0, 0, 0 }, 0);
        su.u.round(.{ .x = px + pw - 7, .y = thumb_y, .w = 3, .h = thumb_h }, 1.5, widgets.col_bark_hi, .{ 0, 0, 0, 0 }, 0);
    }

    // Non-blocking async progressive rebuild:
    //   - During drag: trigger lightweight LOD1 background preview (Latest-Wins, zero UI stall!)
    //   - On slider release or toggle click: trigger full LOD2 background refinement!
    if (immediate_dirty or (!prev_commit and su.in.slider_committed)) {
        st.dirty_mesh = true;
        st.dirty_overlay = true;
    } else if (st.live_drag_preview and su.in.any_slider_changed) {
        st.dirty_preview = true;
    }

    // Bottom footer buttons inside left panel
    const foot_y = py + ph - 32;
    if (su.actionButton(.{ .x = px + 10, .y = foot_y, .w = 128, .h = 24 }, "重置本页参数", false)) {
        st.resetCurrentTab();
    }
    if (su.actionButton(.{ .x = px + pw - 138, .y = foot_y, .w = 128, .h = 24 }, "立即重雕管线", st.dirty_mesh)) {
        st.dirty_mesh = true;
        st.dirty_overlay = true;
    }
}

fn drawRightTelemetry(su: *StudioUi, st: *StudioState, tel: *const TelemetryView) void {
    const rw: f32 = 248;
    const rx: f32 = su.u.w - rw - 8;
    const ry: f32 = 50;
    const rh: f32 = 432;
    su.woodPanel(.{ .x = rx, .y = ry, .w = rw, .h = rh });

    const x = rx + 10;
    const w = rw - 20;
    var y = ry + 12;

    su.sectionHeader(.{ .x = x, .y = y, .w = w, .h = 18 }, "因果依赖实测审计", widgets.col_honey);
    y += 22;

    const ts = tel.trace_stats;

    // 1. L1 Bone Anchor Displacement
    su.subCard(.{ .x = x, .y = y, .w = w, .h = 44 });
    su.u.label(x + 8, y + 13, 10.5, .left, acc_bone, "L1 骨骼重雕锚点位移");
    su.u.print(x + w - 8, y + 13, 10.5, .right, if (ts.max_anchor_shift_mm > 0.5) widgets.col_honey else widgets.col_dim, "{d} 个骨标", .{ts.anchor_count});
    su.u.print(x + 8, y + 31, 10.5, .left, widgets.col_text, "均移 {d:.1}mm  最大 {d:.1}mm", .{ ts.mean_anchor_shift_mm, ts.max_anchor_shift_mm });
    y += 49;

    // 2. L1 -> L2 Muscle Attachment Audit
    su.subCard(.{ .x = x, .y = y, .w = w, .h = 44 });
    const gap_mean = tel.attach_audit.meanGapMm();
    const gap_max = tel.attach_audit.max_gap_mm;
    const m_ok = st.params.muscle.snap_to_bone and gap_max < 1.2;
    su.u.label(x + 8, y + 13, 10.5, .left, acc_muscle, "L1→L2 肌肉骨皮质附着");
    su.u.label(x + w - 8, y + 13, 10.0, .right, if (m_ok) widgets.col_good else widgets.col_bad, if (st.params.muscle.snap_to_bone) "BVH锁定" else "吸附已关");
    su.u.print(x + 8, y + 31, 10.5, .left, if (m_ok) widgets.col_text else widgets.col_bad, "骨隙 均{d:.2}mm / 峰{d:.2}mm", .{ gap_mean, gap_max });
    y += 49;

    // 3. L2 -> L3 Fat Surface Attachment Audit
    su.subCard(.{ .x = x, .y = y, .w = w, .h = 44 });
    su.u.label(x + 8, y + 13, 10.5, .left, acc_fat, "L2→L3 脂肪肌膜外附着");
    su.u.label(x + w - 8, y + 13, 10.0, .right, if (st.params.fat.snap_to_muscle) widgets.col_good else widgets.col_bad, if (st.params.fat.snap_to_muscle) "肌表锁定" else "吸附已关");
    su.u.print(x + 8, y + 31, 10.5, .left, widgets.col_text, "肌撑 {d} / 骨撑 {d} · 迁{d:.1}mm", .{ ts.fat_muscle_supported, ts.fat_bone_supported, ts.mean_fat_shift_mm });
    y += 49;

    // 4. L5 Skin Containment & Async Multithread/GPU Telemetry
    su.subCard(.{ .x = x, .y = y, .w = w, .h = 56 });
    const pen = tel.wrap_pen_mm;
    const non_m = tel.non_manifold_edges;
    su.u.label(x + 8, y + 13, 10.5, .left, acc_skin, "L5 真皮零穿与增量缓存");
    if (tel.worker_busy) {
        su.u.label(x + w - 8, y + 13, 10.0, .right, widgets.col_honey, "◐ 后台雕刻中");
    } else if (tel.is_preview_lod1) {
        su.u.label(x + w - 8, y + 13, 10.0, .right, acc_vessel, "⚡ LOD1 预览");
    } else if (tel.skin_stale) {
        su.u.label(x + w - 8, y + 13, 10.0, .right, widgets.col_honey, "懒算极速中");
    } else {
        su.u.print(x + w - 8, y + 13, 10.0, .right, if (pen <= 0.01) widgets.col_good else widgets.col_bad, "穿透 {d:.3}mm", .{pen});
    }
    const tm = tel.timing;
    su.u.print(x + 8, y + 29, 10.0, .left, widgets.col_dim, "最近重建: {s} ({d:.1}ms)", .{ @tagName(tm.stage_rebuilt), tm.total_ms });
    su.u.print(x + 8, y + 44, 10.0, .left, widgets.col_dim, "骨{d:.0} 肌{d:.0} 脂{d:.1} 皮{d:.0}ms · 边{d}", .{ tm.bone_ms, tm.muscle_ms, tm.fat_ms, tm.skin_ms, non_m });
    y += 61;

    // 5. High-Performance Compute Engine Controls (24-Thread CPU vs Vulkan GPU Compute + Live Drag LOD1)
    su.sectionHeader(.{ .x = x, .y = y, .w = w, .h = 18 }, "并行加速引擎", acc_vessel);
    y += 22;
    const half_w = (w - 6) * 0.5;
    var cpu_lbl_buf: [24]u8 = undefined;
    const cpu_lbl = std.fmt.bufPrint(&cpu_lbl_buf, "{d}核 CPU (极速)", .{tel.thread_count}) catch "多核 CPU";
    if (su.pillButton(.{ .x = x, .y = y, .w = half_w, .h = 22 }, cpu_lbl, st.backend == .cpu24, widgets.col_good, 10.0)) {
        if (st.backend != .cpu24) {
            st.backend = .cpu24;
            st.dirty_mesh = true;
        }
    }
    if (su.pillButton(.{ .x = x + half_w + 6, .y = y, .w = half_w, .h = 22 }, "Vulkan GPU", st.backend == .gpu_compute, acc_vessel, 10.0)) {
        if (st.backend != .gpu_compute) {
            st.backend = .gpu_compute;
            st.dirty_mesh = true;
        }
    }
    y += 26;
    _ = su.toggleRow(.{ .x = x, .y = y, .w = w, .h = 24 }, "拖拽实时 LOD1 预览", &st.live_drag_preview, widgets.col_sprout);
    y += 30;

    // 6. Camera Focus Shortcuts
    su.sectionHeader(.{ .x = x, .y = y, .w = w, .h = 18 }, "视角聚焦与导出", widgets.col_sprout);
    y += 22;
    const bw = (w - 8) / 3.0;
    if (su.pillButton(.{ .x = x, .y = y, .w = bw, .h = 22 }, "全身", false, widgets.col_sprout, 10.5)) st.focusCamera(.body);
    if (su.pillButton(.{ .x = x + bw + 4, .y = y, .w = bw, .h = 22 }, "面部", false, widgets.col_sprout, 10.5)) st.focusCamera(.face);
    if (su.pillButton(.{ .x = x + (bw + 4) * 2, .y = y, .w = bw, .h = 22 }, "肩胸", false, widgets.col_sprout, 10.5)) st.focusCamera(.shoulder);
    y += 26;
    if (su.pillButton(.{ .x = x, .y = y, .w = bw, .h = 22 }, "手腕", false, widgets.col_sprout, 10.5)) st.focusCamera(.wrist);
    if (su.pillButton(.{ .x = x + bw + 4, .y = y, .w = bw, .h = 22 }, "足踝", false, widgets.col_sprout, 10.5)) st.focusCamera(.sole);
    if (su.pillButton(.{ .x = x + (bw + 4) * 2, .y = y, .w = bw, .h = 22 }, "重置", false, widgets.col_honey, 10.5)) st.focusCamera(.reset);
    y += 28;
    su.u.label(x + 2, y + 6, 9.5, .left, widgets.col_dim, "左拖环绕 · 右拖光源 · 滚轮缩放");
}

fn drawProcessDock(su: *StudioUi, st: *StudioState) void {
    const left_pad: f32 = if (st.left_open) 302 else 16;
    const right_pad: f32 = 16;
    const dock_w = @max(580.0, su.u.w - left_pad - right_pad);
    const dock_h: f32 = 104;
    const dx = left_pad;
    const dy = su.u.h - dock_h - 8;
    const dock: Rect = .{ .x = dx, .y = dy, .w = dock_w, .h = dock_h };
    su.woodPanel(dock);

    // Row 1: 8 Causal Pipeline Stage Pills
    const stages = [_]SculptStage{
        .blueprint, .bones, .bone_anchors, .muscle_paths, .muscles, .fat_attach, .skin_wrap, .styled_final,
    };
    const cur_i = @intFromEnum(st.process.stage);
    const gap: f32 = 4;
    const pill_w = (dock_w - 20 - gap * 7) / 8.0;
    for (stages, 0..) |sg, si| {
        const px = dx + 10 + @as(f32, @floatFromInt(si)) * (pill_w + gap);
        const is_cur = (si == cur_i);
        const is_done = (si < cur_i);
        const acc = if (is_cur) acc_proc else if (is_done) widgets.col_good else widgets.col_dim;
        if (su.pillButton(.{ .x = px, .y = dy + 8, .w = pill_w, .h = 24 }, sg.shortLabel(), is_cur or is_done, acc, 10.0)) {
            st.setProcessStage(sg, if (is_cur) st.process.progress else 1.0);
        }
    }

    // Row 2: Playback buttons + Sub-stage progress slider + Causal Overlay toggles
    const r2_y = dy + 38;
    var x = dx + 10;
    if (su.pillButton(.{ .x = x, .y = r2_y, .w = 62, .h = 24 }, if (st.process_playing) "⏸ 暂停" else "▶ 播放", st.process_playing, acc_proc, 11.0)) {
        st.process_playing = !st.process_playing;
        if (st.process_playing and st.process.stage == .styled_final and st.process.progress >= 0.99) {
            st.setProcessStage(.blueprint, 0.05);
        }
    }
    x += 66;
    if (su.pillButton(.{ .x = x, .y = r2_y, .w = 48, .h = 24 }, "上一步", false, widgets.col_sprout, 10.5)) {
        st.process_playing = false;
        const prev_i = if (cur_i > 0) cur_i - 1 else 0;
        st.setProcessStage(@enumFromInt(prev_i), 1.0);
    }
    x += 52;
    if (su.pillButton(.{ .x = x, .y = r2_y, .w = 48, .h = 24 }, "下一步", false, widgets.col_sprout, 10.5)) {
        st.process_playing = false;
        const next_i = @min(cur_i + 1, SculptStage.count - 1);
        st.setProcessStage(@enumFromInt(next_i), 1.0);
    }
    x += 54;

    // Speed cycle button
    const spd_lbl = if (st.process_speed < 0.35) "0.5x" else if (st.process_speed > 0.85) "2.0x" else "1.0x";
    if (su.pillButton(.{ .x = x, .y = r2_y, .w = 42, .h = 24 }, spd_lbl, false, widgets.col_sprout, 10.5)) {
        st.process_speed = if (st.process_speed < 0.35) 0.55 else if (st.process_speed > 0.85) 0.28 else 1.15;
    }
    x += 50;

    // Right-aligned guide toggles
    const xray_w: f32 = 76;
    const guide_w: f32 = 82;
    const xray_x = dx + dock_w - xray_w - 10;
    const guide_x = xray_x - guide_w - 6;

    if (su.pillButton(.{ .x = guide_x, .y = r2_y, .w = guide_w, .h = 24 }, "因果示意线", st.process.show_guides, widgets.col_good, 10.5)) {
        st.process.show_guides = !st.process.show_guides;
        st.dirty_overlay = true;
    }
    if (su.pillButton(.{ .x = xray_x, .y = r2_y, .w = xray_w, .h = 24 }, "透视叠加", st.process.xray_guides, acc_vessel, 10.5)) {
        st.process.xray_guides = !st.process.xray_guides;
    }

    // Sub-step progress scrubber between speed button and guide toggles
    const scrub_w = @max(110.0, guide_x - x - 12);
    const old_prog = st.process.progress;
    _ = su.slider(.{ .x = x, .y = r2_y - 4, .w = scrub_w, .h = 28 }, "proc_prog", "本步雕刻进度", &st.process.progress, 0.02, 1.0, "{d:.0}%", 100.0, acc_proc);
    if (@abs(st.process.progress - old_prog) > 1e-4) {
        st.process_playing = false;
        st.dirty_overlay = true;
    }

    // Row 3: Causal derivation formula & 3D color legend
    const r3_y = dy + 68;
    su.subCard(.{ .x = dx + 10, .y = r3_y, .w = dock_w - 20, .h = 28 });
    su.u.label(dx + 18, r3_y + 14, 10.5, .left, widgets.col_text, st.process.stage.causalNote());

    // Compact legend pills on right side of Row 3 when width allows
    if (dock_w > 860) {
        var lx = dx + dock_w - 318;
        lx = su.colorDotLabel(lx, r3_y + 14, .{ 0.22, 0.82, 0.95, 1 }, "基准/纠偏");
        lx = su.colorDotLabel(lx + 4, r3_y + 14, acc_bone, "新骨锚");
        lx = su.colorDotLabel(lx + 4, r3_y + 14, .{ 0.18, 0.92, 0.46, 1 }, "肌起");
        lx = su.colorDotLabel(lx + 4, r3_y + 14, .{ 1.0, 0.46, 0.16, 1 }, "肌止");
        _ = su.colorDotLabel(lx + 4, r3_y + 14, acc_fat, "肌表→脂");
    }
}
