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
    hex(0xE83E36), // aatrox 亚托克斯
    hex(0x4BE3B4), // riven 锐雯
    hex(0xF2CE5E), // fiora 菲奥娜
    hex(0xEC6EB4), // irelia 艾瑞莉娅
    hex(0x8EB8FA), // camille 卡蜜尔
    hex(0xB83B2E), // darius 德莱厄斯
    hex(0x6B48CC), // mordekaiser 莫德凯撒
    hex(0x28C4FF), // volibear 沃利贝尔
    hex(0xFF5E2B), // sett 瑟提
};

pub const hero_hues = blk: {
    @setEvalBranchQuota(10000);
    break :blk [_]RGB{
    hex(0xFF9A2E), // 0: warden
    hex(0xA98BFF), // 1: ash
    hex(0xE83E36), // 2: aatrox
    hex(0x4BE3B4), // 3: riven
    hex(0xF2CE5E), // 4: fiora
    hex(0xEC6EB4), // 5: irelia
    hex(0x8EB8FA), // 6: camille
    hex(0xB83B2E), // 7: darius
    hex(0x6B48CC), // 8: mordekaiser
    hex(0x28C4FF), // 9: volibear
    hex(0xFF5E2B), // 10: sett
    hex(0x38B6FF), // 11: ahri
    hex(0x7ED8F2), // 12: yasuo
    hex(0xF2C249), // 13: mel
    hex(0x8B5CF6), // 14: sylas
    hex(0x26D9A6), // 15: viego
    hex(0x48A8FF), // 16: jayce
    hex(0xD62E48), // 17: elise
    hex(0xD89A3C), // 18: nidalee
    hex(0xD9822B), // 19: gnar
    hex(0xE86A38), // 20: hwei
    hex(0x5EC8F2), // 21: aphelios
    hex(0xC82838), // 22: zed
    hex(0x6C8EFF), // 23: orianna
    hex(0xE87A28), // 24: gangplank
    hex(0x4CC2FF), // 25: braum
    hex(0xE24C3C), // 26: samira
    hex(0x52B8FF), // 27: ashe
    hex(0x5CC8FA), // 28: caitlyn
    hex(0xF2842C), // 29: corki
    hex(0xD85C2E), // 30: draven
    hex(0xF4CA44), // 31: ezreal
    hex(0xE67E30), // 32: graves
    hex(0xD8507E), // 33: jhin
    hex(0xFF4D94), // 34: jinx
    hex(0xA848F8), // 35: kaisa
    hex(0x2AD9AC), // 36: kalista
    hex(0xF0D266), // 37: lucian
    hex(0xF07830), // 38: missfortune
    hex(0x3498F6), // 39: nilah
    hex(0xD49E48), // 40: quinn
    hex(0xE0AE48), // 41: sivir
    hex(0xF27828), // 42: smolder
    hex(0xF0822E), // 43: tristana
    hex(0x6BE038), // 44: twitch
    hex(0xD8389A), // 45: varus
    hex(0xD2C8E4), // 46: vayne
    hex(0xD8428E), // 47: xayah
    hex(0xB4F038), // 48: zeri
    hex(0x48D87C), // 49: akali
    hex(0x2DD4BF), // 50: akshan
    hex(0x9CE0FF), // 51: diana
    hex(0x54DCFA), // 52: ekko
    hex(0xE6389E), // 53: evelynn
    hex(0x32B8F2), // 54: fizz
    hex(0xE1283C), // 55: katarina
    hex(0x8E38E8), // 56: khazix
    hex(0xC88A38), // 57: leblanc
    hex(0xD82444), // 58: naafiri
    hex(0x26D9A6), // 59: pyke
    hex(0x38D48C), // 60: qiyana
    hex(0xD88234), // 61: rengar
    hex(0xD83838), // 62: shaco
    hex(0xB8323E), // 63: talon
    hex(0xD83444), // 64: yone
    hex(0x52B8FF), // 65: anivia
    hex(0xFF5A1F), // 66: annie
    hex(0x9C6EF2), // 67: aurora
    hex(0xFF5A1F), // 68: brand
    hex(0x46C852), // 69: cassiopeia
    hex(0xE6A23C), // 70: heimerdinger
    hex(0x6E82FF), // 71: kennen
    hex(0x3C9EFF), // 72: lissandra
    hex(0xF6D258), // 73: lux
    hex(0x8C38F2), // 74: malzahar
    hex(0xD84ED2), // 75: neeko
    hex(0x3894FF), // 76: ryze
    hex(0x8B44F6), // 77: syndra
    hex(0xD89A42), // 78: taliyah
    hex(0x68D448), // 79: teemo
    hex(0xE2A23C), // 80: twisted_fate
    hex(0x8238E8), // 81: veigar
    hex(0xD840F2), // 82: velkoz
    hex(0x7A54D8), // 83: vex
    hex(0x4A98F2), // 84: viktor
    hex(0xC82028), // 85: vladimir
    hex(0x3CA8FF), // 86: xerath
    hex(0xFF7A1A), // 87: ziggs
    hex(0xC85CF2), // 88: zoe
    hex(0xD83C7E), // 89: zyra
    hex(0xC4202C), // 90: swain
    hex(0xEE7220), // 91: rumble
    hex(0xC82834), // 92: fiddlesticks
    hex(0x4CC856), // 93: ivern
    hex(0xF0C858), // 94: bard
    hex(0x5264E6), // 95: alistar
    hex(0xE2A434), // 96: blitzcrank
    hex(0x72DCFC), // 97: janna
    hex(0x28D4AE), // 98: karma
    hex(0xF5B428), // 99: leona
    hex(0xC456F0), // 100: lulu
    hex(0xF5A838), // 101: milio
    hex(0x7E32E8), // 102: morgana
    hex(0x2CC8D8), // 103: nami
    hex(0x2BB8A0), // 104: nautilus
    hex(0xF2B83C), // 105: rakan
    hex(0xD8A240), // 106: rell
    hex(0xD63874), // 107: renata
    hex(0x2FD4A8), // 108: senna
    hex(0xEC62D4), // 109: seraphine
    hex(0x48A2FA), // 110: sona
    hex(0x86E056), // 111: soraka
    hex(0x28B498), // 112: tahm_kench
    hex(0x64B8FF), // 113: taric
    hex(0x26D9A6), // 114: thresh
    hex(0xE8C848), // 115: yuumi
    hex(0xE2A842), // 116: zilean
    hex(0x3EB89A), // 117: amumu
    hex(0xEAD06A), // 118: galio
    hex(0x32C88C), // 119: maokai
    hex(0x58D0FF), // 120: nunu
    hex(0xFF6820), // 121: ornn
    hex(0xE88C28), // 122: rammus
    hex(0x4EC2FA), // 123: sejuani
    hex(0x6882F6), // 124: shen
    hex(0xC82B2B), // 125: sion
    hex(0xD8823C), // 126: skarner
    hex(0x44D652), // 127: zac
    hex(0xA848EC), // 128: drmundo
    hex(0xE8C248), // 129: garen
    hex(0xC83C3E), // 130: gragas
    hex(0x44C8FF), // 131: gwen
    hex(0x2AD8AC), // 132: illaoi
    hex(0xE2BA44), // 133: jarvan
    hex(0xE27C28), // 134: jax
    hex(0xFAD242), // 135: kayle
    hex(0xE68C32), // 136: kled
    hex(0x8A56D8), // 137: nasus
    hex(0xE27238), // 138: olaf
    hex(0xE86828), // 139: pantheon
    hex(0xC83834), // 140: renekton
    hex(0x7A38D8), // 141: singed
    hex(0x56C4FA), // 142: trundle
    hex(0xE26A28), // 143: tryndamere
    hex(0x8A3CE8), // 144: belveth
    hex(0xD81E52), // 145: briar
    hex(0x32D4C4), // 146: hecarim
    hex(0xB82844), // 147: kayn
    hex(0x4AC8D8), // 148: kindred
    hex(0xE27C36), // 149: leesin
    hex(0x4ED85A), // 150: masteryi
    hex(0x3888E8), // 151: nocturne
    hex(0x6848DC), // 152: reksai
    hex(0xEC6222), // 153: shyvana
    hex(0x4CA8EC), // 154: udyr
    hex(0x9EE234), // 155: urgot
    hex(0xDC6248), // 156: vi
    hex(0xC83438), // 157: warwick
    hex(0xDC8A32), // 158: wukong
    hex(0x32C8B2), // 159: yorick
};
};

