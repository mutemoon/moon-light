//! Extra 8 Milestone 3 weapons bound to `.weapon` and `.offhand`.
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;

pub fn buildExtraWeapon(
    out: *BakeMesh,
    prof: hs.HeroProfile,
    origin: Vec3,
    offhand: Vec3,
    st_metal: mu.PartStyle,
    st_trim: mu.PartStyle,
    st_shaft: mu.PartStyle,
    st_glow: mu.PartStyle,
) !void {
    const st_porc: mu.PartStyle = .{
        .col = prof.pal.cloth_sec,
        .metal = 0.25,
        .rough = 0.26,
        .ao = 0.96,
        .edge = 0.72,
        .mat_id = hs.MatId.anime_cloth,
        .fam_id = hs.Fam.anime_metal,
    };

    switch (prof.weapon) {
        .broken_runeblade => {
            // Two-segment shattered runeblade bridged by a glowing jade rune core
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.26, 0)), origin.add(Vec3.init(0, 0.05, 0)), .{ 0.018, 0.014 }, .{ 0.022, 0.017 }, 6, st_shaft, .weapon);
            try mu.addBox(out, origin.add(Vec3.init(0, 0.07, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.11, 0.022, 0.030 }, st_trim, .weapon);
            // Lower blade segment (0.09..0.48)
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.09, 0)), origin.add(Vec3.init(0, 0.48, 0)), .{ 0.078, 0.014 }, .{ 0.068, 0.012 }, 6, st_metal, .weapon);
            // Floating rune core inside fracture gap (0.46..0.64)
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.45, 0)), origin.add(Vec3.init(0, 0.65, 0)), .{ 0.018, 0.018 }, .{ 0.018, 0.018 }, 6, st_glow, .weapon);
            try mu.addBox(out, origin.add(Vec3.init(0, 0.55, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.042, 0.042, 0.022 }, st_glow, .weapon);
            // Upper detached heavy jade-steel tip (0.62..1.16)
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.62, 0)), origin.add(Vec3.init(0, 0.96, 0)), .{ 0.066, 0.012 }, .{ 0.050, 0.010 }, 6, st_metal, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.96, 0)), origin.add(Vec3.init(0.012, 1.18, 0)), .{ 0.050, 0.010 }, .{ 0.004, 0.003 }, 4, st_metal, .weapon);
        },
        .gilded_rapier => {
            // Needle-sharp silver dueling rapier with ornate golden basket hilt
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.22, 0)), origin.add(Vec3.init(0, 0.06, 0)), .{ 0.014, 0.014 }, .{ 0.016, 0.016 }, 6, st_shaft, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.04, 0)), origin.add(Vec3.init(0, 0.14, 0)), .{ 0.062, 0.056 }, .{ 0.024, 0.024 }, 8, st_trim, .weapon);
            try mu.addBox(out, origin.add(Vec3.init(0, 0.06, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.11, 0.014, 0.022 }, st_trim, .weapon);
            const steel = mu.PartStyle{ .col = .{ 0.66, 0.70, 0.78 }, .metal = 0.90, .rough = 0.20, .ao = 0.98, .edge = 0.85, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.10, 0)), origin.add(Vec3.init(0, 1.06, 0)), .{ 0.022, 0.012 }, .{ 0.003, 0.002 }, 4, steel, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.12, 0)), origin.add(Vec3.init(0, 0.65, 0)), .{ 0.006, 0.014 }, .{ 0.003, 0.005 }, 4, st_glow, .weapon);
        },
        .porcelain_fan_blades => {
            // Dual paired porcelain feather-daggers on .weapon and .offhand
            for ([_]struct { pt: Vec3, b: hs.GameBone, k: f32 }{
                .{ .pt = origin, .b = .weapon, .k = 1.0 },
                .{ .pt = offhand, .b = .offhand, .k = 0.88 },
            }) |w| {
                try mu.addOctPrism(out, w.pt.add(Vec3.init(0, -0.14, 0)), w.pt.add(Vec3.init(0, 0.04, 0)), .{ 0.013, 0.011 }, .{ 0.015, 0.013 }, 6, st_shaft, w.b);
                try mu.addBox(out, w.pt.add(Vec3.init(0, 0.05, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.042, 0.012, 0.022 }, st_trim, w.b);
                try mu.addOctPrism(out, w.pt.add(Vec3.init(0, 0.06, 0)), w.pt.add(Vec3.init(0, 0.56 * w.k, 0)), .{ 0.038 * w.k, 0.010 }, .{ 0.004, 0.003 }, 4, st_porc, w.b);
                try mu.addOctPrism(out, w.pt.add(Vec3.init(0, 0.10, 0)), w.pt.add(Vec3.init(0, 0.44 * w.k, 0)), .{ 0.012 * w.k, 0.012 }, .{ 0.004, 0.004 }, 4, st_glow, w.b);
            }
        },
        .wire_scythe_hook => {
            // Right hooked cable-kusarigama scythe (.weapon) + left grapple spur (.offhand)
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.22, 0)), origin.add(Vec3.init(0, 0.36, 0)), .{ 0.015, 0.015 }, .{ 0.018, 0.018 }, 6, st_shaft, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.34, 0)), origin.add(Vec3.init(0.26, 0.42, 0)), .{ 0.032, 0.010 }, .{ 0.004, 0.003 }, 4, st_metal, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0.24, 0.42, 0)), origin.add(Vec3.init(0.32, 0.28, 0)), .{ 0.016, 0.008 }, .{ 0.003, 0.003 }, 4, st_glow, .weapon);
            // Left grapple spur
            try mu.addOctPrism(out, offhand.add(Vec3.init(0, -0.10, 0)), offhand.add(Vec3.init(0, 0.34, 0)), .{ 0.014, 0.014 }, .{ 0.004, 0.004 }, 4, st_trim, .offhand);
            try mu.addBox(out, offhand.add(Vec3.init(0, 0.04, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.022, 0.012, 0.022 }, st_glow, .offhand);
        },
        .executioner_greataxe => {
            // Heavy ironwood shaft + notched broad single-edged executioner axe head + blood-iron spike
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.34, 0)), origin.add(Vec3.init(0, 0.94, 0)), .{ 0.022, 0.022 }, .{ 0.026, 0.026 }, 8, st_shaft, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.40, 0)), origin.add(Vec3.init(0, -0.32, 0)), .{ 0.016, 0.016 }, .{ 0.034, 0.034 }, 8, st_trim, .weapon);
            const hx = origin.add(Vec3.init(0, 0.72, 0));
            try mu.addBox(out, hx.add(Vec3.init(0.14, 0.02, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.16, 0.24, 0.022 }, st_metal, .weapon);
            try mu.addBox(out, hx.add(Vec3.init(0.28, 0.02, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.028, 0.26, 0.014 }, st_trim, .weapon);
            try mu.addBox(out, hx.add(Vec3.init(0.16, 0.18, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.14, 0.032, 0.024 }, st_glow, .weapon);
            // Rear armor-piercing spike
            try mu.addOctPrism(out, hx.add(Vec3.init(-0.02, 0.04, 0)), hx.add(Vec3.init(-0.20, 0.08, 0)), .{ 0.036, 0.018 }, .{ 0.005, 0.005 }, 4, st_trim, .weapon);
        },
        .kiln_iron_mace => {
            // Monumental dark-iron hexagonal kiln mace + triple orbiting indigo soul rings
            try mu.addOctPrism(out, origin.add(Vec3.init(0, -0.32, 0)), origin.add(Vec3.init(0, 0.62, 0)), .{ 0.024, 0.024 }, .{ 0.034, 0.034 }, 6, st_shaft, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 0.56, 0)), origin.add(Vec3.init(0, 1.02, 0)), .{ 0.095, 0.095 }, .{ 0.125, 0.125 }, 6, st_metal, .weapon);
            try mu.addOctPrism(out, origin.add(Vec3.init(0, 1.02, 0)), origin.add(Vec3.init(0, 1.14, 0)), .{ 0.110, 0.110 }, .{ 0.022, 0.022 }, 6, st_trim, .weapon);
            for ([3]f32{ 0.66, 0.80, 0.94 }) |yy| {
                try mu.addBox(out, origin.add(Vec3.init(0, yy, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.138, 0.016, 0.138 }, st_glow, .weapon);
            }
        },
        .thunder_claws => {
            // Oversized forearm-wrapped thunder-beast gauntlets with 3 cyan claws each (right larger)
            for ([_]struct { pt: Vec3, b: hs.GameBone, k: f32 }{
                .{ .pt = origin, .b = .weapon, .k = 1.06 },
                .{ .pt = offhand, .b = .offhand, .k = 0.88 },
            }) |w| {
                try mu.addOctPrism(out, w.pt.add(Vec3.init(0, -0.14, 0)), w.pt.add(Vec3.init(0, 0.10, 0)), .{ 0.072 * w.k, 0.072 * w.k }, .{ 0.088 * w.k, 0.088 * w.k }, 8, st_metal, w.b);
                try mu.addBox(out, w.pt.add(Vec3.init(0, 0.04, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.095 * w.k, 0.068 * w.k, 0.085 * w.k }, st_trim, w.b);
                for ([3]f32{ -0.042, 0.0, 0.042 }) |dz| {
                    const c0 = w.pt.add(Vec3.init(0.03 * w.k, 0.09, dz * w.k));
                    const c1 = c0.add(Vec3.init(0.05 * w.k, 0.24 * w.k, dz * 0.3));
                    try mu.addOctPrism(out, c0, c1, .{ 0.018 * w.k, 0.012 * w.k }, .{ 0.003, 0.003 }, 4, st_glow, w.b);
                }
            }
        },
        .ceramic_gauntlets => {
            // Colossal asymmetric white-porcelain & blazing-bronze knuckle gauntlets (right extra heavy)
            for ([_]struct { pt: Vec3, b: hs.GameBone, k: f32 }{
                .{ .pt = origin, .b = .weapon, .k = 1.15 },
                .{ .pt = offhand, .b = .offhand, .k = 0.94 },
            }) |w| {
                try mu.addOctPrism(out, w.pt.add(Vec3.init(0, -0.16, 0)), w.pt.add(Vec3.init(0, 0.02, 0)), .{ 0.078 * w.k, 0.076 * w.k }, .{ 0.105 * w.k, 0.098 * w.k }, 8, st_porc, w.b);
                try mu.addBox(out, w.pt.add(Vec3.init(0.01, 0.09 * w.k, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.115 * w.k, 0.095 * w.k, 0.105 * w.k }, st_porc, w.b);
                try mu.addBox(out, w.pt.add(Vec3.init(0.04 * w.k, 0.15 * w.k, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.105 * w.k, 0.036 * w.k, 0.110 * w.k }, st_trim, w.b);
                const knuckle_glow = mu.PartStyle{ .col = prof.pal.accent, .emissive = 0.15, .metal = 0.2, .rough = 0.25, .ao = 1.0, .edge = 0.80, .mat_id = hs.MatId.anime_glow, .fam_id = hs.Fam.glow };
                try mu.addBox(out, w.pt.add(Vec3.init(0.04 * w.k, 0.185 * w.k, 0)), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.022 * w.k, 0.012 * w.k, 0.096 * w.k }, knuckle_glow, w.b);
            }
        },
        else => {},
    }
}
