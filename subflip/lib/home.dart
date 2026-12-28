import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'board.dart';
import 'calendar_pad.dart';
import 'design.dart';
import 'edit_sheet.dart';
import 'l10n.dart';
import 'links.dart';
import 'model.dart';
import 'pro_sheet.dart';
import 'rolling_amount.dart';
import 'settings_sheet.dart';
import 'store.dart';
import 'tile.dart';
import 'widgets.dart';

/// L'écran de l'app : ce qu'il reste à payer, le calendrier à spirale, la liste des paiements à venir.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store, this.links, this.autoFlip = false});

  final AppStore store;

  /// Les liens des widgets : un widget verrouillé ouvre la feuille de Subflip Pro.
  final Links? links;

  /// Pour les captures : la page tourne toute seule, aller puis retour.
  final bool autoFlip;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _pad = GlobalKey<CalendarPadState>();

  /// Le défilement des lignes sous le calendrier, et celui de la page entière sur un petit écran. Deux
  /// contrôleurs : quand l'écran passe d'une disposition à l'autre (le dernier abonnement supprimé), l'ancienne
  /// vue et la nouvelle existent ensemble le temps d'une image, et un seul contrôleur ne saurait pas laquelle lire.
  final _listScroll = ScrollController();
  final _pageScroll = ScrollController();

  /// Le mois du montant et de la liste : il suit le calendrier une fois la page tournée.
  late DateTime _shown;
  late DateTime _today;
  Timer? _clock;
  Timer? _auto;
  int _proSeen = 0;
  bool _proOpen = false;

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _today = store.today;
    _shown = day(_today.year, _today.month, 1);
    store.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    widget.links?.proAsked.addListener(_proAsked);
    // L'app a pu être lancée par un widget verrouillé : la feuille s'ouvre dès que l'écran est là.
    WidgetsBinding.instance.addPostFrameCallback((_) => _proAsked());
    // Le jour change à minuit même si l'app reste ouverte.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _checkDay());
    if (widget.autoFlip) {
      var forward = true;
      _auto = Timer.periodic(const Duration(milliseconds: 2600), (_) {
        _pad.currentState?.flipBy(forward ? 1 : -1);
        forward = !forward;
      });
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _auto?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.links?.proAsked.removeListener(_proAsked);
    store.removeListener(_changed);
    _listScroll.dispose();
    _pageScroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkDay();
  }

  void _checkDay() {
    if (store.today == _today) return;
    _today = store.today;
    store.dayChanged();
  }

  void _changed() => setState(() {});

  /// Un widget verrouillé a été touché : la feuille de Subflip Pro s'ouvre, sauf s'il est déjà débloqué
  /// ou si elle est déjà là.
  Future<void> _proAsked() async {
    final asked = widget.links?.proAsked.value ?? 0;
    if (!mounted || asked == _proSeen) return;
    _proSeen = asked;
    if (store.pro.owned || _proOpen) return;
    _proOpen = true;
    await openPro(context, store);
    _proOpen = false;
  }

  /// La page est tournée : le montant et la liste passent au nouveau mois, et la liste repart du haut.
  void _turned(DateTime month) {
    for (final scroll in [_listScroll, _pageScroll]) {
      if (scroll.hasClients && scroll.offset != 0) scroll.jumpTo(0);
    }
    setState(() => _shown = month);
  }

  void _add({DateTime? date}) => openEditor(context, store, date: date);

  void _dayTapped(DateTime date, List<Occurrence> due) {
    if (due.isEmpty) {
      _add(date: date);
    } else if (due.length == 1) {
      openEditor(context, store, existing: due.first.sub);
    } else {
      showSheet<void>(context, (_) => _DaySheet(store: store, date: date, due: due));
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = math.min(media.size.width, D.maxContentW);
    final top = media.padding.top;
    final view = MonthView(store.history, _shown.year, _shown.month, store.today);
    // Le haut de l'écran : le montant et sa légende, à des hauteurs fixes, puis le calendrier.
    final head = <Widget>[
      // Le montant et sa légende, à des hauteurs fixes au-dessus du calendrier.
      SizedBox(
        height: 135,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 17.6,
              height: 56,
              child: Center(
                child: RollingAmount(
                  text: store.money.format(view.cents),
                  style: inter(46, semibold, D.ink, spacing: -0.4),
                  maxWidth: width - 48,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              // Plus haute que le texte, pour qu'un texte agrandi dans les réglages du
              // téléphone ne soit pas rogné ; son milieu ne bouge pas.
              top: 68.6,
              height: 36,
              child: Center(
                // L'ancienne légende s'efface, puis la nouvelle apparaît (mesuré sur la vidéo).
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 354),
                  switchInCurve: const Interval(0.621, 1, curve: Curves.easeOut),
                  switchOutCurve: const Interval(0.448, 0.753),
                  child: Text(
                    view.caption,
                    key: ValueKey(view.caption),
                    maxLines: 1,
                    style: inter(14.3, medium, D.caption, spacing: -0.4),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: D.margin),
        child: CalendarPad(key: _pad, store: store, initialMonth: _shown, onTurned: _turned, onDay: _dayTapped),
      ),
      const SizedBox(height: 26.3),
    ];
    // Comme sur la vidéo, le calendrier reste en place et seules les lignes défilent, s'il reste de quoi en
    // montrer au moins deux et demie sous lui ; sur un petit écran, c'est toute la page qui défile.
    final padHeight = (D.padTop + D.cardH + D.padBottom) * (width - 2 * D.margin) / D.cardW;
    final rowHeight = math.max(D.rowH, MediaQuery.textScalerOf(context).scale(31) + 6);
    final room = media.size.height - (top + D.barH + 135 + padHeight + 26.3 + 28) - media.padding.bottom;
    final pinned = store.subs.isNotEmpty && room >= rowHeight * 2.5;
    final Widget body;
    if (pinned) {
      body = Padding(
        padding: EdgeInsets.only(top: top + D.barH),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...head,
            _listTitle(view),
            Expanded(
              child: ScrollingRows(controller: _listScroll, bottomInset: media.padding.bottom, child: _rows(view)),
            ),
          ],
        ),
      );
    } else {
      body = SingleChildScrollView(
        controller: _pageScroll,
        padding: EdgeInsets.only(top: top + D.barH, bottom: media.padding.bottom + 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...head,
            if (store.subs.isEmpty)
              _Welcome(onAdd: _add, onExample: store.addExamples)
            else ...[
              _listTitle(view),
              const SizedBox(height: 8.85),
              _rows(view),
            ],
          ],
        ),
      );
    }
    return ColoredBox(
      color: D.paper,
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(width: width, child: body),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ListenableBuilder(
              listenable: _pageScroll,
              builder: (context, child) {
                final scrolled = !pinned && _pageScroll.hasClients && _pageScroll.offset > 2;
                return Container(
                  height: top + D.barH,
                  padding: EdgeInsets.only(top: top),
                  decoration: BoxDecoration(
                    color: D.paper,
                    border: Border(bottom: BorderSide(color: scrolled ? D.line : const Color(0x00000000), width: 0.5)),
                  ),
                  child: child,
                );
              },
              child: Center(
                child: SizedBox(
                  width: width,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          tr('Subscriptions', 'Abonnements'),
                          style: inter(18.5, semibold, D.ink, spacing: -0.35),
                        ),
                      ),
                      Positioned(
                        left: 9,
                        child: BarButton(
                          Glyph.plus,
                          label: tr('Add a subscription', 'Ajouter un abonnement'),
                          onTap: _add,
                        ),
                      ),
                      if (store.subs.isNotEmpty || store.cuts.isNotEmpty)
                        Positioned(
                          right: 49,
                          child: BarButton(
                            Glyph.knife,
                            label: tr('Cut subscriptions', 'Couper des abonnements'),
                            onTap: () => openBoard(context, store),
                          ),
                        ),
                      Positioned(
                        right: 9.2,
                        child: BarButton(
                          Glyph.info,
                          label: tr('Settings', 'Réglages'),
                          onTap: () => openSettings(context, store),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Le titre de la liste et la pastille de tri.
  Widget _listTitle(MonthView view) {
    return Padding(
      padding: const EdgeInsets.only(left: 26.9, right: 26),
      child: SizedBox(
        height: 28,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  view.when < 0 ? tr('Paid', 'Payé') : tr('Upcoming', 'À venir'),
                  style: inter(18.75, semibold, D.ink, spacing: -0.7),
                ),
              ),
            ),
            _SortPill(store: store),
          ],
        ),
      ),
    );
  }

  /// Les paiements du mois affiché ; l'ancienne liste s'efface sous la nouvelle.
  Widget _rows(MonthView view) {
    final rows = sorted(view.listed, store.sort);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      layoutBuilder: (current, previous) {
        return Stack(alignment: Alignment.topCenter, children: [...previous, ?current]);
      },
      child: Column(
        key: ValueKey('${view.year}-${view.month}-${store.sort.name}-${store.revision}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final o in rows) PaymentRow(store: store, occurrence: o),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(26.9, 10, 26, 0),
              child: Text(
                view.when == 0
                    ? tr('Nothing left to pay this month.', 'Plus rien à payer ce mois-ci.')
                    : tr('No payment this month.', 'Aucun paiement ce mois-là.'),
                style: inter(14, regular, D.grey),
              ),
            ),
          if (store.hasExamples) _ExamplesNote(onRemove: store.removeExamples),
        ],
      ),
    );
  }
}

