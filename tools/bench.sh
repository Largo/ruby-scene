#!/bin/sh
# ms/frame of the same intro.rb on four engines, 3 runs each: CRuby, CRuby+YJIT,
# Spinel native, Spinel wasm32 in node and in headless Chromium. Needs ./build.sh
# done and tools/serve.rb running on :8099. Writes bench/results.txt.
cd "$(dirname "$0")/.."
N=${N:-600}
SP=${SPINEL:-/root/workspace/rubyos/vendor/spinel}
B=${BUILD:-/tmp/spinel-promo-ruby-demoscene}
mkdir -p bench "$B/native"
"$SP/spinel" intro.rb -o "$B/native/intro" --int-overflow wrap >/dev/null
OUT=bench/results.txt
{
  echo "# $(date -u +%F) $(uname -m) $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | sed 's/^ //')"
  echo "# $(ruby -v); node $(node -v); spinel $(cd "$SP" && git log -1 --format=%h); N=$N frames spread over the 64 s timeline"
  for i in 1 2 3; do
    echo "== cruby run $i";         ruby --disable-gems intro.rb --bench $N --audio
    echo "== yjit run $i";          ruby --disable-gems --yjit intro.rb --bench $N --audio
    echo "== spinel-native run $i"; "$B/native/intro" --bench $N --audio
    echo "== spinel-wasm-node run $i"; node "$B/nb.mjs" "$PWD/site/bench.mjs" --bench $N --audio
    echo "== spinel-wasm-chromium run $i"; NODE_PATH=/usr/local/lib/node_modules node tools/bench-chromium.mjs http://127.0.0.1:8099/bench.html $N
  done
} > $OUT 2>&1
ruby tools/bench-table.rb $OUT
