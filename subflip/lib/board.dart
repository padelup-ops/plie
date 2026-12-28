import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'cards.dart';
import 'catalog.dart';
import 'design.dart';
import 'edit_sheet.dart';
import 'l10n.dart';
import 'model.dart';
import 'rolling_amount.dart';
import 'sticker.dart';
import 'store.dart';
import 'tile.dart';
import 'widgets.dart';

/// Les couleurs de la planche, relevées sur la seconde vidéo du concept.
const _back = Color(0xFFE6E1D6);
const _tray = Color(0xFFD9D2C4);
const _panel = Color(0xFFFCFBF9);
const _well = Color(0xFFEFEBE3);
const _soft = Color(0xFF5D5853);

Future<void> openBoard(BuildContext context, AppStore store) {
  final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: Duration(milliseconds: still ? 0 : 320),
      reverseTransitionDuration: Duration(milliseconds: still ? 0 : 240),
      pageBuilder: (_, _, _) => BoardScreen(store: store),
      transitionsBuilder: (_, animation, _, child) {
        final t = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: t,
          child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(t), child: child),
        );
      },
    ),
  );
}

/// La planche : les abonnements en autocollants. On pose le couteau sur l'un d'eux et on lâche : il est coupé,
/// et l'app ne le compte plus. L'app ne résilie rien elle-même chez le service, et le dit à chaque coupe.
class BoardScreen extends StatefulWidget {
  const BoardScreen({super.key, required this.store});

  final AppStore store;

  @override
  State<BoardScreen> createState() => BoardScreenState();
}

/// Un autocollant posé sur la planche ; sa place est dans le repère de ce qui défile.
class _Sticker {
  _Sticker(this.sub, this.art, this.at, this.scale, this.tilt) : target = at, targetScale = scale;

  Subscription sub;
  StickerArt art;
  Offset at;
  Offset target;
  double scale;
  double targetScale;
  final double tilt;

  /// De 0 à 1 : il apparaît en grandissant.
  double born = 0;
  Offset look = Offset.zero;
}

/// Un autocollant coupé, pendant que ses deux moitiés tombent ; sa place est dans le repère de l'écran.
class _Fallen {
  _Fallen(this.art, this.at, this.scale, this.tilt);

  final StickerArt art;
  final Offset at;
  final double scale;
  final double tilt;
  double t = 0;
}

/// L'angle du couteau : au repos, tenu par le manche, et quand il tranche.
const _restAngle = -8 * math.pi / 180;
const _heldAngle = 34 * math.pi / 180;
const _sliceAngle = -22 * math.pi / 180;
const _sliceSeconds = 0.17;
const _fallSeconds = 1.15;
const _knifeRoom = 58.0;

