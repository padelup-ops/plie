import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'catalog.dart';
import 'design.dart';

/// Dessine la tuile d'un service, centrée en [center] : un carré aux coins ronds, son logo ou ses lettres.
void paintTile(Canvas canvas, Service service, Offset center, double size, {double tilt = 0, bool shadow = false}) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  if (tilt != 0) canvas.rotate(tilt * math.pi / 180);
  final shape = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: size, height: size),
    Radius.circular(size * D.tileRadius),
  );
  if (shadow) {
    canvas.drawRRect(
      shape.shift(const Offset(0, 1.6)),
      Paint()
        ..color = const Color(0x2E000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6),
    );
  }
  canvas.drawRRect(shape, Paint()..color = service.bg);
  if (service.border) {
    canvas.drawRRect(
      shape.deflate(0.25),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5
        ..color = const Color(0x1F000000),
    );
  }
  paintLogo(canvas, service, size);
  canvas.restore();
}

/// Le logo seul (ou les lettres), centré sur l'origine, comme sur une tuile de côté [size].
void paintLogo(Canvas canvas, Service service, double size) {
  canvas.save();
  final mono = service.mono;
  if (mono != null) {
    final length = mono.characters.length;
    drawText(
      canvas,
      mono,
      inter(size * (length > 1 ? 0.40 : 0.52), bold, service.fg, spacing: length > 1 ? -size * 0.01 : 0),
      Offset.zero,
    );
  } else {
    final k = size * service.scale / 24;
    canvas.scale(k, k);
    canvas.translate(-12, -12);
    for (final (color, path) in service.glyph) {
      canvas.drawPath(path, Paint()..color = color);
    }
  }
  canvas.restore();
}

/// La tuile d'un service, comme widget (dans la liste, le formulaire, le choix du service).
class ServiceTile extends StatelessWidget {
  const ServiceTile(this.service, {super.key, this.size = D.listTile});

  final Service service;
  final double size;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(size: Size.square(size), painter: _TilePainter(service, size)),
    );
  }
}

class _TilePainter extends CustomPainter {
  _TilePainter(this.service, this.size);

  final Service service;
  final double size;

  @override
  void paint(Canvas canvas, Size box) {
    paintTile(canvas, service, box.center(Offset.zero), size);
  }

  @override
  bool shouldRepaint(_TilePainter old) => old.service != service || old.size != size;
}
