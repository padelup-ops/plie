import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'amount.dart';
import 'categories.dart';
import 'coin.dart';
import 'design.dart';
import 'detail_page.dart';
import 'l10n.dart';
import 'model.dart';
import 'phone.dart';
import 'pile.dart';
import 'store.dart';
import 'threads.dart';
import 'widgets.dart';

enum _Per { year, month, day }

/// Ce que coûtent les abonnements : le total par an, par mois ou par jour, les pièces qui s'entassent, ce que
/// la journée a déjà coûté, mois après mois, et par rangement.
class InsightsTab extends StatefulWidget {
  const InsightsTab({super.key, required this.store});

  final AppStore store;

  @override
  State<InsightsTab> createState() => _InsightsTabState();
}

class _InsightsTabState extends State<InsightsTab> with SingleTickerProviderStateMixin {
  AppStore get store => widget.store;
  _Per _per = _Per.year;
  late final _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  int? _picked;
  bool _counted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _counted = true);
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subs = store.subs;
    final money = store.money;
    final perYear = subs.fold(0.0, (sum, s) => sum + s.centsPerYear);
    final cents = switch (_per) {
      _Per.year => perYear,
      _Per.month => perYear / 12,
      _Per.day => perYear / 365,
    };
    final width = math.min(MediaQuery.sizeOf(context).width, D.maxContentW);
    // Les pièces remplissent à peu près la moitié de la place, qu'il y en ait trois ou trente.
    final scales = [for (final s in subs) coinScale(s, subs)];
    const pileH = 268.0;
    final area = scales.fold(0.0, (sum, k) => sum + math.pow(0.42 + 0.58 * k, 2)) * math.pi;
    final big = area == 0 ? 0.0 : math.min(44.0, math.sqrt(width * pileH * 0.52 / area));
    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 120),
      children: [
        SizedBox(
          height: 176 + pileH,
          child: Stack(
            children: [
              Positioned(
                left: D.margin,
                top: 6,
                right: D.margin,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(
                        '${subscriptions(subs.length)} cost${subs.length == 1 ? 's' : ''} you',
                        '${subscriptions(subs.length)} vous ${subs.length < 2 ? 'coûte' : 'coûtent'}',
                      ),
                      style: inter(18, regular, D.caption, spacing: -0.4),
                    ),
                    const SizedBox(height: 4),
                    BigAmount(
                      cents: cents.round(),
                      money: money,
                      from: _counted ? null : 0,
                      maxWidth: width - 2 * D.margin,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(tr('a ', 'par '), style: inter(18, medium, D.caption, spacing: -0.3)),
                        DottedLink(
                          switch (_per) {
                            _Per.year => tr('year', 'an'),
                            _Per.month => tr('month', 'mois'),
                            _Per.day => tr('day', 'jour'),
                          },
                          size: 18,
                          weight: medium,
                          onTap: () {
                            tick();
                            setState(() => _per = _Per.values[(_per.index + 1) % 3]);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (subs.isNotEmpty)
                Positioned.fill(
                  child: CoinPile(
                    coins: [
                      for (final (i, s) in subs.indexed)
                        PileCoin(s.id, CoinLook.of(s, store.catalog), big * (0.42 + 0.58 * scales[i])),
                    ],
                    onTap: (coin) {
                      final sub = store.subs.where((s) => s.id == coin.id).firstOrNull;
                      if (sub != null) openDetail(context, store, sub);
                    },
                  ),
                ),
            ],
          ),
        ),
        const Hairline(),
        _TodayMeter(store: store, perDay: perYear / 365),
        const Hairline(),
        const SizedBox(height: 26),
        _bars(width),
        const SizedBox(height: 34),
        ..._categories(perYear),
      ],
    );
  }

  // ---- Les mois ----

  Widget _bars(double width) {
    final now = store.today.year * 12 + store.today.month - 1;
    final months = [
      for (var i = now - 7; i <= now + 5; i++) MonthData(store.history, i ~/ 12, i % 12 + 1, store.weekStart),
    ];
    final paid = months.where((m) => m.cents > 0);
    final average = paid.isEmpty ? 0 : (paid.fold(0, (s, m) => s + m.cents) / paid.length).round();
    final at = _picked ?? 7;
    final shown = months[at];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${monthTitle(shown.month)} ${shown.year}', style: inter(14, regular, D.caption)),
                    const SizedBox(height: 3),
                    BigAmount(
                      cents: shown.cents,
                      money: store.money,
                      size: 38,
                      maxWidth: width * 0.62,
                      duration: const Duration(milliseconds: 600),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(tr('Average', 'Moyenne'), style: inter(12.5, regular, D.caption)),
                  const SizedBox(height: 2),
                  Text('- - ${store.money.brief(average)}', style: inter(13.5, medium, D.caption)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin),
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _pickBar(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) => _pickBar(d.localPosition.dx, box.maxWidth),
              child: Semantics(
                label: [for (final m in months) '${monthTitle(m.month)} ${store.money.brief(m.cents)}'].join(', '),
                child: AnimatedBuilder(
                  animation: _grow,
                  builder: (context, _) => CustomPaint(
                    size: Size(box.maxWidth, 172),
                    painter: _BarsPainter(months, store, at, average, _grow.value),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _pickBar(double x, double width) {
    final i = (x / width * 13).floor().clamp(0, 12);
    if (i == (_picked ?? 7)) return;
    tick();
    setState(() => _picked = i);
  }

  // ---- Les rangements ----

  List<Widget> _categories(double perYear) {
    if (perYear == 0) return const [];
    final byCategory = <Category, List<Subscription>>{};
    for (final s in store.subs) {
      (byCategory[Category.of(s)] ??= []).add(s);
    }
    double total(List<Subscription> subs) => subs.fold(0.0, (sum, s) => sum + s.centsPerYear);
    final list = byCategory.entries.toList()..sort((a, b) => total(b.value).compareTo(total(a.value)));
    return [
      SectionTitle(tr('Where it goes', 'Où ça part'), size: 21),
      const SizedBox(height: 8),
      for (final MapEntry(key: category, value: subs) in list)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin, vertical: 9),
          child: Row(
            children: [
              SizedBox(
                width: 34.0 + 15 * (math.min(subs.length, 4) - 1),
                height: 34,
                child: Stack(
                  children: [
                    for (var i = math.min(subs.length, 4) - 1; i >= 0; i--)
                      Positioned(left: i * 15, child: Coin(CoinLook.of(subs[i], store.catalog), size: 34)),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text(category.label, style: inter(16, medium, D.ink, spacing: -0.2))),
              Text('${store.money.brief(total(subs).round())}  ', style: inter(15.5, medium, D.ink, spacing: -0.2)),
              SizedBox(
                width: 40,
                child: Text(
                  '${(total(subs) / perYear * 100).round()}${tr('%', '\u00A0%')}',
                  textAlign: TextAlign.right,
                  style: inter(13.5, regular, D.caption),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

/// Ce que la journée a coûté jusqu'à cette seconde : le total d'un an, étalé sur chaque instant.
class _TodayMeter extends StatefulWidget {
  const _TodayMeter({required this.store, required this.perDay});

  final AppStore store;
  final double perDay;

  @override
  State<_TodayMeter> createState() => _TodayMeterState();
}

class _TodayMeterState extends State<_TodayMeter> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (TickerMode.valuesOf(context).enabled && widget.perDay > 0) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.store.now;
    final part = (now.hour * 3600 + now.minute * 60 + now.second + now.millisecond / 1000) / 86400;
    final money = widget.store.money;
    final text = (widget.perDay * part / 100).toStringAsFixed(5).replaceAll('.', money.decimalSeparator);
    final cut = text.indexOf(money.decimalSeparator);
    final strong = inter(19, semibold, D.ink, tabular: true), soft = inter(19, regular, D.grey, tabular: true);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: D.margin, vertical: 17),
      child: Row(
        children: [
          Expanded(child: Text(tr('Today so far', 'Aujourd’hui, déjà'), style: inter(15, regular, D.caption))),
          Text.rich(
            TextSpan(
              children: [
                if (money.symbolFirst) TextSpan(text: money.symbol, style: soft),
                TextSpan(text: text.substring(0, cut), style: strong),
                TextSpan(text: text.substring(cut), style: soft),
                if (!money.symbolFirst) TextSpan(text: '\u00A0${money.symbol}', style: soft),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Un mois par colonne, un paiement par segment de la couleur de sa marque : plein une fois payé, au trait tant
/// qu'il est à venir. Le mois choisi ressort, la moyenne est en pointillés.
class _BarsPainter extends CustomPainter {
  _BarsPainter(this.months, this.store, this.at, this.average, this.t);

  final List<MonthData> months;
  final AppStore store;
  final int at;
  final int average;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final most = months.fold(1, (m, d) => math.max(m, d.cents));
    final bottom = size.height - 24;
    final slot = size.width / months.length;
    final w = slot * 0.64;
    for (final (i, m) in months.indexed) {
      final grown = Curves.easeOutCubic.transform(((t * 1.6) - i * 0.045).clamp(0.0, 1.0));
      final x = slot * (i + 0.5);
      var y = bottom;
      for (final o in m.all) {
        final h = o.sub.cents / most * (bottom - 6) * grown;
        final gap = math.min(1.6, h * 0.3);
        final paid = o.date.isBefore(store.today);
        final color = CoinLook.of(o.sub, store.catalog).dot;
        final box = RRect.fromRectAndRadius(
          Rect.fromLTRB(x - w / 2, y - h + gap, x + w / 2, y),
          Radius.circular(math.min(3.2, math.max(0, (h - gap) / 2))),
        );
        y -= h;
        if (box.height <= 0) continue;
        final alpha = i == at ? 1.0 : 0.42;
        if (paid) {
          canvas.drawRRect(box, Paint()..color = color.withValues(alpha: alpha));
        } else {
          canvas.drawRRect(
            box.deflate(math.min(0.6, box.height / 3)),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = color.withValues(alpha: alpha),
          );
        }
      }
      drawText(
        canvas,
        monthInitial(m.month),
        inter(11.5, i == at ? bold : medium, i == at ? D.ink : D.grey),
        Offset(x, size.height - 8),
      );
    }
    final y = bottom - average / most * (bottom - 6);
    final pen = Paint()
      ..strokeWidth = 1
      ..color = D.caption;
    for (var x = 0.0; x < size.width * math.min(1, t * 1.4); x += 5) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 2.6, size.width), y), pen);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => true;
}
