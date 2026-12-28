import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:path_parsing/path_parsing.dart';

import 'model.dart';

/// Un service du catalogue (Netflix, Spotify…) et sa tuile : un fond, et un logo ou une ou deux lettres.
class Service {
  Service({
    required this.id,
    required this.name,
    required this.bg,
    required this.fg,
    this.border = false,
    this.scale = 0.70,
    this.top = false,
    this.mono,
    this._layers = const [],
  });

  /// La tuile d'un abonnement saisi à la main : son initiale sur la couleur choisie.
  factory Service.custom(String name, int color) {
    final trimmed = name.trim();
    final c = Color(color);
    return Service(
      id: '',
      name: trimmed,
      bg: c,
      fg: c.computeLuminance() > 0.6 ? const Color(0xFF111111) : const Color(0xFFFFFFFF),
      border: c.computeLuminance() > 0.85,
      mono: trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase(),
    );
  }

  final String id;
  final String name;
  final Color bg;
  final Color fg;
  final bool border;

  /// La part de la tuile occupée par le logo.
  final double scale;

  /// Proposé en premier à l'ajout.
  final bool top;
  final String? mono;
  final List<(Color, String)> _layers;
  List<(Color, Path)>? _glyph;

  /// Les couleurs du logo, dans l'ordre où elles sont peintes.
  List<(Color, String)> get layerColors => _layers;

  /// Le logo, dans une case de 24 x 24 : un tracé par couleur. Lu à la première utilisation.
  List<(Color, Path)> get glyph {
    return _glyph ??= [for (final (color, data) in _layers) (color, _parse(data))];
  }

  static Path _parse(String data) {
    final path = Path();
    try {
      writeSvgPathDataToPath(data, _PathWriter(path));
    } catch (_) {
      // Un tracé illisible donne une tuile sans logo plutôt qu'une app qui s'arrête.
      return Path();
    }
    return path;
  }
}

class _PathWriter extends PathProxy {
  _PathWriter(this.path);
  final Path path;

  @override
  void close() => path.close();

  @override
  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) =>
      path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

Color _hex(String rgb) => Color(0xFF000000 | int.parse(rgb, radix: 16));

class Catalog {
  Catalog(this.all) : _byId = {for (final s in all) s.id: s};

  factory Catalog.parse(String json) {
    final list = jsonDecode(json) as List;
    return Catalog([
      for (final e in list.cast<Map<String, dynamic>>())
        Service(
          id: e['id'] as String,
          name: e['name'] as String,
          bg: _hex(e['bg'] as String),
          fg: _hex(e['fg'] as String),
          border: e['border'] == true,
          scale: (e['scale'] as num?)?.toDouble() ?? 0.70,
          top: e['top'] == true,
          mono: e['mono'] as String?,
          layers: [
            if (e['path'] != null) (_hex(e['fg'] as String), e['path'] as String),
            for (final layer in (e['layers'] as List? ?? const []))
              (_hex((layer as Map)['color'] as String), layer['path'] as String),
          ],
        ),
    ]);
  }

  static Future<Catalog> load(AssetBundle bundle) async {
    return Catalog.parse(await bundle.loadString('assets/catalog.json'));
  }

  final List<Service> all;
  final Map<String, Service> _byId;
  final Map<String, Service> _custom = {};

  Service? byId(String? id) => id == null ? null : _byId[id];

  /// La tuile d'un abonnement : celle de son service, ou son initiale sur sa couleur.
  Service of(Subscription sub) {
    final known = sub.icon == null ? byId(sub.serviceId) : null;
    if (known != null) return known;
    return _custom['${sub.name}|${sub.color}'] ??= Service.custom(sub.name, sub.color);
  }
}
