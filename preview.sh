#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="${BMO_BUILD_DIR:-$HOME/Library/Caches/BMOFace/SwiftPM}"
swift build --scratch-path "$build" -c release --product RenderDemo
bin="$(swift build --scratch-path "$build" -c release --show-bin-path)"
"$bin/RenderDemo" reel | ffmpeg -loglevel error -y -f rawvideo -pixel_format rgba -video_size 960x720 -framerate 12 -i - -i Resources/Noire.wav -c:v libx264 -crf 15 -pix_fmt yuv420p -movflags faststart -c:a aac "Agents BMO.mp4"
ffmpeg -y -loglevel error -i "Agents BMO.mp4" -t 10 -vf 'scale=520:390:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle' -loop 0 "Agents BMO.gif"
