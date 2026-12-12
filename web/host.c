/* The machine RUBY//SCENE runs on: a 320x200 screen and a tape of samples.
   Ruby (web.rb) computes both; this file only converts its Integer arrays
   into the bytes the canvas and the AudioBuffer want. */
#include <emscripten.h>
#include <stdint.h>
#include <stdlib.h>

static int (*frame_fn)(int);
static uint32_t screen[320 * 200];
static int16_t *tape;
static int tape_len, tape_cap;

void rs_register(int (*f)(int)) { frame_fn = f; }

void rs_present(const int64_t *px, int n) {
  for (int i = 0; i < n; i++) {
    uint32_t c = (uint32_t)px[i];
    screen[i] = 0xFF000000u | ((c & 0xFF) << 16) | (c & 0xFF00) | ((c >> 16) & 0xFF);
  }
}

void rs_audio(const int64_t *s, int n) {
  if (tape_len + n > tape_cap) {
    tape_cap = (tape_len + n) * 2;
    tape = realloc(tape, tape_cap * sizeof *tape);
  }
  for (int i = 0; i < n; i++) tape[tape_len++] = (int16_t)s[i];
}

EMSCRIPTEN_KEEPALIVE int rs_frame(int t) { return frame_fn(t); }
EMSCRIPTEN_KEEPALIVE uint32_t *rs_screen(void) { return screen; }
EMSCRIPTEN_KEEPALIVE int16_t *rs_tape(void) { return tape; }
EMSCRIPTEN_KEEPALIVE int rs_tape_len(void) { return tape_len; }
