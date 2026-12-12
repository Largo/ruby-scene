#!/bin/sh
# ms/frame of the same intro.rb on four engines, 3 runs each: CRuby, CRuby+YJIT,
# Spinel native, Spinel wasm32 in node and in headless Chromium, and CRuby's ruby.wasm in node. Needs ./build.sh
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
    echo "== spinel-wasm-node run $i"; node tools/node-bench.mjs site/bench.mjs --bench $N --audio
    echo "== spinel-wasm-chromium run $i"; NODE_PATH=/usr/local/lib/node_modules node tools/bench-chromium.mjs http://127.0.0.1:8099/bench.html $N
    # CRuby's own ruby.wasm (tools/measure-rubywasm.sh fetched it; npm i --ignore-scripts @ruby/wasm-wasi there)
    echo "== cruby-ruby.wasm-node run $i"; node --no-warnings tools/rubywasm-bench.mjs "$B/rubywasm/node_modules" \
      "$B/rubywasm/x/package/dist/ruby+stdlib.wasm" intro.rb $N
  done
} > $OUT 2>&1
ruby tools/bench-table.rb $OUT
