# Renders all 3840 frames of intro.rb with CRuby (the same Ruby the page runs) and
# pipes them, 4x nearest-neighbour upscaled, with the soundtrack, into ffmpeg:
#   ruby tools/render-video.rb soundtrack.wav out.mp4
# This is an offline render for a crisp 60 fps video, not a screen capture.
require_relative "../intro"
setup
wav, out = ARGV
cmd = ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "0rgb", "-s", "#{W}x#{H}", "-r", "60", "-i", "-",
       "-i", wav, "-vf", "scale=1280:800:flags=neighbor", "-c:v", "libx264", "-preset", "slow", "-crf", "20",
       "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart", out]
IO.popen(cmd, "wb") do |io|
  t = 0
  while t < LENGTH
    frame(t)
    io.write($fb.pack("N*"))
    t += 1
  end
end
