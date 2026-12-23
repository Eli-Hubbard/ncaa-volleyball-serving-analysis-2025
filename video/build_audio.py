#!/usr/bin/env python3
"""
Reusable audio builder for "Who Beats the Serving Curve?" (9:16 vertical reel).

Uses only Python stdlib + macOS built-in `say` and `afconvert` (no ffmpeg required).
Supports swapping in custom recorded voiceover clips or a custom music track!

Usage:
  1. Default (macOS Samantha VO + synthesized ambient pulse + SFX):
       python3 video/build_audio.py
  2. Custom full voiceover file (auto-detected if present):
       Place recordings in video/audio/vo_clips/<scene_id>.wav (or .aiff/.m4a),
       then re-run with --use-existing-vo
  3. Custom background music track:
       python3 video/build_audio.py --music path/to/track.wav
  4. Music + SFX only (for recording voiceover directly in CapCut/Instagram):
       python3 video/build_audio.py --no-vo

Outputs:
  video/audio/master_mix.wav   (48kHz stereo 16-bit PCM)
  video/audio/timeline.json    (exact scene timings + caption chunks for render_reel.swift)
"""

import argparse
import json
import math
import os
import random
import struct
import subprocess
import wave

SR = 48000
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
AUDIO_DIR = os.path.join(BASE_DIR, "audio")
VO_DIR = os.path.join(AUDIO_DIR, "vo_clips")
SCRIPT_PATH = os.path.join(BASE_DIR, "script.json")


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
        # Linear resample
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


def trim_silence(samples, thresh=0.008, pad_ms=35):
    if not samples:
        return samples
    pad = int(SR * pad_ms / 1000)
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


def normalize_peak(samples, target=0.82):
    peak = max((abs(x) for x in samples), default=0.0)
    if peak < 1e-6:
        return samples
    gain = target / peak
    return [x * gain for x in samples]


def convert_to_wav(src, dst, channels=1):
    subprocess.run(
        ["afconvert", "-f", "WAVE", "-d", f"LEI16@{SR}", "-c", str(channels), src, dst],
        check=True,
    )


def ensure_vo_clip(scene, voice, rate_wpm, use_existing):
    wav_path = os.path.join(VO_DIR, f"{scene['id']}.wav")
    aiff_path = os.path.join(VO_DIR, f"{scene['id']}.aiff")
    m4a_path = os.path.join(VO_DIR, f"{scene['id']}.m4a")
    if use_existing:
        for cand in (wav_path, aiff_path, m4a_path):
            if os.path.exists(cand) and os.path.getsize(cand) > 8192:
                if cand != wav_path:
                    convert_to_wav(cand, wav_path, channels=1)
                return wav_path
    # Check if already generated as aiff by external step
    if os.path.exists(aiff_path) and os.path.getsize(aiff_path) > 8192:
        convert_to_wav(aiff_path, wav_path, channels=1)
        return wav_path
    if os.path.exists(wav_path) and os.path.getsize(wav_path) > 8192:
        return wav_path
    subprocess.run(
        ["say", "-v", voice, "-r", str(rate_wpm), "-o", aiff_path, scene["vo_text"]],
        check=True,
    )
    convert_to_wav(aiff_path, wav_path, channels=1)
    return wav_path


def write_wav_stereo(path, left, right):
    n = min(len(left), len(right))
    buf = bytearray(n * 4)
    for i in range(n):
        l = max(-1.0, min(1.0, left[i]))
        r = max(-1.0, min(1.0, right[i]))
        struct.pack_into("<hh", buf, i * 4, int(l * 32767), int(r * 32767))
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(buf)


def mix_into(buf_l, buf_r, samples, start_sec, gain=1.0, pan=0.0):
    """Mix mono samples into stereo buffers with constant-power panning (-1..+1)."""
    idx0 = int(start_sec * SR)
    angle = (pan + 1.0) * (math.pi / 4.0)
    gl = gain * math.cos(angle)
    gr = gain * math.sin(angle)
    n = len(buf_l)
    for i, x in enumerate(samples):
        j = idx0 + i
        if 0 <= j < n:
            buf_l[j] += x * gl
            buf_r[j] += x * gr


