// The 2D art of the AR face filters, drawn in code (owner, 2026-11-27: no free pack has hearts, flowers, pearls, a halo or heart sunglasses).
//
//   cd tool/ar_assets && dart pub get --offline && dart run sprites.dart <out dir>
//
// Every sprite is a 4x4 supersampled, anti-aliased PNG with straight alpha. The app loads it as a texture (premultiplied on the phone). Needs package:image 4.9.2 only.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Premultiplied float canvas.
class Canvas {
  Canvas(this.w, this.h) : px = Float64List(w * h * 4);
  final int w, h;
  final Float64List px;

  void over(int x, int y, double r, double g, double b, double a) {
    if (a <= 0) return;
    final i = (y * w + x) * 4;
    final k = 1 - a;
    px[i] = r * a + px[i] * k;
    px[i + 1] = g * a + px[i + 1] * k;
    px[i + 2] = b * a + px[i + 2] * k;
    px[i + 3] = a + px[i + 3] * k;
  }

  img.Image toImage() {
    final im = img.Image(width: w, height: h, numChannels: 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        final a = px[i + 3];
        final inv = a > 1e-6 ? 1 / a : 0.0;
        im.setPixelRgba(x, y, (px[i] * inv * 255).round().clamp(0, 255), (px[i + 1] * inv * 255).round().clamp(0, 255),
            (px[i + 2] * inv * 255).round().clamp(0, 255), (a * 255).round().clamp(0, 255));
      }
    }
    return im;
  }
}

typedef Inside = bool Function(double x, double y);
typedef Paint = List<double> Function(double x, double y); // straight rgba 0..1 in local coordinates

/// local -> canvas: translate(tx, ty) * rotate(rot) * scale(sx, sy)
class Xf {
  Xf(this.tx, this.ty, {this.rot = 0, this.sx = 1, double? sy}) : sy = sy ?? sx;
  final double tx, ty, rot, sx, sy;
  List<double> toCanvas(double x, double y) {
    final c = math.cos(rot), s = math.sin(rot);
    final px = x * sx, py = y * sy;
    return [tx + c * px - s * py, ty + s * px + c * py];
  }

  List<double> toLocal(double cx, double cy) {
    final c = math.cos(rot), s = math.sin(rot);
    final dx = cx - tx, dy = cy - ty;
    final px = c * dx + s * dy, py = -s * dx + c * dy;
    return [px / sx, py / sy];
  }
}

const _ss = 4;

/// Draws [inside] (a shape in local coordinates) painted by [paint]; [bound] is a local radius that surely contains the shape.
void draw(Canvas c, Xf xf, double bound, Inside inside, Paint paint) {
  final corners = [xf.toCanvas(-bound, -bound), xf.toCanvas(bound, -bound), xf.toCanvas(-bound, bound), xf.toCanvas(bound, bound)];
  final x0 = corners.map((p) => p[0]).reduce(math.min).floor().clamp(0, c.w - 1);
  final x1 = corners.map((p) => p[0]).reduce(math.max).ceil().clamp(0, c.w - 1);
  final y0 = corners.map((p) => p[1]).reduce(math.min).floor().clamp(0, c.h - 1);
  final y1 = corners.map((p) => p[1]).reduce(math.max).ceil().clamp(0, c.h - 1);
  for (var y = y0; y <= y1; y++) {
    for (var x = x0; x <= x1; x++) {
      var hit = 0;
      for (var j = 0; j < _ss; j++) {
        for (var i = 0; i < _ss; i++) {
          final l = xf.toLocal(x + (i + 0.5) / _ss, y + (j + 0.5) / _ss);
          if (inside(l[0], l[1])) hit++;
        }
      }
      if (hit == 0) continue;
      final cov = hit / (_ss * _ss);
      final l = xf.toLocal(x + 0.5, y + 0.5);
      final col = paint(l[0], l[1]);
      c.over(x, y, col[0], col[1], col[2], col[3] * cov);
    }
  }
}

