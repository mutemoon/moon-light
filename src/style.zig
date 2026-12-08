//! The only place colours, materials and light live. Rules: docs/art.md. Mirrored into shaders by src/style_glsl.zig.
const std = @import("std");

pub const RGB = [3]f32; // sRGB 0..1
pub fn hex(comptime v: u24) RGB {
    return .{ @as(f32, v >> 16) / 255, @as(f32, v >> 8 & 255) / 255, @as(f32, v & 255) / 255 };
}
pub fn k(c: RGB, f: f32) RGB {
    return .{ c[0] * f, c[1] * f, c[2] * f };
}
pub fn mix(a: RGB, b: RGB, t: f32) RGB {
    return .{ a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t };
}

// ---------------------------------------------------------------- palette
pub const ink = hex(0x0D121C);
pub const night = hex(0x1A2433);
pub const lacquer = hex(0x22222F);
pub const slate = hex(0x4A5462);
pub const mist = hex(0x93A6B6);
/// Wood ash: 隙's glaze and what his trunks fall to.
pub const ash = hex(0x8E8C86);
pub const moon = hex(0xDDE8F2);
pub const porcelain = hex(0xC0B8AC);
pub const gold = hex(0xE0AC55);
pub const ember = hex(0xFFC27A); // lantern light only
// Hero base tier: matte, close in value, low chroma. Three quarters of any character.
pub const clay = hex(0x6C5D4E);
pub const soot = hex(0x302C2A);
pub const linen = hex(0x3F3F44);
pub const hemp = hex(0x6A5C48);
pub const bamboo = hex(0x5A4D3A);
pub const wood = hex(0x3A302A);
pub const celadon = hex(0x8F9A8E);
pub const rust = hex(0x5B3D2F);

pub const team = [2]RGB{ hex(0x2F7BF0), hex(0xE0402F) };
/// Jungle monsters' eye slits: a dim lichen glow belonging to neither side.
pub const wild = hex(0xA8B486);
/// Each hero owns exactly one hue; every one of its effects is built from it plus `moon` and `gold`.
pub const hue = [_]RGB{
    hex(0xFF9A2E), // warden 磐
    hex(0xA98BFF), // ash 隙
    hex(0xE83E36), // pyre 炽
    hex(0x4BE3B4), // shard 缺
    hex(0xF2CE5E), // glint 甄
    hex(0xEC6EB4), // plume 翎
    hex(0x8EB8FA), // cord 弦
    hex(0xB83B2E), // grit 砺
    hex(0x6B48CC), // soot 玄
    hex(0x28C4FF), // storm 霆
    hex(0xFF5E2B), // brawl 魁
};

/// Deterministic distinct color for any hero index (`hue` for core 11, golden-angle HSL palette beyond).
pub fn heroHue(idx: usize) RGB {
    if (idx < hue.len) return hue[idx];
    const h = @mod(@as(f32, @floatFromInt(idx - hue.len)) * 0.61803398875, 1.0);
    const s: f32 = 0.72;
    const l: f32 = 0.60;
    const q = if (l < 0.5) l * (1.0 + s) else l + s - l * s;
    const p = 2.0 * l - q;
    return .{ hue2rgb(p, q, h + 1.0 / 3.0), hue2rgb(p, q, h), hue2rgb(p, q, h - 1.0 / 3.0) };
}

fn hue2rgb(p: f32, q: f32, t0: f32) f32 {
    var t = t0;
    if (t < 0) t += 1;
    if (t > 1) t -= 1;
    if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
    if (t < 0.5) return q;
    if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
    return p;
}
pub const sss_warm = hex(0xE87A62);
pub const anime_rim = hex(0xF5E6D8);
pub const anime_shadow = hex(0x6E647C);

// Walls and the grass that hides you.
pub const cliff = hex(0x444A50);
pub const kiln = hex(0x473F39);
pub const turf = hex(0x394542);
pub const reed = hex(0x4D5A56);

// Undergrowth. Same hue family as the crowns, drier toward the tips.
pub const bough = hex(0x3B342C);
pub const sward = hex(0x33433E);
pub const blade = hex(0x495752);
pub const petal = hex(0xA9B7B4); // the only pale thing on the forest floor
pub const fungus = hex(0x7A5A40);
pub const lumen = hex(0x6FCFB4); // moon-cap glow: the only cold light on the floor

