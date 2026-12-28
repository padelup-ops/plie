import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'cards.dart';
import 'catalog.dart';
import 'design.dart';
import 'tile.dart';

/// L'humeur d'un autocollant : content, effrayé (le couteau est sur lui), les yeux plissés (un voisin est coupé).
enum Mood { calm, scared, wince }

const _ink = Color(0xFF231815);
const _soon = Color(0xFFC77F0A);
const _priceInk = Color(0xFF85665C);
const _white = Color(0xFFFFFFFF);

/// Un abonnement en autocollant : la tuile du service avec un visage, son nom et son prix dessous, et la pastille
/// du prochain paiement. Tout est dessiné autour de l'origine, à l'échelle 1, dans [bounds].
class StickerArt {
  StickerArt({
    required this.service,
    required String name,
    required this.price,
    required this.month,
    required this.dayOfMonth,
    required this.soon,
    this.card,
  }) {
    // Un nom long rapetisse un peu avant d'être abrégé.
    final size = (12.8 * _nameW / textWidth(name, _named(12.8))).clamp(10.6, 12.8);
    _nameStyle = _named(size);
    this.name = _fit(name, _nameStyle);
    final textW = math.max(
      textWidth(this.name, _nameStyle),
      textWidth(price, _priceStyle) + (card == null ? 0 : _cardW + 4),
    );
    final labelW = (textW + 26).clamp(72.0, 116.0);
    _label = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(0, 28), width: labelW, height: 43),
      const Radius.circular(17),
    );
    final neck = Path()..addRect(const Rect.fromLTRB(-_tile * 0.42, -6, _tile * 0.42, 16));
    var shape = Path()..addRRect(_tileShape.inflate(_edge));
    for (final part in [neck, Path()..addRRect(_label), Path()..addOval(Rect.fromCircle(center: _badge, radius: 18))]) {
      shape = Path.combine(PathOperation.union, shape, part);
    }
    outline = shape;
  }

  final Service service;
  late final String name;
  late final TextStyle _nameStyle;
  final String price;

  /// Le prochain paiement : « DEC » et 18 ; [soon] le passe en orange.
  final String month;
  final int dayOfMonth;
  final bool soon;
  final CardBrand? card;

  /// Le contour blanc, d'un seul tenant.
  late final Path outline;
  late final RRect _label;
  ui.Picture? _body;

  static const _tile = 72.0;
  static const _edge = 5.0;
  static const _center = Offset(0, -34);
  static const _badge = Offset(35, -66);
  static const _cardW = 15.0;

  static final _tileShape = RRect.fromRectAndRadius(
    Rect.fromCenter(center: _center, width: _tile, height: _tile),
    const Radius.circular(_tile * D.tileRadius),
  );

  /// La place d'un autocollant, contour et pastille compris.
  static const bounds = Rect.fromLTRB(-58, -85, 58, 50);

  static const _nameW = 92.0;
  static TextStyle _named(double size) => inter(size, bold, _ink, spacing: -0.2);
  static final _priceStyle = inter(12, semibold, _priceInk, tabular: true);

  static String _fit(String name, TextStyle style) {
    if (textWidth(name, style) <= _nameW + 0.5) return name;
    var chars = name.characters;
    while (chars.length > 1 && textWidth('${chars.string.trimRight()}…', style) > _nameW) {
      chars = chars.skipLast(1);
    }
    return '${chars.string.trimRight()}…';
  }

  bool contains(Offset p) => outline.contains(p);

  void dispose() => _body?.dispose();

  /// Tout sauf le visage : dessiné une fois, puis rejoué à chaque image.
  void _paintBody(Canvas canvas) {
    canvas.drawPath(outline, Paint()..color = _white);
    canvas.drawRRect(_tileShape, Paint()..color = service.bg);
    if (service.bg.computeLuminance() > 0.85) {
      canvas.drawRRect(_tileShape.deflate(0.5), Paint()..color = const Color(0xFFF4F3F1));
    }
    canvas.save();
    canvas.translate(_center.dx, _center.dy - 13.5);
    paintLogo(canvas, service, _tile * 0.58);
    canvas.restore();
    // La pastille du jour.
    canvas.drawCircle(_badge, 18, Paint()..color = _white);
    canvas.drawCircle(
      _badge,
      13.8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = soon ? 2 : 1.2
        ..color = soon ? const Color(0xFFE0930F) : const Color(0xFFD4D2D0),
    );
    drawText(
      canvas,
      month,
      inter(month.characters.length > 3 ? 5.6 : 6.6, bold, soon ? _soon : _priceInk, spacing: 0.2),
      _badge + const Offset(0, -5.6),
    );
    drawText(canvas, '$dayOfMonth', inter(12, bold, soon ? _soon : _ink), _badge + const Offset(0, 4));
    // Le nom et le prix.
    drawText(canvas, name, _nameStyle, const Offset(0, 20.5));
    final brand = card;
    if (brand == null) {
      drawText(canvas, price, _priceStyle, const Offset(0, 37));
    } else {
      final width = textWidth(price, _priceStyle) + _cardW + 4;
      paintCardMark(canvas, brand, Offset(-width / 2 + _cardW / 2, 37), _cardW);
      drawText(canvas, price, _priceStyle, Offset(width / 2, 37), ax: 1);
    }
  }

  /// [look] : où regardent les yeux, de -1 à 1 dans chaque sens ; [blink] : 1 pour des paupières fermées.
  void paint(Canvas canvas, {Mood mood = Mood.calm, Offset look = Offset.zero, double blink = 0, bool shadow = true}) {
    if (shadow) {
      canvas.drawPath(
        outline.shift(const Offset(0, 2.2)),
        Paint()
          ..color = const Color(0x40594A33)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
      );
    }
    canvas.drawPicture(
      _body ??= () {
        final recorder = ui.PictureRecorder();
        _paintBody(Canvas(recorder));
        return recorder.endRecording();
      }(),
    );
    _paintFace(canvas, mood, look, blink);
  }

  void _paintFace(Canvas canvas, Mood mood, Offset look, double blink) {
    final light = service.bg.computeLuminance() > 0.55;
    final dark = service.bg.computeLuminance() < 0.09;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.9
      ..color = dark ? _white : _ink;
    const at = Offset(0, -18);
    const gap = 9.0;
    final cheeks = Paint()..color = const Color(0x8CF49AB5);
    for (final side in const [-1.0, 1.0]) {
      canvas.drawOval(Rect.fromCenter(center: at + Offset(side * 18, 8.5), width: 7, height: 4.4), cheeks);
      final eye = at + Offset(side * gap, 0);
      if (mood == Mood.wince) {
        // > <
        canvas.drawPath(
          Path()
            ..moveTo(eye.dx + side * 3.2, eye.dy - 3.2)
            ..lineTo(eye.dx - side * 2.6, eye.dy)
            ..lineTo(eye.dx + side * 3.2, eye.dy + 3.2),
          pen,
        );
        continue;
      }
      final open = 1 - blink;
      final wide = mood == Mood.scared ? 1.18 : 1.0;
      if (open < 0.15) {
        canvas.drawLine(eye + const Offset(-4, 0.5), eye + const Offset(4, 0.5), pen);
        continue;
      }
      canvas.save();
      canvas.translate(eye.dx, eye.dy);
      canvas.scale(wide, wide * open);
      if (light) {
        final pupil = look.scale(1.3, 1.3);
        canvas.drawOval(Rect.fromCenter(center: pupil, width: 6.6, height: 8.6), Paint()..color = _ink);
        canvas.drawCircle(pupil + const Offset(1.1, -1.8), 1.15, Paint()..color = _white);
      } else {
        canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 11, height: 13), Paint()..color = _white);
        final pupil = look.scale(2.1, 2.6);
        final r = mood == Mood.scared ? 2.7 : 3.4;
        canvas.drawCircle(pupil, r, Paint()..color = _ink);
        canvas.drawCircle(pupil + const Offset(1.1, -1.2), r * 0.34, Paint()..color = _white);
      }
      canvas.restore();
    }
    final mouth = at + const Offset(0, 10);
    switch (mood) {
      case Mood.calm:
        canvas.drawPath(
          Path()
            ..moveTo(mouth.dx - 4.2, mouth.dy - 1)
            ..quadraticBezierTo(mouth.dx, mouth.dy + 5, mouth.dx + 4.2, mouth.dy - 1),
          pen,
        );
      case Mood.scared:
        canvas.drawOval(
          Rect.fromCenter(center: mouth + const Offset(0, 0.6), width: 5, height: 6.4),
          Paint()..color = pen.color,
        );
      case Mood.wince:
        canvas.drawPath(
          Path()
            ..moveTo(mouth.dx - 4, mouth.dy + 1)
            ..quadraticBezierTo(mouth.dx - 2, mouth.dy - 2, mouth.dx, mouth.dy + 0.5)
            ..quadraticBezierTo(mouth.dx + 2, mouth.dy + 3, mouth.dx + 4, mouth.dy),
          pen,
        );
    }
  }
}

