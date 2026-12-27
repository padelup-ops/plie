import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'calendar_page.dart';
import 'design.dart';

/// Durée d'une page qui tourne, en secondes.
const flipSeconds = 0.767;

/// Les anneaux sont devant la feuille au début, quand elle se soulève, et à la fin, quand elle se rabat
/// derrière eux ; entre ces deux instants la feuille passe par-dessus la reliure et les cache.
const ringsHiddenFrom = 0.335;
const ringsHiddenUntil = 0.575;

/// La forme de la feuille à un instant donné, relevée image par image sur la vidéo du concept.
/// Le long de la feuille (0 à la reliure, 1 au bord libre) : à plat jusqu'au décollement [lift], puis un arc de
/// rayon [radius] jusqu'à l'angle [angle], puis tout droit. [twist] vrille un peu la feuille (le côté droit
/// monte), [fold] la rabat vers la reliure à la fin, [alpha] l'efface.
class FlipPose {
  const FlipPose(this.lift, this.angle, this.radius, this.twist, this.fold, this.alpha);

  final double lift;
  final double angle;
  final double radius;
  final double twist;
  final double fold;
  final double alpha;
}

// temps (s), décollement, angle (°), rayon, vrille (°), repli, opacité
const _keys = <List<double>>[
  [0.000, 1.000, 0.0, 0.200, 0.0, 1.000, 1.00],
  [0.033, 0.720, 42.0, 0.200, 3.5, 1.000, 1.00],
  [0.067, 0.620, 50.0, 0.200, 5.0, 1.000, 1.00],
  [0.117, 0.470, 80.0, 0.200, 5.2, 1.000, 1.00],
  [0.167, 0.385, 95.0, 0.200, 5.2, 1.000, 1.00],
  [0.217, 0.280, 106.5, 0.200, 5.2, 1.000, 1.00],
  [0.267, 0.200, 115.0, 0.200, 5.0, 1.000, 1.00],
  [0.317, 0.126, 120.0, 0.200, 5.0, 1.000, 1.00],
  [0.367, 0.050, 128.5, 0.200, 3.8, 1.000, 1.00],
  [0.417, 0.000, 134.0, 0.180, 3.8, 1.000, 1.00],
  [0.467, 0.000, 134.0, 0.116, 3.0, 1.000, 1.00],
  [0.500, 0.000, 128.0, 0.072, 2.3, 1.000, 1.00],
  [0.533, 0.000, 128.0, 0.030, 2.0, 0.837, 1.00],
  [0.550, 0.000, 128.0, 0.025, 2.0, 0.807, 1.00],
  [0.567, 0.000, 128.0, 0.020, 2.0, 0.771, 1.00],
  [0.583, 0.000, 128.0, 0.020, 1.6, 0.734, 1.00],
  [0.600, 0.000, 128.0, 0.020, 1.2, 0.680, 1.00],
  [0.617, 0.000, 128.0, 0.020, 0.8, 0.623, 1.00],
  [0.633, 0.000, 128.0, 0.020, 0.4, 0.541, 1.00],
  [0.650, 0.000, 128.0, 0.020, 0.2, 0.449, 1.00],
  [0.667, 0.000, 128.0, 0.020, 0.0, 0.368, 1.00],
  [0.683, 0.000, 128.0, 0.020, 0.0, 0.286, 1.00],
  [0.700, 0.000, 128.0, 0.020, 0.0, 0.186, 1.00],
  [0.717, 0.000, 128.0, 0.020, 0.0, 0.119, 1.00],
  [0.733, 0.000, 128.0, 0.020, 0.0, 0.050, 0.85],
  [0.750, 0.000, 128.0, 0.020, 0.0, 0.016, 0.45],
  [0.767, 0.000, 128.0, 0.020, 0.0, 0.000, 0.00],
];

