# Raw and gzip -9 sizes of what the page downloads (scene.wasm + scene.mjs), and
# the ruby.wasm sizes tools/measure-rubywasm.sh recorded, for the page's badge.
require "json"
require "zlib"
dir = ARGV[0]
out = {}
%w[scene.wasm scene.mjs].each do |f|
  data = File.binread(File.join(dir, f))
  out[f] = { "raw" => data.bytesize, "gzip" => Zlib.gzip(data, level: 9).bytesize }
end
out["total"] = { "raw" => out.values.sum { |v| v["raw"] }, "gzip" => out.values.sum { |v| v["gzip"] } }
rw = File.join(__dir__, "rubywasm-size.json")
JSON.parse(File.read(rw)).each { |k, v| out[k] = v } if File.exist?(rw)
puts JSON.pretty_generate(out)
