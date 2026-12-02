#include "moongpu_types.h"
#include <cuda_runtime.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define MGPU_EXPORT extern "C" __declspec(dllexport)
#else
#define MGPU_EXPORT extern "C" __attribute__((visibility("default")))
#endif

// ---------------------------------------------------------------- enums & constants
enum {
    UK_HERO = 0,
    UK_MELEE = 1,
    UK_RANGED = 2,
    UK_SIEGE = 3,
    UK_TOWER = 4,
    UK_CORE = 5,
    UK_BARRACKS = 6
};

enum { HK_WARDEN = 0, HK_ASH = 1 };
enum { DT_PHYS = 0, DT_MAGIC = 1, DT_TRUE = 2 };
enum { AK_BOLT = 0, AK_CONE = 1, AK_NOVA = 2, AK_ZONE = 3, AK_DASH = 4, AK_SELF_BUFF = 5, AK_SPECIAL = 6 };
enum { CC_NONE = 0, CC_SLOW = 1, CC_ROOT = 2, CC_STUN = 3 };
enum { ST_CLEAVE = 0, ST_MEND = 1, ST_CHARGE = 2, ST_SUNDER = 3, ST_WHET = 4, ST_WHIRL = 5, ST_VAULT = 6, ST_GROVE = 7 };
enum { ASH_NONE = 0, ASH_DRAW = 1, ASH_RUN = 2, ASH_VAULT = 3 };
enum { PASS_NONE = 0, PASS_ON_HIT_MAGIC = 1, PASS_BURN = 2, PASS_THORNS = 3, PASS_LIFELINE = 4, PASS_AP_AMP = 5, PASS_EMPOWER = 6 };
enum { ORD_IDLE = 0, ORD_MOVE = 1, ORD_ATTACK = 2, ORD_ATTACK_MOVE = 3 };

enum {
    ACT_NOOP = 0, ACT_MOVE = 1, ACT_ATTACK_MOVE = 2, ACT_ATTACK = 3,
    ACT_Q = 4, ACT_W = 5, ACT_E = 6, ACT_R = 7,
    ACT_BLINK = 8, ACT_RECALL = 9, ACT_STOP = 10, ACT_POTION = 11
};

enum {
    S_HP = 0, S_MP = 1, S_HP_REGEN = 2, S_MP_REGEN = 3, S_AD = 4,
    S_AP = 5, S_ARMOR = 6, S_MR = 7, S_AS = 8, S_AS_PCT = 9,
    S_MS = 10, S_RANGE = 11, S_CRIT = 12, S_CRIT_DMG = 13, S_LIFESTEAL = 14,
    S_OMNIVAMP = 15, S_HASTE = 16, S_ARMOR_PEN = 17, S_LETHALITY = 18, S_MAGIC_PEN = 19
};

static constexpr float DT = 1.0f / 30.0f;
static constexpr float TAU = 6.28318530718f;
static constexpr float PI = 3.14159265359f;
static constexpr float FIRST_WAVE = 12.0f;
static constexpr float WAVE_INTERVAL = 28.0f;
static constexpr float FILE_GAP = 0.5f;
static constexpr float RECALL_TIME = 5.0f;
static constexpr float BLINK_RANGE = 500.0f;
static constexpr float MINION_SIGHT = 800.0f;
static constexpr float LEDGE_SIGHT = 350.0f;
static constexpr float SHELL_TIME = 3.0f;
static constexpr float BASE_RADIUS = 2500.0f;
static constexpr int MGPU_DQ_CAP = 64;
static constexpr int ASH_STACK_CAP = 150;
static constexpr float ASH_WHET_TIME = 4.0f;
static constexpr float ASH_WHET_MS = 0.35f;
static constexpr float ASH_WHET_MS_DUR = 1.5f;
static constexpr float ASH_VAULT_PERCH = 0.38f;
static constexpr float ASH_VAULT_DIST = 750.0f;
static constexpr float ASH_VAULT_SPEED = 2800.0f;
static constexpr float ASH_VAULT_CONE = 35.0f * PI / 180.0f;
static constexpr float ASH_GROVE_DRAW = 2.5f;
static constexpr float ASH_GROVE_SPEED = 3200.0f;

struct EnvMasks {
    uint64_t u_lo; // slots 0..63
    uint64_t u_hi; // slots 64..111 (bits 0..47)
    uint64_t proj; // proj slots 0..63
};

struct StructCache {
    float x[14];
    float y[14];
    float r2[14];
    int n;
};

// ---------------------------------------------------------------- device helpers

__device__ __forceinline__ float clampf(float x, float lo, float hi) {
    return x < lo ? lo : (x > hi ? hi : x);
}

__device__ __forceinline__ float dist2(float ax, float ay, float bx, float by) {
    float dx = ax - bx, dy = ay - by;
    return sqrtf(dx * dx + dy * dy);
}

__device__ __forceinline__ float wrap_pi(float a) {
    a = fmodf(a + PI, TAU);
    if (a < 0.0f) a += TAU;
    return a - PI;
}

__device__ __forceinline__ float rand_f32(uint64_t* s) {
    uint64_t x = *s;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    *s = x;
    uint32_t v = (uint32_t)((x * 0x2545F4914F6CDD1DULL) >> 40);
    return (float)v * (1.0f / 16777216.0f);
}

__device__ __forceinline__ uint64_t seed_of(uint64_t base_seed, uint64_t env_idx, uint64_t episode) {
    uint64_t x = base_seed * 0x9E3779B97F4A7C15ULL + env_idx * 0xBF58476D1CE4E5B9ULL + episode * 0x94D049BB133111EBULL;
    x ^= x >> 31;
    x *= 0xD6E8FEB86659FD93ULL;
    return (x ^ (x >> 32)) | 1ULL;
}

__device__ __forceinline__ void mask_set_u(EnvMasks* m, int i) {
    if (i < 64) m->u_lo |= (1ULL << i);
    else m->u_hi |= (1ULL << (i - 64));
}

__device__ __forceinline__ void mask_clr_u(EnvMasks* m, int i) {
    if (i < 64) m->u_lo &= ~(1ULL << i);
    else m->u_hi &= ~(1ULL << (i - 64));
}

__device__ __forceinline__ void mask_set_p(EnvMasks* m, int i) { m->proj |= (1ULL << i); }
__device__ __forceinline__ void mask_clr_p(EnvMasks* m, int i) { m->proj &= ~(1ULL << i); }

__device__ __forceinline__ int collect_used(const EnvMasks* m, int* out) {
    int n = 0;
    uint64_t lo = m->u_lo;
    while (lo) {
        int b = __ffsll((long long)lo) - 1;
        out[n++] = b;
        lo &= lo - 1;
    }
    uint64_t hi = m->u_hi & 0x0000FFFFFFFFFFFFULL;
    while (hi) {
        int b = __ffsll((long long)hi) - 1;
        out[n++] = 64 + b;
        hi &= hi - 1;
    }
    return n;
}

__device__ void rebuild_masks_dev(const MgpuEnvState* st, EnvMasks* m) {
    uint64_t lo = 0, hi = 0, pr = 0;
    for (int i = 0; i < 64; ++i) if (st->u[i].used) lo |= (1ULL << i);
    for (int i = 64; i < MGPU_U; ++i) if (st->u[i].used) hi |= (1ULL << (i - 64));
    for (int i = 0; i < MGPU_P; ++i) if (st->proj[i].used) pr |= (1ULL << i);
    m->u_lo = lo; m->u_hi = hi; m->proj = pr;
}

static void rebuild_masks_host(const MgpuEnvState* st, EnvMasks* m) {
    uint64_t lo = 0, hi = 0, pr = 0;
    for (int i = 0; i < 64; ++i) if (st->u[i].used) lo |= (1ULL << i);
    for (int i = 64; i < MGPU_U; ++i) if (st->u[i].used) hi |= (1ULL << (i - 64));
    for (int i = 0; i < MGPU_P; ++i) if (st->proj[i].used) pr |= (1ULL << i);
    m->u_lo = lo; m->u_hi = hi; m->proj = pr;
}

__device__ __forceinline__ float pack_wire_coord(float x) {
    if (!isfinite(x)) return 0.0f;
    float q = roundf(x * 8.0f);
    q = clampf(q, 0.0f, 131071.0f);
    return q * 0.125f;
}

__device__ __forceinline__ void frame_pt(int team, float x, float y, float wf, float hf, float* ox, float* oy) {
    if (team == 0) { *ox = x; *oy = y; }
    else { *ox = wf - x; *oy = hf - y; }
}

__device__ __forceinline__ void frame_dir(int team, float dx, float dy, float* ox, float* oy) {
    if (team == 0) { *ox = dx; *oy = dy; }
    else { *ox = -dx; *oy = -dy; }
}

__device__ __forceinline__ float attack_period(const float* s) {
    float aps = clampf(s[S_AS] * (1.0f + s[S_AS_PCT]), 0.2f, 2.5f);
    return 1.0f / aps;
}

__device__ __forceinline__ float xp_for_next(int level) {
    return 190.0f + 95.0f * (float)level;
}

__device__ __forceinline__ float total_xp(const MgpuHeroExt* h) {
    float t = h->xp;
    for (int l = 1; l < h->level; ++l) t += xp_for_next(l);
    return t;
}

__device__ __forceinline__ bool has_passive(const MgpuStaticData* sd, const MgpuHeroExt* h, int passive) {
    for (int i = 0; i < 6; ++i) {
        int id = h->items[i];
        if (id > 0 && id < MGPU_ITEMS_N && sd->items[id].passive == passive) return true;
    }
    return false;
}

__device__ __forceinline__ void build_struct_cache(const MgpuStaticData* sd, const MgpuEnvState* st, StructCache* sc) {
    int n = 0;
    for (int s = MGPU_TEAM0_STRUCT_OFF; s < MGPU_U; ++s) {
        const MgpuUnitSlot& u = st->u[s];
        if (!u.used) continue;
        if (!u.alive && u.kind != UK_BARRACKS) continue;
        float rr = u.radius + sd->unit_clearance;
        sc->x[n] = u.pos_x;
        sc->y[n] = u.pos_y;
        sc->r2[n] = rr * rr;
        n++;
    }
    sc->n = n;
}

__device__ __forceinline__ bool walkable_sc(const MgpuStaticData* sd, const StructCache* sc, float px, float py) {
    if (px < 0.0f || py < 0.0f || px >= sd->wf || py >= sd->hf) return false;
    int cx = (int)clampf(floorf(px / sd->cell_size), 0.0f, (float)(MGPU_GRID - 1));
    int cy = (int)clampf(floorf(py / sd->cell_size), 0.0f, (float)(MGPU_GRID - 1));
    if (sd->nav_terrain[cy * MGPU_GRID + cx] != 0) return false;
    float ccx = ((float)cx + 0.5f) * sd->cell_size;
    float ccy = ((float)cy + 0.5f) * sd->cell_size;
    for (int s = 0; s < sc->n; ++s) {
        float dx = ccx - sc->x[s], dy = ccy - sc->y[s];
        if (dx * dx + dy * dy < sc->r2[s]) return false;
    }
    return true;
}

__device__ void snap_sc(const MgpuStaticData* sd, const StructCache* sc, float px, float py, float* ox, float* oy) {
    if (walkable_sc(sd, sc, px, py)) { *ox = px; *oy = py; return; }
    int cx = (int)clampf(floorf(px / sd->cell_size), 0.0f, (float)(MGPU_GRID - 1));
    int cy = (int)clampf(floorf(py / sd->cell_size), 0.0f, (float)(MGPU_GRID - 1));
    int c = cy * MGPU_GRID + cx;
    float tx = ((float)sd->snap_table[c][0] + 0.5f) * sd->cell_size;
    float ty = ((float)sd->snap_table[c][1] + 0.5f) * sd->cell_size;
    if (walkable_sc(sd, sc, tx, ty)) { *ox = tx; *oy = ty; return; }
    for (int r = 1; r <= 12; ++r) {
        for (int dy = -r; dy <= r; ++dy) {
            for (int dx = -r; dx <= r; ++dx) {
                if (abs(dx) != r && abs(dy) != r) continue;
                int nx = cx + dx, ny = cy + dy;
                if (nx < 0 || ny < 0 || nx >= MGPU_GRID || ny >= MGPU_GRID) continue;
                float qx = ((float)nx + 0.5f) * sd->cell_size;
                float qy = ((float)ny + 0.5f) * sd->cell_size;
                if (walkable_sc(sd, sc, qx, qy)) { *ox = qx; *oy = qy; return; }
            }
        }
    }
    *ox = clampf(px, 50.0f, sd->wf - 50.0f);
    *oy = clampf(py, 50.0f, sd->hf - 50.0f);
}

__device__ void slide_sc(const MgpuStaticData* sd, const StructCache* sc, float px, float py, float dx, float dy, float* ox, float* oy) {
    if (walkable_sc(sd, sc, px + dx, py + dy)) { *ox = px + dx; *oy = py + dy; return; }
    float l = sqrtf(dx * dx + dy * dy);
    if (l > 1e-4f) {
        float gx = dx, gy = dy;
        bool pushed = false;
        for (int s = 0; s < sc->n; ++s) {
            float rx = (px + gx) - sc->x[s], ry = (py + gy) - sc->y[s];
            float d2 = rx * rx + ry * ry;
            float rr = sqrtf(sc->r2[s]) + 45.0f;
            if (d2 > 1e-4f && d2 < rr * rr) {
                float d = sqrtf(d2);
                float nx = rx / d, ny = ry / d;
                float inward = gx * nx + gy * ny;
                if (inward < 0.0f) {
                    gx -= nx * inward;
                    gy -= ny * inward;
                    pushed = true;
                }
            }
        }
        if (pushed) {
            float gl = sqrtf(gx * gx + gy * gy);
            if (gl <= 1e-4f) {
                for (int s = 0; s < sc->n; ++s) {
                    float rx = (px + dx) - sc->x[s], ry = (py + dy) - sc->y[s];
                    float d2 = rx * rx + ry * ry;
                    float rr = sqrtf(sc->r2[s]) + 45.0f;
                    if (d2 > 1e-4f && d2 < rr * rr) {
                        float d = sqrtf(d2);
                        gx = -ry / d; gy = rx / d; gl = 1.0f; break;
                    }
                }
            }
            if (gl > 1e-4f) {
                float sx = gx * (l / gl), sy = gy * (l / gl);
                if (walkable_sc(sd, sc, px + sx, py + sy)) { *ox = px + sx; *oy = py + sy; return; }
                float asx = (sx >= 0.0f ? 55.0f : -55.0f), asy = (sy >= 0.0f ? 55.0f : -55.0f);
                if (fabsf(sx) > 0.2f * l && walkable_sc(sd, sc, px + sx, py) && walkable_sc(sd, sc, px + asx, py)) { *ox = px + sx; *oy = py; return; }
                if (fabsf(sy) > 0.2f * l && walkable_sc(sd, sc, px, py + sy) && walkable_sc(sd, sc, px, py + asy)) { *ox = px; *oy = py + sy; return; }
            }
        }
    }
    if (walkable_sc(sd, sc, px + dx, py) && walkable_sc(sd, sc, px + (dx >= 0.0f ? 55.0f : -55.0f), py)) { *ox = px + dx; *oy = py; return; }
    if (walkable_sc(sd, sc, px, py + dy) && walkable_sc(sd, sc, px, py + (dy >= 0.0f ? 55.0f : -55.0f))) { *ox = px; *oy = py + dy; return; }
    if (l > 1e-4f) {
        float ang = atan2f(dy, dx);
        static constexpr float offs[6] = { -0.785398f, 0.785398f, -1.570796f, 1.570796f, -2.356194f, 2.356194f };
        for (int k = 0; k < 6; ++k) {
            float tx = cosf(ang + offs[k]), ty = sinf(ang + offs[k]);
            if (!walkable_sc(sd, sc, px + tx * 80.0f, py + ty * 80.0f)) continue;
            float sx = tx * l, sy = ty * l;
            if (walkable_sc(sd, sc, px + sx, py + sy)) { *ox = px + sx; *oy = py + sy; return; }
            if (walkable_sc(sd, sc, px + sx, py) && walkable_sc(sd, sc, px + (sx >= 0.0f ? 55.0f : -55.0f), py)) { *ox = px + sx; *oy = py; return; }
            if (walkable_sc(sd, sc, px, py + sy) && walkable_sc(sd, sc, px, py + (sy >= 0.0f ? 55.0f : -55.0f))) { *ox = px; *oy = py + sy; return; }
        }
    }
    if (walkable_sc(sd, sc, px + dx, py)) { *ox = px + dx; *oy = py; return; }
    if (walkable_sc(sd, sc, px, py + dy)) { *ox = px; *oy = py + dy; return; }
    *ox = px; *oy = py;
}

__device__ bool grid_los_sc(const MgpuStaticData* sd, const StructCache* sc, float ax, float ay, float bx, float by) {
    float d = dist2(ax, ay, bx, by);
    float frac = (d > 600.0f) ? (600.0f / d) : 1.0f;
    float check_d = d * frac;
    float dx = (bx - ax) * frac, dy = (by - ay) * frac;
    int steps = (int)(check_d / (sd->cell_size * 0.7f) + 1.0f);
    if (steps < 1) steps = 1;
    for (int i = 0; i <= steps; ++i) {
        float t = (float)i / (float)steps;
        if (!walkable_sc(sd, sc, ax + dx * t, ay + dy * t)) return false;
    }
    return true;
}

__device__ __forceinline__ void get_mid_wp(const MgpuStaticData* sd, int team, int k, float* ox, float* oy) {
    int idx = (team == 0) ? k : (MGPU_MID_WP - 1 - k);
    *ox = sd->mid_wp[idx][0];
    *oy = sd->mid_wp[idx][1];
}

__device__ __forceinline__ float seg_dist(float px, float py, float ax, float ay, float bx, float by) {
    float abx = bx - ax, aby = by - ay;
    float d2 = abx * abx + aby * aby;
    float t = clampf(((px - ax) * abx + (py - ay) * aby) / (d2 > 1e-6f ? d2 : 1e-6f), 0.0f, 1.0f);
    return dist2(px, py, ax + abx * t, ay + aby * t);
}

__device__ int nearest_mid_wp(const MgpuStaticData* sd, int team, float px, float py) {
    int best = 0;
    float bd = 1e30f;
    for (int i = 0; i < MGPU_MID_WP - 1; ++i) {
        float ax, ay, bx, by;
        get_mid_wp(sd, team, i, &ax, &ay);
        get_mid_wp(sd, team, i + 1, &bx, &by);
        float d = seg_dist(px, py, ax, ay, bx, by);
        if (d < bd) { bd = d; best = i + 1; }
    }
    return best;
}

__device__ __forceinline__ uint8_t plateau_at(const MgpuStaticData* sd, float px, float py) {
    if (px < 0.0f || py < 0.0f || px >= sd->wf || py >= sd->hf) return 0;
    int cx = (int)clampf(floorf(px / sd->cell_size), 0.0f, (float)(MGPU_GRID - 1));
    int cy = (int)clampf(floorf(py / sd->cell_size), 0.0f, (float)(MGPU_GRID - 1));
    return sd->plateau_grid[cy * MGPU_GRID + cx];
}

__device__ __forceinline__ bool wall_at(const MgpuStaticData* sd, float px, float py) {
    if (px < 0.0f || py < 0.0f || px >= sd->wf || py >= sd->hf) return true;
    int cx = (int)clampf(floorf(px / sd->cell_size), 0.0f, (float)(MGPU_GRID - 1));
    int cy = (int)clampf(floorf(py / sd->cell_size), 0.0f, (float)(MGPU_GRID - 1));
    return sd->wall_grid[cy * MGPU_GRID + cx] != 0;
}

