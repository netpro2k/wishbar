#!/usr/bin/env bash
# Renders README artwork and the app icon from the real SwiftUI views (debug build),
# then encodes the menu bar celebration as GIF + MP4 (with its actual sound mix).
# Requires ffmpeg. Outputs to docs/images and Resources/AppIcon.icns.
set -euo pipefail
cd "$(dirname "$0")/.."

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

swift build
"$(swift build --show-bin-path)/Wishbar" --render-assets "$WORK" 2>&1 | grep -v "couldn't load sound" || true

OUT=docs/images
mkdir -p "$OUT"
cp "$WORK"/hero.png "$WORK"/popover-light.png "$WORK"/popover-dark.png "$WORK"/settings-light.png "$WORK"/settings-dark.png "$OUT/"

# App icon (.icns) + a small PNG for the README.
ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$WORK/icon-1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "$WORK/icon-1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
sips -z 256 256 "$WORK/icon-1024.png" --out "$OUT/icon.png" >/dev/null

# Celebration GIF (silent) and MP4 (with sound).
FRAMES="$WORK/frames"
ffmpeg -loglevel error -y -framerate 30 -i "$FRAMES/f%04d.png" \
  -vf "fps=20,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff:max_colors=200[p];[b][p]paletteuse=dither=sierra2_4a:diff_mode=rectangle" \
  "$OUT/celebration.gif"

python3 - "$FRAMES/timeline.json" "$WORK/mix.sh" <<'PY'
import json, sys, shlex
tl = json.load(open(sys.argv[1]))
inputs, filters, labels = [], [], []
for i, e in enumerate(tl["events"]):
    inputs += ["-i", f"Resources/Sounds/{e['sound']}.wav"]
    rate = 2 ** (e["semitones"] / 12)
    ms = int(e["time"] * 1000)
    vol = e["volume"] * 0.8
    filters.append(f"[{i}:a]asetrate={int(44100*rate)},aresample=44100,volume={vol:.3f},adelay={ms}:all=1[a{i}]")
    labels.append(f"[a{i}]")
n = len(labels)
filters.append(f"{''.join(labels)}amix=inputs={n}:normalize=0:duration=longest,atrim=0:{tl['duration']}[mix]")
cmd = ["ffmpeg", "-loglevel", "error", "-y"] + inputs + ["-filter_complex", ";".join(filters), "-map", "[mix]", "-c:a", "pcm_s16le", "$WORK/mix.wav"]
open(sys.argv[2], "w").write(" ".join(shlex.quote(c) if not c.startswith("$WORK") else '"' + c + '"' for c in cmd) + "\n")
PY
WORK="$WORK" bash "$WORK/mix.sh"
ffmpeg -loglevel error -y -framerate 30 -i "$FRAMES/f%04d.png" -i "$WORK/mix.wav" \
  -c:v libx264 -pix_fmt yuv420p -crf 20 -preset slow -c:a aac -b:a 160k -shortest -movflags +faststart \
  "$OUT/celebration.mp4"

ls -lh "$OUT" Resources/AppIcon.icns
