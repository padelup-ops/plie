import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'coin.dart';
import 'design.dart';

/// Écrit un texte le long d'un cercle de centre [center] : ses lettres suivent la courbe, tournées vers le haut
/// de l'écran. [at] : l'angle du milieu du texte (0 = en haut du cercle).
void paintArcText(Canvas canvas, String text, TextStyle style, Offset center, double radius, {double at = 0}) {
  // Comme [textWidth], mais en comptant une espace finale.
  double width(String s) {
    final painter = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final w = painter.maxIntrinsicWidth;
    painter.dispose();
    return w;
  }

  final total = width(text);
  var x = -total / 2;
  final chars = text.characters.toList();
  var before = 0.0;
  for (var i = 0; i < chars.length; i++) {
    // La largeur jusqu'à la fin de cette lettre garde l'approche entre les lettres.
    final upTo = width(chars.take(i + 1).join());
    final w = upTo - before;
    final angle = at + (x + w / 2) / radius;
    canvas.save();
    canvas.translate(center.dx + radius * math.sin(angle), center.dy - radius * math.cos(angle));
    canvas.rotate(angle);
    drawText(canvas, chars[i], style, Offset.zero);
    canvas.restore();
    x += w;
    before = upTo;
  }
}

/// Le grand bouton du bas : le bord d'une pièce géante qui dépasse de l'écran, strié sur sa tranche, avec un
/// texte qui suit la courbe. Le texte change en tournant avec la pièce.
class ArcButton extends StatefulWidget {
  const ArcButton(this.text, {super.key, required this.onTap, this.enabled = true, this.color, this.icon});

  final String text;
  final VoidCallback onTap;
  final bool enabled;

  /// Noir en clair et blanc en sombre, sans précision.
  final Color? color;
  final IconData? icon;

  /// La hauteur prise sous le contenu, sans la marge du téléphone.
  static const height = 92.0;

  static double heightOf(BuildContext context) => height + MediaQuery.paddingOf(context).bottom * 0.6;

  @override
  State<ArcButton> createState() => _ArcButtonState();
}

class _ArcButtonState extends State<ArcButton> with TickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: 1);
  late final _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 120));
  late String _before = widget.text;

  @override
  void didUpdateWidget(ArcButton old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      _before = old.text;
      _turn.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = ArcButton.heightOf(context);
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.text,
      onTap: widget.enabled ? widget.onTap : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.enabled ? (_) => _press.forward() : null,
        onTapUp: widget.enabled ? (_) => _press.reverse() : null,
        onTapCancel: widget.enabled ? () => _press.reverse() : null,
        onTap: widget.enabled ? widget.onTap : null,
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: widget.enabled ? widget.color ?? D.ink : D.paper),
            duration: const Duration(milliseconds: 260),
            builder: (context, color, _) => CustomPaint(
              painter: _ArcPainter(
                text: widget.text,
                before: _before,
                icon: widget.icon,
                color: color ?? D.ink,
                enabled: widget.enabled,
                turn: _turn,
                press: _press,
                scale: MediaQuery.textScalerOf(context).scale(1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({
    required this.text,
    required this.before,
    required this.icon,
    required this.color,
    required this.enabled,
    required this.turn,
    required this.press,
    required this.scale,
  }) : super(repaint: Listenable.merge([turn, press]));

  final String text;
  final String before;
  final IconData? icon;
  final Color color;
  final bool enabled;
  final Animation<double> turn;
  final Animation<double> press;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final half = size.width / 2;
    // La flèche de l'arc mesurée sur les vidéos : 35 points pour un écran de 412.
    final sag = half * 0.17;
    final r = (half * half + sag * sag) / (2 * sag);
    final center = Offset(half, r + press.value * 3);
    canvas.drawCircle(center, r, Paint()..color = color);
    final on = enabled ? onColor(color) : D.greyLight;
    final spin = Curves.easeInOutCubic.transform(turn.value);
    // La tranche striée tourne avec le texte.
    final pen = Paint()
      ..strokeWidth = 1
      ..color = on.withValues(alpha: enabled ? 0.55 : 0.9);
    const pitch = 5.4;
    final step = pitch / r;
    final reach = math.asin(math.min(1, half / r)) + step;
    final shift = (spin * 14 * step) % step;
    for (var a = -reach + shift; a <= reach; a += step) {
      final d = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(center + d * (r - 3.5), center + d * (r - 10.5), pen);
    }
    canvas.drawCircle(
      center,
      r - 14,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = on.withValues(alpha: 0.28),
    );
    if (!enabled) {
      canvas.drawCircle(
        center,
        r - 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = D.greyLight,
      );
    }
    final tr = r - 47;
    final style = inter(math.min(16.5 * scale, 20), semibold, on, spacing: -0.1);
    void line(String s, double at, double alpha) {
      if (alpha <= 0) return;
      final faded = style.copyWith(color: on.withValues(alpha: on.a * alpha));
      final w = textWidth(s, style);
      final fit = w > size.width - 70 ? (size.width - 70) / w : 1.0;
      final f = fit < 1 ? faded.copyWith(fontSize: style.fontSize! * fit) : faded;
      final mark = icon == null ? 0.0 : 28.0;
      paintArcText(canvas, s, f, center, tr, at: at - mark / 2 / tr);
      if (icon != null) {
        final a = at + (w * fit / 2 + 6) / tr;
        canvas.save();
        canvas.translate(center.dx + tr * math.sin(a), center.dy - tr * math.cos(a));
        canvas.rotate(a);
        paintIcon(canvas, icon!, Offset.zero, 19, faded.color!);
        canvas.restore();
      }
    }

    if (spin < 1) line(before, -spin * reach * 1.6, 1 - spin * 1.6);
    line(text, (1 - spin) * reach * 1.6, spin * 1.6 - 0.6 < 0 && spin < 1 ? 0 : math.min(1, spin * 1.6));
  }

  @override
  bool shouldRepaint(_ArcPainter old) => true;
}
