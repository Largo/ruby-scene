# RUBY//SCENE

A demoscene intro in which every pixel of every frame and every sample of
the soundtrack is computed by one Ruby file, [`intro.rb`](intro.rb).
[Spinel](https://github.com/matz/spinel) (matz's ahead-of-time Ruby
compiler) turns it into C, and emcc turns that C into a WebAssembly module
of **142,269 bytes gzip**, Spinel's runtime included. That's 139 KiB for the
`.wasm` and the `.js` loader together.

**Watch it: https://largo.github.io/ruby-scene/** (click to start; S shows the source, needs a browser with WebAssembly and Web Audio)

![the scenes](docs/scenes.png)

64 seconds, six scenes with crossfades: a starfield title, a plasma, a
rotozoomer over a texture drawn in Ruby, a texture-mapped tunnel, metaballs
at half resolution, and a voxel landscape over terrain generated in Ruby.
A sine scroller set in a 7x7 font defined in the source runs across the
scenes. The chip soundtrack uses square lead with echo, a square arpeggio,
triangle bass, noise drums and a falling-triangle kick, driven by a pattern
sequencer. It is rendered by Ruby into a sample buffer while the page loads,
and every visual frame is chosen from the audio clock, so picture and music
cannot drift apart.

Press **S** in the page to split the screen. The right half shows
`intro.rb` with the method that is drawing the current frame highlighted.

![split view](docs/split.png)

The same `intro.rb` runs unchanged on CRuby: `ruby intro.rb --bench 600`.

## Files

| file | what |
|---|---|
| `intro.rb` | the intro: tables, font, textures, terrain, 6 effects, scroller, compositing, synth, sequencer, `--bench` (1085 lines) |
| `web.rb` | the browser entry: `require_relative "intro"`, renders the soundtrack, registers `frame` as a C callback (26 lines) |
| `web/host.c` | copies Ruby's `$fb` (0xRRGGBB Integers) into RGBA bytes, and the samples into int16 (33 lines). It computes no pixel or sample itself. |
| `web/index.html` | click to start, the meter, the source split, the size badge |
| `web/bench.html` | `bench.wasm` (intro.rb with `--bench N --audio`) in the browser |
| `build.sh` | Spinel to C (host), then emcc in `emscripten/emsdk:4.0.23` (docker) to `site/` |
| `tools/` | runtime build, size pass, bench runner, Playwright check/recording, WAV and offline video render, local server |
| `repros/` | a Spinel bug hit on the way, minimized |
| `bench/` | raw benchmark output and fps logs |

## Build and run

```sh
./build.sh                      # Spinel at $SPINEL (default: RubyOS's pin), docker for emcc
ruby tools/serve.rb 8099 &      # site/ on http://127.0.0.1:8099/ (any static server with .wasm/.mjs types works)
# open http://127.0.0.1:8099/   -> click; S = source, H = meter, F = full screen, R = restart
```

Other commands:

```sh
ruby intro.rb --bench 600 --audio            # CRuby, also: ruby --yjit ...
spinel intro.rb -o intro && ./intro --bench 600 --audio
node tools/node-bench.mjs site/bench.mjs --bench 600 --audio   # Spinel wasm32 in node
tools/bench.sh                               # all engines, 3 runs each -> bench/results.txt + table
NODE_PATH=/usr/local/lib/node_modules node tools/check.mjs   # headless: fps, screenshots
tools/record.sh                              # Playwright recording + soundtrack -> media/
ruby tools/render-video.rb soundtrack.wav out.mp4            # offline 60 fps render (CRuby) for a crisp video
```

Build details: Spinel `ed262c00` (the pin in `/root/workspace/rubyos/vendor/spinel`),
wasm32, `--int-overflow wrap`, runtime and program at `-Oz`, `-sMALLOC=emmalloc`,
`--closure 1`, `-sFILESYSTEM=0`, `-fwasm-exceptions`. A build with
`MODE=raise ./build.sh` (raises on Integer overflow) produces the same
checksums, which shows that no product overflows the 32-bit Integer of wasm32.

## Measured numbers

Machine: Intel Xeon E3-1275 v5 (4C/8T, 3.6 GHz), Debian 13. CRuby 4.0.10, node 20.19.2,
Chromium 148 (Playwright, headless). The box is shared, so other jobs ran at the same time.

### Speed: the same intro.rb on six engines

`--bench 600 --audio` renders 600 frames spread evenly over the 64 s timeline
(so every scene and crossfade is included), times each `frame(t)` call, and
then renders the whole soundtrack (2,822,144 samples). The table shows the
median of 3 runs (`tools/bench.sh`, raw output in `bench/results.txt`).
Checksums cover every 7th pixel of every frame and every sample.

