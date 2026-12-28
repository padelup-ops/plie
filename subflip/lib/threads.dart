import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import 'catalog.dart';
import 'coin.dart';
import 'design.dart';
import 'l10n.dart';
import 'model.dart';
import 'money.dart';

/// Les mesures du calendrier de fils, relevées sur les vidéos (écran de 412 points de large).
abstract final class T {
  static const weekdaysY = 12.0;
  static const firstLine = 47.0;
  static const rowPitch = 65.0;
  static const numberDrop = 32.0;
  static const coin = 15.5;

  static double colX(double w, int col) => w * (0.102 + 0.1327 * col);
  static double lineY(int row) => firstLine + rowPitch * row;
  static double monthHeight(int rows) => lineY(rows - 1) + numberDrop + 14;

  static const yearTop = 22.0;
  static const yearPitch = 38.0;
  static const yearHeight = yearTop + yearPitch * 11 + 24;
  static double yearX(double w, double d, int days) => 62 + (w - 62 - 88) * (d - 1) / 30;
  static double yearY(int month) => yearTop + yearPitch * (month - 1);
}

/// Un mois tel qu'il se dessine : sa grille, ses paiements jour par jour.
class MonthData {
  MonthData(List<Subscription> subs, this.year, this.month, int weekStart)
    : grid = MonthGrid(year, month, weekStart),
      all = occurrencesIn(subs, year, month) {
    for (final o in all) {
      (byDay[o.date.day] ??= []).add(o.sub);
    }
    cents = all.fold(0, (sum, o) => sum + o.sub.cents);
  }

  final int year;
  final int month;
  final MonthGrid grid;
  final List<Occurrence> all;
  final byDay = <int, List<Subscription>>{};
  late final int cents;

  int get days => daysInMonth(year, month);

  /// Le milieu du jour [d] sur son fil.
  Offset at(double w, int d) {
    final i = grid.lead + d - 1;
    return Offset(T.colX(w, i % 7), T.lineY(i ~/ 7));
  }

  /// Le jour sous un point, ou null.
  int? dayAt(double w, Offset p) {
    final col = ((p.dx / w - 0.102) / 0.1327).round();
    final row = ((p.dy - T.firstLine - T.numberDrop / 2) / T.rowPitch).round();
    final d = row * 7 + col - grid.lead + 1;
    return col < 0 || col > 6 || d < 1 || d > days ? null : d;
  }
}

/// Le calendrier : chaque semaine est un fil, vert jusqu'à aujourd'hui, et chaque paiement une pièce posée
/// dessus. En pinçant ([zoom] de 0 à 1), le mois se replie sur sa ligne et l'année entière apparaît.
class ThreadPainter extends CustomPainter {
  ThreadPainter({
    required this.months,
    required this.position,
    required this.zoom,
    required this.years,
    required this.yearPosition,
    required this.today,
    required this.weekStart,
    required this.catalog,
    required this.money,
    this.dropId,
    this.drop = 1,
    this.pressed,
    this.shown,
  });

  /// Le mois d'un rang (année x 12 + mois - 1), et l'année entière.
  final MonthData Function(int index) months;
  final List<MonthData> Function(int year) years;

  /// Le rang affiché ; entre deux entiers pendant qu'on passe de l'un à l'autre.
  final double position;
  final double yearPosition;
  final double zoom;
  final DateTime today;
  final int weekStart;
  final Catalog catalog;
  final Money money;

  /// La pièce qui vient d'être ajoutée, et où en est sa chute.
  final String? dropId;
  final double drop;
  final int? pressed;

  /// Dans l'année posée sous le mois, le mois qu'on regarde (1 à 12) : sa ligne est grisée.
  final int? shown;

