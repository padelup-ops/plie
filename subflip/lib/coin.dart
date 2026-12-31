import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'catalog.dart';
import 'design.dart';
import 'icons.dart';
import 'model.dart';
import 'tile.dart';

/// L'apparence d'un abonnement : une pièce ronde. Le disque prend la couleur de la marque, ou une teinte très
/// pâle du logo quand celui-ci est posé sur du blanc ou du noir.
class CoinLook {
  CoinLook._(this.service, this.icon, this.disc, this.mark, this.brand);

  factory CoinLook.service(Service service) {
    final bg = service.bg;
    if (_vivid(bg)) return CoinLook._(service, null, bg, null, bg);
    final colors = [for (final (c, _) in service.layerColors) c, service.fg];
    final hue = colors.where(_vivid).firstOrNull;
    if (hue == null) return CoinLook._(service, null, bg, null, bg.computeLuminance() > 0.5 ? _black : bg);
    // Un logo coloré : son disque est la même couleur, presque blanche.
    return CoinLook._(service, null, Color.lerp(const Color(0xFFFFFFFF), hue, 0.12)!, null, hue);
  }

  factory CoinLook.of(Subscription sub, Catalog catalog) {
    final key = '${sub.icon}|${sub.serviceId}|${sub.name}|${sub.color}';
    return _cache[key] ??= () {
      final icon = subIcons[sub.icon];
      if (icon == null) return CoinLook.service(catalog.of(sub));
      final color = Color(sub.color);
      return CoinLook._(null, icon, color, onColor(color), color);
    }();
  }

  static final _cache = <String, CoinLook>{};
  static const _black = Color(0xFF111113);

  static bool _vivid(Color c) {
    final hsv = HSVColor.fromColor(c);
    return hsv.saturation > 0.28 && hsv.value > 0.25;
  }

  final Service? service;
  final IconData? icon;
  final Color disc;
  final Color? mark;

  /// La couleur de la marque : le haut de sa fiche, ses paiements dans l'année.
  final Color brand;

  /// La couleur de la marque lisible sur le fond de l'écran.
  Color get dot {
    final l = brand.computeLuminance();
    if (D.dark && l < 0.02) return const Color(0xFFF4F4F5);
    if (!D.dark && l > 0.85) return _black;
    return brand;
  }
}

/// Ce qu'on écrit sur une couleur : du blanc, ou du noir si elle est claire.
Color onColor(Color c) => c.computeLuminance() > 0.48 ? const Color(0xFF111113) : const Color(0xFFFFFFFF);

/// Dessine une pièce centrée en [center]. [turn] : sa rotation à plat, en radians ; [flip] : sa rotation autour
/// de l'axe vertical, comme une pièce qui tourne sur sa tranche.
void paintCoin(
  Canvas canvas,
  CoinLook look,
  Offset center,
  double r, {
  double turn = 0,
  double flip = 0,
  double opacity = 1,
}) {
  if (opacity <= 0 || r <= 0) return;
  canvas.save();
  canvas.translate(center.dx, center.dy);
  final layered = opacity < 1;
  if (layered) {
    canvas.saveLayer(
      Rect.fromCircle(center: Offset.zero, radius: r * 1.3),
      Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
    );
  }
  // Une pièce noire garde un bord visible sur le fond sombre.
  final disc = D.dark && look.disc.computeLuminance() < 0.012 ? const Color(0xFF2B2B30) : look.disc;
  final c = math.cos(flip);
  if (flip != 0) {
    // La tranche, du côté qui s'éloigne.
    final edge = math.sin(flip) * r * 0.10;
    final squash = c.abs().clamp(0.02, 1.0);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(edge, 0), width: 2 * r * squash, height: 2 * r),
      Paint()..color = Color.lerp(disc, const Color(0xFF000000), 0.35)!,
    );
    canvas.scale(squash, 1);
  }
  if (turn != 0) canvas.rotate(turn);
  canvas.drawCircle(Offset.zero, r, Paint()..color = disc);
  // Le bord : un trait fin, un peu plus sombre que le disque.
  canvas.drawCircle(
    Offset.zero,
    r - 0.4,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, r * 0.018)
      ..color = Color.lerp(disc, look.brand, 0.35)!.withValues(alpha: 0.55),
  );
  final service = look.service;
  if (service != null) {
    paintLogo(canvas, service, r * 1.42);
  } else {
    paintIcon(canvas, look.icon!, Offset.zero, r * 1.08, look.mark!);
  }
  if (layered) canvas.restore();
  canvas.restore();
}

/// Dessine une icône de la police d'icônes, centrée.
void paintIcon(Canvas canvas, IconData icon, Offset center, double size, Color color) {
  final painter = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: size, color: color, height: 1),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
  painter.dispose();
}

/// Le rayon d'une pièce d'après ce que l'abonnement coûte : les plus chers ont les plus grandes.
double coinScale(Subscription sub, List<Subscription> all) {
  final most = all.fold(0.0, (m, s) => math.max(m, s.centsPerMonth));
  if (most == 0) return 1;
  return math.sqrt(sub.centsPerMonth / most).clamp(0.0, 1.0);
}

class Coin extends StatelessWidget {
  const Coin(this.look, {super.key, this.size = 40, this.flip = 0, this.turn = 0, this.opacity = 1});

  final CoinLook look;
  final double size;
  final double flip;
  final double turn;
  final double opacity;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _CoinPainter(look, flip, turn, opacity));
}

class _CoinPainter extends CustomPainter {
  _CoinPainter(this.look, this.flip, this.turn, this.opacity);

  final CoinLook look;
  final double flip;
  final double turn;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) =>
      paintCoin(canvas, look, size.center(Offset.zero), size.width / 2, flip: flip, turn: turn, opacity: opacity);

  @override
  bool shouldRepaint(_CoinPainter old) =>
      old.look != look || old.flip != flip || old.turn != turn || old.opacity != opacity;
}

/// Une pièce qui tourne sur sa tranche à l'apparition, à chaque changement d'image, et quand on la touche.
class SpinningCoin extends StatefulWidget {
  const SpinningCoin(this.look, {super.key, required this.size, this.spinFirst = true, this.touch = true});

  final CoinLook look;
  final double size;
  final bool spinFirst;

  /// Faux quand la pièce est dans un bouton : le toucher va au bouton.
  final bool touch;

  @override
  State<SpinningCoin> createState() => _SpinningCoinState();
}

class _SpinningCoinState extends State<SpinningCoin> with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);
  late CoinLook _before = widget.look;

  @override
  void initState() {
    super.initState();
    if (widget.spinFirst) _spin.forward(from: 0);
  }

  @override
  void didUpdateWidget(SpinningCoin old) {
    super.didUpdateWidget(old);
    if (old.look != widget.look) {
      _before = old.look;
      _spin.forward(from: 0.25);
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: !widget.touch
          ? null
          : () {
              _before = widget.look;
              _spin.forward(from: 0);
            },
      child: AnimatedBuilder(
        animation: _spin,
        builder: (context, _) {
          final a = (1 - Curves.easeOutCubic.transform(_spin.value)) * math.pi * 2;
          // La nouvelle image arrive quand la pièce passe sur sa tranche.
          return Coin(a > math.pi * 0.5 ? _before : widget.look, size: widget.size, flip: a);
        },
      ),
    );
  }
}