/// Curated distinct color for any hero index (`hue` for core 11, video-grounded palette beyond).
pub fn heroHue(idx: usize) RGB {
    return if (idx < hero_hues.len) hero_hues[idx] else moon;
}

/// 8-slot sRGB character palette: skin, hair, hair_tip, cloth_pri, cloth_sec, cloth_drk, metal, trim.
pub const ModelPal = [8]RGB;
pub const hero_model_pals = blk: {
    @setEvalBranchQuota(50000);
    break :blk [_]ModelPal{
    .{ hex(0xF0C8B6), hex(0x20232E), hex(0x9BB5CC), hex(0x232632), hex(0x2D3140), hex(0x1C1F2A), hex(0x313644), hex(0xC8B388) }, // 0: warden
    .{ hex(0xDDA888), hex(0x1E2233), hex(0x524B78), hex(0x293845), hex(0xD8D4CC), hex(0x171A24), hex(0x343844), hex(0xB8A684) }, // 1: ash
    .{ hex(0x9E2B2B), hex(0x1E0D10), hex(0xA82020), hex(0x381216), hex(0x581E24), hex(0x1A0B0E), hex(0x2A2328), hex(0xC8964A) }, // 2: aatrox
    .{ hex(0xF0C8B6), hex(0xD8E2E0), hex(0x7CD4B4), hex(0x2C4A42), hex(0xCBD8D0), hex(0x1B2624), hex(0x485858), hex(0xB89A58) }, // 3: riven
    .{ hex(0xF0C8B6), hex(0x282330), hex(0xB8304A), hex(0x2A2E44), hex(0xDCE0E8), hex(0x1B1E2A), hex(0x525868), hex(0xE0C060) }, // 4: fiora
    .{ hex(0xF0C8B6), hex(0x1E2236), hex(0x6E82C8), hex(0x2B3A62), hex(0xDCE4F0), hex(0x1C2236), hex(0x4E5874), hex(0xD8B468) }, // 5: irelia
    .{ hex(0xEAD4CF), hex(0xDCE2EE), hex(0x6CB4DC), hex(0x263242), hex(0xB8C6D8), hex(0x181E28), hex(0x566478), hex(0xC8A85C) }, // 6: camille
    .{ hex(0xDDA888), hex(0x2A1B1A), hex(0x642424), hex(0x4A181A), hex(0x2C2424), hex(0x181416), hex(0x3E424A), hex(0xA88448) }, // 7: darius
    .{ hex(0x8FA89C), hex(0x161E22), hex(0x28B890), hex(0x1D282C), hex(0x2A383C), hex(0x12181B), hex(0x2B383B), hex(0x36C89E) }, // 8: mordekaiser
    .{ hex(0xB8C2CC), hex(0xDCE8F4), hex(0x48B8F0), hex(0x203448), hex(0x92B8D8), hex(0x182430), hex(0x46586C), hex(0x7CD0F8) }, // 9: volibear
    .{ hex(0xDDA888), hex(0xA8322C), hex(0xE88238), hex(0x362C3C), hex(0xC8984E), hex(0x1E1822), hex(0x483E46), hex(0xE2A648) }, // 10: sett
    .{ hex(0xF0C8B6), hex(0x1E1D28), hex(0x3A2E44), hex(0xB82E4A), hex(0xEFEAE4), hex(0x241B28), hex(0x4A4658), hex(0xE2BA64) }, // 11: ahri
    .{ hex(0xDDA888), hex(0x241E1C), hex(0x3C3432), hex(0x294462), hex(0xB8C4D4), hex(0x1B222C), hex(0x4A5464), hex(0xC8984C) }, // 12: yasuo
    .{ hex(0x6B4432), hex(0x1C1822), hex(0xD8A84E), hex(0xEDE6DC), hex(0x2A3248), hex(0x181C28), hex(0xC49844), hex(0xF0C866) }, // 13: mel
    .{ hex(0xDDA888), hex(0x2B2422), hex(0x3D3430), hex(0x2A2D38), hex(0x8A7858), hex(0x1B1D24), hex(0x5A6474), hex(0xD4B260) }, // 14: sylas
    .{ hex(0x8FA89C), hex(0xDCE4E0), hex(0x4CE2B8), hex(0x182628), hex(0x2C4C48), hex(0x0F1618), hex(0x344E4A), hex(0x36D8AA) }, // 15: viego
    .{ hex(0xDDA888), hex(0x2C201B), hex(0x4A382E), hex(0x88242C), hex(0xDCD8D0), hex(0x1E222E), hex(0x5A6478), hex(0xD8AA4E) }, // 16: jayce
    .{ hex(0xEAD4CF), hex(0x361420), hex(0x881A2C), hex(0x5E1420), hex(0x1E1822), hex(0x120E14), hex(0x402634), hex(0xD63848) }, // 17: elise
    .{ hex(0xBA825E), hex(0x2B1B18), hex(0x4C2E24), hex(0x543824), hex(0x8C6838), hex(0x281B14), hex(0x5E4A36), hex(0xC89646) }, // 18: nidalee
    .{ hex(0xDDA888), hex(0xC46A2B), hex(0xE6A85C), hex(0x5C3A24), hex(0x9C7C52), hex(0x302016), hex(0x8E7E6C), hex(0xD8A850) }, // 19: gnar
    .{ hex(0xEAD4CF), hex(0x242A3A), hex(0x5288B8), hex(0x202638), hex(0x8E3C54), hex(0x151824), hex(0x444E64), hex(0xD49254) }, // 20: hwei
    .{ hex(0xEAD4CF), hex(0x1D2234), hex(0x6AA8DC), hex(0x222A44), hex(0x445888), hex(0x141826), hex(0x4A5C7C), hex(0x92D2F8) }, // 21: aphelios
    .{ hex(0x6B4432), hex(0x1A1822), hex(0x2A2434), hex(0x2B242A), hex(0x7A1C24), hex(0x141118), hex(0x525864), hex(0xC82838) }, // 22: zed
    .{ hex(0xB8C2CC), hex(0x9AA2AE), hex(0xD2C8A0), hex(0x3A4656), hex(0xC8B074), hex(0x202832), hex(0x8C96A6), hex(0xD8B458) }, // 23: orianna
    .{ hex(0xDDA888), hex(0x3A2018), hex(0x522C20), hex(0x5E2022), hex(0x8C683E), hex(0x221814), hex(0x545860), hex(0xD89A42) }, // 24: gangplank
    .{ hex(0xDDA888), hex(0x382820), hex(0x4E3A2E), hex(0x263E58), hex(0x7C9EC0), hex(0x1A2838), hex(0x5A7490), hex(0x8CD8FA) }, // 25: braum
    .{ hex(0xBA825E), hex(0x261C1E), hex(0x3E282A), hex(0x4A1C26), hex(0x9C7A48), hex(0x1D161A), hex(0x585E6C), hex(0xE2AA4C) }, // 26: samira
    .{ hex(0xEAD4CF), hex(0xD8E2EC), hex(0x84C8F4), hex(0x243B64), hex(0xA8C8E8), hex(0x162238), hex(0x6E829C), hex(0x62C8FA) }, // 27: ashe
    .{ hex(0xF0C8B6), hex(0x2C2644), hex(0x4E3C76), hex(0x2E2A58), hex(0xB89862), hex(0x1B1830), hex(0x626A7E), hex(0xE2B85E) }, // 28: caitlyn
    .{ hex(0xD8A8C8), hex(0xC89C6E), hex(0xE4C28E), hex(0x582E26), hex(0xA8844A), hex(0x261B18), hex(0x6E7278), hex(0xE2AA4C) }, // 29: corki
    .{ hex(0xDDA888), hex(0x2A1A1A), hex(0x442828), hex(0x5C1E22), hex(0x8E7454), hex(0x221618), hex(0x686E78), hex(0xD89A48) }, // 30: draven
    .{ hex(0xF0C8B6), hex(0xE8C24C), hex(0xFAF09A), hex(0x3E3228), hex(0x2B5884), hex(0x1C1A20), hex(0x9C8846), hex(0xFFE266) }, // 31: ezreal
    .{ hex(0xDDA888), hex(0x32221A), hex(0x584034), hex(0x4E3224), hex(0x7A5E42), hex(0x241B18), hex(0x585C62), hex(0xD48A42) }, // 32: graves
    .{ hex(0xEAD4CF), hex(0xE6E0D6), hex(0xA82436), hex(0x88202E), hex(0xEAE4D8), hex(0x1E1B24), hex(0xC8A85C), hex(0xE24A6E) }, // 33: jhin
    .{ hex(0xEAD4CF), hex(0x2EC4F2), hex(0x62E2FF), hex(0x2D2234), hex(0xB82868), hex(0x1B1822), hex(0x56606C), hex(0xFF4292) }, // 34: jinx
    .{ hex(0xF0C8B6), hex(0x261B38), hex(0x8E48D8), hex(0x2D1C4A), hex(0x7E38C8), hex(0x181228), hex(0x52347E), hex(0xD458FF) }, // 35: kaisa
    .{ hex(0x8FA89C), hex(0x1A2C2A), hex(0x38D4B2), hex(0x1A2E2E), hex(0x2C5450), hex(0x0E181A), hex(0x3E6460), hex(0x32E8BA) }, // 36: kalista
    .{ hex(0x6B4432), hex(0x201E24), hex(0x485060), hex(0xEAE8E0), hex(0x363A46), hex(0x181A22), hex(0x7A8496), hex(0xF2D464) }, // 37: lucian
    .{ hex(0xF0C8B6), hex(0xC82E28), hex(0xF05E3E), hex(0x2E2232), hex(0xD8D0C4), hex(0x1B1620), hex(0x8E7444), hex(0xF29C38) }, // 38: missfortune
    .{ hex(0xBA825E), hex(0x1E1A26), hex(0x3262A8), hex(0x284C82), hex(0xD8B464), hex(0x182640), hex(0x4874A8), hex(0x58C8FA) }, // 39: nilah
    .{ hex(0xF0C8B6), hex(0x382628), hex(0x644246), hex(0x2C385E), hex(0x8C744A), hex(0x1C2234), hex(0x5E6A82), hex(0xE2B854) }, // 40: quinn
    .{ hex(0xBA825E), hex(0x241C1E), hex(0x48322E), hex(0x5E282A), hex(0xD8B45E), hex(0x241A1C), hex(0xA88844), hex(0xF2CA5E) }, // 41: sivir
    .{ hex(0x9E2B2B), hex(0xC85428), hex(0xF4B448), hex(0x8C2A24), hex(0xE89C42), hex(0x361614), hex(0xB87E38), hex(0xFFE068) }, // 42: smolder
    .{ hex(0x7692C8), hex(0xE8ECEE), hex(0xB8CCE0), hex(0x3A2E44), hex(0xC8783A), hex(0x1E1A28), hex(0x626A76), hex(0xF28A38) }, // 43: tristana
    .{ hex(0x8FA89C), hex(0x4A4236), hex(0x6E6454), hex(0x3E4C2C), hex(0x7A9848), hex(0x20261A), hex(0x5C6450), hex(0x7CE642) }, // 44: twitch
    .{ hex(0x9B7EC4), hex(0xDCE2EE), hex(0xA8327E), hex(0x4A1A3C), hex(0x9C347C), hex(0x1C1222), hex(0x5E4468), hex(0xEC4EA4) }, // 45: varus
    .{ hex(0xF0C8B6), hex(0x1D1A26), hex(0x3A2438), hex(0x262836), hex(0x6E1E2A), hex(0x15141C), hex(0x586476), hex(0xC8D8EC) }, // 46: vayne
    .{ hex(0xF0C8B6), hex(0x942454), hex(0xDF5E94), hex(0x461A36), hex(0xB83268), hex(0x20121E), hex(0x5C3852), hex(0xEE58A6) }, // 47: xayah
    .{ hex(0xDDA888), hex(0x28A878), hex(0xB4F254), hex(0x34463C), hex(0xD8E848), hex(0x1C2622), hex(0x627066), hex(0xB8F83C) }, // 48: zeri
    .{ hex(0xF0C8B6), hex(0x1C2026), hex(0x38584C), hex(0x20483A), hex(0xB88C48), hex(0x14221E), hex(0x5A6662), hex(0x48D88A) }, // 49: akali
    .{ hex(0xBA825E), hex(0x241B18), hex(0x42302A), hex(0x243E46), hex(0xD8B058), hex(0x1A2428), hex(0xB49048), hex(0x48E8C8) }, // 50: akshan
    .{ hex(0xEAD4CF), hex(0xDCE6F4), hex(0x98BCE6), hex(0x2A2E44), hex(0xC8D4E8), hex(0x1A1E2E), hex(0x7A8CA8), hex(0x9CE0FF) }, // 51: diana
    .{ hex(0x6B4432), hex(0xDCE2E6), hex(0x8CE8F8), hex(0x363A48), hex(0xA83E3A), hex(0x1A1C24), hex(0x62707E), hex(0x54ECFF) }, // 52: ekko
    .{ hex(0x9B7EC4), hex(0xE8D8EE), hex(0xD648A4), hex(0x22162C), hex(0x8E246E), hex(0x130D1A), hex(0x482E58), hex(0xFF42AE) }, // 53: evelynn
    .{ hex(0x6AA2D6), hex(0x3894C4), hex(0x6CE0F4), hex(0x266288), hex(0xD4B254), hex(0x1A3E58), hex(0xC8A24A), hex(0x54D8FF) }, // 54: fizz
    .{ hex(0xF0C8B6), hex(0xA8222A), hex(0xE24448), hex(0x26222B), hex(0x5A2028), hex(0x16141A), hex(0x646C7C), hex(0xE83C44) }, // 55: katarina
    .{ hex(0x4A2E66), hex(0x382058), hex(0x7A44C8), hex(0x4A2678), hex(0x8C38D8), hex(0x1D112E), hex(0x5A3A7E), hex(0xD248FF) }, // 56: khazix
    .{ hex(0xF0C8B6), hex(0x2A1A26), hex(0x6A2648), hex(0x3C1E38), hex(0xD4B25C), hex(0x1B1120), hex(0xB89444), hex(0xE2A83C) }, // 57: leblanc
    .{ hex(0x9E2B2B), hex(0x58161E), hex(0xC82838), hex(0x4A141A), hex(0x9C202E), hex(0x1E0A0E), hex(0x584448), hex(0xF23856) }, // 58: naafiri
    .{ hex(0x8FA89C), hex(0x1D2828), hex(0x38C89E), hex(0x203434), hex(0x785638), hex(0x141E20), hex(0x4C5C5E), hex(0x2EE2B4) }, // 59: pyke
    .{ hex(0xBA825E), hex(0xDCE0E8), hex(0x98E2CC), hex(0x34464C), hex(0xEAE4D8), hex(0x1C262B), hex(0xD8B458), hex(0x4CE298) }, // 60: qiyana
    .{ hex(0xBA825E), hex(0xC8B8A2), hex(0x7E684E), hex(0x3E2E26), hex(0x8A322C), hex(0x221A18), hex(0x5C544E), hex(0xE29848) }, // 61: rengar
    .{ hex(0xEAD4CF), hex(0x7E1C2A), hex(0x382048), hex(0x6A1A26), hex(0x2B2040), hex(0x181222), hex(0x686E7C), hex(0xF29E38) }, // 62: shaco
    .{ hex(0xF0C8B6), hex(0x282028), hex(0x483848), hex(0x2B2E40), hex(0x6A4E38), hex(0x1A1C28), hex(0x7A8496), hex(0xD83E48) }, // 63: talon
    .{ hex(0xEAD4CF), hex(0x1E1E28), hex(0xD8384A), hex(0x242A3A), hex(0xD8DCE4), hex(0x141620), hex(0x545C6C), hex(0xE83C4C) }, // 64: yone
    .{ hex(0x96C4DF), hex(0xDCEEFB), hex(0x72C8FF), hex(0x3878C0), hex(0x9AD8FC), hex(0x1E3A64), hex(0x7AB4E6), hex(0x8CE6FF) }, // 65: anivia
    .{ hex(0xF0C8B6), hex(0x8C2034), hex(0xE24C58), hex(0x782042), hex(0xB83258), hex(0x281420), hex(0x6A4458), hex(0xFF7224) }, // 66: annie
    .{ hex(0xF0C8B6), hex(0xE67844), hex(0xF4B478), hex(0x2A3248), hex(0x68A8B8), hex(0x1A1E2E), hex(0x5A687C), hex(0xA882F6) }, // 67: aurora
    .{ hex(0x9E2B2B), hex(0xFF7A1A), hex(0xFFE258), hex(0x2C1814), hex(0x682418), hex(0x1A0E0C), hex(0x3E2620), hex(0xFF5A18) }, // 68: brand
    .{ hex(0xEAD4CF), hex(0x2A3C30), hex(0x4E8E52), hex(0x28563A), hex(0xC8A24A), hex(0x162E22), hex(0xB89242), hex(0x6BE048) }, // 69: cassiopeia
    .{ hex(0xD8A8C8), hex(0xE29E3E), hex(0xF8D474), hex(0x3A2E2A), hex(0x6E5648), hex(0x221A18), hex(0x7A7E84), hex(0x64D4FA) }, // 70: heimerdinger
    .{ hex(0x7692C8), hex(0x482E62), hex(0x7850A8), hex(0x482C6A), hex(0x8A64B8), hex(0x221434), hex(0x5E4C78), hex(0x8CE2FF) }, // 71: kennen
    .{ hex(0x96C4DF), hex(0x1C2840), hex(0x58B4EE), hex(0x1C2A46), hex(0x427EB8), hex(0x10182C), hex(0x5492C8), hex(0x62D8FF) }, // 72: lissandra
    .{ hex(0xF0C8B6), hex(0xF0C850), hex(0xFFF098), hex(0xEAE6DE), hex(0x32589C), hex(0x1E2E52), hex(0xD8B458), hex(0xFFE678) }, // 73: lux
    .{ hex(0x9B7EC4), hex(0x2E1A4A), hex(0x7A38C4), hex(0x3A1E5E), hex(0x8838B8), hex(0x1A0E2E), hex(0x9E7C44), hex(0xB848FF) }, // 74: malzahar
    .{ hex(0x9B7EC4), hex(0x7C48B8), hex(0x38D4B4), hex(0x4C327A), hex(0x38A89C), hex(0x221A3C), hex(0x625088), hex(0xE858C8) }, // 75: neeko
    .{ hex(0x6AA2D6), hex(0xDCE0E8), hex(0x9CB8D4), hex(0x283656), hex(0x785638), hex(0x161E30), hex(0x586A88), hex(0x56C2FF) }, // 76: ryze
    .{ hex(0xEAD4CF), hex(0xDCE2EE), hex(0x8C52D8), hex(0x2A1A44), hex(0x582888), hex(0x140C22), hex(0x5A3A7A), hex(0xA858FF) }, // 77: syndra
    .{ hex(0xBA825E), hex(0x34241C), hex(0x583C2E), hex(0x6E3824), hex(0xC8944C), hex(0x281A14), hex(0x7A5E42), hex(0xE8A64C) }, // 78: taliyah
    .{ hex(0xD8A8C8), hex(0xA86E3C), hex(0xD49C5C), hex(0x385C34), hex(0x8C6E42), hex(0x223420), hex(0x6A6454), hex(0x8EE24E) }, // 79: teemo
    .{ hex(0xDDA888), hex(0x2C201C), hex(0x4A3832), hex(0x342A3A), hex(0x9C7C46), hex(0x1A1620), hex(0x7A6648), hex(0xF2B84A) }, // 80: twisted_fate
    .{ hex(0x4A2E66), hex(0x1C1428), hex(0x5A2C98), hex(0x242854), hex(0x6A349E), hex(0x12142A), hex(0x8E7442), hex(0xB858FF) }, // 81: veigar
    .{ hex(0x4A2E66), hex(0x482274), hex(0xD848E8), hex(0x341A54), hex(0x5E2C8E), hex(0x1B0D2E), hex(0x583E78), hex(0xEC48FF) }, // 82: velkoz
    .{ hex(0x7692C8), hex(0xDCE4EE), hex(0x5A74A8), hex(0x1E1C28), hex(0x3A3854), hex(0x12101A), hex(0x4E5066), hex(0x7858E8) }, // 83: vex
    .{ hex(0xDDA888), hex(0x3A2E2A), hex(0x5C4C46), hex(0x3C1C22), hex(0x8C744C), hex(0x1A1822), hex(0x646E7E), hex(0xF2B83E) }, // 84: viktor
    .{ hex(0xEAD4CF), hex(0xE6E4E8), hex(0xB82834), hex(0x5E141C), hex(0x262028), hex(0x180C10), hex(0x6A2A34), hex(0xD8242E) }, // 85: vladimir
    .{ hex(0x6AA2D6), hex(0x46B8FA), hex(0xA8EAFF), hex(0x2A364C), hex(0x587498), hex(0x182030), hex(0x627894), hex(0x64D8FF) }, // 86: xerath
    .{ hex(0xD8A8C8), hex(0xC86832), hex(0xF2A848), hex(0x382824), hex(0x7A4834), hex(0x1E1614), hex(0x666A72), hex(0xFF7A22) }, // 87: ziggs
    .{ hex(0xF0C8B6), hex(0xE27848), hex(0x74C8FA), hex(0x382A58), hex(0xE262A8), hex(0x1E1832), hex(0x8A64A8), hex(0xF8B84E) }, // 88: zoe
    .{ hex(0x52B85A), hex(0xB82E58), hex(0xE8628E), hex(0x36522E), hex(0x7A2444), hex(0x1B2818), hex(0x4E6840), hex(0xEC4E8E) }, // 89: zyra
    .{ hex(0xEAD4CF), hex(0xE2E6EC), hex(0x9AA2AE), hex(0x321418), hex(0x201E28), hex(0x140C10), hex(0x545A66), hex(0xD42838) }, // 90: swain
    .{ hex(0x7692C8), hex(0x3C5E8C), hex(0x628EC8), hex(0x52463A), hex(0xA86432), hex(0x26201C), hex(0x68727E), hex(0xF27E24) }, // 91: rumble
    .{ hex(0xBA825E), hex(0x4A3224), hex(0x78523A), hex(0x36241E), hex(0x6E4C38), hex(0x1C1410), hex(0x4E5258), hex(0xE8303E) }, // 92: fiddlesticks
    .{ hex(0x52B85A), hex(0x5E9A48), hex(0x98D268), hex(0x4E3E2C), hex(0x6CA452), hex(0x2A2218), hex(0x62503C), hex(0x82E458) }, // 93: ivern
    .{ hex(0xE2C17C), hex(0xE8D8B8), hex(0xFAF0D4), hex(0x4E342C), hex(0xC89E4C), hex(0x261A18), hex(0x9C7E44), hex(0xFCE078) }, // 94: bard
    .{ hex(0x9B7EC4), hex(0x221E36), hex(0x4A3C72), hex(0x342A54), hex(0x8A6C3E), hex(0x1A142C), hex(0x585E72), hex(0xE0AE4C) }, // 95: alistar
    .{ hex(0xE2C17C), hex(0xC88A24), hex(0xF0B848), hex(0xB87E22), hex(0x4A5464), hex(0x2A2624), hex(0xD49A2E), hex(0x7CD8FC) }, // 96: blitzcrank
    .{ hex(0xF0C8B6), hex(0xEDF4FA), hex(0x9CE0FA), hex(0xDCE8F4), hex(0x8AC8EE), hex(0x26425C), hex(0xC8B268), hex(0x82ECFF) }, // 97: janna
    .{ hex(0xBA825E), hex(0x241C24), hex(0x4A3444), hex(0x2C5446), hex(0xD8AE52), hex(0x1A2E28), hex(0xC49844), hex(0x3CE8BE) }, // 98: karma
    .{ hex(0xF0C8B6), hex(0x9C3E24), hex(0xD87236), hex(0x7A2422), hex(0xD8A844), hex(0x2C1818), hex(0xCFA042), hex(0xFFE266) }, // 99: leona
    .{ hex(0xD8A8C8), hex(0x9A42C8), hex(0xD678F8), hex(0x46225E), hex(0x9850C8), hex(0x22122E), hex(0x745892), hex(0xE272FF) }, // 100: lulu
    .{ hex(0xBA825E), hex(0x3C221A), hex(0x623A2A), hex(0x523828), hex(0xE89C44), hex(0x261B14), hex(0x8A6438), hex(0xFFD25E) }, // 101: milio
    .{ hex(0xEAD4CF), hex(0xDCE0EC), hex(0x8A56C8), hex(0x2A1642), hex(0x4C2476), hex(0x160C22), hex(0x5C4878), hex(0xB848FF) }, // 102: morgana
    .{ hex(0x5CC8C4), hex(0x3894A2), hex(0x6EE0DC), hex(0x1A4E64), hex(0x48A2B8), hex(0x102E3C), hex(0x4C8C9E), hex(0x58ECFF) }, // 103: nami
    .{ hex(0xB8C2CC), hex(0x3E4644), hex(0x68726E), hex(0x34423C), hex(0x526458), hex(0x1C2220), hex(0x4E5A54), hex(0x36D8AC) }, // 104: nautilus
    .{ hex(0xF0C8B6), hex(0xD88C34), hex(0xF6D262), hex(0x7A2424), hex(0xE2B248), hex(0x261414), hex(0xC8943C), hex(0xFFE266) }, // 105: rakan
    .{ hex(0xBA825E), hex(0x9C6828), hex(0xD4A246), hex(0x322C34), hex(0x645C68), hex(0x1C1A20), hex(0x78747E), hex(0xE8B84E) }, // 106: rell
    .{ hex(0x6B4432), hex(0xDCE2E6), hex(0xB84E78), hex(0x261A2E), hex(0x7C224A), hex(0x160E1C), hex(0x8A7448), hex(0xEC3E82) }, // 107: renata
    .{ hex(0x6B4432), hex(0x1E2228), hex(0x489A8E), hex(0xEAE6DC), hex(0x2E4442), hex(0x161A20), hex(0x5C6E6C), hex(0x3EE8BA) }, // 108: senna
    .{ hex(0xF0C8B6), hex(0xEC78B8), hex(0x9CE0FC), hex(0xDCE8F4), hex(0x8C58D8), hex(0x222642), hex(0xC8A86E), hex(0xFF6EC8) }, // 109: seraphine
    .{ hex(0xF0C8B6), hex(0x3894C4), hex(0x74E0FA), hex(0x28345C), hex(0xD8B454), hex(0x181E38), hex(0xC49C42), hex(0x52B8FF) }, // 110: sona
    .{ hex(0x9B7EC4), hex(0xDCE0EC), hex(0x98A8E2), hex(0x4A2E66), hex(0xE2C878), hex(0x241634), hex(0xB8984C), hex(0x8EE864) }, // 111: soraka
    .{ hex(0x8FA89C), hex(0x2A3834), hex(0x48625A), hex(0x2C2624), hex(0x6A3A38), hex(0x161A1A), hex(0x4A4C4E), hex(0x3AD4A8) }, // 112: tahm_kench
    .{ hex(0xF0C8B6), hex(0x3C2A24), hex(0x5C4238), hex(0x384E8A), hex(0xA8D4FA), hex(0x1C2646), hex(0x7A8EA8), hex(0x62D8FF) }, // 113: taric
    .{ hex(0x8FA89C), hex(0x22C894), hex(0x68FCE0), hex(0x162422), hex(0x284842), hex(0x0E1616), hex(0x384846), hex(0x28F2B8) }, // 114: thresh
    .{ hex(0x6AA2D6), hex(0x4868B8), hex(0x82A8EE), hex(0x3C3464), hex(0xE2C45E), hex(0x221E3A), hex(0xC8A248), hex(0xF2D45E) }, // 115: yuumi
    .{ hex(0xF0C8B6), hex(0xDCE4EE), hex(0xA8C0DA), hex(0x2B4878), hex(0xD4A84E), hex(0x182844), hex(0xB89042), hex(0x64C8FA) }, // 116: zilean
    .{ hex(0x8FA89C), hex(0x8EB898), hex(0xA8D4B2), hex(0x688870), hex(0x466452), hex(0x2C3E34), hex(0x587464), hex(0xF2BA4E) }, // 117: amumu
    .{ hex(0xB8C2CC), hex(0xDCE0D6), hex(0xC8A448), hex(0xD8D4C6), hex(0xC8A246), hex(0x6A6860), hex(0xD4AC4E), hex(0xFFE67C) }, // 118: galio
    .{ hex(0xBA825E), hex(0x3C6E38), hex(0x62B854), hex(0x483828), hex(0x528E44), hex(0x281E16), hex(0x584634), hex(0x46E29C) }, // 119: maokai
    .{ hex(0xEAD4CF), hex(0xDCEEFB), hex(0x9CD8FA), hex(0xE6EEF8), hex(0x4C7EB8), hex(0x223856), hex(0x6E8AA8), hex(0x64DCFF) }, // 120: nunu
    .{ hex(0x9E2B2B), hex(0x7A241E), hex(0xE26A28), hex(0x4E221E), hex(0x8A3C26), hex(0x261414), hex(0x5E5250), hex(0xFF7A22) }, // 121: ornn
    .{ hex(0xE2C17C), hex(0x7A6228), hex(0xB8943A), hex(0x7A5424), hex(0xA88238), hex(0x382814), hex(0x8C6E32), hex(0xFF8C24) }, // 122: rammus
    .{ hex(0xEAD4CF), hex(0xD8E2EE), hex(0x82CCF4), hex(0x283C5C), hex(0x5482B4), hex(0x182438), hex(0x5C7898), hex(0x66D8FF) }, // 123: sejuani
    .{ hex(0xDDA888), hex(0x242A3E), hex(0x4462A2), hex(0x26345C), hex(0x4A629A), hex(0x161C34), hex(0x5E6C84), hex(0x7888FA) }, // 124: shen
    .{ hex(0x8FA89C), hex(0x2E282A), hex(0x4E4246), hex(0x3A181A), hex(0x544C4E), hex(0x1A1618), hex(0x585E64), hex(0xDC2828) }, // 125: sion
    .{ hex(0xB8C2CC), hex(0x3C4654), hex(0x6C829C), hex(0x3E4652), hex(0x786246), hex(0x22262E), hex(0x5A687A), hex(0xE29248) }, // 126: skarner
    .{ hex(0x52B85A), hex(0x48D858), hex(0x8AF47C), hex(0x32B844), hex(0x58DE62), hex(0x1E6C2A), hex(0x4CC854), hex(0x78FC68) }, // 127: zac
    .{ hex(0x9B7EC4), hex(0x262038), hex(0x5A4482), hex(0xDCDCE4), hex(0x5E3888), hex(0x282432), hex(0x6E7482), hex(0x50E87C) }, // 128: drmundo
    .{ hex(0xF0C8B6), hex(0x382820), hex(0x584034), hex(0x264488), hex(0xDCE0E8), hex(0x1A2848), hex(0x6E7C94), hex(0xE8BA4E) }, // 129: garen
    .{ hex(0xDDA888), hex(0xD25224), hex(0xEE823E), hex(0x4E3224), hex(0x78563A), hex(0x261A14), hex(0x5C544E), hex(0xE29242) }, // 130: gragas
    .{ hex(0xEAD4CF), hex(0x44A2EC), hex(0x82D8FC), hex(0x222A48), hex(0xDCE8F4), hex(0x141828), hex(0x6494C8), hex(0x4EE0FF) }, // 131: gwen
    .{ hex(0xBA825E), hex(0x262426), hex(0x42685E), hex(0x2A3832), hex(0xB88C46), hex(0x1A201E), hex(0x8E7442), hex(0x32E8BA) }, // 132: illaoi
    .{ hex(0xF0C8B6), hex(0x261E1E), hex(0x463834), hex(0x3A3428), hex(0xC89C3C), hex(0x1C1814), hex(0xC49C42), hex(0xF2D45E) }, // 133: jarvan
    .{ hex(0x9B7EC4), hex(0x523482), hex(0x8A56C8), hex(0x4E2C7A), hex(0x8E683E), hex(0x241638), hex(0x685E74), hex(0xF29A2E) }, // 134: jax
    .{ hex(0xF0C8B6), hex(0xF2E8D0), hex(0xFFE688), hex(0xDCE2EE), hex(0xC89E44), hex(0x26283E), hex(0xD4AE52), hex(0xFFE668) }, // 135: kayle
    .{ hex(0xD8A8C8), hex(0xC8A26C), hex(0xEAD29C), hex(0x5C2224), hex(0x8E7454), hex(0x281618), hex(0x686A70), hex(0xF2A23C) }, // 136: kled
    .{ hex(0x6B4432), hex(0x26242E), hex(0xB89444), hex(0x2C283C), hex(0xC89E46), hex(0x181622), hex(0xB48E3E), hex(0x9C68EC) }, // 137: nasus
    .{ hex(0xDDA888), hex(0xD8682A), hex(0xF49A48), hex(0x36445C), hex(0x7A5E42), hex(0x1C222E), hex(0x6C7A8E), hex(0xF2843C) }, // 138: olaf
    .{ hex(0xDDA888), hex(0x882428), hex(0xE85838), hex(0x383238), hex(0x8C2426), hex(0x1E1A1E), hex(0xC89C44), hex(0xFF8C32) }, // 139: pantheon
    .{ hex(0xBA825E), hex(0x3C4C38), hex(0x627858), hex(0x4E3828), hex(0xB88E42), hex(0x241C16), hex(0x9C7838), hex(0xE23838) }, // 140: renekton
    .{ hex(0x8FA89C), hex(0x42384E), hex(0x6A547C), hex(0x34463C), hex(0x688E48), hex(0x1C241E), hex(0x5C646E), hex(0x8C3CE8) }, // 141: singed
    .{ hex(0x6AA2D6), hex(0xA8322C), hex(0xD85244), hex(0x2C3A4E), hex(0x5E7A98), hex(0x18202C), hex(0x587CA0), hex(0x64DCFF) }, // 142: trundle
    .{ hex(0xDDA888), hex(0x241E20), hex(0x443638), hex(0x3A2424), hex(0x6E322C), hex(0x1C1414), hex(0x626A74), hex(0xF27A2C) }, // 143: tryndamere
    .{ hex(0x4A2E66), hex(0x3A2464), hex(0x9C54F2), hex(0x2C1A4E), hex(0x7838B8), hex(0x160C2A), hex(0x5A3A82), hex(0xC858FF) }, // 144: belveth
    .{ hex(0xEAD4CF), hex(0xE2DCE6), hex(0xD84878), hex(0x361622), hex(0x7A243C), hex(0x1A0C12), hex(0x5A4852), hex(0xE22258) }, // 145: briar
    .{ hex(0x8FA89C), hex(0x26484E), hex(0x48D8BE), hex(0x1C2E32), hex(0x346266), hex(0x101C20), hex(0x466468), hex(0x38ECE0) }, // 146: hecarim
    .{ hex(0xDDA888), hex(0x1C1E28), hex(0x3858A8), hex(0x2A2634), hex(0x6E2034), hex(0x14121C), hex(0x4A4656), hex(0xD82848) }, // 147: kayn
    .{ hex(0xEAD4CF), hex(0xDCE6EE), hex(0x6CA8D4), hex(0x262C3C), hex(0x586C94), hex(0x161A26), hex(0x7488A4), hex(0x5CE2D2) }, // 148: kindred
    .{ hex(0xDDA888), hex(0x2A1C1A), hex(0x4A2E26), hex(0x362C28), hex(0x8E2A2A), hex(0x1E1A18), hex(0x584E44), hex(0xE88238) }, // 149: leesin
    .{ hex(0xF0C8B6), hex(0x262824), hex(0x485838), hex(0x483828), hex(0xC89C44), hex(0x1E201A), hex(0x788254), hex(0x62E862) }, // 150: masteryi
    .{ hex(0x4A2E66), hex(0x181C2E), hex(0x4678D8), hex(0x181C2C), hex(0x3A2254), hex(0x0E101C), hex(0x485A82), hex(0x4CA2FA) }, // 151: nocturne
    .{ hex(0x4A2E66), hex(0x2E2052), hex(0x7844C4), hex(0x382864), hex(0x5C3A9C), hex(0x1A1230), hex(0x4C547E), hex(0x9C54FA) }, // 152: reksai
    .{ hex(0x9B7EC4), hex(0x8A2024), hex(0xE25428), hex(0x521822), hex(0xB83C28), hex(0x220E14), hex(0x7E4838), hex(0xFF7A22) }, // 153: shyvana
    .{ hex(0xDDA888), hex(0x3A241E), hex(0x624436), hex(0x38445C), hex(0x6E5840), hex(0x1E1A18), hex(0x5C544C), hex(0x54B8F2) }, // 154: udyr
    .{ hex(0x8FA89C), hex(0x34462A), hex(0x689C3C), hex(0x3C4634), hex(0x6E7858), hex(0x1C2018), hex(0x5A6254), hex(0xB8EE3C) }, // 155: urgot
    .{ hex(0xF0C8B6), hex(0xD84C78), hex(0xF482A4), hex(0x2E2A3C), hex(0x8E384C), hex(0x1A1824), hex(0x6A646E), hex(0xE8923C) }, // 156: vi
    .{ hex(0x8FA89C), hex(0x3A4652), hex(0x687E90), hex(0x38443C), hex(0x7A2828), hex(0x1C2224), hex(0x586258), hex(0x48EE74) }, // 157: warwick
    .{ hex(0xDDA888), hex(0x7E3E20), hex(0xC86C34), hex(0x6E2020), hex(0xC89844), hex(0x241614), hex(0xA8823C), hex(0xF2B848) }, // 158: wukong
    .{ hex(0x8FA89C), hex(0x242A30), hex(0x489A8E), hex(0x222A32), hex(0x465864), hex(0x14181E), hex(0x525E66), hex(0x3AE6C8) }, // 159: yorick
};
};
pub fn heroModelPal(idx: usize) ModelPal {
    return hero_model_pals[if (idx < hero_model_pals.len) idx else 0];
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
// Highland sanctuary court: cool moonlit bluestone, darker than roads so heroes and structures pop.
pub const court_lo = hex(0x1E262C);
pub const court_mid = hex(0x313B42);
pub const court_hi = hex(0x47525A);
pub const court_trim = hex(0x69747A);
pub const court_gold = hex(0x7B6845);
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
    pub const flame = hex(0xFF6224);
    pub const ice = hex(0x68DBFF);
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
    pub const azure = hex(0x2D8CFF);
    pub const royal_blue = hex(0x2B5CE6);
    pub const sky = hex(0x7DD3FC);
    pub const frost = hex(0xA8ECFF);
    pub const teal = hex(0x18B8A8);
    pub const jade = hex(0x34D399);
    pub const emerald = hex(0x22C55E);
    pub const lime = hex(0xA3E635);
    pub const sunlight = hex(0xFFE680);
    pub const amber = hex(0xF59E0B);
    pub const orange_fire = hex(0xFF7B1A);
    pub const crimson = hex(0xE11D48);
    pub const dark_red = hex(0x8F1822);
    pub const sakura = hex(0xFF8EC4);
    pub const hot_pink = hex(0xFF2E93);
    pub const amethyst = hex(0xA855F7);
    pub const indigo = hex(0x4F46E5);
    pub const void_purple = hex(0x6D28D9);
    pub const bronze = hex(0xC68B45);
    pub const silver = hex(0xCBD5E1);
    pub const ivory = hex(0xF2EDE0);
    pub const sea_blue = hex(0x0E7490);
    pub const coral = hex(0xFF6B57);
};
