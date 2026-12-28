import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'coin.dart';
import 'design.dart';
import 'l10n.dart';
import 'money.dart';
import 'phone.dart';
import 'pickers.dart';
import 'reminders.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Les devises en pièces posées sur leur tranche : on les fait défiler, celle du milieu se tourne de face.
class CurrencyWheel extends StatefulWidget {
  const CurrencyWheel({super.key, required this.store});

  final AppStore store;

  @override
  State<CurrencyWheel> createState() => _CurrencyWheelState();
}

class _CurrencyWheelState extends State<CurrencyWheel> with SingleTickerProviderStateMixin {
  AppStore get store => widget.store;
  late final _at = AnimationController.unbounded(vsync: this, value: currencies.indexOf(store.currency).toDouble());
  late int _shown = _at.value.round();
  late final _symbols = [for (final code in currencies) _short(Money(code, store.locale).symbol)];

  /// Un signe de plus de trois lettres ne tient pas sur une pièce.
  static String _short(String s) => s.length > 3 ? s.substring(0, 3) : s;

  @override
  void initState() {
    super.initState();
    _at.addListener(() {
      if (_at.value.round() == _shown) return;
      tick();
      setState(() => _shown = _at.value.round());
    });
  }

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  String get _code => currencies[_shown % currencies.length];

  Future<void> _go(int to) async {
    final far = (to - _at.value).abs();
    try {
      await _at
          .animateTo(
            to.toDouble(),
            duration: Duration(milliseconds: (260 + 70 * math.min(8, far)).round()),
            curve: Curves.easeOutCubic,
          )
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (mounted) store.setCurrency(currencies[to % currencies.length]);
  }

  Future<void> _pick() async {
    final code = await pickOne(context, tr('Currency', 'Devise'), [
      for (final c in currencies) (c, '${currencyName(c)} · $c'),
    ], selected: store.currency);
    if (code == null || !mounted) return;
    final n = currencies.length;
    // Le tour le plus court.
    var by = (currencies.indexOf(code) - _shown) % n;
    if (by > n / 2) by -= n;
    _go(_shown + by);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, box) => Semantics(
            container: true,
            label: tr('Currency', 'Devise'),
            value: currencyName(_code),
            increasedValue: currencyName(currencies[(_shown + 1) % currencies.length]),
            decreasedValue: currencyName(currencies[(_shown - 1) % currencies.length]),
            onIncrease: () => _go(_shown + 1),
            onDecrease: () => _go(_shown - 1),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (d) {
                final dx = d.localPosition.dx - box.maxWidth / 2;
                final by = dx.abs() < 66 ? 0 : (1 + ((dx.abs() - 78) / 44).floor().clamp(0, 6)) * dx.sign.toInt();
                if (by != 0) _go(_shown + by);
              },
              onHorizontalDragStart: (_) => _at.stop(),
              onHorizontalDragUpdate: (d) => _at.value -= d.delta.dx / 58,
              onHorizontalDragEnd: (d) => _go((_at.value - (d.primaryVelocity ?? 0) / 900).round()),
              onHorizontalDragCancel: () => _go(_at.value.round()),
              child: CustomPaint(size: Size(box.maxWidth, 140), painter: _WheelPainter(_at, _symbols)),
            ),
          ),
        ),
        const SizedBox(height: 14),
        DottedLink(currencyName(_code), size: 21, weight: semibold, onTap: _pick),
        const SizedBox(height: 4),
        Text(
          tr('Your prices keep their numbers', 'Vos prix gardent leurs chiffres'),
          style: inter(13.5, regular, D.caption),
        ),
      ],
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.at, this.symbols) : super(repaint: at);

  final Animation<double> at;
  final List<String> symbols;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final mid = size.center(Offset.zero);
    final near = at.value.round();
    final reach = (mid.dx / 44).ceil() + 1;
    final order = [for (var i = near - reach; i <= near + reach; i++) i]
      ..sort((a, b) => (b - at.value).abs().compareTo((a - at.value).abs()));
    for (final i in order) {
      final d = i - at.value, far = d.abs(), side = d.sign;
      final t = Curves.easeOut.transform(math.min(1, far));
      final x = mid.dx + side * (102 * t + 44 * math.max(0, far - 1));
      final r = 64 - 17 * t;
      final flat = math.cos(t * 1.12);
      final face = Color.lerp(D.green, D.dark ? const Color(0xFF2C2C30) : const Color(0xFFE4E4E6), t)!;
      final mark = Color.lerp(D.onGreen, D.dark ? const Color(0xFFB9B9BF) : const Color(0xFF6A6A6F), t)!;
      canvas.save();
      canvas.translate(x, mid.dy);
      // L'épaisseur de la pièce, du côté du milieu.
      if (t > 0.02) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(-side * 6 * t, 0), width: 2 * r * flat, height: 2 * r),
          Paint()..color = Color.lerp(face, const Color(0xFF000000), D.dark ? 0.35 : 0.24)!,
        );
      }
      canvas.scale(flat, 1);
      canvas.drawCircle(Offset.zero, r, Paint()..color = face);
      canvas.drawCircle(
        Offset.zero,
        r * 0.9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = mark.withValues(alpha: 0.35),
      );
      final text = symbols[i % symbols.length];
      final style = inter(r * (text.length == 1 ? 0.92 : (text.length == 2 ? 0.7 : 0.48)), bold, mark);
      drawText(canvas, text, style, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_WheelPainter old) => true;
}

