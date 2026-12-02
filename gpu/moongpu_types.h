#ifndef MOONGPU_TYPES_H
#define MOONGPU_TYPES_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define MGPU_MAGIC      0x4D475055u /* 'MGPU' */
#define MGPU_VERSION    1u
#define MGPU_GRID       296
#define MGPU_BRUSH_RES  592
#define MGPU_U          112
#define MGPU_HERO_SLOTS 2
#define MGPU_MINION_PER_TEAM 48
#define MGPU_STRUCT_PER_TEAM 7
#define MGPU_P          64
#define MGPU_D          128
#define MGPU_OBS_N      1624
#define MGPU_MASK_N     37
#define MGPU_STAT_N     17
#define MGPU_HERO_COUNT 11
#define MGPU_ENT_K      24
#define MGPU_ENT_F      48
#define MGPU_HERO_F     24
#define MGPU_SELF_F     96
#define MGPU_GLOB_F     16
#define MGPU_STRUCT_N   15
#define MGPU_STRUCT_F   4
#define MGPU_ITEMS_N    23
#define MGPU_MID_WP     11
#define MGPU_STATS_F    20

/* Fixed slot layout in UnitTable [MGPU_U]:
 * 0..1   : heroes (world team 0, world team 1)
 * 2..49  : team 0 minions (48)
 * 50..97 : team 1 minions (48)
 * 98..104: team 0 mid structures: [outer, inner, high, barracks, guard0, guard1, core]
 * 105..111: team 1 mid structures: [outer, inner, high, barracks, guard0, guard1, core]
 */
#define MGPU_TEAM0_MINION_OFF 2
#define MGPU_TEAM1_MINION_OFF 50
#define MGPU_TEAM0_STRUCT_OFF 98
#define MGPU_TEAM1_STRUCT_OFF 105

typedef struct {
    int32_t kind;     /* AbilityKind: 0=bolt,1=cone,2=nova,3=zone,4=dash,5=self_buff,6=special */
    int32_t style;    /* data.Style */
    int32_t dtype;    /* 0=physical, 1=magic, 2=true_damage */
    int32_t cc;       /* 0=none, 1=slow, 2=root, 3=stun */
    float cd;
    float cd_per;
    float mana;
    float dmg;
    float dmg_per;
    float ad;
    float ap;
    float range;
    float radius;
    float speed;
    float windup;
    float recover;
    float cc_amt;
    float cc_dur;
    float push;
    float shield;
    float shield_per;
    float buff_armor;
    float buff_mr;
    float buff_per_armor;
    float buff_per_mr;
    float ms_pct;
    float buff_dur;
    int32_t _pad;
} MgpuAbilityC;

typedef struct {
    float base[MGPU_STATS_F];
    float per[MGPU_STATS_F];
    float proj_speed;
    int32_t skill_order[3];
    int32_t build_len;
    int32_t build[8];
    int32_t _pad[3];
    MgpuAbilityC abilities[4];
} MgpuHeroDefC;

typedef struct {
    float stats[MGPU_STATS_F];
    float growth[MGPU_STATS_F];
    float radius;
    float proj_speed;
    float gold;
    float xp;
} MgpuMinionDefC;

typedef struct {
    int32_t cost;
    int32_t from_n;
    int32_t from[4];
    int32_t passive; /* 0=none,1=on_hit_magic,2=burn,3=thorns,4=lifeline,5=ap_amp,6=empower */
    int32_t _pad;
    float stats[MGPU_STATS_F];
} MgpuItemDefC;

typedef struct {
    uint32_t magic;
    uint32_t version;
    uint32_t obs_n;
    uint32_t mask_n;
    uint32_t hero_count;
    uint32_t items_n;
    uint32_t grid;
    uint32_t brush_res;

    float wf;
    float hf;
    float cell_size;
    float unit_clearance;
    float fountain[2];
    float fountain_radius;
    float core[2];
    float tower_radius;
    float barracks_radius;
    float core_radius;
    float tower_shot_speed;
    float relight_time;
    float relight_hp;
    float _pad0;

    float mid_wp[MGPU_MID_WP][2];
    float mid_tower_pos[5][2];   /* team 0: outer, inner, high, guard0, guard1 */
    int32_t mid_tower_tier[5];
    float mid_barracks_pos[2];   /* team 0 mid barracks */
    int32_t _pad1;

    float all_tower_pos[11][2];  /* team 0 all 11 towers (for full nav snap & obs) */
    int32_t all_tower_lane[11];
    int32_t all_tower_tier[11];
    float all_barracks_pos[3][2];

    MgpuHeroDefC heroes[2];      /* 0=warden, 1=ash */
    MgpuMinionDefC minions[3];   /* 0=melee, 1=ranged, 2=siege */
    float tower_stats[4][MGPU_STATS_F];
    float barracks_stats[MGPU_STATS_F];
    float core_stats[MGPU_STATS_F];
    MgpuItemDefC items[MGPU_ITEMS_N];

    /* Grids */
    uint8_t nav_terrain[MGPU_GRID * MGPU_GRID];
    uint8_t wall_grid[MGPU_GRID * MGPU_GRID];
    int16_t snap_table[MGPU_GRID * MGPU_GRID][2];
    uint8_t brush_grid[MGPU_BRUSH_RES * MGPU_BRUSH_RES];
    uint8_t plateau_grid[MGPU_GRID * MGPU_GRID];
} MgpuStaticData;

