import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'catalog.dart';
import 'design.dart';
import 'l10n.dart';
import 'model.dart';
import 'tile.dart';

/// La grille d'un mois : les jours affichés (avec ceux des mois voisins qui complètent les semaines) et leur place.
class MonthGrid {
  MonthGrid(this.year, this.month, this.weekStart) {
    final lead = (day(year, month, 1).weekday - weekStart + 7) % 7;
    rows = ((lead + daysInMonth(year, month)) / 7).ceil();
    days = [for (var i = 0; i < rows * 7; i++) day(year, month, 1 - lead + i)];
    // La page garde la même hauteur : les lignes se resserrent ou s'écartent selon le nombre de semaines.
    pitch = D.rowPitch * 5 / rows;
  }

  final int year;
  final int month;
  final int weekStart;
  late final int rows;
  late final List<DateTime> days;
  late final double pitch;

  bool inMonth(DateTime date) => date.month == month && date.year == year;

  Offset center(int index) {
    return Offset(D.gridInset + D.colPitch * (index % 7 + 0.5), D.gridTop + pitch * (index ~/ 7 + 0.5));
  }

  /// Le jour sous un point de la page, ou null.
  DateTime? dayAt(Offset p) {
    final col = ((p.dx - D.gridInset) / D.colPitch).floor();
    final row = ((p.dy - D.gridTop) / pitch).floor();
    if (col < 0 || col > 6 || row < 0 || row >= rows) return null;
    return days[row * 7 + col];
  }
}

/// Ce qu'une page montre : un mois, les paiements de ce mois, et le jour d'aujourd'hui.
class PageData {
  PageData({
    required this.year,
    required this.month,
    required this.today,
    required this.weekStart,
    required this.occurrences,
    required this.catalog,
  }) : grid = MonthGrid(year, month, weekStart);

  final int year;
  final int month;
  final DateTime today;
  final int weekStart;
  final List<Occurrence> occurrences;
  final Catalog catalog;
  final MonthGrid grid;

  List<Occurrence> on(DateTime date) => [
    for (final o in occurrences)
      if (o.date == date) o,
  ];
}

const _tilts = [-6.0, 5.0, -7.0, 6.0, -5.0, 6.0];

RRect get pageShape =>
    RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, D.cardW, D.cardH), const Radius.circular(D.cardRadius));

/// Le papier nu : la feuille, son bord, les trous de la reliure. C'est aussi le dos d'une page qui tourne.
void paintPaper(Canvas canvas) {
  canvas.drawRRect(pageShape, Paint()..color = D.paper);
  canvas.drawRRect(
    pageShape.deflate(0.5),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x16000000),
  );
  final hole = Paint()
    ..color = const Color(0x66000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0);
  for (var i = 0; i < D.rings; i++) {
    final x = D.cardW / 2 + (i - (D.rings - 1) / 2) * D.ringPitch;
    canvas.drawOval(Rect.fromCenter(center: Offset(x, 10.4), width: 8.8, height: 6.4), hole);
  }
}

void _chevron(Canvas canvas, double x, int direction, bool pressed) {
  if (pressed) canvas.drawCircle(Offset(x, D.headerY), 15.5, Paint()..color = D.pressed);
  final path = Path()
    ..moveTo(x - direction * 2.95, D.headerY - 6.2)
    ..lineTo(x + direction * 2.95, D.headerY)
    ..lineTo(x - direction * 2.95, D.headerY + 6.2);
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = pressed ? const Color(0xFF2A2A2C) : D.chevron,
  );
}

void _badge(Canvas canvas, Offset cell, int dayNumber, {required bool paid, required bool today}) {
  final style = inter(D.badgeSize, bold, today ? D.paper : D.ink);
  final text = '$dayNumber';
  final tw = textWidth(text, style);
  final w = paid ? tw + 16.2 : math.max(D.badgeH + 0.5, tw + 4.6);
  final left = cell.dx + (paid ? 0.0 : 4.3) - (w > 20 && !paid ? 1.5 : 0);
  final rect = RRect.fromRectAndRadius(
    Rect.fromLTWH(left, cell.dy + 2.9, w, D.badgeH),
    const Radius.circular(5.6),
  );
  canvas.drawRRect(
    rect.shift(const Offset(0, 0.7)),
    Paint()
      ..color = const Color(0x2B000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.7),
  );
  canvas.drawRRect(rect, Paint()..color = today ? D.ink : D.paper);
  final mid = rect.center.dy;
  drawText(canvas, text, style, Offset(rect.right - (paid ? 3.4 : (w - tw) / 2), mid), ax: 1);
  if (paid) {
    final x = rect.left + 3.6;
    canvas.drawPath(
      Path()
        ..moveTo(x, mid + 0.4)
        ..lineTo(x + 2.5, mid + 2.8)
        ..lineTo(x + 6.8, mid - 2.7),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = D.green,
    );
  }
}

