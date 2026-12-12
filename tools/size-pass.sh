#!/bin/sh
# Size experiments on the page module (web.rb). Runs inside emscripten/emsdk:4.0.23,
# after build.sh wrote /b/gen/web.c. Prints raw and gzip -9 bytes of .wasm and .mjs per variant.
cd /b/gen
INC='-I/sp/lib -I/sp/lib/regexp -I/sp/lib/regexp/shim'
EXP='-sEXPORTED_FUNCTIONS=_main,_rs_frame,_rs_screen,_rs_tape,_rs_tape_len -sEXPORTED_RUNTIME_METHODS=HEAPU8,HEAP16 -sINCOMING_MODULE_JS_API=print,printErr'
BASE='-w -ffp-contract=off -sSUPPORT_LONGJMP=wasm -fwasm-exceptions -DSP_INT_OVERFLOW_MODE_WRAP -sALLOW_MEMORY_GROWTH -sINITIAL_MEMORY=32MB -sSTACK_SIZE=1MB -sMODULARIZE -sEXPORT_ES6 -sENVIRONMENT=web'
v() {
  name=$1; rt=$2; shift 2
  mkdir -p /b/size/$name
  if emcc $BASE $INC web.c /p/web/host.c /p/web/ucontext_stub.c /b/rt$rt/rt.a -lm $EXP "$@" -o /b/size/$name/scene.mjs 2>/b/size/$name/err.txt; then
    w=/b/size/$name/scene.wasm; j=/b/size/$name/scene.mjs
    echo "$name wasm=$(wc -c <$w)/$(gzip -9c $w | wc -c) js=$(wc -c <$j)/$(gzip -9c $j | wc -c) total_gz=$(( $(gzip -9c $w | wc -c) + $(gzip -9c $j | wc -c) ))"
  else
    echo "$name FAILED: $(grep -m2 -i error /b/size/$name/err.txt)"
  fi
}
v O2rt_O2 -O2 -O2
v O2rt_Oz -O2 -Oz
v Ozrt_Oz -Oz -Oz
v Ozrt_Oz_gc -Oz -Oz -Wl,--gc-sections
v Ozrt_Oz_gc_emmalloc -Oz -Oz -Wl,--gc-sections -sMALLOC=emmalloc
v Ozrt_Oz_gc_emmalloc_closure -Oz -Oz -Wl,--gc-sections -sMALLOC=emmalloc --closure 1
v Ozrt_Oz_nofs -Oz -Oz -Wl,--gc-sections -sMALLOC=emmalloc -sFILESYSTEM=0
v Ozrt_Oz_minrt -Oz -Oz -Wl,--gc-sections -sMALLOC=emmalloc --closure 1 -sMINIMAL_RUNTIME=0 -sSUPPORT_ERRNO=0 -sASSERTIONS=0 -sDYNAMIC_EXECUTION=0 -sTEXTDECODER=2
v Ozrt_O3 -Oz -O3 -Wl,--gc-sections -sMALLOC=emmalloc