/// Sous la liste, tant que l'app montre les abonnements de l'exemple : ce qu'ils sont, et comment s'en défaire.
class _ExamplesNote extends StatelessWidget {
  const _ExamplesNote({required this.onRemove});

  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26.9, 12, 26, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'These are examples. They make way for the first subscription you add.',
              'Ce sont des exemples. Ils laisseront la place au premier abonnement que vous ajouterez.',
            ),
            style: inter(12.5, regular, D.grey, height: 1.35),
          ),
          Pressable(
            onTap: onRemove,
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8, right: 12),
              child: Text(tr('Remove the examples', 'Retirer les exemples'), style: inter(13.5, medium, D.pillText)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Les lignes de la liste quand le calendrier reste en place : elles défilent sous le titre de la liste et
/// s'arrêtent au-dessus de la barre d'accueil. Aux deux bords, ce qui continue au-delà se floute et s'efface.
///
/// Tout est mesuré sur la vidéo, image par image (en points) :
///  - en haut, sous le titre : un fondu vers le blanc sur 14 points et un flou progressif sur 27 (rayon 7 tout
///    en haut, 2 à mi-hauteur, 1 en bas), qui éclaircit aussi un peu ce qu'il floute. Rien tant que la première
///    ligne n'a avancé que de sa marge, tout quelques points plus loin. Le flou s'éteint à l'approche de la fin
///    de la liste : la ligne du haut y est nette.
///  - en bas : un flou progressif sur 20 points (rayon 6 au bord) et un fondu sur les 8 derniers, d'autant plus
///    marqués qu'il reste de liste en dessous ; plus rien quand on arrive à la dernière ligne. La liste continue
///    sous ce bord jusqu'en bas de l'écran : la ligne suivante, cachée, colore déjà le flou.
class ScrollingRows extends StatefulWidget {
  const ScrollingRows({super.key, required this.controller, required this.bottomInset, required this.child});

  final ScrollController controller;

  /// La hauteur réservée par le téléphone en bas de l'écran (barre d'accueil).
  final double bottomInset;

  final Widget child;

  /// La hauteur des deux bords ; celui du bas est opaque sur ses 8 derniers points.
  static const topEdge = 27.0;
  static const bottomEdge = 28.5;

  /// Du bas du titre de la liste à la première ligne.
  static const _gap = 8.85;

  @override
  State<ScrollingRows> createState() => _ScrollingRowsState();
}

class _ScrollingRowsState extends State<ScrollingRows> {
  /// Ce qui dépasse en haut et en bas, en points.
  final _beyond = ValueNotifier<(double, double)>((0, 0));

  bool _measure(ScrollMetrics metrics) {
    final next = (metrics.extentBefore, metrics.extentAfter);
    if (next != _beyond.value) _beyond.value = next;
    return false;
  }

  @override
  void dispose() {
    _beyond.dispose();
    super.dispose();
  }

  /// De 0 à 1 quand `value` va de `from` à `to`.
  static double _ramp(double value, double from, double to) => ((value - from) / (to - from)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    // Le bord du bas se place d'après la barre d'accueil ; sans elle, il finit en bas de l'écran.
    final inset = math.max(widget.bottomInset, 18.5);
    final under = inset - 18.5;
    return Stack(
      children: [
        Positioned.fill(
          // Le défilement et les changements de hauteur de la liste (autre mois, ajout) arrivent tous deux ici.
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) => _measure(n.metrics),
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) => _measure(n.metrics),
              child: SingleChildScrollView(
                controller: widget.controller,
                // En fin de liste, la dernière ligne s'arrête juste sous le haut de la barre d'accueil.
                padding: EdgeInsets.only(top: ScrollingRows._gap, bottom: inset - 3.15),
                child: widget.child,
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: ScrollingRows.topEdge + _SoftEdge.margin,
          child: ValueListenableBuilder(
            valueListenable: _beyond,
            builder: (context, beyond, _) {
              // Le fondu arrive un peu après le flou ; le flou seul s'éteint à l'approche de la fin de la liste.
              final fade = _ramp(beyond.$1, 8.5, 12.5);
              final more = _ramp(beyond.$2, 8, 16);
              return _SoftEdge(
                top: true,
                depth: ScrollingRows.topEdge,
                blurs: const [_Blur(1.3, 0, 9), _Blur(1.9, 10, 14.5), _Blur(6.6, 14.5, 19.5)],
                veil: const [(13, 0), (14.9, 0.15), (17.6, 0.44), (20.3, 0.64), (25.5, 1), (27, 1)],
                hazeStops: const [(0, 0), (4, 0.2), (9.5, 0.4), (12, 0.47), (15, 0.43), (18, 0.33), (27, 0.3)],
                blur: _ramp(beyond.$1, 6.3, 10.3) * more,
                haze: fade * more,
                fade: fade,
              );
            },
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: under + ScrollingRows.bottomEdge + _SoftEdge.margin,
          child: ValueListenableBuilder(
            valueListenable: _beyond,
            builder: (context, beyond, _) {
              // À l'approche de la fin de la liste, le flou s'en va le premier, le fondu ensuite.
              final fade = _ramp(beyond.$2, 9, 30);
              return Column(
                children: [
                  Expanded(
                    child: _SoftEdge(
                      top: false,
                      depth: ScrollingRows.bottomEdge,
                      blurs: const [_Blur(1.9, 1, 6), _Blur(2.9, 6, 11.5), _Blur(5, 12.5, 17.5)],
                      veil: const [(13, 0), (15, 0.35), (16.75, 0.75), (19.5, 0.9), (20.5, 1), (28.5, 1)],
                      blur: _ramp(beyond.$2, 14, 42),
                      fade: fade,
                    ),
                  ),
                  // Sous le bord, jusqu'en bas de l'écran : le même blanc.
                  IgnorePointer(
                    child: SizedBox(
                      height: under,
                      child: ColoredBox(
                        color: D.paper.withValues(alpha: fade),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Un flou de l'arrière-plan sur un bord : son rayon, et où il apparaît puis est entier, en points depuis la
/// limite du bord côté liste. Les flous s'empilent : chacun floute ce que les précédents ont déjà flouté.
class _Blur {
  const _Blur(this.sigma, this.from, this.to);

  final double sigma;
  final double from;
  final double to;
}

/// Un bord de la liste : ce qui passe dessous se floute de plus en plus, puis disparaît dans le blanc.
///
/// Des flous de l'arrière-plan, du plus léger au plus fort, chacun fondu par un dégradé : net côté liste, de
/// plus en plus flou vers l'extérieur. Par-dessus, un voile blanc qui finit opaque au bord.
class _SoftEdge extends StatelessWidget {
  const _SoftEdge({
    required this.top,
    required this.depth,
    required this.blurs,
    required this.veil,
    this.hazeStops = const [],
    required this.blur,
    this.haze = 0,
    required this.fade,
  });

  final bool top;

  /// La hauteur du bord, en points.
  final double depth;

  final List<_Blur> blurs;

  /// Le voile blanc : son opacité à quelques hauteurs, en points depuis la limite du bord côté liste.
  final List<(double, double)> veil;

  /// Un second voile, plus léger, qui accompagne le flou : ce qui est flouté est aussi un peu éclairci.
  final List<(double, double)> hazeStops;

  /// La force du flou et celle des deux voiles, de 0 à 1.
  final double blur;
  final double haze;
  final double fade;

  /// Hauteur prise en plus côté liste : rien n'y change à l'œil, mais le flou y trouve ses pixels voisins.
  static const margin = 6.0;

  @override
  Widget build(BuildContext context) {
    if (blur == 0 && haze == 0 && fade == 0) return const SizedBox.shrink();
    final start = margin / (margin + depth);
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (blur > 0)
            for (final layer in blurs)
              ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: layer.sigma * blur, sigmaY: layer.sigma * blur),
                  child: CustomPaint(
                    painter: _EdgeGradient(
                      top: top,
                      start: start,
                      color: const Color(0xFF000000),
                      stops: [layer.from / depth, layer.to / depth],
                      opacities: const [0, 1],
                      mask: true,
                    ),
                  ),
                ),
              ),
          if (haze > 0) _white(hazeStops, haze, start),
          if (fade > 0) _white(veil, fade, start),
        ],
      ),
    );
  }

  Widget _white(List<(double, double)> stops, double strength, double start) {
    return CustomPaint(
      painter: _EdgeGradient(
        top: top,
        start: start,
        color: D.paper,
        stops: [for (final stop in stops) stop.$1 / depth],
        opacities: [for (final stop in stops) stop.$2 * strength],
      ),
    );
  }
}

/// Un dégradé vertical sur un bord de la liste : transparent côté liste, de plus en plus marqué vers l'extérieur.
/// En masque, il ne garde du calque en cours (l'arrière-plan flouté) que la part indiquée.
class _EdgeGradient extends CustomPainter {
  const _EdgeGradient({
    required this.top,
    required this.start,
    required this.color,
    required this.stops,
    required this.opacities,
    this.mask = false,
  });

  final bool top;

  /// Où commence le bord dans la hauteur peinte (avant : la marge, sans effet).
  final double start;
  final Color color;

  /// Positions dans le bord (0 côté liste, 1 côté extérieur) et opacité à chacune.
  final List<double> stops;
  final List<double> opacities;
  final bool mask;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final gradient = LinearGradient(
      begin: top ? Alignment.bottomCenter : Alignment.topCenter,
      end: top ? Alignment.topCenter : Alignment.bottomCenter,
      colors: [for (final o in opacities) color.withValues(alpha: o)],
      stops: [for (final t in stops) start + (1 - start) * t],
    );
    // Le rectangle déborde d'un point : sur un bord à cheval sur un pixel, le masque doit couvrir le pixel entier.
    canvas.drawRect(
      rect.inflate(1),
      Paint()
        ..shader = gradient.createShader(rect)
        ..blendMode = mask ? BlendMode.dstIn : BlendMode.srcOver,
    );
  }

  @override
  bool shouldRepaint(_EdgeGradient old) =>
      old.top != top ||
      old.start != start ||
      old.mask != mask ||
      !_same(old.opacities, opacities) ||
      !_same(old.stops, stops);

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Une ligne de la liste : la tuile du service, son nom, la date du paiement, le prix.
class PaymentRow extends StatelessWidget {
  const PaymentRow({super.key, required this.store, required this.occurrence, this.trailing, this.onTap});

  final AppStore store;
  final Occurrence occurrence;

  /// Ce que fait un appui ; par défaut, ouvrir l'abonnement.
  final VoidCallback? onTap;

  /// Remplace la date sous le nom (dans les réglages : le rythme de l'abonnement).
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final sub = occurrence.sub;
    return Pressable(
      onTap: onTap ?? () => openEditor(context, store, existing: sub),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: D.rowH),
        child: Padding(
          padding: const EdgeInsets.only(left: 26, right: 25.1),
          child: Row(
            children: [
              Transform.translate(offset: const Offset(0, 0.9), child: ServiceTile(store.catalog.of(sub))),
              const SizedBox(width: 10.3),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Le nom est descendu vers la date, comme sur la vidéo, sans changer la hauteur de la rangée.
                    Transform.translate(
                      offset: const Offset(0, 1.65),
                      child: Text(
                        sub.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: inter(14, semibold, D.ink, spacing: -0.15),
                      ),
                    ),
                    Text(
                      trailing ?? dueLine(occurrence.date, store.today),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inter(11.3, medium, D.caption, spacing: -0.2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(store.money.format(sub.cents), style: inter(14.1, semibold, D.ink, spacing: -0.1)),
            ],
          ),
        ),
      ),
    );
  }
}

/// La pastille « By date » : l'ordre de la liste.
class _SortPill extends StatelessWidget {
  const _SortPill({required this.store});

  final AppStore store;

  static String label(SortMode mode) => switch (mode) {
    SortMode.date => tr('By date', 'Par date'),
    SortMode.price => tr('By price', 'Par prix'),
    SortMode.name => tr('By name', 'Par nom'),
  };

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final corner = box.localToGlobal(Offset(box.size.width, box.size.height + 6), ancestor: overlay);
    final picked = await showMenu<SortMode>(
      context: context,
      position: RelativeRect.fromLTRB(corner.dx - 170, corner.dy, overlay.size.width - corner.dx, 0),
      color: D.paper,
      elevation: 10,
      shadowColor: const Color(0x66000000),
      surfaceTintColor: const Color(0x00000000),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      constraints: const BoxConstraints(minWidth: 170, maxWidth: 170),
      items: [
        for (final mode in SortMode.values)
          PopupMenuItem(
            value: mode,
            height: 44,
            child: Row(
              children: [
                Expanded(child: Text(label(mode), style: inter(15, medium, D.ink))),
                if (mode == store.sort) const GlyphIcon(Glyph.check, size: 18, color: D.ink, stroke: 2),
              ],
            ),
          ),
      ],
    );
    if (picked != null) store.setSort(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: tr('Sort order', 'Ordre de la liste'),
      onTap: () => _open(context),
      child: Container(
        height: 27.8,
        padding: const EdgeInsets.only(left: 11.6, right: 11.8),
        decoration: BoxDecoration(color: D.pill, borderRadius: BorderRadius.circular(13.9)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label(store.sort), style: inter(12.6, medium, D.pillText, spacing: -0.25)),
            const SizedBox(width: 5.8),
            const SizedBox(
              width: 7.7,
              height: 17,
              child: OverflowBox(
                maxWidth: 17,
                maxHeight: 17,
                child: GlyphIcon(Glyph.down, size: 17, color: D.pillText, stroke: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Avant le premier abonnement : ce que fait l'app, et deux façons de commencer.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.onAdd, required this.onExample});

  final VoidCallback onAdd;
  final VoidCallback onExample;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        children: [
          const SizedBox(height: 4),
          Text(
            tr('Your subscriptions\non one calendar', 'Vos abonnements\nsur un seul calendrier'),
            textAlign: TextAlign.center,
            style: inter(22, bold, D.ink, height: 1.2),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 250),
            child: Text(
              tr(
                "See what's due next and what's left to pay this month",
                'Voyez ce qui arrive et ce qu’il reste à payer ce mois-ci',
              ),
              textAlign: TextAlign.center,
              style: inter(14, regular, D.caption, height: 1.35),
            ),
          ),
          const SizedBox(height: 20),
          MainButton(tr('Add a subscription', 'Ajouter un abonnement'), onTap: onAdd),
          const SizedBox(height: 4),
          Pressable(
            onTap: onExample,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr('See an example', 'Voir un exemple'), style: inter(14, medium, D.pillText)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Plusieurs paiements le même jour : on choisit lequel ouvrir, ou on en ajoute un.
class _DaySheet extends StatelessWidget {
  const _DaySheet({required this.store, required this.date, required this.due});

  final AppStore store;
  final DateTime date;
  final List<Occurrence> due;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(fullDate(date)),
        for (final o in due)
          PaymentRow(
            store: store,
            occurrence: o,
            onTap: () {
              final navigator = Navigator.of(context);
              navigator.pop();
              openEditor(navigator.context, store, existing: o.sub);
            },
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 20),
          child: MainButton(
            tr('Add a subscription', 'Ajouter un abonnement'),
            onTap: () {
              final navigator = Navigator.of(context);
              navigator.pop();
              openEditor(navigator.context, store, date: date);
            },
          ),
        ),
      ],
    );
  }
}