/// A continuous colour field (no hard edge): the alpha comes from [field].
void field(Canvas c, Xf xf, double bound, Paint field) {
  final cx = c.w, cy = c.h;
  for (var y = 0; y < cy; y++) {
    for (var x = 0; x < cx; x++) {
      var r = 0.0, g = 0.0, b = 0.0, a = 0.0;
      for (var j = 0; j < 2; j++) {
        for (var i = 0; i < 2; i++) {
          final l = xf.toLocal(x + (i + 0.5) / 2, y + (j + 0.5) / 2);
          if (l[0].abs() > bound || l[1].abs() > bound) continue;
          final p = field(l[0], l[1]);
          r += p[0] * p[3]; g += p[1] * p[3]; b += p[2] * p[3]; a += p[3];
        }
      }
      a /= 4;
      if (a <= 0) continue;
      c.over(x, y, (r / 4) / a, (g / 4) / a, (b / 4) / a, a.clamp(0.0, 1.0));
    }
  }
}

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
double smooth(double e0, double e1, double x) {
  final t = _clamp01((x - e0) / (e1 - e0));
  return t * t * (3 - 2 * t);
}

double mix(double a, double b, double t) => a + (b - a) * t;
List<double> mixc(List<double> a, List<double> b, double t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];
List<double> rgb(int r, int g, int b) => [r / 255, g / 255, b / 255];

// ───────────────────────────────────────── shapes
/// The classic heart curve, y UP: (x^2 + y^2 - 1)^3 - x^2 y^3 <= 0. Spans about x -1.15..1.15, y -1.0..1.25. [flip] for the canvas (y down).
double heartF(double x, double y) {
  final yy = -y; // canvas y is down
  final a = x * x + yy * yy - 1;
  return a * a * a - x * x * yy * yy * yy;
}

bool heartInside(double x, double y) => heartF(x, y) <= 0;

void drawHeart(Canvas c, double cx, double cy, double size, {double rot = 0, List<double>? top, List<double>? bottom, double gloss = 0.6, double alpha = 1}) {
  final t = top ?? rgb(255, 150, 185);
  final b = bottom ?? rgb(214, 38, 92);
  // the heart is 2.3 wide and 2.25 tall in local units; move its middle to the origin
  draw(c, Xf(cx, cy, rot: rot, sx: size / 2.3), 1.6, (x, y) => heartInside(x, y - 0.125), (x, y) {
    final yy = y - 0.125;
    final f = heartF(x, yy);
    final v = _clamp01((yy + 1.2) / 2.3); // 0 at the top (canvas y down, so smaller y = higher)
    var col = mixc(t, b, math.pow(v, 0.9).toDouble());
    // rim darkening and a bright inner glow
    final rim = smooth(-0.30, 0.0, f);
    col = mixc(col, [col[0] * 0.62, col[1] * 0.45, col[2] * 0.55], rim * 0.55);
    // glossy highlight on the left lobe
    final hx = (x + 0.52) / 0.42, hy = (yy + 0.50) / 0.20;
    final hl = math.exp(-(hx * hx + hy * hy) * 1.4) * gloss;
    col = mixc(col, [1.0, 1.0, 1.0], _clamp01(hl));
    // a soft second sheen low on the right
    final sx = (x - 0.45) / 0.55, sy = (yy - 0.30) / 0.25;
    col = mixc(col, [1.0, 0.82, 0.88], _clamp01(math.exp(-(sx * sx + sy * sy) * 2.0) * 0.07 * gloss));
    return [col[0], col[1], col[2], alpha];
  });
}

void drawSparkle(Canvas c, double cx, double cy, double size, {List<double>? tint}) {
  final col = tint ?? rgb(255, 244, 200);
  field(c, Xf(cx, cy, sx: size / 2), 1.0, (x, y) {
    final r2 = x * x + y * y;
    final star = _clamp01(1 - (math.sqrt(x.abs()) + math.sqrt(y.abs())) * 0.92);
    final cross = math.exp(-x * x * 160) * math.exp(-y * y * 1.1) + math.exp(-y * y * 160) * math.exp(-x * x * 1.1);
    final core = math.exp(-r2 * 38);
    final halo = math.exp(-r2 * 7) * 0.32;
    final edge = smooth(1.0, 0.72, x.abs()) * smooth(1.0, 0.72, y.abs());
    final a = _clamp01(math.pow(star, 1.6).toDouble() * 0.9 + cross * 0.75 + core + halo) * edge;
    final white = _clamp01(core * 1.2 + star * 0.5);
    final cc = mixc(col, [1, 1, 1], white);
    return [cc[0], cc[1], cc[2], a];
  });
}

