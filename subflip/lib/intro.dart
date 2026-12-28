import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'amount.dart';
import 'arc.dart';
import 'choosers.dart';
import 'coin.dart';
import 'design.dart';
import 'l10n.dart';
import 'model.dart';
import 'phone.dart';
import 'pile.dart';
import 'store.dart';
import 'threads.dart';
import 'widgets.dart';

/// Par où l'on sort de la présentation.
enum IntroExit { add, find, look }

/// La présentation du premier lancement : les abonnements s'entassent, chacun s'envole vers son jour du mois,
/// puis on choisit son habit, sa devise et ses rappels.
class Intro extends StatefulWidget {
  const Intro({super.key, required this.store, required this.onDone});

  final AppStore store;

  /// Appelé une fois que la présentation s'est effacée.
  final ValueChanged<IntroExit> onDone;

  @override
  State<Intro> createState() => IntroState();
}

/// Les abonnements montrés : le service, le jour, le prix.
const _shown = [
  ('icloud', 2, 299),
  ('claude', 3, 2000),
  ('netflix', 5, 1799),
  ('strava', 7, 1199),
  ('spotify', 9, 1299),
  ('youtube', 12, 1399),
  ('duolingo', 14, 1299),
  ('notion', 16, 1200),
  ('figma', 18, 1600),
  ('dropbox', 19, 1199),
  ('chatgpt', 21, 2000),
  ('slack', 23, 875),
  ('adobe', 26, 2299),
  ('playstation', 28, 1799),
];

const _steps = 5;

class IntroState extends State<Intro> with TickerProviderStateMixin {
  AppStore get store => widget.store;
  late final List<Subscription> _subs = [
    for (final (id, d, cents) in _shown)
      Subscription(id: id, name: id, serviceId: id, cents: cents, start: day(store.today.year, store.today.month, d)),
  ];
  late final _looks = [for (final s in _subs) CoinLook.of(s, store.catalog)];

