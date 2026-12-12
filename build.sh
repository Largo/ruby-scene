#!/bin/sh
# Builds RUBY//SCENE for the browser and for node.
#   ./build.sh            -> site/ (index.html, scene.js, scene.wasm, intro.rb, sizes.json)
#   MODE=raise ./build.sh -> Integer overflow raises instead of wrapping (a check build)
# Needs: docker with emscripten/emsdk:4.0.23, a built Spinel (SPINEL=path), CRuby for tools.
set -e
cd "$(dirname "$0")"
HERE=$PWD
SP=${SPINEL:-/root/workspace/rubyos/vendor/spinel}
B=${BUILD:-/tmp/spinel-promo-ruby-demoscene}
MODE=${MODE:-wrap}
RTOPT=${RTOPT:--Oz}
MODEDEF=$(echo "$MODE" | tr a-z A-Z)
mkdir -p "$B/gen" "$HERE/site"
[ -f "$B/rt$RTOPT/rt.a" ] || docker run --rm -e OPT_LEVEL=$RTOPT -v "$SP":/sp:ro -v "$B":/b -v "$HERE":/p \
  emscripten/emsdk:4.0.23 sh /p/tools/build-rt.sh
"$SP/spinel" intro.rb -c -o "$B/gen/bench.c" --force --int-overflow "$MODE" >/dev/null
"$SP/spinel" web.rb -c -o "$B/gen/web.c" --force --int-overflow "$MODE" -D WEB >/dev/null
docker run --rm -v "$SP":/sp:ro -v "$B":/b -v "$HERE":/p -w /b/gen emscripten/emsdk:4.0.23 sh -c "
set -e
INC='-I/sp/lib -I/sp/lib/regexp -I/sp/lib/regexp/shim'
CF='-Oz -w -ffp-contract=off -sSUPPORT_LONGJMP=wasm -fwasm-exceptions -DSP_INT_OVERFLOW_MODE_$MODEDEF'
LF='-sALLOW_MEMORY_GROWTH -sINITIAL_MEMORY=32MB -sSTACK_SIZE=1MB -Wl,--gc-sections -sMODULARIZE -sEXPORT_ES6 -sMALLOC=emmalloc'
# the page's module: web.rb + host.c, entry points for JS
emcc \$CF \$INC web.c /p/web/host.c /p/web/ucontext_stub.c /b/rt$RTOPT/rt.a -lm \$LF -sENVIRONMENT=web \
  -sEXPORTED_FUNCTIONS=_main,_rs_frame,_rs_screen,_rs_tape,_rs_tape_len -sEXPORTED_RUNTIME_METHODS=HEAPU8,HEAP16 \
  -sINCOMING_MODULE_JS_API=print,printErr --closure 1 \
  -sFILESYSTEM=0 -sERROR_ON_UNDEFINED_SYMBOLS=0 -o /b/gen/scene.mjs
# (FILESYSTEM=0 leaves the runtime's file and socket syscalls without their JS side;
#  the page module never reaches them: web.rb does no I/O, and the bench is pruned by -D WEB)
# the bench: intro.rb alone, --bench N from the command line (node) or Module.arguments (browser)
emcc \$CF \$INC bench.c /p/web/ucontext_stub.c /b/rt$RTOPT/rt.a -lm \$LF -sENVIRONMENT=web,node \
  -sINCOMING_MODULE_JS_API=arguments,print,printErr -o /b/gen/bench.mjs
"
cp "$B/gen/scene.mjs" "$B/gen/scene.wasm" "$B/gen/bench.mjs" "$B/gen/bench.wasm" site/
cp intro.rb web/index.html web/bench.html site/ 2>/dev/null || true
ruby tools/sizes.rb site > site/sizes.json
cat site/sizes.json