void drawGlow(Canvas c, double cx, double cy, double size) {
  field(c, Xf(cx, cy, sx: size / 2), 1.0, (x, y) {
    final r2 = x * x + y * y;
    return [1, 1, 1, _clamp01(math.exp(-r2 * 4.2) * (1 - smooth(0.7, 1.0, math.sqrt(r2))))];
  });
}

void drawPetal(Canvas c, double cx, double cy, double length, {double rot = 0, List<double>? tipCol, List<double>? baseCol, double width = 0.62}) {
  final tip = tipCol ?? rgb(247, 140, 170);
  final base = baseCol ?? rgb(255, 232, 238);
  // local: tip at y = -1, base at y = +1 (canvas y down). A teardrop with a small notch at the tip.
  draw(c, Xf(cx, cy, rot: rot, sx: length * width / 2, sy: length / 2), 1.2, (x, y) {
    // egg shape: widest a little toward the tip
    final yy = y;
    final w = math.sqrt(math.max(0.0, 1 - yy * yy)) * (0.78 + 0.22 * (-yy));
    if (x.abs() > w) return false;
    // notch
    if (yy < -0.72 && x.abs() < (-0.72 - yy) * 0.55) return false;
    return true;
  }, (x, y) {
    final t = _clamp01((y + 1) / 2); // 0 at the tip, 1 at the base
    var col = mixc(tip, base, math.pow(t, 0.8).toDouble());
    final vein = math.exp(-x * x * 40) * 0.10;
    col = [col[0] - vein, col[1] - vein * 0.8, col[2] - vein * 0.6];
    final edge = smooth(0.78, 1.0, x.abs() / (0.78 + 0.22 * (-y).clamp(-1.0, 1.0) + 0.05));
    col = mixc(col, tip, edge * 0.25);
    return [col[0], col[1], col[2], 1.0];
  });
}

void drawFlower(Canvas c, double cx, double cy, double r, {double rot = 0, List<double>? tipCol, List<double>? baseCol, List<double>? centre, int petals = 5}) {
  for (var k = 0; k < petals; k++) {
    final a = rot + k * 2 * math.pi / petals;
    final px = cx + math.sin(a) * r * 0.5, py = cy - math.cos(a) * r * 0.5;
    drawPetal(c, px, py, r * 1.02, rot: a, tipCol: tipCol, baseCol: baseCol, width: 0.78);
  }
  final cc = centre ?? rgb(255, 205, 80);
  draw(c, Xf(cx, cy, sx: r * 0.22), 1.1, (x, y) => x * x + y * y <= 1, (x, y) {
    final r2 = x * x + y * y;
    final l = _clamp01(1 - ((x + 0.35) * (x + 0.35) + (y + 0.35) * (y + 0.35)) * 0.9);
    final col = mixc([cc[0] * 0.75, cc[1] * 0.62, cc[2] * 0.4], [1.0, 0.96, 0.7], l);
    return [col[0], col[1], col[2], 1 - smooth(0.9, 1.0, math.sqrt(r2)) * 0.0];
  });
}

void drawLeaf(Canvas c, double cx, double cy, double length, {double rot = 0, double width = 0.36}) {
  draw(c, Xf(cx, cy, rot: rot, sx: length * width / 2, sy: length / 2), 1.2, (x, y) {
    if (y.abs() > 1) return false;
    return x.abs() <= math.pow(1 - y * y, 0.9) * 1.0;
  }, (x, y) {
    final t = _clamp01((y + 1) / 2);
    var col = mixc(rgb(86, 150, 84), rgb(46, 104, 62), t);
    final mid = math.exp(-x * x * 60) * 0.18;
    col = [col[0] + mid, col[1] + mid, col[2] + mid * 0.5];
    return [col[0], col[1], col[2], 1.0];
  });
}

