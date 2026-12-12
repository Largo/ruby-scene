# RUBY//SCENE -- a demoscene intro written in Ruby.
#
# Every pixel of every frame and every sample of the soundtrack below is
# computed by this file. Spinel compiles it ahead of time to C, and emcc
# turns that C into WebAssembly. The page only copies the finished frame
# to a canvas and the finished soundtrack to the sound card.
#
# The same file runs unchanged on CRuby:  ruby intro.rb --bench 240
#
# Everything is integer math (no Float), so every engine draws the very
# same pixels and the checksums printed by --bench have to agree.
# On wasm32 an Integer is 32 bits wide, so no product here may pass 2**31.

W = 320
H = 200
N = W * H
FPS = 60
BAR = 120                 # frames per bar: 120 BPM, 4/4
LENGTH = 32 * BAR         # 64 seconds
XF = 40                   # crossfade length in frames
RATE = 44100
ROW = 5512                # samples per 16th note at 120 BPM

# ---------------------------------------------------------------- tables

SINE = Array.new(1024, 0) # one turn = 1024 steps, amplitude 256

# Bhaskara I's sine approximation, in integers: no Float, no libm.
def build_sine
  i = 0
  while i < 512
    a = i * (512 - i)
    s = 4096 * a / (1310720 - 4 * a)
    SINE[i] = s
    SINE[i + 512] = -s
    i += 1
  end
end

def isin(a)
  SINE[a & 1023]
end

def icos(a)
  SINE[(a + 256) & 1023]
end

def isqrt(n)
  return 0 if n <= 0
  x = n
  y = (x + 1) / 2
  while y < x
    x = y
    y = (x + n / x) / 2
  end
  x
end

# atan2 in 1024ths of a turn, from an octant and a rational fit of atan.
def iatan2(y, x)
  ax = x.abs
  ay = y.abs
  return 0 if ax == 0 && ay == 0
  if ax >= ay
    r = ay * 1024 / ax
    a = (128 * r + 44 * (r * (1024 - r) / 1024)) / 1024
  else
    r = ax * 1024 / ay
    a = 256 - (128 * r + 44 * (r * (1024 - r) / 1024)) / 1024
  end
  a = 512 - a if x < 0
  a = 1024 - a if y < 0
  a & 1023
end

def rgb(r, g, b)
  (r << 16) | (g << 8) | b
end

# 256 colors from a list of [index, 0xRRGGBB] stops.
def gradient(stops)
  pal = Array.new(256, 0)
  k = 0
  while k + 2 < stops.size
    i0 = stops[k]
    c0 = stops[k + 1]
    i1 = stops[k + 2]
    c1 = stops[k + 3]
    i = i0
    while i <= i1
      f = (i - i0) * 256 / (i1 - i0 + 1)
      r = ((c0 >> 16) * (256 - f) + (c1 >> 16) * f) >> 8
      g = (((c0 >> 8) & 255) * (256 - f) + ((c1 >> 8) & 255) * f) >> 8
      b = ((c0 & 255) * (256 - f) + (c1 & 255) * f) >> 8
      pal[i] = rgb(r, g, b)
      i += 1
    end
    k += 2
  end
  pal
end

# 32 brightness levels of a palette: shade[level * 256 + index]
def shades(pal, fog)
  t = Array.new(32 * 256, 0)
  l = 0
  while l < 32
    i = 0
    while i < 256
      c = pal[i]
      r = ((c >> 16) * l + (fog >> 16) * (31 - l)) / 31
      g = (((c >> 8) & 255) * l + ((fog >> 8) & 255) * (31 - l)) / 31
      b = ((c & 255) * l + (fog & 255) * (31 - l)) / 31
      t[l * 256 + i] = rgb(r, g, b)
      i += 1
    end
    l += 1
  end
  t
end

PAL_PLASMA = gradient([0, 0x10002a, 40, 0x5a0f8c, 90, 0xe0206c, 130, 0xff9a3c,
                       160, 0xfff3b0, 190, 0x3ce0d0, 225, 0x1840a0, 255, 0x10002a])
PAL_FINALE = gradient([0, 0x000000, 60, 0x2a0a20, 120, 0x9c1030, 180, 0xff5a3c,
                       220, 0xffd27a, 255, 0x000000])
PAL_RUBY   = gradient([0, 0x14000a, 64, 0x6a0018, 128, 0xcc1133, 192, 0xff6070, 255, 0xffe0e8])
PAL_TUNNEL = gradient([0, 0x050010, 50, 0x30106a, 110, 0x1c80d0, 150, 0x7af0ff,
                       185, 0xffffff, 220, 0xff4fa0, 255, 0x050010])
PAL_BLOB   = gradient([0, 0x000814, 30, 0x0a2a6a, 55, 0x30c0ff, 70, 0xffffff,
                       90, 0xffd040, 150, 0xff4020, 210, 0xa00850, 255, 0x40002a])
