// Runs an Emscripten ES module (site/bench.mjs) in node with command-line arguments:
// node tools/node-bench.mjs site/bench.mjs --bench 600 --audio
import path from 'node:path';
const [, , file, ...args] = process.argv;
await (await import(path.resolve(file))).default({ arguments: args });