FlipPose poseAt(double t) {
  List<double> a = _keys.first, b = _keys.first;
  var u = 0.0;
  if (t >= _keys.last[0]) {
    a = b = _keys.last;
  } else if (t > 0) {
    for (var i = 1; i < _keys.length; i++) {
      if (t <= _keys[i][0]) {
        a = _keys[i - 1];
        b = _keys[i];
        u = (t - a[0]) / (b[0] - a[0]);
        break;
      }
    }
  }
  double mix(int k) => a[k] + (b[k] - a[k]) * u;
  return FlipPose(mix(1), mix(2), mix(3), mix(4), mix(5), mix(6));
}

/// L'image d'une feuille, avec une marge transparente autour : c'est elle, et non le bord des triangles,
/// qui dessine le contour, et il reste lisse quand la feuille se déforme.
class SheetImage {
  SheetImage(void Function(ui.Canvas canvas) paint, this.scale) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(scale);
    canvas.translate(margin, margin);
    paint(canvas);
    final picture = recorder.endRecording();
    image = picture.toImageSync(
      ((D.cardW + margin * 2) * scale).ceil(),
      ((D.cardH + margin * 2) * scale).ceil(),
    );
    picture.dispose();
    shader = ui.ImageShader(
      image,
      ui.TileMode.decal,
      ui.TileMode.decal,
      Float64List.fromList(const [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
      filterQuality: ui.FilterQuality.low,
    );
  }

  static const margin = 3.0;

  final double scale;
  late final ui.Image image;
  late final ui.ImageShader shader;

  void dispose() {
    shader.dispose();
    image.dispose();
  }
}

const _camera = 14.0; // distance de l'œil, en hauteurs de page
const _rows = 96;

class _Row {
  _Row(this.s, this.y, this.z, this.angle);
  final double s;
  double y;
  double z;
  final double angle;
}

/// Dessine la feuille en train de tourner, origine au coin haut gauche de la page au repos.
/// [front] est la page elle-même, [back] son dos (du papier nu).
void paintFlip(ui.Canvas canvas, SheetImage front, SheetImage back, double t) {
  final pose = poseAt(t);
  if (pose.alpha <= 0) return;
  const length = D.cardH, width = D.cardW;
  final lift = pose.lift * length;
  final radius = math.max(1.0, pose.radius * length);
  final angle = pose.angle * math.pi / 180;
  final arc = radius * angle;
  final camera = _camera * length;

  _Row at(double s) {
    if (s <= lift) return _Row(s, s, 0, 0);
    if (s - lift <= arc) {
      final th = (s - lift) / radius;
      return _Row(s, lift + radius * math.sin(th), radius * (1 - math.cos(th)), th);
    }
    final rest = s - lift - arc;
    return _Row(
      s,
      lift + radius * math.sin(angle) + rest * math.cos(angle),
      radius * (1 - math.cos(angle)) + rest * math.sin(angle),
      angle,
    );
  }

  // Le profil de la feuille, de la reliure au bord libre, avec une rangée exactement là où elle se retourne
  // et une dernière un peu au-delà du bord (dans la marge transparente de l'image).
  final turn = angle > math.pi / 2 ? lift + radius * math.pi / 2 : double.infinity;
  final stops = <double>[for (var i = 0; i <= _rows; i++) length * i / _rows, length + SheetImage.margin * 0.6];
  if (turn < length) stops.add(turn);
  stops.sort();
  final rows = [for (final s in stops) at(s)];
  for (final row in rows) {
    row.y *= pose.fold;
    row.z *= pose.fold;
  }
  var zMax = 1e-6, silhouette = -double.infinity;
  for (final row in rows) {
    zMax = math.max(zMax, row.z);
    silhouette = math.max(silhouette, row.y);
  }

  // L'ombre de la feuille sur la page du dessous, juste sous le pli. Elle est large tant qu'une bonne part de
  // la feuille surplombe la page, puis se réduit à un filet quand la feuille est passée de l'autre côté.
  if (lift < length - 0.01) {
    final overhang = (silhouette / (0.18 * length)).clamp(0.0, 1.0);
    final strength =
        math.min(1.0, zMax / (0.12 * length)) * pose.alpha * (0.6 + 0.4 * overhang) * (pose.fold / 0.5).clamp(0.0, 1.0);
    final reach = 14 + 48 * overhang;
    final y = silhouette * (camera / (camera - radius));
    canvas.save();
    canvas.clipRRect(pageShape);
    canvas.drawRect(
      ui.Rect.fromLTWH(0, math.max(0, y - 4), width, reach + 8),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset(0, y - 4),
          ui.Offset(0, y + reach),
          [
            ui.Color.fromRGBO(0, 0, 0, 0.20 * strength),
            ui.Color.fromRGBO(0, 0, 0, 0.12 * strength),
            ui.Color.fromRGBO(0, 0, 0, 0.04 * strength),
            const ui.Color(0x00000000),
          ],
          const [0, 0.35, 0.7, 1],
        ),
    );
    canvas.restore();
  }