PAL_TERR   = gradient([0, 0x061a40, 52, 0x1a5c9c, 63, 0x5ab8d8, 64, 0xd8c88c, 75, 0xb8a060,
                       76, 0x2c5a18, 140, 0x7cb43c, 160, 0x6a5a4a, 215, 0xa89888,
                       224, 0xe8e8f0, 255, 0xffffff])
PAL_COPPER = gradient([0, 0xffffff, 30, 0xffe070, 70, 0xff7020, 110, 0xd01050,
                       150, 0x6020c0, 200, 0x20a0ff, 255, 0xffffff])
SKY = 0xf0a070
TUNNEL_SHADE = shades(PAL_TUNNEL, 0x000000)
TERR_SHADE = shades(PAL_TERR, SKY)

# ---------------------------------------------------------------- the font
# 7x7 glyphs, defined right here. "/" separates the rows.

FONT_SRC = <<~GLYPHS
  A .#####./##...##/##...##/#######/##...##/##...##/##...##
  B ######./##...##/##...##/######./##...##/##...##/######.
  C .#####./##...##/##...../##...../##...../##...##/.#####.
  D #####../##..##./##...##/##...##/##...##/##..##./#####..
  E #######/##...../##...../######./##...../##...../#######
  F #######/##...../##...../######./##...../##...../##.....
  G .#####./##...##/##...../##.####/##...##/##...##/.#####.
  H ##...##/##...##/##...##/#######/##...##/##...##/##...##
  I .#####./..###../..###../..###../..###../..###../.#####.
  J ....###/.....##/.....##/.....##/##...##/##...##/.#####.
  K ##...##/##..##./##.##../####.../##.##../##..##./##...##
  L ##...../##...../##...../##...../##...../##...../#######
  M ##...##/###.###/#######/##.#.##/##...##/##...##/##...##
  N ##...##/###..##/####.##/##.####/##..###/##...##/##...##
  O .#####./##...##/##...##/##...##/##...##/##...##/.#####.
  P ######./##...##/##...##/######./##...../##...../##.....
  Q .#####./##...##/##...##/##...##/##.#.##/##..##./.###.##
  R ######./##...##/##...##/######./##.##../##..##./##...##
  S .#####./##...##/##...../.#####./.....##/##...##/.#####.
  T #######/..###../..###../..###../..###../..###../..###..
  U ##...##/##...##/##...##/##...##/##...##/##...##/.#####.
  V ##...##/##...##/##...##/##...##/.##.##./..###../...#...
  W ##...##/##...##/##...##/##.#.##/#######/###.###/##...##
  X ##...##/##...##/.##.##./..###../.##.##./##...##/##...##
  Y ##...##/##...##/.##.##./..###../..###../..###../..###..
  Z #######/....##./...##../..##.../.##..../##...../#######
  0 .#####./##...##/##..###/##.#.##/###..##/##...##/.#####.
  1 ..###../.####../..###../..###../..###../..###../.#####.
  2 .#####./##...##/.....##/..####./.##..../##...../#######
  3 .#####./##...##/.....##/..####./.....##/##...##/.#####.
  4 ...###./..####./.##.##./##..##./#######/....##./....##.
  5 #######/##...../######./.....##/.....##/##...##/.#####.
  6 .#####./##...../##...../######./##...##/##...##/.#####.
  7 #######/.....##/....##./...##../..##.../..##.../..##...
  8 .#####./##...##/##...##/.#####./##...##/##...##/.#####.
  9 .#####./##...##/##...##/.######/.....##/.....##/.#####.
  . ......./......./......./......./......./.##..../.##....
  , ......./......./......./......./.##..../.##..../##.....
  ! ..##.../..##.../..##.../..##.../..##.../......./..##...
  ? .#####./##...##/....##./...##../...##../......./...##..
  / .....##/....##./...##../..##.../.##..../##...../#......
  - ......./......./......./#######/......./......./.......
  : ......./.##..../.##..../......./.##..../.##..../.......
  ' ..##.../..##.../.##..../......./......./......./.......
  ( ...##../..##.../.##..../.##..../.##..../..##.../...##..
  ) ..##.../...##../....##./....##./....##./...##../..##...
  + ......./..##.../..##.../######./..##.../..##.../.......
  * ......./.#####./#######/.#####./..###../...#.../.......
  % ##...##/##..##./...##../..##.../.##..../##..##./#...##.
GLYPHS

FONT = Array.new(64 * 8, 0) # FONT[(code - 32) * 8 + row], bit 6 = left column

def build_font
  FONT_SRC.each_line do |line|
    code = line.getbyte(0)
    row = 0
    col = 0
    i = 2
    while i < line.size
      c = line.getbyte(i)
      if c == 47 # "/"
        row += 1
        col = 0
      elsif c == 35 || c == 46 # "#" or "."
        FONT[(code - 32) * 8 + row] |= (1 << (6 - col)) if c == 35
        col += 1
      end
      i += 1
    end
  end