__device__ bool obstacle_at(const MgpuStaticData* sd, const MgpuEnvState* st, float px, float py) {
    if (wall_at(sd, px, py)) return true;
    for (int s = MGPU_TEAM0_STRUCT_OFF; s < MGPU_U; ++s) {
        const MgpuUnitSlot& u = st->u[s];
        if (!u.used) continue;
        if (dist2(px, py, u.pos_x, u.pos_y) <= u.radius) return true;
    }
    static constexpr int side_tw[6] = { 0, 1, 2, 6, 7, 8 };
    static constexpr int side_bk[2] = { 0, 2 };
    for (int tm = 0; tm < 2; ++tm) {
        for (int k = 0; k < 6; ++k) {
            float sx, sy;
            frame_pt(tm, sd->all_tower_pos[side_tw[k]][0], sd->all_tower_pos[side_tw[k]][1], sd->wf, sd->hf, &sx, &sy);
            if (dist2(px, py, sx, sy) <= sd->tower_radius) return true;
        }
        for (int k = 0; k < 2; ++k) {
            float sx, sy;
            frame_pt(tm, sd->all_barracks_pos[side_bk[k]][0], sd->all_barracks_pos[side_bk[k]][1], sd->wf, sd->hf, &sx, &sy);
            if (dist2(px, py, sx, sy) <= sd->barracks_radius) return true;
        }
    }
    return false;
}

__device__ __forceinline__ uint8_t brush_at(const MgpuStaticData* sd, float px, float py) {
    if (px < 0.0f || py < 0.0f || px >= sd->wf || py >= sd->hf) return 0;
    float pitch = sd->wf / (float)MGPU_BRUSH_RES;
    int ix = (int)clampf(floorf(px / pitch), 0.0f, (float)(MGPU_BRUSH_RES - 1));
    int iy = (int)clampf(floorf(py / pitch), 0.0f, (float)(MGPU_BRUSH_RES - 1));
    return sd->brush_grid[iy * MGPU_BRUSH_RES + ix];
}

__device__ __forceinline__ float sight_reach(int kind) {
    if (kind == UK_HERO) return 1400.0f;
    if (kind == UK_TOWER || kind == UK_CORE || kind == UK_BARRACKS) return 900.0f;
    if (kind == UK_MELEE || kind == UK_RANGED || kind == UK_SIEGE) return 800.0f;
    return 0.0f;
}

__device__ __forceinline__ bool targetable(const MgpuEnvState* st, int idx, int team) {
    const MgpuUnitSlot& u = st->u[idx];
    if (!u.used || !u.alive || u.team == team) return false;
    if (u.kind == UK_TOWER || u.kind == UK_BARRACKS || u.kind == UK_CORE) return u.vulnerable != 0;
    return true;
}

__device__ __forceinline__ bool fast_seen_unit(
    const MgpuEnvState* st, int team,
    const float* eye_x, const float* eye_y, const float* eye_r2, int n_eyes,
    const int32_t* ally_brush, int n_ab, int idx
) {
    const MgpuUnitSlot& tu = st->u[idx];
    if (!tu.used) return false;
    if (tu.team == team) return true;
    if (st->fog) {
        float cx = (floorf(clampf(tu.pos_x * 0.01f, 0.0f, 147.0f)) + 0.5f) * 100.0f;
        float cy = (floorf(clampf(tu.pos_y * 0.01f, 0.0f, 147.0f)) + 0.5f) * 100.0f;
        bool lit = false;
        for (int k = 0; k < n_eyes; ++k) {
            float dx = cx - eye_x[k], dy = cy - eye_y[k];
            if (dx * dx + dy * dy <= eye_r2[k]) { lit = true; break; }
        }
        if (!lit) return false;
    }
    if (tu.reveal > 0.0f) return true;
    if (tu.sheltered) return false;
    if (tu.brush == 0) return true;
    for (int k = 0; k < n_ab; ++k) if (ally_brush[k] == tu.brush) return true;
    return false;
}

__device__ bool aimable_slow(const MgpuEnvState* st, const EnvMasks* masks, int idx, int team) {
    if (!targetable(st, idx, team)) return false;
    const MgpuUnitSlot& tu = st->u[idx];
    if (st->fog) {
        float cx = (floorf(clampf(tu.pos_x * 0.01f, 0.0f, 147.0f)) + 0.5f) * 100.0f;
        float cy = (floorf(clampf(tu.pos_y * 0.01f, 0.0f, 147.0f)) + 0.5f) * 100.0f;
        int used_idx[MGPU_U];
        int nu = collect_used(masks, used_idx);
        bool lit = false;
        for (int ui = 0; ui < nu; ++ui) {
            const MgpuUnitSlot& eu = st->u[used_idx[ui]];
            if (!eu.alive || eu.team != team) continue;
            float r = sight_reach(eu.kind);
            if (r <= 0.0f) continue;
            float dx = cx - eu.pos_x, dy = cy - eu.pos_y;
            if (dx * dx + dy * dy <= r * r) { lit = true; break; }
        }
        if (!lit) return false;
    }
    if (tu.reveal > 0.0f) return true;
    if (tu.sheltered) return false;
    if (tu.brush == 0) return true;
    int used_idx[MGPU_U];
    int nu = collect_used(masks, used_idx);
    for (int ui = 0; ui < nu; ++ui) {
        const MgpuUnitSlot& o = st->u[used_idx[ui]];
        if (o.alive && o.team == team && o.brush == tu.brush) return true;
    }
    return false;
}

// ---------------------------------------------------------------- buffs & stats

__device__ void add_slow(MgpuUnitSlot* u, float val, float t) {
    if (val >= u->slow_v || u->slow_t <= 0.0f) { u->slow_v = val; u->slow_t = t; }
}
__device__ void add_root(MgpuUnitSlot* u, float t) { u->root_t = fmaxf(u->root_t, t); }
__device__ void add_stun(MgpuUnitSlot* u, float t) { u->stun_t = fmaxf(u->stun_t, t); }
__device__ void add_ms(MgpuUnitSlot* u, float val, float t, float dur) {
    if (val >= u->ms_v || u->ms_t <= 0.0f) { u->ms_v = val; u->ms_t = t; u->ms_dur = dur; }
}
__device__ void add_regen(MgpuUnitSlot* u, float val, float t) {
    if (val >= u->regen_v || u->regen_t <= 0.0f) { u->regen_v = val; u->regen_t = t; }
}
__device__ void add_empower(MgpuUnitSlot* u, float val, float t) {
    if (val >= u->empower_v || u->empower_t <= 0.0f) { u->empower_v = val; u->empower_t = t; }
}
__device__ void add_whet(MgpuUnitSlot* u, float val, float t) {
    if (val >= u->whet_v || u->whet_t <= 0.0f) { u->whet_v = val; u->whet_t = t; }
}
__device__ float ash_take_whet(MgpuUnitSlot* u) {
    if (u->whet_t <= 0.0f) return 0.0f;
    float v = u->whet_v;
    u->whet_t = 0.0f;
    u->whet_v = 0.0f;
    add_ms(u, ASH_WHET_MS, ASH_WHET_MS_DUR, ASH_WHET_MS_DUR);
    return v;
}
__device__ void add_shield(MgpuUnitSlot* u, float val, float t) {
    if (val <= 0.0f || t <= 0.0f) return;
    for (int i = 0; i < 4; ++i) {
        if (u->shield_t[i] <= 0.0f || u->shield_v[i] <= 0.0f) {
            u->shield_v[i] = val;
            u->shield_t[i] = t;
            u->shield_sum += val;
            return;
        }
    }
}
__device__ void clear_unit_buffs(MgpuUnitSlot* u) {
    u->slow_v = u->slow_t = u->root_t = u->stun_t = 0.0f;
    u->ms_v = u->ms_t = u->ms_dur = 0.0f;
    u->regen_v = u->regen_t = u->whet_v = u->whet_t = 0.0f;
    u->empower_v = u->empower_t = 0.0f;
    u->stats_t = u->stats_armor = u->stats_mr = 0.0f;
    u->shield_sum = 0.0f;
    for (int i = 0; i < 4; ++i) { u->shield_v[i] = 0.0f; u->shield_t[i] = 0.0f; }
}

__device__ void compute_hero_stats(const MgpuStaticData* sd, const MgpuUnitSlot* u, const MgpuHeroExt* h, float* out) {
    const MgpuHeroDefC& hd = sd->heroes[h->hero_kind == HK_ASH ? 1 : 0];
    float lv = (float)(h->level - 1);
    for (int i = 0; i < MGPU_STATS_F; ++i) out[i] = hd.base[i] + hd.per[i] * lv;
    for (int k = 0; k < 6; ++k) {
        int id = h->items[k];
        if (id > 0 && id < MGPU_ITEMS_N) {
            const float* is = sd->items[id].stats;
            for (int i = 0; i < MGPU_STATS_F; ++i) out[i] += is[i];
        }
    }
    if (u->stats_t > 0.0f) {
        out[S_ARMOR] += u->stats_armor;
        out[S_MR] += u->stats_mr;
    }
    float ms = 0.0f, slow = 0.0f;
    if (u->ms_t > 0.0f) ms = (u->ms_dur > 0.0f) ? (u->ms_v * (u->ms_t / u->ms_dur)) : u->ms_v;
    if (u->slow_t > 0.0f) slow = u->slow_v;
    if (has_passive(sd, h, PASS_AP_AMP)) out[S_AP] *= 1.25f;
    if (h->hero_kind == HK_ASH) out[S_LETHALITY] += (float)h->ash_stacks * 0.2f;
    out[S_MS] *= (1.0f + ms) * (1.0f - slow);
    if (out[S_CRIT] > 1.0f) out[S_CRIT] = 1.0f;
}

__device__ __forceinline__ void stop_mover(MgpuUnitSlot* u) { u->moving = 0; }

__device__ __forceinline__ void dash_to(MgpuUnitSlot* u, float to_x, float to_y, float speed, int slot) {
    float dx = to_x - u->pos_x, dy = to_y - u->pos_y;
    float len = sqrtf(dx * dx + dy * dy);
    stop_mover(u);
    u->dash_t = fmaxf(len / speed, DT);
    u->dash_vel_x = dx / u->dash_t;
    u->dash_vel_y = dy / u->dash_t;
    u->dash_slot = slot;
}

__device__ __forceinline__ void hero_teleport(MgpuEnvState* st, int hidx, float px, float py) {
    MgpuUnitSlot& u = st->u[hidx];
    u.pos_x = px; u.pos_y = py;
    u.prev_x = px; u.prev_y = py;
    u.ord_kind = ORD_IDLE; u.ord_target = -1;
    u.moving = 0; u.dash_t = 0.0f; u.dash_slot = 255;
}

__device__ __forceinline__ void spawn_point(const MgpuStaticData* sd, int team, float* ox, float* oy) {
    float px = sd->fountain[0] - 400.0f;
    float py = sd->fountain[1] + 400.0f;
    frame_pt(team, px, py, sd->wf, sd->hf, ox, oy);
}

__device__ __forceinline__ void give_gold(MgpuEnvState* st, int hidx, float amt) {
    if (hidx < 0 || hidx >= 2) return;
    st->hero[hidx].gold += amt;
    st->hero[hidx].total_gold += amt;
}

__device__ __forceinline__ void give_pickup_gold(MgpuEnvState* st, int hidx, float amt) {
    if (hidx < 0 || hidx >= 2) return;
    st->hero[hidx].gold += amt;
    st->hero[hidx].total_gold += amt;
    for (int a = 0; a < 2; ++a) {
        if (st->agent[a].team == hidx) st->agent[a].step_gold += amt;
    }
}

__device__ void give_xp(MgpuEnvState* st, int hidx, float amt) {
    if (hidx < 0 || hidx >= 2) return;
    MgpuHeroExt& h = st->hero[hidx];
    if (h.level >= 18) return;
    h.xp += amt;
    while (h.level < 18 && h.xp >= xp_for_next(h.level)) {
        h.xp -= xp_for_next(h.level);
        h.level += 1;
        h.points += 1;
    }
}

__device__ void share_xp(MgpuEnvState* st, float px, float py, int team, float xp) {
    MgpuUnitSlot& hu = st->u[team];
    if (!hu.used || !hu.alive) return;
    if (dist2(hu.pos_x, hu.pos_y, px, py) <= 1400.0f) give_xp(st, team, xp);
}

// ---------------------------------------------------------------- damage & abilities

struct DmgEvt {
    int32_t src;
    int32_t dst;
    int32_t dtype;
    int32_t flags;
    float amount;
};

struct DmgQueue {
    DmgEvt q[MGPU_DQ_CAP];
    int32_t n;
    __device__ void push(MgpuEnvState* st, int src, int dst, float amount, int dtype, int flags) {
        if (n >= MGPU_DQ_CAP) { st->overflow_dmg++; return; }
        q[n++] = { src, dst, dtype, flags, amount };
    }
};

__device__ __forceinline__ float mitigate(float amount, int dtype, const float* src, const float* dst) {
    if (dtype == DT_TRUE) return amount;
    float resist = 0.0f;
    if (dtype == DT_PHYS) resist = fmaxf(0.0f, dst[S_ARMOR] * (1.0f - src[S_ARMOR_PEN]) - src[S_LETHALITY]);
    else resist = fmaxf(0.0f, dst[S_MR] * (1.0f - src[S_MAGIC_PEN]));
    return amount * 100.0f / (100.0f + resist);
}

__device__ void die_unit(const MgpuStaticData* sd, MgpuEnvState* st, EnvMasks* masks, int e, int killer_in) {
    MgpuUnitSlot& u = st->u[e];
    u.alive = 0;
    u.hp = 0.0f;
    int killer = killer_in;
    if (u.kind == UK_HERO && (killer < 0 || killer >= 2)) {
        float t = st->time - 10.0f;
        int foe = 1 - u.team;
        if (st->hero[u.team].credit_t > t) killer = foe;
    }
    int enemy = 1 - u.team;
    if (u.kind == UK_MELEE || u.kind == UK_RANGED || u.kind == UK_SIEGE) {
        if (killer >= 0 && killer < 2) {
            st->hero[killer].cs += 1;
            if (st->hero[killer].hero_kind == HK_ASH && st->hero[killer].ash_stacks < ASH_STACK_CAP) {
                st->hero[killer].ash_stacks += 1;
            }
            give_pickup_gold(st, killer, u.gold_val);
        }
        share_xp(st, u.pos_x, u.pos_y, enemy, u.xp_val);
        u.used = 0;
        mask_clr_u(masks, e);
    } else if (u.kind == UK_TOWER) {
        st->towers_lost[u.team] += 1;
        st->hero[enemy].gold += 130.0f;
        st->hero[enemy].total_gold += 130.0f;
        if (killer >= 0 && killer < 2) give_pickup_gold(st, killer, u.gold_val);
        share_xp(st, u.pos_x, u.pos_y, enemy, u.xp_val);
        u.used = 0;
        mask_clr_u(masks, e);
    } else if (u.kind == UK_BARRACKS) {
        u.relight = sd->relight_time;
        st->lane_open[u.team] = 1;
        st->hero[enemy].gold += 60.0f;
        st->hero[enemy].total_gold += 60.0f;
        if (killer >= 0 && killer < 2) give_pickup_gold(st, killer, u.gold_val);
        share_xp(st, u.pos_x, u.pos_y, enemy, u.xp_val);
    } else if (u.kind == UK_CORE) {
        st->winner = enemy;
    } else if (u.kind == UK_HERO) {
        MgpuHeroExt& h = st->hero[u.team];
        h.deaths += 1;
        h.recall = 0.0f;
        h.respawn = 5.0f + 2.0f * (float)h.level + fminf(15.0f, st->time / 120.0f);
        st->team_kills[enemy] += 1;
        float bounty = 260.0f + 60.0f * (float)(h.streak < 6 ? h.streak : 6);
        h.streak = 0;
        if (killer >= 0 && killer < 2) {
            st->hero[killer].kills += 1;
            if (st->hero[killer].streak < 255) st->hero[killer].streak += 1;
            give_pickup_gold(st, killer, bounty);
        }
        if (killer != enemy && st->time - h.credit_t <= 10.0f) {
            st->hero[enemy].assists += 1;
            give_pickup_gold(st, enemy, 110.0f);
        }
        h.credit_t = -100.0f;
        share_xp(st, u.pos_x, u.pos_y, enemy, 110.0f + 45.0f * (float)h.level);
        clear_unit_buffs(&u);
        u.ord_kind = ORD_IDLE; u.ord_target = -1;
        u.atk_windup = 0.0f;
        u.dash_t = 0.0f; u.dash_slot = 255;
        stop_mover(&u);
        h.cracks = 0.0f; h.shell = 0.0f;
        if (h.hero_kind == HK_ASH) {
            h.ash_stacks /= 2;
            h.ash_phase = ASH_NONE;
            h.ash_n = 0; h.ash_seg = 0; h.ash_t = 0.0f;
            for (int k = 0; k < 4; ++k) { h.ash_pts[k][0] = 0.0f; h.ash_pts[k][1] = 0.0f; }
            h.ash_aim[0] = 0.0f; h.ash_aim[1] = 0.0f;
            h.ash_normal[0] = 0.0f; h.ash_normal[1] = 0.0f;
        }
    }
}

__device__ void apply_damage_queue(const MgpuStaticData* sd, MgpuEnvState* st, EnvMasks* masks, DmgQueue* dq) {
    for (int i = 0; i < dq->n; ++i) {
        DmgEvt d = dq->q[i];
        if (d.dst < 0 || d.dst >= MGPU_U) continue;
        MgpuUnitSlot& du = st->u[d.dst];
        if (!du.used || !du.alive) continue;
        if ((du.kind == UK_TOWER || du.kind == UK_BARRACKS || du.kind == UK_CORE) && !du.vulnerable) continue;

        float empty_stats[MGPU_STATS_F] = {0};
        bool has_src = (d.src >= 0 && d.src < MGPU_U && st->u[d.src].used);
        const float* ss = has_src ? st->u[d.src].stats : empty_stats;
        bool src_hero = (d.src >= 0 && d.src < 2);
        float raw = d.amount;
        bool is_basic = (d.flags & 1) != 0;
        bool is_ability = (d.flags & 2) != 0;
        bool dst_struct = (du.kind == UK_TOWER || du.kind == UK_BARRACKS || du.kind == UK_CORE);

        if (is_basic && src_hero) {
            const MgpuHeroExt& sh = st->hero[d.src];
            if (has_passive(sd, &sh, PASS_ON_HIT_MAGIC)) dq->push(st, d.src, d.dst, 35.0f, DT_MAGIC, 8);
            if (st->u[d.src].empower_t > 0.0f) {
                dq->push(st, d.src, d.dst, st->u[d.src].empower_v, DT_MAGIC, 8);
                st->u[d.src].empower_t = 0.0f;
                st->u[d.src].empower_v = 0.0f;
            }
            if (dst_struct) raw = fmaxf(raw, ss[S_AD] * 0.6f + ss[S_AP] * 0.5f);
        }
        if (has_src && du.kind == UK_HERO && (st->u[d.src].kind == UK_MELEE || st->u[d.src].kind == UK_RANGED)) {
            raw *= 0.8f;
        }

        float amt = mitigate(raw, d.dtype, ss, du.stats);
        float shown = amt;

        for (int s = 0; s < 4; ++s) {
            if (du.shield_t[s] <= 0.0f || du.shield_v[s] <= 0.0f || amt <= 0.0f) continue;
            float a = fminf(du.shield_v[s], amt);
            du.shield_v[s] -= a;
            amt -= a;
            du.shield_sum = fmaxf(0.0f, du.shield_sum - a);
            if (du.shield_v[s] <= 0.0f) du.shield_t[s] = 0.0f;
        }

        if (du.kind == UK_HERO) {
            MgpuHeroExt& dh = st->hero[du.team];
            if (has_passive(sd, &dh, PASS_LIFELINE) && dh.lifeline_cd <= 0.0f && du.hp - amt < du.hp_max * 0.3f) {
                dh.lifeline_cd = 60.0f;
                float sv = 150.0f + du.hp_max * 0.12f;
                float absorbed = fminf(sv, amt);
                amt -= absorbed;
                if (sv > absorbed) add_shield(&du, sv - absorbed, 4.0f);
            }
            if (has_passive(sd, &dh, PASS_THORNS) && is_basic && has_src && st->u[d.src].kind != UK_TOWER) {
                dq->push(st, d.dst, d.src, 12.0f + 0.15f * du.stats[S_ARMOR], DT_MAGIC, 8);
            }
            dh.recall = 0.0f;
        }

        float dealt = fminf(amt, du.hp);
        du.hp -= amt;
        du.last_hit = st->time;
        du.last_src = d.src;
        if (du.kind == UK_HERO && st->hero[du.team].hero_kind == HK_WARDEN) {
            float cap = du.hp_max * 0.4f;
            st->hero[du.team].cracks = fminf(cap, st->hero[du.team].cracks + dealt * 0.4f);
        }

        if (src_hero) {
            MgpuHeroExt& sh = st->hero[d.src];
            if (du.kind == UK_HERO) {
                sh.damage_done += dealt;
                sh.aggro_until = st->time + 2.5f;
                st->hero[du.team].credit_t = st->time;
            }
            float vamp = is_basic ? ss[S_LIFESTEAL] : (is_ability ? ss[S_OMNIVAMP] : 0.0f);
            if (vamp > 0.0f && st->u[d.src].alive) {
                st->u[d.src].hp = fminf(st->u[d.src].hp_max, st->u[d.src].hp + dealt * vamp);
            }
        }
        if (shown >= 1.0f) {
            for (int a = 0; a < 2; ++a) {
                int ag_slot = st->agent[a].team;
                if (d.dst == ag_slot) {
                    st->agent[a].step_taken += shown;
                    int cat = (d.src >= 0 && d.src < 2) ? 0 : ((d.src >= MGPU_TEAM0_STRUCT_OFF) ? 1 : 2);
                    st->agent[a].taken_by[cat] += shown;
                }
                if (d.src == ag_slot && du.kind == UK_HERO && du.team != ag_slot) {
                    st->agent[a].step_dealt += shown;
                }
            }
        }
        if (du.hp <= 0.0f) die_unit(sd, st, masks, d.dst, d.src);
    }
    dq->n = 0;
}