def synth_whoosh(dur=0.42, reverse=False, pitch_lo=220, pitch_hi=1400):
    rng = random.Random(42 if not reverse else 99)
    n = int(dur * SR)
    out = [0.0] * n
    lp = 0.0
    bp = 0.0
    for i in range(n):
        t = i / n
        u = (1.0 - t) if reverse else t
        env = math.sin(math.pi * t) ** 1.4
        cutoff = pitch_lo + (pitch_hi - pitch_lo) * (u ** 1.6)
        alpha = min(0.95, 2.0 * math.pi * cutoff / SR)
        noise = rng.uniform(-1.0, 1.0)
        lp += alpha * (noise - lp)
        bp = 0.85 * bp + 0.15 * (noise - lp)
        out[i] = (0.7 * lp + 0.3 * bp) * env
    return normalize_peak(out, 0.55)


def synth_bass_hit(dur=0.48):
    n = int(dur * SR)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        freq = 92.0 * math.exp(-t * 5.2) + 46.0
        phase += 2.0 * math.pi * freq / SR
        env = math.exp(-t * 6.5) * min(1.0, t / 0.004)
        out[i] = math.tanh(1.6 * math.sin(phase)) * env
    return normalize_peak(out, 0.7)


def synth_pop(freq=520.0, dur=0.14):
    n = int(dur * SR)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = freq * (1.0 + 0.55 * math.exp(-t * 48.0))
        phase += 2.0 * math.pi * f / SR
        env = min(1.0, t / 0.003) * math.exp(-t * 28.0)
        out[i] = (math.sin(phase) + 0.25 * math.sin(2.0 * phase)) * env
    return normalize_peak(out, 0.65)


def synth_riser(dur=1.15):
    rng = random.Random(7)
    n = int(dur * SR)
    out = [0.0] * n
    phase = 0.0
    lp = 0.0
    for i in range(n):
        u = i / n
        env = (u ** 2.1) * math.sin(math.pi * min(1.0, (1.0 - u) * 10.0))
        freq = 220.0 * (2.0 ** (u * 1.4))
        phase += 2.0 * math.pi * freq / SR
        cutoff = 400.0 + 3600.0 * (u ** 2.0)
        alpha = min(0.95, 2.0 * math.pi * cutoff / SR)
        lp += alpha * (rng.uniform(-1.0, 1.0) - lp)
        out[i] = (0.45 * math.sin(phase) + 0.55 * lp) * env
    return normalize_peak(out, 0.45)


def synth_shimmer(dur=1.35):
    n = int(dur * SR)
    out = [0.0] * n
    freqs = [587.33, 880.0, 1174.66, 1318.51]  # D5, A5, D6, E6
    for i in range(n):
        u = i / n
        t = i / SR
        env = math.sin(math.pi * u) ** 1.3
        s = 0.0
        for k, f in enumerate(freqs):
            local = max(0.0, u - k * 0.10)
            if local > 0:
                s += math.sin(2.0 * math.pi * f * t) * math.exp(-local * 2.2) * 0.25
        out[i] = s * env
    return normalize_peak(out, 0.35)