end

# Text, scale x scale pixels per dot, colored by row from a palette, each
# row pushed sideways by a sine (wob = how far).
def draw_text(buf, str, x0, y0, scale, pal, wob, t)
  ci = 0
  while ci < str.size
    g = (str.getbyte(ci) - 32) * 8
    row = 0
    while row < 7
      bits = FONT[g + row]
      if bits != 0
        y = y0 + row * scale
        col = 0
        while col < 7
          if (bits >> (6 - col)) & 1 == 1
            sy = 0
            while sy < scale
              yy = y + sy
              if yy >= 0 && yy < H
                c = pal[((row * scale + sy) * 64 / scale + t * 2) & 255]
                xx = x0 + ci * 8 * scale + col * scale + (isin(yy * 12 + t * 9) * wob >> 8)
                sx = 0
                while sx < scale
                  buf[yy * W + xx + sx] = c if xx + sx >= 0 && xx + sx < W
                  sx += 1
                end
              end
              sy += 1
            end
          end
          col += 1
        end
      end
      row += 1
    end
    ci += 1
  end
end

def text_width(str, scale)
  str.size * 8 * scale - scale
end

# ---------------------------------------------------------------- textures

TEX_ROTO = Array.new(65536, 0)   # 256x256 0xRRGGBB
TEX_TUNNEL = Array.new(65536, 0) # 256x256 palette indices

def build_textures
  v = 0
  while v < 256
    u = 0
    while u < 256
      x = (u ^ v) & 255
      TEX_ROTO[(v << 8) | u] = PAL_RUBY[(x >> 1) + 32]
      # tunnel: plates with bright seams
      su = u & 31
      sv = v & 63
      c = 70 + ((u * 2 ^ v) & 63)
      c = 175 if su < 2 || sv < 2
      c = 150 if su == 2 || sv == 2
      TEX_TUNNEL[(v << 8) | u] = c
      u += 1
    end
    v += 1
  end
  # the gem: a diamond of facets, then "RUBY" across it
  y = 0
  while y < 256
    x = 0
    while x < 256
      dx = (x - 128).abs
      dy = y - 112
      inside = dy >= -40 && dy < 0 && dx < 70 + dy / 2 + 20 || dy >= 0 && dx < 90 - dy * 90 / 100 && dy < 100
      if inside
        f = ((x + y * 2) / 24 + (dy < 0 ? 3 : 0)) & 3
        TEX_ROTO[(y << 8) | x] = PAL_RUBY[150 + f * 25 - (dy < 0 ? 0 : dy / 4)]
      end
      x += 1
    end
    y += 1
  end
  stamp_text(TEX_ROTO, "RUBY", 20, 214, 4, 0xfff0c0)
  stamp_text(TEX_ROTO, "SPINEL", 50, 8, 3, 0xffffff)
end

def stamp_text(tex, str, x0, y0, scale, color)
  ci = 0
  while ci < str.size
    g = (str.getbyte(ci) - 32) * 8
    row = 0
    while row < 7
      col = 0
      while col < 7
        if (FONT[g + row] >> (6 - col)) & 1 == 1
          y = 0
          while y < scale
            x = 0
            while x < scale
              px = (x0 + ci * 8 * scale + col * scale + x) & 255
              py = (y0 + row * scale + y) & 255
              tex[(py << 8) | px] = color
              x += 1
            end
            y += 1
          end
        end
        col += 1
      end
      row += 1
    end
    ci += 1
  end
end

# ---------------------------------------------------------------- geometry

DW = W * 2
DH = H * 2
DIST = Array.new(DW * DH, 0)    # distance from the center of a 640x400 field
TW = W + 120
TH = H + 80
TUN = Array.new(TW * TH, 0)     # depth | angle << 12 | shade << 20
INV = Array.new(36000, 0)       # metaball falloff by squared distance

def build_geometry
  y = 0
  while y < DH
    x = 0
    while x < DW
      dx = x - W
      dy = y - H
      DIST[y * DW + x] = isqrt(dx * dx + dy * dy) * 9
      x += 1
    end
    y += 1
  end
  y = 0
  while y < TH
    x = 0
    while x < TW
      dx = x - TW / 2
      dy = y - TH / 2
      d = isqrt(dx * dx + dy * dy)
      depth = 6144 / (d + 6)
      angle = iatan2(dy, dx) >> 2
      shade = d * 31 / 110
      shade = 31 if shade > 31
      TUN[y * TW + x] = depth | (angle << 12) | (shade << 20)
      x += 1
    end
    y += 1
  end
  i = 0
  while i < 36000
    INV[i] = 40000 / (i + 200)
    i += 1
  end
end

# ---------------------------------------------------------------- the landscape

HMAP = Array.new(65536, 0)  # heights 0..255
CMAP = Array.new(65536, 0)  # PAL_TERR indices

