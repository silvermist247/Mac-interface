# motif.awk — the Gilded Edition drawing library
#
# Emits ImageMagick MVG (Magick Vector Graphics) for one of three wallpaper
# compositions, all art-directed at a 3840×2160 canvas and scaled to the
# requested size. Invoked by gilded-assets.sh:
#
#   awk -v style=evergreen -v variant=desktop -v W=3840 -v H=2160 \
#       -v S=1.000 -v SEED=1225 -f motif.awk > mask.mvg
#
# S is the master scale (W/3840). Everything else is in pixels.
# The output is a white-on-black *mask*: it is later foiled with the gold
# gradient and composited over the velvet/silk/paper base. That separation is
# what makes every motif share one continuous light as if struck from one
# sheet of metal.
#
BEGIN {
  PI = 3.14159265358979323846
  if (S == "") S = W / 3840
  if (SEED == "") SEED = 1225
  if (variant == "") variant = "desktop"
  if (GAIN == "") GAIN = (style == "ivory") ? 2.6 : 1.75
  if (WG == "")   WG = (style == "ivory") ? 1.9 : 1.45

  printf "fill none\nstroke #ffffff\nstroke-linecap round\nstroke-linejoin round\n"

  if (style == "evergreen")      emit_evergreen()
  else if (style == "burgundy")  emit_burgundy()
  else if (style == "ivory")     emit_ivory()
  else { print "stroke #ff0000" }
  exit
}

function rad(d) { return d * PI / 180 }
function min(a, b) { return a < b ? a : b }

# ── strokes ──────────────────────────────────────────────────────────────────
# GAIN lifts every motif opacity into readable territory on dark velvet;
# WG widens hairlines so they survive JPEG and the 5K→retina downscale.
function clamp01(v) { return v > 1 ? 1 : (v < 0 ? 0 : v) }
function hair(w, o) {
  o = clamp01(o * GAIN); if (o < 0.16) o = 0.16
  printf "stroke #ffffff\nstroke-opacity %.3f\nstroke-width %.2f\n", o, w * S * WG
}
function fillw(o) {
  o = clamp01(o * GAIN); if (o < 0.14) o = 0.14
  printf "fill #ffffff\nstroke none\nfill-opacity %.3f\n", o
}
# hairline when long enough, round bead when not — IM drops sub-pixel strokes
# at small radii and a bead always survives
function seg(x1, y1, x2, y2, o, w) {
  if (sqrt((x2-x1)^2 + (y2-y1)^2) < 9) {
    fillw(o * 1.25)
    printf "circle %.2f,%.2f %.2f,%.2f\n", x1, y1, x1 + 2.1*S*WG, y1
    nofill()
  } else {
    hair(w, o)
    printf "line %.2f,%.2f %.2f,%.2f\n", x1, y1, x2, y2
  }
}
function nofill()   { printf "fill none\nfill-opacity 1\n" }

# ── the frame: double hairline + corner ticks ───────────────────────────────
function frame(m, o,   L) {
  L = 30 * S
  hair(2.6, o);        printf "rectangle %.2f,%.2f %.2f,%.2f\n", m, m, W - m, H - m
  hair(1.1, o * 0.42); printf "rectangle %.2f,%.2f %.2f,%.2f\n", m + 12*S, m + 12*S, W - m - 12*S, H - m - 12*S
  hair(3.2, o * 1.05)
  printf "line %.2f,%.2f %.2f,%.2f\n",  m, m, m + L, m
  printf "line %.2f,%.2f %.2f,%.2f\n",  m, m, m, m + L
  printf "line %.2f,%.2f %.2f,%.2f\n",  W-m, m, W-m-L, m
  printf "line %.2f,%.2f %.2f,%.2f\n",  W-m, m, W-m, m + L
  printf "line %.2f,%.2f %.2f,%.2f\n",  m, H-m, m + L, H-m
  printf "line %.2f,%.2f %.2f,%.2f\n",  m, H-m, m, H-m-L
  printf "line %.2f,%.2f %.2f,%.2f\n",  W-m, H-m, W-m-L, H-m
  printf "line %.2f,%.2f %.2f,%.2f\n",  W-m, H-m, W-m, H-m-L
}

