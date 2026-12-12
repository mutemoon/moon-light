// Native C + Apple Accelerate AMX + ARM NEON + GCD fused PolicyV2(arch="v2") rollout operator.
// Exact float32 parity (< 1e-5) with PolicyV2.act() / v_head() while packing compact rollout tensors.

#include <Accelerate/Accelerate.h>
#include <arm_neon.h>
#include <dispatch/dispatch.h>
#include <float.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define HERO_N 2
#define HERO_D 24
#define ENT_MAX 24
#define ENT_D 48
#define N_TYPE 12
#define N_DIR 16
#define N_DIST 3
#define N_TGT 25
#define MASK_N (N_TYPE + N_TGT)

enum {
    ACT_NOOP = 0,
    ACT_MOVE = 1,
    ACT_ATTACK_MOVE = 2,
    ACT_ATTACK = 3,
    ACT_Q = 4,
    ACT_W = 5,
    ACT_E = 6,
    ACT_R = 7,
    ACT_BLINK = 8,
    ACT_RECALL = 9,
    ACT_STOP = 10,
    ACT_POTION = 11
};

typedef struct {
    int32_t obs_n;
    int32_t mask_n;
    int32_t h_dim;
    int32_t d_ent;
    int32_t self_in;
    int32_t terrain_brush;
    int32_t terrain_blink;
    int32_t combat_vis;
    int32_t combat_in;
    int32_t hero_i0;
    int32_t hero_i1;

    const float* self_w;      // [128, self_in]
    const float* self_b;      // [128]
    const float* self_ln_w;   // [128]
    const float* self_ln_b;   // [128]

    const float* hero_mlp_w;  // [48, 24]
    const float* hero_mlp_b;  // [48]
    const float* hero_proj_w; // [64, 96]
    const float* hero_proj_b; // [64]

    const float* ent_enc_w;   // [d_ent, 48]
    const float* ent_enc_b;   // [d_ent]
    const float* ent_ln_w;    // [d_ent]
    const float* ent_ln_b;    // [d_ent]

    const float* cross_q_w;   // [d_ent, 128]
    const float* cross_q_b;   // [d_ent]
    const float* cross_k_w;   // [d_ent, d_ent]
    const float* cross_k_b;   // [d_ent]
    const float* cross_v_w;   // [d_ent, d_ent]
    const float* cross_v_b;   // [d_ent]

    const float* ent_mix_w;   // [d_ent, 2*d_ent]
    const float* ent_mix_b;   // [d_ent]
    const float* ent_mix_ln_w;// [d_ent]
    const float* ent_mix_ln_b;// [d_ent]

    const float* fuse_w;      // [h_dim, 128+64+2*d_ent]
    const float* fuse_b;      // [h_dim]
    const float* fuse_ln_w;   // [h_dim]
    const float* fuse_ln_b;   // [h_dim]

    const float* gru_w_ih;    // [3*h_dim, h_dim]
    const float* gru_b_ih;    // [3*h_dim]
    const float* gru_w_hh;    // [3*h_dim, h_dim]
    const float* gru_b_hh;    // [3*h_dim]

    const float* pi_type_w;   // [12, h_dim]
    const float* pi_type_b;   // [12]
    const float* v_head_w;    // [1, h_dim]
    const float* v_head_b;    // [1]

    const float* type_emb_w;  // [12, 32]
    const float* cond_w;      // [128, h_dim+32]
    const float* cond_b;      // [128]
    const float* pi_dir_w;    // [16, 128]
    const float* pi_dir_b;    // [16]
    const float* pi_dist_w;   // [3, 128]
    const float* pi_dist_b;   // [3]
    const float* q_tgt_w;     // [d_ent, 128]
    const float* q_tgt_b;     // [d_ent]
    const float* k_tgt_w;     // [d_ent, d_ent]
    const float* k_tgt_b;     // [d_ent]
    const float* no_tgt_key;  // [d_ent]
} PolicyV2Weights;

typedef struct {
    int32_t max_B;
    int32_t max_h_dim;
    int32_t max_d_ent;
    int32_t max_self_in;

    float* self_g;
    float* self_h;
    float* hero_x;
    float* hh;
    float* hero_cat;
    float* hero_h;
    float* ent_x;
    float* e0;
    float* cq;
    float* ck;
    float* cv;
    float* ctx_in;
    float* e_ctx;
    float* fuse_in;
    float* fused;
    float* gru_ih;
    float* gru_hh;
    float* h_new;
    float* lt_raw;
    float* cond_in;
    float* h_c;
    float* ld;
    float* lr;
    float* q_t;
    float* k_t;
    float* lg;
    int32_t* hero_id;
    uint8_t* hero_valid;
    uint8_t* mask_rows;

    // Valid-entity compaction metadata
    int32_t* ent_slot_of;
    int32_t* row_ent_off;
    int32_t* row_ent_cnt;
    int32_t* chosen_kind;
} FastWorkspace;

#define MAX_POOL_WS 8
typedef struct {
    int32_t n_ws;
    FastWorkspace* ws[MAX_POOL_WS];
} FastWorkspacePool;

static inline void gemm_nt(int M, int N, int K, const float* A, const float* B, float* C) {
    if (M <= 0 || N <= 0 || K <= 0) return;
    cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasTrans, M, N, K, 1.0f, A, K, B, K, 0.0f, C, N);
}

static inline float geluf(float x) {
    return 0.5f * x * (1.0f + erff(x * 0.7071067811865475244f));
}