def noise_lattice(seed)
  r = Array.new(256, 0)
  s = seed
  i = 0
  while i < 256
    s = (s * 1103 + 12345) & 0xFFFFF
    r[i] = s & 255
    i += 1
  end
  r
end

def build_landscape
  lat = noise_lattice(7)
  y = 0
  while y < 256
    x = 0
    while x < 256
      h = 0
      cell = 64
      amp = 128
      while cell >= 4
        gx = x / cell
        gy = y / cell
        fx = (x % cell) * 256 / cell
        fy = (y % cell) * 256 / cell
        n = 256 / cell
        a = lat[(gx % n + (gy % n) * 17) & 255]
        b = lat[((gx + 1) % n + (gy % n) * 17) & 255]
        c = lat[(gx % n + ((gy + 1) % n) * 17) & 255]
        d = lat[((gx + 1) % n + ((gy + 1) % n) * 17) & 255]
        fx = fx * fx * (768 - 2 * fx) >> 16 # smoothstep
        fy = fy * fy * (768 - 2 * fy) >> 16
        top = a * 256 + (b - a) * fx
        bot = c * 256 + (d - c) * fx
        h += ((top * 256 + (bot - top) * fy) >> 16) * amp >> 8
        cell /= 2
        amp /= 2
      end
      h = (h - 60) * 2
      h = 0 if h < 0
      h = 255 if h > 255
      HMAP[(y << 8) | x] = h
      x += 1
    end
    y += 1
  end
  y = 0
  while y < 256
    x = 0
    while x < 256
      h = HMAP[(y << 8) | x]
      slope = h - HMAP[(y << 8) | ((x + 1) & 255)]
      if h < 40
        c = 20 + h
      elsif h < 52
        c = 64 + (h - 40)
      elsif h < 150
        c = 76 + (h - 52) * 64 / 98 + slope * 4
      elsif h < 210
        c = 160 + (h - 150) + slope * 4
      else
        c = 224 + (h - 210) / 2 + slope * 2
      end
      c = 0 if c < 0
      c = 255 if c > 255
      CMAP[(y << 8) | x] = c
      HMAP[(y << 8) | x] = h < 40 ? 25 : h * 5 / 8 # flat water, lower hills
      x += 1
    end
    y += 1
  end
end

# ---------------------------------------------------------------- effects

ROWV = Array.new(H, 0)
COLV = Array.new(W, 0)

def plasma(buf, t, pal)
  x = 0
  while x < W
    COLV[x] = isin(x * 5 + t * 7) + isin(x * 3 - t * 4)
    x += 1
  end
  y = 0
  while y < H
    ROWV[y] = isin(y * 6 - t * 5)
    y += 1
  end
  c1 = (H / 2 + (isin(t * 3) * 90 >> 8)) * DW + W / 2 + (icos(t * 2) * 150 >> 8)
  c2 = (H / 2 + (icos(t * 4) * 80 >> 8)) * DW + W / 2 + (isin(t * 5) * 140 >> 8)
  shift = t * 2
  y = 0
  while y < H
    r1 = c1 + y * DW
    r2 = c2 + y * DW
    ry = ROWV[y]
    o = y * W
    x = 0
    while x < W
      v = COLV[x] + ry + SINE[(DIST[r1 + x] + t * 11) & 1023] + SINE[(DIST[r2 + x] - t * 8) & 1023]
      buf[o + x] = pal[((v >> 3) + shift) & 255]
      x += 1
    end
    y += 1
  end
end

def rotozoom(buf, t)
  a = t * 3 + (isin(t * 2) >> 1)
  zoom = 330 + (isin(t * 4) * 200 >> 8)
  du = icos(a) * zoom >> 8
  dv = isin(a) * zoom >> 8
  u = (t * 300) - (W / 2) * du + (H / 2) * dv
  v = (t * 170) - (W / 2) * dv - (H / 2) * du
  y = 0
  while y < H
    uu = u & 0xFFFF
    vv = v & 0xFFFF
    o = y * W
    x = 0
    while x < W
      buf[o + x] = TEX_ROTO[(vv & 0xFF00) | ((uu >> 8) & 255)]
      uu += du
      vv += dv
      x += 1
    end
    u -= dv
    v += du
    y += 1
  end
end

def tunnel(buf, t)
  ox = 60 + (isin(t * 3) * 56 >> 8)
  oy = 40 + (isin(t * 5 + 200) * 38 >> 8)
  move = t * 3
  spin = t + (isin(t * 2) >> 2)
  y = 0
  while y < H
    row = (y + oy) * TW + ox
    o = y * W
    x = 0
    while x < W
      p = TUN[row + x]
      tex = TEX_TUNNEL[((((p & 4095) + move) & 255) << 8) | (((p >> 12) + spin) & 255)]
      buf[o + x] = TUNNEL_SHADE[((p >> 20) << 8) | tex]
      x += 1
    end
    y += 1
  end