# ── art-deco sunrise fan, centre placed off-canvas ──────────────────────────
# cx,cy centre; r0 inner radius; base,span degrees; rings,rays counts
function fan(cx, cy, r0, base, span, rings, rays, o,   k, i, a, rr, first) {
  # NOTE: arc radius = r0*(0.62+0.152k); the largest ring is ~1.38*r0.
  # Place cx,cy so that r0*1.4 clears the canvas edge and stays legible.
  # ribs
  for (i = 0; i <= rays; i++) {
    if (i % 2) continue
    a = base + span * i / rays
    hair(1.7, o * 0.55)
    printf "line %.2f,%.2f %.2f,%.2f\n", \
      cx + r0*0.42*cos(rad(a)), cy + r0*0.42*sin(rad(a)), \
      cx + r0*(1.74 - 0.16*((i % 4) == 0))*cos(rad(a)), cy + r0*(1.74 - 0.16*((i % 4) == 0))*sin(rad(a))
  }
  # concentric ribs
  for (k = 1; k <= rings; k++) {
    rr = r0 * (0.62 + 0.152 * k)
    hair(k == rings ? 3.4 : 1.9, o * (1.02 - 0.12 * k))
    printf "polyline"
    for (i = 0; i <= 120; i++) {
      a = base + span * i / 120
      printf " %.2f,%.2f", cx + rr*cos(rad(a)), cy + rr*sin(rad(a))
    }
    printf "\n"
  }
  # beads at the inner ring
  fillw(o * 0.75)
  for (i = 0; i <= rays; i++) {
    a = base + span * i / rays
    printf "circle %.2f,%.2f %.2f,%.2f\n", \
      cx + r0*0.62*cos(rad(a)), cy + r0*0.62*sin(rad(a)), \
      cx + r0*0.62*cos(rad(a)) + 3.1*S, cy + r0*0.62*sin(rad(a))
  }
  nofill()
}

# ── engraved six-fold snowflake ─────────────────────────────────────────────
function flake(cx, cy, R, o, lw,   i, j, a, t, bx, by, le, x2, y2, fr, lf) {
  split("0.44 0.66 0.85", fr, " ")
  hair(lw, o)
  for (i = 0; i < 6; i++) {
    a = 60 * i
    x2 = cx + R*cos(rad(a)); y2 = cy + R*sin(rad(a))
    seg(cx + R*0.12*cos(rad(a)), cy + R*0.12*sin(rad(a)), x2, y2, o, lw)
    for (j = 1; j <= 3; j++) {
      t = fr[j]; lf = R * (j == 1 ? 0.36 : (j == 2 ? 0.28 : 0.19))
      bx = cx + R*t*cos(rad(a)); by = cy + R*t*sin(rad(a))
      seg(bx, by, bx + lf*cos(rad(a+59)), by + lf*sin(rad(a+59)), o * 0.92, lw * 0.85)
      seg(bx, by, bx + lf*cos(rad(a-59)), by + lf*sin(rad(a-59)), o * 0.92, lw * 0.85)
    }
    fillw(o * 0.9)
    printf "circle %.2f,%.2f %.2f,%.2f\n", x2, y2, x2 + 2.6*S, y2
    nofill()
  }
  # inner hexagon
  hair(lw * 0.85, o * 0.8)
  printf "polygon"
  for (i = 0; i < 6; i++)
    printf " %.2f,%.2f", cx + R*0.15*cos(rad(60*i + 30)), cy + R*0.15*sin(rad(60*i + 30))
  printf "\n"
  fillw(o * 0.5)
  printf "circle %.2f,%.2f %.2f,%.2f\n", cx, cy, cx + R*0.045, cy
  nofill()
}

