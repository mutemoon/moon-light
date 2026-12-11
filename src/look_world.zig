const std = @import("std");
const look = @import("look.zig");
const App = @import("app.zig").App;
const Sheet = look.Sheet;

const Shot = struct {
    tag: []const u8,
    x: f32,
    y: f32,
    z: f32,
    pitch: f32 = 0.98,
    yaw: f32 = 0.0,
};

pub fn run(a: *App, topic: []const u8) !void {
    const sub = if (std.mem.startsWith(u8, topic, "atlas:")) topic["atlas:".len..] else "all";
    const eq = std.mem.eql;

    a.hide_ui = true;
    try look.matchFog(a, .warden, 1, null, false);
    a.cam.locked = false;

    if (eq(u8, sub, "all")) {
        try overviewSheet(a);
        try wallSouthSheet(a);
        try wallNorthSheet(a);
        try wallWestSheet(a);
        try wallEastSheet(a);
        try basesSheet(a);
        try jungleSheet(a);
        try riverSheet(a);
        try lanesSheet(a);
        return;
    }
    if (eq(u8, sub, "overview")) return overviewSheet(a);
    if (eq(u8, sub, "walls")) {
        try wallSouthSheet(a);
        try wallNorthSheet(a);
        try wallWestSheet(a);
        try wallEastSheet(a);
        return;
    }
    if (eq(u8, sub, "wall-south")) return wallSouthSheet(a);
    if (eq(u8, sub, "wall-north")) return wallNorthSheet(a);
    if (eq(u8, sub, "wall-west")) return wallWestSheet(a);
    if (eq(u8, sub, "wall-east")) return wallEastSheet(a);
    if (eq(u8, sub, "bases")) return basesSheet(a);
    if (eq(u8, sub, "jungle")) return jungleSheet(a);
    if (eq(u8, sub, "river")) return riverSheet(a);
    if (eq(u8, sub, "lanes")) return lanesSheet(a);
    return error.UnknownTopic;
}

fn shootGrid(a: *App, out_name: []const u8, cols: u32, tw: u32, th: u32, shots: []const Shot) !void {
    var s: Sheet = .{ .app = a, .cols = cols, .tw = tw, .th = th };
    var label_buf: [64]u8 = undefined;
    for (shots) |sh| {
        a.cam.locked = false;
        a.cam.lift = 0;
        a.cam.roll = 0;
        a.cam.fov = 0.72;
        a.cam.pitch = sh.pitch;
        a.cam.yaw = sh.yaw;
        a.cam.at = .{ .x = sh.x * 100.0, .y = sh.y * 100.0 };
        a.cam.zoom = sh.z;
        try s.add(sh.tag);
        const banner = std.fmt.bufPrint(&label_buf, "{s} ({d:.0},{d:.0})", .{ sh.tag, sh.x, sh.y }) catch sh.tag;
        stampLabel(s.tiles.items[s.tiles.items.len - 1], tw, th, banner);
    }
    try s.finish(out_name);
}

fn overviewSheet(a: *App) !void {
    const shots = [_]Shot{
        .{ .tag = "OV1 DIORAMA", .x = 74, .y = 70, .z = 172, .pitch = 0.96 },
        .{ .tag = "OV2 TOPDOWN", .x = 74, .y = 72, .z = 212, .pitch = 1.46 },
    };
    try shootGrid(a, "atlas_overview", 2, 1280, 720, &shots);
}

fn wallSouthSheet(a: *App) !void {
    const shots = [_]Shot{
        .{ .tag = "S1 SW-CLOISTER", .x = 10, .y = 6, .z = 23 },
        .{ .tag = "S2 BLUE-SOUTH", .x = 28, .y = 5, .z = 23 },
        .{ .tag = "S3 S-BASTION", .x = 46, .y = 4, .z = 23 },
        .{ .tag = "S4 BOT-W WALL", .x = 64, .y = 6, .z = 23 },
        .{ .tag = "S5 S-PIPE GAP", .x = 82, .y = 6, .z = 23 },
        .{ .tag = "S6 BOT-E WALL", .x = 100, .y = 7, .z = 23 },
        .{ .tag = "S7 SE-V BREACH", .x = 118, .y = 8, .z = 23 },
        .{ .tag = "S8 SE-OVERPASS", .x = 136, .y = 13, .z = 23 },
    };
    try shootGrid(a, "atlas_walls_south", 4, 640, 360, &shots);
}

