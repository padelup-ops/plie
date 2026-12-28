import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'add_page.dart';
import 'all_tab.dart';
import 'design.dart';
import 'insights_tab.dart';
import 'l10n.dart';
import 'links.dart';
import 'month_tab.dart';
import 'phone.dart';
import 'pro_sheet.dart';
import 'settings_page.dart';
import 'store.dart';
import 'widgets.dart';

/// L'écran de l'app : trois onglets (Mois, Tous, Statistiques) et le bouton rond qui ajoute.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store, this.links});

  final AppStore store;

  /// Les liens des widgets : un widget verrouillé ouvre la feuille de Subflip Pro.
  final Links? links;

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final month = GlobalKey<MonthTabState>();
  int _tab = 0;
  late DateTime _today;
  Timer? _clock;
  int _proSeen = 0;
  bool _proOpen = false;
  Set<String> _known = {};

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _today = store.today;
    _known = {for (final s in store.subs) s.id};
    store.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    widget.links?.proAsked.addListener(_proAsked);
    // L'app a pu être lancée par un widget verrouillé : la feuille s'ouvre dès que l'écran est là.
    WidgetsBinding.instance.addPostFrameCallback((_) => _proAsked());
    // Le jour change à minuit même si l'app reste ouverte.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _checkDay());
  }

  @override
  void dispose() {
    _clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.links?.proAsked.removeListener(_proAsked);
    store.removeListener(_changed);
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

  void _changed() {
    final added = [
      for (final s in store.subs)
        if (!_known.contains(s.id)) s,
    ];
    _known = {for (final s in store.subs) s.id};
    setState(() {});
    // Un abonnement de plus : on revient au mois, et sa pièce tombe sur son jour.
    if (added.length == 1 && !added.first.example) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _tab = 0);
        Future<void>.delayed(const Duration(milliseconds: 260), () => month.currentState?.show(added.first));
      });
    }
  }

  Future<void> _proAsked() async {
    final asked = widget.links?.proAsked.value ?? 0;
    if (!mounted || asked == _proSeen) return;
    _proSeen = asked;
    if (store.pro.owned || _proOpen) return;
    _proOpen = true;
    await openPro(context, store);
    _proOpen = false;
  }

  void _show(int tab) {
    if (tab == _tab) {
      if (tab == 0) month.currentState?.toToday();
      return;
    }
    tick();
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return ColoredBox(
      color: D.paper,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: D.maxContentW),
          child: Stack(
            children: [
              Positioned.fill(
                top: media.padding.top + 48,
                child: Stack(
                  children: [
                    _Tab(
                      shown: _tab == 0,
                      child: MonthTab(key: month, store: store),
                    ),
                    _Tab(
                      shown: _tab == 1,
                      child: AllTab(store: store),
                    ),
                    // Le tas de pièces retombe à chaque visite.
                    _Tab(
                      shown: _tab == 2,
                      keep: false,
                      child: InsightsTab(store: store),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: media.padding.top + 50,
                child: IgnorePointer(child: Fade(from: Alignment.bottomCenter, solid: 0.9)),
              ),
              Positioned(
                top: media.padding.top + 4,
                left: D.margin,
                right: 10,
                child: Row(
                  children: [
                    const _Logo(),
                    const Spacer(),
                    IconAction(
                      Icons.settings_outlined,
                      size: 22,
                      label: tr('Settings', 'Réglages'),
                      color: D.icon,
                      onTap: () => openSettings(context, store),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: media.padding.bottom + 96,
                child: IgnorePointer(child: Fade(from: Alignment.topCenter, solid: 0.68)),
              ),
              Positioned(
                left: D.margin - 8,
                right: D.margin,
                bottom: media.padding.bottom + 4,
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          children: [
                            for (final (i, name) in [
                              tr('Month', 'Mois'),
                              tr('All', 'Tous'),
                              tr('Insights', 'Statistiques'),
                            ].indexed)
                              _TabLabel(name, selected: i == _tab, onTap: () => _show(i)),
                          ],
                        ),
                      ),
                    ),
                    _Plus(onTap: (from) => openAdd(context, store, from: from)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un onglet : il se fond dans le suivant, et garde sa place quand on le quitte ([keep]).
class _Tab extends StatefulWidget {
  const _Tab({required this.shown, required this.child, this.keep = true});

  final bool shown;
  final bool keep;
  final Widget child;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: widget.shown ? 1 : 0,
  )..addStatusListener((_) => setState(() {}));

  @override
  void didUpdateWidget(_Tab old) {
    super.didUpdateWidget(old);
    if (old.shown != widget.shown) widget.shown ? _fade.forward() : _fade.reverse();
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gone = _fade.isDismissed && !widget.shown;
    if (gone && !widget.keep) return const SizedBox.shrink();
    return Positioned.fill(
      child: Offstage(
        offstage: gone,
        child: TickerMode(
          enabled: !gone,
          child: IgnorePointer(
            ignoring: !widget.shown,
            child: ExcludeSemantics(
              excluding: !widget.shown,
              child: FadeTransition(opacity: _fade, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Le nom de l'app, avec son signe : trois pièces sur un fil.
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            CustomPaint(size: const Size(26, 14), painter: _LogoPainter(D.green, D.ink)),
            const SizedBox(width: 7),
            Text(appName, style: inter(14, semibold, D.grey, spacing: -0.3)),
          ],
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.green, this.ink);

  final Color green;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round
        ..color = green,
    );
    canvas.drawCircle(Offset(size.width * 0.5, y), 6.4, Paint()..color = ink);
    canvas.drawCircle(Offset(size.width * 0.06, y), 2.3, Paint()..color = green);
    canvas.drawCircle(Offset(size.width * 0.94, y), 2.3, Paint()..color = green);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.green != green || old.ink != ink;
}

class _TabLabel extends StatelessWidget {
  const _TabLabel(this.text, {required this.selected, required this.onTap});

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: Pressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 14, 6),
          child: Column(
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: inter(16.5, selected ? semibold : medium, selected ? D.ink : D.caption, spacing: -0.3),
                child: Text(text),
              ),
              const SizedBox(height: 9),
              AnimatedScale(
                scale: selected ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                child: Container(
                  width: 4.6,
                  height: 4.6,
                  decoration: BoxDecoration(color: D.green, shape: BoxShape.circle),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Plus extends StatelessWidget {
  const _Plus({required this.onTap});

  final ValueChanged<Rect?> onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: tr('Add a subscription', 'Ajouter un abonnement'),
      onTap: () => onTap(rectOf(context)),
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(color: D.ink, shape: BoxShape.circle),
        child: Icon(Icons.add_rounded, size: 27, color: D.paper),
      ),
    );
  }
}