  late final _name = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700))..forward();
  late final _page = AnimationController.unbounded(vsync: this, value: 0);

  /// Le vol des pièces, du tas à leur jour.
  late final _fly = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))
    ..addListener(_landed);
  late final _leave = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  int step = 0;
  PileWorld? _pile;
  int _visit = 0;
  List<(Offset, double, double)> _from = const [];
  int _down = 0;
  double _dragged = 0;

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    _name.dispose();
    _page.dispose();
    _fly.dispose();
    _leave.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  /// Le départ de la pièce [i], puis 420 ms de vol.
  double _flight(int i) {
    final start = 0.72 * i / _subs.length;
    return ((_fly.value - start) / 0.28).clamp(0.0, 1.0);
  }

  void _landed() {
    var n = 0;
    while (n < _subs.length && _flight(n) >= 1) {
      n++;
    }
    if (n == _down) return;
    if (n > _down) tick();
    setState(() => _down = n);
  }

  void next() => step == _steps - 1 ? leave(IntroExit.add) : _go(step + 1);

  void back() {
    if (step > 0) _go(step - 1);
  }

  void _go(int to) {
    thud();
    if (step == 0) {
      final coins = {for (final c in _pile?.coins ?? const <PileCoin>[]) c.id: c};
      _from = [
        for (final s in _subs)
          if (coins[s.id] case final c?) (c.p, c.r, c.angle) else (Offset.zero, 0, 0),
      ];
      _still ? _fly.value = 1 : _fly.forward(from: 0);
    }
    if (to == 0) {
      _fly.stop();
      _fly.value = 0;
      _down = 0;
      _visit++;
    }
    setState(() => step = to);
    _still
        ? _page.value = to.toDouble()
        : _page.animateTo(to.toDouble(), duration: const Duration(milliseconds: 560), curve: Curves.easeInOutCubic);
  }

  Future<void> leave(IntroExit exit) async {
    if (_leave.isAnimating || _leave.isCompleted) return;
    tick();
    _still ? _leave.value = 1 : await _leave.forward();
    if (mounted) widget.onDone(exit);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final arc = ArcButton.heightOf(context);
    final bump = size.width / 2 * 0.17;
    final top = media.padding.top + 14;
    return FadeTransition(
      opacity: ReverseAnimation(_leave),
      child: Material(
        color: D.paper,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => _dragged = 0,
          onHorizontalDragUpdate: (d) => _dragged += d.delta.dx,
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (_dragged > 60 || v > 600) back();
            if ((_dragged < -60 || v < -600) && step < _steps - 1) next();
          },
          child: AnimatedBuilder(
            animation: Listenable.merge([_page, _fly]),
            builder: (context, _) {
              final page = _page.value;
              return Stack(
                children: [
                  // Le calendrier, sous les scènes 2 et 3.
                  if (page > 0 && page < 3) _calendar(size, top + 292, size.height - arc - 8, page),
                  _scene(0, page, top + 70, _welcome(size)),
                  _scene(1, page, top + 44, _byDay(size)),
                  _scene(2, page, top + 44, _theme()),
                  _scene(3, page, top + 44, _currency()),
                  _scene(4, page, top + 44, _start(size)),
                  if (step == 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      bottom: arc - bump,
                      child: CoinPile(
                        key: ValueKey(_visit),
                        bump: bump,
                        world: (w) => _pile = w,
                        coins: [
                          for (final (i, s) in _subs.indexed)
                            PileCoin(
                              s.id,
                              _looks[i],
                              size.width / 412 * (17 + 37 * math.pow(coinScale(s, _subs), 1.4)),
                            ),
                        ],
                      ),
                    ),
                  Positioned(
                    left: D.margin - 6,
                    right: 10,
                    top: top - 12,
                    child: Row(
                      children: [
                        _Dots(page: page, onTap: step == 0 ? null : back),
                        const Spacer(),
                        if (step < _steps - 1)
                          Pressable(
                            onTap: () => leave(IntroExit.look),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(tr('Skip', 'Passer'), style: inter(15, medium, D.grey)),
                            ),
                          )
                        else
                          const SizedBox(height: 44),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: ArcButton(switch (step) {
                      0 => tr('Get started', 'Commencer'),
                      1 => tr('Choose a theme', 'Choisir un thème'),
                      2 => tr('Set your currency', 'Choisir la devise'),
                      3 => tr('Almost done', 'Presque fini'),
                      _ => tr('Add your first one', 'Ajouter le premier'),
                    }, onTap: next),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Une scène : elle entre par la droite et sort par la gauche en s'effaçant.
  Widget _scene(int i, double page, double top, Widget child) {
    final away = i - page;
    if (away.abs() >= 1) return const SizedBox.shrink();
    final width = MediaQuery.sizeOf(context).width;
    return Positioned(
      left: 0,
      right: 0,
      top: top,
      bottom: ArcButton.heightOf(context) - 10,
      child: IgnorePointer(
        ignoring: i != step,
        child: ExcludeSemantics(
          excluding: i != step,
          child: Opacity(
            opacity: (1 - away.abs() * 1.7).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(away * width * 0.42, 0),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(String title, [String? line]) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: D.margin),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(title, style: inter(33, bold, D.ink, spacing: -1.3, height: 1.1))),
        if (line != null) ...[
          const SizedBox(height: 7),
          Text(line, style: inter(15.5, regular, D.caption, height: 1.35, spacing: -0.1)),
        ],
      ],
    ),
  );

  Widget _welcome(Size size) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          label: appName,
          child: AnimatedBuilder(
            animation: _name,
            builder: (context, _) => CustomPaint(
              size: Size(size.width, 74),
              painter: _NamePainter(_name.value, [for (final l in _looks) l.dot]),
            ),
          ),
        ),
        const SizedBox(height: 6),
        FadeTransition(
          opacity: CurvedAnimation(parent: _name, curve: const Interval(0.6, 1)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 44),
            child: Text(
              tr(
                'All your subscriptions, with what they cost and when they renew.',
                'Tous vos abonnements, avec ce qu’ils coûtent et quand ils se renouvellent.',
              ),
              textAlign: TextAlign.center,
              style: inter(16.5, regular, D.caption, height: 1.4, spacing: -0.1),
            ),
          ),
        ),
      ],
    );
  }

  Widget _byDay(Size size) {
    final cents = _subs.take(_down).fold(0, (sum, s) => sum + s.cents);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          tr('Payments by day', 'Un jour, un paiement'),
          tr('The green thread is what has passed.', 'Le fil vert, c’est ce qui est passé.'),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 10, D.margin, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              BigAmount(
                cents: cents ~/ 100 * 100,
                money: store.money,
                maxWidth: size.width * 0.62,
                duration: const Duration(milliseconds: 420),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 10, bottom: 11),
                child: Text(tr('a month', 'par mois'), style: inter(19, medium, D.caption, spacing: -0.4)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _theme() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(tr('Theme', 'Thème')),
      const SizedBox(height: 20),
      LookPicker(store: store),
    ],
  );

  Widget _currency() => SingleChildScrollView(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(tr('Currency', 'Devise')),
        const SizedBox(height: 18),
        CurrencyWheel(store: store),
        if (store.canRemind) ...[const SizedBox(height: 40), ReminderChooser(store: store)],
      ],
    ),
  );

  Widget _start(Size size) => SingleChildScrollView(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          tr('What do you pay for?', 'Que payez-vous ?'),
          tr(
            'Everything you add stays on this device. There is no account to make.',
            'Ce que vous ajoutez reste sur cet appareil. Il n’y a pas de compte à créer.',
          ),
        ),
        SizedBox(height: size.height * 0.07),
        CustomPaint(size: Size(size.width, 120), painter: _WaitingPainter()),
        SizedBox(height: size.height * 0.05),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin),
          child: Column(
            children: [
              TextAction(
                tr('Find them in a bank statement', 'Les trouver dans un relevé bancaire'),
                icon: Icons.manage_search_rounded,
                onTap: () => leave(IntroExit.find),
              ),
              TextAction(
                tr('Look around first', 'Regarder d’abord'),
                icon: Icons.arrow_forward_rounded,
                onTap: () => leave(IntroExit.look),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _calendar(Size size, double top, double bottom, double page) {
    final slide = page > 2 ? page - 2 : 0.0;
    return Positioned.fill(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Opacity(
            opacity: (math.min(1, page * 1.4) * (1 - slide)).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(-slide * size.width * 0.5, 0),
              child: CustomPaint(
                painter: _FlightPainter(
                  store: store,
                  subs: _subs,
                  looks: _looks,
                  from: _from,
                  flight: _flight,
                  down: _down,
                  top: top,
                  bottom: bottom,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Le mois sur ses fils et, au-dessus, les pièces qui volent vers leur jour.
class _FlightPainter extends CustomPainter {
  _FlightPainter({
    required this.store,
    required this.subs,
    required this.looks,
    required this.from,
    required this.flight,
    required this.down,
    required this.top,
    required this.bottom,
  });

  final AppStore store;
  final List<Subscription> subs;
  final List<CoinLook> looks;
  final List<(Offset, double, double)> from;
  final double Function(int) flight;
  final int down;
  final double top;
  final double bottom;

  @override
  void paint(Canvas canvas, Size size) {
    final today = store.today;
    final month = MonthData(subs.take(down).toList(), today.year, today.month, store.weekStart);
    final high = T.monthHeight(month.grid.rows);
    // Sur un petit écran, le mois rétrécit pour tenir en entier au-dessus du bouton.
    final k = math.min(1.0, (bottom - top) / high);
    final w = size.width / k;
    final y = math.max(top, bottom - high * k);
    canvas.save();
    canvas.translate(0, y);
    canvas.scale(k);
    ThreadPainter(
      months: (_) => month,
      years: (_) => const [],
      position: (today.year * 12 + today.month - 1).toDouble(),
      yearPosition: today.year.toDouble(),
      zoom: 0,
      today: today,
      weekStart: store.weekStart,
      catalog: store.catalog,
      money: store.money,
    ).paint(canvas, Size(w, high));
    canvas.restore();
    for (var i = subs.length - 1; i >= down; i--) {
      if (i >= from.length) continue;
      final (p, r, angle) = from[i];
      final t = Curves.easeInOutCubic.transform(flight(i));
      final to = month.at(w, subs[i].start.day) * k + Offset(0, y);
      // Une courbe : la pièce monte avant de se poser.
      final at = Offset.lerp(p, to, t)! - Offset(0, math.sin(t * math.pi) * 46);
      final past = subs[i].start.isBefore(today);
      paintCoin(
        canvas,
        looks[i],
        at,
        r + (T.coin * k - r) * t + math.sin(t * math.pi) * 5,
        turn: angle * (1 - t),
        opacity: past && t > 0.8 ? 1 - 0.58 * (t - 0.8) / 0.2 : 1,
      );
    }
  }

  @override
  bool shouldRepaint(_FlightPainter old) => true;
}

/// Le nom de l'app : ses lettres montent l'une après l'autre, chacune de la couleur d'une pièce, puis
/// redeviennent encre.
class _NamePainter extends CustomPainter {
  _NamePainter(this.t, this.colors);

  final double t;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final style = inter(58, bold, D.ink, spacing: -2.6);
    var x = (size.width - textWidth(appName, style)) / 2;
    final y = size.height / 2;
    var before = 0.0;
    for (var i = 0; i < appName.length; i++) {
      final upTo = textWidth(appName.substring(0, i + 1), style) + (i + 1 < appName.length ? -2.6 : 0);
      final u = ((t * 1.7 - 0.1 * i) / 0.45).clamp(0.0, 1.0);
      if (u > 0) {
        final e = Curves.easeOutBack.transform(u);
        final ink = ((t * 1.7 - 0.1 * i - 0.45) / 0.4).clamp(0.0, 1.0);
        final color = Color.lerp(colors[(i * 3 + 1) % colors.length], D.ink, ink)!;
        drawText(
          canvas,
          appName[i],
          style.copyWith(color: color.withValues(alpha: u)),
          Offset(x, y + 44 * (1 - e)),
          ax: 0,
        );
      }
      x += upTo - before;
      before = upTo;
    }
  }

  @override
  bool shouldRepaint(_NamePainter old) => true;
}

/// Un fil où trois places attendent.
class _WaitingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2, mid = size.width / 2;
    const r = 46.0;
    void line(double a, double b, Color color) => canvas.drawLine(
      Offset(a, y),
      Offset(b, y),
      Paint()
        ..strokeWidth = 2
        ..color = color,
    );
    line(0, mid - r - 8, D.green);
    line(mid + r + 8, size.width, D.thread);
    for (final (x, small, color) in [
      (mid - r - 62, 5.0, D.green),
      (mid + r + 62, 5.0, D.thread),
      (mid - r - 130, 5.0, D.green),
      (mid + r + 130, 5.0, D.thread),
    ]) {
      canvas.drawCircle(Offset(x, y), small, Paint()..color = color);
    }
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = D.grey;
    const n = 30;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Rect.fromCircle(center: Offset(mid, y), radius: r), i * 2 * math.pi / n, math.pi / n, false, pen);
    }
    paintIcon(canvas, Icons.add_rounded, Offset(mid, y), 34, D.ink);
  }

  @override
  bool shouldRepaint(_WaitingPainter old) => true;
}

/// Où l'on en est : un point par scène, celui du moment plus gros. On y touche pour revenir en arrière.
class _Dots extends StatelessWidget {
  const _Dots({required this.page, required this.onTap});

  final double page;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dots = CustomPaint(size: const Size(92, 44), painter: _DotsPainter(page));
    final now = tr('Step ${page.round() + 1} of $_steps', 'Étape ${page.round() + 1} sur $_steps');
    if (onTap == null) return Semantics(label: now, child: dots);
    return Pressable(label: tr('Back. $now', 'Revenir. $now'), onTap: onTap!, child: dots);
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.page);

  final double page;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < _steps; i++) {
      final near = (1 - (page - i).abs()).clamp(0.0, 1.0);
      final reached = (page - i + 1).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(10 + i * 17.0, size.height / 2),
        3 + 3.6 * near,
        Paint()..color = Color.lerp(D.greyLight, D.green, reached)!,
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => true;
}
