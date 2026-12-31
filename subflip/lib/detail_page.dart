import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'add_page.dart';
import 'amount.dart';
import 'cancel_sheet.dart';
import 'categories.dart';
import 'coin.dart';
import 'design.dart';
import 'l10n.dart';
import 'look_page.dart';
import 'model.dart';
import 'phone.dart';
import 'pickers.dart';
import 'store.dart';
import 'widgets.dart';

Future<void> openDetail(BuildContext context, AppStore store, Subscription sub, {Rect? from}) {
  tick();
  return openFrom<void>(
    context,
    from: from,
    leaf: true,
    color: CoinLook.of(sub, store.catalog).brand,
    builder: (_) => DetailPage(store: store, id: sub.id),
  );
}

/// La fiche d'un abonnement : sa pièce sur sa couleur, le cadran jusqu'au prochain paiement, ce qu'il a déjà
/// coûté, sa place parmi les autres, et ce qu'on peut en faire.
class DetailPage extends StatefulWidget {
  const DetailPage({super.key, required this.store, required this.id});

  final AppStore store;
  final String id;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  AppStore get store => widget.store;
  late Subscription _sub = _find()!;
  bool _list = false;

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    super.dispose();
  }

  Subscription? _find() => store.history.where((s) => s.id == widget.id).firstOrNull;

  void _changed() => setState(() => _sub = _find() ?? _sub);

  Future<void> _delete() async {
    final sure = await showSheet<bool>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(tr('Delete ${_sub.name}?', 'Supprimer ${_sub.name} ?')),
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 10, D.margin, 20),
            child: Text(
              tr(
                'Its past payments go too. If you cancelled it, mark it as cancelled instead: what it cost stays in '
                    'your past months.',
                'Ses paiements passés s’en vont aussi. Si vous l’avez résilié, marquez-le plutôt comme résilié : ce '
                    'qu’il a coûté reste dans les mois passés.',
              ),
              style: inter(15.5, regular, D.caption, height: 1.4),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(D.margin, 0, D.margin, MediaQuery.paddingOf(context).bottom + 14),
            child: MainButton(
              tr('Delete for good', 'Supprimer pour de bon'),
              color: D.red,
              onTap: () => Navigator.of(context).pop(true),
            ),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    thud();
    Navigator.of(context).pop();
    store.remove(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final sub = _sub;
    final look = CoinLook.of(sub, store.catalog);
    // Une pièce de la même couleur que le fond s'y perdrait : le fond s'assombrit, ou s'éclaircit sous une noire.
    final top = look.disc != look.brand
        ? look.brand
        : look.brand.computeLuminance() < 0.03
        ? Color.lerp(look.brand, const Color(0xFFFFFFFF), 0.2)!
        : Color.lerp(look.brand, const Color(0xFF000000), 0.3)!;
    final on = onColor(top);
    final today = store.today;
    final ended = sub.ended != null;
    final paid = sub.paymentsUntil(today);
    final width = math.min(media.size.width, D.maxContentW);

    final actives = [...store.subs]..sort((a, b) => b.centsPerMonth.compareTo(a.centsPerMonth));
    final rank = actives.indexWhere((s) => s.id == sub.id);
    final all = actives.fold(0.0, (sum, s) => sum + s.centsPerMonth);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: on == const Color(0xFFFFFFFF) ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Material(
        color: D.paper,
        child: Center(
          child: SizedBox(
            width: width,
            child: ListView(
              padding: EdgeInsets.only(bottom: media.padding.bottom + 24),
              children: [
                _Dial(
                  sub: sub,
                  today: today,
                  color: top,
                  on: on,
                  topInset: media.padding.top,
                  width: width,
                  back: BackAction(color: on),
                  actions: [
                    IconAction(
                      Icons.edit_outlined,
                      label: tr('Edit', 'Modifier'),
                      color: on,
                      onTap: () => openAdd(context, store, existing: sub),
                    ),
                    IconAction(
                      Icons.delete_outline_rounded,
                      label: tr('Delete', 'Supprimer'),
                      color: on,
                      onTap: _delete,
                    ),
                  ],
                  children: [
                    SpinningCoin(look, size: 126),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: Text(
                        sub.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: inter(25, semibold, on, spacing: -0.7),
                      ),
                    ),
                    const SizedBox(height: 5),
                    BigAmount(
                      cents: sub.cents,
                      money: store.money,
                      size: 62,
                      color: on,
                      soft: on.withValues(alpha: 0.72),
                      maxWidth: width - 70,
                    ),
                  ],
                ),
                const SizedBox(height: 30),
                if (sub.trialDays > 0 && today.isBefore(sub.start))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(D.margin, 0, D.margin, 18),
                    child: Text(
                      tr(
                        'Free trial until ${dayMonthYear(sub.start)}, then ${store.money.format(sub.cents)}.',
                        'Essai gratuit jusqu’au ${dayMonthYear(sub.start)}, puis ${store.money.format(sub.cents)}.',
                      ),
                      style: inter(15, medium, D.green, height: 1.35),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: D.margin),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Paid so far', 'Déjà payé'), style: inter(15.5, regular, D.caption)),
                      const SizedBox(height: 3),
                      BigAmount(
                        cents: paid.length * sub.cents,
                        money: store.money,
                        size: 46,
                        from: 0,
                        maxWidth: width - 42,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        paid.isEmpty
                            ? tr(
                                'First payment on ${dayMonthYear(sub.start)}',
                                'Premier paiement le ${dayMonthYear(sub.start)}',
                              )
                            : tr(
                                '${payments(paid.length)} since ${dayMonthYear(sub.start)}',
                                '${payments(paid.length)} depuis le ${dayMonthYear(sub.start)}',
                              ),
                        style: inter(15.5, regular, D.caption),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                if (_list) _payments(paid) else YearThreads(sub: sub, today: today, color: look.dot, store: store),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: D.margin),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Pressable(
                      onTap: () => setState(() => _list = !_list),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          _list ? tr('Show as threads', 'Voir en fils') : tr('Show as a list', 'Voir en liste'),
                          style: inter(15.5, medium, D.caption),
                        ),
                      ),
                    ),
                  ),
                ),
                if (rank >= 0 && actives.length > 1) ...[
                  const SizedBox(height: 22),
                  SectionTitle(
                    _rankText(rank + 1, actives.length),
                    trailing: Text(
                      tr(
                        '${(sub.centsPerMonth / all * 100).round()}% of the total',
                        '${(sub.centsPerMonth / all * 100).round()} % du total',
                      ),
                      style: inter(14, regular, D.caption),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _RankRow(store: store, subs: actives, at: rank),
                ],
                const SizedBox(height: 28),
                const Hairline(indent: D.margin),
                FactRow(tr('Cost per year', 'Coût par an'), store.money.brief(sub.centsPerYear.round())),
                if (sub.trialDays > 0)
                  FactRow(tr('Free trial', 'Essai gratuit'), tr('${sub.trialDays} days', '${sub.trialDays} jours')),
                FactRow(
                  ended ? tr('Stops on', 'S’arrête le') : tr('Next payment', 'Prochain paiement'),
                  ended
                      ? dayMonthYear(sub.ended!)
                      : sub.paysAfter(today)
                      ? dayMonthYear(sub.nextFrom(today))
                      : tr('None', 'Aucun'),
                ),
                if (sub.until != null) FactRow(tr('Last day', 'Dernier jour'), dayMonthYear(sub.until!)),
                FactRow(tr('Billing cycle', 'Rythme'), cycleLabel(sub.unit, sub.every)),
                FactRow(tr('Category', 'Catégorie'), Category.of(sub).label),
                if (sub.card != null) FactRow(tr('Paid with', 'Payé avec'), sub.card!.full),
                if (sub.note != null) FactRow('Note', sub.note!),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: D.margin),
                  child: Column(
                    children: [
                      TextAction(
                        tr('Change icon and colour', 'Changer l’icône et la couleur'),
                        icon: Icons.palette_outlined,
                        onTap: () => openLook(context, store, sub),
                      ),
                      if (!sub.example)
                        TextAction(
                          tr('Billed by Apple? Manage it there', 'Payé via Apple ? Le gérer là-bas'),
                          icon: Icons.open_in_new_rounded,
                          onTap: () => openLink(appleSubscriptions),
                        ),
                      if (ended)
                        TextAction(
                          tr('Mark as active again', 'Le remettre en cours'),
                          icon: Icons.restart_alt_rounded,
                          onTap: () => bringBack(context, store, sub),
                        )
                      else
                        TextAction(
                          tr('Mark as cancelled', 'Marquer comme résilié'),
                          icon: Icons.content_cut_rounded,
                          color: D.red,
                          onTap: () => openCancel(context, store, sub),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _rankText(int rank, int of) {
    if (rank == 1) return tr('Most expensive of $of', 'Le plus cher des $of');
    if (rank == of) return tr('Cheapest of $of', 'Le moins cher des $of');
    final suffix = switch (rank % 100 >= 11 && rank % 100 <= 13 ? 0 : rank % 10) {
      1 => 'st',
      2 => 'nd',
      3 => 'rd',
      _ => 'th',
    };
    return tr('$rank$suffix most expensive of $of', '${rank}e plus cher sur $of');
  }

  Widget _payments(List<DateTime> paid) {
    return Column(
      children: [
        const Hairline(indent: D.margin),
        for (final date in paid.reversed.take(60)) FactRow(dayMonthYear(date), store.money.format(_sub.cents)),
        if (paid.isEmpty) FactRow(tr('No payment yet', 'Aucun paiement pour l’instant'), ''),
      ],
    );
  }
}

/// Le haut de la fiche : la couleur de la marque, dont le bas est la tranche d'une pièce géante graduée d'un
/// paiement à l'autre. Le bouton est au jour d'aujourd'hui ; on le glisse pour lire une autre date.
class _Dial extends StatefulWidget {
  const _Dial({
    required this.sub,
    required this.today,
    required this.color,
    required this.on,
    required this.topInset,
    required this.width,
    required this.children,
    required this.back,
    required this.actions,
  });

  final Subscription sub;
  final DateTime today;
  final Color color;
  final Color on;
  final double topInset;
  final double width;
  final List<Widget> children;
  final Widget back;
  final List<Widget> actions;

  @override
  State<_Dial> createState() => _DialState();
}

class _DialState extends State<_Dial> with TickerProviderStateMixin {
  late final _sweep = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..forward();
  late final _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);

  /// Où est le doigt sur le cadran (0 à 1), null quand on ne le touche pas.
  double? _held;
  double _left = 0;

  @override
  void dispose() {
    _sweep.dispose();
    _back.dispose();
    super.dispose();
  }

  static const _bodyH = 330.0;
  static const _bleed = 40.0;

  /// Le demi-angle utile du cadran : des bords de l'écran, moins une marge.
  late double _reach;
  late double _r;
  late Offset _c;

  void _geometry() {
    final half = widget.width / 2;
    final sag = half * 0.297;
    _r = (half * half + sag * sag) / (2 * sag);
    _c = Offset(half, widget.topInset + _bodyH + sag - _r);
    _reach = math.asin(half / _r) * 0.80;
  }

  Offset _on(double t, [double inset = 0]) {
    final a = -_reach + 2 * _reach * t;
    return _c + Offset(math.sin(a), math.cos(a)) * (_r - inset);
  }

  @override
  Widget build(BuildContext context) {
    _geometry();
    final (last, next) = widget.sub.periodAt(widget.today);
    final days = next.difference(last).inDays;
    final now = (widget.today.difference(last).inDays / days).clamp(0.0, 1.0);
    final sag = widget.width / 2 * 0.297;
    final height = widget.topInset + _bodyH + sag + _bleed;
    return SizedBox(
      height: height,
      child: AnimatedBuilder(
        animation: Listenable.merge([_sweep, _back]),
        builder: (context, _) {
          final rest = now * Curves.easeOutCubic.transform(_sweep.value);
          final t = _held ?? _left + (rest - _left) * Curves.easeOutBack.transform(_back.value);
          final at = _back.value == 1 && _held == null ? rest : t;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _DialPainter(
                    c: _c,
                    r: _r,
                    reach: _reach,
                    at: at.clamp(0.0, 1.0),
                    days: days,
                    color: widget.color,
                    on: widget.on,
                  ),
                ),
              ),
              Positioned(
                top: widget.topInset + 4,
                left: 10,
                right: 10,
                child: Row(children: [widget.back, const Spacer(), ...widget.actions]),
              ),
              Positioned(
                top: widget.topInset + 26,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: false,
                  child: Column(children: [...widget.children, const SizedBox(height: 10), _line(at, last, days)]),
                ),
              ),
              Positioned(
                left: D.margin,
                top: _on(0).dy + 26,
                child: Text(dayMonth(last), style: inter(13.5, regular, D.caption)),
              ),
              Positioned(
                right: D.margin,
                top: _on(1).dy + 26,
                child: Text(dayMonth(next), style: inter(13.5, regular, D.caption)),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: _on(0).dy - 44,
                bottom: 0,
                child: Semantics(
                  label: _text(now, last, days),
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (d) => _hold(d.globalPosition, days),
                    onHorizontalDragUpdate: (d) => _hold(d.globalPosition, days),
                    onHorizontalDragEnd: (_) => _letGo(),
                    onHorizontalDragCancel: _letGo,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _hold(Offset global, int days) {
    final p = (context.findRenderObject()! as RenderBox).globalToLocal(global);
    final a = math.atan2(p.dx - _c.dx, p.dy - _c.dy);
    final t = ((a + _reach) / (2 * _reach)).clamp(0.0, 1.0);
    if (_held != null && (_held! * days).round() != (t * days).round()) tick();
    setState(() => _held = t);
  }

  void _letGo() {
    if (_held == null) return;
    setState(() {
      _left = _held!;
      _held = null;
    });
    _back.forward(from: 0);
  }

  String _text(double t, DateTime last, int days) {
    final sub = widget.sub;
    if (_held != null) {
      final date = last.add(Duration(days: (t * days).round()));
      final left = days - (t * days).round();
      return tr(
        '${dayMonth(date)}, $left ${left == 1 ? 'day' : 'days'} left',
        '${dayMonth(date)}, ${left < 2 ? 'reste $left jour' : 'restent $left jours'}',
      );
    }
    final per = perCycle(sub.unit, sub.every);
    if (sub.ended case final ended?) {
      return ended.isAfter(widget.today)
          ? tr('$per, ends ${inDays(ended, widget.today)}', '$per, s’arrête ${inDays(ended, widget.today)}')
          : tr('cancelled on ${dayMonthYear(ended)}', 'résilié le ${dayMonthYear(ended)}');
    }
    if (!sub.paysAfter(widget.today)) return tr('no more payments', 'plus de paiement');
    final when = inDays(sub.nextFrom(widget.today), widget.today);
    return tr('$per, renews $when', '$per, renouvelé $when');
  }

  Widget _line(double at, DateTime last, int days) {
    final text = _text(at, last, days);
    return SizedBox(
      width: widget.width - 90,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, maxLines: 1, style: inter(16, semibold, widget.on, spacing: -0.2)),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.c,
    required this.r,
    required this.reach,
    required this.at,
    required this.days,
    required this.color,
    required this.on,
  });

  final Offset c;
  final double r;
  final double reach;
  final double at;
  final int days;
  final Color color;
  final Color on;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // Rien ne dépasse sur les côtés ; en haut, la couleur suit la page quand on la tire vers le bas.
    canvas.clipRect(Rect.fromLTRB(0, -600, size.width, size.height));
    canvas.drawRect(Rect.fromLTRB(0, -600, size.width, math.max(0, c.dy)), Paint()..color = color);
    canvas.drawPath(
      Path.combine(
        PathOperation.intersect,
        Path()..addOval(Rect.fromCircle(center: c, radius: r)),
        Path()..addRect(Rect.fromLTRB(0, 0, size.width, size.height)),
      ),
      Paint()..color = color,
    );
    if (c.dy > 0) canvas.drawRect(Rect.fromLTRB(0, 0, size.width, c.dy), Paint()..color = color);
    canvas.drawCircle(
      c,
      r - 17,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = on.withValues(alpha: 0.25),
    );
    // Une graduation par jour quand elles tiennent, sinon un nombre fixe.
    final marks = days <= 45 ? days * (days <= 16 ? 3 : 2) : 60;
    final step = 2 * reach / marks;
    final edge = math.asin(size.width / 2 / r);
    for (var i = -(((edge - reach) / step).ceil()); -reach + i * step <= edge; i++) {
      final a = -reach + i * step;
      final d = Offset(math.sin(a), math.cos(a));
      final inside = i >= 0 && i <= marks;
      final passed = inside && i / marks <= at;
      final long = i == 0 || i == marks;
      canvas.drawLine(
        c + d * (r - 3),
        c + d * (r - (long ? 17 : 11.5)),
        Paint()
          ..strokeWidth = passed ? 1.7 : 1.1
          ..color = on.withValues(alpha: passed ? 0.95 : (inside ? 0.5 : 0.22)),
      );
    }
    final a = -reach + 2 * reach * at;
    final knob = c + Offset(math.sin(a), math.cos(a)) * (r - 8);
    canvas.drawCircle(knob, 15.5, Paint()..color = color);
    canvas.drawCircle(knob, 11.5, Paint()..color = on);
    canvas.drawCircle(knob - const Offset(0, 3.4), 2.6, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DialPainter old) => true;
}

/// Une ligne par année, un rond par mois : plein quand il a été payé, vide quand il est à venir.
class YearThreads extends StatelessWidget {
  const YearThreads({super.key, required this.sub, required this.today, required this.color, required this.store});

  final Subscription sub;
  final DateTime today;
  final Color color;
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final first = sub.start.year;
    final last = math.max(today.year, first) + (today.month == 12 ? 1 : 0);
    final years = [for (var y = last; y >= math.max(first, last - 9); y--) y];
    return CustomPaint(
      size: Size(double.infinity, 26 + years.length * 58),
      painter: _YearsPainter(sub, today, color, store, years),
    );
  }
}

class _YearsPainter extends CustomPainter {
  _YearsPainter(this.sub, this.today, this.color, this.store, this.years);

  final Subscription sub;
  final DateTime today;
  final Color color;
  final AppStore store;
  final List<int> years;

  @override
  void paint(Canvas canvas, Size size) {
    double x(int m) => D.margin + 10 + (size.width - 2 * D.margin - 20) * (m - 1) / 11;
    for (var m = 1; m <= 12; m++) {
      drawText(canvas, monthInitial(m), inter(11, medium, D.grey), Offset(x(m), 8));
    }
    final done = Paint()
      ..strokeWidth = 1.8
      ..color = color;
    final ahead = Paint()
      ..strokeWidth = 1.5
      ..color = D.thread;
    for (final (row, year) in years.indexed) {
      final y = 42.0 + row * 58;
      final due = [for (var m = 1; m <= 12; m++) sub.occurrencesIn(year, m)];
      final firstAt = due.indexWhere((d) => d.isNotEmpty), lastAt = due.lastIndexWhere((d) => d.isNotEmpty);
      var paidCount = 0;
      if (firstAt >= 0) {
        // Le fil entre par la gauche si l'abonnement courait déjà, et sort par la droite s'il continue.
        var from = year > sub.start.year ? 0.0 : x(firstAt + 1);
        final goesOn = sub.paysAfter(day(year + 1, 1, 1));
        for (var m = firstAt + 1; m <= lastAt + 1; m++) {
          final d = due[m - 1];
          if (d.isEmpty) continue;
          final paid = !d.first.isAfter(today);
          final n = d.where((date) => !date.isAfter(today)).length;
          paidCount += n;
          if (x(m) - 10 > from) canvas.drawLine(Offset(from, y), Offset(x(m) - 10, y), paid ? done : ahead);
          if (paid) {
            canvas.drawCircle(Offset(x(m), y), 7.4, Paint()..color = color);
          } else {
            canvas.drawCircle(
              Offset(x(m), y),
              6.7,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.4
                ..color = D.grey,
            );
          }
          from = x(m) + 10;
        }
        if (goesOn && size.width > from) {
          final paid = due[lastAt].every((d) => !d.isAfter(today)) && today.year > year;
          canvas.drawLine(Offset(from, y), Offset(size.width, y), paid ? done : ahead);
        }
      }
      drawText(canvas, '$year', inter(13, medium, D.caption), Offset(D.margin, y + 23), ax: 0);
      if (paidCount > 0) {
        drawText(
          canvas,
          store.money.brief(paidCount * sub.cents),
          inter(13, medium, D.caption),
          Offset(size.width - D.margin, y + 23),
          ax: 1,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_YearsPainter old) => true;
}

/// Tous les abonnements en cours sur un fil, du plus cher au moins cher ; celui de la fiche ressort.
class _RankRow extends StatelessWidget {
  const _RankRow({required this.store, required this.subs, required this.at});

  final AppStore store;
  final List<Subscription> subs;
  final int at;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: [for (final s in subs) s.name].join(', '),
      child: CustomPaint(size: const Size(double.infinity, 44), painter: _RankPainter(store, subs, at)),
    );
  }
}

class _RankPainter extends CustomPainter {
  _RankPainter(this.store, this.subs, this.at);

  final AppStore store;
  final List<Subscription> subs;
  final int at;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..strokeWidth = 1.5
        ..color = D.thread,
    );
    final n = subs.length;
    final pitch = n < 2 ? 0.0 : math.min(31.0, (size.width - 2 * D.margin - 34) / (n - 1));
    final small = math.min(13.5, math.max(5.0, pitch * 0.44));
    Offset spot(int i) => Offset(D.margin + 17 + i * pitch, y);
    for (var i = 0; i < n; i++) {
      if (i == at) continue;
      canvas.drawCircle(spot(i), small + 2, Paint()..color = D.paper);
      paintCoin(canvas, CoinLook.of(subs[i], store.catalog), spot(i), small, opacity: 0.5);
    }
    canvas.drawCircle(spot(at), 20, Paint()..color = D.paper);
    paintCoin(canvas, CoinLook.of(subs[at], store.catalog), spot(at), 17);
  }

  @override
  bool shouldRepaint(_RankPainter old) => true;
}