__device__ void displace_unit(const MgpuStaticData* sd, const StructCache* sc, MgpuEnvState* st, int dst, float cx, float cy, float amount) {
    if (amount == 0.0f || dst < 0 || dst >= MGPU_U) return;
    MgpuUnitSlot& u = st->u[dst];
    if (!u.used || !u.alive || u.kind == UK_TOWER || u.kind == UK_BARRACKS || u.kind == UK_CORE) return;
    if (u.dash_t > 0.0f) return;
    float dx = u.pos_x - cx, dy = u.pos_y - cy;
    float l = sqrtf(dx * dx + dy * dy);
    float dir_x = (l < 5.0f) ? 1.0f : dx / l;
    float dir_y = (l < 5.0f) ? 0.0f : dy / l;
    float step = (amount < 0.0f) ? -fminf(-amount, fmaxf(0.0f, l - 60.0f)) : amount;
    while (fabsf(step) > 30.0f && !walkable_sc(sd, sc, u.pos_x + dir_x * step, u.pos_y + dir_y * step)) {
        step *= 0.75f;
    }
    if (fabsf(step) > 30.0f) {
        float tx = clampf(u.pos_x + dir_x * step, 1.0f, sd->wf - 1.0f);
        float ty = clampf(u.pos_y + dir_y * step, 1.0f, sd->hf - 1.0f);
        dash_to(&u, tx, ty, 1500.0f, 255);
    }
}

__device__ void strike_unit(MgpuEnvState* st, DmgQueue* dq, int src, int dst, const MgpuAbilityC& a, float dmg) {
    dq->push(st, src, dst, dmg, a.dtype, 2);
    MgpuUnitSlot& u = st->u[dst];
    if (a.cc == CC_SLOW) add_slow(&u, a.cc_amt, a.cc_dur);
    else if (a.cc == CC_ROOT) add_root(&u, a.cc_dur);
    else if (a.cc == CC_STUN) add_stun(&u, a.cc_dur);
}

__device__ void circle_ability(const MgpuStaticData* sd, const StructCache* sc, MgpuEnvState* st, const EnvMasks* masks, DmgQueue* dq, int src, int team, float cx, float cy, float radius, const MgpuAbilityC& a, float dmg, float push) {
    uint64_t lo = masks->u_lo;
    while (lo) {
        int i = __ffsll((long long)lo) - 1; lo &= lo - 1;
        if (!targetable(st, i, team)) continue;
        const MgpuUnitSlot& u = st->u[i];
        if (dist2(u.pos_x, u.pos_y, cx, cy) > radius + u.radius) continue;
        strike_unit(st, dq, src, i, a, dmg);
        displace_unit(sd, sc, st, i, cx, cy, push);
    }
    uint64_t hi = masks->u_hi & 0x00000003FFFFFFFFULL; // slots 64..97 (no structures)
    while (hi) {
        int i = 64 + (__ffsll((long long)hi) - 1); hi &= hi - 1;
        if (!targetable(st, i, team)) continue;
        const MgpuUnitSlot& u = st->u[i];
        if (dist2(u.pos_x, u.pos_y, cx, cy) > radius + u.radius) continue;
        strike_unit(st, dq, src, i, a, dmg);
        displace_unit(sd, sc, st, i, cx, cy, push);
    }
}

// ---------------------------------------------------------------- casting

__device__ __forceinline__ float ability_dmg(const MgpuAbilityC& a, int rank, const float* s) {
    float r = (rank > 1) ? (float)(rank - 1) : 0.0f;
    return a.dmg + a.dmg_per * r + a.ad * s[S_AD] + a.ap * s[S_AP];
}

__device__ __forceinline__ float ability_cd(const MgpuAbilityC& a, int rank, const float* s) {
    float r = (rank > 1) ? (float)(rank - 1) : 0.0f;
    return (a.cd - a.cd_per * r) * 100.0f / (100.0f + s[S_HASTE]);
}

__device__ __forceinline__ bool ability_ready(const MgpuHeroExt& h, const MgpuHeroDefC& hd, int slot) {
    return h.rank[slot] > 0 && h.cd[slot] <= 0.0f && h.mp >= hd.abilities[slot].mana;
}

__device__ __forceinline__ bool slot_ready(const MgpuHeroExt& h, const MgpuHeroDefC& hd, int slot) {
    if (h.hero_kind == HK_ASH) {
        if (slot == 3 && h.ash_phase == ASH_DRAW) return true;
        if (slot == 2 && h.ash_phase == ASH_VAULT && h.ash_t > 0.0f) return true;
        if (h.ash_phase != ASH_NONE) return false;
    }
    return ability_ready(h, hd, slot);
}

__noinline__ __device__ bool ash_wall_ahead(const MgpuStaticData* sd, const StructCache* sc, const MgpuEnvState* st,
                                            float fx, float fy, float tx, float ty, float reach,
                                            float* owx, float* owy, float* onx, float* ony) {
    float dx = tx - fx, dy = ty - fy;
    float len = sqrtf(dx * dx + dy * dy);
    if (len < 1.0f) return false;
    float dir_x = dx / len, dir_y = dy / len;
    for (float s = 20.0f; s <= reach; s += 20.0f) {
        if (!obstacle_at(sd, st, fx + dir_x * s, fy + dir_y * s)) continue;
        float back = s - 20.0f;
        while (back > 0.0f && !walkable_sc(sd, sc, fx + dir_x * back, fy + dir_y * back)) back -= 20.0f;
        if (back < 0.0f) back = 0.0f;
        float ax = fx + dir_x * back, ay = fy + dir_y * back;
        float nx = 0.0f, ny = 0.0f;
        for (int i = 0; i < 16; ++i) {
            float ang = (float)i * (TAU / 16.0f);
            float ox = cosf(ang), oy = sinf(ang);
            if (obstacle_at(sd, st, ax + ox * 90.0f, ay + oy * 90.0f)) { nx -= ox; ny -= oy; }
        }
        float nl = sqrtf(nx * nx + ny * ny);
        *owx = ax; *owy = ay;
        if (nl < 0.01f) { *onx = -dir_x; *ony = -dir_y; }
        else { *onx = nx / nl; *ony = ny / nl; }
        return true;
    }
    return false;
}

__device__ __forceinline__ void ash_vault_dir(const MgpuHeroExt* h, float px, float py, float* odx, float* ody) {
    float wx = h->ash_aim[0] - px, wy = h->ash_aim[1] - py;
    float nx = h->ash_normal[0], ny = h->ash_normal[1];
    if (wx * wx + wy * wy < 1.0f) { *odx = nx; *ody = ny; return; }
    float base = atan2f(ny, nx);
    float off = clampf(wrap_pi(atan2f(wy, wx) - base), -ASH_VAULT_CONE, ASH_VAULT_CONE);
    *odx = cosf(base + off);
    *ody = sinf(base + off);
}

__noinline__ __device__ void ash_vault_begin(const MgpuStaticData* sd, const StructCache* sc, MgpuEnvState* st, int hidx, float cx, float cy) {
    MgpuUnitSlot& u = st->u[hidx];
    MgpuHeroExt& h = st->hero[hidx];
    const MgpuAbilityC& a = sd->heroes[1].abilities[2];
    float wx, wy, nx, ny;
    if (!ash_wall_ahead(sd, sc, st, u.pos_x, u.pos_y, cx, cy, a.range, &wx, &wy, &nx, &ny)) return;
    u.pos_x = wx; u.pos_y = wy;
    u.face = atan2f(ny, nx);
    stop_mover(&u);
    h.ash_phase = ASH_VAULT;
    h.ash_t = ASH_VAULT_PERCH;
    h.ash_aim[0] = cx; h.ash_aim[1] = cy;
    h.ash_normal[0] = nx; h.ash_normal[1] = ny;
    h.cast_lock = ASH_VAULT_PERCH + 0.1f;
}

__noinline__ __device__ void ash_vault_launch(const MgpuStaticData* sd, const StructCache* sc, MgpuUnitSlot* u, MgpuHeroExt* h) {
    float dx, dy;
    ash_vault_dir(h, u->pos_x, u->pos_y, &dx, &dy);
    u->face = atan2f(dy, dx);
    float l = ASH_VAULT_DIST;
    while (l > 50.0f && !walkable_sc(sd, sc, u->pos_x + dx * l, u->pos_y + dy * l)) l -= 25.0f;
    float tx = u->pos_x + dx * l, ty = u->pos_y + dy * l;
    h->ash_pts[0][0] = u->pos_x; h->ash_pts[0][1] = u->pos_y;
    h->ash_pts[1][0] = tx; h->ash_pts[1][1] = ty;
    dash_to(u, tx, ty, ASH_VAULT_SPEED, 255);
    h->ash_t = -1.0f;
}

__noinline__ __device__ void ash_vault_release(const MgpuStaticData* sd, const StructCache* sc, MgpuEnvState* st, int hidx, float cx, float cy) {
    MgpuHeroExt& h = st->hero[hidx];
    if (h.hero_kind != HK_ASH || h.ash_phase != ASH_VAULT || h.ash_t <= 0.0f) return;
    h.ash_aim[0] = cx; h.ash_aim[1] = cy;
    ash_vault_launch(sd, sc, &st->u[hidx], &h);
}

__noinline__ __device__ void ash_vault_hit(const MgpuStaticData* sd, MgpuEnvState* st, const EnvMasks* masks, DmgQueue* dq, int hidx) {
    const MgpuUnitSlot& u = st->u[hidx];
    const MgpuHeroExt& h = st->hero[hidx];
    const MgpuAbilityC& a = sd->heroes[1].abilities[2];
    float dmg = ability_dmg(a, h.rank[2], u.stats);
    float ax = h.ash_pts[0][0], ay = h.ash_pts[0][1];
    float bx = h.ash_pts[1][0], by = h.ash_pts[1][1];
    uint64_t lo = masks->u_lo;
    while (lo) {
        int i = __ffsll((long long)lo) - 1; lo &= lo - 1;
        if (!targetable(st, i, u.team)) continue;
        const MgpuUnitSlot& tu = st->u[i];
        if (seg_dist(tu.pos_x, tu.pos_y, ax, ay, bx, by) > a.radius + tu.radius) continue;
        strike_unit(st, dq, hidx, i, a, dmg);
    }
    uint64_t hi = masks->u_hi & 0x00000003FFFFFFFFULL;
    while (hi) {
        int i = 64 + (__ffsll((long long)hi) - 1); hi &= hi - 1;
        if (!targetable(st, i, u.team)) continue;
        const MgpuUnitSlot& tu = st->u[i];
        if (seg_dist(tu.pos_x, tu.pos_y, ax, ay, bx, by) > a.radius + tu.radius) continue;
        strike_unit(st, dq, hidx, i, a, dmg);
    }
}

__noinline__ __device__ void ash_plant(const MgpuStaticData* sd, const StructCache* sc, MgpuEnvState* st, int hidx, float cx, float cy) {
    MgpuUnitSlot& u = st->u[hidx];
    MgpuHeroExt& h = st->hero[hidx];
    if (h.ash_phase != ASH_DRAW || h.ash_n >= 4) return;
    const MgpuAbilityC& a = sd->heroes[1].abilities[3];
    float px = h.ash_pts[h.ash_n - 1][0], py = h.ash_pts[h.ash_n - 1][1];
    float dx = cx - px, dy = cy - py;
    float len = sqrtf(dx * dx + dy * dy);
    float dir_x = (len < 1.0f) ? cosf(u.face) : dx / len;
    float dir_y = (len < 1.0f) ? sinf(u.face) : dy / len;
    float l = clampf(len, 120.0f, a.range);
    while (l > 120.0f && !walkable_sc(sd, sc, px + dir_x * l, py + dir_y * l)) l -= 25.0f;
    float sx, sy;
    snap_sc(sd, sc, px + dir_x * l, py + dir_y * l, &sx, &sy);
    h.ash_pts[h.ash_n][0] = sx;
    h.ash_pts[h.ash_n][1] = sy;
    h.ash_n += 1;
    h.cast_lock = fmaxf(h.cast_lock, 0.2f);
}

__noinline__ __device__ void ash_grove_begin(const MgpuStaticData* sd, const StructCache* sc, MgpuEnvState* st, int hidx, float cx, float cy) {
    MgpuUnitSlot& u = st->u[hidx];
    MgpuHeroExt& h = st->hero[hidx];
    h.ash_phase = ASH_DRAW;
    h.ash_n = 1;
    h.ash_seg = 0;
    h.ash_t = ASH_GROVE_DRAW;
    for (int k = 0; k < 4; ++k) { h.ash_pts[k][0] = 0.0f; h.ash_pts[k][1] = 0.0f; }
    h.ash_aim[0] = 0.0f; h.ash_aim[1] = 0.0f;
    h.ash_normal[0] = 0.0f; h.ash_normal[1] = 0.0f;
    h.ash_pts[0][0] = u.pos_x; h.ash_pts[0][1] = u.pos_y;
    stop_mover(&u);
    ash_plant(sd, sc, st, hidx, cx, cy);
}

__noinline__ __device__ void ash_slash(const MgpuStaticData* sd, MgpuEnvState* st, const EnvMasks* masks, DmgQueue* dq, int hidx) {
    const MgpuUnitSlot& u = st->u[hidx];
    const MgpuHeroExt& h = st->hero[hidx];
    const MgpuAbilityC& a = sd->heroes[1].abilities[3];
    static constexpr float grove_mult[3] = { 1.0f, 1.4f, 2.0f };
    int sidx = h.ash_seg < 2 ? h.ash_seg : 2;
    float dmg = ability_dmg(a, h.rank[3], u.stats) * grove_mult[sidx];
    float ax = h.ash_pts[h.ash_seg][0], ay = h.ash_pts[h.ash_seg][1];
    float bx = h.ash_pts[h.ash_seg + 1][0], by = h.ash_pts[h.ash_seg + 1][1];
    uint64_t lo = masks->u_lo;
    while (lo) {
        int i = __ffsll((long long)lo) - 1; lo &= lo - 1;
        if (!targetable(st, i, u.team)) continue;
        const MgpuUnitSlot& tu = st->u[i];
        if (seg_dist(tu.pos_x, tu.pos_y, ax, ay, bx, by) > a.radius + tu.radius) continue;
        strike_unit(st, dq, hidx, i, a, dmg);
    }
    uint64_t hi = masks->u_hi & 0x00000003FFFFFFFFULL;
    while (hi) {
        int i = 64 + (__ffsll((long long)hi) - 1); hi &= hi - 1;
        if (!targetable(st, i, u.team)) continue;
        const MgpuUnitSlot& tu = st->u[i];
        if (seg_dist(tu.pos_x, tu.pos_y, ax, ay, bx, by) > a.radius + tu.radius) continue;
        strike_unit(st, dq, hidx, i, a, dmg);
    }
}

__device__ __forceinline__ void ash_cancel(MgpuHeroExt* h) {
    h->ash_phase = ASH_NONE;
    h->ash_n = 0; h->ash_seg = 0; h->ash_t = 0.0f;
    for (int k = 0; k < 4; ++k) { h->ash_pts[k][0] = 0.0f; h->ash_pts[k][1] = 0.0f; }
    h->ash_aim[0] = 0.0f; h->ash_aim[1] = 0.0f;
    h->ash_normal[0] = 0.0f; h->ash_normal[1] = 0.0f;
    h->cast_lock = 0.0f;
}

__device__ __forceinline__ void ash_finish(const MgpuStaticData* sd, MgpuHeroExt* h, int slot) {
    ash_cancel(h);
    h->cast_lock = sd->heroes[1].abilities[slot].recover;
}

__noinline__ __device__ void ash_tick(const MgpuStaticData* sd, const StructCache* sc, MgpuEnvState* st, EnvMasks* masks, DmgQueue* dq, int hidx) {
    MgpuUnitSlot& u = st->u[hidx];
    MgpuHeroExt& h = st->hero[hidx];
    if (h.ash_phase == ASH_NONE) return;
    if (u.stun_t > 0.0f && u.dash_t <= 0.0f) { ash_cancel(&h); return; }
    h.cast_lock = fmaxf(h.cast_lock, 0.1f);
    static constexpr float grove_perch[3] = { 0.22f, 0.22f, 0.45f };
    if (h.ash_phase == ASH_DRAW) {
        h.ash_t -= DT;
        if (h.ash_n < 4 && h.ash_t > 0.0f) return;
        if (h.ash_n < 2) { ash_cancel(&h); return; }
        h.ash_phase = ASH_RUN;
        h.ash_seg = 0;
        h.ash_pts[0][0] = u.pos_x; h.ash_pts[0][1] = u.pos_y;
        h.ash_t = grove_perch[0];
    } else if (h.ash_phase == ASH_RUN) {
        if (h.ash_t > 0.0f) {
            h.ash_t -= DT;
            float tx = h.ash_pts[h.ash_seg + 1][0], ty = h.ash_pts[h.ash_seg + 1][1];
            float dx = tx - u.pos_x, dy = ty - u.pos_y;
            u.face = (dx * dx + dy * dy > 1e-12f) ? atan2f(dy, dx) : 0.0f;
            if (h.ash_t <= 0.0f) {
                dash_to(&u, tx, ty, ASH_GROVE_SPEED, 255);
                h.ash_t = -1.0f;
            }
        } else if (u.dash_t <= 0.0f) {
            ash_slash(sd, st, masks, dq, hidx);
            apply_damage_queue(sd, st, masks, dq);
            h.ash_seg += 1;
            if (h.ash_seg + 1 >= h.ash_n) { ash_finish(sd, &h, 3); return; }
            int sidx = h.ash_seg < 2 ? h.ash_seg : 2;
            h.ash_t = grove_perch[sidx];
        }
    } else if (h.ash_phase == ASH_VAULT) {
        if (h.ash_t > 0.0f) {
            h.ash_t -= DT;
            float dx, dy;
            ash_vault_dir(&h, u.pos_x, u.pos_y, &dx, &dy);
            u.face = atan2f(dy, dx);
            if (h.ash_t <= 0.0f) ash_vault_launch(sd, sc, &u, &h);
        } else if (u.dash_t <= 0.0f) {
            ash_vault_hit(sd, st, masks, dq, hidx);
            apply_damage_queue(sd, st, masks, dq);
            ash_finish(sd, &h, 2);
        }
    }
}