  @override
  void paint(Canvas canvas, Size size) {
    // En se repliant, les mois ne passent pas sur le titre ; une pièce qui tombe, si.
    canvas.clipRect(Rect.fromLTRB(0, zoom > 0 ? -4 : -160, size.width, size.height + 40));
    final w = size.width;
    final near = position.round();
    if (zoom < 1) {
      final first = position.floor(), f = position - first;
      _weekdays(canvas, w);
      if (f == 0) {
        _month(canvas, w, months(first));
      } else {
        for (var i = 0; i < 2; i++) {
          canvas.save();
          canvas.translate((i - f) * w, 0);
          _month(canvas, w, months(first + i));
          canvas.restore();
        }
      }
    }
    if (zoom > 0) {
      final first = yearPosition.floor(), f = yearPosition - first;
      for (var i = 0; i < (f == 0 ? 1 : 2); i++) {
        canvas.save();
        canvas.translate((i - f) * w, 0);
        _year(canvas, w, first + i, near);
        canvas.restore();
      }
    }
  }

  double get _solid => (1 - zoom * 2.4).clamp(0.0, 1.0);

  void _weekdays(Canvas canvas, double w) {
    final style = inter(11, medium, D.grey.withValues(alpha: _solid));
    for (var c = 0; c < 7; c++) {
      drawText(canvas, weekdayInitial((weekStart - 1 + c) % 7 + 1), style, Offset(T.colX(w, c), T.weekdaysY));
    }
  }

  /// Combien de jours du mois sont passés : tous, aucun, ou jusqu'à aujourd'hui.
  int _done(MonthData m) {
    final gap = (m.year - today.year) * 12 + m.month - today.month;
    return gap < 0 ? 99 : (gap > 0 ? 0 : today.day);
  }

  void _month(Canvas canvas, double w, MonthData m) {
    final done = _done(m);
    final alpha = _solid;
    if (alpha > 0) {
      final green = Paint()
        ..strokeWidth = 1.7
        ..color = D.green.withValues(alpha: alpha);
      final grey = Paint()
        ..strokeWidth = 1.6
        ..color = D.thread.withValues(alpha: D.thread.a * alpha);
      for (var row = 0; row < m.grid.rows; row++) {
        final y = T.lineY(row);
        final first = math.max(1, row * 7 - m.grid.lead + 1), last = math.min(m.days, row * 7 - m.grid.lead + 7);
        // Le fil sort de l'écran là où la semaine continue, et s'arrête au premier et au dernier jour du mois.
        var from = first == 1 ? m.at(w, 1).dx : 0.0;
        for (var d = first; d <= last + 1; d++) {
          final end = d > last ? (last == m.days ? null : w) : m.at(w, d).dx;
          if (end == null) break;
          final gap = d <= last && m.byDay.containsKey(d) ? T.coin + 3.5 : 0.0;
          if (end - gap > from) canvas.drawLine(Offset(from, y), Offset(end - gap, y), d <= done ? green : grey);
          from = end + gap;
        }
      }
      for (var d = 1; d <= m.days; d++) {
        final p = m.at(w, d);
        final now = done != 99 && d == done;
        final due = m.byDay.containsKey(d);
        if (!due) {
          canvas.drawCircle(
            p,
            now ? 6 : 2.3,
            Paint()..color = (d <= done ? D.green : D.thread).withValues(alpha: (d <= done ? 1 : D.thread.a) * alpha),
          );
        }
        if (pressed == d) canvas.drawCircle(p, 20, Paint()..color = D.ink.withValues(alpha: 0.10));
        final color = now
            ? D.green
            : due && d > done
            ? D.ink
            : D.grey;
        drawText(
          canvas,
          '$d',
          inter(11.8, now || (due && d >= done) ? bold : medium, color.withValues(alpha: color.a * alpha)),
          p + const Offset(0, T.numberDrop),
        );
        if (now && due) {
          canvas.drawCircle(
            p,
            T.coin + 3.4,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8
              ..color = D.green.withValues(alpha: alpha),
          );
        }
      }
    }
    // Les pièces : en se repliant, elles rapetissent jusqu'à leur place sur la ligne du mois.
    final t = Curves.easeInOutCubic.transform(zoom);
    for (final MapEntry(key: d, value: subs) in m.byDay.entries) {
      final from = m.at(w, d);
      final to = Offset(T.yearX(w, d.toDouble(), m.days), T.yearY(m.month));
      final p = Offset.lerp(from, to, t)!;
      final r = lerpDouble(T.coin, 3.2, t)!;
      final faded = d < done ? lerpDouble(0.42, 1, t)! : 1.0;
      final shown = subs.take(2).toList();
      for (var i = shown.length - 1; i >= 0; i--) {
        final sub = shown[i];
        final look = CoinLook.of(sub, catalog);
        final at =
            p +
            (i == 0 ? Offset(subs.length > 1 ? -2.5 : 0, 1.5 * (subs.length - 1).clamp(0, 1)) : const Offset(8, -5)) *
                (1 - t);
        if (t > 0.85) {
          canvas.drawCircle(at, r, Paint()..color = look.dot);
        } else if (sub.id == dropId && drop < 1) {
          final e = Curves.bounceOut.transform(drop);
          paintCoin(canvas, look, at - Offset(0, (1 - e) * 150), r * (1.5 - 0.5 * e), flip: (1 - drop) * math.pi * 4);
        } else {
          paintCoin(canvas, look, at, i == 0 ? r : r * 0.92, opacity: faded);
        }
      }
      if (subs.length > 1 && t < 0.5) {
        final c = p + const Offset(9, 12);
        canvas.drawCircle(c, 8.6, Paint()..color = D.paper.withValues(alpha: 1 - t * 2));
        canvas.drawCircle(c, 7.3, Paint()..color = D.ink.withValues(alpha: 1 - t * 2));
        drawText(canvas, '${subs.length}', inter(9.5, bold, D.paper.withValues(alpha: 1 - t * 2)), c);
      }
    }
  }