end

BX = Array.new(5, 0)
BY = Array.new(5, 0)

def metaballs(buf, t)
  i = 0
  while i < 5
    BX[i] = 80 + (isin(t * (2 + i) + i * 205) * (40 + i * 6) >> 8)
    BY[i] = 50 + (icos(t * (3 + i) / 2 + i * 300) * 36 >> 8)
    i += 1
  end
  pulse = (BAR / 4 - (t % (BAR / 4))) * 2
  y = 0
  while y < 100
    d0 = (y - BY[0]) * (y - BY[0])
    d1 = (y - BY[1]) * (y - BY[1])
    d2 = (y - BY[2]) * (y - BY[2])
    d3 = (y - BY[3]) * (y - BY[3])
    d4 = (y - BY[4]) * (y - BY[4])
    o = y * 2 * W
    x = 0
    while x < 160
      a = x - BX[0]
      b = x - BX[1]
      c = x - BX[2]
      d = x - BX[3]
      e = x - BX[4]
      f = INV[a * a + d0] + INV[b * b + d1] + INV[c * c + d2] + INV[d * d + d3] + INV[e * e + d4]
      f = f - 60 + pulse
      if f < 0
        f = ((x ^ y) & 4) == 0 ? 6 : 10
      elsif f > 255
        f = 255
      end
      col = PAL_BLOB[f]
      buf[o] = col
      buf[o + 1] = col
      buf[o + W] = col
      buf[o + W + 1] = col
      o += 2
      x += 1
    end
    y += 1
  end
end

YBUF = Array.new(W, 0)

def voxel(buf, t)
  ang = isin(t) >> 1
  ca = icos(ang)
  sa = isin(ang)
  px = (128 << 8) + t * 52 * sa / 256 + (isin(t / 2) << 6)
  py = (128 << 8) - t * 52 * ca / 256
  ground = HMAP[(((py >> 8) & 255) << 8) | ((px >> 8) & 255)]
  camh = 190 + (ground >> 3) + (isin(t * 2) >> 4)
  horizon = 50 + (isin(t * 3) >> 4)
  x = 0
  while x < W
    YBUF[x] = H
    x += 1
  end
  z = 3
  dz = 1
  while z < 400
    plx = px + (-ca - sa) * z
    ply = py + (sa - ca) * z
    dx = (ca * z * 205) >> 15
    dy = (-sa * z * 205) >> 15
    invz = 12000 / z
    fog = 31 - z * 31 / 400
    sh = fog << 8
    i = 0
    while i < W
      m = (((ply >> 8) & 255) << 8) | ((plx >> 8) & 255)
      hs = ((camh - HMAP[m]) * invz >> 8) + horizon
      hs = 0 if hs < 0
      yb = YBUF[i]
      if hs < yb
        c = TERR_SHADE[sh | CMAP[m]]
        y = hs
        o = hs * W + i
        while y < yb
          buf[o] = c
          o += W
          y += 1
        end
        YBUF[i] = hs
      end
      plx += dx
      ply += dy
      i += 1
    end
    z += dz
    dz += 1 if (z & 15) == 0
  end
  # sky, with a sun that sits on the horizon
  sunx = 160 - (ang * 3)
  x = 0
  while x < W
    yb = YBUF[x]
    y = 0
    o = x
    while y < yb
      dy = horizon - 20 - y
      dx = x - sunx
      c = PAL_COPPER[(110 - (y * 110) / (horizon + 1)) & 255]
      c = 0xfff4d0 if dx * dx + dy * dy < 400
      buf[o] = c
      o += W
      y += 1
    end
    x += 1
  end
end

STAR_N = 220
STX = Array.new(STAR_N, 0)
STY = Array.new(STAR_N, 0)
STZ = Array.new(STAR_N, 0)

def build_stars
  s = 99
  i = 0
  while i < STAR_N
    s = (s * 1103 + 12345) & 0xFFFFF
    STX[i] = (s & 1023) - 512
    s = (s * 1103 + 12345) & 0xFFFFF
    STY[i] = (s & 1023) - 512
    STZ[i] = 16 + (i * 1007) % 1008
    i += 1
  end
end

def starfield(buf, t, speed)
  i = 0
  while i < N
    buf[i] = 0x02000a
    i += 1
  end
  i = 0
  while i < STAR_N
    z = 16 + (STZ[i] - t * speed) % 1008
    sx = 160 + STX[i] * 256 / z
    sy = 100 + STY[i] * 256 / z
    if sx >= 0 && sx < W - 1 && sy >= 0 && sy < H - 1
      b = 255 - z / 4
      c = rgb(b, b, b > 200 ? 255 : b + 40)
      o = sy * W + sx
      buf[o] = c
      if z < 300
        buf[o + 1] = c
        buf[o + W] = c
        buf[o + W + 1] = c
      end
    end
    i += 1
  end