  final twist = math.tan(pose.twist * math.pi / 180) * (zMax > 0.02 * length ? 1 : zMax / (0.02 * length));
  const m = SheetImage.margin;
  final k = front.scale;
  final alpha = (pose.alpha * 255).round().clamp(0, 255);

  // Une bande de triangles par face. Le long de la feuille, on s'approche de l'œil : dessiner les rangées dans
  // l'ordre suffit pour que ce qui est devant recouvre ce qui est derrière.
  void strip(Iterable<_Row> part, SheetImage sheet, int Function(_Row row) shade) {
    final list = part.toList();
    if (list.length < 2) return;
    final positions = Float32List(list.length * 4);
    final texture = Float32List(list.length * 4);
    final colors = Int32List(list.length * 2);
    for (var i = 0; i < list.length; i++) {
      final row = list[i];
      final scale = camera / (camera - row.z);
      final lean = twist * math.pow(math.min(1.0, row.z / zMax), 0.8);
      final half = (width / 2 + m) * scale;
      // Légère perspective autour du centre de la page ; l'axe du regard passe par la reliure.
      positions[i * 4] = width / 2 - half;
      positions[i * 4 + 1] = row.y * scale + lean * half;
      positions[i * 4 + 2] = width / 2 + half;
      positions[i * 4 + 3] = row.y * scale - lean * half;
      texture[i * 4] = 0;
      texture[i * 4 + 1] = (row.s + m) * k;
      texture[i * 4 + 2] = (width + m * 2) * k;
      texture[i * 4 + 3] = (row.s + m) * k;
      final grey = shade(row);
      colors[i * 2] = colors[i * 2 + 1] = (alpha << 24) | (grey << 16) | (grey << 8) | grey;
    }
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangleStrip,
      positions,
      textureCoordinates: texture,
      colors: colors,
    );
    canvas.drawVertices(vertices, ui.BlendMode.modulate, ui.Paint()..shader = sheet.shader);
    vertices.dispose();
  }

  // Le devant : la page, un peu assombrie là où elle se cambre.
  strip(rows.where((row) => row.s <= turn), front, (row) {
    final bend = math.min(1.0, row.angle / (math.pi / 2));
    return (255 * (1 - 0.10 * bend * bend)).round();
  });
  // Le dos : du papier nu, assombri près du pli et le long du bord libre (mesuré sur la vidéo). Quand la
  // feuille se rabat, l'ombre du pli disparaît et celle du bord s'élargit.
  if (turn < length) {
    final endY = at(length).y * pose.fold;
    final collapse = ((1 - pose.fold) / 0.4).clamp(0.0, 1.0);
    final crease = 0.215 * ((pose.fold - 0.4) / 0.4).clamp(0.0, 1.0);
    final edge = 0.08 + 0.04 * collapse;
    final reach = 8 + 16 * collapse;
    strip(rows.where((row) => row.s >= turn), back, (row) {
      final fromCrease = math.max(0.0, silhouette - row.y);
      final fromEdge = math.max(0.0, row.y - endY);
      return (255 * (1 - crease * math.exp(-fromCrease / 46) - edge * math.exp(-fromEdge / reach))).round();
    });
  }
}
