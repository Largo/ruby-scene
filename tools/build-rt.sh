#!/bin/sh
# Spinel's C runtime for wasm32, compiled by emcc. Runs inside emscripten/emsdk:4.0.23
# with the Spinel checkout at /sp and the build dir at /b. OPT_LEVEL picks -Oz or -O2.
set -e
S=/sp; L=${OPT_LEVEL:--Oz}; B=/b/rt$L
mkdir -p $B/o
OPT="$L -ffp-contract=off -w -sSUPPORT_LONGJMP=wasm -fwasm-exceptions -ffunction-sections -fdata-sections"
INC="-I$S/lib -I$S/lib/regexp -I$S/lib/regexp/shim"
for o in $(emar t $S/lib/libspinel_rt.a); do
  b=${o%.o}; f=$S/lib/$b.c; [ -f "$f" ] || f=$S/lib/regexp/$b.c
  emcc $OPT $INC -c "$f" -o "$B/o/$o" &
  [ $(jobs | wc -l) -ge 8 ] && wait
done; wait
rm -f $B/rt.a; emar rcs $B/rt.a $B/o/*.o
ls -l $B/rt.a
