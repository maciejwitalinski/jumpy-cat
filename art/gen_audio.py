#!/usr/bin/env python3
"""Generate Jumpy Cat audio into assets/audio/{sfx,music}/*.ogg.

SFX: procedural (numpy only) - soft paw thumps, wood knocks and creaks, synthetic meows, music-box chimes.
Music: Meta's MusicGen (musicgen-small, CPU) - storybook loops + game-over jingle.

Run with the NoirCase audio venv (torch + transformers + numpy, models in the HF cache):
  /mnt/data/apps/noircase/.venv-audio/bin/python art/gen_audio.py [--sfx] [--music] [--force] [--only id ...]
"""
import argparse
import os
import shutil
import subprocess
import sys
import wave
from pathlib import Path

os.environ.setdefault("HF_HUB_OFFLINE", "1")
os.environ.setdefault("TRANSFORMERS_OFFLINE", "1")

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
MUSIC_DIR = ROOT / "assets" / "audio" / "music"
SR = 44100
RNG = np.random.default_rng(7)

MUSIC = [
    # id, seconds, loop, prompt
    ("music_menu", 20, True, "gentle music box lullaby with soft glockenspiel and warm acoustic guitar, children's storybook, calm cozy bedtime, major key, slow"),
    ("music_game", 24, True, "playful whimsical children's storybook music, pizzicato strings, ukulele, glockenspiel and light bouncy bass, cheerful, major key, 120 bpm"),
    ("music_game_fast", 24, True, "fast playful whimsical cartoon chase music, pizzicato strings, xylophone, ukulele and snappy light percussion, cheerful, major key, 150 bpm"),
    ("jingle_game_over", 5, False, "short gentle sad cartoon jingle, descending glockenspiel and soft muted trombone, children's storybook"),
]


# ---------------------------------------------------------------- dsp helpers
def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def noise(dur):
    return RNG.standard_normal(int(dur * SR)).astype(np.float32)


def env(n, attack=0.002, decay=0.1, curve=4.0):
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-5), 0, 1)
    return (a * np.exp(-curve * t / max(decay, 1e-5))).astype(np.float32)


def fft_filter(x, lo=None, hi=None):
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo is not None:
        g *= 1 / (1 + (lo / np.maximum(f, 1.0)) ** 4)
    if hi is not None:
        g *= 1 / (1 + (f / hi) ** 4)
    return np.fft.irfft(spec * g, n=len(x)).astype(np.float32)


def sweep_noise(dur, f0, f1, width=0.5):
    """Noise through a band whose centre glides f0 -> f1 (STFT overlap-add)."""
    n = int(dur * SR)
    x = noise(dur)
    frame, hop = 2048, 512
    win = np.hanning(frame).astype(np.float32)
    out = np.zeros(n + frame, np.float32)
    f = np.fft.rfftfreq(frame, 1 / SR)
    frames = max(1, (n - 1) // hop + 1)
    for i in range(frames):
        s = i * hop
        seg = np.zeros(frame, np.float32)
        chunk = x[s:s + frame]
        seg[:len(chunk)] = chunk
        c = f0 * (f1 / f0) ** (i / max(frames - 1, 1))
        gain = np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / c) / width) ** 2)
        out[s:s + frame] += np.fft.irfft(np.fft.rfft(seg * win) * gain, n=frame) * win
    return out[:n]


def tone(dur, freq, decay=0.2, attack=0.002, harmonics=((1, 1.0),)):
    t = t_axis(dur)
    freq = np.broadcast_to(np.asarray(freq, np.float32), t.shape)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    y = sum(a * np.sin(phase * m) for m, a in harmonics)
    return (y * env(len(t), attack, decay)).astype(np.float32)


def bell(dur, f, decay=0.5, gain=1.0):
    parts = ((1.0, 1.0), (2.76, 0.45), (5.4, 0.22), (8.93, 0.1))
    t = t_axis(dur)
    y = np.zeros_like(t)
    for ratio, a in parts:
        y += a * np.sin(2 * np.pi * f * ratio * t) * np.exp(-t * (4.0 + ratio * 0.9) / decay)
    y *= np.clip(t / 0.002, 0, 1)
    return (y * gain).astype(np.float32)


def place(buf, clip, at):
    s = int(at * SR)
    if s >= len(buf):
        return
    end = min(len(buf), s + len(clip))
    buf[s:end] += clip[:end - s]


def finish(x, peak=0.8, fade=0.01):
    x = x - x.mean()
    x = x / max(np.abs(x).max(), 1e-6) * peak
    k = int(fade * SR)
    if k * 2 < len(x):
        x[-k:] *= np.linspace(1, 0, k)
    return x.astype(np.float32)


