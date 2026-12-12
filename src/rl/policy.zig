const std = @import("std");

pub const magic = "MOONAI01";
pub const header_size: usize = 80;
pub const format_version: u32 = 1;
pub const mask_n: usize = 37;
pub const n_type: usize = 12;
pub const n_dir: usize = 16;
pub const n_dist: usize = 3;
pub const n_tgt: usize = 25;
pub const ent_max: usize = 24;
pub const ent_d: usize = 48;
pub const hero_d: usize = 24;
pub const act_attack: i32 = 3;

const TensorSpec = struct { len: usize, is_matrix: bool };

pub const Header = struct {
    version: u32,
    obs_n: u32,
    h_dim: u32,
    d_ent: u32,
    flags: u32,
    frameskip: u32,
    hero_i0: u8,
    hero_i1: u8,
    combat_in: u16,
    tag_buf: [32]u8,
    tag_len: u8,
    payload_hash: [8]u8,

    pub fn tagSlice(h: *const Header) []const u8 {
        return h.tag_buf[0..h.tag_len];
    }
    pub fn terrainBrush(h: *const Header) bool {
        return (h.flags & 1) != 0;
    }
    pub fn terrainBlink(h: *const Header) bool {
        return (h.flags & 2) != 0;
    }
    pub fn combatVis(h: *const Header) bool {
        return (h.flags & 4) != 0;
    }
    pub fn matrixFp16(h: *const Header) bool {
        return (h.flags & 8) != 0;
    }
    pub fn selfIn(h: *const Header) usize {
        var n: usize = 112 + 120;
        if (h.terrainBrush()) n += 16;
        if (h.terrainBlink()) n += 16;
        if (h.combatVis()) n += h.combat_in;
        return n;
    }
    pub fn expectedPayloadBytes(h: *const Header) usize {
        const specs = h.tensorSpecs();
        const fp16 = h.matrixFp16();
        var total: usize = 0;
        for (specs) |sp| total += sp.len * @as(usize, if (fp16 and sp.is_matrix) 2 else 4);
        return total;
    }
    pub fn totalFloatCount(h: *const Header) usize {
        const specs = h.tensorSpecs();
        var total: usize = 0;
        for (specs) |sp| total += sp.len;
        return total;
    }
    fn tensorSpecs(h: *const Header) [44]TensorSpec {
        const si = h.selfIn();
        const hd: usize = h.h_dim;
        const de: usize = h.d_ent;
        const fuse_in_d: usize = 128 + 64 + 2 * de;
        return .{
            .{ .len = 128 * si, .is_matrix = true },
            .{ .len = 128, .is_matrix = false },
            .{ .len = 128, .is_matrix = false },
            .{ .len = 128, .is_matrix = false },
            .{ .len = 48 * hero_d, .is_matrix = true },
            .{ .len = 48, .is_matrix = false },
            .{ .len = 64 * 96, .is_matrix = true },
            .{ .len = 64, .is_matrix = false },
            .{ .len = de * ent_d, .is_matrix = true },
            .{ .len = de, .is_matrix = false },
            .{ .len = de, .is_matrix = false },
            .{ .len = de, .is_matrix = false },
            .{ .len = de * 128, .is_matrix = true },
            .{ .len = de, .is_matrix = false },
            .{ .len = de * de, .is_matrix = true },
            .{ .len = de, .is_matrix = false },
            .{ .len = de * de, .is_matrix = true },
            .{ .len = de, .is_matrix = false },
            .{ .len = de * 2 * de, .is_matrix = true },
            .{ .len = de, .is_matrix = false },
            .{ .len = de, .is_matrix = false },
            .{ .len = de, .is_matrix = false },
            .{ .len = hd * fuse_in_d, .is_matrix = true },
            .{ .len = hd, .is_matrix = false },
            .{ .len = hd, .is_matrix = false },
            .{ .len = hd, .is_matrix = false },
            .{ .len = 3 * hd * hd, .is_matrix = true },
            .{ .len = 3 * hd, .is_matrix = false },
            .{ .len = 3 * hd * hd, .is_matrix = true },
            .{ .len = 3 * hd, .is_matrix = false },
            .{ .len = n_type * hd, .is_matrix = true },
            .{ .len = n_type, .is_matrix = false },
            .{ .len = n_type * 32, .is_matrix = true },
            .{ .len = 128 * (hd + 32), .is_matrix = true },
            .{ .len = 128, .is_matrix = false },
            .{ .len = n_dir * 128, .is_matrix = true },
            .{ .len = n_dir, .is_matrix = false },
            .{ .len = n_dist * 128, .is_matrix = true },
            .{ .len = n_dist, .is_matrix = false },
            .{ .len = de * 128, .is_matrix = true },
            .{ .len = de, .is_matrix = false },
            .{ .len = de * de, .is_matrix = true },
            .{ .len = de, .is_matrix = false },
            .{ .len = de, .is_matrix = false },
        };
    }
};

