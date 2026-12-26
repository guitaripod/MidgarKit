#!/bin/bash
# Films one lap of an app's ring for the page where a friend opens a pass. Run it on a Mac with ffmpeg.
# usage: scripts/ring-lap.sh <slug> <RRGGBB> <folder>
# Writes <slug>.mp4 (HEVC, 10 bit), <slug>-h264.mp4, <slug>.jpg (the still) and <slug>-card.mp4 with <slug>-card.jpg (a share card's 1200 x 630).
set -euo pipefail

slug=$1
colour=$2
mkdir -p "$3"
folder=$(cd "$3" && pwd)
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ground="0x040508"
encode="-an -movflags +faststart -r 60 -color_primaries bt709 -color_trc bt709 -colorspace bt709"

film() {
  local width=$1 height=$2 filter=$3
  shift 3
  rm -f "$work/lap"
  mkfifo "$work/lap"
  MIDGAR_RING_LAP="$work/lap" MIDGAR_RING_COLOUR=$colour MIDGAR_RING_WIDTH=$width MIDGAR_RING_HEIGHT=$height \
    swift test --skip-build --filter MidgarRingFilmTests > "$work/log" 2>&1 &
  ffmpeg -v error -y -f rawvideo -pix_fmt bgr0 -s "${width}x${height}" -r 60 -i "$work/lap" -filter_complex "$filter" "$@"
  wait $! || { cat "$work/log"; exit 1; }
}

swift build --build-tests > "$work/log" 2>&1 || { tail -40 "$work/log"; exit 1; }

film 2160 1760 "scale=1440:-2:flags=lanczos+accurate_rnd,format=yuv420p10le,split=2[a][b];[b]format=yuv420p[c]" \
  -map "[a]" -c:v libx265 -preset slow -crf 23 -tag:v hvc1 -x265-params "log-level=error:aq-mode=3:keyint=480" $encode "$folder/$slug.mp4" \
  -map "[c]" -c:v libx264 -preset slow -crf 23 -profile:v high -x264-params "aq-mode=3:keyint=480" $encode "$folder/$slug-h264.mp4"
film 1540 1260 "color=c=$ground:s=1200x630:r=60,format=gbrp[g];[0:v]scale=770:630:flags=lanczos,format=gbrp,pad=1200:630:(ow-iw)/2:0:black[r];[g][r]blend=all_mode=screen:shortest=1,format=yuv420p" \
  -c:v libx264 -preset slow -crf 24 -profile:v high -x264-params "aq-mode=3:keyint=480" $encode "$folder/$slug-card.mp4"

ffmpeg -v error -y -i "$folder/$slug.mp4" -frames:v 1 -q:v 3 "$folder/$slug.jpg"
ffmpeg -v error -y -i "$folder/$slug-card.mp4" -frames:v 1 -q:v 3 "$folder/$slug-card.jpg"
ls -l "$folder" | awk 'NR > 1 { print $5, $9 }'
