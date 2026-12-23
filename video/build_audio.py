#!/usr/bin/env python3
"""
Beat-synced audio builder for "Who Beats the Serving Curve?" (9:16 vertical reel).

Uses only Python stdlib + macOS built-in `say` and `afconvert` (no ffmpeg required).
Each scene is composed of deliberate emphasis beats with breathing room between
phrases so key stats land cleanly around ~155-165 WPM.

Usage:
  python3 video/build_audio.py                   # macOS Samantha VO + ambient pulse + SFX
  python3 video/build_audio.py --use-existing-vo # reuse clips in video/audio/vo_clips/<beat_id>.wav
  python3 video/build_audio.py --no-vo           # music + SFX only (record VO in CapCut/IG)
  python3 video/build_audio.py --music track.wav # custom background music track

Outputs:
  video/audio/master_mix.wav   (48kHz stereo 16-bit PCM)
  video/audio/timeline.json    (exact scene, beat, and caption timings for render_reel.swift)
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


def trim_silence(samples, thresh=0.008, pad_ms=32):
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


def normalize_peak(samples, target=0.84):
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


def ensure_beat_clip(beat, voice, rate_wpm, use_existing):
    wav_path = os.path.join(VO_DIR, f"{beat['id']}.wav")
    aiff_path = os.path.join(VO_DIR, f"{beat['id']}.aiff")
    m4a_path = os.path.join(VO_DIR, f"{beat['id']}.m4a")
    if use_existing:
        for cand in (wav_path, aiff_path, m4a_path):
            if os.path.exists(cand) and os.path.getsize(cand) > 8192:
                if cand != wav_path:
                    convert_to_wav(cand, wav_path, channels=1)
                return wav_path
    if os.path.exists(aiff_path) and os.path.getsize(aiff_path) > 8192:
        convert_to_wav(aiff_path, wav_path, channels=1)
        return wav_path
    if os.path.exists(wav_path) and os.path.getsize(wav_path) > 8192:
        return wav_path
    subprocess.run(
        ["say", "-v", voice, "-r", str(rate_wpm), "-o", aiff_path, beat["text"]],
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


def synth_whoosh(dur=0.52, reverse=False, pitch_lo=180, pitch_hi=1150):
    rng = random.Random(42 if not reverse else 99)
    n = int(dur * SR)
    out = [0.0] * n
    lp = 0.0
    bp = 0.0
    for i in range(n):
        t = i / n
        u = (1.0 - t) if reverse else t
        env = math.sin(math.pi * t) ** 1.5
        cutoff = pitch_lo + (pitch_hi - pitch_lo) * (u ** 1.65)
        alpha = min(0.95, 2.0 * math.pi * cutoff / SR)
        noise = rng.uniform(-1.0, 1.0)
        lp += alpha * (noise - lp)
        bp = 0.86 * bp + 0.14 * (noise - lp)
        out[i] = (0.72 * lp + 0.28 * bp) * env
    return normalize_peak(out, 0.50)


def synth_bass_hit(dur=0.65):
    n = int(dur * SR)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        freq = 86.0 * math.exp(-t * 4.5) + 42.0
        phase += 2.0 * math.pi * freq / SR
        env = math.exp(-t * 5.2) * min(1.0, t / 0.006)
        out[i] = math.tanh(1.5 * math.sin(phase)) * env
    return normalize_peak(out, 0.68)


def synth_chime_pop(freq=440.0, dur=0.38):
    """Warm, refined glass-marimba chime pop (luxurious, never harsh)."""
    n = int(dur * SR)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.005) * math.exp(-t * 10.5)
        s = (
            math.sin(2.0 * math.pi * freq * t)
            + 0.28 * math.sin(2.0 * math.pi * (freq * 2.0) * t) * math.exp(-t * 14.0)
            + 0.10 * math.sin(2.0 * math.pi * (freq * 3.0) * t) * math.exp(-t * 22.0)
        )
        out[i] = s * env
    return normalize_peak(out, 0.56)


def synth_riser(dur=1.45):
    rng = random.Random(7)
    n = int(dur * SR)
    out = [0.0] * n
    phase = 0.0
    lp = 0.0
    for i in range(n):
        u = i / n
        env = (u ** 2.2) * math.sin(math.pi * min(1.0, (1.0 - u) * 9.0))
        freq = 196.0 * (2.0 ** (u * 1.25))
        phase += 2.0 * math.pi * freq / SR
        cutoff = 320.0 + 2800.0 * (u ** 2.1)
        alpha = min(0.95, 2.0 * math.pi * cutoff / SR)
        lp += alpha * (rng.uniform(-1.0, 1.0) - lp)
        out[i] = (0.48 * math.sin(phase) + 0.52 * lp) * env
    return normalize_peak(out, 0.40)


def synth_shimmer(dur=1.65):
    """Warm champagne harmonic sweep synced to the regression line draw."""
    n = int(dur * SR)
    out = [0.0] * n
    freqs = [440.0, 554.37, 659.25, 880.0]  # A4, C#5, E5, A5 warm maj7 sheen
    for i in range(n):
        u = i / n
        t = i / SR
        env = math.sin(math.pi * u) ** 1.35
        s = 0.0
        for k, f in enumerate(freqs):
            local = max(0.0, u - k * 0.11)
            if local > 0:
                s += math.sin(2.0 * math.pi * f * t) * math.exp(-local * 2.1) * 0.25
        out[i] = s * env
    return normalize_peak(out, 0.34)


def synth_music_bed(total_dur, bpm=92.0):
    """Refined atmospheric ambient pulse (slower, warmer, editorial sports-doc vibe)."""
    n = int(total_dur * SR)
    left = [0.0] * n
    right = [0.0] * n
    beat = 60.0 / bpm
    bar = beat * 4.0
    # Lush editorial chord progression: Am9 -> Fmaj9 -> Cmaj9 -> G6
    chords = [
        [220.00, 246.94, 261.63, 329.63],  # Am9
        [174.61, 220.00, 261.63, 329.63],  # Fmaj7
        [130.81, 196.00, 246.94, 293.66],  # Cmaj9
        [196.00, 246.94, 293.66, 329.63],  # G6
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

        fade_in = min(1.0, t / 0.55)
        fade_out = min(1.0, max(0.0, (total_dur - t) / 2.4))
        fade = fade_in * (fade_out ** 1.4)

        # Warm slow stereo pad
        pad_l = 0.0
        pad_r = 0.0
        c_env = 0.72 + 0.28 * (0.5 - 0.5 * math.cos(2.0 * math.pi * (bar_pos / bar)))
        for k, f in enumerate(chords[ch_idx]):
            det = 0.30 * (k - 1.5)
            pad_l += math.sin(2.0 * math.pi * (f - det) * t) * 0.12
            pad_r += math.sin(2.0 * math.pi * (f + det) * t) * 0.12
        pad_l *= c_env
        pad_r *= c_env

        # Soft deep bass note on beat 1 and beat 3
        half_pos = t % (beat * 2.0)
        b_env = min(1.0, half_pos / 0.025) * math.exp(-half_pos * 1.9)
        bass = math.sin(2.0 * math.pi * roots[ch_idx] * t) * b_env * 0.24

        # Subtle heartbeat kick on beats 1 and 3
        kick = 0.0
        if beat_idx % 2 == 0 and beat_pos < 0.26:
            kf = 76.0 * math.exp(-beat_pos * 22.0) + 44.0
            kick = math.sin(2.0 * math.pi * kf * beat_pos) * math.exp(-beat_pos * 16.0) * 0.20

        # Delicate felt-piano / harp eighth-note pulse
        eighth = beat * 0.5
        e_idx = int(t / eighth)
        e_pos = t - e_idx * eighth
        note = chords[ch_idx][e_idx % len(chords[ch_idx])] * (2.0 if (e_idx % 8) >= 4 else 1.0)
        p_env = min(1.0, e_pos / 0.010) * math.exp(-e_pos * 6.5)
        pluck = (math.sin(2.0 * math.pi * note * t) + 0.12 * math.sin(4.0 * math.pi * note * t)) * p_env * 0.070
        p_pan = 0.32 if (e_idx % 2 == 0) else -0.32

        # Whisper-soft brushed shaker on offbeats
        hat = 0.0
        if (e_idx % 2 == 1) and e_pos < 0.055:
            noise = rng.uniform(-1.0, 1.0)
            lp_hat = 0.72 * lp_hat + 0.28 * noise
            hat = (noise - lp_hat) * math.exp(-e_pos * 68.0) * 0.042

        left[i] = (pad_l + bass + kick + hat + pluck * (1.0 - p_pan * 0.5)) * fade
        right[i] = (pad_r + bass + kick + hat + pluck * (1.0 + p_pan * 0.5)) * fade

    return left, right


def build_vo_envelope(vo_track, window_ms=55):
    win = max(1, int(SR * window_ms / 1000))
    n = len(vo_track)
    env = [0.0] * n
    acc = 0.0
    for i in range(n):
        v = abs(vo_track[i])
        acc += (v - acc) * (1.0 / win)
        env[i] = min(1.0, acc * 7.5)
    return env


def make_caption_chunks(text, start_sec, end_sec, max_words=4):
    """Split a single beat caption into balanced, calm 2-4 word phrases."""
    words = text.split()
    chunks = []
    i = 0
    while i < len(words):
        rem = len(words) - i
        if rem == 5:
            take = 3
        elif rem <= max_words:
            take = rem
        else:
            take = 3 if rem % 3 == 0 else max_words
        group = words[i:i+take]
        for j, w in enumerate(group[:-1]):
            if w.endswith((".", "?", "!", ",", "—")):
                group = group[:j+1]
                break
        chunks.append(" ".join(group))
        i += len(group)
    dur = max(0.25, end_sec - start_sec)
    weights = [max(2.5, len(c.replace(" ", "")) + 2.5) for c in chunks]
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
    parser.add_argument("--no-vo", action="store_true", help="Export music + SFX only")
    parser.add_argument("--use-existing-vo", action="store_true", help="Reuse clips in video/audio/vo_clips/")
    parser.add_argument("--music", default=None, help="Optional custom background music track")
    args = parser.parse_args()

    os.makedirs(VO_DIR, exist_ok=True)
    with open(SCRIPT_PATH) as f:
        cfg = json.load(f)

    timeline_scenes = []
    beat_audio = {}
    beat_map = {}
    cursor = 0.0
    total_words = 0
    total_speech_sec = 0.0

    for s in cfg["scenes"]:
        scene_start = cursor
        cursor += s.get("lead_pause", 0.15)
        scene_beats = []
        scene_captions = []
        vo_start = None
        vo_end = None

        for b in s["beats"]:
            wav_path = ensure_beat_clip(b, cfg["voice"], cfg["rate_wpm"], args.use_existing_vo)
            samples = normalize_peak(trim_silence(read_wav_mono(wav_path)), 0.85)
            dur = len(samples) / SR
            b_start = cursor
            b_end = b_start + dur
            if vo_start is None:
                vo_start = b_start
            vo_end = b_end

            beat_audio[b["id"]] = samples
            b_info = {
                "id": b["id"],
                "text": b["text"],
                "start": round(b_start, 3),
                "end": round(b_end, 3),
                "pause_after": b.get("pause_after", 0.35),
            }
            scene_beats.append(b_info)
            beat_map[b["id"]] = b_info
            scene_captions.extend(make_caption_chunks(b.get("caption", b["text"]), b_start, b_end))

            total_words += len(b.get("caption", b["text"]).split())
            total_speech_sec += dur
            cursor = b_end + b.get("pause_after", 0.35)

        scene_end = cursor
        timeline_scenes.append({
            "id": s["id"],
            "label": s["label"],
            "scene_start": round(scene_start, 3),
            "vo_start": round(vo_start, 3),
            "vo_end": round(vo_end, 3),
            "scene_end": round(scene_end, 3),
            "beats": scene_beats,
            "captions": scene_captions,
        })

    total_dur = round(cursor, 3)
    n_samples = int(math.ceil(total_dur * SR))
    vo_mono = [0.0] * n_samples
    for b_id, b_info in beat_map.items():
        idx0 = int(b_info["start"] * SR)
        for i, x in enumerate(beat_audio[b_id]):
            if idx0 + i < n_samples:
                vo_mono[idx0 + i] += x

    out_l = [0.0] * n_samples
    out_r = [0.0] * n_samples

    if args.music:
        tmp_music = os.path.join(AUDIO_DIR, "_music_converted.wav")
        convert_to_wav(args.music, tmp_music, channels=1)
        m = normalize_peak(read_wav_mono(tmp_music), 0.7)
        os.remove(tmp_music)
        bed_l = [m[i % len(m)] for i in range(n_samples)]
        bed_r = list(bed_l)
    else:
        bed_l, bed_r = synth_music_bed(total_dur, bpm=92.0)

    vo_env = build_vo_envelope(vo_mono) if not args.no_vo else [0.0] * n_samples
    base_music_gain = 0.22 if args.no_vo else 0.125  # warm, understated bed
    for i in range(n_samples):
        duck = 1.0 - 0.44 * vo_env[i]
        out_l[i] += bed_l[i] * base_music_gain * duck
        out_r[i] += bed_r[i] * base_music_gain * duck

    if not args.no_vo:
        for i in range(n_samples):
            out_l[i] += vo_mono[i] * 0.90
            out_r[i] += vo_mono[i] * 0.90

    # Synced luxury SFX cues
    mix_into(out_l, out_r, synth_bass_hit(0.65), 0.0, gain=0.25, pan=0.0)
    mix_into(out_l, out_r, synth_whoosh(0.52, reverse=False), 0.02, gain=0.13, pan=0.0)

    # Shimmer synced to regression line draw ("Across the whole country, the slope is 0.25")
    mix_into(out_l, out_r, synth_shimmer(1.65), beat_map["s2_b"]["start"] - 0.15, gain=0.15, pan=0.0)

    # Zoom-in whoosh on Scene 3 intro
    by_id = {s["id"]: s for s in timeline_scenes}
    mix_into(out_l, out_r, synth_whoosh(0.65, reverse=False, pitch_lo=160, pitch_hi=1000), by_id["scene3_twist_intro"]["scene_start"], gain=0.14, pan=0.0)

    # Warm ascending glass-chime pops (F#4 -> A4 -> C#5) for the 3 featured teams
    mix_into(out_l, out_r, synth_chime_pop(369.99), beat_map["s3_neb"]["start"] + 0.02, gain=0.17, pan=-0.20)
    mix_into(out_l, out_r, synth_chime_pop(440.00), beat_map["s3_psu"]["start"] + 0.02, gain=0.17, pan=0.18)
    # Soft dramatic riser leading into Texas A&M reveal
    mix_into(out_l, out_r, synth_riser(1.40), max(0.0, beat_map["s3_tamu_b"]["start"] - 1.35), gain=0.11, pan=0.0)
    mix_into(out_l, out_r, synth_chime_pop(554.37, dur=0.52), beat_map["s3_tamu_a"]["start"] + 0.08, gain=0.19, pan=0.06)

    # Reverse whoosh zoom-out for Scene 4
    mix_into(out_l, out_r, synth_whoosh(0.68, reverse=True, pitch_lo=180, pitch_hi=1120), by_id["scene4_insight"]["scene_start"], gain=0.14, pan=0.0)

    # Warm gentle chime on CTA
    mix_into(out_l, out_r, synth_chime_pop(587.33, dur=0.55), beat_map["s5_b"]["start"] - 0.05, gain=0.14, pan=0.0)

    peak = max(max((abs(x) for x in out_l), default=0.0), max((abs(x) for x in out_r), default=0.0))
    if peak > 0.94:
        g = 0.94 / peak
        out_l = [x * g for x in out_l]
        out_r = [x * g for x in out_r]

    master_wav = os.path.join(AUDIO_DIR, "master_mix.wav")
    write_wav_stereo(master_wav, out_l, out_r)

    overall_wpm = total_words / (total_dur / 60.0)
    speaking_wpm = total_words / (total_speech_sec / 60.0)
    timeline = {
        "total_duration": total_dur,
        "sample_rate": SR,
        "has_vo": not args.no_vo,
        "voice": cfg["voice"] if not args.no_vo else None,
        "total_words": total_words,
        "speaking_wpm": round(speaking_wpm, 1),
        "overall_wpm": round(overall_wpm, 1),
        "scenes": timeline_scenes,
    }
    tl_path = os.path.join(AUDIO_DIR, "timeline.json")
    with open(tl_path, "w") as f:
        json.dump(timeline, f, indent=2)

    print(f"Total duration: {total_dur:.3f}s | Words: {total_words} | Speaking pace: {speaking_wpm:.1f} WPM | Overall (w/ pauses): {overall_wpm:.1f} WPM")
    for ts in timeline_scenes:
        print(f"  {ts['id']:20s}: {ts['scene_start']:6.2f}s -> {ts['scene_end']:6.2f}s  ({ts['scene_end']-ts['scene_start']:.2f}s)")
    print(f"Wrote {master_wav} and {tl_path}")


if __name__ == "__main__":
    main()