# ------------------------------------------------------------------------ sfx
def meow(dur, f0, f1, peak_at=0.35, breathy=0.15):
    """Synthetic meow: glottal-ish pulse train on a pitch arc, shaped by two gliding vowel formants."""
    n = int(dur * SR)
    u = np.linspace(0, 1, n)
    f = np.where(u < peak_at, f0 + (f1 - f0) * 0.0 + (f1 - f0) * (u / peak_at), f1 + (f0 - f1) * 0.4 * (u - peak_at) / (1 - peak_at))
    f = f * (1 + 0.012 * np.sin(2 * np.pi * 6 * u * dur))  # little vibrato
    phase = np.cumsum(f) / SR
    src = sum(np.sin(2 * np.pi * phase * k) / k ** 0.8 for k in range(1, 22)).astype(np.float32)
    src += breathy * noise(dur)
    frame, hop = 1024, 256
    win = np.hanning(frame).astype(np.float32)
    out = np.zeros(n + frame, np.float32)
    fr = np.fft.rfftfreq(frame, 1 / SR)
    steps = max(1, (n - 1) // hop + 1)
    for i in range(steps):
        st = i * hop
        seg = np.zeros(frame, np.float32)
        chunk = src[st:st + frame]
        seg[:len(chunk)] = chunk
        k = min(i / max(steps - 1, 1), 1.0)
        f1c = 700 + 500 * np.sin(np.pi * k)   # "m-e-ow": mouth opens then closes
        f2c = 1200 + 1100 * k
        gain = np.exp(-0.5 * ((fr - f1c) / 260) ** 2) + 0.7 * np.exp(-0.5 * ((fr - f2c) / 380) ** 2) + 0.05
        out[st:st + frame] += np.fft.irfft(np.fft.rfft(seg * win) * gain, n=frame) * win
    y = out[:n]
    a = np.clip(np.arange(n) / (0.04 * SR), 0, 1) * np.clip((n - np.arange(n)) / (0.12 * SR), 0, 1)
    return (y * a / max(np.abs(y).max(), 1e-6)).astype(np.float32)


def paw_thump(dur=0.18, f=95, soft=0.5):
    body = tone(dur, np.linspace(f * 1.4, f * 0.6, int(dur * SR)), 0.06, 0.003, ((1, 1), (2, 0.15)))
    pad = fft_filter(noise(dur), 200, 1800) * env(int(dur * SR), 0.003, 0.035)
    return body + soft * pad


def wood_knock(f=240, gain=1.0):
    return (tone(0.14, f, 0.045, 0.0008, ((1, 1), (2.4, 0.5), (4.1, 0.25))) * gain).astype(np.float32)


def sfx_jump_release():
    out = np.zeros(int(0.4 * SR), np.float32)
    place(out, meow(0.22, 520, 880, 0.5, 0.1) * 0.55, 0.0)
    place(out, sweep_noise(0.25, 700, 3000, 0.7) * env(int(0.25 * SR), 0.05, 0.1, 3) * 0.4, 0.0)
    place(out, paw_thump(0.1, 120, 0.3) * 0.6, 0.0)
    return out


def sfx_land():
    out = np.zeros(int(0.25 * SR), np.float32)
    place(out, paw_thump(0.2, 85, 0.7), 0)
    place(out, wood_knock(180, 0.35), 0)
    return out


def sfx_bounce():
    out = np.zeros(int(0.5 * SR), np.float32)
    place(out, paw_thump(0.16, 110, 0.4), 0)
    place(out, wood_knock(320, 0.5), 0)
    place(out, meow(0.28, 780, 1150, 0.4, 0.12) * 0.5, 0.03)
    return out


def sfx_slide_complete():
    w = sweep_noise(0.4, 2200, 500, 0.6) * env(int(0.4 * SR), 0.06, 0.2, 2.5)
    out = np.zeros(int(0.45 * SR), np.float32)
    place(out, w * 0.8, 0)
    place(out, bell(0.3, 1568, 0.2, 0.15), 0.12)
    return out


def sfx_breakable_crack():
    out = np.zeros(int(0.55 * SR), np.float32)
    place(out, sweep_noise(0.5, 450, 260, 0.25) * env(int(0.5 * SR), 0.05, 0.3, 2.5) * 0.7, 0)
    for at in np.sort(RNG.uniform(0.02, 0.4, 5)):
        place(out, wood_knock(RNG.uniform(500, 900), RNG.uniform(0.3, 0.6)) * 0.6, at)
        place(out, fft_filter(noise(0.01), 1500, 6000) * env(int(0.01 * SR), 0.0003, 0.003), at)
    return out


def sfx_breakable_break():
    out = np.zeros(int(0.9 * SR), np.float32)
    place(out, fft_filter(noise(0.25), 250, 5000) * env(int(0.25 * SR), 0.002, 0.07), 0)
    place(out, paw_thump(0.25, 70, 0.3), 0)
    for _ in range(14):
        at = RNG.uniform(0.02, 0.6) ** 1.2
        place(out, wood_knock(RNG.uniform(180, 700), RNG.uniform(0.2, 0.7)), at)
    return out


def sfx_combo_bump():
    out = np.zeros(int(0.8 * SR), np.float32)
    place(out, bell(0.7, 1318.5, 0.5, 0.7), 0)
    place(out, bell(0.7, 1975.5, 0.5, 0.5), 0.07)
    place(out, fft_filter(noise(0.2), 6000, 14000) * env(int(0.2 * SR), 0.002, 0.07) * 0.1, 0)
    return out


def sfx_death():
    out = np.zeros(int(1.0 * SR), np.float32)
    place(out, sweep_noise(0.7, 2500, 200, 0.8) * env(int(0.7 * SR), 0.01, 0.4, 2.5) * 0.5, 0)
    place(out, meow(0.8, 900, 1000, 0.15, 0.12) * 0.8, 0.05)  # long falling "mrrrow"
    return out


def sfx_game_over():
    out = np.zeros(int(1.4 * SR), np.float32)
    for i, f in enumerate((659.3, 523.3, 440.0, 349.2)):
        place(out, bell(0.9, f, 0.7, 0.5), 0.12 * i)
    return out


def sfx_ui_start():
    out = np.zeros(int(0.8 * SR), np.float32)
    for i, f in enumerate((784.0, 988.0, 1318.5)):
        place(out, bell(0.6, f, 0.5, 0.6), 0.09 * i)
    return out


def sfx_ui_pause():
    out = np.zeros(int(0.25 * SR), np.float32)
    place(out, tone(0.08, 700, 0.03, 0.001, ((1, 1), (2, 0.2))), 0)
    place(out, tone(0.1, 520, 0.04, 0.001, ((1, 1), (2, 0.2))), 0.08)
    return out


SFX = {
    "jump_release": sfx_jump_release,
    "land": sfx_land,
    "bounce": sfx_bounce,
    "slide_complete": sfx_slide_complete,
    "breakable_crack": sfx_breakable_crack,
    "breakable_break": sfx_breakable_break,
    "combo_bump": sfx_combo_bump,
    "death": sfx_death,
    "game_over": sfx_game_over,
    "ui_start": sfx_ui_start,
    "ui_pause": sfx_ui_pause,
}


# ------------------------------------------------------------------ file i/o
def write_wav(samples, sr, path):
    pcm = (np.clip(samples, -1, 1) * 32767).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def to_ogg(samples, sr, ogg):
    ogg.parent.mkdir(parents=True, exist_ok=True)
    wav = ogg.with_suffix(".wav")
    write_wav(samples, sr, wav)
    try:
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-vn", "-acodec", "libvorbis", "-q:a", "5", str(ogg)], check=True)
    finally:
        wav.unlink(missing_ok=True)


def make_loop(x, sr, fade=1.5):
    """Equal-power crossfade of the tail into the head so the track loops without a click."""
    c = int(fade * sr)
    if len(x) < c * 3:
        return x
    head, tail = x[:c].copy(), x[-c:]
    ramp = np.linspace(0, np.pi / 2, c)
    head = head * np.sin(ramp) + tail * np.cos(ramp)
    return np.concatenate([head, x[c:-c]]).astype(np.float32)


def gen_sfx(force, only):
    for name, fn in SFX.items():
        if only and name not in only:
            continue
        out = SFX_DIR / f"{name}.ogg"
        if out.exists() and not force:
            print(f"[skip] sfx {name}")
            continue
        to_ogg(finish(fn()), SR, out)
        print(f"[ ok ] sfx {name}")


def gen_music(force, only):
    todo = [m for m in MUSIC if (not only or m[0] in only) and (force or not (MUSIC_DIR / f"{m[0]}.ogg").exists())]
    if not todo:
        print("[skip] music (all present)")
        return
    import torch
    from transformers import AutoProcessor, MusicgenForConditionalGeneration

    model_id = "facebook/musicgen-small"
    print(f"loading {model_id} (cpu)")
    processor = AutoProcessor.from_pretrained(model_id)
    model = MusicgenForConditionalGeneration.from_pretrained(model_id).to("cpu")
    sr = int(model.config.audio_encoder.sampling_rate)
    for name, seconds, loop, prompt in todo:
        print(f"[gen ] {name} ({seconds}s)")
        inputs = processor(text=[prompt], return_tensors="pt")
        with torch.no_grad():
            audio = model.generate(**inputs, max_new_tokens=int(seconds * 50), do_sample=True, guidance_scale=4.5, temperature=0.8, top_k=250)
        x = audio.cpu().numpy().reshape(-1).astype(np.float32)
        x = x / max(np.abs(x).max(), 1e-6) * 0.85
        if loop:
            x = make_loop(x, sr)
        else:
            k = int(0.8 * sr)
            x[-k:] *= np.linspace(1, 0, k)
        to_ogg(x, sr, MUSIC_DIR / f"{name}.ogg")
        print(f"[ ok ] {name}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sfx", action="store_true")
    ap.add_argument("--music", action="store_true")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--only", nargs="*", default=[])
    args = ap.parse_args()
    if shutil.which("ffmpeg") is None:
        sys.exit("ffmpeg not found")
    both = not args.sfx and not args.music
    only = set(args.only)
    if args.sfx or both:
        gen_sfx(args.force, only)
    if args.music or both:
        gen_music(args.force, only)


if __name__ == "__main__":
    main()
