import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'calendar_page.dart';
import 'calendar_pad.dart';
import 'catalog.dart';
import 'design.dart';
import 'l10n.dart';
import 'model.dart';
import 'pro.dart';
import 'rolling_amount.dart';
import 'store.dart';
import 'tile.dart';
import 'widgets.dart';

/// La présentation du premier lancement : quatre scènes qui montrent ce que fait l'app, avec son propre
/// calendrier. Les apps tournent autour du calendrier, se posent sur leur jour, la page tourne, un rappel
/// arrive ; puis l'écran de l'app apparaît.
class Intro extends StatefulWidget {
  const Intro({super.key, required this.catalog, required this.locale, required this.today, required this.onDone});

  final Catalog catalog;
  final Locale locale;
  final DateTime today;

  /// Appelé quand la présentation est finie ou passée, une fois qu'elle s'est effacée.
  final VoidCallback onDone;

  @override
  State<Intro> createState() => IntroState();
}

/// Les services qui tournent : ceux de l'exemple (ils se poseront sur le calendrier) et quelques autres.
const _landing = ['notion', 'googleone', 'spotify', 'figma', 'dropbox', 'netflix'];
const _others = ['youtube', 'disneyplus', 'applemusic', 'icloud'];

/// L'inclinaison des tuiles posées sur la page, dans l'ordre des jours (comme calendar_page.dart).
const _tilts = [-6.0, 5.0, -7.0, 6.0, -5.0, 6.0];

const _steps = 4;
const _orbitTile = 40.0;

class IntroState extends State<Intro> with TickerProviderStateMixin {
  /// Un calendrier d'exemple, rien qu'à la présentation : il ne lit ni n'écrit rien sur le téléphone.
  late final AppStore _demo = AppStore(
    catalog: widget.catalog,
    locale: widget.locale,
    pro: Pro(owned: true),
    clock: () => widget.today,
  );
  final _pad = GlobalKey<CalendarPadState>();
  late final AnimationController _orbit = AnimationController(vsync: this, duration: const Duration(seconds: 28));
  late final AnimationController _land = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final AnimationController _nudge = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final AnimationController _text = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  late final AnimationController _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late DateTime _shown = day(widget.today.year, widget.today.month, 1);
  int _step = 0;
  bool _still = false;
  bool _leaving = false;

  int get step => _step;

  @override
  void initState() {
    super.initState();
    _land.addStatusListener((status) {
      // Les tuiles sont arrivées : le calendrier les montre lui-même, avec leur pastille.
      if (status == AnimationStatus.completed && !_demo.hasExamples) setState(_demo.addExamples);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Animations réduites dans les réglages du téléphone : rien ne tourne, les scènes se suivent sans mouvement.
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _orbit.stop();
    } else if (!_orbit.isAnimating && _step == 0) {
      _orbit.repeat();
    }
  }

  @override
  void dispose() {
    _orbit.dispose();
    _land.dispose();
    _nudge.dispose();
    _text.dispose();
    _exit.dispose();
    _demo.dispose();
    super.dispose();
  }

  Future<void> _run(AnimationController controller) async {
    if (_still) {
      controller.value = 1;
    } else {
      await controller.forward(from: 0);
    }
  }

  /// Passe à la scène suivante, ou finit.
  Future<void> next() async {
    if (_leaving) return;
    if (_step == _steps - 1) return _leave();
    HapticFeedback.selectionClick();
    if (!_still) await _text.reverse();
    if (!mounted) return;
    setState(() => _step++);
    if (!_still) _text.forward();
    switch (_step) {
      case 1:
        _orbit.stop();
        _run(_land);
      case 2:
        // Une présentation menée très vite : les tuiles se posent avant que la page tourne.
        if (!_demo.hasExamples) {
          _land.value = 1;
        }
        _pad.currentState?.flipBy(1);
      case 3:
        _run(_nudge);
    }
  }

  Future<void> skip() => _leave();

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    await _run(_exit);
    if (mounted) widget.onDone();
  }

