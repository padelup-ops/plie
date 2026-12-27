import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'calendar_pad.dart';
import 'design.dart';
import 'edit_sheet.dart';
import 'l10n.dart';
import 'model.dart';
import 'rolling_amount.dart';
import 'settings_sheet.dart';
import 'store.dart';
import 'tile.dart';
import 'widgets.dart';

/// L'écran de l'app : ce qu'il reste à payer, le calendrier à spirale, la liste des paiements à venir.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store, this.autoFlip = false});

  final AppStore store;

  /// Pour les captures : la page tourne toute seule, aller puis retour.
  final bool autoFlip;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _pad = GlobalKey<CalendarPadState>();
  final _scroll = ScrollController();

  /// Le mois du montant et de la liste : il suit le calendrier une fois la page tournée.
  late DateTime _shown;
  late DateTime _today;
  Timer? _clock;
  Timer? _auto;

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _today = store.today;
    _shown = day(_today.year, _today.month, 1);
    store.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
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
    store.removeListener(_changed);
    _scroll.dispose();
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
    final view = MonthView(store.subs, _shown.year, _shown.month, store.today);
    return ColoredBox(
      color: D.paper,
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: width,
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: EdgeInsets.only(top: top + D.barH, bottom: media.padding.bottom + 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
                        child: CalendarPad(
                          key: _pad,
                          store: store,
                          initialMonth: _shown,
                          onTurned: (month) => setState(() => _shown = month),
                          onDay: _dayTapped,
                        ),
                      ),
                      const SizedBox(height: 26.3),
                      if (store.subs.isEmpty)
                        _Welcome(onAdd: _add, onExample: store.addExamples)
                      else
                        ..._payments(view),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ListenableBuilder(
              listenable: _scroll,
              builder: (context, child) {
                final scrolled = _scroll.hasClients && _scroll.offset > 2;
                return Container(
                  height: top + D.barH,
                  padding: EdgeInsets.only(top: top),
                  decoration: BoxDecoration(
                    color: D.paper,
                    border: Border(
                      bottom: BorderSide(color: scrolled ? D.line : const Color(0x00000000), width: 0.5),
                    ),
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
                        child: Text(tr('Subscriptions', 'Abonnements'), style: inter(18.5, semibold, D.ink, spacing: -0.35)),
                      ),
                      Positioned(
                        left: 9,
                        child: BarButton(
                          Glyph.plus,
                          label: tr('Add a subscription', 'Ajouter un abonnement'),
                          onTap: _add,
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

  List<Widget> _payments(MonthView view) {
    final rows = sorted(view.listed, store.sort);
    return [
      Padding(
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
      ),
      const SizedBox(height: 8.85),
      AnimatedSwitcher(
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
          ],
        ),
      ),
    ];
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