typedef struct {
    int32_t kind;
    int32_t team;
    int32_t alive;
    int32_t used;
    int32_t eid;

    float pos_x;
    float pos_y;
    float prev_x;
    float prev_y;
    float face;
    float radius;

    float hp;
    float hp_max;
    float shield_sum;
    float last_hit;
    int32_t last_src;

    float stats[MGPU_STATS_F];
    float gold_val;
    float xp_val;
    int32_t empowered;
    int32_t brush;
    int32_t sheltered;
    float reveal;

    float atk_cd;
    float atk_windup;
    int32_t atk_target;
    float atk_proj_speed;

    int32_t ord_kind;
    int32_t ord_target;
    float ord_point_x;
    float ord_point_y;

    int32_t moving;
    float goal_x;
    float goal_y;
    float dash_t;
    float dash_vel_x;
    float dash_vel_y;
    int32_t dash_slot;

    int32_t wp;
    int32_t tier;
    int32_t twr_target;
    float ramp;
    float relight;
    int32_t vulnerable;

    float slow_v;
    float slow_t;
    float root_t;
    float stun_t;
    float ms_v;
    float ms_t;
    float ms_dur;
    float regen_v;
    float regen_t;
    float whet_v;
    float whet_t;
    float empower_v;
    float empower_t;
    float stats_t;
    float stats_armor;
    float stats_mr;
    float shield_v[4];
    float shield_t[4];
    int32_t _pad_u;
} MgpuUnitSlot;

typedef struct {
    int32_t hero_kind;
    int32_t level;
    int32_t points;
    int32_t streak;

    float xp;
    float gold;
    float total_gold;
    float mp;

    int32_t rank[4];
    float cd[4];
    float cd_max[4];

    float blink_cd;
    float lifeline_cd;
    float cast_lock;
    float respawn;
    float recall;
    float aggro_until;
    float damage_done;
    int32_t items[6];
    int32_t next_item;

    int32_t cast_slot;
    float cast_t;
    float cast_at_x;
    float cast_at_y;

    int32_t q_slot;
    float q_at_x;
    float q_at_y;
    float q_until;

    int32_t kills;
    int32_t deaths;
    int32_t assists;
    int32_t cs;
    float credit_t;

    float cracks;
    float shell;

    /* Reserved for ash (phase 2) */
    int32_t ash_stacks;
    int32_t ash_phase;
    int32_t ash_n;
    int32_t ash_seg;
    float ash_t;
    float ash_pts[4][2];
    float ash_aim[2];
    float ash_normal[2];
    int32_t _pad_h[2];
} MgpuHeroExt;

typedef struct {
    int32_t used;
    int32_t src;
    int32_t target;
    int32_t team;
    int32_t dtype;
    int32_t flags; /* bit0=basic, bit1=ability, bit2=crit, bit3=proc */
    float pos_x;
    float pos_y;
    float speed;
    float dmg;
} MgpuProj;

typedef struct {
    int32_t seat;
    int32_t team;
    int32_t kills;
    int32_t deaths;
    int32_t assists;
    float xp;
    float ret;
    int32_t steps;
    float dealt;
    float taken;
    int32_t off_steps;
    int32_t off_run;
    float step_gold;
    float step_dealt;
    float step_taken;
    float taken_by[3];
    int32_t targets[MGPU_ENT_K];
    int32_t prev_lost[2];
} MgpuAgentExt;

typedef struct {
    uint64_t rng_state;
    uint64_t episode;
    uint64_t base_seed;

    float time;
    float next_wave;
    float file_at;
    int32_t wave;
    int32_t file;

    int32_t team_kills[2];
    int32_t towers_lost[2];
    int32_t lane_open[2];
    int32_t winner; /* -1 = none, 0 or 1 = team */
    int32_t swapped;
    int32_t seat_team[2]; /* world team of seat 0 and seat 5 */
    int32_t fog;
    int32_t crit_mode; /* 0 = normal rng, 1 = force no crit, 2 = force crit */

    uint32_t overflow_minion;
    uint32_t overflow_proj;
    uint32_t overflow_dmg;
    uint32_t _pad_g[2];

    MgpuUnitSlot u[MGPU_U];
    MgpuHeroExt hero[MGPU_HERO_SLOTS];
    MgpuProj proj[MGPU_P];
    MgpuAgentExt agent[2];
} MgpuEnvState;

typedef struct {
    int32_t frameskip;
    int32_t max_ticks;
    float view;
    float leash;
    float leash_grace;
    int32_t swap_sides;
    int32_t fog;
    int32_t hero0;     /* 0=warden, 1=ash (world seat 0) */
    int32_t hero1;     /* 0=warden, 1=ash (world seat 5) */
    int32_t crit_mode; /* 0=rng, 1=never crit, 2=always crit */
    float reward[11];  /* win, kill, death, assist, tower, tower_lost, gold, xp, dealt, taken, off_lane */
    int32_t matchup_mode; /* 0=fixed(hero0,hero1), 1=mixed(40% ash/warden, 40% warden/ash, 10% ash, 10% warden) */
} MgpuSimConfig;

typedef struct {
    void* obs_d;
    void* mask_d;
    void* actions_d;
    void* rewards_d;
    void* terminals_d;
    void* truncations_d;
    void* stats_d;
} MgpuDevicePtrs;

#ifdef __cplusplus
}
#endif

#endif /* MOONGPU_TYPES_H */