// Fast ARM NEON exp(x) for x <= 0 (max error < 2e-7).
static inline float32x4_t neon_exp_neg(float32x4_t x) {
    x = vmaxq_f32(x, vdupq_n_f32(-87.0f));
    const float32x4_t inv_ln2 = vdupq_n_f32(1.4426950408889634f);
    const float32x4_t ln2_hi  = vdupq_n_f32(0.693359375f);
    const float32x4_t ln2_lo  = vdupq_n_f32(-2.12194440e-4f);
    float32x4_t kf = vrndnq_f32(vmulq_f32(x, inv_ln2));
    int32x4_t ki = vcvtq_s32_f32(kf);
    float32x4_t r = vmlsq_f32(x, kf, ln2_hi);
    r = vmlsq_f32(r, kf, ln2_lo);
    float32x4_t p = vdupq_n_f32(1.9875691500e-4f);
    p = vfmaq_f32(vdupq_n_f32(1.3981999507e-3f), p, r);
    p = vfmaq_f32(vdupq_n_f32(8.3334519073e-3f), p, r);
    p = vfmaq_f32(vdupq_n_f32(4.1665795894e-2f), p, r);
    p = vfmaq_f32(vdupq_n_f32(1.6666665459e-1f), p, r);
    p = vfmaq_f32(vdupq_n_f32(5.0000001201e-1f), p, r);
    p = vfmaq_f32(vdupq_n_f32(1.0f), p, r);
    p = vfmaq_f32(vdupq_n_f32(1.0f), p, r);
    int32x4_t pow2i = vshlq_n_s32(vaddq_s32(ki, vdupq_n_s32(127)), 23);
    uint32x4_t valid = vcgeq_s32(ki, vdupq_n_s32(-126));
    float32x4_t pow2f = vreinterpretq_f32_u32(vandq_u32(vreinterpretq_u32_s32(pow2i), valid));
    return vmulq_f32(p, pow2f);
}

// Exact GELU via Abramowitz & Stegun 7.1.26 erf(x) in NEON (max error < 5e-7 vs erff).
static inline float32x4_t neon_gelu(float32x4_t x) {
    float32x4_t z = vmulq_f32(x, vdupq_n_f32(0.7071067811865475244f));
    float32x4_t az = vabsq_f32(z);
    float32x4_t denom = vfmaq_f32(vdupq_n_f32(1.0f), vdupq_n_f32(0.3275911f), az);
    float32x4_t t = vdivq_f32(vdupq_n_f32(1.0f), denom);
    float32x4_t poly = vdupq_n_f32(1.061405429f);
    poly = vfmaq_f32(vdupq_n_f32(-1.453152027f), poly, t);
    poly = vfmaq_f32(vdupq_n_f32(1.421413741f), poly, t);
    poly = vfmaq_f32(vdupq_n_f32(-0.284496736f), poly, t);
    poly = vfmaq_f32(vdupq_n_f32(0.254829592f), poly, t);
    poly = vmulq_f32(poly, t);
    float32x4_t e = neon_exp_neg(vnegq_f32(vmulq_f32(az, az)));
    float32x4_t erf_abs = vmlsq_f32(vdupq_n_f32(1.0f), poly, e);
    uint32x4_t sign = vandq_u32(vreinterpretq_u32_f32(z), vdupq_n_u32(0x80000000u));
    float32x4_t erf_v = vreinterpretq_f32_u32(vorrq_u32(vreinterpretq_u32_f32(erf_abs), sign));
    return vmulq_f32(vmulq_f32(vdupq_n_f32(0.5f), x), vaddq_f32(vdupq_n_f32(1.0f), erf_v));
}

static inline float32x4_t neon_sigmoid(float32x4_t x) {
    float32x4_t ax = vabsq_f32(x);
    float32x4_t e = neon_exp_neg(vnegq_f32(ax));
    float32x4_t inv = vdivq_f32(vdupq_n_f32(1.0f), vaddq_f32(vdupq_n_f32(1.0f), e));
    uint32x4_t is_pos = vcgeq_f32(x, vdupq_n_f32(0.0f));
    return vbslq_f32(is_pos, inv, vmulq_f32(e, inv));
}

static inline float32x4_t neon_tanh(float32x4_t x) {
    float32x4_t ax = vabsq_f32(x);
    float32x4_t e = neon_exp_neg(vmulq_f32(vdupq_n_f32(-2.0f), ax));
    float32x4_t res_abs = vdivq_f32(vsubq_f32(vdupq_n_f32(1.0f), e), vaddq_f32(vdupq_n_f32(1.0f), e));
    uint32x4_t sign = vandq_u32(vreinterpretq_u32_f32(x), vdupq_n_u32(0x80000000u));
    return vreinterpretq_f32_u32(vorrq_u32(vreinterpretq_u32_f32(res_abs), sign));
}

static inline uint64_t splitmix64(uint64_t* state) {
    uint64_t z = (*state += 0x9e3779b97f4a7c15ULL);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
    return z ^ (z >> 31);
}

static inline float rng_uniform(uint64_t* state) {
    uint64_t r = splitmix64(state);
    float u = (float)((r >> 40) * 0x1.0p-24);
    if (u < 1e-9f) u = 1e-9f;
    if (u > 1.0f - 1e-9f) u = 1.0f - 1e-9f;
    return u;
}

static inline void add_bias_gelu(float* x, const float* b, int B, int D) {
    for (int i = 0; i < B; ++i) {
        float* row = x + i * D;
        int j = 0;
        for (; j + 4 <= D; j += 4) {
            float32x4_t v = vaddq_f32(vld1q_f32(row + j), vld1q_f32(b + j));
            vst1q_f32(row + j, neon_gelu(v));
        }
        for (; j < D; ++j) {
            row[j] = geluf(row[j] + b[j]);
        }
    }
}

static inline void add_bias_ln_gelu(
    float* x, const float* b, const float* ln_w, const float* ln_b, int B, int D
) {
    const float invD = 1.0f / (float)D;
    for (int i = 0; i < B; ++i) {
        float* row = x + i * D;
        float32x4_t vsum = vdupq_n_f32(0.0f);
        int j = 0;
        for (; j + 4 <= D; j += 4) {
            float32x4_t v = vaddq_f32(vld1q_f32(row + j), vld1q_f32(b + j));
            vst1q_f32(row + j, v);
            vsum = vaddq_f32(vsum, v);
        }
        float sum = vaddvq_f32(vsum);
        for (; j < D; ++j) {
            float v = row[j] + b[j];
            row[j] = v;
            sum += v;
        }
        float mu = sum * invD;
        float32x4_t vmu = vdupq_n_f32(mu);
        float32x4_t vvar = vdupq_n_f32(0.0f);
        j = 0;
        for (; j + 4 <= D; j += 4) {
            float32x4_t d = vsubq_f32(vld1q_f32(row + j), vmu);
            vvar = vfmaq_f32(vvar, d, d);
        }
        float var = vaddvq_f32(vvar);
        for (; j < D; ++j) {
            float d = row[j] - mu;
            var += d * d;
        }
        float inv_std = 1.0f / sqrtf(var * invD + 1e-5f);
        float32x4_t vis = vdupq_n_f32(inv_std);
        j = 0;
        for (; j + 4 <= D; j += 4) {
            float32x4_t d = vsubq_f32(vld1q_f32(row + j), vmu);
            float32x4_t norm = vmulq_f32(d, vis);
            float32x4_t y = vfmaq_f32(vld1q_f32(ln_b + j), norm, vld1q_f32(ln_w + j));
            vst1q_f32(row + j, neon_gelu(y));
        }
        for (; j < D; ++j) {
            float y = (row[j] - mu) * inv_std * ln_w[j] + ln_b[j];
            row[j] = geluf(y);
        }
    }
}

