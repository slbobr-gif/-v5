// Карта главы (вариант 5 «Глава крупно + мини-карта + слои», docs/v5/04-art-style.md → «Карта»).
// Геометрия считается один раз: линия всего пути — на контент, осколки витража и пути зон — на главу.
// Painter только рисует готовые Path/Picture; подписи и значки — дети Flow, их двигает матрица
// InteractiveViewer без перестройки виджетов. Тап по значку ищется по экранным координатам.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/content_repository.dart';
import '../../engine/world.dart';
import '../theme/tokens.dart';
import 'common.dart';
import 'glass_paint.dart';
import 'route_map.dart' show MapProjection;
import 'route_ribbon.dart' show RibbonChapter, RibbonSeg;

/// Цвет [c] долей [t] поверх [base] (как mix() в генераторе макетов).
Color mixColor(Color c, double t, [Color base = Palette.ink]) => Color.lerp(base, c, t.clamp(0.0, 1.0).toDouble())!;

// ---------------------------------------------------------------- линия всего пути

/// Линия маршрута по реальным местам в единицах карты (MapProjection) и слои воды.
/// Одна на контент: строится при первом обращении.
class RouteLine {
  RouteLine._(this.content, this.proj, this.pos, this.pts, this.water, this.land, this.rivers, this.bounds);

  final GameContent content;
  final MapProjection proj;

  /// Игровые метры мест по порядку (строго возрастают) и их точки на карте.
  final List<double> pos;
  final List<Offset> pts;

  /// Море и озёра (замкнутые), суша (если карта её даёт), реки.
  final List<Path> water;
  final List<Path> land;
  final List<Path> rivers;

  /// Рамка всего маршрута.
  final Rect bounds;

  final Map<int, Path> _chapterPaths = <int, Path>{};
  final Map<int, Rect> _chapterRects = <int, Rect>{};

  static RouteLine? _cache;
  static final _chapterViews = <int, RouteLine>{};

  /// География остаётся исходной. Поворот применяется только к виду главы,
  /// как к иллюстрированной схеме: начало снизу слева, конец сверху справа.
  /// Вода, суша, маршрут, значки и hit-test используют одну матрицу.
  static RouteLine of(GameContent c, {int? chapter}) {
    if (_cache == null || !identical(_cache!.content, c)) {
      _cache = _build(c);
      _chapterViews.clear();
    }
    final raw = _cache!;
    return chapter == null ? raw : _chapterViews.putIfAbsent(chapter, () => raw._oriented(chapter));
  }

  RouteLine _oriented(int chapter) {
    final w = content.world;
    final delta = at(w.chapterEndPos(chapter)) - at(w.chapterStartPos(chapter));
    if (delta.distance < 1e-6) return this;
    final angle = -math.pi * 58 / 180 - math.atan2(delta.dy, delta.dx);
    final matrix = Matrix4.rotationZ(angle);
    final points = [for (final pt in pts) MatrixUtils.transformPoint(matrix, pt)];
    var b = Rect.fromPoints(points.first, points.first);
    for (final o in points) {
      b = b.expandToInclude(Rect.fromPoints(o, o));
    }
    List<Path> rotate(List<Path> paths) => [for (final p in paths) p.transform(matrix.storage)];
    return RouteLine._(content, proj, pos, points, rotate(water), rotate(land), rotate(rivers), b);
  }

  static Path _poly(MapProjection proj, List<List<double>> src, bool close) {
    final p = Path();
    var first = true;
    for (final pt in src) {
      if (pt.length < 2) continue;
      final o = proj.project(pt[0], pt[1]);
      if (first) {
        p.moveTo(o.dx, o.dy);
        first = false;
      } else {
        p.lineTo(o.dx, o.dy);
      }
    }
    if (close) p.close();
    return p;
  }

  static RouteLine _build(GameContent c) {
    final proj = MapProjection(c.map.bbox);
    final w = c.world;
    final pos = <double>[];
    final pts = <Offset>[];
    for (final p in w.places) {
      if (p['virtual'] == true) continue;
      final at = w.posOf['${p['id']}'];
      if (at == null) continue;
      if (pos.isNotEmpty && at <= pos.last) continue;
      pos.add(at);
      pts.add(proj.project(toD(p['lon']), toD(p['lat'])));
    }
    final layers = c.map.layers;
    const none = <List<List<double>>>[];
    final water = <Path>[
      for (final k in const ['sea', 'lakes'])
        for (final s in layers[k] ?? none)
          if (s.length > 2) _poly(proj, s, true),
    ];
    final land = <Path>[
      for (final s in layers['land'] ?? none)
        if (s.length > 2) _poly(proj, s, true),
    ];
    final rivers = <Path>[
      for (final s in layers['rivers'] ?? none)
        if (s.length > 1) _poly(proj, s, false),
    ];
    var b = pts.isEmpty ? Rect.zero : Rect.fromPoints(pts.first, pts.first);
    for (final o in pts) {
      b = b.expandToInclude(Rect.fromPoints(o, o));
    }
    return RouteLine._(c, proj, pos, pts, water, land, rivers, b);
  }

  /// Точка линии для игровой позиции (линейно между соседними местами).
  Offset at(double p) {
    if (pts.isEmpty) return Offset.zero;
    if (p <= pos.first) return pts.first;
    for (var i = 1; i < pos.length; i++) {
      if (pos[i] >= p) {
        final span = pos[i] - pos[i - 1];
        final t = span <= 0 ? 0.0 : (p - pos[i - 1]) / span;
        return Offset.lerp(pts[i - 1], pts[i], t)!;
      }
    }
    return pts.last;
  }

  /// Единичный вектор направления пути (по 4 км назад и вперёд — излом на месте не дёргает).
  Offset dirAt(double p) {
    final d = at(p + 4000) - at(p - 4000);
    final len = d.distance;
    if (len < 1e-9) return const Offset(0, -1);
    return d / len;
  }

