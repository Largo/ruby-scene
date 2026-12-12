// Runs intro.rb --bench on CRuby's own ruby.wasm (@ruby/4.0-wasm-wasi) in node, through
// @ruby/wasm-wasi's DefaultRubyVM (node:wasi). The intro's source is evaluated as a string,
// with ARGV set first, so the file needs no WASI filesystem mapping.
// node tools/rubywasm-bench.mjs NODE_MODULES_DIR ruby+stdlib.wasm intro.rb N
import fs from 'node:fs';
import { createRequire } from 'node:module';
const [nm, wasmPath, introPath, n = '60'] = process.argv.slice(2);
const { DefaultRubyVM } = createRequire(nm + '/')(nm + '/@ruby/wasm-wasi/dist/cjs/node.js');
const mod = await WebAssembly.compile(fs.readFileSync(wasmPath));
const { vm } = await DefaultRubyVM(mod);
vm.eval(`require "stringio"; $out = StringIO.new; $stdout = $out; ARGV.replace(["--bench", "${n}", "--audio"])`);
vm.eval(fs.readFileSync(introPath, 'utf8'));
console.log(vm.eval('$out.string').toString().trim());
console.log('engine ' + vm.eval('RUBY_DESCRIPTION').toString());