pub fn parseHeader(bytes: []const u8) !Header {
    if (bytes.len < header_size) return error.InvalidHeader;
    if (!std.mem.eql(u8, bytes[0..8], magic)) return error.InvalidHeader;
    const fmt = std.mem.readInt(u32, bytes[8..12], .little);
    if (fmt != format_version) return error.UnsupportedFormat;
    const version = std.mem.readInt(u32, bytes[12..16], .little);
    const obs_n = std.mem.readInt(u32, bytes[16..20], .little);
    const h_dim = std.mem.readInt(u32, bytes[20..24], .little);
    const d_ent = std.mem.readInt(u32, bytes[24..28], .little);
    const flags = std.mem.readInt(u32, bytes[28..32], .little);
    const frameskip = std.mem.readInt(u32, bytes[32..36], .little);
    const hero_i0 = bytes[36];
    const hero_i1 = bytes[37];
    const combat_in = std.mem.readInt(u16, bytes[38..40], .little);
    if (version == 0 or obs_n < 1624 or obs_n > 16384) return error.InvalidHeader;
    if (h_dim < 16 or h_dim > 4096 or (h_dim % 8) != 0) return error.InvalidHeader;
    if (d_ent < 16 or d_ent > 256 or (d_ent % 8) != 0) return error.InvalidHeader;
    if (frameskip == 0 or frameskip > 30) return error.InvalidHeader;
    if (hero_i0 >= 10 or hero_i1 >= 10) return error.InvalidHeader;
    if ((flags & 4) == 0 and combat_in != 0) return error.InvalidHeader;
    if ((flags & 4) != 0 and combat_in == 0) return error.InvalidHeader;
    const min_obs: u32 = 1624 +
        (if ((flags & 1) != 0) @as(u32, 16) else 0) +
        (if ((flags & 2) != 0) @as(u32, 16) else 0) +
        (if ((flags & 4) != 0) @as(u32, combat_in) else 0);
    if (obs_n < min_obs) return error.InvalidHeader;

    var hdr: Header = .{
        .version = version,
        .obs_n = obs_n,
        .h_dim = h_dim,
        .d_ent = d_ent,
        .flags = flags,
        .frameskip = frameskip,
        .hero_i0 = hero_i0,
        .hero_i1 = hero_i1,
        .combat_in = combat_in,
        .tag_buf = @splat(0),
        .tag_len = 0,
        .payload_hash = bytes[72..80].*,
    };
    @memcpy(&hdr.tag_buf, bytes[40..72]);
    var tlen: usize = 0;
    while (tlen < 32 and hdr.tag_buf[tlen] != 0) : (tlen += 1) {}
    hdr.tag_len = @intCast(tlen);

    const payload = bytes[header_size..];
    if (payload.len != hdr.expectedPayloadBytes()) return error.DamagedPayload;
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(payload, &digest, .{});
    if (!std.mem.eql(u8, digest[0..8], &hdr.payload_hash)) return error.DamagedPayload;
    return hdr;
}

