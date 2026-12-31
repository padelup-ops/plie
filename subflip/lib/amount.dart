import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'design.dart';
import 'money.dart';

/// Un montant comme sur les vidéos : le signe de la devise en exposant et en gris, les chiffres très grands,
/// les centimes en petit en haut à droite. Quand il change, chaque chiffre défile comme sur un compteur, en
/// traits fins tant qu'il bouge.
class BigAmount extends StatefulWidget {
  const BigAmount({
    super.key,
    required this.cents,
    required this.money,
    this.size = 58,
    this.color,
    this.soft,
    this.maxWidth = double.infinity,
    this.from,
    this.hideZeroCents = true,
    this.duration = const Duration(milliseconds: 900),
  });

  final int cents;
  final Money money;
  final double size;
  final Color? color;

  /// La couleur du signe et des centimes ; grise sans précision.
  final Color? soft;
  final double maxWidth;

  /// Le montant d'où partir à l'apparition (0 pour compter depuis zéro).
  final int? from;
  final bool hideZeroCents;
  final Duration duration;

  @override
  State<BigAmount> createState() => _BigAmountState();
}

class _BigAmountState extends State<BigAmount> with SingleTickerProviderStateMixin {
  late final AnimationController _roll = AnimationController(vsync: this, duration: widget.duration, value: 1);
  late int _from = widget.from ?? widget.cents;

  @override
  void initState() {
    super.initState();
    if (_from != widget.cents) _roll.forward(from: 0);
  }

  @override
  void didUpdateWidget(BigAmount old) {
    super.didUpdateWidget(old);
    if (old.cents == widget.cents) return;
    _from = old.cents;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _roll.value = 1;
    } else {
      _roll.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final painter = AmountPainter(
      from: _from,
      to: widget.cents,
      money: widget.money,
      size: widget.size,
      color: widget.color ?? D.ink,
      soft: widget.soft ?? D.grey,
      hideZeroCents: widget.hideZeroCents,
      t: _roll,
    );
    return Semantics(
      container: true,
      label: widget.money.format(widget.cents),
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _roll,
        builder: (context, _) {
          final width = painter.width(_roll.value);
          final k = width > widget.maxWidth ? widget.maxWidth / width : 1.0;
          return CustomPaint(size: Size(width * k, widget.size * 1.02), painter: painter.scaled(k));
        },
      ),
    );
  }
}

/// Une place du montant : un chiffre qui va d'une valeur à une autre, ou un signe fixe.
class _Cell {
  _Cell.digit(this.a, this.b, this.order, {this.fades = 0}) : sign = null;
  _Cell.sign(this.sign, {this.fades = 0}) : a = 0, b = 0, order = 0;

  final String? sign;
  final int a;
  final int b;
  final int order;

  /// 1 : la place apparaît ; -1 : elle disparaît ; 0 : elle reste.
  final int fades;
}

class AmountPainter extends CustomPainter {
  AmountPainter({
    required this.from,
    required this.to,
    required this.money,
    required this.size,
    required this.color,
    required this.soft,
    required this.hideZeroCents,
    required this.t,
    this.k = 1,
  }) : super(repaint: t) {
    final a = money.parts(from), b = money.parts(to);
    _cells = _align(a.whole, b.whole);
    bool keeps(String f) => f.isNotEmpty && (!hideZeroCents || RegExp('[1-9]').hasMatch(f));
    _centsA = keeps(a.fraction) ? '${money.decimalSeparator}${a.fraction}' : '';
    _centsB = keeps(b.fraction) ? '${money.decimalSeparator}${b.fraction}' : '';
  }

  final int from;
  final int to;
  final Money money;
  final double size;
  final Color color;
  final Color soft;
  final bool hideZeroCents;
  final Animation<double> t;
  final double k;
  late final List<_Cell> _cells;
  late final String _centsA;
  late final String _centsB;

  AmountPainter scaled(double k) => AmountPainter(
    from: from,
    to: to,
    money: money,
    size: size,
    color: color,
    soft: soft,
    hideZeroCents: hideZeroCents,
    t: t,
    k: k,
  );

  static bool _isDigit(String c) => c.compareTo('0') >= 0 && c.compareTo('9') <= 0;

  /// Les deux montants face à face, alignés par la droite.
  static List<_Cell> _align(String a, String b) {
    final n = math.max(a.length, b.length);
    final pa = a.padLeft(n), pb = b.padLeft(n);
    var order = 0;
    return [
      for (var i = 0; i < n; i++)
        if (_isDigit(pa[i]) || _isDigit(pb[i]))
          _Cell.digit(
            int.tryParse(pa[i]) ?? 0,
            int.tryParse(pb[i]) ?? 0,
            order++,
            fades: !_isDigit(pa[i])
                ? 1
                : !_isDigit(pb[i])
                ? -1
                : 0,
          )
        else
          _Cell.sign(
            pb[i] == ' ' ? pa[i] : pb[i],
            fades: pa[i] == ' ' && a.length < n ? 1 : (pb[i] == ' ' && b.length < n ? -1 : 0),
          ),
    ];
  }

