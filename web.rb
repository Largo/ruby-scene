# The browser's entry: intro.rb plus the four C functions of web/host.c.
# Ruby draws into $fb; host.c only copies it into the canvas's RGBA bytes.
require_relative "intro"

module Host
  ffi_callback :frame_fn, [:int], :int
  ffi_func :rs_register, [:frame_fn], :void
  ffi_func :rs_present, [:int_array, :int], :void
  ffi_func :rs_audio, [:int_array, :int], :void
end

def web_frame(t)
  code = frame(t)
  Host.rs_present($fb, N)
  code
end

setup
out = Array.new(ROW, 0)
r = 0
while r < SONG_ROWS
  song_row(r, out)
  Host.rs_audio(out, ROW)
  r += 1
end
Host.rs_register(method(:web_frame))