  /// Точки участка линии от [a] до [b] (игровые метры).
  List<Offset> subPts(double a, double b) {
    final out = <Offset>[at(a)];
    for (var i = 0; i < pos.length; i++) {
      if (pos[i] > a && pos[i] < b) out.add(pts[i]);
    }
    out.add(at(b));
    return out;
  }

  Path subPath(double a, double b) {
    final pp = subPts(a, b);
    final p = Path()..moveTo(pp.first.dx, pp.first.dy);
    for (var i = 1; i < pp.length; i++) {
      p.lineTo(pp[i].dx, pp[i].dy);
    }
    return p;
  }

  /// Ближайшая к [q] точка линии: (расстояние в единицах карты, игровая позиция).
  (double, double) nearest(Offset q) {
    var bestD = double.infinity;
    var bestP = 0.0;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final ab = pts[i] - a;
      final l2 = ab.dx * ab.dx + ab.dy * ab.dy;
      var t = l2 <= 1e-12 ? 0.0 : ((q.dx - a.dx) * ab.dx + (q.dy - a.dy) * ab.dy) / l2;
      t = t.clamp(0.0, 1.0).toDouble();
      final c = Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
      final d = (q - c).distance;
      if (d < bestD) {
        bestD = d;
        bestP = pos[i - 1] + (pos[i] - pos[i - 1]) * t;
      }
    }
    return (bestD, bestP);
  }

  Path chapterPath(World w, int ch) =>
      _chapterPaths.putIfAbsent(ch, () => subPath(w.chapterStartPos(ch), w.chapterEndPos(ch)));

  Rect chapterRect(World w, int ch) => _chapterRects.putIfAbsent(ch, () {
        final pp = subPts(w.chapterStartPos(ch), w.chapterEndPos(ch));
        var r = Rect.fromPoints(pp.first, pp.first);
        for (final o in pp) {
          r = r.expandToInclude(Rect.fromPoints(o, o));
        }
        return r;
      });
}

// ---------------------------------------------------------------- глава: осколки и зоны

class _Shard {
  const _Shard(this.path, this.base, this.zone, this.near, this.pos, this.k);
  final Path path;
  final Color base;
  final Color zone;
  final bool near;
  final double pos;
  final double k;
}

/// Тёмные стёкла фона (pal_far макета).
const _farGlass = <Color>[
  Color(0xFF132D2B),
  Color(0xFF17332E),
  Color(0xFF102823),
  Color(0xFF1A3831),
  Color(0xFF0F2525),
  Color(0xFF18322D),
];

/// Неизменная геометрия главы: рамка, линия, отрезки зон и осколки витража (Вороной по сетке).
class ChapterGeo {
  ChapterGeo._(this.ch, this.start, this.end, this.bounds, this.route, this.segs, this.segPaths, this.shards, this.step);

  final int ch;
  final double start;
  final double end;
  final Rect bounds;
  final Path route;
  final List<RibbonSeg> segs;
  final List<Path> segPaths;
  final List<_Shard> shards;
  final double step;

  ui.Picture? _pic;
  int _picSig = -1;

  static GameContent? _for;
  static final Map<int, ChapterGeo> _cache = <int, ChapterGeo>{};

  static ChapterGeo of(GameContent c, int ch) {
    if (!identical(_for, c)) {
      _for = c;
      _cache.clear();
    }
    return _cache.putIfAbsent(ch, () => _build(c, ch));
  }

  static ChapterGeo _build(GameContent c, int ch) {
    final w = c.world;
    final line = RouteLine.of(c, chapter: ch);
    final start = w.chapterStartPos(ch);
    final end = w.chapterEndPos(ch);
    final bounds = line.chapterRect(w, ch);
    final segs = RibbonChapter.of(w, ch).segs;
    final segPaths = <Path>[for (final s in segs) line.subPath(s.a, s.b)];
    final dim = math.max(10.0, math.max(bounds.width, bounds.height));
    final step = dim / 9;
    final area = Rect.fromCenter(center: bounds.center, width: dim * 2.8, height: dim * 2.8);
    final shards = _shardsFor(w, line, area, step, 21 + ch);
    return ChapterGeo._(ch, start, end, bounds, line.chapterPath(w, ch), segs, segPaths, shards, step);
  }

  /// Ячейки Вороного вокруг узлов сетки с дрожанием: каждая ячейка — квадрат, обрезанный
  /// серединными перпендикулярами к соседям (в радиусе двух шагов сетки).
  static List<_Shard> _shardsFor(World w, RouteLine line, Rect area, double step, int seed) {
    final rnd = math.Random(seed);
    final cols = (area.width / step).ceil() + 1;
    final rows = (area.height / step).ceil() + 1;
    final sites = List<Offset>.filled(cols * rows, Offset.zero);
    for (var gy = 0; gy < rows; gy++) {
      for (var gx = 0; gx < cols; gx++) {
        final jx = (rnd.nextDouble() - 0.5) * 0.9 * step;
        final jy = (rnd.nextDouble() - 0.5) * 0.9 * step;
        sites[gy * cols + gx] = Offset(
          area.left + gx * step + (gy.isOdd ? step / 2 : 0) + jx,
          area.top + gy * step + jy,
        );
      }
    }
    final out = <_Shard>[];
    final r = step * 0.9;
    final big = step * 2;
    for (var gy = 0; gy < rows; gy++) {
      for (var gx = 0; gx < cols; gx++) {
        final s = sites[gy * cols + gx];
        var poly = <Offset>[
          s + Offset(-big, -big),
          s + Offset(big, -big),
          s + Offset(big, big),
          s + Offset(-big, big),
        ];
        for (var ny = gy - 2; ny <= gy + 2 && poly.length >= 3; ny++) {
          if (ny < 0 || ny >= rows) continue;
          for (var nx = gx - 2; nx <= gx + 2 && poly.length >= 3; nx++) {
            if (nx < 0 || nx >= cols || (nx == gx && ny == gy)) continue;
            poly = _clipHalf(poly, s, sites[ny * cols + nx]);
          }
        }
        if (poly.length < 3) continue;
        var cx = 0.0;
        var cy = 0.0;
        for (final o in poly) {
          cx += o.dx;
          cy += o.dy;
        }
        final centroid = Offset(cx / poly.length, cy / poly.length);
        final (d, pos) = line.nearest(centroid);
        final base = _farGlass[rnd.nextInt(_farGlass.length)];
        final near = d < r;
        final path = Path()..moveTo(poly.first.dx, poly.first.dy);
        for (var i = 1; i < poly.length; i++) {
          path.lineTo(poly[i].dx, poly[i].dy);
        }
        path.close();
        out.add(_Shard(path, base, Palette.zone(w.zoneAt(pos)), near, pos, near ? 1 - d / (2 * r) : 0.0));
      }
    }
    return out;
  }

