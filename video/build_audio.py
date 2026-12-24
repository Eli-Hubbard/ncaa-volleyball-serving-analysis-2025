#!/usr/bin/env python3
"""
Authentic 8-bit NES 2A03 Chiptune + Retro SFX Audio Engine for Volleyball Reels.
Pure Python stdlib (no numpy/scipy/ffmpeg required!).

Synthesizes an upbeat 134 BPM arcade sports chiptune bed (25% pulse lead,
12.5% pulse harmony arpeggio, stepped 4-bit triangle bass, LFSR noise drums)
plus crisp retro SFX synced directly from video/script.json:
  countdown, flip, coin, level_up, whoosh, serve_pop, buzzer, block_hit, fanfare.

Usage:
  python3 video/build_audio.py                                  # default VO + chiptune + SFX
  python3 video/build_audio.py --voice Daniel --rate 212        # MLB-style announcer voice
  python3 video/build_audio.py --use-existing-vo                # clips in video/audio/vo_clips/<beat_id>.*
  python3 video/build_audio.py --no-vo                          # chiptune + SFX only
  python3 video/build_audio.py --music path/to/track.wav        # custom background track

Outputs:
  video/audio/master_mix.wav   (48kHz stereo 16-bit PCM)
  video/audio/timeline.json    (NESTimeline-compatible JSON for RenderNESVolleyball.swift)
"""

import argparse
import json
import math
import os
import re
import struct
import subprocess
import wave

SR = 48000
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
AUDIO_DIR = os.path.join(BASE_DIR, "audio")
VO_DIR = os.path.join(AUDIO_DIR, "vo_clips")
SCRIPT_PATH = os.path.join(BASE_DIR, "script.json")


def db_to_lin(db):
    return 10.0 ** (db / 20.0)


def midi_to_hz(m):
    return 440.0 * (2.0 ** ((m - 69.0) / 12.0))


def convert_to_wav_mono(src, dst):
    subprocess.run(
        ["afconvert", "-f", "WAVE", "-d", f"LEI16@{SR}", "-c", "1", src, dst],
        check=True,
    )


def read_wav_mono(path):
    with wave.open(path, "rb") as w:
        ch = w.getnchannels()
        sw = w.getsampwidth()
        fr = w.getframerate()
        n = w.getnframes()
        raw = w.readframes(n)
    if sw != 2:
        raise ValueError(f"Expected 16-bit PCM WAV for {path}, got {sw*8}-bit")
    samples = struct.unpack(f"<{n*ch}h", raw)
    if ch == 1:
        mono = [s / 32768.0 for s in samples]
    else:
        mono = [sum(samples[i:i+ch]) / (ch * 32768.0) for i in range(0, len(samples), ch)]
    if fr != SR:
        ratio = fr / SR
        out_len = int(len(mono) / ratio)
        out = [0.0] * out_len
        for i in range(out_len):
            pos = i * ratio
            idx = int(pos)
            frac = pos - idx
            a = mono[idx]
            b = mono[min(idx + 1, len(mono) - 1)]
            out[i] = a + (b - a) * frac
        mono = out
    return mono


def write_wav_stereo(path, left, right):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    n = min(len(left), len(right))
    buf = bytearray(n * 4)
    for i in range(n):
        l = max(-0.97, min(0.97, left[i]))
        r = max(-0.97, min(0.97, right[i]))
        struct.pack_into("<hh", buf, i * 4, int(l * 32767), int(r * 32767))
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(buf)


def trim_silence(samples, thresh_db=-42.0, pad_ms=20.0):
    if not samples:
        return samples
    thresh = db_to_lin(thresh_db)
    pad = int(SR * pad_ms / 1000.0)
    start = 0
    for i, x in enumerate(samples):
        if abs(x) > thresh:
            start = max(0, i - pad)
            break
    end = len(samples)
    for i in range(len(samples) - 1, -1, -1):
        if abs(samples[i]) > thresh:
            end = min(len(samples), i + pad)
            break
    return samples[start:end]