static inline void add_bias(float* x, const float* b, int B, int D) {
    for (int i = 0; i < B; ++i) {
        float* row = x + i * D;
        int j = 0;
        for (; j + 4 <= D; j += 4) {
            vst1q_f32(row + j, vaddq_f32(vld1q_f32(row + j), vld1q_f32(b + j)));
        }
        for (; j < D; ++j) {
            row[j] += b[j];
        }
    }
}

static inline int32_t pick_logit(const float* lo, int n, int greedy, uint64_t* rng) {
    int32_t best_i = 0;
    if (greedy) {
        float best_v = lo[0];
        for (int i = 1; i < n; ++i) {
            if (lo[i] > best_v) {
                best_v = lo[i];
                best_i = i;
            }
        }
        return best_i;
    }
    float best_v = -INFINITY;
    for (int i = 0; i < n; ++i) {
        float u = rng_uniform(rng);
        float g = -logf(-logf(u));
        float s = lo[i] + g;
        if (s > best_v || i == 0) {
            best_v = s;
            best_i = i;
        }
    }
    return best_i;
}

static inline float log_softmax_pick_ent(const float* lo, int n, int32_t chosen, float* out_ent) {
    float mx = lo[0];
    for (int i = 1; i < n; ++i) {
        if (lo[i] > mx) mx = lo[i];
    }
    float sum_exp = 0.0f;
    for (int i = 0; i < n; ++i) {
        sum_exp += expf(lo[i] - mx);
    }
    float lse = mx + logf(sum_exp);
    float ent = 0.0f;
    for (int i = 0; i < n; ++i) {
        float ls = lo[i] - lse;
        float p = expf(ls);
        float ls_c = ls < -1e4f ? -1e4f : ls;
        ent -= p * ls_c;
    }
    *out_ent = ent;
    return lo[chosen] - lse;
}

static const float USES_TABLE[N_TYPE][3] = {
    {0.0f, 0.0f, 0.0f}, // 0 NOOP
    {1.0f, 1.0f, 0.0f}, // 1 MOVE
    {1.0f, 1.0f, 0.0f}, // 2 ATTACK_MOVE
    {0.0f, 0.0f, 1.0f}, // 3 ATTACK
    {1.0f, 1.0f, 1.0f}, // 4 Q
    {1.0f, 1.0f, 1.0f}, // 5 W
    {1.0f, 1.0f, 1.0f}, // 6 E
    {1.0f, 1.0f, 1.0f}, // 7 R
    {1.0f, 1.0f, 0.0f}, // 8 BLINK
    {0.0f, 0.0f, 0.0f}, // 9 RECALL
    {0.0f, 0.0f, 0.0f}, // 10 STOP
    {0.0f, 0.0f, 0.0f}  // 11 POTION
};