  /// Оставляет часть многоугольника, которая ближе к [s], чем к [o] (Сазерленд — Ходжмен).
  static List<Offset> _clipHalf(List<Offset> poly, Offset s, Offset o) {
    final n = o - s;
    final m = Offset((s.dx + o.dx) / 2, (s.dy + o.dy) / 2);
    double f(Offset q) => (q.dx - m.dx) * n.dx + (q.dy - m.dy) * n.dy;
    final out = <Offset>[];
    for (var i = 0; i < poly.length; i++) {
      final a = poly[(i + poly.length - 1) % poly.length];
      final b = poly[i];
      final fa = f(a);
      final fb = f(b);
      if (fb <= 0) {
        if (fa > 0) out.add(Offset.lerp(a, b, fa / (fa - fb))!);
        out.add(b);
      } else if (fa <= 0) {
        out.add(Offset.lerp(a, b, fa / (fa - fb))!);
      }
    }
    return out;
  }

  /// Записанный рисунок осколков. У пути стекло окрашено зоной: пройденное ярче.
  /// Перезаписывается, только когда меняется число «пройденных» осколков.
  ui.Picture pictureFor(double heroPos) {
    var sig = 0;
    for (final s in shards) {
      if (s.near && s.pos <= heroPos) sig++;
    }
    final cached = _pic;
    if (cached != null && sig == _picSig) return cached;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final lead = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = step * 0.03
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF0A1018);
    final fill = Paint();
    for (final s in shards) {
      fill.color = s.near ? mixColor(s.zone, (s.pos <= heroPos ? 0.62 : 0.26) * 0.55 * s.k, s.base) : s.base;
      canvas.drawPath(s.path, fill);
      // Убираем геометрическую свинцовую сетку: пейзажный слой рисуется поверх суши.
    }
    final pic = rec.endRecording();
    _pic = pic;
    _picSig = sig;
    return pic;
  }
}

/// Декоративные миниатюры из эталона первой главы. Псевдослучайный выбор
/// фиксирован для главы: ничего не меняется от шагов, масштаба или открытия карты.
/// Не события, не коллекция, не интерактивные точки.
List<(String, Offset)> mapDecorations(RouteLine line, int chapter) {
  if (chapter != 1) return const [];
  final w = line.content.world;
  final bounds = line.chapterRect(w, chapter);
  final extent = math.max(bounds.width, bounds.height);
  if (extent <= 0) return const [];
  final start = w.chapterStartPos(chapter), end = w.chapterEndPos(chapter);
  final rng = math.Random(2719);
  final result = <(String, Offset)>[];
  for (final name in ['map_deer', 'map_fox', 'map_hare']) {
    for (var attempt = 0; attempt < 40; attempt++) {
      final pos = start + (end - start) * (.12 + rng.nextDouble() * .76);
      final dir = line.dirAt(pos);
      final normal = Offset(-dir.dy, dir.dx);
      final side = rng.nextBool() ? 1.0 : -1.0;
      final point = line.at(pos) + normal * (extent * (.13 + rng.nextDouble() * .10) * side);
      if (!bounds.inflate(extent * .06).contains(point)) continue;
      if (line.nearest(point).$1 < extent * .11) continue;
      if (line.land.isNotEmpty && !line.land.any((p) => p.contains(point))) continue;
      if (line.water.any((p) => p.contains(point))) continue;
      if (result.any((other) => (other.$2 - point).distance < extent * .12)) continue;
      result.add((name, point));
      break;
    }
  }
  return result;
}

// ---------------------------------------------------------------- значки поверх карты

/// Значок или подпись поверх карты. [at] — точка в единицах карты, [shift] — сдвиг в экранных
/// пикселях, [align] — какой точкой ребёнок встаёт на место (center, centerLeft, …).
/// [leader] — тонкая пунктирная выноска от [at] к значку. [tappable] — тап открывает карточку.
class MapMark {
  const MapMark({
    required this.id,
    required this.at,
    required this.child,
    this.shift = Offset.zero,
    this.align = Alignment.center,
    this.tappable = false,
    this.leader = false,
    this.labelFootprint,
  });

  final String id;
  final Offset at;
  final Widget child;
  final Offset shift;
  final Alignment align;
  final bool tappable;
  final bool leader;
  /// Measured screen-space label size, reserved before placing encounter badges.
  final Size? labelFootprint;
}

