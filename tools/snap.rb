# Renders frames of intro.rb with CRuby into PPM files: ruby tools/snap.rb OUTDIR t1 t2 ...
require_relative "../intro"
setup
dir = ARGV.shift
ARGV.each do |a|
  t = a.to_i
  frame(t)
  File.open(File.join(dir, format("f%05d.ppm", t)), "wb") do |f|
    f.write("P6\n#{W} #{H}\n255\n")
    f.write($fb.pack("N*").bytes.each_slice(4).map { |q| q[1, 3].pack("C3") }.join)
  end
end