pub const Policy = struct {
    header: Header,
    slab: []f32,

    self_w: []const f32,
    self_b: []const f32,
    self_ln_w: []const f32,
    self_ln_b: []const f32,
    hero_mlp_w: []const f32,
    hero_mlp_b: []const f32,
    hero_proj_w: []const f32,
    hero_proj_b: []const f32,
    ent_enc_w: []const f32,
    ent_enc_b: []const f32,
    ent_ln_w: []const f32,
    ent_ln_b: []const f32,
    cross_q_w: []const f32,
    cross_q_b: []const f32,
    cross_k_w: []const f32,
    cross_k_b: []const f32,
    cross_v_w: []const f32,
    cross_v_b: []const f32,
    ent_mix_w: []const f32,
    ent_mix_b: []const f32,
    ent_mix_ln_w: []const f32,
    ent_mix_ln_b: []const f32,
    fuse_w: []const f32,
    fuse_b: []const f32,
    fuse_ln_w: []const f32,
    fuse_ln_b: []const f32,
    gru_w_ih: []const f32,
    gru_b_ih: []const f32,
    gru_w_hh: []const f32,
    gru_b_hh: []const f32,
    pi_type_w: []const f32,
    pi_type_b: []const f32,
    type_emb_w: []const f32,
    cond_w: []const f32,
    cond_b: []const f32,
    pi_dir_w: []const f32,
    pi_dir_b: []const f32,
    pi_dist_w: []const f32,
    pi_dist_b: []const f32,
    q_tgt_w: []const f32,
    q_tgt_b: []const f32,
    k_tgt_w: []const f32,
    k_tgt_b: []const f32,
    no_tgt_key: []const f32,

    pub fn fromBytes(gpa: std.mem.Allocator, bytes: []const u8) !Policy {
        const hdr = try parseHeader(bytes);
        const total = hdr.totalFloatCount();
        const slab = try gpa.alloc(f32, total);
        errdefer gpa.free(slab);

        const specs = hdr.tensorSpecs();
        const fp16 = hdr.matrixFp16();
        const payload = bytes[header_size..];
        var bin_off: usize = 0;
        var flt_off: usize = 0;
        var views: [44][]const f32 = undefined;

        for (specs, 0..) |sp, idx| {
            const dst = slab[flt_off..][0..sp.len];
            if (fp16 and sp.is_matrix) {
                for (dst) |*d| {
                    const bits = std.mem.readInt(u16, payload[bin_off..][0..2], .little);
                    d.* = @as(f32, @as(f16, @bitCast(bits)));
                    bin_off += 2;
                }
            } else {
                for (dst) |*d| {
                    const bits = std.mem.readInt(u32, payload[bin_off..][0..4], .little);
                    d.* = @bitCast(bits);
                    bin_off += 4;
                }
            }
            views[idx] = dst;
            flt_off += sp.len;
        }

        return .{
            .header = hdr,
            .slab = slab,
            .self_w = views[0],
            .self_b = views[1],
            .self_ln_w = views[2],
            .self_ln_b = views[3],
            .hero_mlp_w = views[4],
            .hero_mlp_b = views[5],
            .hero_proj_w = views[6],
            .hero_proj_b = views[7],
            .ent_enc_w = views[8],
            .ent_enc_b = views[9],
            .ent_ln_w = views[10],
            .ent_ln_b = views[11],
            .cross_q_w = views[12],
            .cross_q_b = views[13],
            .cross_k_w = views[14],
            .cross_k_b = views[15],
            .cross_v_w = views[16],
            .cross_v_b = views[17],
            .ent_mix_w = views[18],
            .ent_mix_b = views[19],
            .ent_mix_ln_w = views[20],
            .ent_mix_ln_b = views[21],
            .fuse_w = views[22],
            .fuse_b = views[23],
            .fuse_ln_w = views[24],
            .fuse_ln_b = views[25],
            .gru_w_ih = views[26],
            .gru_b_ih = views[27],
            .gru_w_hh = views[28],
            .gru_b_hh = views[29],
            .pi_type_w = views[30],
            .pi_type_b = views[31],
            .type_emb_w = views[32],
            .cond_w = views[33],
            .cond_b = views[34],
            .pi_dir_w = views[35],
            .pi_dir_b = views[36],
            .pi_dist_w = views[37],
            .pi_dist_b = views[38],
            .q_tgt_w = views[39],
            .q_tgt_b = views[40],
            .k_tgt_w = views[41],
            .k_tgt_b = views[42],
            .no_tgt_key = views[43],
        };
    }

    pub fn deinit(p: *Policy, gpa: std.mem.Allocator) void {
        gpa.free(p.slab);
        p.* = undefined;
    }
};

