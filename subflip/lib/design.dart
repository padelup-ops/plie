import 'package:flutter/widgets.dart';

/// Couleurs et mesures relevées sur la vidéo du concept, en points, pour un écran de 393 points de large.
abstract final class D {
  // Couleurs
  static const ink = Color(0xFF111111);
  static const grey = Color(0xFF939295);
  static const caption = Color(0xFF747478);
  static const year = Color(0xFF9A9A9D);
  static const greyLight = Color(0xFFBCBBBE);
  static const greyDay = Color(0xFFC9C9CC);
  static const weekday = Color(0xFF99989B);
  static const icon = Color(0xFF838387);
  static const chevron = Color(0xFF808084);
  static const pill = Color(0xFFF1F1F4);
  static const pillText = Color(0xFF5B5B60);
  static const pressed = Color(0xFFECEBF0);
  static const green = Color(0xFF1FA971);
  static const red = Color(0xFFD9363E);
  static const paper = Color(0xFFFFFFFF);
  static const line = Color(0x14000000);

  // Écran
  static const screenW = 393.0;
  static const maxContentW = 430.0;
  static const margin = 25.6;
  static const barH = 52.0;

  // La page du calendrier (origine : son coin haut gauche)
  static const cardW = 344.0;
  static const cardH = 307.5;
  static const cardRadius = 22.0;
  static const headerY = 33.5;
  static const headerLeft = 20.5;
  static const headerSize = 18.25;
  static const prevX = cardW - 67.2;
  static const nextX = cardW - 26.5;
  static const weekdaysY = 64.9;
  static const weekdaysSize = 11.2;
  static const gridTop = 80.44;
  static const rowPitch = 42.22;
  static const colPitch = 44.95;
  static const gridInset = 14.7;
  static const daySize = 14.25;

  /// Les numéros sont posés un peu au-dessus du centre de leur case, comme sur la vidéo.
  static const dayLift = -1.2;
  static const todaySize = 29.2;
  static const tileSize = 26.5;
  static const tileRadius = 0.27;
  static const badgeH = 15.0;
  static const badgeSize = 10.3;

  // La reliure
  static const rings = 12;
  static const ringPitch = 24.96;
  static const ringTop = -8.8;
  static const ringBottom = 12.2;
  static const ringW = 6.4;

  // Le bloc entier : la page, l'épaisseur des pages dessous, la place de la reliure au-dessus
  static const padTop = 10.0;
  static const padBottom = 14.0;

  // La liste
  static const listTile = 30.9;
  static const rowH = 45.7;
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
