#!/usr/bin/env bash
set -euo pipefail

# One-command pipeline to rebuild the 9:16 social media Reel MP4.
# Usage:
#   ./video/make_video.sh                  # default macOS Samantha VO + music + SFX
#   ./video/make_video.sh --use-existing-vo # use your custom clips in video/audio/vo_clips/
#   ./video/make_video.sh --no-vo          # music + SFX only (record VO in CapCut/IG)
#   ./video/make_video.sh --music path.wav # swap in your own background music track

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VIDEO_DIR="$ROOT_DIR/video"
BIN="$VIDEO_DIR/.render_reel"

echo "1) Building audio mix and timeline..."
python3 "$VIDEO_DIR/build_audio.py" "$@"

echo "2) Compiling native macOS Swift renderer..."
swiftc -O -module-cache-path /tmp/swift_module_cache "$VIDEO_DIR/render_reel.swift" -o "$BIN"

echo "3) Rendering 1080x1920 H.264 MP4..."
"$BIN" \
  "$ROOT_DIR/volleyball_regression_reel_2025.png" \
  "$VIDEO_DIR/audio/timeline.json" \
  "$VIDEO_DIR/audio/master_mix.wav" \
  "$VIDEO_DIR/who_beats_the_serving_curve_2025.mp4"

rm -f "$BIN"
echo "Finished: $VIDEO_DIR/who_beats_the_serving_curve_2025.mp4"
