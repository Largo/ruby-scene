# Median of 3 runs per engine from bench/results.txt, as a Markdown table.
runs = Hash.new { |h, k| h[k] = [] }
cur = nil
File.foreach(ARGV[0]) do |l|
  if l =~ /^== (\S+) run/ then cur = {}; runs[$1] << cur
  elsif cur && l =~ /^(\w+) (\S+)$/ then cur[$1] = $2
  end
end
med = ->(a) { a.sort[a.size / 2] }
base = med.(runs["cruby"].map { |r| r["ms_per_frame"].to_f })
puts "| engine | ms/frame | worst frame ms | setup ms | soundtrack ms | x CRuby | frame checksum | audio checksum |"
puts "|---|---:|---:|---:|---:|---:|---:|---:|"
runs.each do |eng, rs|
  m = med.(rs.map { |r| r["ms_per_frame"].to_f })
  puts "| #{eng} | #{m} | #{med.(rs.map { |r| r["worst_frame_ms"].to_f })} | #{med.(rs.map { |r| r["setup_ms"].to_f })} | " \
       "#{med.(rs.map { |r| r["audio_ms"].to_f })} | #{(base / m).round(1)} | #{rs.map { |r| r["frame_checksum"] }.uniq.join(',')} | " \
       "#{rs.map { |r| r["audio_checksum"] }.uniq.join(',')} |"
end
