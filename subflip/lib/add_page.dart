import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'arc.dart';
import 'cards.dart';
import 'catalog.dart';
import 'categories.dart';
import 'coin.dart';
import 'design.dart';
import 'find_page.dart';
import 'l10n.dart';
import 'look_page.dart';
import 'model.dart';
import 'phone.dart';
import 'pickers.dart';
import 'pro_sheet.dart';
import 'store.dart';
import 'widgets.dart';

/// Ajoute un abonnement (prélevé le [date] si on vient d'un jour du calendrier), ou modifie [existing]. Quand la
/// version gratuite est pleine, la feuille de Subflip Pro passe d'abord ; l'ajout suit si l'achat est fait.
Future<void> openAdd(BuildContext context, AppStore store, {Subscription? existing, DateTime? date, Rect? from}) async {
  if (existing != null) {
    return openFrom<void>(
      context,
      color: D.paper,
      builder: (_) => PricePage(store: store, draft: existing, adding: false),
    );
  }
  if (!store.canAdd) {
    await openPro(context, store);
    if (!store.canAdd || !context.mounted) return;
  }
  tick();
  return openFrom<void>(
    context,
    from: from,
    leaf: true,
    color: D.paper,
    builder: (_) => ServicePage(store: store, date: date),
  );
}

/// Première étape : quel service ? Les plus courants d'abord, puis par rangement ; ceux qu'on a déjà sont cochés.
class ServicePage extends StatefulWidget {
  const ServicePage({super.key, required this.store, this.date});

  final AppStore store;
  final DateTime? date;

  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  final _search = TextEditingController();
  final _open = <Category>{};

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _choose(Service? service, {String name = '', Rect? from}) {
    FocusManager.instance.primaryFocus?.unfocus();
    final n = service?.name ?? name;
    final draft = Subscription(
      id: store.newId(),
      name: n,
      serviceId: service?.id,
      // Une couleur différente d'un nom à l'autre, toujours la même pour un nom.
      color: coinColors[n.codeUnits.fold(0, (a, b) => a + b) % 14],
      cents: 0,
      start: widget.date ?? store.today,
    );
    openFrom<void>(
      context,
      from: from,
      color: CoinLook.of(draft, store.catalog).disc,
      builder: (_) => PricePage(store: store, draft: draft, adding: true),
    );
  }

