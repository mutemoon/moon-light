//! The sound device: 44.1 kHz stereo, pulled from `Mixer.render` on the system's thread. AudioQueue on macOS, waveOut on
//! Windows; anywhere else there is no device and the game runs silent.
const std = @import("std");
const builtin = @import("builtin");
const cues = @import("cues.zig");
const Mixer = @import("mixer.zig").Mixer;

const frames = 512;
const bytes = frames * 4;

pub const Out = switch (builtin.os.tag) {
    .macos, .ios => Mac,
    .windows => Win,
    else => None,
};

const None = struct {
    pub fn start(_: *None, _: *Mixer) !void {
        return error.NoDevice;
    }
    pub fn stop(_: *None) void {}
};

const Mac = struct {
    queue: ?*anyopaque = null,

    const Format = extern struct { rate: f64, id: u32, flags: u32, packet: u32, per_packet: u32, frame: u32, channels: u32, bits: u32, reserved: u32 = 0 };
    const Buffer = extern struct { capacity: u32, data: [*]align(2) u8, size: u32 };
    const Callback = *const fn (?*anyopaque, ?*anyopaque, *Buffer) callconv(.c) void;
    extern "c" fn AudioQueueNewOutput(*const Format, Callback, ?*anyopaque, ?*anyopaque, ?*anyopaque, u32, *?*anyopaque) i32;
    extern "c" fn AudioQueueAllocateBuffer(?*anyopaque, u32, *?*Buffer) i32;
    extern "c" fn AudioQueueEnqueueBuffer(?*anyopaque, *Buffer, u32, ?*anyopaque) i32;
    extern "c" fn AudioQueueStart(?*anyopaque, ?*anyopaque) i32;
    extern "c" fn AudioQueueStop(?*anyopaque, u8) i32;
    extern "c" fn AudioQueueDispose(?*anyopaque, u8) i32;

    fn fill(ctx: ?*anyopaque, q: ?*anyopaque, b: *Buffer) callconv(.c) void {
        const m: *Mixer = @ptrCast(@alignCast(ctx.?));
        m.render(@alignCast(std.mem.bytesAsSlice(i16, b.data[0..bytes])));
        b.size = bytes;
        _ = AudioQueueEnqueueBuffer(q, b, 0, null);
    }

    pub fn start(o: *Mac, m: *Mixer) !void {
        // 'lpcm', signed packed 16-bit.
        const f: Format = .{ .rate = cues.rate, .id = 0x6c70636d, .flags = 4 | 8, .packet = 4, .per_packet = 1, .frame = 4, .channels = 2, .bits = 16 };
        if (AudioQueueNewOutput(&f, fill, m, null, null, 0, &o.queue) != 0) return error.NoDevice;
        errdefer o.stop();
        for (0..3) |_| {
            var b: ?*Buffer = null;
            if (AudioQueueAllocateBuffer(o.queue, bytes, &b) != 0) return error.NoDevice;
            fill(m, o.queue, b.?);
        }
        if (AudioQueueStart(o.queue, null) != 0) return error.NoDevice;
    }
    pub fn stop(o: *Mac) void {
        if (o.queue == null) return;
        _ = AudioQueueStop(o.queue, 1);
        _ = AudioQueueDispose(o.queue, 1);
        o.queue = null;
    }
};

const Win = struct {
    wave: ?*anyopaque = null,
    event: ?*anyopaque = null,
    thread: ?std.Thread = null,
    quit: std.atomic.Value(bool) = .init(false),
    heads: [count]Header = undefined,
    pcm: [count][frames * 2]i16 = undefined,

    const count = 4;
    const Format = extern struct { tag: u16 = 1, channels: u16 = 2, rate: u32 = cues.rate, per_second: u32 = cues.rate * 4, frame: u16 = 4, bits: u16 = 16, extra: u16 = 0 };
    const Header = extern struct { data: [*]u8, len: u32, recorded: u32 = 0, user: usize = 0, flags: u32 = 0, loops: u32 = 0, next: ?*Header = null, reserved: usize = 0 };
    const done: u32 = 1; // WHDR_DONE
    extern "winmm" fn waveOutOpen(*?*anyopaque, u32, *const Format, usize, usize, u32) callconv(.winapi) u32;
    extern "winmm" fn waveOutPrepareHeader(?*anyopaque, *Header, u32) callconv(.winapi) u32;
    extern "winmm" fn waveOutUnprepareHeader(?*anyopaque, *Header, u32) callconv(.winapi) u32;
    extern "winmm" fn waveOutWrite(?*anyopaque, *Header, u32) callconv(.winapi) u32;
    extern "winmm" fn waveOutReset(?*anyopaque) callconv(.winapi) u32;
    extern "winmm" fn waveOutClose(?*anyopaque) callconv(.winapi) u32;
    extern "kernel32" fn CreateEventW(?*anyopaque, i32, i32, ?[*:0]const u16) callconv(.winapi) ?*anyopaque;
    extern "kernel32" fn SetEvent(?*anyopaque) callconv(.winapi) i32;
    extern "kernel32" fn WaitForSingleObject(?*anyopaque, u32) callconv(.winapi) u32;
    extern "kernel32" fn CloseHandle(?*anyopaque) callconv(.winapi) i32;

    fn pump(o: *Win, m: *Mixer) void {
        while (!o.quit.load(.acquire)) {
            for (&o.heads, &o.pcm) |*h, *p| if (@as(*volatile u32, &h.flags).* & done != 0) {
                m.render(p);
                _ = waveOutWrite(o.wave, h, @sizeOf(Header));
            };
            _ = WaitForSingleObject(o.event, 100);
        }
    }

    pub fn start(o: *Win, m: *Mixer) !void {
        o.event = CreateEventW(null, 0, 0, null) orelse return error.NoDevice;
        errdefer o.stop();
        // WAVE_MAPPER, CALLBACK_EVENT
        if (waveOutOpen(&o.wave, 0xFFFFFFFF, &.{}, @intFromPtr(o.event.?), 0, 0x50000) != 0) {
            o.wave = null;
            return error.NoDevice;
        }
        for (&o.heads, &o.pcm) |*h, *p| {
            h.* = .{ .data = @ptrCast(p), .len = bytes };
            if (waveOutPrepareHeader(o.wave, h, @sizeOf(Header)) != 0) return error.NoDevice;
            h.flags |= done;
        }
        o.thread = try std.Thread.spawn(.{}, pump, .{ o, m });
    }
    pub fn stop(o: *Win) void {
        o.quit.store(true, .release);
        if (o.event) |e| _ = SetEvent(e);
        if (o.thread) |t| t.join();
        if (o.wave != null) {
            _ = waveOutReset(o.wave);
            if (o.thread != null) for (&o.heads) |*h| {
                _ = waveOutUnprepareHeader(o.wave, h, @sizeOf(Header));
            };
            _ = waveOutClose(o.wave);
        }
        if (o.event) |e| _ = CloseHandle(e);
        o.thread = null;
        o.wave = null;
        o.event = null;
    }
};