__device__ void resolve_cast(const MgpuStaticData* sd, const StructCache* sc, MgpuEnvState* st, const EnvMasks* masks, DmgQueue* dq, int hidx) {
    MgpuUnitSlot& u = st->u[hidx];
    MgpuHeroExt& h = st->hero[hidx];
    int slot = h.cast_slot;
    float cx = h.cast_at_x, cy = h.cast_at_y;
    h.cast_slot = 255;
    const MgpuHeroDefC& hd = sd->heroes[h.hero_kind == HK_ASH ? 1 : 0];
    const MgpuAbilityC& a = hd.abilities[slot];
    int rank = h.rank[slot];
    float bonus = 0.0f;
    if (a.style == ST_CLEAVE) bonus = h.cracks * 0.25f;
    else if (a.style == ST_SUNDER) bonus = h.cracks * 0.6f;
    float dmg = ability_dmg(a, rank, u.stats) + bonus;
    float dx = cx - u.pos_x, dy = cy - u.pos_y;
    float len = sqrtf(dx * dx + dy * dy);
    float dir_x = (len > 1e-6f) ? dx / len : 1.0f;
    float dir_y = (len > 1e-6f) ? dy / len : 0.0f;
    float dir_ang = atan2f(dir_y, dir_x);

    if (a.kind == AK_CONE) {
        uint64_t lo = masks->u_lo;
        while (lo) {
            int i = __ffsll((long long)lo) - 1; lo &= lo - 1;
            if (!targetable(st, i, u.team)) continue;
            const MgpuUnitSlot& tu = st->u[i];
            float tdx = tu.pos_x - u.pos_x, tdy = tu.pos_y - u.pos_y;
            float td = sqrtf(tdx * tdx + tdy * tdy);
            if (td > a.range + tu.radius) continue;
            if (td > 80.0f && fabsf(wrap_pi(atan2f(tdy, tdx) - dir_ang)) > a.radius) continue;
            strike_unit(st, dq, hidx, i, a, dmg);
        }
        uint64_t hi = masks->u_hi & 0x00000003FFFFFFFFULL;
        while (hi) {
            int i = 64 + (__ffsll((long long)hi) - 1); hi &= hi - 1;
            if (!targetable(st, i, u.team)) continue;
            const MgpuUnitSlot& tu = st->u[i];
            float tdx = tu.pos_x - u.pos_x, tdy = tu.pos_y - u.pos_y;
            float td = sqrtf(tdx * tdx + tdy * tdy);
            if (td > a.range + tu.radius) continue;
            if (td > 80.0f && fabsf(wrap_pi(atan2f(tdy, tdx) - dir_ang)) > a.radius) continue;
            strike_unit(st, dq, hidx, i, a, dmg);
        }
    } else if (a.kind == AK_SELF_BUFF) {
        float k = (rank > 0) ? (float)(rank - 1) : 0.0f;
        u.stats_armor = a.buff_armor + a.buff_per_armor * k;
        u.stats_mr = a.buff_mr + a.buff_per_mr * k;
        u.stats_t = a.buff_dur;
        if (a.ms_pct > 0.0f) add_ms(&u, a.ms_pct, a.buff_dur, 0.0f);
        float sh = a.shield + a.shield_per * k;
        if (a.style == ST_MEND) { sh += h.cracks; h.cracks = 0.0f; }
        if (sh > 0.0f) add_shield(&u, sh + u.stats[S_HP] * 0.04f, a.buff_dur);
    } else if (a.kind == AK_DASH) {
        float l = fminf(len, a.range);
        while (l > 50.0f && !walkable_sc(sd, sc, u.pos_x + dir_x * l, u.pos_y + dir_y * l)) l -= 25.0f;
        dash_to(&u, u.pos_x + dir_x * l, u.pos_y + dir_y * l, a.speed, slot);
        if (a.buff_dur > 0.0f && a.ms_pct > 0.0f) add_ms(&u, a.ms_pct, a.buff_dur, 0.0f);
    } else if (a.kind == AK_SPECIAL && a.style == ST_SUNDER) {
        circle_ability(sd, sc, st, masks, dq, hidx, u.team, u.pos_x, u.pos_y, a.radius, a, dmg, 0.0f);
        h.shell = SHELL_TIME;
        add_ms(&u, 0.25f, SHELL_TIME, 0.0f);
    } else if (a.kind == AK_SPECIAL && a.style == ST_WHET) {
        u.atk_cd = 0.0f;
        add_whet(&u, dmg, ASH_WHET_TIME);
    } else if (a.kind == AK_SPECIAL && a.style == ST_WHIRL) {
        float whet_bonus = (u.whet_t > 0.0f) ? u.whet_v : 0.0f;
        bool hit_any = false;
        uint64_t lo = masks->u_lo;
        while (lo) {
            int i = __ffsll((long long)lo) - 1; lo &= lo - 1;
            if (!targetable(st, i, u.team)) continue;
            const MgpuUnitSlot& tu = st->u[i];
            if (tu.kind == UK_TOWER || tu.kind == UK_BARRACKS || tu.kind == UK_CORE) continue;
            if (dist2(tu.pos_x, tu.pos_y, u.pos_x, u.pos_y) > a.radius + tu.radius) continue;
            hit_any = true;
            float sdmg = u.stats[S_AD] + whet_bonus;
            int sflags = 1;
            float crit = u.stats[S_CRIT];
            bool do_crit = (st->crit_mode == 2 && crit > 0.0f) || (st->crit_mode == 0 && crit > 0.0f && rand_f32(&st->rng_state) < crit);
            if (do_crit) { sdmg *= 1.75f + u.stats[S_CRIT_DMG]; sflags |= 4; }
            dq->push(st, hidx, i, sdmg, DT_PHYS, sflags);
        }
        uint64_t hi = masks->u_hi & 0x00000003FFFFFFFFULL;
        while (hi) {
            int i = 64 + (__ffsll((long long)hi) - 1); hi &= hi - 1;
            if (!targetable(st, i, u.team)) continue;
            const MgpuUnitSlot& tu = st->u[i];
            if (tu.kind == UK_TOWER || tu.kind == UK_BARRACKS || tu.kind == UK_CORE) continue;
            if (dist2(tu.pos_x, tu.pos_y, u.pos_x, u.pos_y) > a.radius + tu.radius) continue;
            hit_any = true;
            float sdmg = u.stats[S_AD] + whet_bonus;
            int sflags = 1;
            float crit = u.stats[S_CRIT];
            bool do_crit = (st->crit_mode == 2 && crit > 0.0f) || (st->crit_mode == 0 && crit > 0.0f && rand_f32(&st->rng_state) < crit);
            if (do_crit) { sdmg *= 1.75f + u.stats[S_CRIT_DMG]; sflags |= 4; }
            dq->push(st, hidx, i, sdmg, DT_PHYS, sflags);
        }
        if (hit_any && whet_bonus > 0.0f) ash_take_whet(&u);
    } else if (a.kind == AK_SPECIAL && a.style == ST_VAULT) {
        ash_vault_begin(sd, sc, st, hidx, cx, cy);
    } else if (a.kind == AK_SPECIAL && a.style == ST_GROVE) {
        ash_grove_begin(sd, sc, st, hidx, cx, cy);
    }
}

__device__ void cast_ability(const MgpuStaticData* sd, const StructCache* sc, MgpuEnvState* st, const EnvMasks* masks, DmgQueue* dq, int hidx, int slot, float cx, float cy) {
    if (slot < 0 || slot > 3) return;
    MgpuUnitSlot& u = st->u[hidx];
    MgpuHeroExt& h = st->hero[hidx];
    const MgpuHeroDefC& hd = sd->heroes[h.hero_kind == HK_ASH ? 1 : 0];
    if (h.hero_kind == HK_ASH) {
        if (h.ash_phase == ASH_DRAW && slot == 3) { ash_plant(sd, sc, st, hidx, cx, cy); return; }
        if (h.ash_phase == ASH_VAULT && h.ash_t > 0.0f && slot == 2) { ash_vault_release(sd, sc, st, hidx, cx, cy); return; }
        if (h.ash_phase != ASH_NONE) return;
        if (slot == 2 && ability_ready(h, hd, 2)) {
            float wx, wy, nx, ny;
            if (!ash_wall_ahead(sd, sc, st, u.pos_x, u.pos_y, cx, cy, hd.abilities[2].range, &wx, &wy, &nx, &ny)) return;
        }
    }
    if (!ability_ready(h, hd, slot)) return;
    if (h.cast_lock > 0.0f || u.dash_t > 0.0f) {
        h.q_slot = slot;
        h.q_at_x = cx; h.q_at_y = cy;
        h.q_until = st->time + 0.35f;
        return;
    }
    const MgpuAbilityC& a = hd.abilities[slot];
    if (u.stun_t > 0.0f) return;
    if (a.kind == AK_DASH && u.root_t > 0.0f) return;
    h.q_slot = -1;
    u.reveal = 1.2f;
    h.mp -= a.mana;
    h.cd[slot] = ability_cd(a, h.rank[slot], u.stats);
    h.cd_max[slot] = h.cd[slot];
    h.recall = 0.0f;
    if (has_passive(sd, &h, PASS_EMPOWER)) add_empower(&u, 30.0f + 0.4f * u.stats[S_AP], 6.0f);
    if (a.kind != AK_SELF_BUFF) {
        float dx = cx - u.pos_x, dy = cy - u.pos_y;
        float len = sqrtf(dx * dx + dy * dy);
        u.face = (len > 1e-6f) ? atan2f(dy, dx) : 0.0f;
    }
    u.atk_windup = 0.0f;
    h.cast_slot = slot;
    h.cast_t = a.windup;
    h.cast_at_x = cx; h.cast_at_y = cy;
    h.cast_lock = a.windup + a.recover;
    if (a.windup <= 0.0f) resolve_cast(sd, sc, st, masks, dq, hidx);
}

// ---------------------------------------------------------------- sim_tick

__device__ void launch_basic(MgpuEnvState* st, EnvMasks* masks, DmgQueue* dq, int e, int target) {
    MgpuUnitSlot& u = st->u[e];
    u.reveal = 1.2f;
    float dmg = u.stats[S_AD];
    if (e < 2 && st->hero[e].hero_kind == HK_ASH) dmg += ash_take_whet(&u);
    int flags = 1;
    if (u.kind != UK_TOWER) {
        float crit = u.stats[S_CRIT];
        bool do_crit = false;
        if (st->crit_mode == 2 && crit > 0.0f) do_crit = true;
        else if (st->crit_mode == 0 && crit > 0.0f && rand_f32(&st->rng_state) < crit) do_crit = true;
        if (do_crit) { dmg *= 1.75f + u.stats[S_CRIT_DMG]; flags |= 4; }
    }
    const MgpuUnitSlot& tu = st->u[target];
    if (u.kind == UK_TOWER) {
        float max_hp = tu.hp_max;
        if (tu.kind == UK_MELEE) dmg = max_hp * 0.45f;
        else if (tu.kind == UK_RANGED) dmg = max_hp * 0.70f;
        else if (tu.kind == UK_SIEGE) dmg = max_hp * 0.14f;
        else {
            float ad = u.stats[S_AD] + st->time / 60.0f * 5.0f;
            dmg = ad * (1.0f + u.ramp);
            u.ramp = fminf(1.2f, u.ramp + 0.4f);
        }
    } else if (u.kind == UK_SIEGE && (tu.kind == UK_TOWER || tu.kind == UK_BARRACKS)) {
        dmg *= 1.6f;
    }
    if (u.atk_proj_speed <= 0.0f) {
        dq->push(st, e, target, dmg, DT_PHYS, flags);
        return;
    }
    uint64_t avail = ~masks->proj;
    if (!avail) { st->overflow_proj++; return; }
    int slot = __ffsll((long long)avail) - 1;
    st->proj[slot] = { 1, e, target, u.team, DT_PHYS, flags, u.pos_x, u.pos_y, u.atk_proj_speed, dmg };
    mask_set_p(masks, slot);
}

