# 2025 NCAA D1 Women's Volleyball Serving Analysis

Quantitative risk-reward analysis of serving aggressiveness across all **348 NCAA Division I women's volleyball teams** in the 2025–2026 season—comparing **Service Errors per Set** against **Aces per Set** via quadrant profiling, OLS regression, and residual analysis—along with a native macOS pipeline that renders a **9:16 vertical social media video** (`1080×1920`, H.264 MP4).

## Key Findings

- **National Baseline (`N = 348`):** D1 teams averaged **2.14 service errors/set** and **1.48 aces/set**.
- **Linear Trend:** `Aces/Set = 0.248 × (Errors/Set) + 0.950` (`y = 0.25x + 0.95`, `R² = 0.20`). On average, D1 teams trade roughly **4.02 missed serves per set** for **1 additional ace per set**.
- **Only 20% of ace variance** is explained by error rate alone, highlighting the role of serve quality, opponent serve-receive passing, and out-of-system pressure.

### Benchmark Team Comparison

| Team | Conference | Errors/Set | Aces/Set | Expected Aces/Set | Residual |
| --- | --- | ---: | ---: | ---: | ---: |
| **Minnesota** | Big Ten | 2.14 | 1.68 | 1.48 | **+0.20** |
| **Nebraska** (#1 Seed) | Big Ten | 1.97 | 1.32 | 1.44 | **-0.12** |
| **Penn St.** (#25) | Big Ten | 2.85 | 1.40 | 1.66 | **-0.26** |
| **Texas A&M** (2025 Champ) | SEC | 2.79 | 1.33 | 1.64 | **-0.31** |

> Raw ace residuals do not adjust for opponent serve-receive quality or in-system vs. out-of-system disruption. See `Final Analysis.ipynb` for limitations and next steps using rally-level data.

## Repository Contents

- `wvb_teamseason_div1_2025.csv` — 2025–2026 NCAA D1 team season statistics (348 teams)
- `Serving Analysis.ipynb` — Exploratory analysis and dark-theme 9:16 social media chart generation
- `Final Analysis.ipynb` — Minnesota benchmark report (also exported as `Final Analysis.html` and `Final Analysis.pdf`)
- `volleyball_regression_reel_2025.png` — Primary 9:16 dark-theme regression chart (`1200×2134`)
- `volleyball_serving_reel_2025.png` — 9:16 dark-theme quadrant chart (`1200×2134`)
- `minnesota_serving_quadrant_2025.png` — Landscape quadrant chart with Minnesota highlighted (`2000×1200`)
- `minnesota_serving_regression_2025.png` — Landscape regression & residual chart (`2000×1200`)
- `volleyball-serving-curve-reel-production-guide.md` — Time-coded Reel/TikTok/Shorts script and style guide
- `video/` — Automated 9:16 vector video production pipeline and rendered output:
  - `video/who_beats_the_serving_curve_2025.mp4` — Final vertical Reel (`1080×1920`, `30 fps`, `71.5s`, H.264/AAC, ~32 MB)
  - `video/chart_data.json` — Precomputed team coordinates & OLS regression stats exported from `wvb_teamseason_div1_2025.csv`
  - `video/script.json` — Beat-by-beat voiceover script with deliberate emphasis pauses (`~167 WPM` speaking pace, `~139 WPM` overall)
  - `video/build_audio.py` — Synthesizes atmospheric ambient pulse + SFX, mixes beat-synced voiceover, and exports `video/audio/timeline.json` (Python stdlib only)
  - `video/render_reel.swift` — Native macOS CoreGraphics/CoreText/AVFoundation **true-vector** renderer (`Charter` + `Avenir Next`, obsidian/champagne-gold theme, no `ffmpeg` required)
  - `video/make_video.sh` — One-command build wrapper

## Running the Notebooks

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
jupyter notebook
```

## Rebuilding the Social Media Video (macOS)

Requires Python 3 and Xcode Command Line Tools (`swiftc`). No `ffmpeg` installation needed.

```bash
# Default: built-in macOS voiceover (Samantha) + synthesized ambient pulse + SFX
./video/make_video.sh

# Swap in your own voiceover: drop clips named <scene_id>.wav/.aiff/.m4a into video/audio/vo_clips/
./video/make_video.sh --use-existing-vo

# Music + SFX only (record your own voiceover in CapCut / Instagram / TikTok)
./video/make_video.sh --no-vo

# Swap in a custom background music track
./video/make_video.sh --music path/to/track.wav
```

Beat IDs for custom voiceover clips (matching `video/script.json`):
`s1_a`, `s1_b`, `s2_a`, `s2_b`, `s2_c`, `s3_intro`, `s3_neb`, `s3_psu`, `s3_tamu_a`, `s3_tamu_b`, `s4_a`, `s4_b`, `s4_c`, `s4_d`, `s5_a`, `s5_b`.