# ── four-point sparkle, concave (jewellery glint) ──────────────────────────
function sparkle(cx, cy, R, o) {
  fillw(o)
  printf "polygon"
  printf " %.2f,%.2f", cx, cy - R
  printf " %.2f,%.2f", cx + R*0.13, cy - R*0.13
  printf " %.2f,%.2f", cx + R, cy
  printf " %.2f,%.2f", cx + R*0.13, cy + R*0.13
  printf " %.2f,%.2f", cx, cy + R
  printf " %.2f,%.2f", cx - R*0.13, cy + R*0.13
  printf " %.2f,%.2f", cx - R, cy
  printf " %.2f,%.2f", cx - R*0.13, cy - R*0.13
  printf "\n"
  nofill()
}

# ── eight-point compass star ────────────────────────────────────────────────
function star8(cx, cy, R, o) {
  hair(1.7, o)
  printf "line %.2f,%.2f %.2f,%.2f\n", cx - R, cy, cx + R, cy
  printf "line %.2f,%.2f %.2f,%.2f\n", cx, cy - R, cx, cy + R
  hair(1.2, o * 0.7)
  printf "line %.2f,%.2f %.2f,%.2f\n", cx - R*0.62, cy - R*0.62, cx + R*0.62, cy + R*0.62
  printf "line %.2f,%.2f %.2f,%.2f\n", cx - R*0.62, cy + R*0.62, cx + R*0.62, cy - R*0.62
  nofill()
}

# ── roundel: ring + tick ring + optional text ──────────────────────────────
function roundel(cx, cy, R, o, text, size,   i) {
  hair(2.8, o);        printf "circle %.2f,%.2f %.2f,%.2f\n", cx, cy, cx + R, cy
  hair(1.2, o * 0.6);  printf "circle %.2f,%.2f %.2f,%.2f\n", cx, cy, cx + R*0.885, cy
  hair(1.6, o * 0.5)
  for (i = 0; i < 48; i++) {
    if (i % 4) continue
    printf "line %.2f,%.2f %.2f,%.2f\n", cx + R*0.912*cos(rad(7.5*i)), cy + R*0.912*sin(rad(7.5*i)), \
                                       cx + R*0.968*cos(rad(7.5*i)), cy + R*0.968*sin(rad(7.5*i))
  }
  if (text != "") {
    fillw(o * 0.92)
    printf "font DejaVu-Serif\nfont-size %.1f\ngravity Center\ntext %.2f,%.2f %s\n", size, cx, cy - size*0.64, text
    printf "gravity NorthWest\n"
  }
  nofill()
}

# ── botanical leaf: filled teardrop, rotated into place ────────────────────
# Leaf: a proper teardrop sampled from two cubic Bezier halves, rotated about
# its stem point. Sampled in AWK and emitted as a polygon — no graphic-context
# stack, which ImageMagick 6 does not restore reliably.
function bez3(t, a, b, c) { return (1-t)^2*a + 2*(1-t)*t*b + t^2*c }
function leaf(px, py, ang, sz, o,   ca, sa, i, t, lx, ly, sides) {
  ca = cos(rad(ang)); sa = sin(rad(ang))
  fillw(o)
  printf "polygon"
  # upper half: (0,0) → tip (sz,0), bulging up
  for (i = 0; i <= 14; i++) {
    t = i/14
    lx = bez3(t, 0, sz*0.55, sz)
    ly = bez3(t, -sz*0.02, -sz*0.46, 0)
    printf " %.2f,%.2f", px + ca*lx - sa*ly, py + sa*lx + ca*ly
  }
  # lower half: tip → (0,0), bulging down
  for (i = 13; i >= 1; i--) {
    t = i/14
    lx = bez3(t, 0, sz*0.55, sz)
    ly = bez3(t, sz*0.02, sz*0.40, 0)
    printf " %.2f,%.2f", px + ca*lx - sa*ly, py + sa*lx + ca*ly
  }
  printf "\n"
  nofill()
}