__device__ void sim_tick(const MgpuStaticData* sd, MgpuEnvState* st, EnvMasks* masks) {
    if (st->winner >= 0) return;

    int used_idx[MGPU_U];
    int nu = collect_used(masks, used_idx);

    // 1. prev pos
    for (int ui = 0; ui < nu; ++ui) {
        MgpuUnitSlot& u = st->u[used_idx[ui]];
        u.prev_x = u.pos_x;
        u.prev_y = u.pos_y;
    }

    // 3. time
    st->time += DT;

    StructCache sc;
    build_struct_cache(sd, st, &sc);

    // 4. waveSystem (mid lane only)
    if (st->time >= st->next_wave) {
        st->next_wave += WAVE_INTERVAL;
        st->wave += 1;
        st->file = 0;
        st->file_at = st->time;
    }
    static constexpr int wave_kinds[7] = { UK_MELEE, UK_MELEE, UK_MELEE, UK_SIEGE, UK_RANGED, UK_RANGED, UK_RANGED };
    while (st->file < 7 && st->time >= st->file_at) {
        int fi = st->file;
        int k = wave_kinds[fi];
        for (int ord = 0; ord < 2; ++ord) {
            int team = (ord + st->wave) & 1;
            bool breached = st->lane_open[1 - team] != 0;
            if (fi == 0 && st->lane_open[team] != 0) continue;
            if (k == UK_SIEGE && (st->wave % 3) != 0 && !breached) continue;
            int slot = -1;
            if (team == 0) {
                uint64_t avail = (~masks->u_lo) & 0x0003FFFFFFFFFFFCULL;
                if (avail) slot = __ffsll((long long)avail) - 1;
            } else {
                uint64_t avail_lo = (~masks->u_lo) & 0xFFFC000000000000ULL;
                if (avail_lo) slot = __ffsll((long long)avail_lo) - 1;
                else {
                    uint64_t avail_hi = (~masks->u_hi) & 0x00000003FFFFFFFFULL;
                    if (avail_hi) slot = 64 + (__ffsll((long long)avail_hi) - 1);
                }
            }
            if (slot < 0) { st->overflow_minion++; continue; }
            float sx, sy, nx, ny;
            get_mid_wp(sd, team, 0, &sx, &sy);
            get_mid_wp(sd, team, 1, &nx, &ny);
            float dx = sx - nx, dy = sy - ny;
            float l = sqrtf(dx * dx + dy * dy);
            float raw_x = sx - (l > 1e-6f ? dx / l : 0.0f) * 420.0f;
            float raw_y = sy - (l > 1e-6f ? dy / l : 0.0f) * 420.0f;
            float px, py;
            snap_sc(sd, &sc, raw_x, raw_y, &px, &py);
            const MgpuMinionDefC& md = sd->minions[k - UK_MELEE];
            MgpuUnitSlot& mu = st->u[slot];
            memset(&mu, 0, sizeof(MgpuUnitSlot));
            mu.used = 1; mu.alive = 1; mu.kind = k; mu.team = team; mu.eid = slot + 100;
            mu.pos_x = px; mu.pos_y = py; mu.prev_x = px; mu.prev_y = py;
            mu.face = (team == 0) ? 0.0f : PI;
            mu.radius = md.radius;
            mu.atk_target = -1; mu.ord_target = -1; mu.last_src = -1; mu.twr_target = -1; mu.dash_slot = 255;
            mu.last_hit = -100.0f;
            float min_t = st->time / 60.0f;
            for (int j = 0; j < MGPU_STATS_F; ++j) mu.stats[j] = md.stats[j] + md.growth[j] * min_t;
            bool emp = breached && (k == UK_SIEGE);
            if (emp) { mu.stats[S_HP] *= 2.0f; mu.stats[S_AD] *= 1.8f; }
            mu.hp = mu.stats[S_HP]; mu.hp_max = mu.stats[S_HP];
            mu.atk_proj_speed = md.proj_speed;
            mu.gold_val = md.gold + st->time / 120.0f;
            mu.xp_val = md.xp;
            mu.empowered = emp ? 1 : 0;
            mu.wp = nearest_mid_wp(sd, team, px, py);
            mask_set_u(masks, slot);
        }
        st->file += 1;
        st->file_at += FILE_GAP;
    }

    // 5. relightSystem
    bool held[2] = { false, false };
    for (int t = 0; t < 2; ++t) {
        if (st->u[t].used && st->u[t].alive) {
            if (plateau_at(sd, st->u[t].pos_x, st->u[t].pos_y) == (uint8_t)(2 - t)) held[1 - t] = true;
        }
    }
    bool struct_changed = false;
    for (int t = 0; t < 2; ++t) {
        int b_slot = (t == 0 ? MGPU_TEAM0_STRUCT_OFF : MGPU_TEAM1_STRUCT_OFF) + 3;
        MgpuUnitSlot& bu = st->u[b_slot];
        if (bu.used && !bu.alive && !held[t]) {
            bu.relight -= DT;
            if (bu.relight <= 0.0f) {
                bu.alive = 1;
                bu.hp = bu.hp_max * sd->relight_hp;
                st->lane_open[t] = 0;
                struct_changed = true;
            }
        }
    }
    if (struct_changed) build_struct_cache(sd, st, &sc);

    // 6. vulnerabilitySystem
    for (int t = 0; t < 2; ++t) {
        int base = (t == 0) ? MGPU_TEAM0_STRUCT_OFF : MGPU_TEAM1_STRUCT_OFF;
        bool outer_alive = st->u[base + 0].used && st->u[base + 0].alive;
        bool inner_alive = st->u[base + 1].used && st->u[base + 1].alive;
        bool high_alive  = st->u[base + 2].used && st->u[base + 2].alive;
        bool g0_alive    = st->u[base + 4].used && st->u[base + 4].alive;
        bool g1_alive    = st->u[base + 5].used && st->u[base + 5].alive;
        st->u[base + 0].vulnerable = 1;
        st->u[base + 1].vulnerable = !outer_alive ? 1 : 0;
        st->u[base + 2].vulnerable = !inner_alive ? 1 : 0;
        st->u[base + 3].vulnerable = !high_alive ? 1 : 0;
        bool guard_open = (st->lane_open[t] != 0);
        st->u[base + 4].vulnerable = guard_open ? 1 : 0;
        st->u[base + 5].vulnerable = guard_open ? 1 : 0;
        st->u[base + 6].vulnerable = (!g0_alive && !g1_alive) ? 1 : 0;
    }

    // 7. statsSystem
    for (int t = 0; t < 2; ++t) {
        MgpuUnitSlot& u = st->u[t];
        MgpuHeroExt& h = st->hero[t];
        compute_hero_stats(sd, &u, &h, u.stats);
        if (u.stats[S_HP] > u.hp_max && u.alive) u.hp += u.stats[S_HP] - u.hp_max;
        u.hp_max = u.stats[S_HP];
        if (u.hp > u.hp_max) u.hp = u.hp_max;
        if (h.mp > u.stats[S_MP]) h.mp = u.stats[S_MP];
        if (u.alive) {
            u.hp = fminf(u.hp_max, u.hp + u.stats[S_HP_REGEN] * DT);
            h.mp = fminf(u.stats[S_MP], h.mp + u.stats[S_MP_REGEN] * DT);
        }
    }
    for (int s = MGPU_TEAM0_STRUCT_OFF; s < MGPU_U; ++s) {
        MgpuUnitSlot& u = st->u[s];
        if (u.used && u.alive && (st->time - u.last_hit > 8.0f)) {
            u.hp = fminf(u.hp_max, u.hp + u.stats[S_HP_REGEN] * DT);
        }
    }

    // Collect living units & precompute per-team sight eyes and seen_bits[MGPU_U]
    nu = collect_used(masks, used_idx);
    int live[MGPU_U];
    int n_live = 0;
    float ex[2][64], ey[2][64], er2[2][64];
    int en[2] = { 0, 0 };
    int32_t ab[2][64];
    int abn[2] = { 0, 0 };

    for (int ui = 0; ui < nu; ++ui) {
        int i = used_idx[ui];
        const MgpuUnitSlot& u = st->u[i];
        if (!u.alive) continue;
        live[n_live++] = i;
        int tm = u.team;
        if (tm < 2) {
            float r = sight_reach(u.kind);
            if (r > 0.0f && en[tm] < 64) {
                int k = en[tm]++;
                ex[tm][k] = u.pos_x; ey[tm][k] = u.pos_y; er2[tm][k] = r * r;
            }
            if (u.brush != 0 && abn[tm] < 64) ab[tm][abn[tm]++] = u.brush;
        }
    }

    uint8_t seen_bits[MGPU_U];
    for (int li = 0; li < n_live; ++li) {
        int i = live[li];
        const MgpuUnitSlot& tu = st->u[i];
        uint8_t b = 0;
        for (int tm = 0; tm < 2; ++tm) {
            if (tu.team == tm) { b |= (1u << tm); continue; }
            if (st->fog) {
                float cx = (floorf(clampf(tu.pos_x * 0.01f, 0.0f, 147.0f)) + 0.5f) * 100.0f;
                float cy = (floorf(clampf(tu.pos_y * 0.01f, 0.0f, 147.0f)) + 0.5f) * 100.0f;
                bool lit = false;
                for (int k = 0; k < en[tm]; ++k) {
                    float dx = cx - ex[tm][k], dy = cy - ey[tm][k];
                    if (dx * dx + dy * dy <= er2[tm][k]) { lit = true; break; }
                }
                if (!lit) continue;
            }
            if (tu.reveal > 0.0f) { b |= (1u << tm); continue; }
            if (tu.sheltered) continue;
            if (tu.brush == 0) { b |= (1u << tm); continue; }
            for (int k = 0; k < abn[tm]; ++k) if (ab[tm][k] == tu.brush) { b |= (1u << tm); break; }
        }
        seen_bits[i] = b;
    }

    auto is_aimable_fast = [&](int idx, int tm) -> bool {
        return targetable(st, idx, tm) && ((seen_bits[idx] & (1u << tm)) != 0);
    };

    // 8. minionSystem
    uint32_t tick_idx = (uint32_t)(st->time * 30.0f);
    for (int li = 0; li < n_live; ++li) {
        int i = live[li];
        MgpuUnitSlot& u = st->u[i];
        if (u.kind != UK_MELEE && u.kind != UK_RANGED && u.kind != UK_SIEGE) continue;
        bool keep = (u.ord_kind == ORD_ATTACK) && (u.ord_target >= 0) && is_aimable_fast(u.ord_target, u.team) &&
                    (dist2(st->u[u.ord_target].pos_x, st->u[u.ord_target].pos_y, u.pos_x, u.pos_y) < MINION_SIGHT + 300.0f);
        bool slot_due = ((tick_idx + (uint32_t)u.eid) % 10u) == 0u;
        bool target_is_hero = (u.ord_target >= 0 && u.ord_target < 2);
        if (!keep || (slot_due && target_is_hero)) {
            int best = -1;
            float bs = 1e30f;
            for (int lj = 0; lj < n_live; ++lj) {
                int j = live[lj];
                if (!is_aimable_fast(j, u.team)) continue;
                const MgpuUnitSlot& cu = st->u[j];
                if (fabsf(cu.pos_x - u.pos_x) > MINION_SIGHT + 220.0f || fabsf(cu.pos_y - u.pos_y) > MINION_SIGHT + 220.0f) continue;
                float cd = dist2(cu.pos_x, cu.pos_y, u.pos_x, u.pos_y) - cu.radius;
                if (cd > MINION_SIGHT) continue;
                float score = cd;
                if (cu.kind == UK_HERO) score += (st->hero[j].aggro_until > st->time) ? -2000.0f : 1200.0f;
                else if (cu.kind == UK_TOWER || cu.kind == UK_CORE || cu.kind == UK_BARRACKS) score += 600.0f;
                else score += (float)(((uint32_t)cu.eid ^ (uint32_t)u.eid) & 3u) * 40.0f;
                if (score < bs) { bs = score; best = j; }
            }
            if (best >= 0) { u.ord_kind = ORD_ATTACK; u.ord_target = best; continue; }
            if (u.ord_kind == ORD_ATTACK) {
                u.ord_kind = ORD_MOVE; u.ord_target = -1;
                u.ord_point_x = u.pos_x; u.ord_point_y = u.pos_y;
                u.wp = nearest_mid_wp(sd, u.team, u.pos_x, u.pos_y);
            }
        } else continue;
        float wx, wy;
        while (u.wp < MGPU_MID_WP) {
            get_mid_wp(sd, u.team, u.wp, &wx, &wy);
            if (dist2(u.pos_x, u.pos_y, wx, wy) < 300.0f) u.wp += 1;
            else break;
        }
        if (u.wp < MGPU_MID_WP) get_mid_wp(sd, u.team, u.wp, &wx, &wy);
        else frame_pt(1 - u.team, sd->core[0], sd->core[1], sd->wf, sd->hf, &wx, &wy);
        u.ord_kind = ORD_MOVE; u.ord_target = -1;
        u.ord_point_x = wx; u.ord_point_y = wy;
    }

    DmgQueue dq;
    dq.n = 0;

    // 10. towerSystem
    for (int s = MGPU_TEAM0_STRUCT_OFF; s < MGPU_U; ++s) {
        MgpuUnitSlot& u = st->u[s];
        if (!u.used || !u.alive || u.kind != UK_TOWER) continue;
        float range = u.stats[S_RANGE];
        u.atk_cd -= DT;
        int prev = u.twr_target;
        if (u.twr_target >= 0) {
            if (!is_aimable_fast(u.twr_target, u.team) ||
                dist2(st->u[u.twr_target].pos_x, st->u[u.twr_target].pos_y, u.pos_x, u.pos_y) > range + st->u[u.twr_target].radius) {
                u.twr_target = -1;
            }
        }
        int best = -1;
        float bs = 1e30f;
        bool ally_near = st->u[u.team].alive && (dist2(st->u[u.team].pos_x, st->u[u.team].pos_y, u.pos_x, u.pos_y) < range + 200.0f);
        for (int lj = 0; lj < n_live; ++lj) {
            int j = live[lj];
            if (j >= MGPU_TEAM0_STRUCT_OFF) continue;
            if (!is_aimable_fast(j, u.team)) continue;
            const MgpuUnitSlot& cu = st->u[j];
            float cd = dist2(cu.pos_x, cu.pos_y, u.pos_x, u.pos_y) - cu.radius;
            if (cd > range) continue;
            float sc_val = cd;
            if (cu.kind == UK_HERO) {
                if (st->hero[j].aggro_until > st->time && ally_near && (u.twr_target < 0 || u.twr_target >= 2)) {
                    u.twr_target = j;
                }
                sc_val += 10000.0f;
            }
            if (sc_val < bs) { bs = sc_val; best = j; }
        }
        if (u.twr_target < 0) u.twr_target = best;
        if (u.twr_target != prev) u.ramp = 0.0f;
        if (u.twr_target < 0) { u.ramp = 0.0f; continue; }
        if (u.atk_cd <= 0.0f) {
            u.atk_cd = attack_period(u.stats);
            launch_basic(st, masks, &dq, s, u.twr_target);
        }
    }

    // 12. castSystem
    for (int t = 0; t < 2; ++t) {
        MgpuHeroExt& h = st->hero[t];
        MgpuUnitSlot& u = st->u[t];
        if (h.cast_slot < 4) {
            if (!u.alive || u.stun_t > 0.0f) {
                h.cast_slot = 255; h.cast_lock = 0.0f;
                continue;
            }
            h.cast_t -= DT;
            if (h.cast_t <= 0.0f) resolve_cast(sd, &sc, st, masks, &dq, t);
        } else if (h.q_slot >= 0) {
            if (h.cast_lock > 0.0f) continue;
            int qs = h.q_slot; float qx = h.q_at_x, qy = h.q_at_y, qu = h.q_until;
            h.q_slot = -1;
            if (st->time <= qu) cast_ability(sd, &sc, st, masks, &dq, t, qs, qx, qy);
        }
    }

    // 13. controlSystem
    for (int li = 0; li < n_live; ++li) {
        int i = live[li];
        MgpuUnitSlot& u = st->u[i];
        if (u.kind == UK_TOWER || u.kind == UK_CORE || u.kind == UK_BARRACKS) continue;
        u.atk_cd -= DT;
        bool is_h = (u.kind == UK_HERO);
        bool unstoppable = (u.atk_windup > 0.0f) && (u.whet_t > 0.0f || u.empower_t > 0.0f) && (u.atk_target >= 0) && is_aimable_fast(u.atk_target, u.team);
        bool locked = !unstoppable && (u.stun_t > 0.0f || u.dash_t > 0.0f || (is_h && (st->hero[i].cast_lock > 0.0f || st->hero[i].recall > 0.0f)));
        if (locked) { u.atk_windup = 0.0f; stop_mover(&u); continue; }
        int target = -1;
        if (unstoppable) {
            target = u.atk_target;
        } else if (u.ord_kind == ORD_IDLE) {
            stop_mover(&u);
        } else if (u.ord_kind == ORD_MOVE) {
            u.goal_x = u.ord_point_x; u.goal_y = u.ord_point_y; u.moving = 1;
            float sx, sy; snap_sc(sd, &sc, u.ord_point_x, u.ord_point_y, &sx, &sy);
            if (dist2(u.pos_x, u.pos_y, sx, sy) < 15.0f) { u.ord_kind = ORD_IDLE; stop_mover(&u); }
        } else if (u.ord_kind == ORD_ATTACK) {
            if (u.ord_target >= 0 && is_aimable_fast(u.ord_target, u.team)) target = u.ord_target;
            else { u.ord_kind = ORD_IDLE; u.ord_target = -1; stop_mover(&u); }
        } else if (u.ord_kind == ORD_ATTACK_MOVE) {
            float acq = fmaxf(u.stats[S_RANGE] + u.radius, 700.0f);
            float bd = 1e30f;
            for (int lj = 0; lj < n_live; ++lj) {
                int j = live[lj];
                if (!is_aimable_fast(j, u.team)) continue;
                const MgpuUnitSlot& cu = st->u[j];
                if (fabsf(cu.pos_x - u.pos_x) > acq + 220.0f || fabsf(cu.pos_y - u.pos_y) > acq + 220.0f) continue;
                float cd = dist2(cu.pos_x, cu.pos_y, u.pos_x, u.pos_y) - cu.radius;
                if (cd > acq) continue;
                float d = dist2(cu.pos_x, cu.pos_y, u.ord_point_x, u.ord_point_y) - cu.radius;
                if (d < bd) { bd = d; target = j; }
            }
            if (target < 0) {
                u.goal_x = u.ord_point_x; u.goal_y = u.ord_point_y; u.moving = 1;
                float sx, sy; snap_sc(sd, &sc, u.ord_point_x, u.ord_point_y, &sx, &sy);
                if (dist2(u.pos_x, u.pos_y, sx, sy) < 40.0f) u.ord_kind = ORD_IDLE;
            }
        }
        if (target < 0) { u.atk_windup = 0.0f; continue; }
        const MgpuUnitSlot& tu = st->u[target];
        float reach = u.stats[S_RANGE] + u.radius + tu.radius;
        float td = dist2(u.pos_x, u.pos_y, tu.pos_x, tu.pos_y);
        if (u.atk_windup > 0.0f && u.atk_target == target && (unstoppable || td <= reach + 150.0f)) {
            stop_mover(&u);
            u.face = atan2f(tu.pos_y - u.pos_y, tu.pos_x - u.pos_x);
            u.atk_windup -= DT;
            if (u.atk_windup <= 0.0f) {
                u.atk_windup = 0.0f;
                u.atk_cd = attack_period(u.stats) * 0.78f;
                launch_basic(st, masks, &dq, i, target);
            }
        } else if (td <= reach) {
            stop_mover(&u);
            u.face = atan2f(tu.pos_y - u.pos_y, tu.pos_x - u.pos_x);
            if (u.atk_cd <= 0.0f) {
                u.atk_target = target;
                u.atk_windup = attack_period(u.stats) * 0.22f;
            }
        } else {
            u.atk_windup = 0.0f;
            if (u.ord_kind != ORD_IDLE) { u.goal_x = tu.pos_x; u.goal_y = tu.pos_y; u.moving = 1; }
            else stop_mover(&u);
        }
    }

    // 14. movement & separate
    float move_hx[MGPU_U], move_hy[MGPU_U];
    for (int li = 0; li < n_live; ++li) {
        int i = live[li];
        MgpuUnitSlot& u = st->u[i];
        move_hx[i] = 0.0f; move_hy[i] = 0.0f;
        if (u.kind == UK_TOWER || u.kind == UK_CORE || u.kind == UK_BARRACKS) continue;
        if (!walkable_sc(sd, &sc, u.pos_x, u.pos_y)) snap_sc(sd, &sc, u.pos_x, u.pos_y, &u.pos_x, &u.pos_y);
        if (u.dash_t > 0.0f) {
            float step = fminf(DT, u.dash_t);
            u.pos_x += u.dash_vel_x * step;
            u.pos_y += u.dash_vel_y * step;
            bool casting = (i < 2 && st->hero[i].cast_slot < 4);
            if (!casting) u.face = atan2f(u.dash_vel_y, u.dash_vel_x);
            u.dash_t -= DT;
            if (u.dash_t <= 0.0f) {
                u.dash_t = 0.0f;
                snap_sc(sd, &sc, u.pos_x, u.pos_y, &u.pos_x, &u.pos_y);
                int slot = u.dash_slot;
                u.dash_slot = 255;
                if (slot < 4 && i < 2) {
                    const MgpuHeroDefC& hd = sd->heroes[st->hero[i].hero_kind == HK_ASH ? 1 : 0];
                    const MgpuAbilityC& a = hd.abilities[slot];
                    st->hero[i].cast_lock = fmaxf(st->hero[i].cast_lock, a.recover);
                    if (a.radius > 0.0f) {
                        circle_ability(sd, &sc, st, masks, &dq, i, u.team, u.pos_x, u.pos_y, a.radius, a, ability_dmg(a, st->hero[i].rank[slot], u.stats), 0.0f);
                    }
                }
            }
            continue;
        }
        if (u.stun_t > 0.0f || u.root_t > 0.0f || !u.moving) continue;
        float gx = u.goal_x, gy = u.goal_y;
        snap_sc(sd, &sc, gx, gy, &gx, &gy);
        if ((u.kind == UK_HERO || u.ord_kind != ORD_MOVE) && !grid_los_sc(sd, &sc, u.pos_x, u.pos_y, gx, gy)) {
            int wp = nearest_mid_wp(sd, u.team, u.pos_x, u.pos_y);
            bool forward = (((gx - u.pos_x) + (gy - u.pos_y)) * (u.team == 0 ? 1.0f : -1.0f)) >= 0.0f;
            if (forward) {
                while (wp < MGPU_MID_WP - 1) {
                    float wx, wy;
                    get_mid_wp(sd, u.team, wp, &wx, &wy);
                    if (dist2(u.pos_x, u.pos_y, wx, wy) < 350.0f) wp++;
                    else break;
                }
            } else {
                while (wp > 0) {
                    float wx, wy;
                    get_mid_wp(sd, u.team, wp, &wx, &wy);
                    if (dist2(u.pos_x, u.pos_y, wx, wy) < 350.0f) wp--;
                    else break;
                }
            }
            if (wp < MGPU_MID_WP) get_mid_wp(sd, u.team, wp, &gx, &gy);
            snap_sc(sd, &sc, gx, gy, &gx, &gy);
        }
        float dx = gx - u.pos_x, dy = gy - u.pos_y;
        float l = sqrtf(dx * dx + dy * dy);
        if (l < 5.0f) { u.moving = 0; continue; }
        float step = fminf(u.stats[S_MS] * DT, l);
        float vx = (dx / l) * step, vy = (dy / l) * step;
        float nx, ny;
        slide_sc(sd, &sc, u.pos_x, u.pos_y, vx, vy, &nx, &ny);
        float moved_x = nx - u.pos_x, moved_y = ny - u.pos_y;
        if (moved_x * moved_x + moved_y * moved_y > 0.25f) u.face = atan2f(moved_y, moved_x);
        else u.face = atan2f(dy, dx);
        move_hx[i] = cosf(u.face); move_hy[i] = sinf(u.face);
        u.pos_x = nx; u.pos_y = ny;
        if (step >= l && dist2(u.pos_x, u.pos_y, u.goal_x, u.goal_y) < 15.0f) u.moving = 0;
    }

    for (int li = 0; li < n_live; ++li) {
        int i = live[li];
        MgpuUnitSlot& a = st->u[i];
        if (a.kind == UK_TOWER || a.kind == UK_CORE || a.kind == UK_BARRACKS) continue;
        for (int lj = li + 1; lj < n_live; ++lj) {
            int j = live[lj];
            MgpuUnitSlot& b = st->u[j];
            if (b.kind == UK_TOWER || b.kind == UK_CORE || b.kind == UK_BARRACKS) continue;
            float min_d = a.radius + b.radius;
            float dx = b.pos_x - a.pos_x, dy = b.pos_y - a.pos_y;
            if (fabsf(dx) > min_d || fabsf(dy) > min_d) continue;
            float l = sqrtf(dx * dx + dy * dy);
            if (l >= min_d) continue;
            float dir_x = (l < 1e-3f) ? cosf((float)(i * 7 + j)) : dx / l;
            float dir_y = (l < 1e-3f) ? sinf((float)(i * 7 + j)) : dy / l;
            bool a_in = (move_hx[i] * dir_x + move_hy[i] * dir_y) > 0.0f;
            bool b_in = (move_hx[j] * dir_x + move_hy[j] * dir_y) < 0.0f;
            if (!a_in && !b_in) continue;
            float share = (a_in && b_in) ? 0.5f : 1.0f;
            float gap = min_d - l;
            if (a_in) slide_sc(sd, &sc, a.pos_x, a.pos_y, -dir_x * gap * share, -dir_y * gap * share, &a.pos_x, &a.pos_y);
            if (b_in) slide_sc(sd, &sc, b.pos_x, b.pos_y,  dir_x * gap * share,  dir_y * gap * share, &b.pos_x, &b.pos_y);
        }
    }

    // 15. coverSystem
    bool climbed[2] = { false, false };
    for (int li = 0; li < n_live; ++li) {
        int i = live[li];
        MgpuUnitSlot& u = st->u[i];
        if (u.kind == UK_TOWER || u.kind == UK_CORE || u.kind == UK_BARRACKS) continue;
        uint8_t on = plateau_at(sd, u.pos_x, u.pos_y);
        u.sheltered = (on == (uint8_t)(u.team + 1)) ? 1 : 0;
        if (on != 0 && on != (uint8_t)(u.team + 1)) climbed[on - 1] = true;
    }
    for (int li = 0; li < n_live; ++li) {
        int i = live[li];
        MgpuUnitSlot& u = st->u[i];
        if (u.kind == UK_TOWER || u.kind == UK_CORE || u.kind == UK_BARRACKS) continue;
        if (u.sheltered) {
            bool near_foe = climbed[u.team];
            if (!near_foe) {
                for (int lj = 0; lj < n_live; ++lj) {
                    int j = live[lj];
                    const MgpuUnitSlot& v = st->u[j];
                    if (v.kind == UK_TOWER || v.kind == UK_CORE || v.kind == UK_BARRACKS) continue;
                    if (v.team != u.team && dist2(u.pos_x, u.pos_y, v.pos_x, v.pos_y) < LEDGE_SIGHT) {
                        near_foe = true; break;
                    }
                }
            }
            u.sheltered = near_foe ? 0 : 1;
        }
        u.brush = (int32_t)brush_at(sd, u.pos_x, u.pos_y);
        u.reveal = fmaxf(0.0f, u.reveal - DT);
    }

    // 17. projectileSystem (bitmask loop over active projectiles)
    uint64_t pm = masks->proj;
    while (pm) {
        int i = __ffsll((long long)pm) - 1;
        pm &= pm - 1;
        MgpuProj& p = st->proj[i];
        if (!p.used) { mask_clr_p(masks, i); continue; }
        if (p.target < 0 || !st->u[p.target].used || !st->u[p.target].alive) {
            p.used = 0; mask_clr_p(masks, i); continue;
        }
        const MgpuUnitSlot& tu = st->u[p.target];
        float dx = tu.pos_x - p.pos_x, dy = tu.pos_y - p.pos_y;
        float l = sqrtf(dx * dx + dy * dy);
        float step = p.speed * DT;
        if (l <= step) {
            dq.push(st, p.src, p.target, p.dmg, p.dtype, p.flags);
            p.used = 0; mask_clr_p(masks, i);
        } else {
            p.pos_x += (dx / l) * step;
            p.pos_y += (dy / l) * step;
        }
    }

    // 19. buffSystem
    for (int li = 0; li < n_live; ++li) {
        int i = live[li];
        MgpuUnitSlot& u = st->u[i];
        if (u.slow_t > 0.0f) { u.slow_t -= DT; if (u.slow_t <= 0.0f) { u.slow_t = 0.0f; u.slow_v = 0.0f; } }
        if (u.root_t > 0.0f) { u.root_t = fmaxf(0.0f, u.root_t - DT); }
        if (u.stun_t > 0.0f) { u.stun_t = fmaxf(0.0f, u.stun_t - DT); }
        if (u.ms_t > 0.0f)   { u.ms_t -= DT; if (u.ms_t <= 0.0f) { u.ms_t = 0.0f; u.ms_v = 0.0f; u.ms_dur = 0.0f; } }
        if (u.regen_t > 0.0f) {
            u.regen_t -= DT;
            if (u.regen_t <= 0.0f) { u.regen_t = 0.0f; u.regen_v = 0.0f; }
            else u.hp = fminf(u.hp_max, u.hp + u.regen_v * DT);
        }
        if (u.empower_t > 0.0f) { u.empower_t -= DT; if (u.empower_t <= 0.0f) { u.empower_t = 0.0f; u.empower_v = 0.0f; } }
        if (u.whet_t > 0.0f)    { u.whet_t -= DT; if (u.whet_t <= 0.0f) { u.whet_t = 0.0f; u.whet_v = 0.0f; } }
        if (u.stats_t > 0.0f)   { u.stats_t -= DT; if (u.stats_t <= 0.0f) { u.stats_t = 0.0f; u.stats_armor = 0.0f; u.stats_mr = 0.0f; } }
        float ssum = 0.0f;
        for (int s = 0; s < 4; ++s) {
            if (u.shield_t[s] > 0.0f) {
                u.shield_t[s] -= DT;
                if (u.shield_t[s] <= 0.0f || u.shield_v[s] <= 0.0f) { u.shield_t[s] = 0.0f; u.shield_v[s] = 0.0f; }
                else ssum += u.shield_v[s];
            }
        }
        u.shield_sum = ssum;
        if (u.kind == UK_MELEE || u.kind == UK_RANGED || u.kind == UK_SIEGE) {
            u.stats[S_MS] = sd->minions[u.kind - UK_MELEE].stats[S_MS] * (1.0f - u.slow_v);
        }
    }

    // 20. fountainSystem
    for (int li = 0; li < n_live; ++li) {
        int i = live[li];
        MgpuUnitSlot& u = st->u[i];
        float fx0, fy0, fx1, fy1;
        frame_pt(u.team, sd->fountain[0], sd->fountain[1], sd->wf, sd->hf, &fx0, &fy0);
        frame_pt(1 - u.team, sd->fountain[0], sd->fountain[1], sd->wf, sd->hf, &fx1, &fy1);
        if (dist2(u.pos_x, u.pos_y, fx0, fy0) < sd->fountain_radius) {
            if (u.kind == UK_HERO) {
                u.hp = fminf(u.hp_max, u.hp + u.hp_max * 0.12f * DT);
                st->hero[i].mp = fminf(u.stats[S_MP], st->hero[i].mp + u.stats[S_MP] * 0.12f * DT);
            }
        } else if (dist2(u.pos_x, u.pos_y, fx1, fy1) < sd->fountain_radius) {
            dq.push(st, -1, i, 600.0f * DT, DT_TRUE, 8);
        }
    }

    // 21. damageSystem
    apply_damage_queue(sd, st, masks, &dq);

    // 22. kits.tick
    for (int t = 0; t < 2; ++t) {
        MgpuUnitSlot& u = st->u[t];
        MgpuHeroExt& h = st->hero[t];
        if (!u.alive) {
            h.cracks = 0.0f; h.shell = 0.0f;
            h.ash_phase = ASH_NONE; h.ash_n = 0; h.ash_seg = 0; h.ash_t = 0.0f;
            continue;
        }
        if (h.hero_kind == HK_WARDEN) {
            if (st->time - u.last_hit > 5.0f) h.cracks = fmaxf(0.0f, h.cracks - u.hp_max * 0.06f * DT);
            if (h.shell > 0.0f) {
                h.shell -= DT;
                if (h.shell <= 0.0f) {
                    h.shell = 0.0f;
                    const MgpuAbilityC& a = sd->heroes[0].abilities[3];
                    float heroes_near = 0.0f;
                    int foe = 1 - u.team;
                    if (st->u[foe].alive && dist2(st->u[foe].pos_x, st->u[foe].pos_y, u.pos_x, u.pos_y) < a.radius + 60.0f) heroes_near = 1.0f;
                    circle_ability(sd, &sc, st, masks, &dq, t, u.team, u.pos_x, u.pos_y, a.radius, a, ability_dmg(a, h.rank[3], u.stats) * 0.5f, -250.0f);
                    apply_damage_queue(sd, st, masks, &dq);
                    u.hp = fminf(u.hp_max, u.hp + h.cracks * 0.5f + u.hp_max * 0.06f * heroes_near);
                    h.cracks = 0.0f;
                }
            }
        } else if (h.hero_kind == HK_ASH) {
            ash_tick(sd, &sc, st, masks, &dq, t);
        }
    }

    // 23. heroSystem
    for (int t = 0; t < 2; ++t) {
        MgpuUnitSlot& u = st->u[t];
        MgpuHeroExt& h = st->hero[t];
        for (int s = 0; s < 4; ++s) h.cd[s] = fmaxf(0.0f, h.cd[s] - DT);
        h.blink_cd = fmaxf(0.0f, h.blink_cd - DT);
        h.lifeline_cd = fmaxf(0.0f, h.lifeline_cd - DT);
        h.cast_lock = fmaxf(0.0f, h.cast_lock - DT);
        if (st->time > FIRST_WAVE) give_gold(st, t, 1.9f * DT);
        if (!u.alive) {
            h.respawn -= DT;
            if (h.respawn <= 0.0f) {
                u.alive = 1;
                u.hp = u.hp_max;
                h.mp = u.stats[S_MP];
                u.last_hit = -100.0f;
                float sx, sy; spawn_point(sd, u.team, &sx, &sy);
                hero_teleport(st, t, sx, sy);
            }
            continue;
        }
        if (h.recall > 0.0f) {
            if (u.last_hit > st->time - h.recall) {
                h.recall = 0.0f;
            } else {
                h.recall += DT;
                if (h.recall >= RECALL_TIME) {
                    h.recall = 0.0f;
                    float sx, sy; spawn_point(sd, u.team, &sx, &sy);
                    hero_teleport(st, t, sx, sy);
                }
            }
        }
    }
}