fn wallNorthSheet(a: *App) !void {
    const shots = [_]Shot{
        .{ .tag = "N1 NW-OVERPASS", .x = 12, .y = 135, .z = 23 },
        .{ .tag = "N2 NW-V BREACH", .x = 30, .y = 139, .z = 23 },
        .{ .tag = "N3 TOP-W WALL", .x = 48, .y = 141, .z = 23 },
        .{ .tag = "N4 N-PIPE GAP", .x = 66, .y = 142, .z = 23 },
        .{ .tag = "N5 TOP-E WALL", .x = 84, .y = 142, .z = 23 },
        .{ .tag = "N6 N-BASTION", .x = 102, .y = 144, .z = 23 },
        .{ .tag = "N7 RED-NORTH", .x = 120, .y = 143, .z = 23 },
        .{ .tag = "N8 RED-CITADEL", .x = 138, .y = 140, .z = 23 },
    };
    try shootGrid(a, "atlas_walls_north", 4, 640, 360, &shots);
}

fn wallWestSheet(a: *App) !void {
    const shots = [_]Shot{
        .{ .tag = "W1 SW-CLOISTER", .x = 7, .y = 10, .z = 26 },
        .{ .tag = "W2 BLUE-WEST", .x = 5, .y = 28, .z = 26 },
        .{ .tag = "W3 W-BASTION", .x = 3, .y = 46, .z = 26 },
        .{ .tag = "W4 CULVERT-S", .x = 5, .y = 64, .z = 26 },
        .{ .tag = "W5 CULVERT-N", .x = 5, .y = 82, .z = 26 },
        .{ .tag = "W6 W-REBAR GAP", .x = 6, .y = 100, .z = 26 },
        .{ .tag = "W7 NW-APPROACH", .x = 8, .y = 118, .z = 26 },
        .{ .tag = "W8 NW-OVERPASS", .x = 12, .y = 136, .z = 26 },
    };
    try shootGrid(a, "atlas_walls_west", 4, 640, 360, &shots);
}

fn wallEastSheet(a: *App) !void {
    const shots = [_]Shot{
        .{ .tag = "E1 SE-OVERPASS", .x = 136, .y = 12, .z = 26 },
        .{ .tag = "E2 E-SOUTH", .x = 140, .y = 30, .z = 26 },
        .{ .tag = "E3 E-BREACH-1", .x = 142, .y = 48, .z = 26 },
        .{ .tag = "E4 E-MID WALL", .x = 142, .y = 66, .z = 26 },
        .{ .tag = "E5 E-BREACH-2", .x = 142, .y = 84, .z = 26 },
        .{ .tag = "E6 E-BASTION", .x = 145, .y = 102, .z = 26 },
        .{ .tag = "E7 RED-EAST", .x = 143, .y = 120, .z = 26 },
        .{ .tag = "E8 RED-CITADEL", .x = 140, .y = 138, .z = 26 },
    };
    try shootGrid(a, "atlas_walls_east", 4, 640, 360, &shots);
}

fn basesSheet(a: *App) !void {
    const shots = [_]Shot{
        .{ .tag = "B1 FOUNTAIN", .x = 8, .y = 8, .z = 22 },
        .{ .tag = "B2 S-WALL SEAM", .x = 24, .y = 7, .z = 22 },
        .{ .tag = "B3 W-WALL SEAM", .x = 7, .y = 24, .z = 22 },
        .{ .tag = "B4 BLUE CORE", .x = 18, .y = 18, .z = 24 },
        .{ .tag = "B5 TOP GATE", .x = 13, .y = 40, .z = 24 },
        .{ .tag = "B6 MID GATE", .x = 34, .y = 34, .z = 24 },
        .{ .tag = "B7 BOT GATE", .x = 40, .y = 13, .z = 24 },
        .{ .tag = "B8 BLUE ALL", .x = 23, .y = 23, .z = 58, .pitch = 1.15 },
        .{ .tag = "R1 CITADEL", .x = 140, .y = 140, .z = 26 },
        .{ .tag = "R2 N-WALL CUPOLA", .x = 124, .y = 141, .z = 22 },
        .{ .tag = "R3 E-WALL SEAM", .x = 141, .y = 124, .z = 22 },
        .{ .tag = "R4 RED CORE", .x = 130, .y = 130, .z = 24 },
        .{ .tag = "R5 TOP GATE", .x = 108, .y = 135, .z = 24 },
        .{ .tag = "R6 MID GATE", .x = 114, .y = 114, .z = 24 },
        .{ .tag = "R7 BOT GATE", .x = 135, .y = 108, .z = 24 },
        .{ .tag = "R8 RED ALL", .x = 125, .y = 125, .z = 58, .pitch = 1.15 },
    };
    try shootGrid(a, "atlas_bases", 4, 640, 360, &shots);
}