// Ground. Kept dark and unsaturated so characters read: forest floor by moonlight, greener than blue.
pub const moss_lo = hex(0x202828);
pub const moss_hi = hex(0x35403E);
pub const fern_lo = hex(0x303834); // drier moss, in drifts
pub const litter = hex(0x52483E); // fallen leaves
pub const path_lo = hex(0x40444A);
pub const path_hi = hex(0x565B5F);
/// Fog of war: unseen ground sinks into this cold moss-blue, seen-before ground only dims toward it.
pub const veil = hex(0x142025);
pub const dirt_lo = hex(0x2F302D);
pub const dirt_hi = hex(0x48463E);
pub const ash_lo = hex(0x2B2726);
pub const ash_hi = hex(0x403935);
pub const bank = hex(0x2C2E2B);
// The trodden road, pale at the crown and dark at the verge; `mark` is the stone its broken signs are painted in.
pub const road_hi = hex(0x565B58);
pub const road_mid = hex(0x404644);
pub const road_lo = hex(0x28312F);
pub const mark = hex(0x757C79);
pub const water_lo = hex(0x101E25);
pub const water_hi = hex(0x22383E);
pub const leaf_lo = hex(0x1E2B2A);
pub const leaf_hi = hex(0x2E3F3D);
pub const leaf_top = hex(0x404E40); // crown tops and moss crests: yellow-green, fading down into leaf_hi

// ---------------------------------------------------------------- materials
/// Shader-side surface behaviour. Order is mirrored into GLSL as FAM_*.
pub const Family = enum(u8) {
    porcelain, lacquer, gold, silk, stone, glow, leaf, clay, linen, wood, rock,
    anime_skin, anime_hair, anime_cloth, anime_metal, anime_eye,
};
/// Contrast budget, loudest last. Targets per hero in docs/art.md, measured by `look -- metrics:K`.
pub const Tier = enum(u8) { base, second, accent, spark, team };

pub const Material = struct { col: RGB, fam: Family, metal: f32 = 0, rough: f32 = 0.6, glow: f32 = 0, team: bool = false, tier: Tier = .base };