void drawPearl(Canvas c, double cx, double cy, double d) {
  draw(c, Xf(cx, cy, sx: d / 2), 1.05, (x, y) => x * x + y * y <= 1, (x, y) {
    final r2 = x * x + y * y;
    final z = math.sqrt(math.max(0.0, 1 - r2));
    // light from the upper left, in front
    const lx = -0.42, ly = -0.52, lz = 0.74;
    final ll = math.sqrt(lx * lx + ly * ly + lz * lz);
    final dif = _clamp01((x * lx + y * ly + z * lz) / ll);
    // reflection vector for a viewer straight ahead
    final rx = 2 * (x * lx + y * ly + z * lz) / (ll * ll) * x - lx / ll * 0.0;
    final spec = math.pow(_clamp01((x * lx + y * ly + z * lz) / ll * 0.0 + (math.max(0.0, 1 - ((x + 0.30) * (x + 0.30) + (y + 0.34) * (y + 0.34)) * 7.0))), 2.0).toDouble();
    var col = mixc(rgb(196, 180, 176), rgb(255, 251, 246), math.pow(dif, 0.9).toDouble());
    final rim = smooth(0.55, 1.0, math.sqrt(r2));
    col = mixc(col, rgb(238, 205, 220), rim * 0.55); // a rosy sheen at the edge
    col = mixc(col, [1, 1, 1], _clamp01(spec * 0.9));
    col = [col[0] + rx * 0.0, col[1], col[2]];
    final edgeA = 1 - smooth(0.96, 1.0, math.sqrt(r2)) * 0.0;
    return [col[0], col[1], col[2], edgeA];
  });
}

void drawHalo(Canvas c, double size) {
  final half = size / 2;
  field(c, Xf(half, half, sx: half), 1.0, (x, y) {
    final r = math.sqrt(x * x + y * y);
    final d = (r - 0.70).abs();
    final ring = smooth(0.105, 0.055, d);
    final glow = math.exp(-d * d * 55) * 0.55 + math.exp(-r * r * 3) * 0.05;
    // brighter on the top-left, deeper gold on the bottom-right
    final t = _clamp01((x * 0.5 + y * 0.8 + 1) / 2);
    var col = mixc(rgb(255, 245, 170), rgb(255, 188, 52), t);
    col = mixc(col, [1, 1, 1], ring * 0.35 * (1 - t));
    final a = _clamp01(ring + glow * (1 - ring));
    return [col[0], col[1], col[2], a];
  });
}

/// A heart-shaped lens in frame colours: drawn twice, the bigger one rose gold, the smaller one the tinted glass.
void drawHeartLens(Canvas c, double cx, double cy, double size, {double rot = 0}) {
  // frame
  draw(c, Xf(cx, cy, rot: rot, sx: size / 2.3), 1.6, (x, y) => heartInside(x, y - 0.125), (x, y) {
    final yy = y - 0.125;
    final t = _clamp01((yy + 1.2) / 2.3);
    final col = mixc(rgb(250, 205, 190), rgb(206, 128, 120), t);
    return [col[0], col[1], col[2], 1.0];
  });
  // glass: the same heart, smaller
  final k = 0.80;
  draw(c, Xf(cx, cy + size * 0.012, rot: rot, sx: size / 2.3 * k), 1.6, (x, y) => heartInside(x, y - 0.125), (x, y) {
    final yy = y - 0.125;
    final t = _clamp01((yy + 1.2) / 2.3);
    var col = mixc(rgb(212, 72, 122), rgb(104, 16, 58), math.pow(t, 0.8).toDouble());
    // a diagonal streak of light across the upper left
    final streak = math.exp(-math.pow((x * 0.8 + yy * 0.6) + 0.55, 2) * 26) * smooth(-0.9, 0.2, -yy + 0.2);
    col = mixc(col, [1, 1, 1], _clamp01(streak * 0.55));
    // a hot spot
    final hx = (x + 0.55) / 0.28, hy = (yy + 0.52) / 0.15;
    col = mixc(col, [1, 1, 1], _clamp01(math.exp(-(hx * hx + hy * hy) * 1.6) * 0.85));
    return [col[0], col[1], col[2], 0.88];
  });
}

void save(Canvas c, String dir, String name) {
  final im = c.toImage();
  File('$dir/$name.png').writeAsBytesSync(img.encodePng(im));
  stdout.writeln('wrote $name.png ${c.w}x${c.h} (${File('$dir/$name.png').lengthSync()} bytes)');
}