end

def title(buf, t)
  starfield(buf, t, 6)
  if t > 60
    w = text_width("RUBY//SCENE", 3)
    draw_text(buf, "RUBY//SCENE", (W - w) / 2, 60, 3, PAL_COPPER, t < 180 ? 180 - t : 4, t)
  end
  if t > 200
    msg = "EVERY PIXEL. EVERY SAMPLE. RUBY."
    draw_text(buf, msg, (W - text_width(msg, 1)) / 2, 100, 1, PAL_PLASMA, 0, t)
  end
  if t > 300
    msg = "COMPILED BY SPINEL TO WASM"
    draw_text(buf, msg, (W - text_width(msg, 1)) / 2, 116, 1, PAL_RUBY, 0, t + 64)
  end
end

FINALE_TEXT = ["RUBY//SCENE", "100% RUBY", "SPINEL AOT", "-> WASM", "THANK YOU", "MATZ!"]

def finale(buf, t)
  plasma(buf, t / 2, PAL_FINALE)
  f = t - STARTS[6]
  k = f / 120
  k = 5 if k > 5
  msg = FINALE_TEXT[k]
  scale = 4
  scale = 3 if msg.size > 9
  draw_text(buf, msg, (W - text_width(msg, scale)) / 2, 70, scale, PAL_COPPER, 6, t)
end

# ---------------------------------------------------------------- the scroller

SCROLL = "      RUBY//SCENE ... EVERY PIXEL YOU SEE AND EVERY NOTE YOU HEAR IS " \
         "COMPUTED BY ONE RUBY FILE, COMPILED AHEAD OF TIME BY SPINEL TO C, " \
         "THEN TO WEBASSEMBLY ... NO JAVASCRIPT DRAWS A SINGLE DOT ... " \
         "PRESS S TO SEE THE RUBY BEHIND THE EFFECT ... " \
         "GREETINGS TO MATZ, TO HASUMI HITOSHI AND TO EVERY RUBYIST! *  *  *      "

def scroller(buf, t, y0)
  scroll = t * 2
  sx = 0
  while sx < W
    tc = sx + scroll
    ch = (tc / 16) % SCROLL.size
    col = (tc % 16) / 2
    if col < 7
      g = (SCROLL.getbyte(ch) - 32) * 8
      base = y0 + (isin(sx * 4 + t * 6) * 10 >> 8)
      c = PAL_COPPER[(sx + t * 3) & 255]
      row = 0
      while row < 7
        if (FONT[g + row] >> (6 - col)) & 1 == 1
          o = (base + row * 2) * W + sx
          buf[o + 2 * W + 2] = 0 if sx < W - 2
          buf[o] = c
          buf[o + W] = c
        end
        row += 1
      end
    end
    sx += 1
  end
end

# ---------------------------------------------------------------- composition

# ab = 0..128: how much of b. Two channels per multiply, all under 2**31.
def blend(a, b, ab, out)
  fa = 128 - ab
  i = 0
  while i < N
    ca = a[i]
    cb = b[i]
    rb = (((ca & 0xFF00FF) * fa + (cb & 0xFF00FF) * ab) >> 7) & 0xFF00FF
    g = (((ca & 0xFF00) * fa + (cb & 0xFF00) * ab) >> 7) & 0xFF00
    out[i] = rb | g
    i += 1
  end
end

def fade(buf, level)
  i = 0
  while i < N
    c = buf[i]
    buf[i] = ((((c & 0xFF00FF) * level) >> 7) & 0xFF00FF) | ((((c & 0xFF00) * level) >> 7) & 0xFF00)
    i += 1
  end
end

# A white flash, ab = 0..128: on the first beat of every bar, with the kick.
def flash(buf, ab)
  i = 0
  while i < N
    c = buf[i]
    inv = 0xFFFFFF - c
    buf[i] = c + ((((inv & 0xFF00FF) * ab) >> 7) & 0xFF00FF) + ((((inv & 0xFF00) * ab) >> 7) & 0xFF00)
    i += 1
  end
end

STARTS = [0, 4 * BAR, 8 * BAR, 12 * BAR, 16 * BAR, 20 * BAR, 26 * BAR, LENGTH]
NAMES = ["title", "plasma", "rotozoom", "tunnel", "metaballs", "voxel", "finale"]

def render_scene(k, buf, t)
  if k == 0
    title(buf, t)
  elsif k == 1
    plasma(buf, t, PAL_PLASMA)
  elsif k == 2
    rotozoom(buf, t)
  elsif k == 3
    tunnel(buf, t)
  elsif k == 4
    metaballs(buf, t)
  elsif k == 5
    voxel(buf, t)
  else
    finale(buf, t)
  end
end

$fb = Array.new(N, 0)
$back = Array.new(N, 0)