| engine | ms/frame | worst frame | soundtrack | setup (tables, textures, terrain) | frame checksum | audio checksum |
|---|---:|---:|---:|---:|---:|---:|
| CRuby 4.0.10 | 8.64 ms | 39.4 ms | 2054 ms | 430 ms | 15945611 | 12770193 |
| CRuby 4.0.10 + YJIT | 8.64 ms | 42.5 ms | 458 ms | 394 ms | 15945611 | 12770193 |
| Spinel, native x86-64 | **0.34 ms** | 1.13 ms | 58 ms | 89 ms | 15945611 | 12770193 |
| Spinel, wasm32 in node | 0.77 ms | 4.08 ms | 120 ms | 136 ms | 15945611 | 12770193 |
| Spinel, wasm32 in Chromium | **0.75 ms** | 2.70 ms | 119 ms | 111 ms | 15945611 | 12770193 |
| CRuby's ruby.wasm (@ruby/4.0-wasm-wasi 2.10.1) in node | 61.9 ms | 279 ms | 12891 ms | 4263 ms | 15945611 | 12770193 |

All six agree on both checksums. The comparisons:

- In the browser, Spinel's wasm draws a frame in 0.75 ms. CRuby compiled to
  wasm (ruby.wasm) needs 61.9 ms for the same frame, which is **82x** slower
  and too slow for 60 fps. For the soundtrack it is 0.12 s against 12.9 s,
  **108x**.
- Natively, Spinel is 25x faster than CRuby (0.34 ms against 8.64 ms).
- YJIT does not help these loops: 8.64 ms with or without it, also at
  `--yjit-call-threshold=1` and over 2400 frames. It does help the synth:
  the soundtrack takes 458 ms with YJIT and 2054 ms without.

### Size

`tools/sizes.rb` reports raw bytes and `gzip -9` bytes (`site/sizes.json`):

| what the page downloads | raw | gzip -9 |
|---|---:|---:|
| `scene.wasm` | 295,966 | 137,946 |
| `scene.mjs` (Emscripten loader, closure-compiled) | 9,200 | 4,323 |
| **total** | **305,166** | **142,269** |
| for comparison, `ruby.wasm` from @ruby/4.0-wasm-wasi 2.10.1 (no stdlib) | 17,219,023 | 5,092,027 |
| `ruby+stdlib.wasm`, the file the browser script loads by default | 32,555,374 | 10,082,145 |

The ruby.wasm sizes come from the npm tarball (`tools/measure-rubywasm.sh`),
not quoted from documentation. Against the smaller one, the whole intro is
36x smaller at gzip. The page also loads `index.html` (9.5 KB raw) and `intro.rb`
(28.8 KB raw, for the split view), which are not counted above.

How the size came down (`tools/size-pass.sh`, sizes are wasm+js gzip):

| step | total gzip |
|---|---:|
| runtime -O2, program -O2 | 198,226 |
| program -Oz | 191,804 |
| runtime -Oz too | 169,512 |
| `--gc-sections` (no change: wasm-ld already drops unused functions) | 169,512 |
| `-sMALLOC=emmalloc` | 165,322 |
| `-D WEB`: Spinel prunes the bench (puts, Float, clock) | 160,729 |
| `--closure 1` | 150,356 |
| `-sFILESYSTEM=0` (loader 12.6 KB to 4.3 KB gzip) | **142,269** |
| an extra `wasm-opt -Oz --converge` (saves about 500 bytes, not used) | |

About 232 KB of the module's 296 KB is code. Grouped by function name,
the Spinel runtime's GC is 30 KB, formatting/inspect/float to string 29 KB,
exceptions and poly values 26 KB, libc and compiler-rt 23 KB, bigint 17 KB,
regexp only 2.5 KB. The remaining ~98 KB is the program plus core
runtime. The error paths (inspect, bigint, printf) are linked even though
the intro never reaches them. Removing them would mean patching the runtime.

### Frame rate in Chromium

The page takes each frame from `AudioContext.currentTime`, calls Ruby's
`frame(t)`, and copies the result into a 320x200 canvas that CSS scales
up with `image-rendering: pixelated`.

- During the 30 s Playwright recording (`bench/fps-recording.json`), the
  meter read **60 fps every second**, except two seconds (49 and 47 fps)
  in which the source split was toggled and the layout animated. Ruby's
  frame averaged at most 2.1 ms.
- Run while other jobs loaded the box (load average about 3,
  `bench/fps-chromium-loaded.txt`), headless Chromium paced the page at a
  steady 40-46 fps. The page's own main-thread work stayed at about
  0.5 ms per frame (Ruby 0.4 ms, canvas copy 0.07 ms). An empty
  requestAnimationFrame page measured 60 fps at that time. So the cap
  comes from headless software compositing of the 1280x800 canvas under
  contention, not from the Ruby. A real browser with a GPU composites
  that for free. I did not measure one here.

### Audio sync