  TextStyle _style(double s, FontWeight w, Color c) => inter(s, w, c, spacing: -s * 0.035);

  double get _symbolSize => size * 0.42;
  double get _gap => size * 0.045;

  double _cellWidth(_Cell cell, double v) {
    final whole = _style(size, bold, color);
    final u = Curves.easeInOut.transform(v);
    final shown = cell.fades == 0 ? 1.0 : (cell.fades > 0 ? u : 1 - u);
    final advance = -size * 0.035;
    if (cell.sign != null) return (textWidth(cell.sign!, whole) + advance) * shown;
    final wa = textWidth('${cell.a}', whole), wb = textWidth('${cell.b}', whole);
    return (wa + (wb - wa) * u + advance) * shown;
  }

  double width(double v) {
    final u = Curves.easeInOut.transform(v);
    final small = _style(_symbolSize, semibold, soft);
    double cents(String s) => s.isEmpty ? 0 : textWidth(s, small) + _gap;
    return textWidth(money.symbol, small) +
        _gap * 1.6 +
        _cells.fold(0.0, (sum, c) => sum + _cellWidth(c, v)) +
        cents(_centsA) * (1 - u) +
        cents(_centsB) * u;
  }

  @override
  void paint(Canvas canvas, Size box) {
    final v = t.value;
    final u = Curves.easeInOut.transform(v);
    canvas.save();
    canvas.scale(k);
    final cy = box.height / k / 2;
    final small = _style(_symbolSize, semibold, soft);
    // Le signe et les centimes ont le haut de leurs capitales à hauteur de celui des grands chiffres.
    final top = cy - size * capHeight / 2 + _symbolSize * capHeight / 2;
    var x = 0.0;
    if (money.symbolFirst) x += drawText(canvas, money.symbol, small, Offset(0, top), ax: 0) + _gap * 1.6;
    for (final cell in _cells) {
      final w = _cellWidth(cell, v);
      final shown = cell.fades == 0 ? 1.0 : (cell.fades > 0 ? u : 1 - u);
      final center = x + (w + size * 0.035 * shown) / 2;
      if (cell.sign != null) {
        drawText(canvas, cell.sign!, _style(size, bold, color.withValues(alpha: color.a * shown)), Offset(center, cy));
      } else {
        _digit(canvas, cell, Offset(center, cy), v, shown);
      }
      x += w;
    }
    void cents(String s, double alpha) {
      if (s.isEmpty || alpha <= 0) return;
      drawText(canvas, s, small.copyWith(color: soft.withValues(alpha: soft.a * alpha)), Offset(x + _gap, top), ax: 0);
    }

    if (_centsA == _centsB) {
      cents(_centsB, 1);
    } else {
      cents(_centsA, 1 - math.min(1, u * 2));
      cents(_centsB, math.max(0, u * 2 - 1));
    }
    if (!money.symbolFirst) {
      final small = _style(_symbolSize, semibold, soft);
      double w(String s) => s.isEmpty ? 0 : textWidth(s, small) + _gap;
      drawText(canvas, money.symbol, small, Offset(x + w(_centsA) * (1 - u) + w(_centsB) * u + _gap * 1.6, top), ax: 0);
    }
    canvas.restore();
  }

  void _digit(Canvas canvas, _Cell cell, Offset at, double v, double shown) {
    // Les chiffres partent l'un après l'autre, de gauche à droite.
    final start = math.min(0.35, cell.order * 0.07);
    final p = Curves.easeInOutCubic.transform(((v - start) / (1 - start)).clamp(0.0, 1.0));
    // Il passe par les chiffres voisins dans le sens du changement.
    var steps = cell.b - cell.a;
    if (steps != 0 && steps.sign != (to - from).sign) steps += (to - from).sign * 10;
    final moved = steps * p;
    if (moved == steps || v >= 1) {
      drawText(canvas, '${cell.b}', _style(size, bold, color.withValues(alpha: color.a * shown)), at);
      return;
    }
    if (moved == 0) {
      drawText(canvas, '${cell.a}', _style(size, bold, color.withValues(alpha: color.a * shown)), at);
      return;
    }
    final pitch = size * 0.86;
    final base = moved.floor();
    for (var i = base - 1; i <= base + 2; i++) {
      final off = (i - moved) * pitch * (to >= from ? 1 : 1);
      final far = off.abs() / pitch;
      if (far > 0.95) continue;
      final settled = (1 - far * 2.2).clamp(0.0, 1.0) * ((steps - moved).abs() < 0.5 || moved.abs() < 0.5 ? 1 : 0.4);
      final alpha = math.pow((1 - far / 0.95).clamp(0.0, 1.0), 1.4) * shown;
      final weight = settled > 0.75
          ? bold
          : settled > 0.45
          ? semibold
          : settled > 0.2
          ? medium
          : regular;
      final n = ((cell.a + i) % 10 + 10) % 10;
      drawText(
        canvas,
        '$n',
        _style(size * (1 - 0.06 * far), weight, color.withValues(alpha: color.a * alpha)),
        at + Offset(0, off),
      );
    }
  }

  @override
  bool shouldRepaint(AmountPainter old) => true;
}
