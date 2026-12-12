# A static server for site/ with the right MIME type for .wasm and .mjs: ruby tools/serve.rb [port]
require "socket"
root = File.expand_path(ARGV[1] || "../site", ARGV[1] ? Dir.pwd : __dir__)
port = (ARGV[0] || 8099).to_i
types = { ".html" => "text/html", ".mjs" => "text/javascript", ".js" => "text/javascript", ".wasm" => "application/wasm",
          ".json" => "application/json", ".rb" => "text/plain; charset=utf-8", ".png" => "image/png", ".webm" => "video/webm", ".mp4" => "video/mp4" }
server = TCPServer.new("127.0.0.1", port)
loop do
  c = server.accept
  Thread.new(c) do |s|
    line = s.gets.to_s
    nil while (h = s.gets) && h != "\r\n"
    path = line.split[1].to_s.split("?")[0]
    path = "/index.html" if path == "/"
    f = File.join(root, File.expand_path(path, "/"))
    if File.file?(f)
      body = File.binread(f)
      s.write "HTTP/1.1 200 OK\r\nContent-Type: #{types[File.extname(f)] || 'application/octet-stream'}\r\nContent-Length: #{body.bytesize}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
      s.write body
    else
      s.write "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
    end
    s.close
  rescue StandardError
    s.close
  end
end
