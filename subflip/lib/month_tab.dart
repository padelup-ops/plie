import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import 'add_page.dart';
import 'amount.dart';
import 'book.dart';
import 'design.dart';
import 'detail_page.dart';
import 'l10n.dart';
import 'model.dart';
import 'next_tab.dart';
import 'phone.dart';
import 'rows.dart';
import 'store.dart';
import 'threads.dart';
import 'widgets.dart';

/// Le calendrier : le mois sur ses fils, puis ce qui arrive. On balaie d'un mois à l'autre, on pince pour voir
/// l'année. Dans un livre ouvert, ce qui arrive est sur l'autre page ; s'il reste assez de hauteur, l'année est
/// posée sous le mois.
class MonthTab extends StatefulWidget {
  const MonthTab({super.key, required this.store, required this.desk});

  final AppStore store;
  final Desk desk;

  @override
  State<MonthTab> createState() => MonthTabState();
}

class MonthTabState extends State<MonthTab> with TickerProviderStateMixin {
  AppStore get store => widget.store;

  late DateTime _day = store.today;
  late final _month = AnimationController.unbounded(vsync: this, value: _indexOf(_day).toDouble());
  late final _year = AnimationController.unbounded(vsync: this, value: _day.year.toDouble());
  late final _zoom = AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  late final _drop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000), value: 1);
  final _scroll = ScrollController();
  final _calendar = GlobalKey();

  String? _dropId;
  int _revision = -1;
  final _cache = <int, MonthData>{};
  final _fingers = <int, Offset>{};
  double _spread = 0;
  double _zoomStart = 0;
  double _dragged = 0;
  int? _pressed;

  static int _indexOf(DateTime d) => d.year * 12 + d.month - 1;

  /// Le mois et l'année sont tous les deux visibles : rien à pincer.
  bool _both = false;

  int get index => _month.value.round();
  bool get yearly => _zoom.value > 0.5;

  @override
  void initState() {
    super.initState();
    widget.desk.shown.value = index;
    _month.addListener(() => widget.desk.shown.value = index);
    store.addListener(_changed);
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    _month.dispose();
    _year.dispose();
    _zoom.dispose();
    _drop.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    // Le jour a changé pendant qu'on regardait le mois en cours : on le suit.
    if (store.today != _day) {
      if (index == _indexOf(_day)) _month.value = _indexOf(store.today).toDouble();
      _day = store.today;
    }
    setState(() {});
  }

  MonthData _data(int i) {
    if (_revision != store.revision) {
      _cache.clear();
      _revision = store.revision;
    }
    return _cache[i] ??= MonthData(store.history, i ~/ 12, i % 12 + 1, store.weekStart);
  }

  List<MonthData> _months(int year) => [for (var m = 0; m < 12; m++) _data(year * 12 + m)];

  /// Montre le mois où tombe l'abonnement qui vient d'être ajouté, et y fait tomber sa pièce.
  void show(Subscription sub) {
    final from = sub.start.isBefore(store.today) ? store.today : sub.start;
    final next = sub.paysAfter(from) ? sub.nextFrom(from) : sub.start;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _zoom.value = 0;
    // Un paiement déjà passé ce mois-ci tombe à sa place, sans changer de mois.
    final here = sub.occurrencesIn(index ~/ 12, index % 12 + 1).isNotEmpty;
    if (!here) _go(_indexOf(next));
    _dropId = sub.id;
    _drop.forward(from: 0).then((_) => thud());
  }

  static const _spring = SpringDescription(mass: 1, stiffness: 210, damping: 27);

  void _go(int to, {double velocity = 0}) {
    tick();
    _month.animateWith(SpringSimulation(_spring, _month.value, to.toDouble(), velocity, snapToEnd: true));
  }

  void _goYear(int to, {double velocity = 0}) {
    tick();
    _year.animateWith(SpringSimulation(_spring, _year.value, to.toDouble(), velocity, snapToEnd: true));
  }

  void toYear() {
    if (_both) return;
    _year.value = (index ~/ 12).toDouble();
    _zoom.animateTo(1, curve: Curves.easeOut);
  }

  void _toMonth(int index) {
    _month.value = index.toDouble();
    _zoom.animateBack(0, curve: Curves.easeOut);
  }

  void toToday() {
    final to = _indexOf(store.today);
    if (yearly) return _year.value.round() == store.today.year ? _toMonth(to) : _goYear(store.today.year);
    // De loin, on part de tout près : sinon tous les mois défileraient.
    if ((_month.value - to).abs() > 2) _month.value = to + (_month.value > to ? 2 : -2).toDouble();
    _go(to);
  }

  // ---- Les gestes ----

  void _down(PointerDownEvent e) {
    _fingers[e.pointer] = e.position;
    if (_fingers.length == 2) {
      _spread = _distance;
      _zoomStart = _zoom.value;
      if (_both) return;
      if (_zoom.value < 0.01) _year.value = (index ~/ 12).toDouble();
      _zoom.stop();
      setState(() => _pressed = null);
    }
  }

  double get _distance {
    final p = _fingers.values.toList();
    return (p[0] - p[1]).distance;
  }

  void _move(PointerMoveEvent e) {
    if (!_fingers.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.position;
    if (_both || _fingers.length != 2 || _spread < 10) return;
    final k = _distance / _spread;
    if (_zoomStart < 0.5) {
      _zoom.value = ((1 - k) * 1.9).clamp(0.0, 1.0);
    } else {
      // On ouvre le mois qui est entre les doigts.
      final box = _calendar.currentContext?.findRenderObject() as RenderBox?;
      if (_zoom.value > 0.98 && k > 1.02 && box != null) {
        final p = _fingers.values.toList();
        final y = box.globalToLocal((p[0] + p[1]) / 2).dy;
        final m = ((y - T.yearTop) / T.yearPitch).round().clamp(0, 11);
        _month.value = (_year.value.round() * 12 + m).toDouble();
      }
      _zoom.value = 1 - ((k - 1) * 1.1).clamp(0.0, 1.0);
    }
  }

  void _up(PointerEvent e) {
    final pinching = _fingers.length == 2;
    _fingers.remove(e.pointer);
    if (_both || !pinching) return;
    final open = _zoomStart < 0.5 ? _zoom.value > 0.22 : _zoom.value > 0.78;
    open ? _zoom.animateTo(1, curve: Curves.easeOut) : _zoom.animateBack(0, curve: Curves.easeOut);
  }

  void _dragUpdate(DragUpdateDetails d) {
    if (_fingers.length > 1) return;
    _dragged += d.delta.dx;
    final by = d.delta.dx / context.size!.width;
    yearly ? _year.value -= by : _month.value -= by;
  }

  void _dragEnd(DragEndDetails d) {
    final v = -(d.primaryVelocity ?? 0) / context.size!.width;
    final now = yearly ? _year : _month;
    final start = now.value + _dragged / context.size!.width;
    final base = start.round();
    final to = v.abs() > 0.8 ? base + v.sign.toInt() : now.value.round();
    yearly ? _goYear(to, velocity: v) : _go(to, velocity: v);
  }

  void _tapDay(TapUpDetails d) {
    setState(() => _pressed = null);
    final box = _calendar.currentContext!.findRenderObject()! as RenderBox;
    final p = box.globalToLocal(d.globalPosition);
    if (yearly) {
      final m = ((p.dy - T.yearTop) / T.yearPitch).round();
      if (m >= 0 && m < 12) _toMonth(_year.value.round() * 12 + m);
      return;
    }
    final month = _data(index);
    final day = month.dayAt(box.size.width, p);
    if (day != null) openDay(day);
  }

  void openDay(int d) {
    final month = _data(index);
    final date = day(month.year, month.month, d);
    final due = month.byDay[d] ?? const <Subscription>[];
    if (due.isEmpty) {
      openAdd(context, store, date: date);
    } else if (due.length == 1) {
      final box = _calendar.currentContext!.findRenderObject()! as RenderBox;
      final p = box.localToGlobal(month.at(box.size.width, d));
      openDetail(
        context,
        store,
        due.first,
        from: Rect.fromCircle(center: p, radius: T.coin),
      );
    } else {
      showSheet<void>(context, (_) => _DaySheet(store: store, date: date, due: due));
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    final wide = Book.isWide(context);
    _both = wide && MediaQuery.sizeOf(context).height >= 1000;
    if (_both && _zoom.value > 0) _zoom.value = 0;
    return AnimatedBuilder(
      animation: Listenable.merge([_month, _year, _zoom, _drop]),
      builder: (context, _) {
        final i = index;
        final month = _data(i);
        final year = _year.value.round();
        final zoom = _zoom.value;
        final here = yearly ? year == store.today.year : i == _indexOf(store.today);
        final first = _month.value.floor();
        double heightOf(int m) => T.monthHeight(_data(m).grid.rows);
        final f = _month.value - first;
        final tall = heightOf(first) * (1 - f) + (f == 0 ? 0 : heightOf(first + 1) * f);
        final height = tall + (T.yearHeight - tall) * Curves.easeInOut.transform(zoom);
        final months = yearly ? _months(year) : const <MonthData>[];
        final cents = yearly ? months.fold(0, (sum, m) => sum + m.cents) : month.cents;
        return Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: SingleChildScrollView(
            controller: _scroll,
            physics: _fingers.length > 1 ? const NeverScrollableScrollPhysics() : null,
            padding: EdgeInsets.only(bottom: inset + (wide ? 24 : 110)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) {
                    _dragged = 0;
                    _month.stop();
                    _year.stop();
                    if (_pressed != null) setState(() => _pressed = null);
                  },
                  onHorizontalDragUpdate: _dragUpdate,
                  onHorizontalDragEnd: _dragEnd,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Edge(
                        fade: wide,
                        child: TitleStrip(
                          month: _month.value,
                          year: _year.value,
                          zoom: zoom,
                          onPick: (to) => yearly ? _goYear(to) : _go(to),
                          onYear: () => yearly ? _toMonth(index) : toYear(),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(D.margin, 4, D.margin, 0),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: LayoutBuilder(
                            builder: (context, box) =>
                                BigAmount(cents: cents, money: store.money, maxWidth: box.maxWidth),
                          ),
                        ),
                      ),
                      _Caption(
                        text: yearly ? _yearCaption(months, cents) : _monthCaption(month),
                        onToday: here ? null : toToday,
                      ),
                      const SizedBox(height: 6),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) {
                          if (yearly) return;
                          final box = _calendar.currentContext!.findRenderObject()! as RenderBox;
                          final at = month.dayAt(box.size.width, box.globalToLocal(d.globalPosition));
                          setState(() => _pressed = at);
                        },
                        onTapCancel: () => setState(() => _pressed = null),
                        onTapUp: _tapDay,
                        child: SizedBox(
                          key: _calendar,
                          height: height,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: ExcludeSemantics(
                                  child: CustomPaint(
                                    painter: ThreadPainter(
                                      months: _data,
                                      years: _months,
                                      position: _month.value,
                                      yearPosition: _year.value,
                                      zoom: zoom,
                                      today: store.today,
                                      weekStart: store.weekStart,
                                      catalog: store.catalog,
                                      money: store.money,
                                      dropId: _dropId,
                                      drop: _drop.value,
                                      pressed: _pressed,
                                    ),
                                  ),
                                ),
                              ),
                              if (!yearly && f == 0) ..._dayLabels(month),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_both) ..._yearBelow(),
                if (zoom < 1 && !wide)
                  Opacity(
                    opacity: (1 - zoom * 2).clamp(0.0, 1.0),
                    child: store.history.isEmpty ? Welcome(store: store) : UpNext(store: store, index: i),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// L'année entière sous le mois, celui qu'on regarde sur une ligne grisée. On touche un mois pour y aller.
  List<Widget> _yearBelow() {
    final at = _month.value;
    // De décembre à janvier, les années glissent avec les mois.
    final year = at.floor() ~/ 12, turn = (at - (year * 12 + 11)).clamp(0.0, 1.0);
    final cents = _months(index ~/ 12).fold(0, (sum, m) => sum + m.cents);
    return [
      const SizedBox(height: 22),
      SectionTitle(
        '${index ~/ 12}',
        trailing: Text(store.money.brief(cents), style: inter(15, medium, D.caption, spacing: -0.2)),
      ),
      const SizedBox(height: 6),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final m = ((d.localPosition.dy - T.yearTop) / T.yearPitch).round();
          if (m < 0 || m > 11) return;
          final to = index ~/ 12 * 12 + m;
          if ((_month.value - to).abs() > 2) _month.value = to + (_month.value > to ? 2 : -2).toDouble();
          _go(to);
        },
        child: Semantics(
          label: [for (final m in _months(index ~/ 12)) '${monthTitle(m.month)} ${store.money.brief(m.cents)}']
              .join(', '),
          child: CustomPaint(
            size: const Size(double.infinity, T.yearHeight),
            painter: ThreadPainter(
              months: _data,
              years: _months,
              position: _month.value,
              yearPosition: year + turn,
              zoom: 1,
              today: store.today,
              weekStart: store.weekStart,
              catalog: store.catalog,
              money: store.money,
              shown: index % 12 + 1,
            ),
          ),
        ),
      ),
    ];
  }

  /// Ce que VoiceOver lit et touche sur chaque jour.
  List<Widget> _dayLabels(MonthData month) {
    final w = math.min(MediaQuery.sizeOf(context).width, D.maxContentW);
    return [
      for (var d = 1; d <= month.days; d++)
        Positioned.fromRect(
          rect: Rect.fromCenter(center: month.at(w, d) + const Offset(0, 14), width: w * 0.12, height: 56),
          child: Semantics(
            button: true,
            label: [
              fullDate(day(month.year, month.month, d)),
              for (final s in month.byDay[d] ?? const <Subscription>[]) s.name,
            ].join(', '),
            onTap: () => openDay(d),
          ),
        ),
    ];
  }

  String _monthCaption(MonthData m) {
    final gap = index - _indexOf(store.today);
    if (store.history.isEmpty) {
      return tr('Tap a day to add a subscription', 'Touchez un jour pour ajouter un abonnement');
    }
    if (gap > 0) return tr('Expected in ${payments(m.all.length)}', 'Prévu en ${payments(m.all.length)}');
    if (gap < 0) return tr('Paid in ${payments(m.all.length)}', 'Payé en ${payments(m.all.length)}');
    final paid = m.all.where((o) => o.date.isBefore(store.today)).fold(0, (s, o) => s + o.sub.cents);
    final a = store.money.brief(paid), b = store.money.brief(m.cents - paid);
    return tr('$a paid, $b to go', '$a payés, $b à venir');
  }

  String _yearCaption(List<MonthData> months, int cents) {
    final n = months.fold(0, (s, m) => s + m.all.length);
    final each = store.money.brief((cents / 12 / 100).round() * 100);
    return tr('${payments(n)}, about $each a month', '${payments(n)}, environ $each par mois');
  }
}

/// La bande des mois en haut : celui qu'on regarde en noir, son année en exposant, les suivants en gris clair.
/// Elle glisse avec le calendrier ; en vue année, ce sont les années qui défilent.
class TitleStrip extends StatelessWidget {
  const TitleStrip({
    super.key,
    required this.month,
    required this.year,
    required this.zoom,
    required this.onPick,
    required this.onYear,
  });

  final double month;
  final double year;
  final double zoom;
  final ValueChanged<int> onPick;
  final VoidCallback onYear;

  static const _size = 34.0;
  static final _title = inter(_size, bold, const Color(0xFF000000), spacing: -1.3);
  static final _small = inter(12.5, medium, const Color(0xFF000000));

  static double _advance(int i, bool years) => years
      ? textWidth('$i', _title) + 16
      : textWidth(monthTitle(i % 12 + 1), _title) + textWidth('${i ~/ 12}', _small) + 19;

  /// Les titres visibles : leur rang et où ils commencent.
  static List<(int, double)> places(double position, bool years, double width) {
    final first = position.floor();
    var x = D.margin - (position - first) * _advance(first, years);
    final out = <(int, double)>[];
    for (var i = first; x < width && out.length < 5; i++) {
      out.add((i, x));
      x += _advance(i, years);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final years = zoom > 0.5;
    final position = years ? year : month;
    final now = position.round();
    return LayoutBuilder(
      builder: (context, box) => Semantics(
        header: true,
        label: years ? '$now' : '${monthTitle(now % 12 + 1)} ${now ~/ 12}',
        hint: years ? tr('Shows the month', 'Montre le mois') : tr('Shows the year', 'Montre l’année'),
        onTap: onYear,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final hit = places(position, years, box.maxWidth).where((p) => p.$2 <= d.localPosition.dx).lastOrNull;
            if (hit == null) return;
            hit.$1 == now ? onYear() : onPick(hit.$1);
          },
          child: CustomPaint(size: Size(box.maxWidth, 48), painter: _StripPainter(month, year, zoom)),
        ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.month, this.year, this.zoom);

  final double month;
  final double year;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final a = (1 - zoom * 2).clamp(0.0, 1.0), b = (zoom * 2 - 1).clamp(0.0, 1.0);
    if (a > 0) _strip(canvas, size, month, false, a);
    if (b > 0) _strip(canvas, size, year, true, b);
  }

  void _strip(Canvas canvas, Size size, double position, bool years, double alpha) {
    for (final (i, x) in TitleStrip.places(position, years, size.width)) {
      final far = (i - position).abs().clamp(0.0, 1.0);
      final color = Color.lerp(D.ink, D.greyLight, far)!;
      final gone = i < position ? 1 - far : 1.0;
      final y = size.height / 2 + 2;
      final title = years ? '$i' : monthTitle(i % 12 + 1);
      final w = drawText(
        canvas,
        title,
        TitleStrip._title.copyWith(color: color.withValues(alpha: color.a * alpha * gone)),
        Offset(x, y),
        ax: 0,
      );
      if (!years && far < 1) {
        drawText(
          canvas,
          '${i ~/ 12}',
          TitleStrip._small.copyWith(color: D.caption.withValues(alpha: (1 - far) * alpha)),
          Offset(x + w + 3, y - 8),
          ax: 0,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) => true;
}

/// Au bord de la pliure, les mois suivants s'effacent au lieu d'être coupés net.
class _Edge extends StatelessWidget {
  const _Edge({required this.fade, required this.child});

  final bool fade;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        if (fade)
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            width: 56,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(colors: [D.paper.withValues(alpha: 0), D.paper])),
              ),
            ),
          ),
      ],
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption({required this.text, required this.onToday});

  final String text;
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.only(left: D.margin, right: D.margin - 8),
        child: Row(
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                layoutBuilder: (now, before) => Stack(alignment: Alignment.centerLeft, children: [...before, ?now]),
                child: Text(
                  text,
                  key: ValueKey(text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: inter(14.5, regular, D.caption, spacing: -0.1),
                ),
              ),
            ),
            if (onToday != null)
              Pressable(
                onTap: onToday!,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Icon(Icons.arrow_back_rounded, size: 17, color: D.green),
                      const SizedBox(width: 6),
                      Text(tr('Today', 'Aujourd’hui'), style: inter(14.5, semibold, D.green)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Plusieurs paiements le même jour : on choisit lequel ouvrir, ou on en ajoute un.
class _DaySheet extends StatelessWidget {
  const _DaySheet({required this.store, required this.date, required this.due});

  final AppStore store;
  final DateTime date;
  final List<Subscription> due;

  @override
  Widget build(BuildContext context) {
    final total = due.fold(0, (sum, s) => sum + s.cents);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(fullDate(date)),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 6, D.margin, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: BigAmount(cents: total, money: store.money, size: 46),
          ),
        ),
        for (final sub in due)
          SubRow(
            store: store,
            sub: sub,
            line: inDays(date, store.today),
            onTap: (from) {
              final navigator = Navigator.of(context);
              navigator.pop();
              openDetail(navigator.context, store, sub, from: from);
            },
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(D.margin, 6, D.margin, MediaQuery.paddingOf(context).bottom + 14),
          child: TextAction(
            tr('Add a subscription', 'Ajouter un abonnement'),
            icon: Icons.add_rounded,
            onTap: () {
              final navigator = Navigator.of(context);
              navigator.pop();
              openAdd(navigator.context, store, date: date);
            },
          ),
        ),
      ],
    );
  }
}