# ── cubic bezier helpers ────────────────────────────────────────────────────
function bezier_stem(x0,y0,x1,y1,x2,y2,x3,y3,o) {
  hair(2.2, o)
  printf "path 'M %.2f,%.2f C %.2f,%.2f %.2f,%.2f %.2f,%.2f'\n", x0,y0,x1,y1,x2,y2,x3,y3
}
function bez_pt(t, a, b, c, d) { return (1-t)^3*a + 3*(1-t)^2*t*b + 3*(1-t)*t^2*c + t^3*d }
function bez_dx(t, a, b, c, d) { return 3*(1-t)^2*(b-a) + 6*(1-t)*t*(c-b) + 3*t^2*(d-c) }

function vine(x0,y0,x1,y1,x2,y2,x3,y3, n, o, size) {
  bezier_stem(x0,y0,x1,y1,x2,y2,x3,y3,o)
  for (i = 1; i <= n; i++) {
    t = i/(n+1)
    px = bez_pt(t,x0,x1,x2,x3); py = bez_pt(t,y0,y1,y2,y3)
    ang = atan2(bez_dx(t,y0,y1,y2,y3), bez_dx(t,x0,x1,x2,x3)) * 180/PI
    leaf(px, py, ang + ((i % 2) ? 38 : -38), size*(0.42 + 0.58*sin(PI*t))*0.42, o*0.70)
  }
}

# ═══════════════════════════════════════════════════════════════════════════
#  EVERGREEN — emerald velvet, gold deco fan, tight jewellery composition
# ═══════════════════════════════════════════════════════════════════════════
function emit_evergreen(   m) {
  m = W * 0.031
  frame(m, 0.62)

  # the fan: bottom-right, centred just off-canvas for a sunrise feel
  fan(W*1.035, H*1.075, H*0.28, 176, 96, 5, 15, 0.72)

  if (variant == "lock") {
    # lock: centre stays quiet for the clock + avatar
    fan(0, 0, H*0.098, 2, 86, 3, 9, 0.40)
    star8(W*0.5, H*0.735, H*0.048, 0.45)
    sparkle(W*0.5, H*0.735, H*0.028, 0.35)
    flake(W*0.115, H*0.180, H*0.042, 0.55, 1.8)
    flake(W*0.885, H*0.245, H*0.032, 0.42, 1.6)
    sparkle(W*0.255, H*0.100, H*0.012, 0.5)
    sparkle(W*0.735, H*0.090, H*0.009, 0.4)
    return
  }

  # corner filigree — nested quarter-arcs springing from the top-left corner
  fan(0, 0, H*0.098, 2, 86, 3, 9, 0.46)

  # desktop: monogram medallion right-of-centre, flake tableau upper-left
  roundel(W*0.848, H*0.470, H*0.118, 0.92, "", 0)
  flake(W*0.148, H*0.268, H*0.070, 0.80, 2.2)
  flake(W*0.263, H*0.148, H*0.032, 0.46, 1.6)
  sparkle(W*0.386, H*0.238, H*0.011, 0.55)
  sparkle(W*0.604, H*0.148, H*0.008, 0.42)
  sparkle(W*0.318, H*0.402, H*0.006, 0.34)

  # fine constellation of pinholes — velvet dust
  srand(SEED)
  for (i = 0; i < 40; i++) {
    px = W*(0.07 + 0.86*rand()); py = H*(0.09 + 0.82*rand())
    # keep the medallion clear
    if (px > W*0.70 && py > H*0.33 && py < H*0.61) continue
    fillw(0.10 + 0.30*rand())
    rr = (0.9 + 2.2*rand()) * S
    printf "circle %.2f,%.2f %.2f,%.2f\n", px, py, px + rr, py
  }
  nofill()
}