pub const State = struct {
    h_dim: usize,
    d_ent: usize,
    self_in: usize,
    slab: []f32,
    h: []f32,
    self_g: []f32,
    self_h: []f32,
    hh: []f32,
    hero_cat: []f32,
    hero_h: []f32,
    ent_x: []f32,
    e0: []f32,
    cq: []f32,
    ck: []f32,
    cv: []f32,
    ctx_in: []f32,
    e_ctx: []f32,
    fuse_in: []f32,
    fused: []f32,
    gru_ih: []f32,
    gru_hh: []f32,
    h_new: []f32,
    cond_in: []f32,
    h_c: []f32,
    q_t: []f32,
    k_t: []f32,

    pub fn init(gpa: std.mem.Allocator, p: *const Policy) !State {
        const hd: usize = p.header.h_dim;
        const de: usize = p.header.d_ent;
        const si: usize = p.header.selfIn();
        const lens = [_]usize{
            hd,
            si,
            128,
            2 * 48,
            96,
            64,
            ent_max * ent_d,
            ent_max * de,
            de,
            ent_max * de,
            ent_max * de,
            ent_max * 2 * de,
            ent_max * de,
            128 + 64 + 2 * de,
            hd,
            3 * hd,
            3 * hd,
            hd,
            hd + 32,
            128,
            de,
            ent_max * de,
        };
        var total: usize = 0;
        for (lens) |l| total += l;
        const slab = try gpa.alloc(f32, total);
        @memset(slab, 0);
        var slices: [lens.len][]f32 = undefined;
        var off: usize = 0;
        for (lens, 0..) |l, i| {
            slices[i] = slab[off..][0..l];
            off += l;
        }
        return .{
            .h_dim = hd,
            .d_ent = de,
            .self_in = si,
            .slab = slab,
            .h = slices[0],
            .self_g = slices[1],
            .self_h = slices[2],
            .hh = slices[3],
            .hero_cat = slices[4],
            .hero_h = slices[5],
            .ent_x = slices[6],
            .e0 = slices[7],
            .cq = slices[8],
            .ck = slices[9],
            .cv = slices[10],
            .ctx_in = slices[11],
            .e_ctx = slices[12],
            .fuse_in = slices[13],
            .fused = slices[14],
            .gru_ih = slices[15],
            .gru_hh = slices[16],
            .h_new = slices[17],
            .cond_in = slices[18],
            .h_c = slices[19],
            .q_t = slices[20],
            .k_t = slices[21],
        };
    }

    pub fn deinit(st: *State, gpa: std.mem.Allocator) void {
        gpa.free(st.slab);
        st.* = undefined;
    }

    pub fn reset(st: *State) void {
        @memset(st.h, 0);
    }
};

const V8 = @Vector(8, f32);

inline fn dotSlice(a: []const f32, b: []const f32) f32 {
    var acc: V8 = @splat(0);
    var c: usize = 0;
    while (c + 8 <= a.len) : (c += 8) {
        const va: V8 = a[c..][0..8].*;
        const vb: V8 = b[c..][0..8].*;
        acc = @mulAdd(V8, va, vb, acc);
    }
    var sum = @reduce(.Add, acc);
    while (c < a.len) : (c += 1) sum += a[c] * b[c];
    return sum;
}

fn matvec(rows: usize, cols: usize, mat: []const f32, vec: []const f32, out: []f32) void {
    var r: usize = 0;
    while (r + 4 <= rows) : (r += 4) {
        const r0 = mat[r * cols ..][0..cols];
        const r1 = mat[(r + 1) * cols ..][0..cols];
        const r2 = mat[(r + 2) * cols ..][0..cols];
        const r3 = mat[(r + 3) * cols ..][0..cols];
        var a0: V8 = @splat(0);
        var a1: V8 = @splat(0);
        var a2: V8 = @splat(0);
        var a3: V8 = @splat(0);
        var c: usize = 0;
        while (c + 8 <= cols) : (c += 8) {
            const v: V8 = vec[c..][0..8].*;
            a0 = @mulAdd(V8, r0[c..][0..8].*, v, a0);
            a1 = @mulAdd(V8, r1[c..][0..8].*, v, a1);
            a2 = @mulAdd(V8, r2[c..][0..8].*, v, a2);
            a3 = @mulAdd(V8, r3[c..][0..8].*, v, a3);
        }
        var s0 = @reduce(.Add, a0);
        var s1 = @reduce(.Add, a1);
        var s2 = @reduce(.Add, a2);
        var s3 = @reduce(.Add, a3);
        while (c < cols) : (c += 1) {
            const vc = vec[c];
            s0 += r0[c] * vc;
            s1 += r1[c] * vc;
            s2 += r2[c] * vc;
            s3 += r3[c] * vc;
        }
        out[r + 0] = s0;
        out[r + 1] = s1;
        out[r + 2] = s2;
        out[r + 3] = s3;
    }
    while (r < rows) : (r += 1) {
        out[r] = dotSlice(mat[r * cols ..][0..cols], vec[0..cols]);
    }
}