void main(List<String> args) {
  final out = args.isEmpty ? 'out' : args[0];
  Directory(out).createSync(recursive: true);

  // heart: pink-red glossy; tinted per use in the app
  var c = Canvas(256, 256);
  drawHeart(c, 128, 122, 226);
  save(c, out, 'heart');

  // sparkle: a four-point star with a glow
  c = Canvas(128, 128);
  drawSparkle(c, 64, 64, 124);
  save(c, out, 'sparkle');

  // soft round glow (white; the app tints it)
  c = Canvas(128, 128);
  drawGlow(c, 64, 64, 124);
  save(c, out, 'glow');

  // one petal (pink, notched), pointing up: the app turns and tints it
  c = Canvas(128, 160);
  drawPetal(c, 64, 80, 150, rot: 0, width: 0.66);
  save(c, out, 'petal');

  // a small flower (a pink blossom)
  c = Canvas(160, 160);
  drawFlower(c, 80, 80, 70, rot: 0.2);
  save(c, out, 'flower');

  // pearl
  c = Canvas(128, 128);
  drawPearl(c, 64, 64, 120);
  save(c, out, 'pearl');

  // halo: a gold ring that glows (the app squashes it to an ellipse)
  c = Canvas(256, 256);
  drawHalo(c, 256);
  save(c, out, 'halo');

  // heart sunglasses: two heart lenses and a bridge. The lens centres are 0.414 of the width apart (the app places them on the eyes)
  c = Canvas(512, 256);
  // bridge first (under the lenses)
  draw(c, Xf(256, 118), 100, (x, y) => (y + 40 * math.pow(x / 100, 2) - 6).abs() < 4.5 && x.abs() < 64, (x, y) => [0.86, 0.55, 0.52, 1.0]);
  drawHeartLens(c, 150, 132, 214);
  drawHeartLens(c, 362, 132, 214);
  // small hinge studs
  for (final x in [40.0, 472.0]) {
    draw(c, Xf(x, 96, sx: 7), 1.1, (px, py) => px * px + py * py <= 1, (px, py) => [0.9, 0.62, 0.58, 1.0]);
  }
  save(c, out, 'heart_glasses');

  // flower wreath: blossoms and leaves along an arc, wide (the app sits it on the forehead)
  c = Canvas(640, 200);
  final rnd = math.Random(11);
  const n = 11;
  final spots = <List<double>>[];
  for (var i = 0; i < n; i++) {
    final t = i / (n - 1) * 2 - 1; // -1..1
    final x = 320 + t * 285;
    final y = 100 + 84 * t * t; // an arch: the ends hang lower than the middle
    spots.add([x, y, t]);
  }
  // leaves first, between and behind the flowers
  for (var i = 0; i < n - 1; i++) {
    final a = spots[i], b = spots[i + 1];
    final mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2;
    final ang = math.atan2(b[1] - a[1], b[0] - a[0]);
    drawLeaf(c, mx - 4, my - 22, 62, rot: ang - math.pi / 2 + 0.5);
    drawLeaf(c, mx + 4, my + 24, 58, rot: ang + math.pi / 2 - 0.5);
  }
  final palette = <List<List<double>>>[
    [rgb(244, 134, 168), rgb(255, 234, 240)],
    [rgb(255, 255, 255), rgb(255, 240, 244)],
    [rgb(250, 168, 188), rgb(255, 244, 246)],
    [rgb(255, 204, 120), rgb(255, 246, 214)],
  ];
  for (var i = 0; i < n; i++) {
    final s = spots[i];
    final big = 1 - s[2].abs() * 0.45;
    final p = palette[(i * 5 + 1) % palette.length];
    drawFlower(c, s[0], s[1], 46 * big + 10, rot: rnd.nextDouble() * 1.2, tipCol: p[0], baseCol: p[1]);
  }
  // little buds
  for (var i = 0; i < n - 1; i++) {
    final a = spots[i], b = spots[i + 1];
    drawFlower(c, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2 - 2, 15, rot: i * 0.7, tipCol: rgb(255, 255, 255), baseCol: rgb(255, 236, 242), centre: rgb(255, 214, 120));
  }
  save(c, out, 'flower_wreath');
}