class BoardScreenState extends State<BoardScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier<int>(0);
  final _scroll = ScrollController();
  final _root = GlobalKey();
  final _trayKey = GlobalKey();
  final _pill = GlobalKey();
  final List<_Sticker> _stickers = [];
  final List<_Fallen> _fallen = [];

  bool _yearly = false;

  /// La carte choisie ; null pour toutes.
  PayCard? _card;
  Rect? _menu;
  bool _still = false;

  Duration _last = Duration.zero;
  Size _box = Size.zero;
  double _content = 0;
  int _laid = -1;

  // Le couteau : sa place est dans le repère de l'écran.
  Offset? _knife;
  double _angle = _restAngle;
  double _lift = 0;
  Offset? _finger;
  String? _aimed;
  double _slice = -1;
  Offset _sliceFrom = Offset.zero;
  _Sticker? _slicing;
  double _wince = 0;
  double _blink = 0;
  Timer? _blinkTimer;

  // Après une coupe : de quoi l'annuler, et le rappel qu'il reste à résilier chez le service.
  Subscription? _justCut;
  int _cutFrom = 0;
  Timer? _noticeTimer;

  AppStore get store => widget.store;

  /// Pour les tests : où est le manche du couteau, et où viser un abonnement, dans le repère de l'écran.
  Offset get knifeHandle => _knife! + _turn(Knife.handle, _angle);
  Offset aimAt(String id) {
    final s = _stickers.firstWhere((s) => s.sub.id == id);
    return _onScreen(s.at) - _turn(Knife.blade, _heldAngle) + _turn(Knife.handle, _heldAngle);
  }

  @override
  void initState() {
    super.initState();
    // Une planche sans rien de mensuel s'ouvre sur l'annuel.
    _yearly = store.subs.isNotEmpty && store.subs.every((s) => s.unit == CycleUnit.year);
    store.addListener(_changed);
    _scroll.addListener(_wake);
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 3400), (_) {
      if (_still || !mounted) return;
      _blink = 0.001;
      _wake();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _noticeTimer?.cancel();
    store.removeListener(_changed);
    _ticker.dispose();
    _frame.dispose();
    _scroll.dispose();
    for (final s in _stickers) {
      s.art.dispose();
    }
    for (final f in _fallen) {
      f.art.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (_card != null && !store.cards.contains(_card)) _card = null;
    setState(() => _laid = -1);
  }

  // ---- Ce que la planche montre ----

  bool _kind(Subscription s) => (s.unit == CycleUnit.year) == _yearly;

  List<Subscription> get _shown => [
    for (final s in store.subs)
      if (_kind(s) && (_card == null || s.card == _card)) s,
  ];

  /// Le total : par mois en moyenne (identique au prix pour un abonnement mensuel), ou par an.
  int _total(PayCard? card) {
    final sum = store.subs
        .where((s) => _kind(s) && (card == null || s.card == card))
        .fold(0.0, (sum, s) => sum + s.centsPerMonth * (_yearly ? 12 : 1));
    return sum.round();
  }

  String _price(Subscription s) {
    final text = store.money.format(s.cents);
    return switch ((s.unit, s.every)) {
      (CycleUnit.month, 1) || (CycleUnit.year, 1) => text,
      (CycleUnit.week, 1) => tr('$text/wk', '$text/sem.'),
      (CycleUnit.week, final n) => tr('$text/$n wk', '$text/$n sem.'),
      (CycleUnit.month, final n) => tr('$text/$n mo', '$text/$n mois'),
      (CycleUnit.year, final n) => tr('$text/$n yr', '$text/$n ans'),
    };
  }

  StickerArt _art(Subscription s) {
    final next = s.nextFrom(store.today);
    return StickerArt(
      service: store.catalog.of(s),
      name: s.name,
      price: _price(s),
      month: monthShort(next.month).replaceAll('.', '').toUpperCase(),
      dayOfMonth: next.day,
      soon: next.difference(store.today).inDays <= 3,
      card: _card == null ? s.card?.brand : null,
    );
  }

  static const _tilts = [-3.5, 2.5, 3.0, -2.5, 2.0, -3.0];

  /// Range les autocollants : deux par rang quand ils sont peu nombreux, trois ensuite, un peu décalés comme
  /// posés à la main. Ceux qui restent glissent vers leur nouvelle place.
  void _layout(Size box) {
    final stamp = Object.hash(store.revision, _yearly, _card, box, L.fr);
    if (stamp == _laid) return;
    final fresh = _laid == -1 && _stickers.isEmpty;
    _laid = stamp;
    _box = box;
    final subs = _shown;
    final n = subs.length;
    final columns = n <= 1 ? 1 : (n <= 4 ? 2 : 3);
    final rows = (n / columns).ceil();
    final cell = (box.width - 12) / columns;
    final wish = n <= 2 ? 1.4 : (n <= 4 ? 1.18 : 0.96);
    final scale = math.min(wish, cell / (StickerArt.bounds.width + 2));
    final need = (StickerArt.bounds.height + 14) * scale;
    final room = box.height - _knifeRoom - 10;
    // S'il y a de la place, les rangs se répartissent ; sinon la planche défile.
    final pitch = rows == 0 ? 0.0 : math.max(need, math.min(room / rows, need * 1.25));
    final top = _knifeRoom + math.max(0.0, (room - pitch * rows) / 2);
    // Le mot d'aide, en bas, ne cache pas le dernier rang.
    _content = math.max(box.height, top + pitch * rows + (store.cuts.isEmpty ? 42 : 10));
    final old = {for (final s in _stickers) s.sub.id: s};
    final next = <_Sticker>[];
    for (var i = 0; i < n; i++) {
      final row = i ~/ columns, col = i % columns;
      final inRow = row == rows - 1 ? n - row * columns : columns;
      final shift = (columns - inRow) * cell / 2;
      final slack = pitch - need;
      final at = Offset(
        6 + shift + cell * (col + 0.5) + (columns == 2 ? (i.isEven ? -3 : 3) : 0),
        top +
            pitch * (row + 0.5) -
            StickerArt.bounds.center.dy * scale +
            (col.isOdd ? 1 : -1) * math.min(9, 4 + slack / 2),
      );
      final kept = old.remove(subs[i].id);
      if (kept != null) {
        kept.art.dispose();
        kept
          ..sub = subs[i]
          ..art = _art(subs[i])
          ..target = at
          ..targetScale = scale;
        next.add(kept);
      } else {
        next.add(_Sticker(subs[i], _art(subs[i]), at, scale, _tilts[i % _tilts.length] * math.pi / 180));
        next.last.born = fresh ? 1 : 0;
      }
    }
    for (final gone in old.values) {
      if (gone != _slicing) gone.art.dispose();
    }
    _stickers
      ..clear()
      ..addAll(next);
    if (_still) {
      for (final s in _stickers) {
        s
          ..at = s.target
          ..scale = s.targetScale
          ..born = 1;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _wake();
    });
  }

  // ---- Les repères ----

  Rect _rectOf(GlobalKey key) {
    final box = key.currentContext!.findRenderObject()! as RenderBox;
    final root = _root.currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero, ancestor: root) & box.size;
  }

  Rect get _trayRect => _trayKey.currentContext == null ? Rect.zero : _rectOf(_trayKey);

  Offset _onScreen(Offset content) {
    return _trayRect.topLeft + content - Offset(0, _scroll.hasClients ? _scroll.offset : 0);
  }

  Offset get _home => _trayRect.topCenter + const Offset(0, 32);

  static Offset _turn(Offset p, double a) =>
      Offset(p.dx * math.cos(a) - p.dy * math.sin(a), p.dx * math.sin(a) + p.dy * math.cos(a));

  // ---- Le mouvement ----

  void _wake() {
    if (!mounted || _ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final dt = math.min(0.04, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    if (dt <= 0 || _trayKey.currentContext == null) return;
    var moving = false;
    double near(double rate) => 1 - math.exp(-rate * dt);

    // Les autocollants glissent vers leur place.
    for (final s in _stickers) {
      if (_fallen.isEmpty || _fallen.last.t > 0.45) {
        if ((s.target - s.at).distance > 0.2 || (s.targetScale - s.scale).abs() > 0.002) {
          s.at = Offset.lerp(s.at, s.target, near(11))!;
          s.scale += (s.targetScale - s.scale) * near(11);
          moving = true;
        }
      } else {
        moving = true;
      }
      if (s.born < 1) {
        s.born = math.min(1, s.born + dt / 0.32);
        moving = true;
      }
    }

    // Le couteau.
    _knife ??= _home;
    final finger = _finger;
    if (_slice >= 0) {
      moving = true;
      _slice += dt / _sliceSeconds;
      final s = _slicing!;
      final to = _sliceTo(s);
      _knife = Offset.lerp(_sliceFrom, to, Curves.easeInOut.transform(_slice.clamp(0.0, 1.0)));
      _angle = _sliceAngle;
      if (_slice >= 1) _finishCut(s);
    } else {
      final hold = _fallen.isNotEmpty && _fallen.last.t < 0.5;
      if (!hold || finger != null) {
        final wantAngle = finger == null ? _restAngle : _heldAngle;
        final want = finger == null ? _home : finger - _turn(Knife.handle, _angle);
        final rate = finger == null ? 9.0 : 30.0;
        if ((want - _knife!).distance > 0.3 || (wantAngle - _angle).abs() > 0.004) {
          _knife = Offset.lerp(_knife, want, near(rate));
          _angle += (wantAngle - _angle) * near(16);
          moving = true;
        }
      }
      final wantLift = finger == null ? 0.0 : 1.0;
      if ((wantLift - _lift).abs() > 0.01) {
        _lift += (wantLift - _lift) * near(14);
        moving = true;
      }
      if (finger != null) {
        _follow(dt);
        _aim();
      }
      if (_aimed != null || finger != null) moving = true;
    }

    // Les moitiés tombent.
    for (final f in _fallen) {
      f.t += dt;
    }
    _fallen.removeWhere((f) {
      if (f.t < _fallSeconds) return false;
      f.art.dispose();
      return true;
    });
    if (_fallen.isNotEmpty) moving = true;

    // Les visages.
    if (_wince > 0) {
      _wince -= dt;
      moving = true;
    }
    if (_blink > 0) {
      _blink += dt / 0.2;
      if (_blink >= 1) _blink = 0;
      moving = true;
    }
    for (final s in _stickers) {
      final to = _knife! + _turn(Knife.blade, _angle) - _onScreen(s.at);
      final look = to.distance < 1 ? Offset.zero : to / math.max(60, to.distance);
      if ((look - s.look).distance > 0.01) {
        s.look = Offset.lerp(s.look, look, near(18))!;
        moving = true;
      }
    }
    _frame.value++;
    if (!moving) _ticker.stop();
  }

  /// Près du bas de la planche (ou au-dessus d'elle), le couteau tenu la fait défiler.
  void _follow(double dt) {
    if (!_scroll.hasClients) return;
    final y = _finger!.dy, tray = _trayRect;
    final speed = y > tray.bottom - 34 ? 320.0 : (y < tray.top ? -320.0 : 0.0);
    final to = (_scroll.offset + speed * dt).clamp(0.0, _scroll.position.maxScrollExtent);
    if (to != _scroll.offset) _scroll.jumpTo(to);
  }

  /// L'abonnement sous la lame, tant qu'on tient le couteau.
  void _aim() {
    final blade = _knife! + _turn(Knife.blade, _angle);
    String? found;
    if (_trayRect.contains(blade)) {
      for (final s in _stickers.reversed) {
        final p = _turn((blade - _onScreen(s.at)) / s.scale, -s.tilt);
        if (StickerArt.bounds.deflate(8).contains(p)) {
          found = s.sub.id;
          break;
        }
      }
    }
    if (found != _aimed) {
      _aimed = found;
      if (found != null) HapticFeedback.selectionClick();
    }
  }

  void _grab(Offset at) {
    if (_slice >= 0) return;
    _finger = at;
    _closeMenu();
    _wake();
  }

  void _move(Offset at) {
    if (_finger == null) return;
    _finger = at;
    _wake();
  }

  void _drop() {
    if (_finger == null) return;
    _finger = null;
    final id = _aimed;
    _aimed = null;
    if (id != null) cut(id);
    _wake();
  }

  void _letGo() {
    _finger = null;
    _aimed = null;
    _wake();
  }

  Offset _sliceTo(_Sticker s) => _onScreen(s.at) + const Offset(-52, 17);

  /// Tranche un abonnement : le couteau passe en travers, les deux moitiés tombent.
  void cut(String id) {
    if (_slice >= 0) return;
    final s = _stickers.where((s) => s.sub.id == id).firstOrNull;
    if (s == null) return;
    if (_still) {
      _slicing = s;
      _finishCut(s);
      return;
    }
    _slicing = s;
    _slice = 0;
    _sliceFrom = _onScreen(s.at) + const Offset(62, -30);
    _wake();
  }

  void _finishCut(_Sticker s) {
    HapticFeedback.mediumImpact();
    _slice = -1;
    if (!_still) {
      _fallen.add(_Fallen(s.art, _onScreen(s.at), s.scale, s.tilt));
      _wince = 0.55;
    }
    _cutFrom = store.subs.indexWhere((x) => x.id == s.sub.id);
    _justCut = s.sub;
    // La planche se réorganise ; l'autocollant coupé garde son dessin tant que ses moitiés tombent.
    store.cut(s.sub.id);
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 9), () {
      if (mounted) setState(() => _justCut = null);
    });
    final name = s.sub.name;
    SemanticsService.sendAnnouncement(View.of(context), tr('$name cut', '$name coupé'), TextDirection.ltr);
  }

  void _undo() {
    final sub = _justCut;
    if (sub == null) return;
    _noticeTimer?.cancel();
    _justCut = null;
    store.restore(sub.id, at: _cutFrom);
  }

  void _closeMenu() {
    if (_menu != null) setState(() => _menu = null);
  }

  // ---- L'écran ----

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = math.min(media.size.width, D.maxContentW);
    final bottom = math.max(media.padding.bottom, 14.0);
    return Material(
      color: _back,
      child: Stack(
        key: _root,
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: width,
                child: Padding(
                  padding: EdgeInsets.only(top: media.padding.top, bottom: bottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _bar(),
                      Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 14), child: _header(width - 32)),
                      Expanded(
                        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _board()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _OverPainter(this))),
          ),
          _knifeGrip(),
          if (_justCut != null)
            Positioned(
              left: (media.size.width - width) / 2 + 26,
              right: (media.size.width - width) / 2 + 26,
              bottom: bottom + 10,
              // Il arrive une fois les moitiés tombées, pour ne pas les cacher.
              child: TweenAnimationBuilder(
                key: ValueKey(_justCut!.id),
                tween: Tween(begin: _still ? 1.0 : 0.0, end: 1.0),
                duration: const Duration(milliseconds: 950),
                curve: const Interval(0.65, 1, curve: Curves.easeOutCubic),
                builder: (context, t, child) => Opacity(
                  opacity: t,
                  child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child),
                ),
                child: _Notice(name: _justCut!.name, onUndo: _undo),
              ),
            ),
          if (_menu != null) ..._cardMenu(_menu!, width),
        ],
      ),
    );
  }

  Widget _bar() {
    return SizedBox(
      height: D.barH,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 9,
            child: BarButton(
              Glyph.calendar,
              label: tr('Back to the calendar', 'Revenir au calendrier'),
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            right: 9,
            child: BarButton(
              Glyph.plus,
              label: tr('Add a subscription', 'Ajouter un abonnement'),
              onTap: () => openEditor(context, store),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(double width) {
    final month = monthInSentence(store.today.month);
    final of = RegExp('^[aeiouyé]').hasMatch(month) || month == 'août' ? 'd’' : 'de ';
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 17, 18, 15),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [BoxShadow(color: Color(0x1F6B5A3C), blurRadius: 18, offset: Offset(0, 7))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Semantics(
                      header: true,
                      child: Text(
                        tr('$month subscriptions', 'Abonnements $of$month'),
                        maxLines: 2,
                        style: inter(16, bold, D.ink, spacing: -0.4, height: 1.15),
                      ),
                    ),
                    const SizedBox(height: 7),
                    _savings(),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  RollingAmount(
                    text: store.money.format(_total(_card)),
                    style: inter(31, bold, D.ink, spacing: -0.8),
                    maxWidth: width * 0.44,
                  ),
                  Text(_yearly ? tr('a year', 'par an') : tr('a month', 'par mois'), style: inter(14, medium, _soft)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _KindSwitch(yearly: _yearly, onChanged: (yearly) => setState(() => _yearly = yearly)),
              if (store.cards.isNotEmpty) _cardPill(),
            ],
          ),
        ],
      ),
    );
  }

  /// « 4 coupés · 579,27 € de moins/an » : ouvre la liste de ce qui a été coupé.
  Widget _savings() {
    final n = store.cuts.length;
    if (n == 0) {
      return Text(tr('Nothing cut yet', 'Rien de coupé pour l’instant'), style: inter(13, medium, D.grey));
    }
    return Pressable(
      onTap: () => showSheet<void>(context, (_) => CutsSheet(store: store)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1.5, right: 5),
            child: GlyphIcon(Glyph.check, size: 13, color: D.ink, stroke: 2.6),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: tr('$n cut · ', n > 1 ? '$n coupés · ' : '1 coupé · ')),
                  TextSpan(
                    // Des espaces insécables : si la place manque, tout passe à la ligne, jamais le dernier mot seul.
                    text: tr(
                      '${store.money.format(store.savedPerYear)} less a year',
                      '${store.money.format(store.savedPerYear)} de moins/an',
                    ).replaceAll(' ', '\u00A0'),
                    style: inter(13, bold, D.ink, spacing: -0.2),
                  ),
                ],
              ),
              maxLines: 2,
              style: inter(13, medium, _soft, spacing: -0.2, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardPill() {
    final card = _card;
    return Pressable(
      key: _pill,
      label: tr('Card', 'Carte'),
      onTap: () => setState(() => _menu = _menu == null ? _rectOf(_pill) : null),
      child: Container(
        height: 34,
        padding: const EdgeInsets.fromLTRB(9, 0, 9, 0),
        decoration: BoxDecoration(
          color: _well,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0x12000000)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CardMark(card?.brand, width: 23),
            const SizedBox(width: 7),
            Text(card?.short ?? tr('All cards', 'Toutes'), style: inter(14, semibold, D.ink)),
            const SizedBox(width: 4),
            AnimatedRotation(
              turns: _menu == null ? 0 : 0.5,
              duration: const Duration(milliseconds: 160),
              child: const GlyphIcon(Glyph.down, size: 15, color: D.ink, stroke: 2.4),
            ),
          ],
        ),
      ),
    );
  }

  /// Le choix de la carte, ouvert sous sa pastille, avec ce que chacune paie.
  List<Widget> _cardMenu(Rect pill, double width) {
    final screen = MediaQuery.sizeOf(context).width;
    Widget row(PayCard? card) {
      final selected = card == _card;
      return Semantics(
        selected: selected,
        child: Pressable(
          onTap: () => setState(() {
            _card = card;
            _menu = null;
          }),
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                CardMark(card?.brand, width: 25),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    card?.full ?? tr('All cards', 'Toutes les cartes'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(14.5, semibold, D.ink),
                  ),
                ),
                Text(store.money.format(_total(card)), style: inter(14, medium, _soft, tabular: true)),
                SizedBox(
                  width: 24,
                  child: selected
                      ? const Align(
                          alignment: Alignment.centerRight,
                          child: GlyphIcon(Glyph.check, size: 15, color: D.ink, stroke: 2.6),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return [
      Positioned.fill(
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _closeMenu, child: const SizedBox.expand()),
      ),
      Positioned(
        top: pill.bottom + 8,
        right: screen - pill.right - 4,
        width: math.min(270, width - 40),
        child: TweenAnimationBuilder(
          tween: Tween(begin: _still ? 1.0 : 0.0, end: 1.0),
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.scale(scale: 0.92 + 0.08 * t, alignment: Alignment.topRight, child: child),
          ),
          child: Container(
            constraints: const BoxConstraints(maxHeight: 330),
            padding: const EdgeInsets.fromLTRB(14, 6, 12, 6),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [BoxShadow(color: Color(0x33594A33), blurRadius: 28, offset: Offset(0, 12))],
            ),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [for (final c in store.cards) row(c), row(null)]),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _board() {
    return LayoutBuilder(
      builder: (context, box) {
        _layout(box.biggest);
        return ClipRRect(
          key: _trayKey,
          borderRadius: BorderRadius.circular(26),
          child: CustomPaint(
            painter: const _TrayPainter(),
            child: Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    controller: _scroll,
                    physics: _content > _box.height + 1 ? null : const NeverScrollableScrollPhysics(),
                    child: SizedBox(
                      height: _content,
                      child: Stack(
                        children: [
                          Positioned.fill(child: CustomPaint(painter: _StickersPainter(this))),
                          for (final s in _stickers) _touch(s),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_stickers.isEmpty) _nothing(),
                if (_stickers.isNotEmpty && store.cuts.isEmpty)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00D9D2C4), Color(0xF2D9D2C4)],
                            stops: [0, 0.45],
                          ),
                        ),
                        child: Text(
                          tr('Drop the knife on one to cut it', 'Un coup de couteau, un abonnement en moins'),
                          textAlign: TextAlign.center,
                          style: inter(13, medium, const Color(0xFF7B7264)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _nothing() {
    final all = store.subs.where(_kind).isEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 40, 36, 0),
        child: Text(
          !all
              ? tr('Nothing on this card.', 'Rien sur cette carte.')
              : _yearly
              ? tr('No yearly subscription.', 'Aucun abonnement annuel.')
              : tr('No monthly subscription.', 'Aucun abonnement mensuel.'),
          textAlign: TextAlign.center,
          style: inter(15, medium, const Color(0xFF7B7264)),
        ),
      ),
    );
  }

  /// La zone à toucher d'un autocollant : l'ouvre pour le modifier ; VoiceOver et TalkBack peuvent aussi le couper.
  Widget _touch(_Sticker s) {
    final at = s.target + StickerArt.bounds.topLeft * s.targetScale;
    final size = StickerArt.bounds.size * s.targetScale;
    return Positioned(
      key: ValueKey('sticker-${s.sub.id}'),
      left: at.dx,
      top: at.dy,
      width: size.width,
      height: size.height,
      child: Semantics(
        button: true,
        label: '${s.sub.name}, ${_price(s.sub)}, ${dayInSentence(s.sub.nextFrom(store.today))}',
        customSemanticsActions: {CustomSemanticsAction(label: tr('Cut', 'Couper')): () => cut(s.sub.id)},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => openEditor(context, store, existing: s.sub),
        ),
      ),
    );
  }

  /// La prise du couteau : elle suit son dessin.
  Widget _knifeGrip() {
    return Positioned.fill(
      child: ValueListenableBuilder(
        valueListenable: _frame,
        builder: (context, _, child) {
          final at = _knife;
          return Stack(
            children: [
              if (at != null && _stickers.isNotEmpty)
                Positioned(left: at.dx - 56, top: at.dy - 28, width: 112, height: 56, child: child!),
            ],
          );
        },
        child: Semantics(
          label: tr('Knife', 'Couteau'),
          hint: tr('Drop it on a subscription to cut it', 'Lâchez-le sur un abonnement pour le couper'),
          // Un geste repris par le téléphone (appel, balayage du système) finit comme un geste normal : il est
          // vu ici d'abord, pour que le couteau soit reposé et non lâché sur un abonnement.
          child: Listener(
            onPointerCancel: (_) => _letGo(),
            child: GestureDetector(
              key: const ValueKey('knife'),
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onPanStart: (d) => _grab(_local(d.globalPosition)),
              onPanUpdate: (d) => _move(_local(d.globalPosition)),
              onPanEnd: (_) => _drop(),
              onPanCancel: _letGo,
            ),
          ),
        ),
      ),
    );
  }

  Offset _local(Offset global) => (_root.currentContext!.findRenderObject()! as RenderBox).globalToLocal(global);
}

/// Le fond creusé de la planche.
class _TrayPainter extends CustomPainter {
  const _TrayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(26));
    canvas.drawRRect(shape, Paint()..color = _tray);
    // L'ombre intérieure : un cadre flou, plus marqué en haut.
    final frame = Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(40)),
      Path()..addRRect(shape.shift(const Offset(0, 3))),
    );
    canvas.drawPath(
      frame,
      Paint()
        ..color = const Color(0x38736344)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  @override
  bool shouldRepaint(_TrayPainter old) => false;
}

class _StickersPainter extends CustomPainter {
  _StickersPainter(this.state) : super(repaint: state._frame);

  final BoardScreenState state;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in state._stickers) {
      final aimed = state._aimed == s.sub.id || (state._slice >= 0 && state._slicing == s);
      final shake = aimed ? math.sin(state._frame.value * 0.9) * 1.1 : 0.0;
      final grow = Curves.easeOutBack.transform(s.born);
      if (grow <= 0) continue;
      canvas.save();
      canvas.translate(s.at.dx + shake, s.at.dy);
      canvas.rotate(s.tilt);
      canvas.scale(s.scale * grow);
      s.art.paint(
        canvas,
        mood: aimed ? Mood.scared : (state._wince > 0 ? Mood.wince : Mood.calm),
        look: s.look,
        blink: math.sin(state._blink * math.pi),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_StickersPainter old) => true;
}

/// Par-dessus tout l'écran : les moitiés qui tombent, puis le couteau.
class _OverPainter extends CustomPainter {
  _OverPainter(this.state) : super(repaint: state._frame);

  final BoardScreenState state;

  @override
  void paint(Canvas canvas, Size size) {
    for (final f in state._fallen) {
      for (final upper in const [false, true]) {
        final t = f.t;
        final side = upper ? 1.0 : -1.0;
        // Le bas part d'abord ; le haut hésite, puis bascule par-dessus.
        final late = upper ? math.max(0.0, t - 0.09) : t;
        final fall = Offset(side * -26 * late, 0.5 * 1900 * late * late - (upper ? 40 * late : 0));
        canvas.save();
        canvas.translate(f.at.dx + fall.dx, f.at.dy + fall.dy);
        canvas.rotate(f.tilt + side * -1.25 * late);
        canvas.scale(f.scale);
        // La coupe suit la lame, dans le repère de l'autocollant.
        canvas.save();
        canvas.rotate(_sliceAngle - f.tilt);
        canvas.clipRect(upper ? const Rect.fromLTRB(-200, -200, 200, 0) : const Rect.fromLTRB(-200, 0, 200, 200));
        canvas.rotate(f.tilt - _sliceAngle);
        f.art.paint(canvas, mood: Mood.scared);
        canvas.restore();
        canvas.restore();
      }
    }
    final knife = state._knife;
    if (knife == null || (state._stickers.isEmpty && state._fallen.isEmpty)) return;
    canvas.save();
    canvas.translate(knife.dx, knife.dy);
    canvas.rotate(state._angle);
    canvas.scale(1 + 0.06 * state._lift);
    Knife.paint(canvas, lift: state._lift);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OverPainter old) => true;
}

/// Mensuel ou annuel.
class _KindSwitch extends StatelessWidget {
  const _KindSwitch({required this.yearly, required this.onChanged});

  final bool yearly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget side(String text, bool value) {
      final selected = value == yearly;
      return Semantics(
        selected: selected,
        child: Pressable(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            height: 28,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              color: selected ? D.paper : const Color(0x00FFFFFF),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: selected ? const Color(0x24594A33) : const Color(0x00594A33),
                  blurRadius: 4,
                  offset: const Offset(0, 1.5),
                ),
              ],
            ),
            child: Text(text, style: inter(13.5, semibold, selected ? D.ink : _soft)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: _well,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0x12000000)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [side(tr('Monthly', 'Mensuel'), false), side(tr('Annual', 'Annuel'), true)],
      ),
    );
  }
}