/// Clair, comme le téléphone, ou sombre : trois ronds qui montrent le calendrier dans chaque habit.
class LookPicker extends StatelessWidget {
  const LookPicker({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: D.margin - 4),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final (look, name) in [
              (Look.light, tr('Light', 'Clair')),
              (Look.system, tr('System', 'Système')),
              (Look.dark, tr('Dark', 'Sombre')),
            ])
              Builder(
                builder: (context) => Semantics(
                  selected: look == store.look,
                  child: Pressable(
                    onTap: () {
                      tick();
                      ThemeWipe.change(context, rectOf(context)?.center, () => store.setLook(look));
                    },
                    child: Column(
                      children: [
                        Container(
                          width: math.min(98, box.maxWidth / 3 - 6),
                          height: math.min(98, box.maxWidth / 3 - 6),
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: look == store.look ? D.ink : D.ink.withValues(alpha: 0),
                              width: 2,
                            ),
                          ),
                          child: CustomPaint(painter: _LookPainter(look)),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          name,
                          style: inter(
                            13,
                            look == store.look ? semibold : medium,
                            look == store.look ? D.ink : D.caption,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LookPainter extends CustomPainter {
  _LookPainter(this.look);

  final Look look;

  static const _coins = [
    [Color(0xFF2E90FA), Color(0xFF2E90FA)],
    [Color(0xFFE50914), Color(0xFFFC4C02)],
    [Color(0xFF58CC02), Color(0xFFD97757)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.save();
    canvas.clipPath(Path()..addOval(box));
    void draw(bool dark) {
      canvas.drawRect(box, Paint()..color = dark ? const Color(0xFF08080A) : const Color(0xFFFFFFFF));
      final green = Paint()
        ..strokeWidth = 1.6
        ..color = dark ? const Color(0xFF34D399) : const Color(0xFF0A7A55);
      for (var row = 0; row < 3; row++) {
        final y = size.height * (0.24 + 0.27 * row);
        canvas.drawLine(Offset(0, y), Offset(size.width, y), green);
        for (var i = 0; i < 2; i++) {
          final c = Offset(size.width * (0.36 + 0.36 * i - 0.10 * (row == 2 ? 1 : 0) + 0.06 * (row == 0 ? 1 : 0)), y);
          canvas.drawCircle(c, 9.5, Paint()..color = dark ? const Color(0xFF08080A) : const Color(0xFFFFFFFF));
          canvas.drawCircle(c, row == 1 ? 7.6 : 6, Paint()..color = _coins[row][i]);
        }
      }
    }

    draw(look == Look.dark);
    if (look == Look.system) {
      canvas.clipPath(
        Path()
          ..moveTo(size.width * 0.66, 0)
          ..lineTo(size.width, 0)
          ..lineTo(size.width, size.height)
          ..lineTo(size.width * 0.34, size.height)
          ..close(),
      );
      draw(true);
    }
    canvas.restore();
    canvas.drawOval(
      box.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = D.line,
    );
  }

  @override
  bool shouldRepaint(_LookPainter old) => true;
}

/// Les rappels de paiement : l'interrupteur, le fil où l'on glisse la cloche jusqu'au bon jour, et l'heure.
class ReminderChooser extends StatefulWidget {
  const ReminderChooser({super.key, required this.store});

  final AppStore store;

  @override
  State<ReminderChooser> createState() => _ReminderChooserState();
}

class _ReminderChooserState extends State<ReminderChooser> with WidgetsBindingObserver {
  /// Vrai quand le téléphone n'affiche pas les notifications de l'app : les rappels ne peuvent pas arriver.
  bool _blocked = false;

  /// Vrai quand on a voulu activer les rappels et que le téléphone a refusé : à réessayer au retour de ses réglages.
  bool _wanted = false;
  bool _asking = false;

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // De retour des réglages du téléphone : les notifications y ont peut-être été permises.
    _wanted ? _set(true) : _check();
  }

  Future<void> _check() async {
    final blocked = await store.remindersBlocked();
    if (mounted && blocked != _blocked) setState(() => _blocked = blocked);
  }

  Future<void> _set(bool on) async {
    if (_asking) return;
    _asking = true;
    final done = await store.setRemind(on);
    _asking = false;
    if (!mounted) return;
    setState(() {
      _wanted = on && !done;
      _blocked = _wanted;
    });
  }

  Future<void> _time() async {
    final use24h = MediaQuery.alwaysUse24HourFormatOf(context);
    final at = await pickOne(context, tr('At what time?', 'À quelle heure ?'), [
      for (final time in remindTimes) (time, remindTimeLabel(time, use24h: use24h)),
    ], selected: store.remindAt);
    if (at != null) store.setRemindAt(at);
  }

  @override
  Widget build(BuildContext context) {
    final use24h = MediaQuery.alwaysUse24HourFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 0, D.margin - 9, 0),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(tr('Reminders', 'Rappels'), style: inter(21, semibold, D.ink, spacing: -0.6)),
                ),
              ),
              RoundToggle(value: store.remind, onChanged: _set, label: tr('Payment reminders', 'Rappels de paiement')),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin),
          child: store.remind
              ? Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${remindLeadLabel(store.remindDays)}, ${tr('at', 'à')} ',
                      style: inter(14.5, regular, D.caption),
                    ),
                    DottedLink(
                      remindTimeLabel(store.remindAt, use24h: use24h),
                      size: 14.5,
                      weight: medium,
                      onTap: _time,
                    ),
                  ],
                )
              : Text(
                  tr('Get a notification before each payment.', 'Une notification avant chaque paiement.'),
                  style: inter(14.5, regular, D.caption),
                ),
        ),
        const SizedBox(height: 12),
        _LeadThread(
          store: store,
          onPick: (days) {
            if (days != store.remindDays) tick();
            store.setRemindDays(days);
          },
          onDone: () => store.remind ? null : _set(true),
        ),
        if (_blocked)
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 12, D.margin, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    tr(
                      'Notifications are turned off for $appName on this device, so reminders can’t show.',
                      'Les notifications de $appName sont coupées sur cet appareil : les rappels ne peuvent pas s’afficher.',
                    ),
                    style: inter(14, regular, D.red, height: 1.35),
                  ),
                ),
                TextAction(
                  tr('Open the device’s settings', 'Ouvrir les réglages de l’appareil'),
                  onTap: store.openNotificationSettings,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// De sept jours avant au jour même : la cloche glisse sur le fil, la pièce du prochain paiement est au bout.
class _LeadThread extends StatelessWidget {
  const _LeadThread({required this.store, required this.onPick, required this.onDone});

  final AppStore store;
  final ValueChanged<int> onPick;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final next = [
      for (final s in store.subs)
        if (s.paysAfter(store.today)) s,
    ]..sort((a, b) => a.nextFrom(store.today).compareTo(b.nextFrom(store.today)));
    final sub = next.firstOrNull;
    final look = sub == null ? CoinLook.service(store.catalog.byId('netflix')!) : CoinLook.of(sub, store.catalog);
    return LayoutBuilder(
      builder: (context, box) {
        void pick(double x) {
          final slot = ((x - D.margin) / (box.maxWidth - 2 * D.margin) * 8).floor().clamp(0, 7);
          onPick(7 - slot);
        }

        return Semantics(
          container: true,
          label: tr('Days before', 'Jours avant'),
          value: remindLeadLabel(store.remindDays),
          onIncrease: store.remindDays < 7 ? () => onPick(store.remindDays + 1) : null,
          onDecrease: store.remindDays > 0 ? () => onPick(store.remindDays - 1) : null,
          increasedValue: store.remindDays < 7 ? remindLeadLabel(store.remindDays + 1) : null,
          decreasedValue: store.remindDays > 0 ? remindLeadLabel(store.remindDays - 1) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (d) {
              pick(d.localPosition.dx);
              onDone();
            },
            onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
            onHorizontalDragEnd: (_) => onDone(),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: store.remindDays.toDouble()),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              builder: (context, at, _) => TweenAnimationBuilder<double>(
                tween: Tween(end: store.remind ? 1 : 0),
                duration: const Duration(milliseconds: 260),
                builder: (context, on, _) =>
                    CustomPaint(size: Size(box.maxWidth, 54), painter: _LeadPainter(at, on, look)),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LeadPainter extends CustomPainter {
  _LeadPainter(this.at, this.on, this.look);

  final double at;
  final double on;
  final CoinLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final slot = (size.width - 2 * D.margin) / 8;
    double x(double days) => D.margin + slot * (7.5 - days);
    final alpha = 0.45 + 0.55 * on;
    final bell = Offset(x(at), y);
    if (on > 0) {
      canvas.drawLine(
        bell,
        Offset(x(0), y),
        Paint()
          ..strokeWidth = 1.8
          ..color = D.green.withValues(alpha: on),
      );
    }
    for (var d = 1; d <= 7; d++) {
      final away = (at - d).abs();
      if (away < 0.6) continue;
      final p = Offset(x(d.toDouble()), y);
      if (d < at) canvas.drawCircle(p, 11, Paint()..color = D.paper);
      drawText(canvas, '$d', inter(16, medium, D.grey.withValues(alpha: alpha)), p);
    }
    canvas.drawCircle(Offset(x(0), y), 23, Paint()..color = D.paper);
    paintCoin(canvas, look, Offset(x(0), y), 19, opacity: alpha);
    final r = at < 0.9 ? 19 - 6 * (1 - at / 0.9) : 19.0;
    final c = bell + (at < 0.9 ? Offset(13, 12) * (1 - at / 0.9) : Offset.zero);
    canvas.drawCircle(c, r + 2.5, Paint()..color = D.paper);
    canvas.drawCircle(c, r, Paint()..color = Color.lerp(D.paper, D.green, alpha)!);
    paintIcon(canvas, Icons.notifications_none_rounded, c, r * 1.12, D.onGreen);
  }

  @override
  bool shouldRepaint(_LeadPainter old) => true;
}