fn jungleSheet(a: *App) !void {
    const shots = [_]Shot{
        .{ .tag = "BT1 WOLVES", .x = 28, .y = 60, .z = 26 },
        .{ .tag = "BT2 BLUE BUFF", .x = 38, .y = 78, .z = 26 },
        .{ .tag = "BT3 GROMP", .x = 24, .y = 94, .z = 26 },
        .{ .tag = "BB1 KRUGS", .x = 60, .y = 28, .z = 26 },
        .{ .tag = "BB2 RED BUFF", .x = 78, .y = 38, .z = 26 },
        .{ .tag = "BB3 RAPTORS", .x = 67, .y = 53, .z = 26 },
        .{ .tag = "RT1 RAPTORS", .x = 81, .y = 95, .z = 26 },
        .{ .tag = "RT2 RED BUFF", .x = 70, .y = 110, .z = 26 },
        .{ .tag = "RT3 KRUGS", .x = 88, .y = 120, .z = 26 },
        .{ .tag = "RB1 WOLVES", .x = 120, .y = 88, .z = 26 },
        .{ .tag = "RB2 BLUE BUFF", .x = 110, .y = 70, .z = 26 },
        .{ .tag = "RB3 GROMP", .x = 124, .y = 54, .z = 26 },
    };
    try shootGrid(a, "atlas_jungle", 3, 720, 405, &shots);
}

fn riverSheet(a: *App) !void {
    const shots = [_]Shot{
        .{ .tag = "RV1 TOP MOUTH", .x = 33, .y = 118, .z = 24 },
        .{ .tag = "RV2 BARON PIT", .x = 49, .y = 102, .z = 26 },
        .{ .tag = "RV3 UPPER CHNL", .x = 56, .y = 90, .z = 24 },
        .{ .tag = "RV4 TOP RIVER", .x = 64, .y = 82, .z = 24 },
        .{ .tag = "RV5 MID CROSS", .x = 74, .y = 74, .z = 28 },
        .{ .tag = "RV6 BOT RIVER", .x = 84, .y = 66, .z = 24 },
        .{ .tag = "RV7 DRAGON PIT", .x = 98, .y = 46, .z = 26 },
        .{ .tag = "RV8 BOT MOUTH", .x = 115, .y = 30, .z = 24 },
    };
    try shootGrid(a, "atlas_river", 4, 640, 360, &shots);
}

fn lanesSheet(a: *App) !void {
    const shots = [_]Shot{
        .{ .tag = "TOP1 B-GATE", .x = 12, .y = 48, .z = 24 },
        .{ .tag = "TOP2 B-T2", .x = 14, .y = 72, .z = 26 },
        .{ .tag = "TOP3 B-T1", .x = 11, .y = 102, .z = 24 },
        .{ .tag = "TOP4 NW-CORN", .x = 18, .y = 130, .z = 28 },
        .{ .tag = "TOP5 R-T1", .x = 46, .y = 136, .z = 26 },
        .{ .tag = "TOP6 R-T2", .x = 84, .y = 136, .z = 26 },
        .{ .tag = "MID1 B-GATE", .x = 38, .y = 38, .z = 24 },
        .{ .tag = "MID2 B-T2", .x = 51, .y = 50, .z = 24 },
        .{ .tag = "MID3 B-T1", .x = 61, .y = 62, .z = 24 },
        .{ .tag = "MID4 RIVER", .x = 74, .y = 74, .z = 26 },
        .{ .tag = "MID5 R-T1", .x = 87, .y = 86, .z = 24 },
        .{ .tag = "MID6 R-T2", .x = 99, .y = 99, .z = 26 },
        .{ .tag = "BOT1 B-GATE", .x = 48, .y = 12, .z = 24 },
        .{ .tag = "BOT2 B-T2", .x = 72, .y = 14, .z = 26 },
        .{ .tag = "BOT3 B-T1", .x = 102, .y = 11, .z = 24 },
        .{ .tag = "BOT4 SE-CORN", .x = 130, .y = 18, .z = 28 },
        .{ .tag = "BOT5 R-T1", .x = 136, .y = 46, .z = 26 },
        .{ .tag = "BOT6 R-T2", .x = 136, .y = 84, .z = 26 },
    };
    try shootGrid(a, "atlas_lanes", 6, 540, 320, &shots);
}