// ---------------------------------------------------------------- upkeep & act

__device__ float item_price(const MgpuStaticData* sd, const int32_t* inv, int id, bool* consumed) {
    for (int i = 0; i < 6; ++i) consumed[i] = false;
    const MgpuItemDefC& it = sd->items[id];
    float cost = (float)it.cost;
    for (int f = 0; f < it.from_n; ++f) {
        int comp_id = it.from[f];
        for (int i = 0; i < 6; ++i) {
            if (inv[i] == comp_id && !consumed[i]) {
                consumed[i] = true;
                cost -= (float)sd->items[comp_id].cost;
                break;
            }
        }
    }
    return cost;
}

__device__ bool try_buy(const MgpuStaticData* sd, MgpuHeroExt* h, int id) {
    if (id <= 0 || id >= MGPU_ITEMS_N) return false;
    bool used[6];
    float p = item_price(sd, h->items, id, used);
    if (p > h->gold) return false;
    bool has_slot = false;
    for (int i = 0; i < 6; ++i) if (h->items[i] == 0 || used[i]) { has_slot = true; break; }
    if (!has_slot) return false;
    h->gold -= p;
    for (int i = 0; i < 6; ++i) if (used[i]) h->items[i] = 0;
    for (int i = 0; i < 6; ++i) if (h->items[i] == 0) { h->items[i] = id; break; }
    return true;
}

__device__ void hero_upkeep(const MgpuStaticData* sd, MgpuEnvState* st, int hidx) {
    MgpuUnitSlot& u = st->u[hidx];
    MgpuHeroExt& h = st->hero[hidx];
    const MgpuHeroDefC& hd = sd->heroes[h.hero_kind == HK_ASH ? 1 : 0];

    for (int k = 0; k < 4; ++k) {
        if (h.points > 0 && h.rank[3] < 3 && h.level >= 1 + 5 * (h.rank[3] + 1)) {
            h.rank[3]++; h.points--;
        }
        for (int s = 0; s < 3; ++s) {
            int sl = hd.skill_order[s];
            if (h.points > 0 && h.rank[sl] == 0) { h.rank[sl]++; h.points--; }
        }
        for (int s = 0; s < 3; ++s) {
            int sl = hd.skill_order[s];
            if (h.points > 0 && h.rank[sl] < 5 && h.level >= 2 * (h.rank[sl] + 1) - 1) {
                h.rank[sl]++; h.points--;
            }
        }
    }

    float fx, fy;
    frame_pt(u.team, sd->fountain[0], sd->fountain[1], sd->wf, sd->hf, &fx, &fy);
    bool can_shop = (!u.alive) || (dist2(u.pos_x, u.pos_y, fx, fy) < sd->fountain_radius);
    if (!can_shop) return;

    while (h.next_item < hd.build_len) {
        int want = hd.build[h.next_item];
        if (try_buy(sd, &h, want)) { h.next_item++; continue; }
        bool used[6];
        item_price(sd, h.items, want, used);
        int32_t have[6];
        for (int i = 0; i < 6; ++i) have[i] = h.items[i];
        bool bought = false;
        const MgpuItemDefC& wit = sd->items[want];
        for (int f = 0; f < wit.from_n; ++f) {
            int c = wit.from[f];
            bool owned = false;
            for (int i = 0; i < 6; ++i) if (have[i] == c) { have[i] = 0; owned = true; break; }
            if (!owned && try_buy(sd, &h, c)) { bought = true; break; }
        }
        if (!bought) break;
    }
    if (st->time < 60.0f) {
        while (h.items[2] == 0 && try_buy(sd, &h, 1)) {}
    } else if (h.next_item >= 3) {
        for (int i = 0; i < 6; ++i) if (h.items[i] == 1) {
            h.gold += (float)sd->items[1].cost * 0.7f;
            h.items[i] = 0;
        }
    }
}

__device__ void apply_action(const MgpuStaticData* sd, MgpuEnvState* st, EnvMasks* masks, int aidx, const int32_t* a) {
    int hidx = st->agent[aidx].team;
    MgpuUnitSlot& u = st->u[hidx];
    MgpuHeroExt& h = st->hero[hidx];
    if (!u.alive) return;
    int kind = (a[0] >= 0 && a[0] < 12) ? a[0] : ACT_NOOP;
    if (kind == ACT_NOOP) return;
    static constexpr float dists[3] = { 150.0f, 400.0f, 800.0f };
    int dir_i = ((a[1] % 16) + 16) % 16;
    int dst_i = ((a[2] % 3) + 3) % 3;
    float ang = (float)dir_i * (TAU / 16.0f);
    float dx = cosf(ang), dy = sinf(ang);
    frame_dir(u.team, dx, dy, &dx, &dy);
    float at_x = pack_wire_coord(clampf(u.pos_x + dx * dists[dst_i], 1.0f, sd->wf - 1.0f));
    float at_y = pack_wire_coord(clampf(u.pos_y + dy * dists[dst_i], 1.0f, sd->hf - 1.0f));

    int tgt = -1;
    if (a[3] >= 1 && a[3] <= MGPU_ENT_K) {
        int cand = st->agent[aidx].targets[a[3] - 1];
        if (cand >= 0 && aimable_slow(st, masks, cand, u.team)) tgt = cand;
    }
    float aim_x = (tgt < 0) ? at_x : pack_wire_coord(st->u[tgt].pos_x);
    float aim_y = (tgt < 0) ? at_y : pack_wire_coord(st->u[tgt].pos_y);

    if (kind != ACT_RECALL) h.recall = 0.0f;
    if (kind == ACT_MOVE) {
        if (h.hero_kind == HK_ASH && h.ash_phase == ASH_VAULT && h.ash_t > 0.0f) {
            StructCache sc; build_struct_cache(sd, st, &sc);
            ash_vault_release(sd, &sc, st, hidx, at_x, at_y);
            u.ord_kind = ORD_IDLE; u.ord_target = -1;
            return;
        }
        u.ord_kind = ORD_MOVE; u.ord_target = -1; u.ord_point_x = at_x; u.ord_point_y = at_y;
        if (!(u.atk_windup > 0.0f && (u.whet_t > 0.0f || u.empower_t > 0.0f))) u.atk_windup = 0.0f;
    } else if (kind == ACT_ATTACK_MOVE) {
        u.ord_kind = ORD_ATTACK_MOVE; u.ord_target = -1; u.ord_point_x = at_x; u.ord_point_y = at_y;
    } else if (kind == ACT_ATTACK) {
        if (tgt >= 0) {
            if (h.hero_kind == HK_ASH && h.ash_phase == ASH_VAULT && h.ash_t > 0.0f) {
                StructCache sc; build_struct_cache(sd, st, &sc);
                ash_vault_release(sd, &sc, st, hidx, st->u[tgt].pos_x, st->u[tgt].pos_y);
                u.ord_kind = ORD_IDLE; u.ord_target = -1;
                return;
            }
            if (u.atk_target != tgt && !(u.atk_windup > 0.0f && (u.whet_t > 0.0f || u.empower_t > 0.0f))) u.atk_windup = 0.0f;
            u.ord_kind = ORD_ATTACK; u.ord_target = tgt;
        }
    } else if (kind >= ACT_Q && kind <= ACT_R) {
        StructCache sc; build_struct_cache(sd, st, &sc);
        DmgQueue dq; dq.n = 0;
        cast_ability(sd, &sc, st, masks, &dq, hidx, kind - ACT_Q, aim_x, aim_y);
        apply_damage_queue(sd, st, masks, &dq);
    } else if (kind == ACT_BLINK) {
        if (h.blink_cd <= 0.0f && u.stun_t <= 0.0f && u.root_t <= 0.0f) {
            StructCache sc; build_struct_cache(sd, st, &sc);
            float bdx = at_x - u.pos_x, bdy = at_y - u.pos_y;
            float l = sqrtf(bdx * bdx + bdy * bdy);
            float bl = fminf(l, BLINK_RANGE);
            float bx = u.pos_x + (l > 1e-6f ? bdx / l : 0.0f) * bl;
            float by = u.pos_y + (l > 1e-6f ? bdy / l : 0.0f) * bl;
            snap_sc(sd, &sc, bx, by, &u.pos_x, &u.pos_y);
            u.prev_x = u.pos_x; u.prev_y = u.pos_y;
            h.blink_cd = 180.0f;
            u.ord_kind = ORD_IDLE; u.ord_target = -1; stop_mover(&u);
        }
    } else if (kind == ACT_RECALL) {
        if (h.recall == 0.0f && u.stun_t <= 0.0f) {
            h.recall = 0.001f; u.ord_kind = ORD_IDLE; u.atk_windup = 0.0f; stop_mover(&u);
        }
    } else if (kind == ACT_STOP) {
        u.ord_kind = ORD_IDLE; u.ord_target = -1;
        if (!(u.atk_windup > 0.0f && (u.whet_t > 0.0f || u.empower_t > 0.0f))) u.atk_windup = 0.0f;
        stop_mover(&u);
    } else if (kind == ACT_POTION) {
        if (u.regen_t <= 0.0f) {
            for (int k = 0; k < 6; ++k) if (h.items[k] == 1) {
                add_regen(&u, 130.0f / 8.0f, 8.0f);
                h.items[k] = 0;
                break;
            }
        }
    }
}

// ---------------------------------------------------------------- reset & sparse observe

__device__ void reset_env(const MgpuStaticData* sd, MgpuEnvState* st, EnvMasks* masks, const MgpuSimConfig* cfg, int env_idx, uint64_t base_seed, uint64_t episode) {
    uint64_t seed = seed_of(base_seed, (uint64_t)env_idx, episode);
    memset(st, 0, sizeof(MgpuEnvState));
    st->rng_state = seed;
    st->base_seed = base_seed;
    st->episode = episode + 1;
    st->next_wave = FIRST_WAVE;
    st->file = 7;
    st->winner = -1;
    st->swapped = (cfg->swap_sides && (((seed >> 40) & 1ULL) == 1ULL)) ? 1 : 0;
    st->seat_team[0] = st->swapped ? 1 : 0;
    st->seat_team[1] = st->swapped ? 0 : 1;
    st->fog = cfg->fog;
    st->crit_mode = cfg->crit_mode;

    int h0 = cfg->hero0, h1 = cfg->hero1;
    if (cfg->matchup_mode == 1) {
        int r10 = (int)((seed >> 32) % 10ULL);
        if (r10 < 4) { h0 = HK_ASH; h1 = HK_WARDEN; }
        else if (r10 < 8) { h0 = HK_WARDEN; h1 = HK_ASH; }
        else if (r10 == 8) { h0 = HK_ASH; h1 = HK_ASH; }
        else { h0 = HK_WARDEN; h1 = HK_WARDEN; }
    }
    int world_hero[2];
    world_hero[st->seat_team[0]] = h0;
    world_hero[st->seat_team[1]] = h1;

    for (int t = 0; t < 2; ++t) {
        int hk = (world_hero[t] == HK_ASH) ? HK_ASH : HK_WARDEN;
        const MgpuHeroDefC& hd = sd->heroes[hk];
        float px, py; spawn_point(sd, t, &px, &py);
        MgpuUnitSlot& u = st->u[t];
        u.used = 1; u.alive = 1; u.kind = UK_HERO; u.team = t; u.eid = t + 1;
        u.pos_x = px; u.pos_y = py; u.prev_x = px; u.prev_y = py;
        u.face = (t == 0) ? 0.0f : PI;
        u.radius = 65.0f;
        for (int j = 0; j < MGPU_STATS_F; ++j) u.stats[j] = hd.base[j];
        u.hp = hd.base[S_HP]; u.hp_max = hd.base[S_HP];
        u.last_hit = -100.0f; u.last_src = -1; u.atk_target = -1; u.ord_target = -1; u.twr_target = -1; u.dash_slot = 255;
        u.atk_proj_speed = hd.proj_speed;

        MgpuHeroExt& h = st->hero[t];
        h.hero_kind = hk; h.level = 1; h.points = 1;
        h.gold = 500.0f; h.total_gold = 500.0f; h.mp = hd.base[S_MP];
        for (int s = 0; s < 4; ++s) h.cd_max[s] = 1.0f;
        h.cast_slot = 255; h.q_slot = -1; h.credit_t = -100.0f;
    }

    for (int t = 0; t < 2; ++t) {
        int base = (t == 0) ? MGPU_TEAM0_STRUCT_OFF : MGPU_TEAM1_STRUCT_OFF;
        const int tw_idx[5] = { 0, 1, 2, 4, 5 };
        for (int k = 0; k < 5; ++k) {
            int slot = base + tw_idx[k];
            int tier = sd->mid_tower_tier[k];
            float px, py; frame_pt(t, sd->mid_tower_pos[k][0], sd->mid_tower_pos[k][1], sd->wf, sd->hf, &px, &py);
            MgpuUnitSlot& u = st->u[slot];
            u.used = 1; u.alive = 1; u.kind = UK_TOWER; u.team = t; u.eid = slot + 10;
            u.pos_x = px; u.pos_y = py; u.prev_x = px; u.prev_y = py;
            u.radius = sd->tower_radius;
            for (int j = 0; j < MGPU_STATS_F; ++j) u.stats[j] = sd->tower_stats[tier][j];
            u.hp = u.stats[S_HP]; u.hp_max = u.stats[S_HP];
            u.gold_val = 160.0f; u.xp_val = 120.0f; u.atk_proj_speed = sd->tower_shot_speed;
            u.tier = tier; u.vulnerable = 0;
            u.last_hit = -100.0f; u.last_src = -1; u.atk_target = -1; u.ord_target = -1; u.twr_target = -1; u.dash_slot = 255;
        }
        {
            int slot = base + 3;
            float px, py; frame_pt(t, sd->mid_barracks_pos[0], sd->mid_barracks_pos[1], sd->wf, sd->hf, &px, &py);
            MgpuUnitSlot& u = st->u[slot];
            u.used = 1; u.alive = 1; u.kind = UK_BARRACKS; u.team = t; u.eid = slot + 10;
            u.pos_x = px; u.pos_y = py; u.prev_x = px; u.prev_y = py;
            u.radius = sd->barracks_radius;
            for (int j = 0; j < MGPU_STATS_F; ++j) u.stats[j] = sd->barracks_stats[j];
            u.hp = u.stats[S_HP]; u.hp_max = u.stats[S_HP];
            u.gold_val = 120.0f; u.xp_val = 100.0f;
            u.last_hit = -100.0f; u.last_src = -1; u.atk_target = -1; u.ord_target = -1; u.twr_target = -1; u.dash_slot = 255;
        }
        {
            int slot = base + 6;
            float px, py; frame_pt(t, sd->core[0], sd->core[1], sd->wf, sd->hf, &px, &py);
            MgpuUnitSlot& u = st->u[slot];
            u.used = 1; u.alive = 1; u.kind = UK_CORE; u.team = t; u.eid = slot + 10;
            u.pos_x = px; u.pos_y = py; u.prev_x = px; u.prev_y = py;
            u.radius = sd->core_radius;
            for (int j = 0; j < MGPU_STATS_F; ++j) u.stats[j] = sd->core_stats[j];
            u.hp = u.stats[S_HP]; u.hp_max = u.stats[S_HP];
            u.tier = 3;
            u.last_hit = -100.0f; u.last_src = -1; u.atk_target = -1; u.ord_target = -1; u.twr_target = -1; u.dash_slot = 255;
        }
    }

    for (int a = 0; a < 2; ++a) {
        st->agent[a].seat = (a == 0) ? 0 : 5;
        st->agent[a].team = st->seat_team[a];
        for (int k = 0; k < MGPU_ENT_K; ++k) st->agent[a].targets[k] = -1;
    }
    rebuild_masks_dev(st, masks);
}