# ═══════════════════════════════════════════════════════════════════════════
#  BURGUNDY — silk drape, drifting engraved snow, gold hairlines
# ═══════════════════════════════════════════════════════════════════════════
function emit_burgundy(   m, cx, cy, rr, k, i) {
  m = W * 0.031

  # long hairline arcs echoing the folds, anchored left
  for (k = 0; k < 4; k++) {
    rr = H * (0.34 + 0.20*k); cx = -0.14*W; cy = 1.16*H
    hair(k == 3 ? 2.6 : 1.5, 0.50 - 0.09*k)
    printf "polyline"
    for (i = 0; i <= 120; i++) { a = -74 + 61*i/120; printf " %.2f,%.2f", cx + rr*cos(rad(a)), cy + rr*sin(rad(a)) }
    printf "\n"
  }

  # snow field
  srand(SEED)
  for (i = 0; i < 22; i++) {
    px = W*(0.05 + 0.90*rand()); py = H*(0.06 + 0.88*rand())
    sc = 0.5 + 0.9*rand()
    if (variant != "lock" && px > W*0.70 && py > H*0.38 && py < H*0.66) continue
    if (variant == "lock" && px > W*0.28 && px < W*0.72 && py < H*0.44) continue
    flake(px, py, H*0.026*sc, 0.20 + 0.46*rand(), (0.9 + 0.5*sc))
  }

  # corner filigree, echoing the evergreen still
  fan(0, 0, H*0.088, 4, 82, 3, 8, 0.34)

  # filigree sprigs in the corners, echoing the floral motif of the suite
  vine(W*0.030, H*1.00, W*0.075, H*0.870, W*0.140, H*0.800, W*0.205, H*0.828, 6, 0.62, H*0.20)
  vine(W*1.00, H*0.02, W*0.935, H*0.075, W*0.900, H*0.155, W*0.918, H*0.235, 5, 0.42, H*0.16)

  frame(m, 0.34)

  if (variant != "lock") {
    roundel(W*0.822, H*0.500, H*0.108, 0.86, "", 0)
    sparkle(W*0.755, H*0.352, H*0.008, 0.5)
    sparkle(W*0.888, H*0.652, H*0.006, 0.4)
  } else {
    star8(W*0.5, H*0.742, H*0.040, 0.38)
  }
}

# ═══════════════════════════════════════════════════════════════════════════
#  IVORY — frost paper, gilded botanicals rising from the lower left
# ═══════════════════════════════════════════════════════════════════════════
function emit_ivory(   m, i) {
  m = W * 0.031

  # principal stems: spring from the lower-left corner, arc up and right
  vine(W*0.020, H*0.995, W*0.130, H*0.815, W*0.295, H*0.845, W*0.450, H*0.610, 9, 1.00, H*0.34)
  vine(W*0.020, H*0.995, W*0.095, H*0.905, W*0.160, H*0.795, W*0.268, H*0.708, 6, 0.94, H*0.28)
  vine(W*0.450, H*0.610, W*0.515, H*0.540, W*0.545, H*0.470, W*0.588, H*0.400, 4, 0.80, H*0.22)
  # a low hedge of leaves along the bottom edge anchors the composition
  for (i = 0; i < 9; i++) {
    leaf(W*(0.055 + 0.075*i), H*1.005, -66 + 9*i, H*(0.072 + 0.016*(i % 3)), 0.42)
  }
  if (variant == "lock") {
    flake(W*0.5, H*0.700, H*0.052, 0.62, 2.0)
    sparkle(W*0.5, H*0.700, H*0.022, 0.34)
    sparkle(W*0.215, H*0.150, H*0.010, 0.4)
    sparkle(W*0.780, H*0.190, H*0.008, 0.34)
  } else {
    flake(W*0.822, H*0.232, H*0.058, 0.70, 2.0)
    roundel(W*0.878, H*0.775, H*0.098, 0.55, "", 0)
    sparkle(W*0.706, H*0.148, H*0.010, 0.48)
    sparkle(W*0.612, H*0.086, H*0.006, 0.32)
    sparkle(W*0.905, H*0.600, H*0.005, 0.28)
  }

  frame(m, 0.40)
}
