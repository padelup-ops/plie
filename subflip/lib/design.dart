import 'package:flutter/widgets.dart';

/// Les couleurs de l'app, en clair et en sombre, relevées sur les vidéos du concept.
///
/// Le thème est unique pour toute l'app : [dark] change, puis tout l'écran se redessine ([lib/app.dart]).
abstract final class D {
  static bool dark = false;

  static Color _of(int light, int night) => Color(dark ? night : light);

  static Color get paper => _of(0xFFFFFFFF, 0xFF08080A);
  static Color get ink => _of(0xFF0A0A0B, 0xFFFAFAFA);
  static Color get grey => _of(0xFF8C8C91, 0xFF85858B);
  static Color get caption => _of(0xFF6A6A6F, 0xFFA2A2A8);
  static Color get greyLight => _of(0xFFC9C9CC, 0xFF3C3C41);

  /// Un fil dont le jour n'est pas encore passé.
  static Color get thread => _of(0xFFE1E1E3, 0xFF2B2B2F);
  static Color get line => _of(0xFFE6E6E8, 0xFF232327);

  /// Le fond d'un panneau, et d'une zone posée dessus.
  static Color get sheet => _of(0xFFFFFFFF, 0xFF1B1B20);
  static Color get pill => _of(0xFFF1F1F3, 0xFF26262B);
  static Color get pillText => _of(0xFF5B5B60, 0xFFB9B9BF);
  static Color get icon => _of(0xFF55555A, 0xFFB4B4BA);
  static Color get green => _of(0xFF0A7A55, 0xFF34D399);
  static Color get onGreen => _of(0xFFFFFFFF, 0xFF06281C);
  static Color get red => _of(0xFFDA2327, 0xFFF87171);
  static const barrier = Color(0x66000000);

  static const margin = 21.0;
  static const maxContentW = 640.0;
  static const tileRadius = 0.27;
}

const _family = 'Inter';

/// Le style de texte de l'app : Inter, sans interlignage ajouté.
TextStyle inter(
  double size,
  FontWeight weight,
  Color color, {
  bool tabular = false,
  double? height,
  double spacing = 0,
}) {
  return TextStyle(
    fontFamily: _family,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: spacing,
    decoration: TextDecoration.none,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );
}

const regular = FontWeight.w400;
const medium = FontWeight.w500;
const semibold = FontWeight.w600;
const bold = FontWeight.w700;

/// La hauteur des capitales et des chiffres d'Inter, en part de la taille du texte.
const capHeight = 0.727;

TextPainter _layout(String text, TextStyle style) {
  return TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();
}

/// Écrit un texte sur un canvas : ses capitales et ses chiffres sont centrés en hauteur sur [anchor],
/// et [ax] place l'ancre dans la largeur du texte (0 = début, 0.5 = milieu, 1 = fin).
/// Rend la largeur du texte.
double drawText(Canvas canvas, String text, TextStyle style, Offset anchor, {double ax = 0.5}) {
  final painter = _layout(text, style);
  // Les mesures de la ligne ne sont pas arrondies, contrairement à la taille du bloc de texte.
  final line = painter.computeLineMetrics().first;
  final cap = (style.fontSize ?? 14) * capHeight;
  // L'espacement des lettres est aussi ajouté après la dernière : il ne compte pas dans la largeur visible.
  final width = line.width - (style.letterSpacing ?? 0);
  painter.paint(canvas, Offset(anchor.dx - width * ax, anchor.dy + cap / 2 - line.baseline));
  painter.dispose();
  return width;
}

double textWidth(String text, TextStyle style) {
  final painter = _layout(text, style);
  final width = painter.computeLineMetrics().first.width - (style.letterSpacing ?? 0);
  painter.dispose();
  return width;
}