/// Dessine une page du calendrier, origine au coin haut gauche de la page.
/// [pressed] : -1 ou 1 quand la flèche du mois précédent ou suivant est enfoncée.
void paintCalendarPage(Canvas canvas, PageData data, {int pressed = 0}) {
  paintPaper(canvas);

  // En-tête : le mois, l'année, les deux flèches.
  final nameWidth = drawText(
    canvas,
    monthTitle(data.month),
    inter(D.headerSize, semibold, D.ink, spacing: -0.7),
    const Offset(D.headerLeft, D.headerY),
    ax: 0,
  );
  drawText(
    canvas,
    '${data.year}',
    inter(D.headerSize, medium, D.year, spacing: -0.6),
    Offset(D.headerLeft + nameWidth + 4.3, D.headerY),
    ax: 0,
  );
  _chevron(canvas, D.prevX, -1, pressed < 0);
  _chevron(canvas, D.nextX, 1, pressed > 0);

  // Jours de la semaine.
  final grid = data.grid;
  final weekdayStyle = inter(D.weekdaysSize, regular, D.weekday);
  for (var col = 0; col < 7; col++) {
    final weekday = (data.weekStart - 1 + col) % 7 + 1;
    drawText(
      canvas,
      weekdayShort(weekday),
      weekdayStyle,
      Offset(D.gridInset + D.colPitch * (col + 0.5), D.weekdaysY),
    );
  }

  // Jours : un numéro, ou la tuile du service prélevé ce jour-là avec le numéro dans une pastille.
  var rank = 0;
  for (var i = 0; i < grid.days.length; i++) {
    final date = grid.days[i];
    final c = grid.center(i);
    final inMonth = grid.inMonth(date);
    final due = inMonth ? data.on(date) : const <Occurrence>[];
    final isToday = date == data.today;
    if (due.isNotEmpty) {
      final tilt = _tilts[rank % _tilts.length];
      rank++;
      final at = c + const Offset(-1.5, -3.0);
      if (due.length > 1) {
        // Deux prélèvements le même jour : la seconde tuile dépasse derrière la première.
        paintTile(
          canvas,
          data.catalog.of(due[1].sub),
          at + const Offset(5.0, -4.0),
          D.tileSize * 0.86,
          tilt: -tilt * 1.6,
          shadow: true,
        );
      }
      paintTile(canvas, data.catalog.of(due[0].sub), at, D.tileSize, tilt: tilt, shadow: true);
      _badge(canvas, c, date.day, paid: date.isBefore(data.today), today: isToday);
    } else if (isToday) {
      canvas.drawCircle(c, D.todaySize / 2, Paint()..color = D.ink);
      drawText(canvas, '${date.day}', inter(D.daySize, medium, D.paper, spacing: 0.15), c + const Offset(0, D.dayLift));
    } else {
      drawText(
        canvas,
        '${date.day}',
        inter(D.daySize, medium, inMonth ? D.ink : D.greyDay, spacing: 0.15),
        c + const Offset(0, D.dayLift),
      );
    }
  }
}

/// Les anneaux de la reliure, par-dessus le haut de la page.
void paintRings(Canvas canvas) {
  for (var i = 0; i < D.rings; i++) {
    final x = D.cardW / 2 + (i - (D.rings - 1) / 2) * D.ringPitch;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTRB(x - D.ringW / 2, D.ringTop, x + D.ringW / 2, D.ringBottom),
      const Radius.circular(D.ringW / 2),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(x - D.ringW / 2, 0),
          Offset(x + D.ringW / 2, 0),
          const [
            Color(0xFF74747A),
            Color(0xFFBDBDC2),
            Color(0xFFFFFFFF),
            Color(0xFFD0D0D4),
            Color(0xFF9E9EA4),
            Color(0xFF6C6C72),
          ],
          const [0, 0.18, 0.40, 0.62, 0.86, 1],
        ),
    );
    // Le bas de l'anneau s'enfonce dans le trou : il s'assombrit.
    canvas.drawRRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, D.ringBottom - 7),
          const Offset(0, D.ringBottom),
          const [Color(0x00000000), Color(0x47000000)],
        ),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.4
        ..color = const Color(0x24000000),
    );
  }
}

/// Sous la page du dessus : l'ombre du bloc et la tranche des pages suivantes.
void paintPadBase(Canvas canvas) {
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(4, 32, D.cardW - 8, D.cardH - 14),
      const Radius.circular(D.cardRadius),
    ),
    Paint()
      ..color = const Color(0x1A000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
  );
  for (var k = 2; k >= 1; k--) {
    final sheet = pageShape.shift(Offset(0, k * 3.45));
    canvas.drawRRect(sheet, Paint()..color = D.paper);
    canvas.drawRRect(
      sheet,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0x2E000000),
    );
  }
}