pub const Mat = enum(u8) {
    porcelain, // bodies, masks
    glaze, // porcelain dipped in team colour
    lacquer, // armour, hair, structure
    lacquer_soft, // straps, gloves, under-layers
    gold, // rims, seams, joinery; never large areas
    silk_team,
    silk_ink,
    silk_pale,
    stone,
    leaf,
    leaf_hi,
    team_glow,
    lamp, // warm lantern paper
    // hero base tier
    clay, // coarse unglazed stoneware
    soot, // fired black
    linen,
    hemp, // rope
    bamboo,
    wood,
    grit, // millstone
    // hero accents
    celadon,
    rust, // iron-brown brushwork on porcelain
    dye, // team-dyed linen
    tint, // effect debris, coloured per instance
    cliff, // wild walls
    kiln, // masonry walls
    crag, // loose stone: rock family with `metal` 1 as the flag for bare faces, strata and patchy moss
    reed, // moon-bleached grass
    bough, // living bark
    sward,
    blade,
    petal,
    fungus,
    lumen,
    moss, // matted moss on jungle monsters: soft, dark, one patch
    // one silk + one glaze + one moonstone per hero
    silk_amber,
    glaze_amber,
    ms_amber,
    silk_wisteria,
    glaze_wisteria,
    ms_wisteria,
    silk_crimson,
    glaze_crimson,
    ms_crimson,
    // Guofeng anime baked hero materials
    anime_skin,
    anime_hair,
    anime_cloth,
    anime_cloth_team,
    anime_metal,
    anime_eye,
    anime_glow,
};
pub const materials = blk: {
    var t: std.EnumArray(Mat, Material) = .initUndefined();
    t.set(.porcelain, .{ .col = porcelain, .fam = .porcelain, .rough = 0.22, .tier = .accent });
    t.set(.glaze, .{ .col = porcelain, .fam = .porcelain, .rough = 0.18, .team = true, .tier = .team });
    t.set(.lacquer, .{ .col = lacquer, .fam = .lacquer, .rough = 0.28, .tier = .second });
    t.set(.lacquer_soft, .{ .col = hex(0x34303A), .fam = .lacquer, .rough = 0.6, .tier = .second });
    t.set(.gold, .{ .col = gold, .fam = .gold, .metal = 1, .rough = 0.3, .tier = .spark });
    t.set(.silk_team, .{ .col = porcelain, .fam = .silk, .rough = 0.8, .team = true, .tier = .team });
    t.set(.silk_ink, .{ .col = hex(0x2A2C3C), .fam = .silk, .rough = 0.85 });
    t.set(.silk_pale, .{ .col = hex(0xCFCFD4), .fam = .silk, .rough = 0.75 });
    t.set(.stone, .{ .col = slate, .fam = .stone, .rough = 0.85, .tier = .second });
    t.set(.leaf, .{ .col = leaf_lo, .fam = .leaf, .rough = 0.9 });
    t.set(.leaf_hi, .{ .col = leaf_hi, .fam = .leaf, .rough = 0.9 });
    t.set(.team_glow, .{ .col = porcelain, .fam = .glow, .rough = 0.15, .glow = 0.9, .team = true, .tier = .team });
    t.set(.lamp, .{ .col = ember, .fam = .glow, .rough = 0.6, .glow = 0.7, .tier = .spark });
    t.set(.clay, .{ .col = clay, .fam = .clay, .rough = 0.88 });
    t.set(.soot, .{ .col = soot, .fam = .clay, .rough = 0.8 });
    t.set(.linen, .{ .col = linen, .fam = .linen, .rough = 0.95 });
    t.set(.hemp, .{ .col = hemp, .fam = .linen, .rough = 0.92, .tier = .second });
    t.set(.bamboo, .{ .col = bamboo, .fam = .wood, .rough = 0.8, .tier = .second });
    t.set(.wood, .{ .col = wood, .fam = .wood, .rough = 0.7, .tier = .second });
    t.set(.grit, .{ .col = hex(0x4A4642), .fam = .stone, .rough = 0.92 });
    t.set(.celadon, .{ .col = celadon, .fam = .porcelain, .rough = 0.24, .tier = .accent });
    t.set(.rust, .{ .col = rust, .fam = .porcelain, .rough = 0.3, .tier = .accent });
    t.set(.dye, .{ .col = porcelain, .fam = .linen, .rough = 0.9, .team = true, .tier = .team });
    t.set(.tint, .{ .col = porcelain, .fam = .clay, .rough = 0.7, .team = true });
    t.set(.cliff, .{ .col = cliff, .fam = .rock, .rough = 0.92 });
    t.set(.kiln, .{ .col = kiln, .fam = .rock, .rough = 0.9 });
    t.set(.crag, .{ .col = cliff, .fam = .rock, .metal = 1, .rough = 0.92 });
    t.set(.reed, .{ .col = reed, .fam = .leaf, .rough = 0.9 });
    t.set(.bough, .{ .col = bough, .fam = .wood, .rough = 0.85 });
    t.set(.sward, .{ .col = sward, .fam = .leaf, .rough = 0.92 });
    t.set(.blade, .{ .col = blade, .fam = .leaf, .rough = 0.9 });
    t.set(.petal, .{ .col = petal, .fam = .leaf, .rough = 0.8, .glow = 0.06, .tier = .spark });
    t.set(.lumen, .{ .col = lumen, .fam = .glow, .rough = 0.5, .glow = 0.6, .tier = .spark });
    t.set(.moss, .{ .col = hex(0x2F4234), .fam = .linen, .rough = 0.96 });
    t.set(.fungus, .{ .col = fungus, .fam = .clay, .rough = 0.8, .tier = .second });
    const per_hero = [_][3]Mat{
        .{ .silk_amber, .glaze_amber, .ms_amber },
        .{ .silk_wisteria, .glaze_wisteria, .ms_wisteria },
        .{ .silk_crimson, .glaze_crimson, .ms_crimson },
    };
    for (per_hero, hue[0..per_hero.len]) |m, h| {
        t.set(m[0], .{ .col = mix(k(h, 0.62), night, 0.35), .fam = .silk, .rough = 0.78 });
        t.set(m[1], .{ .col = mix(k(h, 0.66), lacquer, 0.18), .fam = .porcelain, .rough = 0.2, .tier = .accent });
        t.set(m[2], .{ .col = h, .fam = .glow, .rough = 0.12, .glow = 0.75, .tier = .spark });
    }
    t.set(.anime_skin, .{ .col = hex(0xF4CEB6), .fam = .anime_skin, .rough = 0.45, .tier = .accent });
    t.set(.anime_hair, .{ .col = hex(0x242230), .fam = .anime_hair, .rough = 0.40, .tier = .second });
    t.set(.anime_cloth, .{ .col = hex(0x3A332E), .fam = .anime_cloth, .rough = 0.65, .tier = .base });
    t.set(.anime_cloth_team, .{ .col = porcelain, .fam = .anime_cloth, .rough = 0.58, .team = true, .tier = .team });
    t.set(.anime_metal, .{ .col = hex(0x2D313B), .fam = .anime_metal, .metal = 0.85, .rough = 0.30, .tier = .second });
    t.set(.anime_eye, .{ .col = gold, .fam = .anime_eye, .rough = 0.15, .glow = 0.18, .tier = .spark });
    t.set(.anime_glow, .{ .col = gold, .fam = .glow, .rough = 0.15, .glow = 0.75, .tier = .spark });
    break :blk t;
};