  (String, String) get _words => switch (_step) {
    0 => (
      tr('Your subscriptions\non one calendar', 'Vos abonnements\nsur un seul calendrier'),
      tr(
        'Netflix, Spotify, iCloud… they keep going round in your head. Let’s put them down.',
        'Netflix, Spotify, iCloud… ils vous tournent autour. On va les poser.',
      ),
    ),
    1 => (
      tr('Each one lands\non its billing day', 'Chacun se pose\nsur son jour'),
      tr(
        'Pick from 140+ services, or type any name. A green check marks what’s already paid.',
        'Plus de 140 services à choisir, ou un nom à vous. Une coche verte marque ce qui est déjà payé.',
      ),
    ),
    2 => (
      tr('Flip the page,\nsee what’s due next', 'Tournez la page :\nvoici ce qui arrive'),
      tr(
        'The amount on top tells you what’s left to pay this month.',
        'Le montant en haut indique ce qu’il reste à payer ce mois-ci.',
      ),
    ),
    _ => (
      tr('A nudge before\neach payment', 'Un rappel avant\nchaque paiement'),
      tr(
        'Turn reminders on in the settings. No account, nothing leaves your phone.',
        'Les rappels s’activent dans les réglages. Pas de compte, rien ne quitte votre téléphone.',
      ),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = math.min(media.size.width, D.maxContentW);
    final (title, body) = _words;
    final last = _step == _steps - 1;
    return AnimatedBuilder(
      animation: _exit,
      builder: (context, child) {
        final t = Curves.easeInCubic.transform(_exit.value);
        return IgnorePointer(
          ignoring: _leaving,
          child: Opacity(
            opacity: 1 - t,
            child: Transform.scale(scale: 1 + 0.06 * t, child: child),
          ),
        );
      },
      child: ColoredBox(
        color: D.paper,
        child: Center(
          child: SizedBox(
            width: width,
            child: Padding(
              padding: EdgeInsets.only(top: media.padding.top, bottom: math.max(media.padding.bottom, 12) + 10),
              child: Column(
                children: [
                  SizedBox(
                    height: 44,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Pressable(
                          onTap: skip,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Text(tr('Skip', 'Passer'), style: inter(15, medium, D.caption)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: LayoutBuilder(builder: (context, box) => _scene(box.biggest))),
                  FadeTransition(
                    opacity: _text,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        children: [
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: inter(28, bold, D.ink, height: 1.14, spacing: -0.8),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 66,
                            child: Text(
                              body,
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              style: inter(15.5, regular, D.caption, height: 1.38),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _steps; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 3.5),
                          width: i == _step ? 20 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _step ? D.ink : D.greyDay,
                            borderRadius: BorderRadius.circular(3.5),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: MainButton(
                      last ? tr('Get started', 'C’est parti') : tr('Continue', 'Continuer'),
                      onTap: next,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// La scène : le montant, le calendrier, et par-dessus les tuiles qui tournent puis se posent, et le rappel.
  Widget _scene(Size box) {
    const ratio = (D.padTop + D.cardH + D.padBottom) / D.cardW;
    // Le calendrier laisse la place aux tuiles de tourner autour de lui, et au montant de tenir au-dessus.
    final padW = math.max(150.0, math.min(box.width - 150, (box.height - 152) / ratio));
    final padH = padW * ratio;
    final left = (box.width - padW) / 2;
    final top = math.max(96.0, (box.height - padH) / 2 + 26);
    final pad = Rect.fromLTWH(left, top, padW, padH);
    final view = MonthView(_demo.subs, _shown.year, _shown.month, _demo.today);
    // Le montant arrive quand les tuiles sont posées, et laisse sa place au rappel à la dernière scène.
    final shown = _demo.hasExamples && _step < 3;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: top - 84,
          child: AnimatedOpacity(
            opacity: shown ? 1 : 0,
            duration: const Duration(milliseconds: 380),
            child: Column(
              children: [
                SizedBox(
                  height: 44,
                  child: Center(
                    child: RollingAmount(
                      text: _demo.money.format(view.cents),
                      style: inter(36, semibold, D.ink, spacing: -0.3),
                      maxWidth: box.width - 48,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(view.caption, style: inter(13.5, regular, D.caption)),
              ],
            ),
          ),
        ),
        Positioned.fromRect(
          rect: pad,
          // Le calendrier se regarde ici : il ne tourne que quand la présentation le lui demande.
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: CalendarPad(
                key: _pad,
                store: _demo,
                initialMonth: _shown,
                onTurned: (month) => setState(() => _shown = month),
                onDay: (_, _) {},
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _TilesPainter(
                catalog: widget.catalog,
                pad: pad,
                grid: MonthGrid(widget.today.year, widget.today.month, _demo.weekStart),
                orbit: _orbit,
                land: _land,
                gone: _demo.hasExamples,
              ),
            ),
          ),
        ),
        Positioned(
          left: math.max(12, left - 34),
          right: math.max(12, left - 34),
          top: top - 82,
          child: _Nudge(progress: _nudge, visible: _step == 3, store: _demo, catalog: widget.catalog),
        ),
      ],
    );
  }
}

/// Les tuiles au-dessus du calendrier : elles tournent autour de lui, puis celles de l'exemple vont se poser
/// sur leur jour pendant que les autres s'éloignent.
class _TilesPainter extends CustomPainter {
  _TilesPainter({
    required this.catalog,
    required this.pad,
    required this.grid,
    required this.orbit,
    required this.land,
    required this.gone,
  }) : super(repaint: Listenable.merge([orbit, land]));

  final Catalog catalog;
  final Rect pad;
  final MonthGrid grid;
  final Animation<double> orbit;
  final Animation<double> land;

  /// Vrai quand le calendrier montre lui-même les tuiles posées.
  final bool gone;

  /// La place d'une tuile sur son tour : un ovale aplati aux coins, qui longe le calendrier sans le couvrir.
  Offset _around(double turn, double grow) {
    final a = turn * 2 * math.pi;
    double bend(double v) => v.sign * math.pow(v.abs(), 0.6);
    final rx = pad.width / 2 + 38 + grow;
    final ry = pad.height / 2 + 34 + grow;
    return pad.center + Offset(bend(math.cos(a)) * rx, bend(math.sin(a)) * ry - 4);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (gone) return;
    final ids = <String>[];
    for (var i = 0; i < _landing.length; i++) {
      ids.add(_landing[i]);
      if (i < _others.length) ids.add(_others[i]);
    }
    final k = pad.width / D.cardW;
    final t = land.value;
    for (var i = 0; i < ids.length; i++) {
      final service = catalog.byId(ids[i]);
      if (service == null) continue;
      final turn = orbit.value + i / ids.length;
      // Chaque tuile respire et penche un peu, à son rythme.
      final wave = math.sin((orbit.value * 6 + i * 0.37) * 2 * math.pi);
      final from = _around(turn, 0);
      final rank = _landing.indexOf(ids[i]);
      if (rank < 0) {
        // Les autres s'éloignent et s'effacent.
        final out = Curves.easeIn.transform((t / 0.5).clamp(0.0, 1.0));
        if (out >= 1) continue;
        canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - out));
        paintTile(
          canvas,
          service,
          _around(turn, 46 * out),
          _orbitTile * (1 + 0.05 * wave - 0.3 * out),
          tilt: 7 * wave,
          shadow: true,
        );
        canvas.restore();
        continue;
      }
      // Celles de l'exemple partent l'une après l'autre vers leur jour, en arc, et s'y posent avec un rebond.
      final dayOfMonth = const [2, 6, 18, 21, 24, 28][rank];
      final cell = grid.days.indexWhere((d) => grid.inMonth(d) && d.day == dayOfMonth);
      final to = pad.topLeft + (grid.center(cell) + const Offset(-1.5, -3.0 + D.padTop)) * k;
      final start = rank * 0.085;
      final p = ((t - start) / 0.5).clamp(0.0, 1.0);
      final move = Curves.easeInOutCubic.transform(p);
      final arc = math.sin(move * math.pi) * -34;
      final at = Offset.lerp(from, to, move)! + Offset(0, arc);
      final landed = Curves.easeOutBack.transform(p);
      final tileSize = _orbitTile * (1 + 0.05 * wave) * (1 - landed) + D.tileSize * k * landed;
      paintTile(canvas, service, at, tileSize, tilt: 7 * wave * (1 - move) + _tilts[rank] * move, shadow: true);
    }
  }

  @override
  bool shouldRepaint(_TilesPainter old) => old.gone != gone || old.pad != pad || old.grid.month != grid.month;
}

/// Le rappel : une notification qui descend sur le calendrier, comme celle que le téléphone affichera.
class _Nudge extends StatelessWidget {
  const _Nudge({required this.progress, required this.visible, required this.store, required this.catalog});

  final Animation<double> progress;
  final bool visible;
  final AppStore store;
  final Catalog catalog;

  @override
  Widget build(BuildContext context) {
    final service = catalog.byId('netflix');
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final t = visible ? Curves.easeOutBack.transform(progress.value.clamp(0.0, 1.0)) : 0.0;
        return Opacity(
          opacity: visible ? progress.value.clamp(0.0, 1.0) : 0,
          child: Transform.translate(offset: Offset(0, -46 * (1 - t)), child: child),
        );
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
        decoration: BoxDecoration(
          color: D.paper,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: D.line),
          boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 26, offset: Offset(0, 10))],
        ),
        child: Row(
          children: [
            if (service != null) ServiceTile(service, size: 38),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Netflix is due tomorrow', 'Netflix, c’est demain'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(14.5, semibold, D.ink, spacing: -0.2),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tr('${store.money.format(1799)} will be charged', '${store.money.format(1799)} seront prélevés'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(13.5, regular, D.caption),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(tr('now', 'maintenant'), style: inter(12, regular, D.grey)),
          ],
        ),
      ),
    );
  }
}
