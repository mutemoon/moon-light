#!/usr/bin/env python3
"""Post-production editor and CC0 trailer score mixer for Moonlight MOBA.

Reads rendered per-shot MP4/WAV clips + `shots.json` produced by `zig build look -- trailer`,
builds Pillow Songti/Heiti 1280x720 title cards and corner slates, mixes a 100% CC0
procedural trailer score + sub-bass impacts + slow-mo lowpass processing from
`src/audio/clips/`, cuts a 2.35:1 60fps master MP4 + poster + chapters JSON for
`web/site/public/`, and renders a 4x4 director review storyboard.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
import math
from pathlib import Path
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W = 1280
H = 720
FPS = 60
BAR_H = 72
ENDCARD_DUR = 3.4
SR = 44100

SONGTI_PATH = "/System/Library/Fonts/Supplemental/Songti.ttc"
HEITI_PATH = "/System/Library/Fonts/STHeiti Medium.ttc"

TEXT_COLOR = (0xE6, 0xE2, 0xD0)
GOLD_COLOR = (0xE2, 0xB7, 0x66)
CYAN_COLOR = (0xA3, 0xCB, 0xBD)
DIM_COLOR = (0x9D, 0xAC, 0xA6)
OBSIDIAN_BG = (0x0B, 0x10, 0x0F)

CHAPTER_TITLES = {
    "01": "月境觉醒",
    "02": "三路交锋",
    "03": "大龙团战",
    "04": "月心破局",
}

SLATE_SHOT_IDS = {2, 3, 4, 5, 6, 8}


@dataclass
class Shot:
    id: int
    act: str
    act_num: str
    title_zh: str
    subtitle_zh: str
    video_path: Path
    audio_path: Path
    duration_s: float
    impacts_s: list[float]
    slowmo_windows: list[tuple[float, float]]
    poster_time_s: float


def load_font(path: str, size: int, index: int = 0) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    try:
        return ImageFont.truetype(path, size, index=index)
    except OSError:
        return ImageFont.load_default()


def run_cmd(cmd: list[str], desc: str) -> subprocess.CompletedProcess[str]:
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(
            f"{desc} failed (exit {proc.returncode}):\n"
            f"CMD: {' '.join(cmd)}\nSTDERR:\n{proc.stderr[-3000:]}"
        )
    return proc


def probe_duration(path: Path, fallback: float) -> float:
    proc = subprocess.run(
        [
            "ffprobe",
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-show_entries",
            "stream=nb_frames,r_frame_rate,duration",
            "-of",
            "json",
            str(path),
        ],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        return fallback
    try:
        info = json.loads(proc.stdout)
        stream = (info.get("streams") or [{}])[0]
        if "nb_frames" in stream and "r_frame_rate" in stream:
            num, den = stream["r_frame_rate"].split("/")
            fps = float(num) / max(1.0, float(den))
            nb = int(stream["nb_frames"])
            if nb > 0 and fps > 0:
                return nb / fps
        if "duration" in stream:
            return float(stream["duration"])
    except (ValueError, KeyError, ZeroDivisionError):
        pass
    return fallback


def parse_act_num(raw_act: str, shot_id: int) -> str:
    digits = "".join(ch for ch in raw_act if ch.isdigit())
    if digits:
        n = int(digits[:2]) if len(digits) >= 2 and int(digits[:2]) <= 12 else int(digits[0])
        return f"{n:02d}"
    if shot_id <= 2:
        return "01"
    if shot_id <= 5:
        return "02"
    if shot_id <= 7:
        return "03"
    return "04"


def resolve_media_path(raw: str, shots_dir: Path, repo_root: Path) -> Path:
    p = Path(raw)
    if p.is_absolute() and p.exists():
        return p
    cand_dir = shots_dir / p
    if cand_dir.exists():
        return cand_dir
    cand_root = repo_root / p
    if cand_root.exists():
        return cand_root
    return cand_dir


def normalize_slowmo_windows(raw: object) -> list[tuple[float, float]]:
    out: list[tuple[float, float]] = []
    if not isinstance(raw, list):
        return out
    for item in raw:
        if isinstance(item, (list, tuple)) and len(item) >= 2:
            s0, s1 = float(item[0]), float(item[1])
            if s1 > s0:
                out.append((s0, s1))
        elif isinstance(item, dict):
            s0 = float(item.get("start", item.get("start_s", item.get("t0", 0.0))))
            s1 = float(item.get("end", item.get("end_s", item.get("t1", 0.0))))
            if s1 > s0:
                out.append((s0, s1))
    return out


def load_shots(shots_json: Path, repo_root: Path) -> list[Shot]:
    data = json.loads(shots_json.read_text(encoding="utf-8"))
    raw_shots = data.get("shots", data) if isinstance(data, dict) else data
    shots_dir = shots_json.parent
    shots: list[Shot] = []
    for idx, item in enumerate(raw_shots, start=1):
        sid = int(item.get("id", idx))
        act_str = str(item.get("act", ""))
        act_num = parse_act_num(act_str, sid)
        video_path = resolve_media_path(str(item["video"]), shots_dir, repo_root)
        audio_path = resolve_media_path(str(item["audio"]), shots_dir, repo_root)
        if not video_path.exists():
            raise FileNotFoundError(f"Missing shot video: {video_path}")
        if not audio_path.exists():
            raise FileNotFoundError(f"Missing shot audio: {audio_path}")
        dur = probe_duration(video_path, float(item.get("duration_s", 3.0)))
        impacts = [float(x) for x in item.get("impacts_s", [])]
        slowmo = normalize_slowmo_windows(item.get("slowmo_windows", []))
        poster_t = float(item.get("poster_time_s", dur * 0.5))
        poster_t = max(0.05, min(dur - 0.05, poster_t))
        shots.append(
            Shot(
                id=sid,
                act=act_str or f"{act_num} {CHAPTER_TITLES.get(act_num, '')}".strip(),
                act_num=act_num,
                title_zh=str(item.get("title_zh", "")),
                subtitle_zh=str(item.get("subtitle_zh", "")),
                video_path=video_path,
                audio_path=audio_path,
                duration_s=dur,
                impacts_s=impacts,
                slowmo_windows=slowmo,
                poster_time_s=poster_t,
            )
        )
    if not shots:
        raise ValueError(f"No shots found in {shots_json}")
    return shots


def draw_tracked_centered_text(
    draw: ImageDraw.ImageDraw,
    center_x: float,
    y: float,
    text: str,
    font: ImageFont.FreeTypeFont | ImageFont.ImageFont,
    fill: tuple[int, ...],
    tracking: float,
) -> float:
    widths: list[float] = []
    for ch in text:
        bbox = draw.textbbox((0, 0), ch, font=font)
        widths.append(float(bbox[2] - bbox[0]))
    total_w = sum(widths) + tracking * max(0, len(text) - 1)
    x = center_x - total_w * 0.5
    for i, ch in enumerate(text):
        draw.text((x, y), ch, font=font, fill=fill)
        x += widths[i] + tracking
    return total_w


def make_obsidian_backdrop(width: int, height: int) -> Image.Image:
    yy, xx = np.mgrid[0:height, 0:width].astype(np.float32)
    nx = (xx - width * 0.5) / (width * 0.5)
    ny = (yy - height * 0.46) / (height * 0.5)
    r2 = nx * nx * 0.72 + ny * ny
    moon_glow = np.exp(-r2 * 2.4)
    rim_glow = np.exp(-((nx * 0.9) ** 2 + ((ny - 0.25) * 1.4) ** 2) * 3.8)

    base = np.zeros((height, width, 3), dtype=np.float32)
    base[:, :, 0] = OBSIDIAN_BG[0] + 18.0 * moon_glow + 14.0 * rim_glow
    base[:, :, 1] = OBSIDIAN_BG[1] + 28.0 * moon_glow + 11.0 * rim_glow
    base[:, :, 2] = OBSIDIAN_BG[2] + 27.0 * moon_glow + 6.0 * rim_glow

    rng = np.random.default_rng(20261210)
    dither = rng.uniform(-0.6, 0.6, size=base.shape).astype(np.float32)
    rgb = np.clip(base + dither, 0, 255).astype(np.uint8)
    return Image.fromarray(rgb, mode="RGB")


def render_opening_title_png(out_path: Path) -> None:
    scrim = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    nx = (xx - W * 0.5) / (W * 0.34)
    ny = (yy - H * 0.49) / (H * 0.20)
    alpha = (118.0 * np.exp(-(nx * nx + ny * ny))).astype(np.uint8)
    scrim_arr = np.zeros((H, W, 4), dtype=np.uint8)
    scrim_arr[:, :, 0] = OBSIDIAN_BG[0]
    scrim_arr[:, :, 1] = OBSIDIAN_BG[1]
    scrim_arr[:, :, 2] = OBSIDIAN_BG[2]
    scrim_arr[:, :, 3] = alpha
    scrim = Image.fromarray(scrim_arr, mode="RGBA")

    shadow_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    s_draw = ImageDraw.Draw(shadow_layer)
    title_font = load_font(SONGTI_PATH, 88, index=1)
    sub_font = load_font(HEITI_PATH, 19, index=1)
    tagline_font = load_font(SONGTI_PATH, 21, index=6)

    draw_tracked_centered_text(s_draw, W * 0.5, 256, "月光", title_font, (*OBSIDIAN_BG, 210), tracking=54)
    shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(radius=8))

    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(fg)
    draw_tracked_centered_text(draw, W * 0.5, 256, "月光", title_font, (*TEXT_COLOR, 248), tracking=54)

    line_y = 372
    draw.line([(W * 0.5 - 165, line_y), (W * 0.5 - 16, line_y)], fill=(*GOLD_COLOR, 210), width=2)
    draw.line([(W * 0.5 + 16, line_y), (W * 0.5 + 165, line_y)], fill=(*GOLD_COLOR, 210), width=2)
    draw.polygon(
        [(W * 0.5, line_y - 5), (W * 0.5 + 5, line_y), (W * 0.5, line_y + 5), (W * 0.5 - 5, line_y)],
        fill=(*GOLD_COLOR, 235),
    )

    draw_tracked_centered_text(
        draw, W * 0.5, 392, "MOONLIGHT  ·  PROCEDURAL MOBA", sub_font, (*CYAN_COLOR, 232), tracking=4
    )
    draw_tracked_centered_text(
        draw, W * 0.5, 424, "全代码雕刻的原创战境", tagline_font, (*GOLD_COLOR, 218), tracking=4
    )

    composed = Image.alpha_composite(scrim, shadow_layer)
    composed = Image.alpha_composite(composed, fg)
    composed.save(out_path)


def extract_act_title(raw_act: str, act_num: str) -> str:
    cleaned = raw_act.lstrip("0123456789.-· \t")
    return cleaned if cleaned else CHAPTER_TITLES.get(act_num, f"章节 {act_num}")


def render_corner_slate_png(
    out_path: Path, act_num: str, act_title: str, title_zh: str, subtitle_zh: str
) -> None:
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    x0 = 56
    y0 = H - BAR_H - 96
    plate_w = 540
    plate_h = 74

    plate = np.zeros((plate_h, plate_w, 4), dtype=np.uint8)
    ramp = np.linspace(1.0, 0.0, plate_w, dtype=np.float32) ** 1.4
    plate[:, :, 0] = OBSIDIAN_BG[0]
    plate[:, :, 1] = OBSIDIAN_BG[1]
    plate[:, :, 2] = OBSIDIAN_BG[2]
    plate[:, :, 3] = (182.0 * ramp[None, :]).astype(np.uint8)
    canvas.paste(Image.fromarray(plate, mode="RGBA"), (x0, y0))

    draw = ImageDraw.Draw(canvas)
    draw.rectangle([x0, y0 + 6, x0 + 3, y0 + plate_h - 6], fill=(*GOLD_COLOR, 240))

    act_font = load_font(HEITI_PATH, 13, index=1)
    title_font = load_font(SONGTI_PATH, 24, index=1)
    sub_font = load_font(SONGTI_PATH, 16, index=6)

    act_tag = f"ACT {act_num}  ·  {act_title}"
    draw.text((x0 + 16, y0 + 7), act_tag, font=act_font, fill=(*GOLD_COLOR, 225))
    draw.text((x0 + 16, y0 + 25), title_zh, font=title_font, fill=(*TEXT_COLOR, 246))
    if subtitle_zh:
        draw.text((x0 + 16, y0 + 53), subtitle_zh, font=sub_font, fill=(*CYAN_COLOR, 224))

    canvas.save(out_path)


def render_endcard_png(out_path: Path) -> None:
    img = make_obsidian_backdrop(W, H).convert("RGBA")
    draw = ImageDraw.Draw(img)

    draw.rectangle([0, 0, W, BAR_H], fill=(0, 0, 0, 255))
    draw.rectangle([0, H - BAR_H, W, H], fill=(0, 0, 0, 255))

    pad_x, pad_y0, pad_y1 = 96, BAR_H + 34, H - BAR_H - 34
    corner = 24
    rim = (*GOLD_COLOR, 145)
    for cx, cy, dx, dy in [
        (pad_x, pad_y0, 1, 1),
        (W - pad_x, pad_y0, -1, 1),
        (pad_x, pad_y1, 1, -1),
        (W - pad_x, pad_y1, -1, -1),
    ]:
        draw.line([(cx, cy), (cx + dx * corner, cy)], fill=rim, width=2)
        draw.line([(cx, cy), (cx, cy + dy * corner)], fill=rim, width=2)

    title_font = load_font(SONGTI_PATH, 84, index=1)
    spec_font = load_font(SONGTI_PATH, 24, index=6)
    plat_font = load_font(HEITI_PATH, 18, index=1)

    draw_tracked_centered_text(draw, W * 0.5, 212, "月光", title_font, (*TEXT_COLOR, 250), tracking=56)

    line_y = 328
    draw.line([(W * 0.5 - 210, line_y), (W * 0.5 - 14, line_y)], fill=(*GOLD_COLOR, 180), width=1)
    draw.line([(W * 0.5 + 14, line_y), (W * 0.5 + 210, line_y)], fill=(*GOLD_COLOR, 180), width=1)
    draw.polygon(
        [(W * 0.5, line_y - 4), (W * 0.5 + 4, line_y), (W * 0.5, line_y + 4), (W * 0.5 - 4, line_y)],
        fill=(*GOLD_COLOR, 225),
    )

    draw_tracked_centered_text(
        draw,
        W * 0.5,
        356,
        "160 位英雄 · 全代码雕刻世界 · 零外部资产",
        spec_font,
        (*GOLD_COLOR, 238),
        tracking=2,
    )
    draw_tracked_centered_text(
        draw,
        W * 0.5,
        408,
        "Windows  /  macOS  /  iOS",
        plat_font,
        (*CYAN_COLOR, 225),
        tracking=2,
    )

    img.convert("RGB").save(out_path)


def read_wav_stereo(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as wf:
        ch = wf.getnchannels()
        sw = wf.getsampwidth()
        sr = wf.getframerate()
        nframes = wf.getnframes()
        raw = wf.readframes(nframes)
    if sw == 2:
        data = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    elif sw == 4:
        data = np.frombuffer(raw, dtype=np.int32).astype(np.float32) / 2147483648.0
    else:
        raise ValueError(f"Unsupported sample width {sw} in {path}")
    if ch == 1:
        stereo = np.stack([data, data], axis=1)
    else:
        stereo = data.reshape(-1, ch)[:, :2]
    if sr != SR and len(stereo) > 1:
        new_len = max(1, int(round(len(stereo) * SR / sr)))
        t_old = np.linspace(0.0, 1.0, len(stereo), endpoint=False)
        t_new = np.linspace(0.0, 1.0, new_len, endpoint=False)
        stereo = np.stack(
            [np.interp(t_new, t_old, stereo[:, 0]), np.interp(t_new, t_old, stereo[:, 1])],
            axis=1,
        ).astype(np.float32)
    return stereo


def write_wav_stereo(path: Path, audio: np.ndarray) -> None:
    clipped = np.clip(audio, -0.999, 0.999)
    pcm = (clipped * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def load_cc0_mono(clips_dir: Path, filename: str) -> np.ndarray:
    st = read_wav_stereo(clips_dir / filename)
    mono = 0.5 * (st[:, 0] + st[:, 1])
    peak = float(np.max(np.abs(mono)))
    if peak > 1e-5:
        mono = mono / peak
    return mono.astype(np.float32)


def resample_pitch(mono: np.ndarray, speed: float, semitone_glide: float = 0.0) -> np.ndarray:
    if len(mono) < 2:
        return mono.copy()
    if abs(semitone_glide) < 1e-4:
        out_len = max(1, int(round(len(mono) / max(0.05, speed))))
        t_in = np.arange(len(mono), dtype=np.float64)
        t_out = np.linspace(0.0, len(mono) - 1.0, out_len)
        return np.interp(t_out, t_in, mono).astype(np.float32)
    out_len = max(1, int(round(len(mono) / max(0.05, speed))))
    u = np.linspace(0.0, 1.0, out_len)
    ratios = speed * (2.0 ** ((semitone_glide * u) / 12.0))
    pos = np.cumsum(ratios)
    pos = pos * ((len(mono) - 1.0) / max(pos[-1], 1e-6))
    t_in = np.arange(len(mono), dtype=np.float64)
    return np.interp(pos, t_in, mono).astype(np.float32)


def fft_filter(sig: np.ndarray, low_hz: float = 0.0, high_hz: float = 0.0, sub_boost: float = 1.0) -> np.ndarray:
    n = len(sig)
    if n < 8:
        return sig.copy()
    freqs = np.fft.rfftfreq(n, d=1.0 / SR)
    resp = np.ones_like(freqs, dtype=np.float32)
    if high_hz > 0.0:
        resp *= 1.0 / np.sqrt(1.0 + (freqs / high_hz) ** 4)
    if low_hz > 0.0:
        safe_f = np.maximum(freqs, 1e-3)
        hp = 1.0 / np.sqrt(1.0 + (low_hz / safe_f) ** 4)
        hp[0] = 0.0
        resp *= hp
    if abs(sub_boost - 1.0) > 1e-3:
        resp *= 1.0 + (sub_boost - 1.0) * np.exp(-((freqs / 160.0) ** 2))
    if sig.ndim == 1:
        spec = np.fft.rfft(sig)
        return np.fft.irfft(spec * resp, n=n).astype(np.float32)
    out = np.empty_like(sig)
    for c in range(sig.shape[1]):
        spec = np.fft.rfft(sig[:, c])
        out[:, c] = np.fft.irfft(spec * resp, n=n).astype(np.float32)
    return out


def apply_slowmo_lowpass(stereo: np.ndarray, windows: list[tuple[float, float]]) -> np.ndarray:
    if not windows or len(stereo) < 16:
        return stereo
    wet = fft_filter(stereo, high_hz=560.0, sub_boost=1.35)
    mask = np.zeros(len(stereo), dtype=np.float32)
    ramp = int(0.08 * SR)
    for s0, s1 in windows:
        i0 = max(0, int(round(s0 * SR)))
        i1 = min(len(stereo), int(round(s1 * SR)))
        if i1 <= i0:
            continue
        seg = np.ones(i1 - i0, dtype=np.float32)
        r = min(ramp, (i1 - i0) // 3)
        if r > 1:
            fade_in = 0.5 * (1.0 - np.cos(np.linspace(0.0, math.pi, r, dtype=np.float32)))
            seg[:r] *= fade_in
            seg[-r:] *= fade_in[::-1]
        mask[i0:i1] = np.maximum(mask[i0:i1], seg)
    m = mask[:, None]
    return stereo * (1.0 - m * 0.86) + wet * (m * 0.86)


def add_stereo_clip(
    buf: np.ndarray,
    mono: np.ndarray,
    start_s: float,
    gain: float = 1.0,
    pan: float = 0.0,
    haas_ms: float = 9.0,
) -> None:
    if len(mono) == 0 or start_s >= len(buf) / SR:
        return
    idx0 = int(round(start_s * SR))
    delay = max(0, int(round(abs(haas_ms) * 0.001 * SR)))
    lg = gain * math.cos((pan + 1.0) * 0.25 * math.pi)
    rg = gain * math.sin((pan + 1.0) * 0.25 * math.pi)

    l_src = mono * lg
    r_src = np.pad(mono[:-delay] if delay > 0 and len(mono) > delay else mono, (delay, 0))[: len(mono)] * rg
    if idx0 < 0:
        skip = -idx0
        if skip >= len(mono):
            return
        l_src = l_src[skip:]
        r_src = r_src[skip:]
        idx0 = 0
    end = min(len(buf), idx0 + len(l_src))
    take = end - idx0
    if take > 0:
        buf[idx0:end, 0] += l_src[:take]
        buf[idx0:end, 1] += r_src[:take]


def make_drone_bed(mono_clip: np.ndarray, total_samples: int, speed: float, f_lo: float, f_hi: float) -> np.ndarray:
    grain = resample_pitch(mono_clip, speed)
    grain = fft_filter(grain, low_hz=f_lo, high_hz=f_hi)
    if len(grain) < int(0.4 * SR):
        grain = np.tile(grain, max(2, int(0.6 * SR) // max(1, len(grain))))
    xf = min(len(grain) // 3, int(0.35 * SR))
    step = max(1, len(grain) - xf)
    win = np.ones(len(grain), dtype=np.float32)
    if xf > 1:
        ramp = 0.5 * (1.0 - np.cos(np.linspace(0.0, math.pi, xf, dtype=np.float32)))
        win[:xf] = ramp
        win[-xf:] = ramp[::-1]
    grain *= win

    left = np.zeros(total_samples, dtype=np.float32)
    right = np.zeros(total_samples, dtype=np.float32)
    pos = 0
    flip = False
    while pos < total_samples:
        take = min(len(grain), total_samples - pos)
        src = grain[:take] if not flip else grain[::-1][:take]
        left[pos : pos + take] += src
        right_shift = min(take, 220)
        right[pos : pos + take] += np.roll(src, right_shift)
        pos += step
        flip = not flip
    return np.stack([left, right], axis=1)


def compute_timeline(shots: list[Shot]) -> tuple[list[float], list[float], float]:
    overlaps: list[float] = []
    for i, s in enumerate(shots):
        if i == len(shots) - 1:
            overlaps.append(0.35)
        elif s.act_num != shots[i + 1].act_num:
            overlaps.append(0.35)
        elif i == 0:
            overlaps.append(0.28)
        else:
            overlaps.append(0.0)

    starts: list[float] = []
    cur = 0.0
    for i, s in enumerate(shots):
        starts.append(cur)
        cur += s.duration_s - overlaps[i]
    total_dur = cur + ENDCARD_DUR
    return starts, overlaps, total_dur


def build_master_audio(
    shots: list[Shot],
    starts: list[float],
    overlaps: list[float],
    total_dur: float,
    clips_dir: Path,
    out_wav: Path,
) -> None:
    total_n = int(round(total_dur * SR))
    sfx_track = np.zeros((total_n, 2), dtype=np.float32)
    bed_track = np.zeros((total_n, 2), dtype=np.float32)
    impact_track = np.zeros((total_n, 2), dtype=np.float32)

    all_slowmo: list[tuple[float, float]] = []
    global_impacts: list[tuple[float, bool]] = []
    act_starts: dict[str, float] = {}

    for i, s in enumerate(shots):
        act_starts.setdefault(s.act_num, starts[i])
        st = read_wav_stereo(s.audio_path)
        st = apply_slowmo_lowpass(st, s.slowmo_windows)

        max_len = min(len(st), int(round(s.duration_s * SR)))
        st = st[:max_len].copy()
        in_fade = int((0.30 if i > 0 and overlaps[i - 1] > 0 else 0.012) * SR)
        out_fade = int((overlaps[i] if overlaps[i] > 0 else 0.012) * SR)
        if in_fade > 1 and in_fade < len(st):
            st[:in_fade] *= np.linspace(0.0, 1.0, in_fade, dtype=np.float32)[:, None]
        if out_fade > 1 and out_fade < len(st):
            st[-out_fade:] *= np.linspace(1.0, 0.0, out_fade, dtype=np.float32)[:, None]

        idx0 = int(round(starts[i] * SR))
        take = min(len(st), total_n - idx0)
        if take > 0:
            sfx_track[idx0 : idx0 + take] += st[:take]

        for w0, w1 in s.slowmo_windows:
            all_slowmo.append((starts[i] + w0, starts[i] + w1))
        for t_imp in s.impacts_s:
            global_impacts.append((starts[i] + t_imp, s.act_num == "04"))

    bell = load_cc0_mono(clips_dir, "p1_bell_02.wav")
    gong = load_cc0_mono(clips_dir, "p1_gong_01.wav")
    rock_hit = load_cc0_mono(clips_dir, "bfh1_rock_hit_01.wav")
    rock_brk = load_cc0_mono(clips_dir, "bfh1_rock_breaking_01.wav")
    hammer = load_cc0_mono(clips_dir, "mw_wood_hammer_02.wav")
    rolling = load_cc0_mono(clips_dir, "loop_rolling.wav")
    air = load_cc0_mono(clips_dir, "sfx100v2_air_01.wav")
    explosion = load_cc0_mono(clips_dir, "p1_explosion.wav")

    drone_roll = make_drone_bed(rolling, total_n, speed=0.52, f_lo=45.0, f_hi=360.0)
    drone_bell = make_drone_bed(bell, total_n, speed=0.25, f_lo=120.0, f_hi=1400.0)
    t_axis = np.linspace(0.0, total_dur, total_n, endpoint=False, dtype=np.float32)
    lfo = (0.75 + 0.25 * np.sin(2.0 * math.pi * 0.22 * t_axis))[:, None]
    bed_track += drone_roll * 0.24 * lfo + drone_bell * 0.14

    act2_t = act_starts.get("02", 6.2)
    act3_t = act_starts.get("03", 20.5)
    act4_t = act_starts.get("04", total_dur - ENDCARD_DUR - 4.6)
    end_t = total_dur - ENDCARD_DUR

    gong_low = fft_filter(resample_pitch(gong, 0.58), low_hz=40.0, high_hz=2200.0)
    bell_hi = fft_filter(resample_pitch(bell, 1.0), low_hz=240.0, high_hz=6000.0)
    bell_5th = fft_filter(resample_pitch(bell, 0.749), low_hz=180.0, high_hz=5000.0)
    bell_oct = fft_filter(resample_pitch(bell, 0.50), low_hz=120.0, high_hz=3600.0)

    add_stereo_clip(bed_track, gong_low, 0.10, gain=0.45, pan=-0.08)
    for t_b, clip_b, g_b, pan_b in [
        (0.45, bell_hi, 0.22, -0.25),
        (1.65, bell_5th, 0.20, 0.25),
        (3.15, bell_oct, 0.24, -0.10),
        (act2_t + 0.05, gong_low, 0.36, 0.05),
        (act3_t + 0.05, gong_low, 0.44, -0.05),
        (act4_t + 0.02, gong_low, 0.54, 0.0),
        (end_t + 0.18, bell_oct, 0.28, -0.18),
        (end_t + 0.95, bell_5th, 0.22, 0.20),
    ]:
        if t_b < total_dur - 0.3:
            add_stereo_clip(bed_track, clip_b, t_b, gain=g_b, pan=pan_b)

    drum_main = fft_filter(resample_pitch(hammer, 0.54), low_hz=38.0, high_hz=1400.0, sub_boost=1.45)
    drum_sub = fft_filter(resample_pitch(hammer, 0.36), low_hz=32.0, high_hz=600.0, sub_boost=1.6)
    drum_ghost = fft_filter(resample_pitch(rock_hit, 0.78), low_hz=120.0, high_hz=3400.0)

    beat_2 = 0.46875
    t = act2_t + 0.25
    step_idx = 0
    while t < act3_t - 0.15:
        in_slo = any(w0 - 0.05 <= t <= w1 + 0.05 for w0, w1 in all_slowmo)
        g_scale = 0.42 if in_slo else 1.0
        if step_idx % 2 == 0:
            add_stereo_clip(bed_track, drum_main, t, gain=0.34 * g_scale, pan=-0.06)
        else:
            add_stereo_clip(bed_track, drum_ghost, t, gain=0.14 * g_scale, pan=0.22)
        t += beat_2
        step_idx += 1

    beat_3 = 0.375
    t = act3_t + 0.15
    step_idx = 0
    while t < act4_t - 0.20:
        in_slo = any(w0 - 0.05 <= t <= w1 + 0.05 for w0, w1 in all_slowmo)
        g_scale = 0.45 if in_slo else 1.0
        if step_idx % 2 == 0:
            add_stereo_clip(bed_track, drum_sub if step_idx % 4 == 0 else drum_main, t, gain=0.42 * g_scale, pan=0.04)
        else:
            add_stereo_clip(bed_track, drum_ghost, t, gain=0.20 * g_scale, pan=-0.24)
        t += beat_3
        step_idx += 1

    riser_raw = fft_filter(resample_pitch(rock_brk, 0.72, semitone_glide=6.5), low_hz=90.0, high_hz=5200.0)
    air_raw = fft_filter(resample_pitch(air, 1.35, semitone_glide=5.0), low_hz=220.0, high_hz=6400.0)
    riser_len = int(0.64 * SR)
    riser_mix = (
        np.resize(riser_raw[::-1], riser_len) * 0.55 + np.resize(air_raw[::-1], riser_len) * 0.45
    ).astype(np.float32)
    env_r = np.linspace(0.0, 1.0, riser_len, dtype=np.float32) ** 3.1
    env_r[-int(0.02 * SR) :] *= np.linspace(1.0, 0.0, int(0.02 * SR), dtype=np.float32)
    riser_mix *= env_r

    boom_sub = fft_filter(resample_pitch(hammer, 0.34), low_hz=30.0, high_hz=420.0, sub_boost=1.8)
    boom_hit = fft_filter(resample_pitch(rock_hit, 0.45), low_hz=50.0, high_hz=2200.0)
    boom_crunch = fft_filter(resample_pitch(rock_brk, 0.62), low_hz=80.0, high_hz=4800.0)
    boom_exp = fft_filter(resample_pitch(explosion, 0.54), low_hz=32.0, high_hz=2800.0, sub_boost=1.5)

    filtered_impacts: list[tuple[float, bool]] = []
    for t_imp, is_finale in sorted(global_impacts, key=lambda x: x[0]):
        if t_imp < 0.1 or t_imp > end_t - 0.05:
            continue
        if filtered_impacts and t_imp - filtered_impacts[-1][0] < 0.28:
            if is_finale:
                filtered_impacts[-1] = (t_imp, True)
            continue
        filtered_impacts.append((t_imp, is_finale))

    duck_env = np.ones(total_n, dtype=np.float32)
    for t_imp, is_finale in filtered_impacts:
        if t_imp > 0.66:
            add_stereo_clip(impact_track, riser_mix, t_imp - 0.65, gain=0.42 if is_finale else 0.32, pan=0.0)
        add_stereo_clip(impact_track, boom_sub, t_imp, gain=0.72 if is_finale else 0.56, pan=0.0, haas_ms=5.0)
        add_stereo_clip(impact_track, boom_hit, t_imp, gain=0.46, pan=-0.12, haas_ms=11.0)
        add_stereo_clip(impact_track, boom_crunch, t_imp + 0.015, gain=0.38 if is_finale else 0.24, pan=0.14)
        if is_finale:
            add_stereo_clip(impact_track, boom_exp, t_imp, gain=0.62, pan=0.0, haas_ms=14.0)
            add_stereo_clip(impact_track, gong_low, t_imp + 0.02, gain=0.52, pan=0.0)

        d0 = max(0, int(round((t_imp - 0.02) * SR)))
        d1 = min(total_n, int(round((t_imp + 0.36) * SR)))
        if d1 > d0:
            curve = np.linspace(0.58, 1.0, d1 - d0, dtype=np.float32)
            duck_env[d0:d1] = np.minimum(duck_env[d0:d1], curve)

    bed_track *= duck_env[:, None]

    # Gentle intro fade-in and endcard tail fade-out on score bed.
    fade_in_n = int(0.45 * SR)
    bed_track[:fade_in_n] *= np.linspace(0.0, 1.0, fade_in_n, dtype=np.float32)[:, None]
    fade_out_n = min(total_n, int(1.35 * SR))
    tail_curve = np.linspace(1.0, 0.0, fade_out_n, dtype=np.float32) ** 1.6
    bed_track[-fade_out_n:] *= tail_curve[:, None]
    sfx_track[-int(0.5 * SR) :] *= np.linspace(1.0, 0.0, int(0.5 * SR), dtype=np.float32)[:, None]

    mix = sfx_track * 0.92 + bed_track * 0.72 + impact_track * 0.95
    peak = float(np.max(np.abs(mix)))
    if peak > 0.90:
        mix = mix * (0.90 / peak)
    mix = np.tanh(mix * 1.08) / math.tanh(1.08)

    write_wav_stereo(out_wav, mix)


def build_video_filtergraph(
    shots: list[Shot],
    overlaps: list[float],
    title_png: Path,
    slate_pngs: dict[int, Path],
    endcard_png: Path,
) -> tuple[list[str], str, int]:
    inputs: list[str] = []
    filters: list[str] = []
    in_idx = 0
    shot_labels: list[str] = []

    for i, s in enumerate(shots):
        v_in = in_idx
        inputs.extend(["-i", str(s.video_path)])
        in_idx += 1

        base_chain = (
            f"[{v_in}:v]fps={FPS},scale={W}:{H}:force_original_aspect_ratio=increase,"
            f"crop={W}:{H},setsar=1,"
            f"eq=contrast=1.06:saturation=1.08:brightness=-0.012,"
            f"vignette=angle=PI/4.6,"
            f"drawbox=x=0:y=0:w={W}:h={BAR_H}:color=black@1:t=fill,"
            f"drawbox=x=0:y={H - BAR_H}:w={W}:h={BAR_H}:color=black@1:t=fill"
        )
        if i == 0:
            base_chain += ",fade=t=in:st=0:d=0.40"

        ov_path: Path | None = None
        ov_st, ov_out = 0.30, max(0.9, s.duration_s - 0.55)
        if i == 0:
            ov_path = title_png
            ov_st = 0.35
            ov_out = max(1.2, min(s.duration_s - 0.65, 2.85))
        elif s.id in slate_pngs:
            ov_path = slate_pngs[s.id]
            ov_st = 0.25
            ov_out = max(0.9, min(s.duration_s - 0.55, 2.65))

        if ov_path is not None:
            o_in = in_idx
            inputs.extend(["-loop", "1", "-t", f"{s.duration_s:.4f}", "-i", str(ov_path)])
            in_idx += 1
            filters.append(f"{base_chain}[vbase{i}]")
            filters.append(
                f"[{o_in}:v]fps={FPS},format=rgba,"
                f"fade=t=in:st={ov_st:.3f}:d=0.35:alpha=1,"
                f"fade=t=out:st={ov_out:.3f}:d=0.40:alpha=1[ov{i}]"
            )
            filters.append(
                f"[vbase{i}][ov{i}]overlay=0:0:shortest=1,format=yuv420p,settb=1/60000,setpts=PTS-STARTPTS[vshot{i}]"
            )
        else:
            filters.append(f"{base_chain},format=yuv420p,settb=1/60000,setpts=PTS-STARTPTS[vshot{i}]")
        shot_labels.append(f"[vshot{i}]")

    end_in = in_idx
    inputs.extend(["-loop", "1", "-t", f"{ENDCARD_DUR:.4f}", "-i", str(endcard_png)])
    in_idx += 1
    fade_end_st = max(0.8, ENDCARD_DUR - 0.65)
    filters.append(
        f"[{end_in}:v]fps={FPS},setsar=1,fade=t=out:st={fade_end_st:.3f}:d=0.65,"
        f"format=yuv420p,settb=1/60000,setpts=PTS-STARTPTS[vend]"
    )
    shot_labels.append("[vend]")
    durs = [s.duration_s for s in shots] + [ENDCARD_DUR]

    cur_label = shot_labels[0]
    cur_dur = durs[0]
    for i in range(len(shots)):
        nxt_label = shot_labels[i + 1]
        nxt_dur = durs[i + 1]
        ov = overlaps[i]
        out_label = f"[vchain{i}]"
        if ov > 0.0:
            offset = max(0.05, cur_dur - ov)
            filters.append(
                f"{cur_label}{nxt_label}xfade=transition=fade:duration={ov:.4f}:offset={offset:.4f},"
                f"settb=1/60000,setpts=PTS-STARTPTS{out_label}"
            )
            cur_dur = cur_dur + nxt_dur - ov
        else:
            filters.append(
                f"{cur_label}{nxt_label}concat=n=2:v=1:a=0,settb=1/60000,setpts=PTS-STARTPTS{out_label}"
            )
            cur_dur = cur_dur + nxt_dur
        cur_label = out_label

    filters.append(f"{cur_label}format=yuv420p[vout]")

    return inputs, ";".join(filters), in_idx


def write_chapters_json(shots: list[Shot], starts: list[float], out_path: Path) -> list[dict[str, object]]:
    seen: dict[str, tuple[float, str]] = {}
    for s, st in zip(shots, starts):
        if s.act_num not in seen:
            seen[s.act_num] = (st, extract_act_title(s.act, s.act_num))
    chapters: list[dict[str, object]] = []
    for num in sorted(seen.keys()):
        st, title = seen[num]
        chapters.append(
            {
                "num": num,
                "title": title,
                "time_s": round(st, 2),
            }
        )
    out_path.write_text(json.dumps({"chapters": chapters}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return chapters


def choose_poster_time(shots: list[Shot], starts: list[float]) -> float:
    for s, st in zip(shots, starts):
        if s.id == 6:
            return st + s.poster_time_s
    for preferred_act in ("03", "02", "04", "01"):
        for s, st in zip(shots, starts):
            if s.act_num == preferred_act:
                return st + s.poster_time_s
    return starts[0] + shots[0].poster_time_s


def render_storyboard(video_path: Path, out_path: Path, chapters: list[dict[str, object]], work_dir: Path) -> None:
    dur = probe_duration(video_path, 35.0)
    cols, rows = 4, 4
    total_cells = cols * rows
    cell_w, cell_h = 460, 258
    pad = 16
    header_h = 62
    sheet_w = pad + cols * (cell_w + pad)
    sheet_h = header_h + pad + rows * (cell_h + pad)

    board = Image.new("RGB", (sheet_w, sheet_h), OBSIDIAN_BG)
    draw = ImageDraw.Draw(board, "RGBA")
    head_font = load_font(SONGTI_PATH, 24, index=1)
    meta_font = load_font(HEITI_PATH, 15, index=1)
    badge_font = load_font(HEITI_PATH, 14, index=1)

    draw.text((pad, 18), "月光  ·  实机宣传片审片联系表", font=head_font, fill=TEXT_COLOR)
    draw.text(
        (sheet_w - 390, 23),
        f"1280×720  60fps  ·  总时长 {dur:.2f}s  ·  16 帧采样",
        font=meta_font,
        fill=GOLD_COLOR,
    )

    frame_dir = work_dir / "storyboard_frames"
    frame_dir.mkdir(parents=True, exist_ok=True)

    for i in range(total_cells):
        t = ((i + 0.5) / total_cells) * max(0.5, dur - 0.1)
        tile_path = frame_dir / f"tile_{i:02d}.png"
        run_cmd(
            [
                "ffmpeg",
                "-y",
                "-ss",
                f"{t:.3f}",
                "-i",
                str(video_path),
                "-frames:v",
                "1",
                "-vf",
                f"scale={cell_w}:{cell_h}",
                str(tile_path),
            ],
            f"extract storyboard tile {i}",
        )
        tile = Image.open(tile_path).convert("RGB")
        r, c = divmod(i, cols)
        x = pad + c * (cell_w + pad)
        y = header_h + pad + r * (cell_h + pad)
        board.paste(tile, (x, y))
        draw.rectangle([x, y, x + cell_w - 1, y + cell_h - 1], outline=(0x28, 0x37, 0x43), width=1)

        ch_label = "01"
        for ch in chapters:
            if t >= float(ch["time_s"]):
                ch_label = str(ch["num"])
        stamp = f"#{i + 1:02d}  {t:05.2f}s  ·  CH {ch_label}"
        draw.rectangle([x + 8, y + 8, x + 178, y + 30], fill=(*OBSIDIAN_BG, 220))
        draw.text((x + 14, y + 12), stamp, font=badge_font, fill=GOLD_COLOR)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    board.save(out_path)


def edit_trailer(
    shots_json: Path,
    out_dir: Path,
    storyboard_path: Path,
    work_dir: Path,
    repo_root: Path,
) -> None:
    shots = load_shots(shots_json, repo_root)
    starts, overlaps, total_dur = compute_timeline(shots)

    work_dir.mkdir(parents=True, exist_ok=True)
    out_dir.mkdir(parents=True, exist_ok=True)

    title_png = work_dir / "opening_title.png"
    render_opening_title_png(title_png)

    slate_pngs: dict[int, Path] = {}
    for s in shots:
        if s.id in SLATE_SHOT_IDS and s.title_zh:
            sp = work_dir / f"slate_{s.id:02d}.png"
            render_corner_slate_png(sp, s.act_num, extract_act_title(s.act, s.act_num), s.title_zh, s.subtitle_zh)
            slate_pngs[s.id] = sp

    endcard_png = work_dir / "endcard.png"
    render_endcard_png(endcard_png)

    raw_audio_wav = work_dir / "master_raw.wav"
    clips_dir = repo_root / "src" / "audio" / "clips"
    build_master_audio(shots, starts, overlaps, total_dur, clips_dir, raw_audio_wav)

    inputs, filter_complex, audio_in_idx = build_video_filtergraph(
        shots,
        overlaps,
        title_png,
        slate_pngs,
        endcard_png,
    )

    inputs.extend(["-i", str(raw_audio_wav)])

    trailer_mp4 = out_dir / "trailer.mp4"
    cmd = (
        ["ffmpeg", "-y"]
        + inputs
        + [
            "-filter_complex",
            filter_complex,
            "-map",
            "[vout]",
            "-map",
            f"{audio_in_idx}:a",
            "-c:v",
            "libx264",
            "-preset",
            "medium",
            "-crf",
            "23",
            "-maxrate",
            "1950k",
            "-bufsize",
            "3900k",
            "-pix_fmt",
            "yuv420p",
            "-r",
            str(FPS),
            "-af",
            "alimiter=level_in=1:level_out=0.95:limit=0.92:attack=3:release=45,loudnorm=I=-14:TP=-1.5:LRA=9",
            "-c:a",
            "aac",
            "-b:a",
            "160k",
            "-ar",
            str(SR),
            "-ac",
            "2",
            "-movflags",
            "+faststart",
            "-shortest",
            str(trailer_mp4),
        ]
    )
    run_cmd(cmd, "render master trailer.mp4")

    chapters = write_chapters_json(shots, starts, out_dir / "trailer-chapters.json")

    poster_t = choose_poster_time(shots, starts)
    poster_jpg = out_dir / "trailer-poster.jpg"
    run_cmd(
        [
            "ffmpeg",
            "-y",
            "-ss",
            f"{poster_t:.3f}",
            "-i",
            str(trailer_mp4),
            "-frames:v",
            "1",
            "-q:v",
            "2",
            str(poster_jpg),
        ],
        "extract trailer-poster.jpg",
    )

    render_storyboard(trailer_mp4, storyboard_path, chapters, work_dir)

    size_mb = trailer_mp4.stat().st_size / (1024 * 1024)
    print(f"trailer ok: {trailer_mp4} ({size_mb:.2f} MB, {total_dur:.2f}s)")
    print(f"poster ok:  {poster_jpg} (t={poster_t:.2f}s)")
    print(f"chapters:   {json.dumps(chapters, ensure_ascii=False)}")
    print(f"storyboard: {storyboard_path}")


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="Edit and master the Moonlight MOBA trailer.")
    parser.add_argument("--shots", type=Path, default=repo_root / "zig-out" / "trailer" / "shots.json")
    parser.add_argument("--out-dir", type=Path, default=repo_root / "web" / "site" / "public")
    parser.add_argument("--storyboard", type=Path, default=repo_root / "zig-out" / "look" / "trailer_storyboard.png")
    parser.add_argument("--work-dir", type=Path, default=repo_root / "zig-out" / "trailer" / "work")
    args = parser.parse_args()

    edit_trailer(args.shots, args.out_dir, args.storyboard, args.work_dir, repo_root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