The soundtrack is one AudioBuffer (44.1 kHz mono, 64 s) that Ruby fills
in about 0.12 s at load. Each frame is `floor((currentTime - start - outputLatency) * 60)`,
so the picture follows the music rather than a separate clock. In the
recording, the scene clock printed on the meter matched the video timestamp
plus the start offset to within 0.1 s at 1, 9.5, 17 and 27 s. The kick
and the white downbeat flash both come from the same bar arithmetic.
The mix measured by `tools/wav.rb`: peak 31,275 of 32,767, RMS 3,521,
no clipped samples. I could not listen to it on this box.

### Videos (in `media/`, not committed)

- `media/ruby-scene-playwright.mp4`: 29 s, 1280x800, a Playwright screen
  recording of the real page (16 s to 45 s of the intro: rotozoomer,
  tunnel with the source split open, metaballs, landscape), with the
  soundtrack muxed in. Playwright records at 25 fps.
- `media/ruby-scene-full.mp4`: all 64 s at 60 fps, 1280x800. This is an
  offline render, not a screen capture: CRuby runs `intro.rb`'s
  `frame(t)` for t = 0..3839 and the pixels go straight to ffmpeg. The
  pixels and samples are the same ones the page shows (same checksums).

## How it works

- **Integer math only.** The sine table comes from Bhaskara I's
  approximation, atan2 from an octant plus a rational fit, sqrt from
  Newton's method, and the palettes are integer gradients. There is no Float,
  so libm cannot differ between engines, and every engine draws the same
  pixels. On wasm32 Spinel's `Integer` is 32 bits, so every product is kept
  under 2^31. Crossfades blend R and B in one multiply
  (`(c & 0xFF00FF) * f >> 7` with f ≤ 128 fits) and G in a second one.
- **Hot loops** are `while` loops over flat Integer arrays with
  precomputed tables. The tables are a 640x400 distance field, a tunnel
  table packing depth, angle and shade into one Integer, a metaball falloff
  indexed by squared distance, and 32-level shade and fog tables per palette.
- **Ruby calls C, and C calls Ruby** through Spinel's FFI. `web.rb`
  declares `ffi_callback :frame_fn, [:int], :int` and hands
  `method(:web_frame)` to `rs_register`. JS calls the exported
  `rs_frame(t)`, which calls the Ruby method. Ruby passes `$fb` back with
  `ffi_func :rs_present, [:int_array, :int], :void`. No JSPI or Asyncify
  is needed, and nothing waits.
- **`-D WEB`** removes the bench from the page module. Spinel folds
  `WEB = false unless defined?(WEB)` and prunes `unless WEB ... end`.

## Spinel bugs and gaps hit

1. **An uncalled method widens the types of the methods it calls**
   (`repros/dead_method_widens_callee.rb`, 10 lines). If a method has no
   caller and computes a value from its untyped parameter (`y = n + 1;
   sq(y)`), the callee `sq` is compiled with an untyped (boxed poly)
   parameter and return. Here `-D WEB` pruned the only *call* of `bench`
   but left its *definition*, so `frame`, `rgb`, the palettes and every
   effect fell to the poly path. The wasm grew from 142 KB to 255 KB gzip.
   It reproduces at `ed262c00` (2026-12-09), but not with the 2026-10-07
   build in `/root/workspace/spinel`, so it looks like a regression. The
   workaround is to put the defs inside the pruned `unless WEB` branch.
2. **`:int_array` on wasm32 copies.** The FFI type is `const int64_t *`,
   so on a 32-bit target `sp_IntArray_ffi_data` allocates a widened copy on
   every call. Here that is 512 KB per frame for the 64,000-pixel
   framebuffer. The docs describe this as by design. Its cost is inside the
   measured Ruby frame time, which still fits the budget, but a way to pass
   the native `sp_int *` (or an `IO::Buffer` fast path for bytes) would avoid
   the allocation churn.
3. **`-sFILESYSTEM=0` does not link by default.** The runtime always
   references socket and file syscalls (`$SOCKFS`, `$FS`), even in a program
   with no I/O. I link with `-sERROR_ON_UNDEFINED_SYMBOLS=0`, which is safe
   only because this module never reaches those paths. A runtime build
   without I/O would make it clean.
4. **ucontext for wasm.** The Fiber runtime pulls in
   `getcontext`/`makecontext`/`swapcontext`, which Emscripten does not
   provide. `web/ucontext_stub.c` supplies aborting stubs, since the intro
   uses no Fiber. RubyOS solves the same problem with JSPI.
5. **Error-path code takes a large share of the size.** Format/inspect/float
   printing (29 KB of code) and bigint (17 KB) stay linked, although an
   integer-only program with `--int-overflow wrap` cannot reach most of them.

## Not done or limits

- `intro.rb` is 1085 lines, above the 600-900 aimed for. The font,
  melody, palettes and scroller text are data written as source.
- The tunnel is a classic lookup-table tunnel, not a ray-marched one.
- The page was only tested in headless Chromium. Firefox, Safari and phones
  are untested.
- Nothing here has been published or pushed.