static const uint8_t HERO_ZERO_SUB[11][12] = {
    {0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0}, // 0 warden: W, R
    {0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0}, // 1 ash: Q, W
    {0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0}, // 2 aatrox: R
    {0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0}, // 3 riven: W
    {0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0}, // 4 fiora: E
    {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, // 5 irelia: none
    {0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0}, // 6 camille: Q
    {0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0}, // 7 darius: Q, W
    {0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0}, // 8 mordekaiser: W
    {0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0}, // 9 volibear: Q
    {0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0}, // 10 sett: Q
};

FastWorkspace* fast_ws_create(int32_t max_B, int32_t h_dim, int32_t d_ent, int32_t self_in) {
    FastWorkspace* ws = (FastWorkspace*)calloc(1, sizeof(FastWorkspace));
    if (!ws) return NULL;
    ws->max_B = max_B;
    ws->max_h_dim = h_dim;
    ws->max_d_ent = d_ent;
    ws->max_self_in = self_in;

    size_t B = (size_t)max_B;
    ws->self_g      = (float*)aligned_alloc(64, ((B * self_in * sizeof(float) + 63) & ~63ULL));
    ws->self_h      = (float*)aligned_alloc(64, ((B * 128 * sizeof(float) + 63) & ~63ULL));
    ws->hero_x      = (float*)aligned_alloc(64, ((B * HERO_N * HERO_D * sizeof(float) + 63) & ~63ULL));
    ws->hh          = (float*)aligned_alloc(64, ((B * HERO_N * 48 * sizeof(float) + 63) & ~63ULL));
    ws->hero_cat    = (float*)aligned_alloc(64, ((B * 96 * sizeof(float) + 63) & ~63ULL));
    ws->hero_h      = (float*)aligned_alloc(64, ((B * 64 * sizeof(float) + 63) & ~63ULL));
    ws->ent_x       = (float*)aligned_alloc(64, ((B * ENT_MAX * ENT_D * sizeof(float) + 63) & ~63ULL));
    ws->e0          = (float*)aligned_alloc(64, ((B * ENT_MAX * d_ent * sizeof(float) + 63) & ~63ULL));
    ws->cq          = (float*)aligned_alloc(64, ((B * d_ent * sizeof(float) + 63) & ~63ULL));
    ws->ck          = (float*)aligned_alloc(64, ((B * ENT_MAX * d_ent * sizeof(float) + 63) & ~63ULL));
    ws->cv          = (float*)aligned_alloc(64, ((B * ENT_MAX * d_ent * sizeof(float) + 63) & ~63ULL));
    ws->ctx_in      = (float*)aligned_alloc(64, ((B * ENT_MAX * 2 * d_ent * sizeof(float) + 63) & ~63ULL));
    ws->e_ctx       = (float*)aligned_alloc(64, ((B * ENT_MAX * d_ent * sizeof(float) + 63) & ~63ULL));
    ws->fuse_in     = (float*)aligned_alloc(64, ((B * (128 + 64 + 2 * d_ent) * sizeof(float) + 63) & ~63ULL));
    ws->fused       = (float*)aligned_alloc(64, ((B * h_dim * sizeof(float) + 63) & ~63ULL));
    ws->gru_ih      = (float*)aligned_alloc(64, ((B * 3 * h_dim * sizeof(float) + 63) & ~63ULL));
    ws->gru_hh      = (float*)aligned_alloc(64, ((B * 3 * h_dim * sizeof(float) + 63) & ~63ULL));
    ws->h_new       = (float*)aligned_alloc(64, ((B * h_dim * sizeof(float) + 63) & ~63ULL));
    ws->lt_raw      = (float*)aligned_alloc(64, ((B * N_TYPE * sizeof(float) + 63) & ~63ULL));
    ws->cond_in     = (float*)aligned_alloc(64, ((B * (h_dim + 32) * sizeof(float) + 63) & ~63ULL));
    ws->h_c         = (float*)aligned_alloc(64, ((B * 128 * sizeof(float) + 63) & ~63ULL));
    ws->ld          = (float*)aligned_alloc(64, ((B * N_DIR * sizeof(float) + 63) & ~63ULL));
    ws->lr          = (float*)aligned_alloc(64, ((B * N_DIST * sizeof(float) + 63) & ~63ULL));
    ws->q_t         = (float*)aligned_alloc(64, ((B * d_ent * sizeof(float) + 63) & ~63ULL));
    ws->k_t         = (float*)aligned_alloc(64, ((B * ENT_MAX * d_ent * sizeof(float) + 63) & ~63ULL));
    ws->lg          = (float*)aligned_alloc(64, ((B * N_TGT * sizeof(float) + 63) & ~63ULL));
    ws->hero_id     = (int32_t*)aligned_alloc(64, ((B * sizeof(int32_t) + 63) & ~63ULL));
    ws->hero_valid  = (uint8_t*)aligned_alloc(64, ((B * HERO_N + 63) & ~63ULL));
    ws->mask_rows   = (uint8_t*)aligned_alloc(64, ((B * MASK_N + 63) & ~63ULL));
    ws->ent_slot_of = (int32_t*)aligned_alloc(64, ((B * ENT_MAX * sizeof(int32_t) + 63) & ~63ULL));
    ws->row_ent_off = (int32_t*)aligned_alloc(64, ((B * sizeof(int32_t) + 63) & ~63ULL));
    ws->row_ent_cnt = (int32_t*)aligned_alloc(64, ((B * sizeof(int32_t) + 63) & ~63ULL));
    ws->chosen_kind = (int32_t*)aligned_alloc(64, ((B * sizeof(int32_t) + 63) & ~63ULL));
    return ws;
}

void fast_ws_destroy(FastWorkspace* ws) {
    if (!ws) return;
    free(ws->self_g); free(ws->self_h); free(ws->hero_x); free(ws->hh);
    free(ws->hero_cat); free(ws->hero_h); free(ws->ent_x); free(ws->e0);
    free(ws->cq); free(ws->ck); free(ws->cv); free(ws->ctx_in); free(ws->e_ctx);
    free(ws->fuse_in); free(ws->fused); free(ws->gru_ih); free(ws->gru_hh);
    free(ws->h_new); free(ws->lt_raw); free(ws->cond_in); free(ws->h_c);
    free(ws->ld); free(ws->lr); free(ws->q_t); free(ws->k_t); free(ws->lg);
    free(ws->hero_id); free(ws->hero_valid); free(ws->mask_rows);
    free(ws->ent_slot_of); free(ws->row_ent_off); free(ws->row_ent_cnt); free(ws->chosen_kind);
    free(ws);
}

FastWorkspacePool* fast_pool_create(
    int32_t n_ws, int32_t max_B_per_ws, int32_t h_dim, int32_t d_ent, int32_t self_in
) {
    if (n_ws < 1) n_ws = 1;
    if (n_ws > MAX_POOL_WS) n_ws = MAX_POOL_WS;
    FastWorkspacePool* pool = (FastWorkspacePool*)calloc(1, sizeof(FastWorkspacePool));
    if (!pool) return NULL;
    pool->n_ws = n_ws;
    for (int i = 0; i < n_ws; ++i) {
        pool->ws[i] = fast_ws_create(max_B_per_ws, h_dim, d_ent, self_in);
    }
    return pool;
}

void fast_pool_destroy(FastWorkspacePool* pool) {
    if (!pool) return;
    for (int i = 0; i < pool->n_ws; ++i) {
        fast_ws_destroy(pool->ws[i]);
    }
    free(pool);
}

static int32_t encode_obs_core(
    const PolicyV2Weights* w,
    FastWorkspace* ws,
    const float* obs_all,
    const uint8_t* mask_all,
    const int64_t* row_idx,
    int B,
    int k_ent,
    int need_ctx,
    float* out_self,
    float* out_hero,
    float* out_ent,
    int32_t* out_hid,
    uint8_t* out_mask
) {
    const int obs_n = w->obs_n;
    const int self_in = w->self_in;
    const int h_dim = w->h_dim;
    const int d_ent = w->d_ent;
    const int fuse_in_d = 128 + 64 + 2 * d_ent;

    float* self_buf = out_self ? out_self : ws->self_g;
    float* hero_buf = out_hero ? out_hero : ws->hero_x;
    int32_t* hid_buf = out_hid ? out_hid : ws->hero_id;
    uint8_t* m_buf  = out_mask ? out_mask : ws->mask_rows;

    // 1. Gather obs & masks, compacting ONLY valid entities into ws->ent_x[0..n_valid-1]
    int32_t n_valid = 0;
    for (int b = 0; b < B; ++b) {
        int64_t r = row_idx ? row_idx[b] : (int64_t)b;
        const float* ob = obs_all + r * obs_n;

        float* sg = self_buf + b * self_in;
        memcpy(sg, ob, 112 * sizeof(float));
        int off = 112;
        memcpy(sg + off, ob + 352, 120 * sizeof(float));
        off += 120;
        if (w->terrain_brush) { memcpy(sg + off, ob + 1624, 16 * sizeof(float)); off += 16; }
        if (w->terrain_blink) { memcpy(sg + off, ob + 1640, 16 * sizeof(float)); off += 16; }
        if (w->combat_vis && w->combat_in > 0) { memcpy(sg + off, ob + 1656, (size_t)w->combat_in * sizeof(float)); off += w->combat_in; }

        int32_t hid = 0;
        if (obs_n >= 1808) {
            for (int k = 0; k < 11; ++k) {
                if (ob[1672 + k] > 0.5f) {
                    hid = k;
                    break;
                }
            }
        } else {
            if (ob[85] > 0.5f) hid = 3;
            else if (ob[86] > 0.5f) hid = 7;
            else if (ob[93] > 0.5f) hid = 4;
        }
        hid_buf[b] = hid;

        float* hx = hero_buf + b * (HERO_N * HERO_D);
        memcpy(hx, ob + 112 + w->hero_i0 * HERO_D, HERO_D * sizeof(float));
        memcpy(hx + HERO_D, ob + 112 + w->hero_i1 * HERO_D, HERO_D * sizeof(float));
        ws->hero_valid[b * 2 + 0] = (hx[0] > 0.5f);
        ws->hero_valid[b * 2 + 1] = (hx[HERO_D] > 0.5f);

        const float* ob_ent = ob + 472;
        if (out_ent) {
            float* eb = out_ent + (size_t)b * (ENT_MAX * ENT_D);
            memcpy(eb, ob_ent, (size_t)k_ent * ENT_D * sizeof(float));
            for (int s = k_ent; s < ENT_MAX; ++s) {
                eb[s * ENT_D] = 0.0f;
            }
        }
        ws->row_ent_off[b] = n_valid;
        int32_t cnt = 0;
        for (int s = 0; s < k_ent; ++s) {
            const float* es = ob_ent + s * ENT_D;
            if (es[0] > 0.5f) {
                memcpy(ws->ent_x + (size_t)n_valid * ENT_D, es, ENT_D * sizeof(float));
                ws->ent_slot_of[n_valid] = s;
                ++n_valid;
                ++cnt;
            }
        }
        ws->row_ent_cnt[b] = cnt;

        if (mask_all) {
            memcpy(m_buf + b * MASK_N, mask_all + r * MASK_N, MASK_N);
        }
    }

    // 2. self_enc: [B, self_in] -> [B, 128]
    gemm_nt(B, 128, self_in, self_buf, w->self_w, ws->self_h);
    add_bias_ln_gelu(ws->self_h, w->self_b, w->self_ln_w, w->self_ln_b, B, 128);

    // 3. hero_mlp: [B*2, 24] -> [B*2, 48], pool -> [B, 96], hero_proj -> [B, 64]
    gemm_nt(B * HERO_N, 48, HERO_D, hero_buf, w->hero_mlp_w, ws->hh);
    for (int b = 0; b < B; ++b) {
        uint8_t v0 = ws->hero_valid[b * 2 + 0];
        uint8_t v1 = ws->hero_valid[b * 2 + 1];
        float* h0 = ws->hh + (b * 2 + 0) * 48;
        float* h1 = ws->hh + (b * 2 + 1) * 48;
        float* dst = ws->hero_cat + b * 96;
        if (v0 && v1) {
            int j = 0;
            for (; j + 4 <= 48; j += 4) {
                float32x4_t vb = vld1q_f32(w->hero_mlp_b + j);
                float32x4_t a = neon_gelu(vaddq_f32(vld1q_f32(h0 + j), vb));
                float32x4_t c = neon_gelu(vaddq_f32(vld1q_f32(h1 + j), vb));
                vst1q_f32(dst + j, vmulq_f32(vdupq_n_f32(0.5f), vaddq_f32(a, c)));
                vst1q_f32(dst + 48 + j, vmaxq_f32(a, c));
            }
            for (; j < 48; ++j) {
                float a = geluf(h0[j] + w->hero_mlp_b[j]);
                float c = geluf(h1[j] + w->hero_mlp_b[j]);
                dst[j] = 0.5f * (a + c);
                dst[48 + j] = a > c ? a : c;
            }
        } else if (v0 || v1) {
            const float* src = v0 ? h0 : h1;
            int j = 0;
            for (; j + 4 <= 48; j += 4) {
                float32x4_t a = neon_gelu(vaddq_f32(vld1q_f32(src + j), vld1q_f32(w->hero_mlp_b + j)));
                vst1q_f32(dst + j, a);
                vst1q_f32(dst + 48 + j, a);
            }
            for (; j < 48; ++j) {
                float a = geluf(src[j] + w->hero_mlp_b[j]);
                dst[j] = a;
                dst[48 + j] = a;
            }
        } else {
            memset(dst, 0, 96 * sizeof(float));
        }
    }
    gemm_nt(B, 64, 96, ws->hero_cat, w->hero_proj_w, ws->hero_h);
    add_bias_gelu(ws->hero_h, w->hero_proj_b, B, 64);

    // 4 & 5. Compact ent_enc + cross_q/k/v ONLY on n_valid entities!
    if (n_valid > 0) {
        gemm_nt(n_valid, d_ent, ENT_D, ws->ent_x, w->ent_enc_w, ws->e0);
        add_bias_ln_gelu(ws->e0, w->ent_enc_b, w->ent_ln_w, w->ent_ln_b, n_valid, d_ent);

        gemm_nt(B, d_ent, 128, ws->self_h, w->cross_q_w, ws->cq);
        add_bias(ws->cq, w->cross_q_b, B, d_ent);

        gemm_nt(n_valid, d_ent, d_ent, ws->e0, w->cross_k_w, ws->ck);
        add_bias(ws->ck, w->cross_k_b, n_valid, d_ent);

        gemm_nt(n_valid, d_ent, d_ent, ws->e0, w->cross_v_w, ws->cv);
        add_bias(ws->cv, w->cross_v_b, n_valid, d_ent);
    }

    const float inv_sqrt_d = 1.0f / sqrtf((float)d_ent);
    for (int b = 0; b < B; ++b) {
        float* fi = ws->fuse_in + b * fuse_in_d;
        memcpy(fi, ws->self_h + b * 128, 128 * sizeof(float));
        memcpy(fi + 128, ws->hero_h + b * 64, 64 * sizeof(float));
        float* e_attn = fi + 192;
        float* e_max  = fi + 192 + d_ent;

        int32_t cnt = ws->row_ent_cnt[b];
        int32_t off = ws->row_ent_off[b];
        if (cnt == 0) {
            memset(e_attn, 0, (size_t)(2 * d_ent) * sizeof(float));
        } else {
            const float* q = ws->cq + b * d_ent;
            float cs[ENT_MAX];
            float mx = -FLT_MAX;
            for (int c = 0; c < cnt; ++c) {
                const float* kp = ws->ck + (size_t)(off + c) * d_ent;
                float dot = 0.0f;
                for (int j = 0; j < d_ent; ++j) dot += q[j] * kp[j];
                float sc = dot * inv_sqrt_d;
                cs[c] = sc;
                if (sc > mx) mx = sc;
            }
            float cw[ENT_MAX];
            float sum_exp = 0.0f;
            for (int c = 0; c < cnt; ++c) {
                float w_s = expf(cs[c] - mx);
                cw[c] = w_s;
                sum_exp += w_s;
            }
            float inv_sum = 1.0f / sum_exp;
            memset(e_attn, 0, (size_t)d_ent * sizeof(float));
            for (int j = 0; j < d_ent; ++j) e_max[j] = -FLT_MAX;
            for (int c = 0; c < cnt; ++c) {
                float a_s = cw[c] * inv_sum;
                const float* vp = ws->cv + (size_t)(off + c) * d_ent;
                const float* e0p = ws->e0 + (size_t)(off + c) * d_ent;
                for (int j = 0; j < d_ent; ++j) {
                    e_attn[j] += a_s * vp[j];
                    if (e0p[j] > e_max[j]) e_max[j] = e0p[j];
                }
            }
            if (need_ctx) {
                for (int c = 0; c < cnt; ++c) {
                    float* dst = ws->ctx_in + (size_t)(off + c) * (2 * d_ent);
                    memcpy(dst, ws->e0 + (size_t)(off + c) * d_ent, (size_t)d_ent * sizeof(float));
                    memcpy(dst + d_ent, e_attn, (size_t)d_ent * sizeof(float));
                }
            }
        }
    }

    // 6. fuse: [B, fuse_in_d] -> [B, h_dim]
    gemm_nt(B, h_dim, fuse_in_d, ws->fuse_in, w->fuse_w, ws->fused);
    add_bias_ln_gelu(ws->fused, w->fuse_b, w->fuse_ln_w, w->fuse_ln_b, B, h_dim);
    return n_valid;
}

static void gru_step(const PolicyV2Weights* w, FastWorkspace* ws, const float* h_in, float* h_out, int B) {
    const int H = w->h_dim;
    const int H3 = 3 * H;
    gemm_nt(B, H3, H, ws->fused, w->gru_w_ih, ws->gru_ih);
    gemm_nt(B, H3, H, h_in, w->gru_w_hh, ws->gru_hh);
    const float* bih_r = w->gru_b_ih;
    const float* bih_z = w->gru_b_ih + H;
    const float* bih_n = w->gru_b_ih + 2 * H;
    const float* bhh_r = w->gru_b_hh;
    const float* bhh_z = w->gru_b_hh + H;
    const float* bhh_n = w->gru_b_hh + 2 * H;
    const float32x4_t v_one = vdupq_n_f32(1.0f);

    for (int b = 0; b < B; ++b) {
        const float* ih_r = ws->gru_ih + b * H3;
        const float* ih_z = ih_r + H;
        const float* ih_n = ih_r + 2 * H;
        const float* hh_r = ws->gru_hh + b * H3;
        const float* hh_z = hh_r + H;
        const float* hh_n = hh_r + 2 * H;
        const float* ho = h_in + b * H;
        float* hn = h_out + b * H;

        int j = 0;
        for (; j + 4 <= H; j += 4) {
            float32x4_t r_arg = vaddq_f32(vaddq_f32(vld1q_f32(ih_r + j), vld1q_f32(bih_r + j)),
                                          vaddq_f32(vld1q_f32(hh_r + j), vld1q_f32(bhh_r + j)));
            float32x4_t z_arg = vaddq_f32(vaddq_f32(vld1q_f32(ih_z + j), vld1q_f32(bih_z + j)),
                                          vaddq_f32(vld1q_f32(hh_z + j), vld1q_f32(bhh_z + j)));
            float32x4_t r = neon_sigmoid(r_arg);
            float32x4_t z = neon_sigmoid(z_arg);
            float32x4_t hh_n_v = vaddq_f32(vld1q_f32(hh_n + j), vld1q_f32(bhh_n + j));
            float32x4_t n_arg = vfmaq_f32(vaddq_f32(vld1q_f32(ih_n + j), vld1q_f32(bih_n + j)), r, hh_n_v);
            float32x4_t n = neon_tanh(n_arg);
            float32x4_t one_mz = vsubq_f32(v_one, z);
            float32x4_t y = vfmaq_f32(vmulq_f32(one_mz, n), z, vld1q_f32(ho + j));
            vst1q_f32(hn + j, y);
        }
        for (; j < H; ++j) {
            float r = 1.0f / (1.0f + expf(-(ih_r[j] + bih_r[j] + hh_r[j] + bhh_r[j])));
            float z = 1.0f / (1.0f + expf(-(ih_z[j] + bih_z[j] + hh_z[j] + bhh_z[j])));
            float n = tanhf(ih_n[j] + bih_n[j] + r * (hh_n[j] + bhh_n[j]));
            hn[j] = (1.0f - z) * n + z * ho[j];
        }
    }
}

void fast_policy_act(
    const PolicyV2Weights* w,
    FastWorkspace* ws,
    const float* obs_all,
    const uint8_t* mask_all,
    const int64_t* row_idx,
    int32_t B,
    int32_t k_ent,
    const float* h_in,
    float* h_out,
    int32_t greedy,
    uint64_t seed,
    const int32_t* forced_act,
    int32_t* act_all,
    int64_t* out_act,
    float* out_logp,
    float* out_val,
    float* out_self,
    float* out_hero,
    float* out_ent,
    int32_t* out_hid,
    uint8_t* out_mask
) {
    if (B <= 0) return;
    if (k_ent < 1) k_ent = 1;
    if (k_ent > ENT_MAX) k_ent = ENT_MAX;
    const int H = w->h_dim;
    const int d_ent = w->d_ent;

    int32_t n_valid = encode_obs_core(
        w, ws, obs_all, mask_all, row_idx, B, k_ent, 1,
        out_self, out_hero, out_ent, out_hid, out_mask
    );

    // 7. GRU step
    gru_step(w, ws, h_in, h_out, B);

    // 8. Compact ent_mix + k_tgt ONLY on n_valid entities!
    if (n_valid > 0) {
        gemm_nt(n_valid, d_ent, 2 * d_ent, ws->ctx_in, w->ent_mix_w, ws->e_ctx);
        add_bias_ln_gelu(ws->e_ctx, w->ent_mix_b, w->ent_mix_ln_w, w->ent_mix_ln_b, n_valid, d_ent);

        gemm_nt(n_valid, d_ent, d_ent, ws->e_ctx, w->k_tgt_w, ws->k_t);
        add_bias(ws->k_t, w->k_tgt_b, n_valid, d_ent);
    }

    // 9. pi_type & v_head
    gemm_nt(B, N_TYPE, H, h_out, w->pi_type_w, ws->lt_raw);
    if (out_val) {
        gemm_nt(B, 1, H, h_out, w->v_head_w, out_val);
        for (int b = 0; b < B; ++b) out_val[b] += w->v_head_b[0];
    }

    const uint8_t* m_buf = out_mask ? out_mask : ws->mask_rows;
    const int32_t* hid_buf = out_hid ? out_hid : ws->hero_id;
    uint64_t rng = seed ? seed : 1ULL;
    const float neg = -FLT_MAX;

    int32_t* chosen_kind = ws->chosen_kind;
    for (int b = 0; b < B; ++b) {
        float* lt = ws->lt_raw + b * N_TYPE;
        const uint8_t* mb = m_buf + b * MASK_N;
        for (int i = 0; i < N_TYPE; ++i) {
            lt[i] = mb[i] ? (lt[i] + w->pi_type_b[i]) : neg;
        }
        int32_t k_act = forced_act ? forced_act[b * 4 + 0] : pick_logit(lt, N_TYPE, greedy, &rng);
        chosen_kind[b] = k_act;

        float* ci = ws->cond_in + b * (H + 32);
        memcpy(ci, h_out + b * H, (size_t)H * sizeof(float));
        memcpy(ci + H, w->type_emb_w + k_act * 32, 32 * sizeof(float));
    }

    // 10. cond -> pi_dir, pi_dist, q_tgt
    gemm_nt(B, 128, H + 32, ws->cond_in, w->cond_w, ws->h_c);
    add_bias_gelu(ws->h_c, w->cond_b, B, 128);

    gemm_nt(B, N_DIR, 128, ws->h_c, w->pi_dir_w, ws->ld);
    add_bias(ws->ld, w->pi_dir_b, B, N_DIR);

    gemm_nt(B, N_DIST, 128, ws->h_c, w->pi_dist_w, ws->lr);
    add_bias(ws->lr, w->pi_dist_b, B, N_DIST);

    gemm_nt(B, d_ent, 128, ws->h_c, w->q_tgt_w, ws->q_t);
    add_bias(ws->q_t, w->q_tgt_b, B, d_ent);

    // 11. Target logits (using compact valid k_t + precomputed bias dot for any invalid masked slot)
    const float inv_sqrt_d = 1.0f / sqrtf((float)d_ent);
    for (int b = 0; b < B; ++b) {
        const float* lt = ws->lt_raw + b * N_TYPE;
        const float* ld = ws->ld + b * N_DIR;
        const float* lr = ws->lr + b * N_DIST;
        const uint8_t* tmask = m_buf + b * MASK_N + N_TYPE;
        int32_t a0 = chosen_kind[b];

        float* lg = ws->lg + b * N_TGT;
        const float* qt = ws->q_t + b * d_ent;

        if (tmask[0] && a0 != ACT_ATTACK) {
            float dot = 0.0f;
            for (int j = 0; j < d_ent; ++j) dot += qt[j] * w->no_tgt_key[j];
            lg[0] = dot * inv_sqrt_d;
        } else {
            lg[0] = neg;
        }

        // Default slots 1..k_ent to bias_dot if tmask[1+s] else neg
        float bias_dot = 0.0f;
        int has_bias = 0;
        for (int s = 0; s < k_ent; ++s) {
            if (tmask[1 + s]) {
                if (!has_bias) {
                    for (int j = 0; j < d_ent; ++j) bias_dot += qt[j] * w->k_tgt_b[j];
                    bias_dot *= inv_sqrt_d;
                    has_bias = 1;
                }
                lg[1 + s] = bias_dot;
            } else {
                lg[1 + s] = neg;
            }
        }
        int32_t off = ws->row_ent_off[b];
        int32_t cnt = ws->row_ent_cnt[b];
        for (int c = 0; c < cnt; ++c) {
            int32_t s = ws->ent_slot_of[off + c];
            if (tmask[1 + s]) {
                const float* kt = ws->k_t + (size_t)(off + c) * d_ent;
                float dot = 0.0f;
                for (int j = 0; j < d_ent; ++j) dot += qt[j] * kt[j];
                lg[1 + s] = dot * inv_sqrt_d;
            }
        }
        for (int s = 1 + k_ent; s < N_TGT; ++s) {
            lg[s] = neg;
        }

        int32_t a1 = forced_act ? forced_act[b * 4 + 1] : pick_logit(ld, N_DIR, greedy, &rng);
        int32_t a2 = forced_act ? forced_act[b * 4 + 2] : pick_logit(lr, N_DIST, greedy, &rng);
        int32_t a3 = forced_act ? forced_act[b * 4 + 3] : pick_logit(lg, N_TGT, greedy, &rng);

        if (act_all) {
            int64_t r = row_idx ? row_idx[b] : (int64_t)b;
            int32_t* dst = act_all + r * 4;
            dst[0] = a0; dst[1] = a1; dst[2] = a2; dst[3] = a3;
        }
        if (out_act) {
            int64_t* oa = out_act + b * 4;
            oa[0] = a0; oa[1] = a1; oa[2] = a2; oa[3] = a3;
        }

        if (out_logp) {
            int32_t hid = hid_buf[b];
            if (hid < 0 || hid >= 11) hid = 0;
            int zero_sub = HERO_ZERO_SUB[hid][a0] != 0;
            float u0 = zero_sub ? 0.0f : USES_TABLE[a0][0];
            float u1 = zero_sub ? 0.0f : USES_TABLE[a0][1];
            float u2 = zero_sub ? 0.0f : USES_TABLE[a0][2];

            float e0, e1, e2, e3;
            float lp0 = log_softmax_pick_ent(lt, N_TYPE, a0, &e0);
            float lp1 = log_softmax_pick_ent(ld, N_DIR, a1, &e1);
            float lp2 = log_softmax_pick_ent(lr, N_DIST, a2, &e2);
            float lp3 = log_softmax_pick_ent(lg, N_TGT, a3, &e3);
            (void)e0; (void)e1; (void)e2; (void)e3;
            out_logp[b] = lp0 + u0 * lp1 + u1 * lp2 + u2 * lp3;
        }
    }
}

void fast_policy_value(
    const PolicyV2Weights* w,
    FastWorkspace* ws,
    const float* obs_all,
    const int64_t* row_idx,
    int32_t B,
    int32_t k_ent,
    const float* h_in,
    float* out_val
) {
    if (B <= 0) return;
    if (k_ent < 1) k_ent = 1;
    if (k_ent > ENT_MAX) k_ent = ENT_MAX;
    encode_obs_core(w, ws, obs_all, NULL, row_idx, B, k_ent, 0, NULL, NULL, NULL, NULL, NULL);
    gru_step(w, ws, h_in, ws->h_new, B);
    gemm_nt(B, 1, w->h_dim, ws->h_new, w->v_head_w, out_val);
    for (int b = 0; b < B; ++b) out_val[b] += w->v_head_b[0];
}

void fast_policy_act_pair_mt(
    const PolicyV2Weights* w_lrn,
    FastWorkspacePool* pool_lrn,
    const int64_t* rows_lrn,
    int32_t B_lrn,
    const float* h_lrn_in,
    float* h_lrn_out,
    int64_t* out_act_lrn,
    float* out_logp_lrn,
    float* out_val_lrn,
    float* out_self,
    float* out_hero,
    float* out_ent,
    int32_t* out_hid,
    uint8_t* out_mask,
    const PolicyV2Weights* w_hst,
    FastWorkspacePool* pool_hst,
    const int64_t* rows_hst,
    int32_t B_hst,
    const float* h_hst_in,
    float* h_hst_out,
    const float* obs_all,
    const uint8_t* mask_all,
    int32_t k_ent,
    int32_t greedy,
    uint64_t seed_lrn,
    uint64_t seed_hst,
    int32_t* act_all,
    int32_t n_lrn_slices
) {
    int32_t nl = n_lrn_slices > 0 ? n_lrn_slices : ((B_lrn >= 96 && pool_lrn->n_ws >= 3) ? 3 : 1);
    if (nl > pool_lrn->n_ws) nl = pool_lrn->n_ws;
    int32_t has_hst = (B_hst > 0 && w_hst && pool_hst) ? 1 : 0;
    int32_t total = nl + has_hst;
    const int H_l = w_lrn->h_dim;
    const int S_l = w_lrn->self_in;

    if (total <= 1) {
        fast_policy_act(
            w_lrn, pool_lrn->ws[0], obs_all, mask_all, rows_lrn, B_lrn, k_ent,
            h_lrn_in, h_lrn_out, greedy, seed_lrn, NULL, act_all,
            out_act_lrn, out_logp_lrn, out_val_lrn,
            out_self, out_hero, out_ent, out_hid, out_mask
        );
        return;
    }

    dispatch_apply((size_t)total, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t idx) {
        if ((int32_t)idx < nl) {
            int32_t s = (int32_t)idx;
            int32_t b0 = (B_lrn * s) / nl;
            int32_t b1 = (B_lrn * (s + 1)) / nl;
            int32_t bc = b1 - b0;
            if (bc <= 0) return;
            uint64_t s_seed = seed_lrn ^ ((uint64_t)(s + 1) * 0x9e3779b97f4a7c15ULL);
            fast_policy_act(
                w_lrn, pool_lrn->ws[s], obs_all, mask_all, rows_lrn + b0, bc, k_ent,
                h_lrn_in + (size_t)b0 * H_l,
                h_lrn_out + (size_t)b0 * H_l,
                greedy, s_seed, NULL, act_all,
                out_act_lrn ? (out_act_lrn + (size_t)b0 * 4) : NULL,
                out_logp_lrn ? (out_logp_lrn + b0) : NULL,
                out_val_lrn ? (out_val_lrn + b0) : NULL,
                out_self ? (out_self + (size_t)b0 * S_l) : NULL,
                out_hero ? (out_hero + (size_t)b0 * (HERO_N * HERO_D)) : NULL,
                out_ent ? (out_ent + (size_t)b0 * (ENT_MAX * ENT_D)) : NULL,
                out_hid ? (out_hid + b0) : NULL,
                out_mask ? (out_mask + (size_t)b0 * MASK_N) : NULL
            );
        } else {
            fast_policy_act(
                w_hst, pool_hst->ws[0], obs_all, mask_all, rows_hst, B_hst, k_ent,
                h_hst_in, h_hst_out, greedy, seed_hst, NULL, act_all,
                NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
            );
        }
    });
}

void fast_slice_ent(const float* src, float* dst, int32_t n_rows, int32_t k_out) {
    if (n_rows <= 0 || k_out <= 0) return;
    if (k_out > ENT_MAX) k_out = ENT_MAX;
    const size_t src_stride = (size_t)ENT_MAX * ENT_D;
    const size_t dst_stride = (size_t)k_out * ENT_D;
    const size_t copy_bytes = dst_stride * sizeof(float);
    const int32_t n_chunks = 8;
    dispatch_apply((size_t)n_chunks, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t c) {
        int32_t r0 = (int32_t)(((int64_t)n_rows * (int64_t)c) / n_chunks);
        int32_t r1 = (int32_t)(((int64_t)n_rows * (int64_t)(c + 1)) / n_chunks);
        for (int32_t r = r0; r < r1; ++r) {
            memcpy(dst + (size_t)r * dst_stride, src + (size_t)r * src_stride, copy_bytes);
        }
    });
}