def normalize_voice(samples, target_rms_db=-15.4):
    if not samples:
        return samples
    # Simple one-pole high-pass (~85 Hz) + active RMS leveling
    alpha = math.exp(-2.0 * math.pi * 85.0 / SR)
    y = [0.0] * len(samples)
    prev_x = samples[0]
    prev_y = 0.0
    for i, x in enumerate(samples):
        val = alpha * (prev_y + x - prev_x)
        y[i] = val
        prev_x = x
        prev_y = val
    sq = [v * v for v in y if abs(v) > 0.015]
    rms = math.sqrt(sum(sq) / len(sq)) if len(sq) > 80 else math.sqrt(sum(v * v for v in y) / max(1, len(y)))
    if rms > 1e-5:
        gain = min(6.5, db_to_lin(target_rms_db) / rms)
        y = [v * gain for v in y]
    fade = min(int(SR * 0.007), len(y) // 4)
    for i in range(fade):
        u = i / max(1, fade)
        y[i] *= u
        y[-1 - i] *= u
    return [soft_limit_sample(v, 0.84) for v in y]


def soft_limit_sample(v, ceiling=0.88):
    knee = 0.68
    a = abs(v)
    if a <= knee:
        return v
    head = ceiling - knee
    return math.copysign(knee + head * math.tanh((a - knee) / max(head, 1e-6)), v)


def rms_of(samples):
    if not samples:
        return 0.0
    return math.sqrt(sum(x * x for x in samples) / len(samples))


def ensure_beat_clip(beat, voice, rate_wpm, use_existing):
    wav_path = os.path.join(VO_DIR, f"{beat['id']}.wav")
    aiff_path = os.path.join(VO_DIR, f"{beat['id']}.aiff")
    m4a_path = os.path.join(VO_DIR, f"{beat['id']}.m4a")
    if use_existing:
        for cand in (wav_path, aiff_path, m4a_path):
            if os.path.exists(cand) and os.path.getsize(cand) > 8192:
                if cand != wav_path:
                    convert_to_wav_mono(cand, wav_path)
                return wav_path
    if os.path.exists(aiff_path) and os.path.getsize(aiff_path) > 8192:
        convert_to_wav_mono(aiff_path, wav_path)
        return wav_path
    if os.path.exists(wav_path) and os.path.getsize(wav_path) > 8192:
        return wav_path
    subprocess.run(
        ["say", "-v", voice, "-r", str(rate_wpm), "-o", aiff_path, beat["text_tts"]],
        check=True,
    )
    convert_to_wav_mono(aiff_path, wav_path)
    return wav_path


# ---------------------------------------------------------------------------
# Authentic NES 2A03 Waveforms (pure stdlib)
# ---------------------------------------------------------------------------

def pulse_wave(freq, dur_s, duty=0.25, gain=0.25, env_decay=6.0):
    n = max(1, int(SR * dur_s))
    out = [0.0] * n
    att = max(1, int(SR * 0.0025))
    rel = max(1, int(SR * 0.006))
    for i in range(n):
        t = i / SR
        ph = (freq * t) % 1.0
        w = 1.0 if ph < duty else -1.0
        env = math.exp(-t * env_decay)
        if i < att:
            env *= i / att
        elif i >= n - rel:
            env *= (n - 1 - i) / rel
        out[i] = w * env * gain
    return out


def nes_triangle(freq, dur_s, gain=0.24):
    """Authentic 16-step quantized NES triangle bass."""
    n = max(1, int(SR * dur_s))
    out = [0.0] * n
    rel = max(1, int(SR * 0.008))
    for i in range(n):
        t = i / SR
        ph = (freq * t) % 1.0
        tri = 4.0 * ph - 1.0 if ph < 0.5 else 3.0 - 4.0 * ph
        # Quantize to 16 discrete NES steps
        stepped = round(tri * 7.5) / 7.5
        env = 1.0
        if i >= n - rel:
            env = (n - 1 - i) / rel
        out[i] = stepped * env * gain
    return out


def lfsr_noise(dur_s, step_hz=4800.0, gain=0.14, decay=36.0, seed=1):
    """Crisp stepped NES LFSR pseudo-random noise burst."""
    n = max(1, int(SR * dur_s))
    hold = max(1, int(SR / max(200.0, step_hz)))
    reg = (0xACE1 ^ (seed * 733)) & 0x7FFF
    if reg == 0:
        reg = 1
    out = [0.0] * n
    val = 1.0
    for i in range(n):
        if i % hold == 0:
            bit = ((reg >> 0) ^ (reg >> 1)) & 1
            reg = (reg >> 1) | (bit << 14)
            val = 1.0 if (reg & 1) else -1.0
        t = i / SR
        out[i] = val * math.exp(-t * decay) * gain
    return out


def lowpass_inplace(buf, cutoff_hz=4200.0):
    alpha = 1.0 - math.exp(-2.0 * math.pi * cutoff_hz / SR)
    y = 0.0
    for i, x in enumerate(buf):
        y += alpha * (x - y)
        buf[i] = y


def place_stereo(out_l, out_r, sig, t0_s, pan=0.5, gain=1.0):
    i0 = int(round(t0_s * SR))
    n = len(out_l)
    gl = gain * (1.0 - pan * 0.4)
    gr = gain * (0.6 + pan * 0.4)
    for i, x in enumerate(sig):
        j = i0 + i
        if 0 <= j < n:
            out_l[j] += x * gl
            out_r[j] += x * gr


def concat_sfx(parts):
    out = []
    for p in parts:
        out.extend(p)
    return out


def sfx_coin():
    return concat_sfx([
        pulse_wave(midi_to_hz(83), 0.065, duty=0.50, gain=0.34, env_decay=6.0),
        pulse_wave(midi_to_hz(88), 0.165, duty=0.50, gain=0.32, env_decay=12.0),
    ])


def sfx_flip():
    return pulse_wave(midi_to_hz(79), 0.045, duty=0.125, gain=0.22, env_decay=28.0)


def sfx_countdown():
    return concat_sfx([
        pulse_wave(midi_to_hz(67), 0.09, duty=0.25, gain=0.28, env_decay=14.0),
        [0.0] * int(SR * 0.04),
        pulse_wave(midi_to_hz(79), 0.16, duty=0.25, gain=0.30, env_decay=10.0),
    ])


def sfx_level_up():
    notes = [72, 76, 79, 84]
    return concat_sfx([pulse_wave(midi_to_hz(m), 0.065, duty=0.25, gain=0.26, env_decay=10.0) for m in notes])


def sfx_serve_pop():
    n = int(SR * 0.12)
    pop = lfsr_noise(0.045, step_hz=3200.0, gain=0.36, decay=60.0, seed=31)
    tone = pulse_wave(midi_to_hz(64), 0.09, duty=0.50, gain=0.28, env_decay=26.0)
    out = [0.0] * n
    for i in range(min(n, len(pop))):
        out[i] += pop[i]
    for i in range(min(n, len(tone))):
        out[i] += tone[i]
    return out


def sfx_block_hit():
    n = int(SR * 0.18)
    thump = nes_triangle(110.0, 0.12, gain=0.45)
    snap = lfsr_noise(0.075, step_hz=2600.0, gain=0.40, decay=38.0, seed=17)
    out = [0.0] * n
    for i in range(min(n, len(thump))):
        out[i] += thump[i]
    for i in range(min(n, len(snap))):
        out[i] += snap[i]
    return out


def sfx_buzzer():
    return concat_sfx([
        pulse_wave(140.0, 0.11, duty=0.50, gain=0.30, env_decay=5.0),
        pulse_wave(108.0, 0.18, duty=0.50, gain=0.32, env_decay=7.0),
    ])


def sfx_whoosh():
    n = int(SR * 0.22)
    out = lfsr_noise(0.22, step_hz=3600.0, gain=0.24, decay=8.0, seed=55)
    for i in range(n):
        u = i / n
        out[i] *= math.sin(math.pi * u)
    return out


def sfx_fanfare():
    seq = [(72, 0.08), (76, 0.08), (79, 0.08), (84, 0.14), (79, 0.08), (84, 0.34)]
    return concat_sfx([pulse_wave(midi_to_hz(m), d, duty=0.25, gain=0.26, env_decay=5.5) for m, d in seq])


SFX_BUILDERS = {
    "coin": sfx_coin,
    "flip": sfx_flip,
    "countdown": sfx_countdown,
    "level_up": sfx_level_up,
    "serve_pop": sfx_serve_pop,
    "block_hit": sfx_block_hit,
    "buzzer": sfx_buzzer,
    "whoosh": sfx_whoosh,
    "fanfare": sfx_fanfare,
}


def build_nes_chiptune_bed(n_samples, bpm=134.0):
    """Sunny, upbeat 134 BPM NES gym-arcade chiptune theme (C major / G / Am / F)."""
    step_s = (60.0 / bpm) / 2.0  # eighth-note grid
    total_steps = int(math.ceil((n_samples / SR) / step_s)) + 2
    buf_l = [0.0] * n_samples
    buf_r = [0.0] * n_samples

    # Original bright volleyball arcade melody (64 eighth-note steps = 8 bars)
    lead_seq = [
        76, 79, 84, None, 83, 79, 76, None,
        74, 79, 83, None, 81, 79, 74, None,
        72, 76, 81, None, 79, 76, 72, None,
        74, 77, 81, 79, 77, None, 74, 71,
        76, 79, 84, 88, 86, 84, 79, None,
        79, 83, 86, None, 84, 83, 79, None,
        77, 81, 84, None, 81, 77, 79, None,
        83, 79, 81, 79, 76, 74, 72, None,
    ]
    chord_roots = [48, 43, 45, 41, 48, 43, 41, 43]  # C G Am F C G F G
    arp_offsets = [0, 4, 7, 12]

    for s in range(total_steps):
        t0 = s * step_s
        step_in_loop = s % 64
        bar = step_in_loop // 8
        beat8 = step_in_loop % 8

        note = lead_seq[step_in_loop]
        if note is not None:
            ndur = step_s * (1.30 if (beat8 == 2 or beat8 == 6) else 0.78)
            w = pulse_wave(midi_to_hz(note), ndur, duty=0.25, gain=0.14, env_decay=6.8)
            place_stereo(buf_l, buf_r, w, t0, pan=0.40)

        root = chord_roots[bar]
        if beat8 % 2 == 1:
            arp_note = root + 12 + arp_offsets[beat8 % 4]
            w2 = pulse_wave(midi_to_hz(arp_note), step_s * 0.56, duty=0.125, gain=0.062, env_decay=12.0)
            place_stereo(buf_l, buf_r, w2, t0, pan=0.66)

        if beat8 % 2 == 0:
            bass_note = root
            if beat8 == 2:
                bass_note = root + 4
            elif beat8 == 4:
                bass_note = root + (7 if bar % 2 == 0 else -5)
            elif beat8 == 6:
                bass_note = root + 7
            tb = nes_triangle(midi_to_hz(bass_note), step_s * 1.48, gain=0.24)
            place_stereo(buf_l, buf_r, tb, t0, pan=0.50)

        if beat8 == 2 or beat8 == 6:
            sn = lfsr_noise(0.082, step_hz=4200.0, gain=0.105, decay=38.0, seed=s + 11)
            place_stereo(buf_l, buf_r, sn, t0, pan=0.52)
        else:
            hh = lfsr_noise(0.028, step_hz=11000.0, gain=0.042, decay=90.0, seed=s + 77)
            place_stereo(buf_l, buf_r, hh, t0, pan=0.48)

    lowpass_inplace(buf_l, 4200.0)
    lowpass_inplace(buf_r, 4200.0)
    return buf_l, buf_r


def make_chunks_timing(chunks, start_s, end_s):
    dur = max(0.2, end_s - start_s)
    weights = [max(2.0, len(c.replace(" ", "")) + 2.0) for c in chunks]
    wsum = sum(weights)
    t = start_s
    out = []
    for c, wt in zip(chunks, weights):
        cd = dur * (wt / wsum)
        out.append({"text": c, "start": round(t, 4), "end": round(t + cd, 4)})
        t += cd
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--no-vo", action="store_true", help="Chiptune + SFX only")
    parser.add_argument("--use-existing-vo", action="store_true", help="Reuse clips in video/audio/vo_clips/")
    parser.add_argument("--voice", default=None, help="Override macOS voice (e.g. Daniel, Samantha)")
    parser.add_argument("--rate", type=int, default=None, help="Override macOS say rate")
    parser.add_argument("--bpm", type=float, default=None, help="Override chiptune BPM")
    parser.add_argument("--music-db", type=float, default=None, help="Music level relative to VO (dB)")
    parser.add_argument("--music", default=None, help="Custom background music file")
    args = parser.parse_args()

    os.makedirs(VO_DIR, exist_ok=True)
    with open(SCRIPT_PATH) as f:
        data = json.load(f)
    meta = data["meta"]
    beats = data["beats"]

    voice = args.voice or meta.get("voice", "Samantha")
    rate_wpm = int(args.rate or meta.get("rate_wpm", 198))
    bpm = float(args.bpm or meta.get("chiptune_bpm", 134.0))
    music_db = float(args.music_db if args.music_db is not None else meta.get("music_db_rel_vo", -18.5))

    tl_beats = []
    clips = []
    scene_map = {}
    cursor = 0.0

    for idx, b in enumerate(beats):
        wav_path = ensure_beat_clip(b, voice, rate_wpm, args.use_existing_vo)
        clip = normalize_voice(trim_silence(read_wav_mono(wav_path)))
        vo_dur = len(clip) / SR
        lead = float(b.get("lead_in_s", 0.0))
        pause = float(b.get("pause_after_s", 0.25))
        start = cursor
        v0 = start + lead
        v1 = v0 + vo_dur
        end = v1 + pause

        ch_list = make_chunks_timing(b["caption_chunks"], v0, v1)
        rec = {
            "id": b["id"],
            "index": idx,
            "scene": b["scene"],
            "scene_index": int(b["scene_index"]),
            "scene_title": b["scene_title"],
            "start": round(start, 4),
            "vo_start": round(v0, 4),
            "vo_end": round(v1, 4),
            "end": round(end, 4),
            "vo_duration": round(vo_dur, 4),
            "pause_after": round(pause, 4),
            "display_text": b["text_display"],
            "accent_words": b.get("accent_words", []),
            "caption_chunks": ch_list,
            "sfx": b.get("sfx", ""),
        }
        tl_beats.append(rec)
        clips.append(clip)
        si = rec["scene_index"]
        if si not in scene_map:
            scene_map[si] = {
                "scene_index": si,
                "scene": b["scene"],
                "title": b["scene_title"],
                "start": rec["start"],
                "end": rec["end"],
                "beat_ids": [b["id"]],
            }
        else:
            scene_map[si]["end"] = rec["end"]
            scene_map[si]["beat_ids"].append(b["id"])
        cursor = end

    total_dur = cursor
    n_samples = int(math.ceil(total_dur * SR))

    vo_bus = [0.0] * n_samples
    for rec, clip in zip(tl_beats, clips):
        i0 = int(round(rec["vo_start"] * SR))
        for i, x in enumerate(clip):
            if i0 + i < n_samples:
                vo_bus[i0 + i] += x

    if args.music:
        tmp_m = os.path.join(AUDIO_DIR, "_music_converted.wav")
        convert_to_wav_mono(args.music, tmp_m)
        m = read_wav_mono(tmp_m)
        os.remove(tmp_m)
        bed_l = [m[i % len(m)] for i in range(n_samples)]
        bed_r = list(bed_l)
    else:
        bed_l, bed_r = build_nes_chiptune_bed(n_samples, bpm=bpm)

    bed_rms = max(1e-6, math.sqrt((rms_of(bed_l) ** 2 + rms_of(bed_r) ** 2) * 0.5))
    target_bed_lin = db_to_lin(-15.4 + (music_db if not args.no_vo else music_db + 5.5))
    bed_scale = target_bed_lin / bed_rms

    # Smooth sidechain ducking so chiptune bounces between lines & sits neatly under VO
    out_l = [0.0] * n_samples
    out_r = [0.0] * n_samples
    env = 0.0
    att = 1.0 / (SR * 0.04)
    for i in range(n_samples):
        if not args.no_vo:
            env += (abs(vo_bus[i]) - env) * att
            duck = 1.0 - 0.50 * min(1.0, env / 0.065)
            duck = max(0.45, min(1.0, duck))
            out_l[i] = vo_bus[i] + bed_l[i] * bed_scale * duck
            out_r[i] = vo_bus[i] + bed_r[i] * bed_scale * duck
        else:
            out_l[i] = bed_l[i] * bed_scale
            out_r[i] = bed_r[i] * bed_scale

    # Synced retro SFX cues
    prev_scene = None
    for idx, rec in enumerate(tl_beats):
        t0 = rec["vo_start"]
        if prev_scene is not None and rec["scene_index"] != prev_scene:
            place_stereo(out_l, out_r, sfx_whoosh(), max(0.0, t0 - 0.14), pan=0.5, gain=0.42)
        prev_scene = rec["scene_index"]
        tokens = [x.strip().lower() for x in re.split(r"[,;\s]+", rec["sfx"]) if x.strip()]
        offset = 0.0
        for tok in tokens:
            fn = SFX_BUILDERS.get(tok)
            if fn is not None:
                place_stereo(out_l, out_r, fn(), max(0.0, t0 + offset), pan=0.5, gain=0.40)
                offset += 0.24
        if idx == len(tl_beats) - 1:
            place_stereo(out_l, out_r, sfx_fanfare(), rec["vo_end"] + 0.06, pan=0.5, gain=0.34)

    # Gentle fade out on tail + soft limiter
    fo = min(int(SR * 0.65), n_samples // 4)
    for i in range(fo):
        u = 1.0 - (i / max(1, fo))
        out_l[n_samples - fo + i] *= u
        out_r[n_samples - fo + i] *= u
    out_l = [soft_limit_sample(v, 0.88) for v in out_l]
    out_r = [soft_limit_sample(v, 0.88) for v in out_r]

    wav_out = os.path.join(AUDIO_DIR, "master_mix.wav")
    write_wav_stereo(wav_out, out_l, out_r)

    words = sum(len(b["text_tts"].split()) for b in beats)
    speech_s = sum(r["vo_duration"] for r in tl_beats)
    eff_wpm = words / (speech_s / 60.0) if speech_s > 0 else 0.0
    overall_wpm = words / (total_dur / 60.0) if total_dur > 0 else 0.0

    tl = {
        "title": meta["title"],
        "vo_mode": "no_vo" if args.no_vo else ("custom_existing" if args.use_existing_vo else f"tts:{voice}@{rate_wpm}"),
        "sample_rate": SR,
        "fps": 30,
        "duration": round(total_dur, 4),
        "total_frames": int(math.ceil(total_dur * 30)),
        "word_count": words,
        "active_speech_s": round(speech_s, 3),
        "effective_wpm": round(eff_wpm, 1),
        "overall_wpm": round(overall_wpm, 1),
        "bpm": bpm,
        "scenes": [scene_map[k] for k in sorted(scene_map.keys())],
        "beats": tl_beats,
    }
    tl_path = os.path.join(AUDIO_DIR, "timeline.json")
    with open(tl_path, "w") as f:
        json.dump(tl, f, indent=2)

    print(f"[vb-nes-audio] dur={total_dur:.2f}s words={words} active_wpm={eff_wpm:.1f} overall_wpm={overall_wpm:.1f} bpm={bpm:.0f}")
    for sc in tl["scenes"]:
        print(f"  scene {sc['scene_index']} ({sc['scene']:8s}): {sc['start']:5.2f}s -> {sc['end']:5.2f}s")
    print(f"Wrote {wav_out} and {tl_path}")


if __name__ == "__main__":
    main()