  void _year(Canvas canvas, double w, int year, int near) {
    final seen = Curves.easeOut.transform(((zoom - 0.25) / 0.75).clamp(0.0, 1.0));
    if (seen == 0) return;
    final center = near % 12 + 1;
    for (final m in years(year)) {
      final mine = year == near ~/ 12 && m.month == center;
      // Les lignes arrivent de plus loin quand elles sont loin du mois replié.
      final y = T.yearY(m.month) + (m.month - center) * 26 * (1 - seen);
      final done = _done(m);
      final now = done > 0 && done != 99;
      final label = now ? D.green : D.ink;
      if (m.month == shown) {
        canvas.drawRRect(
          RRect.fromLTRBR(D.margin - 11, y - 16, w - D.margin + 11, y + 16, const Radius.circular(16)),
          Paint()..color = D.pill,
        );
      }
      drawText(
        canvas,
        monthShort(m.month),
        inter(12.5, now ? bold : medium, label.withValues(alpha: seen)),
        Offset(D.margin, y),
        ax: 0,
      );
      drawText(
        canvas,
        money.brief(m.cents),
        inter(12.5, now ? bold : medium, (now ? D.ink : D.caption).withValues(alpha: seen)),
        Offset(w - D.margin, y),
        ax: 1,
      );
      final a = T.yearX(w, 1, 31), b = T.yearX(w, m.days.toDouble(), 31);
      canvas.drawLine(
        Offset(a - 6, y),
        Offset(b + 6, y),
        Paint()
          ..strokeWidth = 1.5
          ..color = D.thread.withValues(alpha: seen),
      );
      if (done > 0) {
        final to = T.yearX(w, math.min(done, m.days).toDouble(), 31);
        canvas.drawLine(
          Offset(a - 6, y),
          Offset(now ? to : b + 6, y),
          Paint()
            ..strokeWidth = 1.6
            ..color = D.green.withValues(alpha: seen * (now ? 1 : 0.45)),
        );
        if (now) canvas.drawCircle(Offset(to, y), 2.6, Paint()..color = D.green.withValues(alpha: seen));
      }
      if (mine && zoom < 1) continue;
      for (final MapEntry(key: d, value: subs) in m.byDay.entries) {
        for (var i = 0; i < math.min(2, subs.length); i++) {
          canvas.drawCircle(
            Offset(T.yearX(w, d.toDouble(), 31) + i * 3.2, y),
            3.2,
            Paint()..color = CoinLook.of(subs[i], catalog).dot.withValues(alpha: seen),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(ThreadPainter old) => true;
}
