#!/bin/sh
# Records 30 s of the page with Playwright from 16 s into the intro (rotozoomer,
# tunnel with the source split, metaballs, landscape) and lays the soundtrack under it.
# Needs tools/serve.rb on :8099. Output: media/ruby-scene-playwright.mp4
set -e
cd "$(dirname "$0")/.."
B=${BUILD:-/tmp/spinel-promo-ruby-demoscene}
START=${START:-16}; SECS=${SECS:-30}
rm -rf "$B/rec"; mkdir -p media
NODE_PATH=/usr/local/lib/node_modules node tools/record.mjs http://127.0.0.1:8099/ "$B/rec" $SECS $START
ruby tools/wav.rb "$B/soundtrack.wav"
V=$(ruby -rjson -e 'puts JSON.parse(File.read(ARGV[0]))["video"]' "$B/rec/record.json")
C=$(ruby -rjson -e 'puts JSON.parse(File.read(ARGV[0]))["clickAt"] + 0.05' "$B/rec/record.json")
ffmpeg -v error -y -ss "$C" -i "$V" -ss "$START" -i "$B/soundtrack.wav" -t $((SECS - 1)) -map 0:v -map 1:a \
  -c:v libx264 -crf 20 -preset slow -pix_fmt yuv420p -c:a aac -b:a 160k -movflags +faststart media/ruby-scene-playwright.mp4
ls -l media/ruby-scene-playwright.mp4