# One frame at time t (in 60ths of a second) into $fb. Returns the scene
# number, plus 16 * the previous scene's while the two crossfade.
def frame(t)
  t = LENGTH - 1 if t >= LENGTH
  t = 0 if t < 0
  k = 0
  k += 1 while t >= STARTS[k + 1]
  render_scene(k, $fb, t)
  code = k
  f = t - STARTS[k]
  if k > 0 && f < XF
    render_scene(k - 1, $back, t)
    blend($back, $fb, f * 128 / XF, $fb)
    code |= (k - 1 + 1) << 4
  end
  scroller($fb, t - STARTS[1], 168) if t >= STARTS[1] && t < STARTS[6]
  beat = t % BAR
  flash($fb, (8 - beat) * 6) if beat < 8 && t >= STARTS[1] && t < STARTS[6]
  fade($fb, t * 128 / 60) if t < 60
  fade($fb, (LENGTH - t) * 128 / 120) if t > LENGTH - 120
  code
end

# ---------------------------------------------------------------- the music
# A 4-channel chip: square lead (with echo), square arpeggio, triangle bass,
# noise drums and a triangle kick. Notes are MIDI numbers.

INC = Array.new(128, 0) # phase step per sample for each note, 24-bit phase
RATIO = [65536, 69433, 73562, 77936, 82570, 87480, 92682, 98193, 104032, 110218, 116772, 123715]

def build_notes
  n = 0
  while n < 128
    base = 10462 # A4 = 440 Hz: 440 * 2**24 / 44100 = 167395, kept >> 4 so * RATIO fits
    o = (n - 69) / 12
    s = (n - 69) % 12
    inc = base * RATIO[s] >> 12
    if o >= 0
      inc <<= o
    else
      inc >>= -o
    end
    INC[n] = inc
    n += 1
  end
end

# Am  F  C  G
CHORDS = [57, 60, 64, 53, 57, 60, 48, 52, 55, 55, 59, 62]

MELODY_SRC = "E5 -- -- A5 -- G5 E5 -- F5 -- E5 -- C5 -- -- .. " \
             "E5 -- -- G5 -- E5 C5 -- D5 -- B4 -- G4 -- -- .. " \
             "E5 -- -- A5 -- B5 C6 -- A5 -- G5 -- F5 -- E5 -- " \
             "G5 -- -- E5 -- C5 E5 -- D5 -- -- -- B4 -- D5 -- "

MELODY = Array.new(64, 0) # one entry per 8th note: note, 0 = rest, -1 = hold

def build_melody
  i = 0
  k = 0
  while i + 1 < MELODY_SRC.size
    a = MELODY_SRC.getbyte(i)
    if a == 45 # "-"
      MELODY[k] = -1
    elsif a == 46 # "."
      MELODY[k] = 0
    else
      semis = [9, 11, 0, 2, 4, 5, 7][a - 65]
      MELODY[k] = 12 + semis + 12 * (MELODY_SRC.getbyte(i + 1) - 48)
    end
    k += 1
    i += 3
  end
end

BASS = [0, -1, 12, 0, -1, 0, 12, -1, 0, -1, 12, 0, 7, -1, 12, 7]
ECHO_N = ROW * 3
ECHO = Array.new(ECHO_N, 0)
SONG_ROWS = 32 * 16

# Channel state lives in one array between rows.
# 0 lead phase, 1 lead inc, 2 lead env, 3 arp phase, 4 arp inc, 5 arp env,
# 6 bass phase, 7 bass inc, 8 bass env, 9 noise lfsr, 10 noise env,
# 11 noise decay shift, 12 kick phase, 13 kick inc, 14 kick env, 15 lowpass,
# 16 echo position
CH = Array.new(17, 0)

def song_row(r, out)
  bar = r / 16
  step = r % 16
  chord = (bar % 4) * 3
  # bass: from bar 0
  b = BASS[step]
  if b >= 0
    CH[7] = INC[CHORDS[chord] - 24 + b]
    CH[8] = 60000
  end
  # arpeggio: from bar 4
  if bar >= 4 && bar < 31
    CH[4] = INC[CHORDS[chord + step % 3] + 12 + (step / 8) * 12]
    CH[5] = 26000
  end
  # lead: from bar 8, an 8th note every 2 rows
  if bar >= 8 && bar < 30 && step % 2 == 0
    m = MELODY[((bar - 8) % 8) * 8 + step / 2]
    if m > 0
      CH[1] = INC[m + (bar >= 16 && bar < 24 ? 12 : 0)]
      CH[2] = 50000
    elsif m == 0
      CH[2] = 0
    end
  end
  # drums: hats from bar 2, kick and snare from bar 4
  if bar >= 2 && bar < 31 && step % 2 == 0
    CH[10] = 9000
    CH[11] = 7
  end
  if bar >= 4 && bar < 31
    if step == 0 || step == 8 || step == 10 && bar % 2 == 1
      CH[13] = INC[45]
      CH[14] = 65000
    end
    if step == 4 || step == 12
      CH[10] = 40000
      CH[11] = 10
    end
  end
  master = 128
  master = (SONG_ROWS - r) * 4 if r >= SONG_ROWS - 32
  master = 0 if master < 0
  synth(out, master, bar >= 16 && bar < 24 ? 6 : 4)