inline fn geluf(x: f32) f32 {
    const z = x * 0.7071067811865475;
    const az = @abs(z);
    const t = 1.0 / (1.0 + 0.3275911 * az);
    const poly = (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t;
    const e = @exp(-(az * az));
    const erf_abs = 1.0 - poly * e;
    const erf_v = if (z >= 0) erf_abs else -erf_abs;
    return 0.5 * x * (1.0 + erf_v);
}

inline fn sigmoidf(x: f32) f32 {
    return 1.0 / (1.0 + @exp(-x));
}

fn addBias(x: []f32, b: []const f32) void {
    for (x, b) |*xi, bi| xi.* += bi;
}

fn addBiasGelu(x: []f32, b: []const f32) void {
    for (x, b) |*xi, bi| xi.* = geluf(xi.* + bi);
}

fn addBiasLnGelu(x: []f32, b: []const f32, ln_w: []const f32, ln_b: []const f32) void {
    const inv_d = 1.0 / @as(f32, @floatFromInt(x.len));
    var sum: f32 = 0;
    for (x, b) |*xi, bi| {
        const v = xi.* + bi;
        xi.* = v;
        sum += v;
    }
    const mu = sum * inv_d;
    var var_sum: f32 = 0;
    for (x) |v| {
        const d = v - mu;
        var_sum += d * d;
    }
    const inv_std = 1.0 / @sqrt(var_sum * inv_d + 1e-5);
    for (x, ln_w, ln_b) |*xi, w, lb| {
        xi.* = geluf((xi.* - mu) * inv_std * w + lb);
    }
}

fn pickLogit(lo: []const f32, greedy: bool, rng: ?*std.Random.DefaultPrng) i32 {
    if (greedy or rng == null) {
        var best_i: usize = 0;
        var best_v = lo[0];
        for (lo[1..], 1..) |v, i| {
            if (v > best_v) {
                best_v = v;
                best_i = i;
            }
        }
        return @intCast(best_i);
    }
    const r = rng.?.random();
    var best_i: usize = 0;
    var best_v: f32 = -std.math.inf(f32);
    for (lo, 0..) |v, i| {
        const u = std.math.clamp(r.float(f32), 1e-9, 1.0 - 1e-9);
        const s = v - @log(-@log(u));
        if (s > best_v or i == 0) {
            best_v = s;
            best_i = i;
        }
    }
    return @intCast(best_i);
}

pub fn act(p: *const Policy, st: *State, obs: []const f32, mask: []const u8, greedy: bool, rng: ?*std.Random.DefaultPrng) [4]i32 {
    const hdr = &p.header;
    const hd: usize = st.h_dim;
    const de: usize = st.d_ent;

    @memcpy(st.self_g[0..112], obs[0..112]);
    var off: usize = 112;
    @memcpy(st.self_g[off..][0..120], obs[352..472]);
    off += 120;
    if (hdr.terrainBrush()) {
        @memcpy(st.self_g[off..][0..16], obs[1624..1640]);
        off += 16;
    }
    if (hdr.terrainBlink()) {
        @memcpy(st.self_g[off..][0..16], obs[1640..1656]);
        off += 16;
    }
    if (hdr.combatVis() and hdr.combat_in > 0) {
        @memcpy(st.self_g[off..][0..hdr.combat_in], obs[1656..][0..hdr.combat_in]);
    }

    matvec(128, st.self_in, p.self_w, st.self_g, st.self_h);
    addBiasLnGelu(st.self_h, p.self_b, p.self_ln_w, p.self_ln_b);

    const hx0 = obs[112 + @as(usize, hdr.hero_i0) * hero_d ..][0..hero_d];
    const hx1 = obs[112 + @as(usize, hdr.hero_i1) * hero_d ..][0..hero_d];
    const hv0 = hx0[0] > 0.5;
    const hv1 = hx1[0] > 0.5;
    if (hv0) matvec(48, hero_d, p.hero_mlp_w, hx0, st.hh[0..48]);
    if (hv1) matvec(48, hero_d, p.hero_mlp_w, hx1, st.hh[48..96]);
    if (hv0 and hv1) {
        for (0..48) |j| {
            const a = geluf(st.hh[j] + p.hero_mlp_b[j]);
            const b = geluf(st.hh[48 + j] + p.hero_mlp_b[j]);
            st.hero_cat[j] = 0.5 * (a + b);
            st.hero_cat[48 + j] = @max(a, b);
        }
    } else if (hv0 or hv1) {
        const src = if (hv0) st.hh[0..48] else st.hh[48..96];
        for (0..48) |j| {
            const a = geluf(src[j] + p.hero_mlp_b[j]);
            st.hero_cat[j] = a;
            st.hero_cat[48 + j] = a;
        }
    } else {
        @memset(st.hero_cat, 0);
    }
    matvec(64, 96, p.hero_proj_w, st.hero_cat, st.hero_h);
    addBiasGelu(st.hero_h, p.hero_proj_b);

    @memcpy(st.fuse_in[0..128], st.self_h);
    @memcpy(st.fuse_in[128..192], st.hero_h);
    const e_attn = st.fuse_in[192..][0..de];
    const e_max = st.fuse_in[192 + de ..][0..de];

    var ent_slot: [ent_max]usize = undefined;
    var cnt: usize = 0;
    for (0..ent_max) |s| {
        const es = obs[472 + s * ent_d ..][0..ent_d];
        if (es[0] > 0.5) {
            @memcpy(st.ent_x[cnt * ent_d ..][0..ent_d], es);
            ent_slot[cnt] = s;
            cnt += 1;
        }
    }

    const inv_sqrt_d = 1.0 / @sqrt(@as(f32, @floatFromInt(de)));
    if (cnt == 0) {
        @memset(e_attn, 0);
        @memset(e_max, 0);
    } else {
        matvec(de, 128, p.cross_q_w, st.self_h, st.cq);
        addBias(st.cq, p.cross_q_b);
        var cs: [ent_max]f32 = undefined;
        var mx: f32 = -std.math.floatMax(f32);
        for (0..cnt) |c| {
            const e0_c = st.e0[c * de ..][0..de];
            const ck_c = st.ck[c * de ..][0..de];
            const cv_c = st.cv[c * de ..][0..de];
            matvec(de, ent_d, p.ent_enc_w, st.ent_x[c * ent_d ..][0..ent_d], e0_c);
            addBiasLnGelu(e0_c, p.ent_enc_b, p.ent_ln_w, p.ent_ln_b);
            matvec(de, de, p.cross_k_w, e0_c, ck_c);
            addBias(ck_c, p.cross_k_b);
            matvec(de, de, p.cross_v_w, e0_c, cv_c);
            addBias(cv_c, p.cross_v_b);
            const sc = dotSlice(st.cq, ck_c) * inv_sqrt_d;
            cs[c] = sc;
            if (sc > mx) mx = sc;
        }
        var cw: [ent_max]f32 = undefined;
        var sum_exp: f32 = 0;
        for (0..cnt) |c| {
            const w = @exp(cs[c] - mx);
            cw[c] = w;
            sum_exp += w;
        }
        const inv_sum = 1.0 / sum_exp;
        @memset(e_attn, 0);
        @memset(e_max, -std.math.floatMax(f32));
        for (0..cnt) |c| {
            const a_w = cw[c] * inv_sum;
            const cv_c = st.cv[c * de ..][0..de];
            const e0_c = st.e0[c * de ..][0..de];
            for (0..de) |j| {
                e_attn[j] += a_w * cv_c[j];
                if (e0_c[j] > e_max[j]) e_max[j] = e0_c[j];
            }
        }
        for (0..cnt) |c| {
            const ctx_c = st.ctx_in[c * 2 * de ..][0 .. 2 * de];
            const e0_c = st.e0[c * de ..][0..de];
            const ectx_c = st.e_ctx[c * de ..][0..de];
            const kt_c = st.k_t[c * de ..][0..de];
            @memcpy(ctx_c[0..de], e0_c);
            @memcpy(ctx_c[de .. 2 * de], e_attn);
            matvec(de, 2 * de, p.ent_mix_w, ctx_c, ectx_c);
            addBiasLnGelu(ectx_c, p.ent_mix_b, p.ent_mix_ln_w, p.ent_mix_ln_b);
            matvec(de, de, p.k_tgt_w, ectx_c, kt_c);
            addBias(kt_c, p.k_tgt_b);
        }
    }

    matvec(hd, 128 + 64 + 2 * de, p.fuse_w, st.fuse_in, st.fused);
    addBiasLnGelu(st.fused, p.fuse_b, p.fuse_ln_w, p.fuse_ln_b);

    matvec(3 * hd, hd, p.gru_w_ih, st.fused, st.gru_ih);
    matvec(3 * hd, hd, p.gru_w_hh, st.h, st.gru_hh);
    for (0..hd) |j| {
        const r = sigmoidf(st.gru_ih[j] + p.gru_b_ih[j] + st.gru_hh[j] + p.gru_b_hh[j]);
        const z = sigmoidf(st.gru_ih[hd + j] + p.gru_b_ih[hd + j] + st.gru_hh[hd + j] + p.gru_b_hh[hd + j]);
        const n = std.math.tanh(st.gru_ih[2 * hd + j] + p.gru_b_ih[2 * hd + j] + r * (st.gru_hh[2 * hd + j] + p.gru_b_hh[2 * hd + j]));
        st.h_new[j] = (1.0 - z) * n + z * st.h[j];
    }
    @memcpy(st.h, st.h_new);

    const neg = -std.math.floatMax(f32);
    var lt: [n_type]f32 = undefined;
    matvec(n_type, hd, p.pi_type_w, st.h, &lt);
    for (0..n_type) |i| lt[i] = if (mask[i] != 0) lt[i] + p.pi_type_b[i] else neg;
    const a0 = pickLogit(&lt, greedy, rng);
    const kind_u: usize = @intCast(a0);

    @memcpy(st.cond_in[0..hd], st.h);
    @memcpy(st.cond_in[hd..][0..32], p.type_emb_w[kind_u * 32 ..][0..32]);
    matvec(128, hd + 32, p.cond_w, st.cond_in, st.h_c);
    addBiasGelu(st.h_c, p.cond_b);

    var ld: [n_dir]f32 = undefined;
    var lr: [n_dist]f32 = undefined;
    matvec(n_dir, 128, p.pi_dir_w, st.h_c, &ld);
    addBias(&ld, p.pi_dir_b);
    matvec(n_dist, 128, p.pi_dist_w, st.h_c, &lr);
    addBias(&lr, p.pi_dist_b);
    matvec(de, 128, p.q_tgt_w, st.h_c, st.q_t);
    addBias(st.q_t, p.q_tgt_b);

    var lg: [n_tgt]f32 = undefined;
    lg[0] = if (mask[n_type] != 0 and a0 != act_attack) dotSlice(st.q_t, p.no_tgt_key) * inv_sqrt_d else neg;
    var has_bias = false;
    var bias_dot: f32 = 0;
    for (0..ent_max) |s| {
        if (mask[n_type + 1 + s] != 0) {
            if (!has_bias) {
                bias_dot = dotSlice(st.q_t, p.k_tgt_b) * inv_sqrt_d;
                has_bias = true;
            }
            lg[1 + s] = bias_dot;
        } else {
            lg[1 + s] = neg;
        }
    }
    for (0..cnt) |c| {
        const s = ent_slot[c];
        if (mask[n_type + 1 + s] != 0) {
            lg[1 + s] = dotSlice(st.q_t, st.k_t[c * de ..][0..de]) * inv_sqrt_d;
        }
    }

    const a1 = pickLogit(&ld, greedy, rng);
    const a2 = pickLogit(&lr, greedy, rng);
    const a3 = pickLogit(&lg, greedy, rng);
    return .{ a0, a1, a2, a3 };
}

pub fn buildTestBlob(gpa: std.mem.Allocator, fp16: bool, version: u32, obs_n: u32, h_dim: u32, d_ent: u32, seed: u64) ![]u8 {
    var hdr: Header = .{
        .version = version,
        .obs_n = obs_n,
        .h_dim = h_dim,
        .d_ent = d_ent,
        .flags = 7 | (if (fp16) @as(u32, 8) else 0),
        .frameskip = 2,
        .hero_i0 = 0,
        .hero_i1 = 5,
        .combat_in = @intCast(obs_n - 1656),
        .tag_buf = @splat(0),
        .tag_len = 4,
        .payload_hash = @splat(0),
    };
    @memcpy(hdr.tag_buf[0..4], "test");
    const pay_len = hdr.expectedPayloadBytes();
    const out = try gpa.alloc(u8, header_size + pay_len);
    @memset(out, 0);

    var prng: std.Random.DefaultPrng = .init(seed);
    const rnd = prng.random();
    const specs = hdr.tensorSpecs();
    var bin_off: usize = header_size;
    for (specs) |sp| {
        for (0..sp.len) |_| {
            const v = (rnd.float(f32) - 0.5) * 0.2;
            if (fp16 and sp.is_matrix) {
                const h16: f16 = @floatCast(v);
                std.mem.writeInt(u16, out[bin_off..][0..2], @bitCast(h16), .little);
                bin_off += 2;
            } else {
                std.mem.writeInt(u32, out[bin_off..][0..4], @bitCast(v), .little);
                bin_off += 4;
            }
        }
    }
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(out[header_size..], &digest, .{});
    hdr.payload_hash = digest[0..8].*;

    @memcpy(out[0..8], magic);
    std.mem.writeInt(u32, out[8..12], format_version, .little);
    std.mem.writeInt(u32, out[12..16], hdr.version, .little);
    std.mem.writeInt(u32, out[16..20], hdr.obs_n, .little);
    std.mem.writeInt(u32, out[20..24], hdr.h_dim, .little);
    std.mem.writeInt(u32, out[24..28], hdr.d_ent, .little);
    std.mem.writeInt(u32, out[28..32], hdr.flags, .little);
    std.mem.writeInt(u32, out[32..36], hdr.frameskip, .little);
    out[36] = hdr.hero_i0;
    out[37] = hdr.hero_i1;
    std.mem.writeInt(u16, out[38..40], hdr.combat_in, .little);
    @memcpy(out[40..72], &hdr.tag_buf);
    @memcpy(out[72..80], &hdr.payload_hash);
    return out;
}

test "moonai header validation rejects bad magic, version, and corrupted payload" {
    const gpa = std.testing.allocator;
    const blob = try buildTestBlob(gpa, true, 3, 1808, 64, 16, 11);
    defer gpa.free(blob);

    const hdr = try parseHeader(blob);
    try std.testing.expectEqual(@as(u32, 3), hdr.version);
    try std.testing.expectEqual(@as(u32, 1808), hdr.obs_n);
    try std.testing.expectEqualStrings("test", hdr.tagSlice());

    var bad_magic = try gpa.dupe(u8, blob);
    defer gpa.free(bad_magic);
    bad_magic[0] = 'X';
    try std.testing.expectError(error.InvalidHeader, parseHeader(bad_magic));

    var bad_ver = try gpa.dupe(u8, blob);
    defer gpa.free(bad_ver);
    std.mem.writeInt(u32, bad_ver[12..16], 0, .little);
    try std.testing.expectError(error.InvalidHeader, parseHeader(bad_ver));

    var corrupt = try gpa.dupe(u8, blob);
    defer gpa.free(corrupt);
    corrupt[header_size + 7] ^= 0x55;
    try std.testing.expectError(error.DamagedPayload, parseHeader(corrupt));
}

test "policy fp16 and fp32 forward runs deterministically and respects masks" {
    const gpa = std.testing.allocator;
    const b16 = try buildTestBlob(gpa, true, 1, 1808, 64, 16, 42);
    defer gpa.free(b16);
    var p16 = try Policy.fromBytes(gpa, b16);
    defer p16.deinit(gpa);

    var s1 = try State.init(gpa, &p16);
    defer s1.deinit(gpa);
    var s2 = try State.init(gpa, &p16);
    defer s2.deinit(gpa);

    var obs: [1808]f32 = @splat(0.1);
    obs[112] = 1.0;
    obs[112 + 5 * 24] = 1.0;
    obs[472] = 1.0;
    obs[472 + 48] = 1.0;
    var mask: [mask_n]u8 = @splat(0);
    mask[act_attack] = 1;
    mask[n_type + 2] = 1;

    const a1 = act(&p16, &s1, &obs, &mask, true, null);
    const a2 = act(&p16, &s2, &obs, &mask, true, null);
    try std.testing.expectEqual(a1, a2);
    try std.testing.expectEqual(act_attack, a1[0]);
    try std.testing.expectEqual(@as(i32, 2), a1[3]);

    const b32 = try buildTestBlob(gpa, false, 1, 1808, 64, 16, 43);
    defer gpa.free(b32);
    var p32 = try Policy.fromBytes(gpa, b32);
    defer p32.deinit(gpa);
    var s32 = try State.init(gpa, &p32);
    defer s32.deinit(gpa);
    mask[0] = 1;
    mask[n_type] = 1;
    const a32 = act(&p32, &s32, &obs, &mask, true, null);
    try std.testing.expect(mask[@intCast(a32[0])] != 0);
    try std.testing.expect(mask[n_type + @as(usize, @intCast(a32[3]))] != 0);
}
