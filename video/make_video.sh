#!/usr/bin/env bash
set -euo pipefail

# One-command pipeline to rebuild the 8-bit NES 9:16 Instagram Reel MP4
# AND matching 8-bit static scoreboard chart PNGs.
#
# Usage:
#   ./video/make_video.sh                          # default VO + 134 BPM chiptune + retro SFX
#   ./video/make_video.sh --voice Daniel --rate 212 # MLB-style British arcade announcer
#   ./video/make_video.sh --use-existing-vo        # custom clips in video/audio/vo_clips/<beat_id>.*
#   ./video/make_video.sh --no-vo                  # chiptune + SFX only
#   ./video/make_video.sh --music path/to/song.wav # swap background track

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VIDEO_DIR="$ROOT_DIR/video"
BIN="$VIDEO_DIR/.render_nes_vb"

echo "1) Building 8-bit chiptune audio mix & timeline..."
python3 "$VIDEO_DIR/build_audio.py" "$@"

echo "2) Compiling native macOS 8-bit NES renderer..."
swiftc -O -parse-as-library -module-cache-path /tmp/swift_module_cache \
  "$VIDEO_DIR/NESCore.swift" \
  "$VIDEO_DIR/VBVolleyballSprites.swift" \
  "$VIDEO_DIR/RenderNESVolleyball.swift" \
  -o "$BIN"

echo "3) Exporting matching 8-bit scoreboard chart PNGs..."
"$BIN" --export-charts "$VIDEO_DIR/chart_data.json" "$ROOT_DIR"

echo "4) Rendering 1080x1920 (270x480 x 4) 8-bit MP4..."
"$BIN" \
  "$VIDEO_DIR/chart_data.json" \
  "$VIDEO_DIR/audio/timeline.json" \
  "$VIDEO_DIR/audio/master_mix.wav" \
  "$VIDEO_DIR/who_beats_the_serving_curve_2025.mp4"

rm -f "$BIN"
echo "Finished: $VIDEO_DIR/who_beats_the_serving_curve_2025.mp4"