/// Одна раскладка для значков, выносок, hit-test и всплывающей карточки.
/// Метки не меняют координату события: только визуальное смещение от маршрута.
/// Герой, места и их подписи имеют приоритет; значки стараются не перекрывать текст.
Map<String, Offset> mapMarkCenters(List<MapMark> marks, Matrix4 matrix, Offset origin) {
  final centers = <String, Offset>{};
  final occupied = <Offset>[];
  final labelAreas = <Rect>[];
  Offset anchor(MapMark m) => MatrixUtils.transformPoint(matrix, m.at - origin);
  for (final m in marks) {
    if (m.shift == Offset.zero || m.id == '_hero' || !m.tappable) {
      final pt = anchor(m) + m.shift;
      centers[m.id] = pt;
      if (m.tappable || m.id == '_hero') occupied.add(pt);
      final footprint = m.labelFootprint;
      if (footprint != null) {
        final topLeft = pt - Offset((m.align.x + 1) / 2 * footprint.width,
          (m.align.y + 1) / 2 * footprint.height);
        labelAreas.add((topLeft & footprint).inflate(2));
      }
    }
  }
  for (final m in marks) {
    if (centers.containsKey(m.id)) continue;
    final at = anchor(m);
    final normal = m.shift / m.shift.distance;
    final tangent = Offset(-normal.dy, normal.dx);
    final preferred = at + m.shift;
    final candidates = <Offset>[
      preferred,
      for (final outward in [0.0, 18.0, 36.0]) ...[
        if (outward > 0) preferred + normal * outward,
        for (final along in [24.0, -24.0, 48.0, -48.0])
          preferred + normal * outward + tangent * along,
      ],
    ];
    // Сохраняем исходную сторону и ограничиваем выноску: не переносим событие далеко от пути.
    double clearance(Offset pt) {
      var d = (pt - at).distance;
      for (final other in occupied) {
        d = math.min(d, (pt - other).distance);
      }
      for (final area in labelAreas) {
        final dx = math.max(0.0, math.max(area.left - pt.dx, pt.dx - area.right));
        final dy = math.max(0.0, math.max(area.top - pt.dy, pt.dy - area.bottom));
        // 14 logical pixels from the label edge keeps a 26px spirit medal clear.
        d = math.min(d, math.sqrt(dx * dx + dy * dy) + 10);
      }
      return d;
    }
    var best = preferred;
    var bestClearance = -1.0;
    for (final candidate in candidates) {
      if ((candidate - at).distance > 72) continue;
      final d = clearance(candidate);
      if (d >= 24) {
        best = candidate;
        break;
      }
      if (d > bestClearance) {
        best = candidate;
        bestClearance = d;
      }
    }
    centers[m.id] = best;
    occupied.add(best);
  }
  return centers;
}

class _MarksFlow extends FlowDelegate {
  _MarksFlow(this.ctrl, this.marks, this.origin) : super(repaint: ctrl);

  final TransformationController ctrl;
  final List<MapMark> marks;
  final Offset origin;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => BoxConstraints.loose(constraints.biggest);

  @override
  void paintChildren(FlowPaintingContext context) {
    final m = ctrl.value;
    final n = math.min(marks.length, context.childCount);
    final vp = context.size;
    final centers = mapMarkCenters(marks, m, origin);
    for (var i = 0; i < n; i++) {
      final mk = marks[i];
      final p = centers[mk.id]!;
      final sz = context.getChildSize(i) ?? Size.zero;
      var x = p.dx - (mk.align.x + 1) / 2 * sz.width;
      final y = p.dy - (mk.align.y + 1) / 2 * sz.height;
      // Только подписи видимых мест не должны обрезаться у боковой границы.
      // Точки и нажатия остаются там же; за экраном подписи не притягиваем.
      if (mk.id.startsWith('lbl:') && p.dx >= 0 && p.dx <= vp.width && sz.width < vp.width - 8) {
        x = x.clamp(4.0, vp.width - sz.width - 4).toDouble();
      }
      if (x > vp.width || y > vp.height || x + sz.width < 0 || y + sz.height < 0) continue;
      context.paintChild(i, transform: Matrix4.translationValues(x, y, 0));
    }
  }

  @override
  bool shouldRepaint(_MarksFlow oldDelegate) =>
      !identical(oldDelegate.marks, marks) || oldDelegate.origin != origin || oldDelegate.ctrl != ctrl;

  @override
  bool shouldRelayout(_MarksFlow oldDelegate) => false;
}

// ---------------------------------------------------------------- painter главы

class _Jewel {
  const _Jewel(this.at, this.big, this.reached);
  final Offset at;
  final bool big;
  final bool reached;
}

/// Всё, что зависит от героя: рисунок осколков, пройденные отрезки, точка героя.
class _Frame {
  _Frame(this.hero, this.shards, this.walkedSegs, this.walked, this.heroPt, this.heroNormal, this.heroHere);
  final double hero;
  final ui.Picture shards;
  final List<(Path, Color)> walkedSegs;
  final Path? walked;
  final Offset heroPt;
  final Offset heroNormal;
  final bool heroHere;
}

const _skyGlass = <Color>[Color(0xFF355D62), Color(0xFF234A52), Color(0xFF15343B)];
const _turqJewel = <Color>[Color(0xFF9CF5EF), Color(0xFF3FD6CC), Color(0xFF1FA39B)];
const _nightJewel = <Color>[Color(0xFF3A4E66), Color(0xFF1F2E40), Color(0xFF0B1424)];

/// Декоративная фактура, не географические данные. Вода, маршрут и места остаются из MapData.
String mapTerrainPath(int chapter) => 'assets/art/scenes/${chapter <= 2 ? 'map_mixed_forest' : chapter <= 4 ? 'map_pine_forest' : 'map_tundra'}.webp';

final _terrainCache = <String, Future<ui.Image?>>{};
Future<ui.Image?> _terrainFor(int chapter) => _terrainCache.putIfAbsent(mapTerrainPath(chapter), () async {
  try {
    final bytes = await rootBundle.load(mapTerrainPath(chapter));
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  } catch (_) {
    return null;
  }
});

/// Масштаб с теми же границами, что у жестов карты.
double mapButtonScale(double current, double minimum, bool zoomIn) =>
    (current * (zoomIn ? 1.4 : 1 / 1.4)).clamp(minimum, minimum * 7).toDouble();

