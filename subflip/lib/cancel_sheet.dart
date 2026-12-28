import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'amount.dart';
import 'arc.dart';
import 'coin.dart';
import 'design.dart';
import 'l10n.dart';
import 'model.dart';
import 'phone.dart';
import 'pickers.dart';
import 'store.dart';
import 'widgets.dart';

Future<void> openCancel(BuildContext context, AppStore store, Subscription sub) =>
    showSheet<void>(context, (_) => CancelSheet(store: store, sub: sub));

/// Marquer un abonnement comme résilié : sa pièce pend à un fil, le bouton le coupe, elle tombe, et ce qu'il
/// coûtait devient ce qu'on économise.
class CancelSheet extends StatefulWidget {
  const CancelSheet({super.key, required this.store, required this.sub});

  final AppStore store;
  final Subscription sub;

  @override
  State<CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<CancelSheet> with TickerProviderStateMixin {
  late final _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..forward();
  late final _fall = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late DateTime _from = widget.sub.paysAfter(_tomorrow) ? widget.sub.nextFrom(_tomorrow) : widget.store.today;
  bool _cut = false;

  DateTime get _tomorrow => widget.store.today.add(const Duration(days: 1));

  @override
  void dispose() {
    _sway.dispose();
    _fall.dispose();
    super.dispose();
  }

  Future<void> _snip() async {
    if (_cut) return;
    setState(() => _cut = true);
    thud();
    widget.store.cut(widget.sub.id, from: _from);
    await _fall.forward();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.of(context).pop();
  }

  Future<void> _pick() async {
    final today = widget.store.today;
    final next = widget.sub.paysAfter(_tomorrow) ? widget.sub.nextFrom(_tomorrow) : null;
    final picked = await pickOne<DateTime>(context, tr('It stops', 'Il s’arrête'), [
      if (next != null)
        (next, tr('When it runs out, on ${dayMonthYear(next)}', 'Au bout de la période, le ${dayMonthYear(next)}')),
      (today, tr('Today', 'Aujourd’hui')),
    ], selected: _from);
    if (picked != null) setState(() => _from = picked);
  }

  @override
  Widget build(BuildContext context) {
    final sub = widget.sub;
    final money = widget.store.money;
    final atEnd = _from != widget.store.today;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(
            _cut
                ? tr('${sub.name} cancelled', '${sub.name} résilié')
                : tr('Did you cancel ${sub.name}?', 'Vous avez résilié ${sub.name} ?'),
          ),
          SizedBox(
            height: 186,
            child: AnimatedBuilder(
              animation: Listenable.merge([_sway, _fall]),
              builder: (context, _) => CustomPaint(
                painter: _ThreadPainter(CoinLook.of(sub, widget.store.catalog), _sway.value, _fall.value),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: D.margin),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _cut ? tr('You save', 'Vous économisez') : tr('It costs you', 'Il vous coûte'),
                  style: inter(16, regular, D.caption),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    TweenAnimationBuilder<Color?>(
                      tween: ColorTween(end: _cut ? D.green : D.ink),
                      duration: const Duration(milliseconds: 360),
                      builder: (context, color, _) => BigAmount(
                        cents: sub.centsPerYear.round(),
                        money: money,
                        size: 50,
                        color: color,
                        soft: _cut ? D.green.withValues(alpha: 0.6) : null,
                        maxWidth: MediaQuery.sizeOf(context).width * 0.62,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 9, bottom: 9),
                      child: Text(tr('a year', 'par an'), style: inter(18, medium, D.caption, spacing: -0.3)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(tr('It stops', 'Il s’arrête'), style: inter(22, medium, D.caption, spacing: -0.6)),
                DottedLink(
                  atEnd
                      ? tr('when it runs out on ${dayMonthYear(_from)}', 'à son terme, le ${dayMonthYear(_from)}')
                      : tr('today', 'aujourd’hui'),
                  size: 22,
                  weight: medium,
                  onTap: _cut ? () {} : _pick,
                ),
                const SizedBox(height: 10),
                Text(
                  tr(
                    '$appName cannot cancel it for you. Do that with ${sub.name} first.',
                    '$appName ne peut pas le résilier pour vous. Faites-le d’abord auprès de ${sub.name}.',
                  ),
                  style: inter(13.5, regular, D.caption, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          ArcButton(
            _cut ? tr('Cancelled', 'Résilié') : tr('Mark as cancelled', 'Marquer comme résilié'),
            icon: _cut ? null : Icons.content_cut_rounded,
            color: D.red,
            onTap: _snip,
          ),
        ],
      ),
    );
  }
}

/// Le fil et la pièce qui y pend ; coupé, les deux bouts se détendent en se recroquevillant et la pièce tombe.
class _ThreadPainter extends CustomPainter {
  _ThreadPainter(this.look, this.sway, this.fall);

  final CoinLook look;
  final double sway;
  final double fall;

  @override
  void paint(Canvas canvas, Size size) {
    const y = 60.0;
    final mid = size.width / 2;
    const r = 35.0;
    final wobble = math.sin(sway * math.pi * 5) * math.pow(1 - sway, 2) * 14;
    if (fall == 0) {
      final low = y + 12 + wobble;
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round
        ..color = D.green;
      for (final side in [-1, 1]) {
        final edge = side < 0 ? 4.0 : size.width - 4;
        canvas.drawPath(
          Path()
            ..moveTo(edge, y)
            ..quadraticBezierTo(mid + side * mid * 0.5, low - 1, mid + side * r, low),
          pen,
        );
      }
      paintCoin(canvas, look, Offset(mid, low), r, turn: wobble * 0.012);
      return;
    }
    final ease = Curves.elasticOut.transform((fall * 1.15).clamp(0.0, 1.0));
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = Color.lerp(D.green, D.greyLight, math.min(1, fall * 2.5))!;
    for (final side in [-1, 1]) {
      final edge = side < 0 ? 4.0 : size.width - 4;
      final reach = (mid - r) + (74 - (mid - r)) * ease;
      final tip = Offset(edge - side * reach, y + 12 + 26 * ease);
      canvas.drawPath(
        Path()
          ..moveTo(edge, y)
          ..quadraticBezierTo(edge - side * reach * 0.55, y - 9 * ease, tip.dx, tip.dy),
        pen,
      );
    }
    final t = fall * 0.9;
    paintCoin(canvas, look, Offset(mid + 14 * t, y + 12 + 900 * t * t), r, turn: t * 2.6);
  }

  @override
  bool shouldRepaint(_ThreadPainter old) => true;
}
