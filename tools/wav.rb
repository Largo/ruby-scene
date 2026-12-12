# Writes intro.rb's soundtrack to a WAV with CRuby (the same samples the page plays),
# and prints peak, RMS and clipped-sample counts: ruby tools/wav.rb out.wav
require_relative "../intro"
setup
out = Array.new(ROW, 0)
all = []
r = 0
while r < SONG_ROWS
  song_row(r, out)
  all.concat(out)
  r += 1
end
peak = all.map(&:abs).max
rms = Math.sqrt(all.sum { |s| s * s } / all.size.to_f)
clip = all.count { |s| s.abs >= 32767 }
warn "samples #{all.size} peak #{peak} rms #{rms.round} clipped #{clip}"
data = all.pack("s<*")
File.binwrite(ARGV[0], ["RIFF", 36 + data.bytesize, "WAVE", "fmt ", 16, 1, 1, RATE, RATE * 2, 2, 16, "data", data.bytesize].pack("a4Va4a4VvvVVvva4V") + data)