  Future<void> _own() async {
    final name = await pickText(context, tr('What is it called?', 'Comment s’appelle-t-il ?'), hint: tr('Name', 'Nom'));
    if (name != null && name.isNotEmpty && mounted) _choose(null, name: name);
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final all = [...store.catalog.all]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final found = [
      for (final s in all)
        if (s.name.toLowerCase().contains(query)) s,
    ];
    return PageFrame(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 6, D.margin - 10, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  style: inter(32, bold, D.ink, spacing: -1.2),
                  cursorColor: D.green,
                  decoration: InputDecoration.collapsed(
                    hintText: tr('Find a service', 'Trouver un service'),
                    hintStyle: inter(32, bold, D.grey, spacing: -1.2),
                  ),
                ),
              ),
              if (query.isEmpty)
                SizedBox(width: 44, height: 44, child: Icon(Icons.search_rounded, size: 25, color: D.grey))
              else
                IconAction(
                  Icons.close_rounded,
                  label: tr('Clear the search', 'Effacer la recherche'),
                  color: D.grey,
                  onTap: _search.clear,
                ),
            ],
          ),
        ),
        if (query.isEmpty) ...[
          _Wide(
            icon: Icons.add_rounded,
            title: tr('Add your own', 'Ajouter le vôtre'),
            line: tr('For anything that is not listed here', 'Pour tout ce qui n’est pas dans la liste'),
            onTap: _own,
          ),
          _Wide(
            icon: Icons.manage_search_rounded,
            title: tr('Find what you already pay for', 'Trouver ce que vous payez déjà'),
            line: tr('From a bank statement you paste', 'Dans un relevé bancaire que vous collez'),
            onTap: () => openFind(context, store),
          ),
          const SizedBox(height: 18),
          SectionTitle(tr('Popular', 'Populaires')),
          _grid([
            for (final s in store.catalog.all)
              if (s.top) s,
          ]),
          for (final category in Category.values) ..._section(category, all),
        ] else ...[
          _grid(found),
          if (!found.any((s) => s.name.toLowerCase() == query))
            _Wide(
              icon: Icons.add_rounded,
              title: tr('Add “${_search.text.trim()}”', 'Ajouter « ${_search.text.trim()} »'),
              line: tr('With its first letter as its coin', 'Avec sa première lettre pour pièce'),
              onTap: () => _choose(null, name: _search.text.trim()),
            ),
        ],
      ],
    );
  }

  List<Widget> _section(Category category, List<Service> all) {
    final mine = [
      for (final s in all)
        if (Category.ofService(s.id) == category) s,
    ];
    if (mine.isEmpty) return const [];
    final open = _open.contains(category);
    return [
      const SizedBox(height: 22),
      SectionTitle(
        category.label,
        trailing: mine.length <= 4 || open
            ? null
            : Pressable(
                onTap: () => setState(() => _open.add(category)),
                child: Text(
                  tr('Show all ${mine.length}', 'Voir les ${mine.length}'),
                  style: inter(14.5, medium, D.green),
                ),
              ),
      ),
      _grid(open ? mine : mine.take(4).toList()),
    ];
  }

  Widget _grid(List<Service> services) {
    final owned = {for (final s in store.subs) s.serviceId};
    return Padding(
      padding: const EdgeInsets.fromLTRB(D.margin - 10, 8, D.margin - 10, 0),
      child: LayoutBuilder(
        builder: (context, box) {
          final across = math.max(4, (box.maxWidth / 104).floor());
          return Wrap(
            children: [
              for (final s in services)
                SizedBox(
                  width: box.maxWidth / across - 0.01,
                  child: _ServiceCoin(
                    service: s,
                    owned: owned.contains(s.id),
                    onTap: (from) => _choose(s, from: from),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ServiceCoin extends StatelessWidget {
  const _ServiceCoin({required this.service, required this.owned, required this.onTap});

  final Service service;
  final bool owned;
  final ValueChanged<Rect?> onTap;

  @override
  Widget build(BuildContext context) {
    final coin = GlobalKey();
    return Semantics(
      selected: owned,
      child: Pressable(
        onTap: () => onTap(rectOf(coin.currentContext!)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Coin(CoinLook.service(service), key: coin, size: 60),
                  if (owned)
                    Positioned(
                      right: -3,
                      bottom: -3,
                      child: Container(
                        width: 23,
                        height: 23,
                        decoration: BoxDecoration(
                          color: D.green,
                          shape: BoxShape.circle,
                          border: Border.all(color: D.paper, width: 2),
                        ),
                        child: Icon(Icons.check_rounded, size: 13, color: D.onGreen),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 32,
                child: Text(
                  service.name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: inter(12, medium, D.caption, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Une ligne avec un rond en pointillés : ajouter le sien, chercher dans un relevé.
class _Wide extends StatelessWidget {
  const _Wide({required this.icon, required this.title, required this.line, required this.onTap});

  final IconData icon;
  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: D.margin, vertical: 8),
        child: Row(
          children: [
            CustomPaint(
              painter: _DashedRing(D.grey),
              child: SizedBox(width: 46, height: 46, child: Icon(icon, size: 22, color: D.ink)),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: inter(16, medium, D.ink, spacing: -0.2)),
                  const SizedBox(height: 2),
                  Text(line, style: inter(13.5, regular, D.caption)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRing extends CustomPainter {
  _DashedRing(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).deflate(0.7);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = color;
    const n = 26;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(box, i * 2 * math.pi / n, math.pi / n, false, pen);
    }
  }

  @override
  bool shouldRepaint(_DashedRing old) => old.color != color;
}

/// Seconde étape : le prix, tapé sur le clavier de la page ou changé en glissant un chiffre, et le reste dans une
/// phrase dont on touche les mots.
class PricePage extends StatefulWidget {
  const PricePage({super.key, required this.store, required this.draft, required this.adding, this.onSave});

  final AppStore store;
  final Subscription draft;
  final bool adding;

  /// Ce qu'on fait de l'abonnement ; sans précision, il est enregistré et on revient à l'écran d'où l'on vient.
  final ValueChanged<Subscription>? onSave;

  @override
  State<PricePage> createState() => _PricePageState();
}

class _PricePageState extends State<PricePage> {
  AppStore get store => widget.store;
  late Subscription _d = widget.draft;

  /// Le prix tel que tapé, avec un point pour les centimes.
  late String _typed = _d.cents == 0 ? '' : _written(_d.cents);

  // Ce que [Subscription.copyWith] ne remplace pas par rien.
  late String? _category = _d.category;
  late String? _note = _d.note;
  late DateTime? _until = _d.until;
  late int _trial = _d.trialDays;
  late PayCard? _card = _d.card;

  /// Le jour d'où part l'abonnement : celui du premier paiement, ou du début de l'essai.
  late DateTime _from = _d.start.subtract(Duration(days: _trial));

  static String _written(int cents) {
    final f = (cents % 100).toString().padLeft(2, '0');
    return cents % 100 == 0 ? '${cents ~/ 100}' : '${cents ~/ 100}.$f';
  }

  int get _cents => parseCents(_typed) ?? 0;
  bool get _valid => _cents > 0 && _d.name.trim().isNotEmpty;

  Subscription get _result => Subscription(
    id: _d.id,
    name: _d.name.trim(),
    serviceId: _d.serviceId,
    color: _d.color,
    icon: _d.icon,
    cents: _cents,
    start: _from.add(Duration(days: _trial)),
    unit: _d.unit,
    every: _d.every,
    card: _card,
    ended: _d.ended,
    category: _category,
    note: _note,
    until: _until,
    trialDays: _trial,
  );

  void _key(String key) {
    tick();
    setState(() {
      if (key == '<') {
        if (_typed.isNotEmpty) _typed = _typed.substring(0, _typed.length - 1);
      } else if (key == '.') {
        if (!_typed.contains('.') && store.money.decimals > 0) _typed = '${_typed.isEmpty ? '0' : _typed}.';
      } else {
        final dot = _typed.indexOf('.');
        if (dot >= 0 && _typed.length - dot > 2) return;
        if (dot < 0 && _typed.length >= 7) return;
        _typed = _typed == '0' ? key : '$_typed$key';
      }
    });
  }

  void _save() {
    final result = _result;
    thud();
    final onSave = widget.onSave;
    if (onSave != null) {
      Navigator.of(context).pop();
      onSave(result);
    } else if (widget.adding) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      store.save(result);
    } else {
      Navigator.of(context).pop();
      store.save(result);
    }
  }

  // ---- Les mots de la phrase ----

  Future<void> _pickCycle() async {
    final picked = await pickOne(
      context,
      tr('How often do you pay?', 'Vous payez tous les combien ?'),
      [for (final c in cycles) (c, cycleLabel(c.$1, c.$2))],
      selected: (_d.unit, _d.every),
    );
    if (picked != null) setState(() => _d = _d.copyWith(unit: picked.$1, every: picked.$2));
  }

  Future<void> _pickFrom() async {
    final picked = await pickDate(
      context,
      store,
      title: _trial > 0
          ? tr('The trial starts', 'L’essai commence')
          : tr('A day you paid, or will pay', 'Un jour où vous avez payé, ou paierez'),
      selected: _from,
    );
    if (picked != null) setState(() => _from = picked.$1!);
  }

  Future<void> _pickUntil() async {
    final picked = await pickDate(
      context,
      store,
      title: tr('Until when?', 'Jusqu’à quand ?'),
      selected: _until ?? _from.add(const Duration(days: 365)),
      none: tr('Until I cancel', 'Jusqu’à ce que je résilie'),
    );
    if (picked != null) setState(() => _until = picked.$1);
  }

  Future<void> _pickCategory() async {
    final picked = await pickOne(context, tr('File it under', 'Le ranger dans'), [
      for (final c in Category.values) (c, c.label),
    ], selected: Category.of(_result));
    if (picked != null) setState(() => _category = picked.name);
  }

  Future<void> _pickTrial() async {
    final picked = await pickOne(context, tr('Free trial first?', 'Un essai gratuit d’abord ?'), [
      (0, tr('No trial', 'Pas d’essai')),
      for (final n in const [3, 7, 14, 30, 60, 90]) (n, tr('$n days', '$n jours')),
    ], selected: _trial);
    if (picked != null) setState(() => _trial = picked);
  }

  Future<void> _pickNote() async {
    final text = await pickText(
      context,
      'Note',
      text: _note ?? '',
      hint: tr('Shared with…', 'Partagé avec…'),
      max: 160,
      lines: 3,
    );
    if (text != null) setState(() => _note = text.isEmpty ? null : text);
  }

  Future<void> _pickCard() async {
    final picked = await showSheet<(PayCard?,)>(context, (_) => _CardSheet(store: store, selected: _card));
    if (picked != null) setState(() => _card = picked.$1);
  }

  Future<void> _rename() async {
    final name = await pickText(
      context,
      tr('What is it called?', 'Comment s’appelle-t-il ?'),
      text: _d.name,
      hint: tr('Name', 'Nom'),
    );
    if (name != null && name.isNotEmpty) setState(() => _d = _d.copyWith(name: name));
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyH = math.min(58.0, media.size.height * 0.066);
    return Material(
      color: D.paper,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(top: media.padding.top + 4, bottom: 12),
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(padding: EdgeInsets.only(left: 10), child: BackAction()),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(D.margin, 4, D.margin, 0),
                      child: Row(
                        children: [
                          Pressable(
                            label: tr('Change icon and colour', 'Changer l’icône et la couleur'),
                            onTap: () => openLook(context, store, _d, onChanged: (d) => setState(() => _d = d)),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                SpinningCoin(CoinLook.of(_d, store.catalog), size: 64, touch: false),
                                Positioned(
                                  right: -4,
                                  bottom: -4,
                                  child: Container(
                                    width: 25,
                                    height: 25,
                                    decoration: BoxDecoration(
                                      color: D.ink,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: D.paper, width: 2),
                                    ),
                                    child: Icon(Icons.edit_rounded, size: 12, color: D.paper),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Pressable(
                              onTap: _rename,
                              child: Text(
                                _d.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: inter(26, semibold, D.ink, spacing: -0.8),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    PriceField(
                      typed: _typed,
                      symbol: store.money.symbol,
                      symbolFirst: store.money.symbolFirst,
                      separator: store.money.decimalSeparator,
                      onChanged: (t) => setState(() => _typed = t),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(D.margin, 2, D.margin, 16),
                      child: Text(
                        _typed.isEmpty
                            ? tr(
                                'What it costs ${perCycle(_d.unit, _d.every)}',
                                'Ce qu’il coûte ${perCycle(_d.unit, _d.every)}',
                              )
                            : tr(
                                'Drag a digit up or down to change it',
                                'Glissez un chiffre vers le haut ou le bas pour le changer',
                              ),
                        style: inter(14, regular, D.caption),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: D.margin),
                      child: Sentence([
                        (tr('I pay ', 'Je paie '), null),
                        (cyclePhrase(_d.unit, _d.every), _pickCycle),
                        (tr(' from ', ' à partir du '), null),
                        (dayMonthYear(_from), _pickFrom),
                        (' ', null),
                        (
                          _until == null
                              ? tr('until I cancel', 'jusqu’à ma résiliation')
                              : tr('until ${dayMonthYear(_until!)}', 'jusqu’au ${dayMonthYear(_until!)}'),
                          _pickUntil,
                        ),
                        (tr('. File it under ', '. À ranger dans '), null),
                        (Category.of(_result).label, _pickCategory),
                        (tr(', paid with ', ', payé avec '), null),
                        (_card?.full ?? tr('a card', 'une carte'), _pickCard),
                        ('. ', null),
                        (
                          _trial == 0
                              ? tr('Free trial first', 'Essai gratuit d’abord')
                              : tr('$_trial days free first', '$_trial jours gratuits d’abord'),
                          _pickTrial,
                        ),
                        (_trial == 0 ? tr('? ', '\u00A0? ') : '. ', null),
                        (
                          _note == null ? tr('Add a note', 'Ajouter une note') : tr('Note: $_note', 'Note : $_note'),
                          _pickNote,
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
              Keypad(height: keyH, separator: store.money.decimalSeparator, onKey: _key),
              const SizedBox(height: 8),
              ArcButton(
                widget.adding ? tr('Add ${_d.name}', 'Ajouter ${_d.name}') : tr('Save', 'Enregistrer'),
                enabled: _valid,
                onTap: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Le prix en très grand, avec son curseur. Chaque chiffre se change en le glissant vers le haut ou le bas.
class PriceField extends StatelessWidget {
  const PriceField({
    super.key,
    required this.typed,
    required this.symbol,
    required this.symbolFirst,
    required this.separator,
    required this.onChanged,
  });

  final String typed;
  final String symbol;
  final bool symbolFirst;
  final String separator;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final empty = typed.isEmpty;
    final sign = Padding(
      padding: EdgeInsets.only(top: 11, right: symbolFirst ? 6 : 0, left: symbolFirst ? 0 : 6),
      child: Text(symbol, style: inter(30, semibold, D.grey, height: 1)),
    );
    return Semantics(
      label: empty ? tr('Price', 'Prix') : '${typed.replaceAll('.', separator)} $symbol',
      excludeSemantics: true,
      child: SizedBox(
        height: 84,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: D.margin),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (symbolFirst) sign,
                if (empty)
                  Text('0', style: inter(68, bold, D.greyLight, height: 1.15, spacing: -2.4))
                else
                  for (var i = 0; i < typed.length; i++)
                    if (typed[i] == '.')
                      Text(separator, style: inter(68, bold, D.ink, height: 1.15, spacing: -2.4))
                    else
                      _DigitWheel(
                        key: ValueKey(i),
                        digit: int.parse(typed[i]),
                        onChanged: (d) => onChanged(typed.replaceRange(i, i + 1, '$d')),
                      ),
                const _Caret(),
                if (!symbolFirst) sign,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Caret extends StatefulWidget {
  const _Caret();

  @override
  State<_Caret> createState() => _CaretState();
}

class _CaretState extends State<_Caret> {
  @override
  Widget build(BuildContext context) =>
      Container(width: 2.6, height: 62, margin: const EdgeInsets.only(top: 9, left: 2), color: D.green);
}

class _DigitWheel extends StatefulWidget {
  const _DigitWheel({super.key, required this.digit, required this.onChanged});

  final int digit;
  final ValueChanged<int> onChanged;

  @override
  State<_DigitWheel> createState() => _DigitWheelState();
}

class _DigitWheelState extends State<_DigitWheel> with SingleTickerProviderStateMixin {
  static const _pitch = 46.0;

  /// Le décalage en cours, en points ; il revient à zéro quand on lâche.
  late final _off = AnimationController.unbounded(vsync: this, value: 0);
  late final _pop = widget.digit;

  @override
  void dispose() {
    _off.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d) {
    var off = _off.value + d.delta.dy;
    // Vers le haut, le chiffre monte.
    while (off <= -_pitch / 2) {
      off += _pitch;
      _turn(1);
    }
    while (off >= _pitch / 2) {
      off -= _pitch;
      _turn(-1);
    }
    _off.value = off;
  }

  late int _now = _pop;

  void _turn(int by) {
    tick();
    _now = (_now + by + 10) % 10;
    widget.onChanged(_now);
  }

  @override
  Widget build(BuildContext context) {
    final w = textWidth('${widget.digit}', inter(68, bold, D.ink)) - 2.4;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => _now = widget.digit,
      onVerticalDragUpdate: _drag,
      onVerticalDragEnd: (_) => _off.animateTo(0, duration: const Duration(milliseconds: 180), curve: Curves.easeOut),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: w,
        height: 80,
        child: CustomPaint(painter: _WheelPainter(widget.digit, _off)),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.digit, this.off) : super(repaint: off);

  final int digit;
  final Animation<double> off;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2 + 1.2, 40);
    final o = off.value;
    drawText(canvas, '$digit', inter(68, o.abs() < 1 ? bold : semibold, D.ink), c + Offset(0, o));
    if (o.abs() < 1) return;
    final far = (o.abs() / 23).clamp(0.0, 1.0);
    final next = o < 0 ? (digit + 1) % 10 : (digit + 9) % 10;
    drawText(
      canvas,
      '$next',
      inter(60, regular, D.ink.withValues(alpha: 0.35 * far)),
      c + Offset(0, o + (o < 0 ? 52 : -52)),
    );
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.digit != digit;
}

/// Le clavier de la page : de grands chiffres sans touches dessinées.
class Keypad extends StatelessWidget {
  const Keypad({super.key, required this.height, required this.separator, required this.onKey});

  final double height;
  final String separator;
  final ValueChanged<String> onKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
            ['.', '0', '<'],
          ])
            Row(
              children: [
                for (final key in row)
                  Expanded(
                    child: Pressable(
                      label: key == '<' ? tr('Delete a digit', 'Effacer un chiffre') : null,
                      onTap: () => onKey(key),
                      child: SizedBox(
                        height: height,
                        child: Center(
                          child: key == '<'
                              ? Icon(Icons.backspace_outlined, size: 23, color: D.caption)
                              : Text(key == '.' ? separator : key, style: inter(27, medium, D.ink)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// La carte qui paie : celles déjà notées, aucune, ou une nouvelle (sa marque et ses quatre derniers chiffres).
class _CardSheet extends StatefulWidget {
  const _CardSheet({required this.store, required this.selected});

  final AppStore store;
  final PayCard? selected;

  @override
  State<_CardSheet> createState() => _CardSheetState();
}

class _CardSheetState extends State<_CardSheet> {
  final _digits = TextEditingController();
  late CardBrand? _brand = widget.store.cards.isEmpty && widget.selected == null ? CardBrand.visa : null;

  @override
  void dispose() {
    _digits.dispose();
    super.dispose();
  }

  void _done(PayCard? card) => Navigator.of(context).pop((card,));

  @override
  Widget build(BuildContext context) {
    final known = {...widget.store.cards, ?widget.selected}.toList();
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(tr('Paid with', 'Payé avec')),
          Padding(
            padding: const EdgeInsets.fromLTRB(D.margin, 16, D.margin, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Choice(
                  tr('Not set', 'Non précisé'),
                  selected: widget.selected == null && _brand == null,
                  onTap: () => _done(null),
                ),
                for (final card in known)
                  Choice(
                    card.full,
                    leading: CardMark(card.brand, width: 22),
                    selected: _brand == null && card == widget.selected,
                    onTap: () => _done(card),
                  ),
                Choice(
                  tr('New card', 'Nouvelle carte'),
                  selected: _brand != null,
                  onTap: () => setState(() => _brand ??= CardBrand.visa),
                ),
              ],
            ),
          ),
          if (_brand != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(D.margin, 22, D.margin, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final brand in CardBrand.values)
                        Semantics(
                          selected: brand == _brand,
                          child: Pressable(
                            label: PayCard.brandName(brand),
                            onTap: () => setState(() => _brand = brand),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: brand == _brand ? D.ink : D.ink.withValues(alpha: 0),
                                  width: 2,
                                ),
                              ),
                              child: CardMark(brand, width: 42),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(tr('Last 4 digits', '4 derniers chiffres'), style: inter(15.5, regular, D.caption)),
                      ),
                      SizedBox(
                        width: 90,
                        child: TextField(
                          key: const ValueKey('last4'),
                          controller: _digits,
                          textAlign: TextAlign.right,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          style: inter(19, semibold, D.ink, tabular: true),
                          cursorColor: D.green,
                          decoration: InputDecoration.collapsed(
                            hintText: '1234',
                            hintStyle: inter(19, semibold, D.greyLight),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr(
                      'Never the full number: this is only a label.',
                      'Jamais le numéro entier : ce n’est qu’une étiquette.',
                    ),
                    style: inter(13.5, regular, D.caption),
                  ),
                  const SizedBox(height: 18),
                  MainButton(
                    tr('Use this card', 'Utiliser cette carte'),
                    onTap: () => _done(PayCard(_brand!, _digits.text.length == 4 ? _digits.text : '')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