// Note: obs_d & mask_d MUST be zeroed via cudaMemsetAsync before observe_kernel!
__device__ void observe_agent(const MgpuStaticData* sd, MgpuEnvState* st, const EnvMasks* masks, const MgpuSimConfig* cfg, int aidx, float* obs, uint8_t* mask) {
    MgpuAgentExt& ag = st->agent[aidx];
    int me = ag.team;
    int team = me;
    int foe = 1 - team;
    const MgpuUnitSlot& u = st->u[me];
    const MgpuHeroExt& h = st->hero[me];
    const MgpuHeroDefC& hd = sd->heroes[h.hero_kind == HK_ASH ? 1 : 0];

    static constexpr int side_tw[6] = { 0, 1, 2, 6, 7, 8 };
    static constexpr int side_bk[2] = { 0, 2 };

    int used_idx[MGPU_U];
    int nu = collect_used(masks, used_idx);

    float eye_x[72], eye_y[72], eye_r2[72];
    int32_t ally_brush[64];
    int n_eyes = 0, n_ab = 0;
    StructCache near_sc;
    near_sc.n = 0;

    for (int ui = 0; ui < nu; ++ui) {
        int i = used_idx[ui];
        const MgpuUnitSlot& eu = st->u[i];
        if (i >= MGPU_TEAM0_STRUCT_OFF && (eu.alive || eu.kind == UK_BARRACKS)) {
            float d = dist2(eu.pos_x, eu.pos_y, u.pos_x, u.pos_y);
            if (d < 1050.0f && near_sc.n < 14) {
                float rr = eu.radius + sd->unit_clearance;
                near_sc.x[near_sc.n] = eu.pos_x;
                near_sc.y[near_sc.n] = eu.pos_y;
                near_sc.r2[near_sc.n] = rr * rr;
                near_sc.n++;
            }
        }
        if (!eu.alive || eu.team != team) continue;
        float r = sight_reach(eu.kind);
        if (r > 0.0f && n_eyes < 64) {
            eye_x[n_eyes] = eu.pos_x;
            eye_y[n_eyes] = eu.pos_y;
            eye_r2[n_eyes] = r * r;
            n_eyes++;
        }
        if (eu.brush != 0 && n_ab < 64) ally_brush[n_ab++] = eu.brush;
    }
    for (int s = 0; s < 8 && n_eyes < 72; ++s) {
        float bx = (s < 6) ? sd->all_tower_pos[side_tw[s]][0] : sd->all_barracks_pos[side_bk[s - 6]][0];
        float by = (s < 6) ? sd->all_tower_pos[side_tw[s]][1] : sd->all_barracks_pos[side_bk[s - 6]][1];
        frame_pt(team, bx, by, sd->wf, sd->hf, &eye_x[n_eyes], &eye_y[n_eyes]);
        eye_r2[n_eyes] = 900.0f * 900.0f;
        n_eyes++;
    }

    int oi = 0;
#define put(v) do { float _v = (v); if (_v != 0.0f) obs[oi] = _v; oi++; } while (0)
#define bit(b) do { if (b) obs[oi] = 1.0f; oi++; } while (0)
#define frac(a, b) (((b) > 0.0f) ? clampf((a) / (b), 0.0f, 1.0f) : 0.0f)

    // Self [0..96]
    bit(u.alive != 0);
    put(frac(u.hp, u.hp_max));
    put(u.hp_max / 3000.0f);
    put(frac(h.mp, u.stats[S_MP]));
    put(u.shield_sum / 500.0f);
    put((float)h.level / 18.0f);
    put(frac(h.xp, xp_for_next(h.level)));
    put(h.gold / 3000.0f);
    put(h.total_gold / 20000.0f);
    float fpx, fpy; frame_pt(team, u.pos_x, u.pos_y, sd->wf, sd->hf, &fpx, &fpy);
    put(fpx / sd->wf); put(fpy / sd->hf);
    float fdx, fdy; frame_dir(team, cosf(u.face), sinf(u.face), &fdx, &fdy);
    put(fdx); put(fdy);
    for (int s = 0; s < 4; ++s) {
        put(frac(h.cd[s], h.cd_max[s]));
        put(fminf(h.cd[s], 120.0f) / 120.0f);
        bit(slot_ready(h, hd, s));
        put((float)h.rank[s] / 5.0f);
    }
    put(h.blink_cd / 180.0f);
    bit(h.blink_cd <= 0.0f);
    put(h.recall / RECALL_TIME);
    put(fminf(h.respawn, 60.0f) / 60.0f);
    put(fminf(h.cast_lock, 2.0f));
    bit(h.cast_slot < 4);
    put(u.stats[S_AD] / 300.0f);
    put(u.stats[S_ARMOR] / 200.0f);
    put(u.stats[S_MR] / 200.0f);
    put(u.stats[S_MS] / 600.0f);
    put(u.stats[S_RANGE] / 600.0f);
    put(attack_period(u.stats));
    put(u.stats[S_CRIT]);
    put(u.stats[S_LIFESTEAL]);
    bool is_ash = (h.hero_kind == HK_ASH);
    if (is_ash) {
        for (int ph = 0; ph < 4; ++ph) bit(h.ash_phase == ph);
        put((float)h.ash_stacks / 150.0f);
        put(clampf(h.ash_t, -1.0f, 3.0f));
        put((float)h.ash_n / 3.0f);
    } else {
        oi += 7;
    }
    put(h.cracks / 1000.0f);
    bit(u.slow_t > 0.0f); bit(u.root_t > 0.0f); bit(u.stun_t > 0.0f);
    bit(u.ms_t > 0.0f); bit(u.shield_sum > 0.0f); bit(u.regen_t > 0.0f);
    bit(u.whet_t > 0.0f); bit(u.empower_t > 0.0f); bit(u.stats_t > 0.0f);
    float fx, fy; frame_pt(team, sd->fountain[0], sd->fountain[1], sd->wf, sd->hf, &fx, &fy);
    bit(dist2(u.pos_x, u.pos_y, fx, fy) < sd->fountain_radius);
    bit(u.brush != 0);
    bit(u.sheltered != 0);
    float potions = 0.0f, filled = 0.0f;
    for (int k = 0; k < 6; ++k) { if (h.items[k] == 1) potions += 1.0f; if (h.items[k] != 0) filled += 1.0f; }
    put(potions / 3.0f);
    put(filled / 6.0f);
    bit(u.atk_windup > 0.0f);
    put((float)h.kills / 10.0f);
    put((float)h.deaths / 10.0f);
    put((float)h.cs / 200.0f);
    for (int k = 0; k < 16; ++k) {
        float ang = (float)k * (TAU / 16.0f);
        float rx, ry; frame_dir(team, cosf(ang), sinf(ang), &rx, &ry);
        float s = 50.0f;
        while (s <= 800.0f && walkable_sc(sd, &near_sc, u.pos_x + rx * s, u.pos_y + ry * s)) s += 50.0f;
        put((s - 50.0f) / 750.0f);
    }
    oi = MGPU_SELF_F;

    // Global [96..112]
    put(st->time / 1800.0f);
    put((float)st->team_kills[team] / 30.0f);
    put((float)st->team_kills[foe] / 30.0f);
    put((float)st->towers_lost[team] / 11.0f);
    put((float)st->towers_lost[foe] / 11.0f);
    oi += 1; bit(st->lane_open[team] != 0); oi += 1;
    oi += 1; bit(st->lane_open[foe] != 0); oi += 1;
    put(clampf((st->next_wave - st->time) / WAVE_INTERVAL, 0.0f, 1.0f));
    bit(team == 1);
    oi = MGPU_SELF_F + MGPU_GLOB_F;

    // Heroes [112..352]
    float hollow_gold_norm = (500.0f + fmaxf(0.0f, st->time - FIRST_WAVE) * 1.9f) / 20000.0f;
    int tlist[2] = { team, foe };
    for (int ti = 0; ti < 2; ++ti) {
        int t = tlist[ti];
        for (int sl = 0; sl < 5; ++sl) {
            if (sl == 0) {
                const MgpuUnitSlot& eu = st->u[t];
                const MgpuHeroExt& eh = st->hero[t];
                bool vis = fast_seen_unit(st, team, eye_x, eye_y, eye_r2, n_eyes, ally_brush, n_ab, t);
                bit(true); bit(vis); bit(t == me); bit(eu.alive != 0);
                if (vis) {
                    float epx, epy; frame_pt(team, eu.pos_x, eu.pos_y, sd->wf, sd->hf, &epx, &epy);
                    put(epx / sd->wf); put(epy / sd->hf); put(frac(eu.hp, eu.hp_max));
                } else {
                    oi += 3;
                }
                put((float)eh.level / 18.0f);
                for (int hk = 0; hk < MGPU_HERO_COUNT; ++hk) bit(eh.hero_kind == hk);
                put(fminf(eh.respawn, 60.0f) / 60.0f);
                put(eh.total_gold / 20000.0f);
                oi += 3;
            } else {
                oi += 7;
                put(1.0f / 18.0f);
                obs[oi] = 1.0f; oi += MGPU_HERO_COUNT; // warden one-hot bit 0
                oi += 1;
                put(hollow_gold_norm);
                oi += 3;
            }
        }
    }

    // Structures [352..472]
    static constexpr int mid_map[15] = {
        -1, -1, -1, 0, 1, 2, -1, -1, -1, 4, 5,
        -1, 3, -1, 6
    };
    for (int ti = 0; ti < 2; ++ti) {
        int t = tlist[ti];
        int base = (t == 0) ? MGPU_TEAM0_STRUCT_OFF : MGPU_TEAM1_STRUCT_OFF;
        for (int idx = 0; idx < 15; ++idx) {
            int m = mid_map[idx];
            if (m >= 0) {
                const MgpuUnitSlot& su = st->u[base + m];
                bool sal = su.used && su.alive;
                bit(sal);
                put(sal ? frac(su.hp, su.hp_max) : 0.0f);
                bit(sal && su.vulnerable != 0);
                bit(sal && su.twr_target == me);
            } else {
                bit(true);
                put(1.0f);
                bit((st->time > 0.0f) && (idx == 0 || idx == 6));
                oi += 1;
            }
        }
    }

    // Entities [472..1624]
    int near_idx[MGPU_ENT_K];
    float near_d[MGPU_ENT_K];
    int near_eid[MGPU_ENT_K];
    int n = 0;
    for (int ui = 0; ui < nu; ++ui) {
        int i = used_idx[ui];
        if (i == me || !st->u[i].alive) continue;
        float d = dist2(st->u[i].pos_x, st->u[i].pos_y, u.pos_x, u.pos_y);
        if (d > cfg->view) continue;
        int eid = st->u[i].eid;
        if (n == MGPU_ENT_K && (d > near_d[n - 1] || (d == near_d[n - 1] && eid >= near_eid[n - 1]))) continue;
        if (!fast_seen_unit(st, team, eye_x, eye_y, eye_r2, n_eyes, ally_brush, n_ab, i)) continue;
        int k = (n < MGPU_ENT_K) ? n : (n - 1);
        while (k > 0 && (near_d[k - 1] > d || (near_d[k - 1] == d && near_eid[k - 1] > eid))) {
            near_d[k] = near_d[k - 1]; near_idx[k] = near_idx[k - 1]; near_eid[k] = near_eid[k - 1];
            --k;
        }
        near_d[k] = d; near_idx[k] = i; near_eid[k] = eid;
        if (n < MGPU_ENT_K) ++n;
    }
    for (int s = 0; s < 16; ++s) {
        int st_team = s / 8;
        int si = s % 8;
        float bx = (si < 6) ? sd->all_tower_pos[side_tw[si]][0] : sd->all_barracks_pos[side_bk[si - 6]][0];
        float by = (si < 6) ? sd->all_tower_pos[side_tw[si]][1] : sd->all_barracks_pos[side_bk[si - 6]][1];
        float sx, sy; frame_pt(st_team, bx, by, sd->wf, sd->hf, &sx, &sy);
        float d = dist2(sx, sy, u.pos_x, u.pos_y);
        if (d > cfg->view) continue;
        if (st_team != team && st->fog) {
            float cx = (floorf(clampf(sx * 0.01f, 0.0f, 147.0f)) + 0.5f) * 100.0f;
            float cy = (floorf(clampf(sy * 0.01f, 0.0f, 147.0f)) + 0.5f) * 100.0f;
            bool lit = false;
            for (int e = 0; e < n_eyes; ++e) {
                float dx = cx - eye_x[e], dy = cy - eye_y[e];
                if (dx * dx + dy * dy <= eye_r2[e]) { lit = true; break; }
            }
            if (!lit) continue;
        }
        int eid = 2000 + s;
        if (n == MGPU_ENT_K && (d > near_d[n - 1] || (d == near_d[n - 1] && eid >= near_eid[n - 1]))) continue;
        int k = (n < MGPU_ENT_K) ? n : (n - 1);
        while (k > 0 && (near_d[k - 1] > d || (near_d[k - 1] == d && near_eid[k - 1] > eid))) {
            near_d[k] = near_d[k - 1]; near_idx[k] = near_idx[k - 1]; near_eid[k] = near_eid[k - 1];
            --k;
        }
        near_d[k] = d; near_idx[k] = -1 - s; near_eid[k] = eid;
        if (n < MGPU_ENT_K) ++n;
    }

    mask[0] = 1;
    mask[12] = 1;
    bool any_target = false;

    for (int k = 0; k < MGPU_ENT_K; ++k) {
        if (k >= n) {
            for (int kk = k; kk < MGPU_ENT_K; ++kk) ag.targets[kk] = -1;
            break;
        }
        int e = near_idx[k];
        if (e < 0) {
            ag.targets[k] = -1;
            int s = -1 - e;
            int st_team = s / 8;
            int si = s % 8;
            bool is_tw = (si < 6);
            int tier = is_tw ? sd->all_tower_tier[side_tw[si]] : 0;
            float bx = is_tw ? sd->all_tower_pos[side_tw[si]][0] : sd->all_barracks_pos[side_bk[si - 6]][0];
            float by = is_tw ? sd->all_tower_pos[side_tw[si]][1] : sd->all_barracks_pos[side_bk[si - 6]][1];
            float sx, sy; frame_pt(st_team, bx, by, sd->wf, sd->hf, &sx, &sy);
            const float* ss = is_tw ? sd->tower_stats[tier] : sd->barracks_stats;
            int start = oi;
            float rx, ry; frame_dir(team, sx - u.pos_x, sy - u.pos_y, &rx, &ry);
            put(1.0f); put(rx / cfg->view); put(ry / cfg->view); put(near_d[k] / cfg->view);
            bit(st_team == team); bit(st_team == foe); oi += 1;
            oi += 4;
            bit(is_tw); oi += 1; bit(!is_tw); oi += 1;
            put(1.0f); put(ss[S_HP] / 3000.0f); oi += 1;
            bool aim = (st_team != team) && is_tw && (tier == 0) && (st->time > 0.0f);
            bit(aim);
            if (aim && u.alive) { mask[13 + k] = 1; any_target = true; }
            oi += 4;
            put(ss[S_RANGE] / 600.0f); put(ss[S_AD] / 300.0f);
            oi = start + MGPU_ENT_F;
            continue;
        }
        ag.targets[k] = e;
        int start = oi;
        const MgpuUnitSlot& eu = st->u[e];
        float rx, ry; frame_dir(team, eu.pos_x - u.pos_x, eu.pos_y - u.pos_y, &rx, &ry);
        put(1.0f); put(rx / cfg->view); put(ry / cfg->view); put(near_d[k] / cfg->view);
        bit(eu.team == team); bit(eu.team == foe); bit(eu.team >= 2);
        bit(eu.kind == UK_HERO); bit(eu.kind == UK_MELEE); bit(eu.kind == UK_RANGED); bit(eu.kind == UK_SIEGE);
        bit(eu.kind == UK_TOWER); bit(eu.kind == UK_CORE); bit(eu.kind == UK_BARRACKS); bit(false);
        put(frac(eu.hp, eu.hp_max)); put(eu.hp / 3000.0f); put(eu.shield_sum / 500.0f);
        bool aim = targetable(st, e, team) && fast_seen_unit(st, team, eye_x, eye_y, eye_r2, n_eyes, ally_brush, n_ab, e);
        bit(aim);
        if (aim && u.alive) { mask[13 + k] = 1; any_target = true; }
        bit((eu.kind != UK_TOWER && eu.atk_target == me) || (eu.kind == UK_TOWER && eu.twr_target == me));
        float vx, vy; frame_dir(team, (eu.pos_x - eu.prev_x) / DT, (eu.pos_y - eu.prev_y) / DT, &vx, &vy);
        put(vx / 500.0f); put(vy / 500.0f);
        bit(eu.empowered != 0);
        put(eu.stats[S_RANGE] / 600.0f);
        put(eu.stats[S_AD] / 300.0f);
        put((eu.kind != UK_TOWER && eu.atk_windup > 0.0f) ? 1.0f : 0.0f);
        bit(eu.stun_t > 0.0f);
        bit(eu.slow_t > 0.0f || eu.root_t > 0.0f);
        if (eu.kind == UK_HERO) {
            const MgpuHeroExt& eh = st->hero[e];
            put((float)eh.level / 18.0f);
            for (int hk = 0; hk < MGPU_HERO_COUNT; ++hk) bit(eh.hero_kind == hk);
            bit(eh.cast_slot < 4);
            put(eh.cast_slot < 4 ? (float)(eh.cast_slot + 1) / 4.0f : 0.0f);
            put(fminf(eh.cast_t, 1.0f));
            bit(eh.recall > 0.0f);
            bit(eh.hero_kind == HK_ASH && eh.ash_phase != 0);
        }
        oi = start + MGPU_ENT_F;
    }

    if (u.alive) {
        mask[ACT_MOVE] = 1;
        mask[ACT_ATTACK_MOVE] = 1;
        mask[ACT_ATTACK] = any_target ? 1 : 0;
        for (int s = 0; s < 4; ++s) mask[ACT_Q + s] = slot_ready(h, hd, s) ? 1 : 0;
        mask[ACT_BLINK] = (h.blink_cd <= 0.0f) ? 1 : 0;
        mask[ACT_RECALL] = (h.recall == 0.0f) ? 1 : 0;
        mask[ACT_STOP] = 1;
        bool has_pot = false;
        for (int k = 0; k < 6; ++k) if (h.items[k] == 1) has_pot = true;
        mask[ACT_POTION] = (has_pot && u.regen_t <= 0.0f) ? 1 : 0;
    }
#undef put
#undef bit
#undef frac
}

__device__ bool off_lane(const MgpuStaticData* sd, const MgpuEnvState* st, int hidx, float leash) {
    const MgpuUnitSlot& u = st->u[hidx];
    if (!u.alive) return false;
    float fx, fy;
    frame_pt(u.team, sd->fountain[0], sd->fountain[1], sd->wf, sd->hf, &fx, &fy);
    if (dist2(u.pos_x, u.pos_y, fx, fy) < BASE_RADIUS) return false;
    float best = 1e30f;
    for (int i = 0; i < MGPU_MID_WP - 1; ++i) {
        float d = seg_dist(u.pos_x, u.pos_y, sd->mid_wp[i][0], sd->mid_wp[i][1], sd->mid_wp[i + 1][0], sd->mid_wp[i + 1][1]);
        if (d < best) best = d;
    }
    return best > leash;
}