// ---------------------------------------------------------------- light (linear)
pub const sun_dir = [3]f32{ -0.50, 1.0, 0.42 };
pub const sun_col = [3]f32{ 0.98, 1.02, 1.10 };
pub const sky_col = [3]f32{ 0.92, 0.98, 1.08 };
/// Swapchain clear behind the map; only visible past the edge of the world.
pub const clear_col = [4]f32{ 0.01, 0.015, 0.02, 1 };
pub const bounce_col = [3]f32{ 0.58, 0.62, 0.64 };
pub const rim_col = [3]f32{ 0.50, 0.66, 0.95 };

// ---------------------------------------------------------------- ui
/// Forest UI (art.md UI：林间). Every RGB here is mirrored into GLSL as ST_ui_*.
pub const ui = struct {
    pub const panel = hex(0x1C2722); // 低饱和深绿木面，占八成
    pub const panel_a: f32 = 0.97; // 世界只透出一点，字压在上面要清楚
    pub const slot = hex(0x0B100F); // 挖空的槽
    pub const bark = hex(0x4B3C2B);
    pub const bark_hi = hex(0x85704F);
    pub const moss = hex(0x2F5C57); // 与场景树冠同色相，只作点缀
    pub const moss_hi = hex(0x5F968C);
    pub const sprout = hex(0xA3CBBD); // 标题、可用、选中
    pub const honey = hex(0xE2B766); // 只给钱
    pub const text = hex(0xE6E2D0); // 桦白
    pub const dim = hex(0x9DACA6); // 地衣灰
    pub const good = hex(0x86CBA4);
    pub const bad = hex(0xEA6D5C);
    pub const wound = hex(0x6E2A24); // hit kick on a bar, darker than bad
    pub const hp = hex(0x3CD16A);
    pub const mp = hex(0x3696E8);
    pub const xp = hex(0xECC93C); // 花粉
    pub const physical = hex(0xF2A65A);
    pub const magic = hex(0x9AA8FF);
    pub const true_dmg = porcelain;
    // Obsidian Tactical Client UI (art.md UI：曜石终端).
    pub const obs_bg = hex(0x0B1015);
    pub const obs_hi = hex(0x131C24);
    pub const obs_top = hex(0x1A2630);
    pub const obs_rim = hex(0x283743);
    pub const obs_rim_hi = hex(0x5B7B91);
    pub const obs_accent = hex(0xC9A55A);
    pub const obs_accent_hi = hex(0xE8CA82);
    pub const obs_cta = hex(0x172824);
};

/// Curated extended palette for data-driven `.zon` hero VFX (`vfx_zon.PalColor`).
pub const vfx_pal = struct {
    pub const ice = hex(0x68DBFF);
    pub const flame = hex(0xFF6224);
    pub const blood = hex(0xD62E2E);
    pub const rose = hex(0xFF4F9A);
    pub const venom = hex(0x6BE038);
    pub const aqua = hex(0x2DD4BF);
    pub const sand = hex(0xD8A24A);
    pub const shadow = hex(0x3A2558);
    pub const ember = hex(0xFF9A2E);
    pub const steel = hex(0x9EB4CC);
    pub const spectral = hex(0x26D9A6);
    pub const violet = hex(0x8E44FF);
    pub const magenta = hex(0xC840FF);
};