/// Le couteau, en autocollant lui aussi : la lame vers la gauche, le manche vers la droite, l'origine au milieu.
abstract final class Knife {
  static const length = 96.0;

  /// Le milieu de la lame et le milieu du manche, depuis l'origine.
  static const blade = Offset(-22, 2);
  static const handle = Offset(28, 0);

  static final _bladeShape = Path()
    ..moveTo(6, -11)
    ..lineTo(-14, -10.5)
    ..cubicTo(-30, -9.5, -41, -1, -45, 10.5)
    ..lineTo(6, 10.5)
    ..close();
  static final _shine = Path()
    ..moveTo(6, 3)
    ..lineTo(-39.5, 3)
    ..cubicTo(-42, 5.4, -44, 8, -45, 10.5)
    ..lineTo(6, 10.5)
    ..close();
  static final _bolster = RRect.fromRectAndRadius(const Rect.fromLTRB(4, -13, 10.5, 13), const Radius.circular(2.6));
  static final _grip = RRect.fromRectAndRadius(const Rect.fromLTRB(9, -9, 47, 9), const Radius.circular(7));
  static final Path _outline = () {
    // Le contour blanc : chaque pièce, épaissie du même trait.
    var shape = Path()..addRRect(_grip.inflate(4.5));
    shape = Path.combine(PathOperation.union, shape, Path()..addRRect(_bolster.inflate(4)));
    return Path.combine(PathOperation.union, shape, _bladeShape);
  }();

  static void paint(Canvas canvas, {double lift = 0}) {
    final white = Paint()
      ..color = _white
      ..strokeWidth = 9
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final shade = Paint()
      ..color = const Color(0x4D3A3020)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.5 + 4 * lift);
    final drop = Offset(0, 2.5 + 7 * lift);
    canvas.save();
    canvas.translate(drop.dx, drop.dy);
    canvas.drawPath(_outline, shade);
    canvas.drawPath(
      _bladeShape,
      Paint()
        ..color = shade.color
        ..maskFilter = shade.maskFilter
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    canvas.drawPath(_bladeShape, white);
    canvas.drawPath(_outline, Paint()..color = _white);
    canvas.drawPath(_bladeShape, Paint()..color = const Color(0xFFC6D1DF));
    canvas.drawPath(_shine, Paint()..color = const Color(0xFFEAF0F8));
    canvas.drawRRect(_bolster, Paint()..color = const Color(0xFF8C99B3));
    canvas.drawRRect(_grip, Paint()..color = const Color(0xFF2B3050));
    for (final x in const [20.0, 34.0]) {
      canvas.drawCircle(Offset(x, 0), 2, Paint()..color = const Color(0xFFD5DBE8));
    }
  }
}