class _ChapterPainter extends CustomPainter {
  _ChapterPainter({
    required this.line,
    required this.geo,
    required this.frame,
    required this.jewels,
    required this.marks,
    required this.origin,
    required this.ctrl,
    required this.night,
    required this.selected,
    required this.terrain,
  }) : super(repaint: ctrl);

  final RouteLine line;
  final ChapterGeo geo;
  final _Frame frame;
  final List<_Jewel> jewels;
  final List<MapMark> marks;
  final Offset origin;
  final TransformationController ctrl;
  final double night;
  final Offset? selected;
  final ui.Image? terrain;

  static const _hero = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = ctrl.value.getMaxScaleOnAxis();
    // Единиц карты в одном логическом пикселе: линии и значки не раздуваются при приближении.
    final px = scale > 1e-6 ? 1.0 / scale : 1.0;
    final view = origin & size;
    canvas.save();
    canvas.translate(-origin.dx, -origin.dy);

    // Иллюстрация на суше — отдельный декоративный слой, без нарисованных меток.
    void paintLand() {
      canvas.drawPicture(frame.shards);
      final img = terrain;
      if (img == null) return;
      final tile = geo.step * (geo.ch <= 2 ? 10.0 : 4.5);
      final shader = ui.ImageShader(img, TileMode.mirror, TileMode.mirror,
        Matrix4.diagonal3Values(tile / img.width, tile / img.height, 1).storage);
      canvas.drawRect(view, Paint()..shader = shader..filterQuality = FilterQuality.medium..color = const Color(0xD0FFFFFF));
      canvas.drawRect(view, solid(Palette.ink, .12));
    }
    canvas.drawRect(view, solid(Palette.ink));
    if (line.land.isNotEmpty) {
      canvas.drawRect(view, linearFill(view.topCenter, view.bottomCenter,
        const [Color(0xFF335D64), Color(0xFF20434C), Color(0xFF142C36)], Glass.stops3));
      for (final p in line.land) {
        canvas.save();
        canvas.clipPath(p);
        paintLand();
        canvas.restore();
      }
      // Subtle coastal highlight follows the existing land polygon, not invented geography.
      for (final p in line.land) {
        canvas.drawPath(p, stroke(3.0 * px, const Color(0xFF8DAAA7), .17));
        canvas.drawPath(p, stroke(.75 * px, const Color(0xFF8DAAA7), .38));
      }
    } else {
      paintLand();
    }

    // Depth and soft shoreline tint follow the existing lake boundaries.
    final waterEdge = stroke(.75 * px, const Color(0xFF8DAAA7), .48);
    final bankEdge = stroke(4.0 * px, Palette.parchmentDim, .13);
    for (final p in line.water) {
      final b = p.getBounds();
      if (b.isEmpty) continue;
      canvas.drawPath(p, bankEdge);
      canvas.drawPath(p, linearFill(b.topLeft, b.bottomRight, _skyGlass, Glass.stops3));
      canvas.save();
      canvas.clipPath(p);
      canvas.drawPath(p, stroke(15 * px, const Color(0xFF6D9995), .12));
      canvas.drawPath(p, stroke(6 * px, const Color(0xFF8DAAA7), .13));
      canvas.restore();
      canvas.drawPath(p, waterEdge);
    }
    final r1 = stroke(3.8 * px, Palette.ink);
    final r2 = stroke(2.8 * px, const Color(0xFF48767D));
    final r3 = stroke(.65 * px, const Color(0xFF8DAAA7), 0.5);
    for (final p in line.rivers) {
      canvas.drawPath(p, r1);
      canvas.drawPath(p, r2);
      canvas.drawPath(p, r3);
    }

    // Тонкая линия реального маршрута. Позади — мятная, впереди — пергаментная.
    canvas.drawPath(geo.route, stroke(7.5 * px, Palette.coin, .12));
    canvas.drawPath(geo.route, stroke(4.5 * px, Palette.ink, .72));
    canvas.drawPath(geo.route, stroke(2.2 * px, const Color(0xFFF1DEB4), .96));
    final walked = frame.walked;
    if (walked != null) {
      canvas.drawPath(walked, stroke(5.5 * px, Palette.accent, .20));
      canvas.drawPath(walked, stroke(2.6 * px, Palette.accent));
    }

    // выноски значков
    final leaderPaint = stroke(1 * px, Palette.parchmentDim, 0.55);
    final centers = mapMarkCenters(marks, ctrl.value, origin);
    for (final mk in marks) {
      if (!mk.leader) continue;
      final at = MatrixUtils.transformPoint(ctrl.value, mk.at - origin);
      final shift = centers[mk.id]! - at;
      final len = shift.distance;
      if (len < 1) continue;
      final dir = shift / len;
      for (var d = 0.0; d < len - 8; d += 4) {
        final a = mk.at + dir * (d * px);
        final b = mk.at + dir * (math.min(d + 2, len) * px);
        canvas.drawLine(a, b, leaderPaint);
      }
    }

    // места главы — стеклянные кабошоны
    for (final j in jewels) {
      final r = (j.big ? 6.0 : 4.4) * px;
      canvas.drawCircle(j.at, r + 1.5 * px, solid(Palette.ink));
      final hl = j.at + Offset(-r * 0.3, -r * 0.35);
      canvas.drawCircle(j.at, r, radialFill(hl, r * 1.6, j.reached ? _turqJewel : _nightJewel, Glass.stops3));
      if (!j.reached) canvas.drawCircle(j.at, r - 0.5 * px, stroke(1.2 * px, Palette.parchmentDim, 0.7));
      canvas.drawCircle(hl, r * 0.28, solid(Colors.white, 0.55));
    }

    final sel = selected;
    if (sel != null) canvas.drawCircle(sel, 13 * px, stroke(2 * px, Palette.accent));