def synth_music_bed(total_dur, bpm=104.0):
    """Subtle modern lo-fi / electronic pulse (A minor -> Fmaj7 -> C -> G)."""
    n = int(total_dur * SR)
    left = [0.0] * n
    right = [0.0] * n
    beat = 60.0 / bpm
    bar = beat * 4.0
    # Warm pad chords (Hz) - dark analytical mood
    chords = [
        [220.00, 261.63, 329.63, 392.00],  # Am7
        [174.61, 220.00, 261.63, 329.63],  # Fmaj7
        [130.81, 196.00, 246.94, 293.66],  # Cmaj9 (low voicing)
        [196.00, 246.94, 293.66, 392.00],  # G6/add
    ]
    roots = [55.00, 43.65, 65.41, 49.00]
    rng = random.Random(2025)
    lp_hat = 0.0

    for i in range(n):
        t = i / SR
        bar_idx = int(t / bar)
        ch_idx = bar_idx % len(chords)
        bar_pos = t - bar_idx * bar
        beat_idx = int(t / beat)
        beat_pos = t - beat_idx * beat

        # Smooth fade in (0.4s) & fade out (1.8s)
        fade_in = min(1.0, t / 0.45)
        fade_out = min(1.0, max(0.0, (total_dur - t) / 1.85))
        fade = fade_in * (fade_out ** 1.35)

        # Gentle pad chord with slow detuned stereo shimmer
        pad_l = 0.0
        pad_r = 0.0
        chord_env = min(1.0, bar_pos / 0.28) * min(1.0, max(0.0, (bar - bar_pos) / 0.35))
        chord_env = 0.65 + 0.35 * chord_env
        for k, f in enumerate(chords[ch_idx]):
            det = 0.35 * (k - 1.5)
            pad_l += math.sin(2.0 * math.pi * (f - det) * t) * 0.11
            pad_r += math.sin(2.0 * math.pi * (f + det) * t) * 0.11
        pad_l *= chord_env
        pad_r *= chord_env

        # Soft sub-bass pulse on beats 1 and 3
        bass = 0.0
        half_pos = t % (beat * 2.0)
        b_env = min(1.0, half_pos / 0.015) * math.exp(-half_pos * 2.6)
        bass = math.sin(2.0 * math.pi * roots[ch_idx] * t) * b_env * 0.24

        # Subtle muted kick on each beat
        kick = 0.0
        if beat_pos < 0.22:
            kf = 82.0 * math.exp(-beat_pos * 24.0) + 48.0
            kick = math.sin(2.0 * math.pi * kf * beat_pos) * math.exp(-beat_pos * 18.0) * 0.22

        # Soft pluck arpeggio on eighth notes
        eighth = beat * 0.5
        e_idx = int(t / eighth)
        e_pos = t - e_idx * eighth
        note = chords[ch_idx][e_idx % len(chords[ch_idx])] * (2.0 if (e_idx % 8) >= 4 else 1.0)
        p_env = min(1.0, e_pos / 0.006) * math.exp(-e_pos * 9.0)
        pluck = (math.sin(2.0 * math.pi * note * t) + 0.2 * math.sin(4.0 * math.pi * note * t)) * p_env * 0.085
        p_pan = 0.35 if (e_idx % 2 == 0) else -0.35

        # Crisp very quiet offbeat shaker/hat
        hat = 0.0
        if (e_idx % 2 == 1) and e_pos < 0.06:
            noise = rng.uniform(-1.0, 1.0)
            lp_hat = 0.65 * lp_hat + 0.35 * noise
            hat = (noise - lp_hat) * math.exp(-e_pos * 65.0) * 0.065

        left[i] = (pad_l + bass + kick + hat + pluck * (1.0 - p_pan * 0.5)) * fade
        right[i] = (pad_r + bass + kick + hat + pluck * (1.0 + p_pan * 0.5)) * fade

    return left, right


def build_vo_envelope(vo_track, window_ms=45):
    """Return smooth 0..1 speaking intensity curve for ducking music."""
    win = max(1, int(SR * window_ms / 1000))
    n = len(vo_track)
    env = [0.0] * n
    acc = 0.0
    for i in range(n):
        v = abs(vo_track[i])
        acc += (v - acc) * (1.0 / win)
        env[i] = min(1.0, acc * 7.5)
    return env