fn stampLabel(rgb: []u8, tw: u32, th: u32, text: []const u8) void {
    const scale: u32 = 2;
    const cw: u32 = 6 * scale;
    const pad_x: u32 = 8;
    const pad_y: u32 = 6;
    const bw: u32 = @min(tw, pad_x * 2 + @as(u32, @intCast(text.len)) * cw);
    const bh: u32 = @min(th, pad_y * 2 + 7 * scale);
    for (0..bh) |y| for (0..bw) |x| {
        const idx = (y * tw + x) * 3;
        rgb[idx] = rgb[idx] / 4 + 8;
        rgb[idx + 1] = rgb[idx + 1] / 4 + 10;
        rgb[idx + 2] = rgb[idx + 2] / 4 + 14;
    };
    for (text, 0..) |ch, ci| {
        const g = glyph5x7(ch);
        const ox = pad_x + @as(u32, @intCast(ci)) * cw;
        for (0..7) |row| {
            const bits = g[row];
            for (0..5) |col| {
                if (((bits >> @intCast(4 - col)) & 1) == 0) continue;
                for (0..scale) |sy| for (0..scale) |sx| {
                    const px = ox + @as(u32, @intCast(col)) * scale + sx;
                    const py = pad_y + @as(u32, @intCast(row)) * scale + sy;
                    if (px < tw and py < th) {
                        const idx = (py * tw + px) * 3;
                        rgb[idx] = 242;
                        rgb[idx + 1] = 246;
                        rgb[idx + 2] = 250;
                    }
                };
            }
        }
    }
}

fn glyph5x7(raw: u8) [7]u5 {
    const c = if (raw >= 'a' and raw <= 'z') raw - 32 else raw;
    return switch (c) {
        'A' => .{ 0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001 },
        'B' => .{ 0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110 },
        'C' => .{ 0b01110, 0b10001, 0b10000, 0b10000, 0b10000, 0b10001, 0b01110 },
        'D' => .{ 0b11100, 0b10010, 0b10001, 0b10001, 0b10001, 0b10010, 0b11100 },
        'E' => .{ 0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111 },
        'F' => .{ 0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b10000 },
        'G' => .{ 0b01110, 0b10001, 0b10000, 0b10111, 0b10001, 0b10001, 0b01111 },
        'H' => .{ 0b10001, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001 },
        'I' => .{ 0b01110, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110 },
        'J' => .{ 0b00111, 0b00010, 0b00010, 0b00010, 0b10010, 0b10010, 0b01100 },
        'K' => .{ 0b10001, 0b10010, 0b10100, 0b11000, 0b10100, 0b10010, 0b10001 },
        'L' => .{ 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b11111 },
        'M' => .{ 0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001 },
        'N' => .{ 0b10001, 0b11001, 0b10101, 0b10011, 0b10001, 0b10001, 0b10001 },
        'O' => .{ 0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110 },
        'P' => .{ 0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000 },
        'Q' => .{ 0b01110, 0b10001, 0b10001, 0b10001, 0b10101, 0b10010, 0b01101 },
        'R' => .{ 0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001 },
        'S' => .{ 0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110 },
        'T' => .{ 0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100 },
        'U' => .{ 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110 },
        'V' => .{ 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01010, 0b00100 },
        'W' => .{ 0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001 },
        'X' => .{ 0b10001, 0b10001, 0b01010, 0b00100, 0b01010, 0b10001, 0b10001 },
        'Y' => .{ 0b10001, 0b10001, 0b01010, 0b00100, 0b00100, 0b00100, 0b00100 },
        'Z' => .{ 0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b10000, 0b11111 },
        '0' => .{ 0b01110, 0b10011, 0b10101, 0b10101, 0b11001, 0b10001, 0b01110 },
        '1' => .{ 0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110 },
        '2' => .{ 0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111 },
        '3' => .{ 0b11110, 0b00001, 0b00001, 0b01110, 0b00001, 0b00001, 0b11110 },
        '4' => .{ 0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010 },
        '5' => .{ 0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110 },
        '6' => .{ 0b01110, 0b10000, 0b11110, 0b10001, 0b10001, 0b10001, 0b01110 },
        '7' => .{ 0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000 },
        '8' => .{ 0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110 },
        '9' => .{ 0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100 },
        '-' => .{ 0b00000, 0b00000, 0b00000, 0b11111, 0b00000, 0b00000, 0b00000 },
        '(' => .{ 0b00010, 0b00100, 0b01000, 0b01000, 0b01000, 0b00100, 0b00010 },
        ')' => .{ 0b01000, 0b00100, 0b00010, 0b00010, 0b00010, 0b00100, 0b01000 },
        ',' => .{ 0b00000, 0b00000, 0b00000, 0b00000, 0b00100, 0b00100, 0b01000 },
        ':' => .{ 0b00000, 0b00100, 0b00100, 0b00000, 0b00100, 0b00100, 0b00000 },
        else => .{ 0, 0, 0, 0, 0, 0, 0 },
    };
}