    // герой: точка на линии и связь с миплом
    if (frame.heroHere) {
      final a = frame.heroPt;
      final c = a + frame.heroNormal * (_hero * px);
      canvas.drawLine(a, c, stroke(1.5 * px, Palette.accent));
      canvas.drawCircle(a, 5 * px, solid(Palette.ink));
      canvas.drawCircle(a, 3.5 * px, solid(Palette.accent));
    }

    canvas.restore();
    if (night > 0) {
      canvas.drawRect(Offset.zero & size, solid(const Color(0xFF050A12), night * 0.35));
    }
  }

  @override
  bool shouldRepaint(_ChapterPainter old) =>
      !identical(old.frame, frame) ||
      !identical(old.jewels, jewels) ||
      !identical(old.marks, marks) ||
      old.origin != origin ||
      old.night != night ||
      old.terrain != terrain ||
      old.selected != selected ||
      old.ctrl != ctrl;
}

// ---------------------------------------------------------------- виджет карты главы

class _View {
  const _View(this.scale, this.rect);
  final double scale;
  final Rect rect;
}

/// Карта одной главы: витраж, вода, лента зон, места, герой и значки слоёв.
/// Жесты — только в пределах главы. [fitTick] — показать главу целиком, [heroTick] — к герою.
/// [popupBuilder] строит содержимое карточки выбранного значка (рамку и стрелку рисует карта).
class ChapterMapView extends StatefulWidget {
  const ChapterMapView({
    super.key,
    required this.content,
    required this.ch,
    required this.heroPos,
    required this.marks,
    required this.selectedId,
    required this.onSelect,
    required this.popupBuilder,
    this.night = 0,
    this.fitTick = 0,
    this.heroTick = 0,
    this.zoomTick = 0,
    this.zoomIn = true,
    this.focusHeroOnStart = false,
    this.topInset = 72,
    this.bottomInset = 64,
  });

  final GameContent content;
  final int ch;
  final double heroPos;
  final List<MapMark> marks;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final Widget? Function(BuildContext context, String id) popupBuilder;
  final double night;
  final int fitTick;
  final int heroTick;
  final int zoomTick;
  final bool zoomIn;

  /// Первый показ — сразу у героя (кнопка «К герою» из другой главы), иначе вся глава.
  final bool focusHeroOnStart;
  final double topInset;
  final double bottomInset;

  @override
  State<ChapterMapView> createState() => _ChapterMapViewState();
}

class _ChapterMapViewState extends State<ChapterMapView> {
  static const _markerSize = 23.8;
  final _ctrl = TransformationController();
  Size? _vp;
  int? _lastFit;
  int? _lastHero;
  int? _lastZoom;
  bool _ready = false;
  ui.Image? _terrain;

  @override
  void initState() {
    super.initState();
    _loadTerrain();
  }

  Future<void> _loadTerrain() async {
    final ch = widget.ch;
    final image = await _terrainFor(ch);
    if (mounted && widget.ch == ch) setState(() => _terrain = image);
  }