end

def synth(out, master, echo_fb)
  lp = CH[0]; li = CH[1]; le = CH[2]
  ap = CH[3]; ai = CH[4]; ae = CH[5]
  bp = CH[6]; bi = CH[7]; be = CH[8]
  nl = CH[9]; ne = CH[10]; nd = CH[11]
  kp = CH[12]; ki = CH[13]; ke = CH[14]
  low = CH[15]; ep = CH[16]
  nl = 1 if nl == 0
  i = 0
  while i < ROW
    # lead: 25% square, low-passed, with an echo
    lp = (lp + li) & 0xFFFFFF
    sq = lp < 0x400000 ? le >> 3 : -(le >> 3)
    low += (sq - low) >> 2
    le -= le >> 13
    echo = ECHO[ep]
    lead = low + echo
    ECHO[ep] = (lead * echo_fb) >> 4
    ep += 1
    ep = 0 if ep == ECHO_N
    # arpeggio: 12.5% square
    ap = (ap + ai) & 0xFFFFFF
    arp = ap < 0x200000 ? ae >> 6 : -(ae >> 6)
    ae -= ae >> 10
    # bass: triangle
    bp = (bp + bi) & 0xFFFFFF
    tri = bp >> 12
    tri = 4095 - tri if tri >= 2048
    bass = (tri - 1024) * (be >> 8) >> 5
    be -= be >> 12
    # noise: 15-bit LFSR
    bit = (nl ^ (nl >> 1)) & 1
    nl = (nl >> 1) | (bit << 14)
    noise = (nl & 1) == 1 ? ne >> 3 : -(ne >> 3)
    ne -= ne >> nd
    # kick: a triangle that falls in pitch
    kp = (kp + ki) & 0xFFFFFF
    kt = kp >> 12
    kt = 4095 - kt if kt >= 2048
    kick = (kt - 1024) * (ke >> 8) >> 4
    ki -= ki >> 10
    ke -= ke >> 11
    s = ((lead + arp + bass + noise + kick) * master) >> 7
    s = 32767 if s > 32767
    s = -32767 if s < -32767
    out[i] = s
    i += 1
  end
  CH[0] = lp; CH[1] = li; CH[2] = le
  CH[3] = ap; CH[4] = ai; CH[5] = ae
  CH[6] = bp; CH[7] = bi; CH[8] = be
  CH[9] = nl; CH[10] = ne; CH[11] = nd
  CH[12] = kp; CH[13] = ki; CH[14] = ke
  CH[15] = low; CH[16] = ep
end

# ---------------------------------------------------------------- setup and bench

def setup
  build_sine
  build_font
  build_textures
  build_geometry
  build_landscape
  build_stars
  build_notes
  build_melody
end

# The page's build passes -D WEB, so Spinel drops the bench (and with it puts,
# Float and the clock) from the page's module. The defs sit inside the branch
# too: a def left behind uncalled would widen frame's types (repros/).
WEB = false unless defined?(WEB)

unless WEB
  def now_ms
    Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000.0
  end

  def checksum(h)
    i = 0
    while i < N
      h = (h * 31 + $fb[i]) & 0xFFFFFF
      i += 7
    end
    h
  end

  # --bench N renders N frames spread over the whole timeline, without a screen.
  def bench(n, with_audio)
    t0 = now_ms
    setup
    t1 = now_ms
    sum = 0
    total = 0.0
    worst = 0.0
    i = 0
    while i < n
      t = i * LENGTH / n
      a = now_ms
      frame(t)
      d = now_ms - a
      total += d
      worst = d if d > worst
      sum = checksum(sum)
      i += 1
    end
    puts "setup_ms #{(t1 - t0).round(2)}"
    puts "frames #{n}"
    puts "ms_per_frame #{(total / n).round(3)}"
    puts "worst_frame_ms #{worst.round(3)}"
    puts "frame_checksum #{sum}"
    if with_audio
      out = Array.new(ROW, 0)
      a = now_ms
      h = 0
      r = 0
      while r < SONG_ROWS
        song_row(r, out)
        j = 0
        while j < ROW
          h = (h * 31 + out[j] + 32768) & 0xFFFFFF
          j += 1
        end
        r += 1
      end
      puts "audio_ms #{(now_ms - a).round(2)}"
      puts "audio_samples #{SONG_ROWS * ROW}"
      puts "audio_checksum #{h}"
    end
  end

  if ARGV.size > 0 && ARGV[0] == "--bench"
    bench(ARGV.size > 1 ? ARGV[1].to_i : 240, ARGV.include?("--audio"))
  end
end