// ---------------------------------------------------------------- kernels

__global__ void reset_kernel(const MgpuStaticData* __restrict__ sd, MgpuEnvState* __restrict__ states,
                             EnvMasks* __restrict__ masks, const MgpuSimConfig* __restrict__ cfg,
                             int num_envs, uint64_t seed) {
    int e = blockIdx.x * blockDim.x + threadIdx.x;
    if (e >= num_envs) return;
    reset_env(sd, &states[e], &masks[e], cfg, e, seed, 0ULL);
}

__global__ void observe_kernel(const MgpuStaticData* __restrict__ sd, MgpuEnvState* __restrict__ states,
                               const EnvMasks* __restrict__ masks, const MgpuSimConfig* __restrict__ cfg,
                               int num_envs, int num_agents, float* __restrict__ obs, uint8_t* __restrict__ mask) {
    int e = blockIdx.x * blockDim.x + threadIdx.x;
    if (e >= num_envs) return;
    MgpuEnvState* st = &states[e];
    const EnvMasks* m = &masks[e];
    for (int a = 0; a < num_agents; ++a) {
        int row = e * num_agents + a;
        observe_agent(sd, st, m, cfg, a, obs + (size_t)row * MGPU_OBS_N, mask + (size_t)row * MGPU_MASK_N);
    }
}

__global__ void step_ticks_kernel(const MgpuStaticData* __restrict__ sd, MgpuEnvState* __restrict__ states, EnvMasks* __restrict__ masks, int env_idx, int ticks) {
    if (threadIdx.x != 0 || blockIdx.x != 0) return;
    for (int i = 0; i < ticks; ++i) sim_tick(sd, &states[env_idx], &masks[env_idx]);
}

__global__ void sample_random_actions_kernel(const uint8_t* __restrict__ mask, int32_t* __restrict__ actions,
                                             int n_rows, uint64_t seed) {
    int row = blockIdx.x * blockDim.x + threadIdx.x;
    if (row >= n_rows) return;
    uint64_t rng = seed ^ ((uint64_t)row * 0x9E3779B97F4A7C15ULL + 1ULL);
    const uint8_t* m = mask + (size_t)row * MGPU_MASK_N;
    int valid_t[12];
    int nt = 0;
    for (int i = 0; i < 12; ++i) if (m[i]) valid_t[nt++] = i;
    int t = (nt > 0) ? valid_t[(int)(rand_f32(&rng) * nt) % nt] : 0;
    int dir = (int)(rand_f32(&rng) * 16.0f) & 15;
    int dist_i = (int)(rand_f32(&rng) * 3.0f) % 3;
    int valid_g[25];
    int ng = 0;
    for (int i = 0; i < 25; ++i) {
        if (i == 0 && t == ACT_ATTACK) continue;
        if (m[12 + i]) valid_g[ng++] = i;
    }
    int tgt = (ng > 0) ? valid_g[(int)(rand_f32(&rng) * ng) % ng] : 0;
    int32_t* a = actions + (size_t)row * 4;
    a[0] = t; a[1] = dir; a[2] = dist_i; a[3] = tgt;
}

__global__ void sim_step_kernel(const MgpuStaticData* __restrict__ sd, MgpuEnvState* __restrict__ states,
                                EnvMasks* __restrict__ masks, const MgpuSimConfig* __restrict__ cfg,
                                int num_envs, int num_agents, const int32_t* __restrict__ actions,
                                float* __restrict__ rewards, uint8_t* __restrict__ terminals,
                                uint8_t* __restrict__ truncations, float* __restrict__ stats_out) {
    int e = blockIdx.x * blockDim.x + threadIdx.x;
    if (e >= num_envs) return;
    MgpuEnvState* st = &states[e];
    EnvMasks* m = &masks[e];

    for (int a = 0; a < num_agents; ++a) {
        int row = e * num_agents + a;
        apply_action(sd, st, m, a, actions + (size_t)row * 4);
        hero_upkeep(sd, st, st->agent[a].team);
        st->agent[a].step_gold = 0.0f;
        st->agent[a].step_dealt = 0.0f;
        st->agent[a].step_taken = 0.0f;
    }

    for (int f = 0; f < cfg->frameskip && st->winner < 0; ++f) {
        sim_tick(sd, st, m);
    }

    int forfeit = -1;
    if (cfg->leash > 0.0f && st->winner < 0) {
        for (int a = 0; a < num_agents; ++a) {
            MgpuAgentExt& ag = st->agent[a];
            bool off = off_lane(sd, st, ag.team, cfg->leash);
            ag.off_run = off ? (ag.off_run + 1) : 0;
            if (off) ag.off_steps++;
            if ((float)(ag.off_run * cfg->frameskip) * DT > cfg->leash_grace) forfeit = ag.team;
        }
    }
    int winner = (st->winner >= 0) ? st->winner : ((forfeit >= 0) ? (1 - forfeit) : -1);
    bool over = (winner >= 0);
    bool trunc = !over && (st->time >= (float)cfg->max_ticks * DT);

    for (int a = 0; a < num_agents; ++a) {
        MgpuAgentExt& ag = st->agent[a];
        int t = ag.team;
        const MgpuHeroExt& h = st->hero[t];
        float xp = total_xp(&h);
        float r = 0.0f;
        if (cfg->leash > 0.0f && ag.off_run > 0) r += cfg->reward[10];
        r += cfg->reward[1] * (float)(h.kills - ag.kills);
        r += cfg->reward[2] * (float)(h.deaths - ag.deaths);
        r += cfg->reward[3] * (float)(h.assists - ag.assists);
        r += cfg->reward[4] * (float)(st->towers_lost[1 - t] - ag.prev_lost[1 - t]);
        r += cfg->reward[5] * (float)(st->towers_lost[t] - ag.prev_lost[t]);
        r += cfg->reward[6] * ag.step_gold + cfg->reward[7] * (xp - ag.xp) + cfg->reward[8] * ag.step_dealt + cfg->reward[9] * ag.step_taken;
        if (over) r += (winner == t) ? cfg->reward[0] : -cfg->reward[0];

        ag.kills = h.kills; ag.deaths = h.deaths; ag.assists = h.assists; ag.xp = xp;
        ag.ret += r; ag.steps += 1; ag.dealt += ag.step_dealt; ag.taken += ag.step_taken;
        ag.prev_lost[0] = st->towers_lost[0]; ag.prev_lost[1] = st->towers_lost[1];

        int row = e * num_agents + a;
        rewards[row] = r;
        terminals[row] = over ? 1 : 0;
        truncations[row] = trunc ? 1 : 0;
        if (over || trunc) {
            float win_v = over ? ((winner == t) ? 1.0f : 0.0f) : 0.5f;
            float off_ratio = (float)ag.off_steps / (float)(ag.steps > 1 ? ag.steps : 1);
            float lost_lane = (forfeit == t) ? 1.0f : 0.0f;
            float* s = stats_out + (size_t)row * MGPU_STAT_N;
            s[0] = ag.ret; s[1] = (float)ag.steps; s[2] = win_v;
            s[3] = (float)h.kills; s[4] = (float)h.deaths; s[5] = (float)h.assists;
            s[6] = (float)h.cs; s[7] = h.total_gold; s[8] = ag.dealt; s[9] = ag.taken;
            s[10] = st->time / 60.0f; s[11] = (float)h.level; s[12] = off_ratio; s[13] = lost_lane;
            s[14] = ag.taken_by[0]; s[15] = ag.taken_by[1]; s[16] = ag.taken_by[2];
        }
    }

    if (over || trunc) reset_env(sd, st, m, cfg, e, st->base_seed, st->episode);
}

// ---------------------------------------------------------------- host context & C ABI

struct MgpuContext {
    int num_envs;
    int num_agents;
    uint64_t step_counter;
    MgpuSimConfig cfg_host;
    MgpuStaticData* sd_d;
    MgpuEnvState* states_d;
    EnvMasks* masks_d;
    MgpuSimConfig* cfg_d;
    float* obs_d;
    uint8_t* mask_d;
    int32_t* actions_d;
    float* rewards_d;
    uint8_t* terminals_d;
    uint8_t* truncations_d;
    float* stats_d;
};

static bool check_cuda(cudaError_t err, const char* msg) {
    if (err == cudaSuccess) return true;
    fprintf(stderr, "moongpu CUDA error (%s): %s\n", msg, cudaGetErrorString(err));
    return false;
}

static void launch_observe(MgpuContext* ctx) {
    size_t n_rows = (size_t)ctx->num_envs * (size_t)ctx->num_agents;
    cudaMemsetAsync(ctx->obs_d, 0, n_rows * MGPU_OBS_N * sizeof(float));
    cudaMemsetAsync(ctx->mask_d, 0, n_rows * MGPU_MASK_N * sizeof(uint8_t));
    int bs = 128;
    int gs = (ctx->num_envs + bs - 1) / bs;
    observe_kernel<<<gs, bs>>>(ctx->sd_d, ctx->states_d, ctx->masks_d, ctx->cfg_d, ctx->num_envs, ctx->num_agents, ctx->obs_d, ctx->mask_d);
}

MGPU_EXPORT void mgpu_struct_sizes(size_t* out_static, size_t* out_state) {
    if (out_static) *out_static = sizeof(MgpuStaticData);
    if (out_state) *out_state = sizeof(MgpuEnvState);
}

MGPU_EXPORT void* mgpu_create(const void* static_bin, size_t static_len, int num_envs, int num_agents, const MgpuSimConfig* cfg) {
    if (!static_bin || static_len != sizeof(MgpuStaticData) || !cfg || num_envs <= 0 || (num_agents != 1 && num_agents != 2)) {
        fprintf(stderr, "moongpu: invalid create args (static_len=%zu expected=%zu)\n", static_len, sizeof(MgpuStaticData));
        return nullptr;
    }
    const MgpuStaticData* sd_h = (const MgpuStaticData*)static_bin;
    if (sd_h->magic != MGPU_MAGIC || sd_h->version != MGPU_VERSION || sd_h->obs_n != MGPU_OBS_N) {
        fprintf(stderr, "moongpu: static.bin header mismatch\n");
        return nullptr;
    }

    MgpuContext* ctx = (MgpuContext*)calloc(1, sizeof(MgpuContext));
    ctx->num_envs = num_envs;
    ctx->num_agents = num_agents;
    ctx->cfg_host = *cfg;
    size_t n_rows = (size_t)num_envs * (size_t)num_agents;

    bool ok = true;
    ok = ok && check_cuda(cudaMalloc(&ctx->sd_d, sizeof(MgpuStaticData)), "sd_d");
    ok = ok && check_cuda(cudaMemcpy(ctx->sd_d, static_bin, sizeof(MgpuStaticData), cudaMemcpyHostToDevice), "sd_h2d");
    ok = ok && check_cuda(cudaMalloc(&ctx->states_d, (size_t)num_envs * sizeof(MgpuEnvState)), "states_d");
    ok = ok && check_cuda(cudaMalloc(&ctx->masks_d, (size_t)num_envs * sizeof(EnvMasks)), "masks_d");
    ok = ok && check_cuda(cudaMalloc(&ctx->cfg_d, sizeof(MgpuSimConfig)), "cfg_d");
    ok = ok && check_cuda(cudaMemcpy(ctx->cfg_d, cfg, sizeof(MgpuSimConfig), cudaMemcpyHostToDevice), "cfg_h2d");
    ok = ok && check_cuda(cudaMalloc(&ctx->obs_d, n_rows * MGPU_OBS_N * sizeof(float)), "obs_d");
    ok = ok && check_cuda(cudaMalloc(&ctx->mask_d, n_rows * MGPU_MASK_N * sizeof(uint8_t)), "mask_d");
    ok = ok && check_cuda(cudaMalloc(&ctx->actions_d, n_rows * 4 * sizeof(int32_t)), "actions_d");
    ok = ok && check_cuda(cudaMalloc(&ctx->rewards_d, n_rows * sizeof(float)), "rewards_d");
    ok = ok && check_cuda(cudaMalloc(&ctx->terminals_d, n_rows * sizeof(uint8_t)), "terminals_d");
    ok = ok && check_cuda(cudaMalloc(&ctx->truncations_d, n_rows * sizeof(uint8_t)), "truncations_d");
    ok = ok && check_cuda(cudaMalloc(&ctx->stats_d, n_rows * MGPU_STAT_N * sizeof(float)), "stats_d");
    if (!ok) {
        free(ctx);
        return nullptr;
    }
    return ctx;
}

MGPU_EXPORT void mgpu_destroy(void* h) {
    if (!h) return;
    MgpuContext* ctx = (MgpuContext*)h;
    cudaFree(ctx->sd_d);
    cudaFree(ctx->states_d);
    cudaFree(ctx->masks_d);
    cudaFree(ctx->cfg_d);
    cudaFree(ctx->obs_d);
    cudaFree(ctx->mask_d);
    cudaFree(ctx->actions_d);
    cudaFree(ctx->rewards_d);
    cudaFree(ctx->terminals_d);
    cudaFree(ctx->truncations_d);
    cudaFree(ctx->stats_d);
    free(ctx);
}

MGPU_EXPORT void mgpu_reset(void* h, uint64_t seed) {
    MgpuContext* ctx = (MgpuContext*)h;
    int bs = 128;
    int gs = (ctx->num_envs + bs - 1) / bs;
    reset_kernel<<<gs, bs>>>(ctx->sd_d, ctx->states_d, ctx->masks_d, ctx->cfg_d, ctx->num_envs, seed);
    launch_observe(ctx);
    check_cuda(cudaGetLastError(), "reset_kernel");
    check_cuda(cudaDeviceSynchronize(), "reset_sync");
}

MGPU_EXPORT void mgpu_step_device(void* h, const int32_t* actions_d) {
    MgpuContext* ctx = (MgpuContext*)h;
    ctx->step_counter++;
    const int32_t* act_ptr = actions_d;
    if (!act_ptr) {
        int n_rows = ctx->num_envs * ctx->num_agents;
        int bs = 128;
        int gs = (n_rows + bs - 1) / bs;
        sample_random_actions_kernel<<<gs, bs>>>(ctx->mask_d, ctx->actions_d, n_rows, ctx->step_counter * 0x9E3779B97F4A7C15ULL);
        act_ptr = ctx->actions_d;
    }
    int bs = 128;
    int gs = (ctx->num_envs + bs - 1) / bs;
    sim_step_kernel<<<gs, bs>>>(ctx->sd_d, ctx->states_d, ctx->masks_d, ctx->cfg_d, ctx->num_envs, ctx->num_agents,
                                act_ptr, ctx->rewards_d, ctx->terminals_d, ctx->truncations_d, ctx->stats_d);
    launch_observe(ctx);
}

MGPU_EXPORT void mgpu_sync(void* h) {
    (void)h;
    cudaDeviceSynchronize();
}

MGPU_EXPORT void mgpu_step_host(void* h, const int32_t* actions_h, float* obs_h, uint8_t* mask_h,
                                float* rew_h, uint8_t* term_h, uint8_t* trunc_h, float* stats_h) {
    MgpuContext* ctx = (MgpuContext*)h;
    size_t n_rows = (size_t)ctx->num_envs * (size_t)ctx->num_agents;
    if (actions_h) cudaMemcpy(ctx->actions_d, actions_h, n_rows * 4 * sizeof(int32_t), cudaMemcpyHostToDevice);
    mgpu_step_device(h, actions_h ? ctx->actions_d : nullptr);
    if (obs_h) cudaMemcpy(obs_h, ctx->obs_d, n_rows * MGPU_OBS_N * sizeof(float), cudaMemcpyDeviceToHost);
    if (mask_h) cudaMemcpy(mask_h, ctx->mask_d, n_rows * MGPU_MASK_N * sizeof(uint8_t), cudaMemcpyDeviceToHost);
    if (rew_h) cudaMemcpy(rew_h, ctx->rewards_d, n_rows * sizeof(float), cudaMemcpyDeviceToHost);
    if (term_h) cudaMemcpy(term_h, ctx->terminals_d, n_rows * sizeof(uint8_t), cudaMemcpyDeviceToHost);
    if (trunc_h) cudaMemcpy(trunc_h, ctx->truncations_d, n_rows * sizeof(uint8_t), cudaMemcpyDeviceToHost);
    if (stats_h) cudaMemcpy(stats_h, ctx->stats_d, n_rows * MGPU_STAT_N * sizeof(float), cudaMemcpyDeviceToHost);
}

MGPU_EXPORT void mgpu_observe_only(void* h, float* obs_h, uint8_t* mask_h) {
    MgpuContext* ctx = (MgpuContext*)h;
    launch_observe(ctx);
    cudaDeviceSynchronize();
    size_t n_rows = (size_t)ctx->num_envs * (size_t)ctx->num_agents;
    if (obs_h) cudaMemcpy(obs_h, ctx->obs_d, n_rows * MGPU_OBS_N * sizeof(float), cudaMemcpyDeviceToHost);
    if (mask_h) cudaMemcpy(mask_h, ctx->mask_d, n_rows * MGPU_MASK_N * sizeof(uint8_t), cudaMemcpyDeviceToHost);
}

MGPU_EXPORT void mgpu_get_device_ptrs(void* h, MgpuDevicePtrs* out) {
    MgpuContext* ctx = (MgpuContext*)h;
    out->obs_d = ctx->obs_d;
    out->mask_d = ctx->mask_d;
    out->actions_d = ctx->actions_d;
    out->rewards_d = ctx->rewards_d;
    out->terminals_d = ctx->terminals_d;
    out->truncations_d = ctx->truncations_d;
    out->stats_d = ctx->stats_d;
}

MGPU_EXPORT int mgpu_import_state(void* h, int env_idx, const void* state_bytes, size_t len) {
    MgpuContext* ctx = (MgpuContext*)h;
    if (env_idx < 0 || env_idx >= ctx->num_envs || len != sizeof(MgpuEnvState)) return -1;
    EnvMasks m;
    rebuild_masks_host((const MgpuEnvState*)state_bytes, &m);
    cudaMemcpy(&ctx->states_d[env_idx], state_bytes, sizeof(MgpuEnvState), cudaMemcpyHostToDevice);
    cudaMemcpy(&ctx->masks_d[env_idx], &m, sizeof(EnvMasks), cudaMemcpyHostToDevice);
    return 0;
}

MGPU_EXPORT int mgpu_export_state(void* h, int env_idx, void* state_bytes, size_t len) {
    MgpuContext* ctx = (MgpuContext*)h;
    if (env_idx < 0 || env_idx >= ctx->num_envs || len != sizeof(MgpuEnvState)) return -1;
    cudaMemcpy(state_bytes, &ctx->states_d[env_idx], sizeof(MgpuEnvState), cudaMemcpyDeviceToHost);
    return 0;
}

MGPU_EXPORT void mgpu_step_ticks(void* h, int env_idx, int ticks) {
    MgpuContext* ctx = (MgpuContext*)h;
    if (env_idx < 0 || env_idx >= ctx->num_envs || ticks <= 0) return;
    step_ticks_kernel<<<1, 1>>>(ctx->sd_d, ctx->states_d, ctx->masks_d, env_idx, ticks);
    cudaDeviceSynchronize();
}

MGPU_EXPORT void mgpu_get_overflows(void* h, uint64_t* out_minion, uint64_t* out_proj, uint64_t* out_dmg) {
    MgpuContext* ctx = (MgpuContext*)h;
    MgpuEnvState* tmp = (MgpuEnvState*)malloc((size_t)ctx->num_envs * sizeof(MgpuEnvState));
    cudaMemcpy(tmp, ctx->states_d, (size_t)ctx->num_envs * sizeof(MgpuEnvState), cudaMemcpyDeviceToHost);
    uint64_t om = 0, op = 0, od = 0;
    for (int i = 0; i < ctx->num_envs; ++i) {
        om += tmp[i].overflow_minion;
        op += tmp[i].overflow_proj;
        od += tmp[i].overflow_dmg;
    }
    free(tmp);
    if (out_minion) *out_minion = om;
    if (out_proj) *out_proj = op;
    if (out_dmg) *out_dmg = od;
}
