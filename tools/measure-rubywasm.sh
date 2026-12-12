#!/bin/sh
# Downloads @ruby/4.0-wasm-wasi from npm (no install scripts run) and records the size
# of its wasm files, raw and gzip -9, in tools/rubywasm-size.json.
set -e
D=${BUILD:-/tmp/spinel-promo-ruby-demoscene}/rubywasm
mkdir -p "$D/x"
cd "$D"
[ -f ruby-4.0-wasm-wasi-*.tgz ] || npm pack @ruby/4.0-wasm-wasi >/dev/null
tar xzf ruby-4.0-wasm-wasi-*.tgz -C x
V=$(ls ruby-4.0-wasm-wasi-*.tgz | sed 's/ruby-4.0-wasm-wasi-\(.*\)\.tgz/\1/')
OUT="$(dirname "$0")"
cd - >/dev/null
{
  echo "{"
  echo "  \"package\": \"@ruby/4.0-wasm-wasi@$V\","
  echo "  \"ruby.wasm\": {\"raw\": $(wc -c < "$D/x/package/dist/ruby.wasm"), \"gzip\": $(gzip -9c "$D/x/package/dist/ruby.wasm" | wc -c)},"
  echo "  \"ruby+stdlib.wasm\": {\"raw\": $(wc -c < "$D/x/package/dist/ruby+stdlib.wasm"), \"gzip\": $(gzip -9c "$D/x/package/dist/ruby+stdlib.wasm" | wc -c)}"
  echo "}"
} > "$OUT/rubywasm-size.json"
cat "$OUT/rubywasm-size.json"