def make_caption_chunks(text, start_sec, end_sec, max_words=3):
    """Split scene VO text into punchy 2-3 word caption chunks weighted by char length."""
    words = text.split()
    chunks = []
    i = 0
    while i < len(words):
        rem = len(words) - i
        if rem == 4:
            take = 2
        elif rem <= max_words:
            take = rem
        else:
            take = max_words
        group = words[i:i+take]
        # Break early after sentence punctuation or em-dash
        for j, w in enumerate(group[:-1]):
            if w.endswith((".", "?", "!", ",")):
                group = group[:j+1]
                break
        chunks.append(" ".join(group))
        i += len(group)
    dur = max(0.2, end_sec - start_sec)
    weights = [max(2.0, len(c.replace(" ", "")) + 2.0) for c in chunks]
    wsum = sum(weights)
    t = start_sec
    result = []
    for c, wt in zip(chunks, weights):
        cd = dur * (wt / wsum)
        result.append({"text": c, "start": round(t, 3), "end": round(t + cd, 3)})
        t += cd
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--no-vo", action="store_true", help="Export music + SFX only (no voiceover)")
    parser.add_argument("--use-existing-vo", action="store_true", help="Prefer existing files in video/audio/vo_clips/")
    parser.add_argument("--music", default=None, help="Optional custom background music WAV/M4A file")
    args = parser.parse_args()

    os.makedirs(VO_DIR, exist_ok=True)
    with open(SCRIPT_PATH) as f:
        cfg = json.load(f)

    # Gap padding between scenes (in seconds)
    gaps = {
        "scene1_hook": (0.18, 0.28),
        "scene2_baseline": (0.14, 0.30),
        "scene3_twist_intro": (0.20, 0.16),
        "scene3_nebraska": (0.08, 0.20),
        "scene3_pennst": (0.08, 0.22),
        "scene3_tamu": (0.12, 0.34),
        "scene4_insight": (0.22, 0.26),
        "scene5_cta": (0.14, 1.05),
    }

    timeline_scenes = []
    vo_clips = {}
    cursor = 0.0

    for s in cfg["scenes"]:
        lead, tail = gaps.get(s["id"], (0.12, 0.22))
        wav_path = ensure_vo_clip(s, cfg["voice"], cfg["rate_wpm"], args.use_existing_vo)
        samples = trim_silence(read_wav_mono(wav_path))
        samples = normalize_peak(samples, 0.86)
        vo_clips[s["id"]] = samples
        speech_dur = len(samples) / SR
        scene_start = cursor
        vo_start = scene_start + lead
        vo_end = vo_start + speech_dur
        scene_end = vo_end + tail
        timeline_scenes.append({
            "id": s["id"],
            "label": s["label"],
            "vo_text": s["vo_text"],
            "scene_start": round(scene_start, 3),
            "vo_start": round(vo_start, 3),
            "vo_end": round(vo_end, 3),
            "scene_end": round(scene_end, 3),
            "captions": make_caption_chunks(s["vo_text"], vo_start, vo_end, max_words=3),
        })
        cursor = scene_end

    total_dur = round(cursor, 3)
    n_samples = int(math.ceil(total_dur * SR))
    vo_mono = [0.0] * n_samples
    for ts in timeline_scenes:
        idx0 = int(ts["vo_start"] * SR)
        for i, x in enumerate(vo_clips[ts["id"]]):
            if idx0 + i < n_samples:
                vo_mono[idx0 + i] += x

    # Stereo mix buffers
    out_l = [0.0] * n_samples
    out_r = [0.0] * n_samples

    # Background music bed (~-19 to -21 dB under VO, ducked while speaking)
    if args.music:
        tmp_music = os.path.join(AUDIO_DIR, "_music_converted.wav")
        convert_to_wav(args.music, tmp_music, channels=1)
        m = normalize_peak(read_wav_mono(tmp_music), 0.7)
        os.remove(tmp_music)
        bed_l = [m[i % len(m)] for i in range(n_samples)]
        bed_r = list(bed_l)
    else:
        bed_l, bed_r = synth_music_bed(total_dur, bpm=104.0)

    vo_env = build_vo_envelope(vo_mono) if not args.no_vo else [0.0] * n_samples
    base_music_gain = 0.24 if args.no_vo else 0.14  # ~-17 dB idle, ducks to ~-22 dB during VO
    for i in range(n_samples):
        duck = 1.0 - 0.42 * vo_env[i]
        out_l[i] += bed_l[i] * base_music_gain * duck
        out_r[i] += bed_r[i] * base_music_gain * duck

    # Mix voiceover dead center
    if not args.no_vo:
        for i in range(n_samples):
            out_l[i] += vo_mono[i] * 0.90
            out_r[i] += vo_mono[i] * 0.90

    # Synced SFX cues
    by_id = {s["id"]: s for s in timeline_scenes}
    sfx_events = []

    mix_into(out_l, out_r, synth_bass_hit(0.46), 0.00, gain=0.28, pan=0.0)
    mix_into(out_l, out_r, synth_whoosh(0.42, reverse=False), 0.02, gain=0.16, pan=0.0)
    sfx_events.append({"sfx": "bass_hit+whoosh", "t": 0.0})

    # Scene 2 yellow trendline shimmer synced to "slope is 0.25"
    s2 = by_id["scene2_baseline"]
    slope_t = s2["vo_start"] + (s2["vo_end"] - s2["vo_start"]) * 0.50
    mix_into(out_l, out_r, synth_shimmer(1.30), slope_t, gain=0.16, pan=0.0)
    sfx_events.append({"sfx": "shimmer", "t": round(slope_t, 3)})

    # Scene 3 zoom-in whoosh
    s3 = by_id["scene3_twist_intro"]
    mix_into(out_l, out_r, synth_whoosh(0.55, reverse=False, pitch_lo=180, pitch_hi=1100), s3["scene_start"], gain=0.17, pan=0.0)
    sfx_events.append({"sfx": "zoom_in_whoosh", "t": s3["scene_start"]})

    # Team pops (ascending harmonic pitch!)
    s3_neb = by_id["scene3_nebraska"]
    s3_psu = by_id["scene3_pennst"]
    s3_tamu = by_id["scene3_tamu"]
    mix_into(out_l, out_r, synth_pop(440.0), s3_neb["vo_start"] + 0.04, gain=0.22, pan=-0.18)
    mix_into(out_l, out_r, synth_pop(554.37), s3_psu["vo_start"] + 0.04, gain=0.22, pan=0.16)
    # Light riser right before Texas A&M reveal
    riser_t = max(0.0, s3_tamu["vo_start"] - 0.85)
    mix_into(out_l, out_r, synth_riser(0.95), riser_t, gain=0.13, pan=0.0)
    mix_into(out_l, out_r, synth_pop(659.25, dur=0.18), s3_tamu["vo_start"] + 0.16, gain=0.25, pan=0.06)
    sfx_events.append({"sfx": "pop_nebraska", "t": round(s3_neb["vo_start"] + 0.04, 3)})
    sfx_events.append({"sfx": "pop_pennst", "t": round(s3_psu["vo_start"] + 0.04, 3)})
    sfx_events.append({"sfx": "riser+pop_tamu", "t": round(s3_tamu["vo_start"] + 0.16, 3)})

    # Scene 4 reverse whoosh zoom-out
    s4 = by_id["scene4_insight"]
    mix_into(out_l, out_r, synth_whoosh(0.58, reverse=True, pitch_lo=200, pitch_hi=1250), s4["scene_start"], gain=0.17, pan=0.0)
    sfx_events.append({"sfx": "zoom_out_whoosh", "t": s4["scene_start"]})

    # Scene 5 gentle accent chime on CTA
    s5 = by_id["scene5_cta"]
    mix_into(out_l, out_r, synth_pop(587.33, dur=0.22), s5["scene_start"] + 0.08, gain=0.14, pan=0.0)

    # Gentle soft limiter so peak <= 0.94
    peak = max(max((abs(x) for x in out_l), default=0.0), max((abs(x) for x in out_r), default=0.0))
    if peak > 0.94:
        g = 0.94 / peak
        out_l = [x * g for x in out_l]
        out_r = [x * g for x in out_r]

    master_wav = os.path.join(AUDIO_DIR, "master_mix.wav")
    write_wav_stereo(master_wav, out_l, out_r)

    timeline = {
        "total_duration": total_dur,
        "sample_rate": SR,
        "has_vo": not args.no_vo,
        "voice": cfg["voice"] if not args.no_vo else None,
        "scenes": timeline_scenes,
        "sfx_events": sfx_events,
    }
    tl_path = os.path.join(AUDIO_DIR, "timeline.json")
    with open(tl_path, "w") as f:
        json.dump(timeline, f, indent=2)

    print(f"Total duration: {total_dur:.3f}s")
    for ts in timeline_scenes:
        print(f"  {ts['id']:20s}: {ts['scene_start']:6.2f}s -> {ts['scene_end']:6.2f}s  (VO {ts['vo_start']:.2f}-{ts['vo_end']:.2f}s)")
    print(f"Wrote {master_wav} and {tl_path}")


if __name__ == "__main__":
    main()
