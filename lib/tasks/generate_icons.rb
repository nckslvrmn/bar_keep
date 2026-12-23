require "fileutils"
require "pathname"
require "vips"

output = Pathname(ARGV.fetch(0))
source = Vips::Image.svgload(output.join("icon.svg").to_s, scale: 2)

[ 120, 152, 180, 192, 512 ].each do |size|
  source.thumbnail_image(size).pngsave(output.join("icon-#{size}.png").to_s, strip: true)
end
FileUtils.cp(output.join("icon-192.png"), output.join("icon.png"))

# ICO supports embedded PNGs. The 6-byte directory and 16-byte entry precede the PNG.
png = source.thumbnail_image(32).pngsave_buffer(strip: true)
directory = [ 0, 1, 1 ].pack("v3")
entry = [ 32, 32, 0, 0, 1, 32, png.bytesize, 22 ].pack("C4v2V2")
output.join("favicon.ico").binwrite(directory + entry + png)