/// Après une coupe : ce qu'il reste à faire chez le service, et de quoi revenir en arrière.
class _Notice extends StatelessWidget {
  const _Notice({required this.name, required this.onUndo});

  final String name;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 16),
      decoration: BoxDecoration(
        color: D.ink,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 8))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                tr(
                  '$name is off your calendar. Remember to cancel it with them too.',
                  '$name ne compte plus. Pensez à le résilier aussi chez eux.',
                ),
                style: inter(13.5, medium, D.paper, height: 1.3),
              ),
            ),
          ),
          Pressable(
            onTap: onUndo,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              child: Text(tr('Undo', 'Annuler'), style: inter(14, bold, const Color(0xFFFFC65C))),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ce qui a été coupé : ce que cela fait en moins, et de quoi remettre un abonnement.
class CutsSheet extends StatelessWidget {
  const CutsSheet({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final cuts = store.cuts.reversed.toList();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(tr('Cut subscriptions', 'Abonnements coupés')),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.paddingOf(context).bottom + 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr(
                        'Subflip no longer counts them. It can’t cancel for you: check that each one is cancelled with the service.',
                        'Subflip ne les compte plus. L’app ne peut pas résilier à votre place : vérifiez que chacun l’est bien auprès du service.',
                      ),
                      style: inter(14, regular, D.caption, height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    if (cuts.isEmpty) Text(tr('Nothing cut.', 'Rien de coupé.'), style: inter(15, medium, D.grey)),
                    for (final sub in cuts) _row(context, sub),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _row(BuildContext context, Subscription sub) {
    final Service service = store.catalog.of(sub);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          ServiceTile(service, size: 38),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(sub.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(15.5, semibold, D.ink)),
                const SizedBox(height: 3),
                Text(
                  tr(
                    '${store.money.format((sub.centsPerMonth * 12).round())} less a year',
                    '${store.money.format((sub.centsPerMonth * 12).round())} de moins par an',
                  ),
                  style: inter(13, regular, D.caption),
                ),
              ],
            ),
          ),
          Pressable(
            onTap: () => bringBack(context, store, sub),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(color: D.pill, borderRadius: BorderRadius.circular(18)),
              child: Text(tr('Bring back', 'Remettre'), style: inter(13.5, semibold, D.pillText)),
            ),
          ),
        ],
      ),
    );
  }
}
