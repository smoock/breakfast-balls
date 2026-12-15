#!/usr/bin/env bash
# Run from an imported Breakfast Balls checkout. This replaces the trailer and thumbnail.
set -euo pipefail
cd "$(dirname "$0")/../../.."
src="marketing/trailer/production"
export CUT="${CUT:-/private/tmp/bbcut}"
mkdir -p "$CUT"
export NODE_PATH="$CUT/node_modules"
engine="${GODOT:-godot}"
if [ ! -d "$CUT/node_modules/@napi-rs/canvas" ]; then
  npm install --prefix "$CUT" --no-fund --no-audit --save-exact @napi-rs/canvas@1.2.1
fi

if [ "${1:-}" != "--reuse-frames" ]; then
  "$engine" --headless --path . --script "res://$src/scout.gd"
  "$engine" --path . --audio-driver Dummy --disable-vsync --quit-after 4500 \
    --fixed-fps 60 --resolution 480x270 --position 25,75 --script "res://$src/camera.gd" -- "out=$CUT/frames"
fi
python3 "$src/foley.py"
python3 "$src/mix.py"
node --expose-gc "$src/cut.cjs" poster
node --expose-gc "$src/cut.cjs" movie | ffmpeg -y -hide_banner -loglevel error \
  -f rawvideo -framerate 60 -pix_fmt rgba -s 1920x1080 -i pipe:0 \
  -vf 'scale=out_color_matrix=bt709:out_range=tv:flags=lanczos+accurate_rnd,format=yuv420p' \
  -c:v libx264 -profile:v high -level:v 4.2 -preset fast -crf 15 -pix_fmt yuv420p \
  -color_range tv -color_primaries bt709 -colorspace bt709 -color_trc bt709 -g 120 -movflags +faststart "$CUT/picture.mp4"
movie="marketing/trailer/Breakfast Balls - Launch Trailer.mp4"
ffmpeg -y -hide_banner -loglevel error -i "$CUT/picture.mp4" -i "$CUT/mix.wav" \
  -map 0:v:0 -map 1:a:0 -c:v copy -c:a aac -b:a 320k -ar 48000 -movflags +faststart \
  -metadata title="Breakfast Balls | Launch Trailer" -metadata comment="Original music - Second Serving" "$movie"
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$movie")" = 2400
ffmpeg -xerror -v error -i "$movie" -f null -