  @override
  void didUpdateWidget(covariant ChapterMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ch != widget.ch) {
      _terrain = null;
      _frame = null;
      _jewels = null;
      _loadTerrain();
    }
  }

  _Frame? _frame;
  List<_Jewel>? _jewels;
  double? _jewelsHero;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  RouteLine get _line => RouteLine.of(widget.content, chapter: widget.ch);
  ChapterGeo get _geo => ChapterGeo.of(widget.content, widget.ch);

  _View _viewFor(Size vp) {
    final b = _geo.bounds;
    final freeW = math.max(40.0, vp.width - 100);
    final freeH = math.max(40.0, vp.height - widget.topInset - widget.bottomInset - 36);
    final bw = math.max(b.width, 1.0);
    final bh = math.max(b.height, 1.0);
    final s = math.min(freeW / bw, freeH / bh);
    final left = b.center.dx - vp.width / 2 / s;
    final top = b.center.dy - (widget.topInset + 12 + freeH / 2) / s;
    return _View(s, Rect.fromLTWH(left, top, vp.width / s, vp.height / s));
  }

  void _setMatrix(double s, double tx, double ty) {
    _ctrl.value = Matrix4.identity()
      ..setEntry(0, 0, s)
      ..setEntry(1, 1, s)
      ..setEntry(2, 2, s)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 3, ty);
  }

  void _fit(_View v) => _setMatrix(v.scale, 0, 0);

  void _zoom(_View v, Size vp, bool zoomIn) {
    final cur = _ctrl.value.getMaxScaleOnAxis();
    if (cur <= 0) return;
    final next = mapButtonScale(cur, v.scale, zoomIn);
    final ratio = next / cur;
    final t = _ctrl.value.getTranslation();
    final dx = (vp.width / 2 - (vp.width / 2 - t.x) * ratio)
        .clamp(math.min(0.0, vp.width - v.rect.width * next), 0.0).toDouble();
    final dy = (vp.height / 2 - (vp.height / 2 - t.y) * ratio)
        .clamp(math.min(0.0, vp.height - v.rect.height * next), 0.0).toDouble();
    _setMatrix(next, dx, dy);
  }

  void _toHero(_View v, Size vp) {
    final cur = _ctrl.value.getMaxScaleOnAxis();
    final sh = math.min(v.scale * 7, math.max(v.scale * 2.4, cur));
    final hp = _line.at(widget.heroPos) - v.rect.topLeft;
    final w = v.rect.width * sh;
    final h = v.rect.height * sh;
    final tx = (vp.width / 2 - hp.dx * sh).clamp(math.min(0.0, vp.width - w), 0.0).toDouble();
    final ty = (vp.height / 2 - hp.dy * sh).clamp(math.min(0.0, vp.height - h), 0.0).toDouble();
    _setMatrix(sh, tx, ty);
  }

  bool get _heroHere {
    final g = _geo;
    return widget.heroPos >= g.start - 1 && widget.heroPos <= g.end + 1;
  }

  _Frame _frameFor() {
    final f = _frame;
    if (f != null && f.hero == widget.heroPos) return f;
    final g = _geo;
    final line = _line;
    final hp = widget.heroPos.clamp(g.start, g.end).toDouble();
    final segs = <(Path, Color)>[];
    for (var i = 0; i < g.segs.length && i < g.segPaths.length; i++) {
      final s = g.segs[i];
      if (s.b <= hp) {
        segs.add((g.segPaths[i], Palette.zone(s.zone)));
      } else if (s.a < hp) {
        segs.add((line.subPath(s.a, hp), Palette.zone(s.zone)));
      }
    }
    final dir = line.dirAt(widget.heroPos);
    final made = _Frame(
      widget.heroPos,
      g.pictureFor(widget.heroPos),
      segs,
      hp > g.start + 1 ? line.subPath(g.start, hp) : null,
      line.at(widget.heroPos),
      Offset(dir.dy, -dir.dx),
      _heroHere,
    );
    _frame = made;
    return made;
  }

  List<_Jewel> _jewelsFor() {
    final j = _jewels;
    if (j != null && _jewelsHero == widget.heroPos) return j;
    final w = widget.content.world;
    final g = _geo;
    final line = _line;
    final out = <_Jewel>[];
    for (final p in w.places) {
      if (p['virtual'] == true) continue;
      final at = w.posOf['${p['id']}'];
      if (at == null || at < g.start - 1 || at > g.end + 1) continue;
      final kind = p['kind'];
      out.add(_Jewel(line.at(at), kind == 'city' || kind == 'start' || kind == 'finish', at <= widget.heroPos + 1));
    }
    _jewels = out;
    _jewelsHero = widget.heroPos;
    return out;
  }

  List<MapMark> _allMarks(_Frame frame) => <MapMark>[
    ...widget.marks,
    if (frame.heroHere) MapMark(
      id: '_hero', at: frame.heroPt, shift: frame.heroNormal * _ChapterPainter._hero,
      child: const Art('assets/art/hero/sergey_marker.svg', width: _markerSize, height: _markerSize, fit: BoxFit.contain),
    ),
  ];

  Offset _screenOf(MapMark mk, Offset origin) =>
      mapMarkCenters(_allMarks(_frameFor()), _ctrl.value, origin)[mk.id] ??
      MatrixUtils.transformPoint(_ctrl.value, mk.at - origin) + mk.shift;

  void _onTap(TapUpDetails d, Offset origin) {
    final screen = MatrixUtils.transformPoint(_ctrl.value, d.localPosition);
    String? best;
    var bestD = 24.0;
    final centers = mapMarkCenters(_allMarks(_frameFor()), _ctrl.value, origin);
    for (final mk in widget.marks) {
      if (!mk.tappable) continue;
      final dd = (centers[mk.id]! - screen).distance;
      if (dd < bestD) {
        bestD = dd;
        best = mk.id;
      }
    }
    widget.onSelect(best);
  }

  MapMark? get _selectedMark {
    final id = widget.selectedId;
    if (id == null) return null;
    for (final mk in widget.marks) {
      if (mk.id == id) return mk;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // В неограниченной оси (ListView, Column без Expanded) вид получил бы бесконечный размер
      // и масштаб NaN — карта пустая. Берём ширину экрана / запасную высоту и задаём размер явно.
      final vp = Size(
        c.hasBoundedWidth ? c.maxWidth : MediaQuery.sizeOf(context).width,
        c.hasBoundedHeight ? c.maxHeight : 320,
      );
      final v = _viewFor(vp);
      final origin = v.rect.topLeft;
      final zoomOnly = _vp == vp && _lastFit == widget.fitTick && _lastHero == widget.heroTick && _lastZoom != widget.zoomTick;
      final changed = _vp != vp || _lastFit != widget.fitTick || _lastHero != widget.heroTick || _lastZoom != widget.zoomTick;
      if (changed) {
        final heroOnly = _vp == null ? widget.focusHeroOnStart : (_vp == vp && _lastFit == widget.fitTick);
        final zoomIn = widget.zoomIn;
        _vp = vp;
        _lastFit = widget.fitTick;
        _lastHero = widget.heroTick;
        _lastZoom = widget.zoomTick;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (zoomOnly) {
            _zoom(v, vp, zoomIn);
          } else if (heroOnly && _heroHere) {
            _toHero(v, vp);
          } else {
            _fit(v);
          }
          if (!_ready) setState(() => _ready = true);
        });
      }
      final frame = _frameFor();
      final sel = _selectedMark;
      final marks = _allMarks(frame);
      return SizedBox.fromSize(
        size: vp,
        child: ClipRect(
          child: Opacity(
            opacity: _ready ? 1 : 0,
            child: Stack(
              children: [
                Positioned.fill(
                  child: InteractiveViewer(
                    transformationController: _ctrl,
                    constrained: false,
                    minScale: v.scale,
                    maxScale: v.scale * 7,
                    boundaryMargin: EdgeInsets.zero,
                    onInteractionStart: (_) {
                      if (widget.selectedId != null) widget.onSelect(null);
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => _onTap(d, origin),
                      child: SizedBox(
                        width: v.rect.width,
                        height: v.rect.height,
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _ChapterPainter(
                              line: _line,
                              geo: _geo,
                              frame: frame,
                              jewels: _jewelsFor(),
                              marks: marks,
                              origin: origin,
                              ctrl: _ctrl,
                              night: widget.night,
                              terrain: _terrain,
                              // кольцо — только у значков прямо на точке (место, ночёвка)
                              selected: (sel == null || sel.shift != Offset.zero) ? null : sel.at,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: Flow(
                      delegate: _MarksFlow(_ctrl, marks, origin),
                      children: [for (final mk in marks) mk.child],
                    ),
                  ),
                ),
                if (sel != null)
                  Positioned.fill(
                    child: ValueListenableBuilder<Matrix4>(
                      valueListenable: _ctrl,
                      builder: (context, m, _) => _popup(context, sel, origin, vp),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _popup(BuildContext context, MapMark sel, Offset origin, Size vp) {
    final body = widget.popupBuilder(context, sel.id);
    if (body == null) return const SizedBox.shrink();
    final p = _screenOf(sel, origin);
    final width = math.min(220.0, vp.width - 16);
    final left = (p.dx - width / 2).clamp(8.0, math.max(8.0, vp.width - 8 - width)).toDouble();
    final above = p.dy > vp.height * 0.45;
    final ax = (p.dx - left).clamp(16.0, width - 16).toDouble();
    final card = _PopCard(arrowX: ax, arrowDown: above, child: body);
    // Карточка в Stack поверх всего экрана карты: тап мимо неё уходит в карту и закрывает её.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (above)
          Positioned(left: left, width: width, bottom: vp.height - p.dy + 16, child: card)
        else
          Positioned(left: left, width: width, top: p.dy + 16, child: card),
      ],
    );
  }
}

/// Всплывающая карточка: #16222F, рамка #2C4560, радиус 14, стрелка к значку.
class _PopCard extends StatelessWidget {
  const _PopCard({required this.arrowX, required this.arrowDown, required this.child});

  final double arrowX;
  final bool arrowDown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const side = BorderSide(color: Palette.chipLine);
    final arrow = Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: Palette.inkRaised,
          border: arrowDown ? const Border(right: side, bottom: side) : const Border(left: side, top: side),
        ),
      ),
    );
    return GestureDetector(
      onTap: () {},
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
            decoration: BoxDecoration(
              color: Palette.inkRaised,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Palette.chipLine),
              boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 28, offset: Offset(0, 12))],
            ),
            child: child,
          ),
          if (arrowDown)
            Positioned(left: arrowX - 6, bottom: -6, child: arrow)
          else
            Positioned(left: arrowX - 6, top: -6, child: arrow),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- мини-карта всего пути

class _MiniFit {
  _MiniFit(Rect b, Size size) : bounds = b {
    const pad = 7.0;
    final w = size.width - pad * 2;
    final h = size.height - pad - 18;
    k = math.min(w / math.max(b.width, 1e-6), h / math.max(b.height, 1e-6));
    ox = pad + (w - b.width * k) / 2;
    oy = pad + (h - b.height * k) / 2;
  }

  final Rect bounds;
  late final double k;
  late final double ox;
  late final double oy;

  Offset toUnits(Offset s) => Offset(bounds.left + (s.dx - ox) / k, bounds.top + (s.dy - oy) / k);
}

const _miniSize = Size(74, 112);
const _miniOther = Color(0xFF56677A);

/// Мини-карта всего пути: маршрут по главам, рамка открытой главы, точка героя и финиш.
/// Тап выбирает главу по ближайшему месту маршрута.
class MiniRouteMap extends StatelessWidget {
  const MiniRouteMap({
    super.key,
    required this.content,
    required this.viewCh,
    required this.heroPos,
    required this.label,
    required this.semanticsLabel,
    required this.onPick,
  });

  final GameContent content;
  final int viewCh;
  final double heroPos;
  final String label;
  final String semanticsLabel;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final line = RouteLine.of(content);
    return Semantics(
      button: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: GestureDetector(
        onTapUp: (d) {
          final u = _MiniFit(line.bounds, _miniSize).toUnits(d.localPosition);
          final (_, pos) = line.nearest(u);
          onPick(content.world.chapterAt(pos));
        },
        child: Container(
          width: _miniSize.width,
          height: _miniSize.height,
          decoration: BoxDecoration(
            color: const Color(0xF00E1621),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Palette.chipLine),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _MiniPainter(line: line, world: content.world, viewCh: viewCh, heroPos: heroPos),
                  ),
                ),
                Positioned(
                  left: 2,
                  right: 2,
                  bottom: 4,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: const TextStyle(fontSize: 9, color: Palette.parchmentDim),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniPainter extends CustomPainter {
  _MiniPainter({required this.line, required this.world, required this.viewCh, required this.heroPos});

  final RouteLine line;
  final World world;
  final int viewCh;
  final double heroPos;

  @override
  void paint(Canvas canvas, Size size) {
    final f = _MiniFit(line.bounds, size);
    final k = f.k;
    canvas.save();
    canvas.translate(f.ox - line.bounds.left * k, f.oy - line.bounds.top * k);
    canvas.scale(k, k);
    final water = solid(const Color(0xFF1D4A66), 0.8);
    for (final p in line.water) {
      canvas.drawPath(p, water);
    }
    for (final c in world.chapters) {
      final id = toI(c['id']);
      if (id == viewCh) continue;
      canvas.drawPath(line.chapterPath(world, id), stroke(1.6 / k, _miniOther));
    }
    canvas.drawPath(line.chapterPath(world, viewCh), stroke(2.6 / k, Palette.accent));
    final r = line.chapterRect(world, viewCh).inflate(3 / k);
    canvas.drawRect(r, stroke(1 / k, Palette.parchment)..strokeJoin = StrokeJoin.miter);
    final fin = line.pts.isEmpty ? Offset.zero : line.pts.last;
    canvas.drawCircle(fin, 2.4 / k, solid(Palette.parchment));
    final h = line.at(heroPos);
    canvas.drawCircle(h, 2.6 / k, solid(Palette.accent));
    canvas.drawCircle(h, 2.6 / k, stroke(1 / k));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MiniPainter old) =>
      !identical(old.line, line) || old.viewCh != viewCh || old.heroPos != heroPos;
}
