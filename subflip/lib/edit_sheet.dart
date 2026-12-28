import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'calendar_page.dart';
import 'cards.dart';
import 'catalog.dart';
import 'design.dart';
import 'l10n.dart';
import 'model.dart';
import 'pro_sheet.dart';
import 'store.dart';
import 'tile.dart';
import 'widgets.dart';

/// Ouvre le panneau d'un abonnement : [existing] pour le modifier, sinon pour en ajouter un
/// (prélevé le [date] si on vient d'un jour du calendrier). Quand la version gratuite est pleine, la feuille
/// de Subflip Pro passe d'abord ; l'ajout suit si l'achat est fait.
Future<void> openEditor(BuildContext context, AppStore store, {Subscription? existing, DateTime? date}) async {
  if (existing == null && !store.canAdd) {
    await openPro(context, store);
    if (!store.canAdd || !context.mounted) return;
  }
  return showSheet<void>(context, (_) => EditorSheet(store: store, existing: existing, date: date));
}

/// Les rythmes proposés.
const cycles = [
  (CycleUnit.week, 1),
  (CycleUnit.month, 1),
  (CycleUnit.month, 3),
  (CycleUnit.month, 6),
  (CycleUnit.year, 1),
];

String cycleLabel(CycleUnit unit, int every) => switch ((unit, every)) {
  (CycleUnit.week, 1) => tr('Weekly', 'Chaque semaine'),
  (CycleUnit.month, 1) => tr('Monthly', 'Chaque mois'),
  (CycleUnit.year, 1) => tr('Yearly', 'Chaque année'),
  (CycleUnit.week, _) => tr('Every $every weeks', 'Toutes les $every semaines'),
  (CycleUnit.month, _) => tr('Every $every months', 'Tous les $every mois'),
  (CycleUnit.year, _) => tr('Every $every years', 'Tous les $every ans'),
};

/// Les couleurs proposées pour la tuile d'un abonnement qui n'est pas dans le catalogue.
const tileColors = [
  0xFF191919, 0xFF3B5BDB, 0xFF0CA678, 0xFFF08C00, 0xFFE03131, 0xFFAE3EC9, 0xFF1098AD, 0xFF868E96, //
];

class EditorSheet extends StatefulWidget {
  const EditorSheet({super.key, required this.store, this.existing, this.date});

  final AppStore store;
  final Subscription? existing;
  final DateTime? date;

  @override
  State<EditorSheet> createState() => _EditorSheetState();
}

class _EditorSheetState extends State<EditorSheet> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _priceFocus = FocusNode();

  /// Vrai tant qu'on choisit le service (première étape d'un ajout).
  late bool _picking = widget.existing == null;
  String? _serviceId;
  int _color = tileColors[1];
  CycleUnit _unit = CycleUnit.month;
  int _every = 1;
  late DateTime _date = widget.date ?? widget.store.today;
  bool _calendarOpen = false;
  bool _confirmDelete = false;
  PayCard? _card;

  /// La carte qu'on est en train de noter ; null quand on n'en ajoute pas.
  CardBrand? _newBrand;
  final _digits = TextEditingController();

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    final sub = widget.existing;
    if (sub != null) {
      _serviceId = store.catalog.byId(sub.serviceId)?.id;
      _name.text = sub.name;
      _price.text = store.money.plain(sub.cents);
      _color = sub.color;
      _unit = sub.unit;
      _every = sub.every;
      _date = sub.start;
      _card = sub.card;
    }
    _search.addListener(() => setState(() {}));
    _name.addListener(() => setState(() {}));
    _price.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _price.dispose();
    _priceFocus.dispose();
    _digits.dispose();
    super.dispose();
  }

  void _choose(Service? service, {String name = ''}) {
    setState(() {
      _picking = false;
      _serviceId = service?.id;
      _name.text = service?.name ?? name;
    });
    // Le nom est déjà là : la suite, c'est le prix.
    if (_name.text.isNotEmpty) _priceFocus.requestFocus();
  }

  int? get _cents {
    final cents = parseCents(_price.text);
    return cents == null || cents <= 0 ? null : cents;
  }

  bool get _valid => _name.text.trim().isNotEmpty && _cents != null;

  /// La nouvelle carte telle que tapée ; sans les quatre chiffres, la marque suffit.
  PayCard get _typedCard => PayCard(_newBrand!, _digits.text.length == 4 ? _digits.text : '');

  /// Remet un abonnement coupé ; il recompte dans la limite de la version gratuite.
  Future<void> _bringBack() async {
    if (await bringBack(context, store, widget.existing!) && mounted) Navigator.of(context).pop();
  }

  void _save() {
    if (!_valid) return;
    store.save(
      Subscription(
        id: widget.existing?.id ?? store.newId(),
        name: _name.text.trim(),
        serviceId: _serviceId,
        color: _color,
        cents: _cents!,
        start: _date,
        unit: _unit,
        every: _every,
        card: _newBrand == null ? _card : _typedCard,
        ended: widget.existing?.ended,
      ),
    );
    Navigator.of(context).pop();
  }

  void _delete() {
    if (!_confirmDelete) {
      setState(() => _confirmDelete = true);
      return;
    }
    store.remove(widget.existing!.id);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => _picking ? _picker(context) : _form(context);

  // ---- Première étape : quel service ? ----

  Widget _picker(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final all = [...store.catalog.all]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final found = query.isEmpty ? all : all.where((s) => s.name.toLowerCase().contains(query)).toList();
    final exact = found.any((s) => s.name.toLowerCase() == query);
    final typed = _search.text.trim();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(tr('New subscription', 'Nouvel abonnement')),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: D.pill, borderRadius: BorderRadius.circular(13)),
              child: Row(
                children: [
                  const GlyphIcon(Glyph.search, size: 19, color: D.grey),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      autocorrect: false,
                      textInputAction: TextInputAction.search,
                      style: inter(16, regular, D.ink),
                      cursorColor: D.ink,
                      decoration: InputDecoration.collapsed(
                        hintText: tr('Search a service', 'Chercher un service'),
                        hintStyle: inter(16, regular, D.grey),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                if (query.isEmpty) ...[
                  _ServiceRow(
                    tile: const _PlusTile(),
                    name: tr('Something else', 'Autre abonnement'),
                    onTap: () => _choose(null),
                  ),
                  _Section(tr('Popular', 'Populaires')),
                  for (final s in store.catalog.all.where((s) => s.top))
                    _ServiceRow(tile: ServiceTile(s, size: 36), name: s.name, onTap: () => _choose(s)),
                  _Section(tr('All services', 'Tous les services')),
                ],
                for (final s in found)
                  _ServiceRow(tile: ServiceTile(s, size: 36), name: s.name, onTap: () => _choose(s)),
                if (query.isNotEmpty && !exact)
                  _ServiceRow(
                    tile: ServiceTile(Service.custom(typed, _color), size: 36),
                    name: tr('Add “$typed”', 'Ajouter « $typed »'),
                    onTap: () => _choose(null, name: typed),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- Seconde étape : le prix, le rythme, la date ----

  Widget _form(BuildContext context) {
    final service = store.catalog.byId(_serviceId) ?? Service.custom(_name.text, _color);
    final adding = widget.existing == null;
    final money = store.money;
    final symbolFirst = money.format(100).startsWith(money.symbol);
    final label = inter(15, medium, D.ink);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          adding ? tr('New subscription', 'Nouvel abonnement') : tr('Subscription', 'Abonnement'),
          onBack: adding ? () => setState(() => _picking = true) : null,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ServiceTile(service, size: 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextField(
                        controller: _name,
                        autofocus: adding && _name.text.isEmpty,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        maxLength: 40,
                        style: inter(20, semibold, D.ink),
                        cursorColor: D.ink,
                        decoration: InputDecoration.collapsed(
                          hintText: tr('Name', 'Nom'),
                          hintStyle: inter(20, semibold, D.greyLight),
                        ).copyWith(counterText: ''),
                        onSubmitted: (_) => _priceFocus.requestFocus(),
                      ),
                    ),
                  ],
                ),
                if (_serviceId == null) ...[
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final color in tileColors)
                        Semantics(
                          selected: color == _color,
                          child: Pressable(
                            label: tr('Tile color', 'Couleur de la tuile'),
                            onTap: () => setState(() => _color = color),
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: color == _color ? D.ink : const Color(0x00000000), width: 2),
                              ),
                              padding: const EdgeInsets.all(3.5),
                              child: DecoratedBox(
                                decoration: BoxDecoration(color: Color(color), shape: BoxShape.circle),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                const Hairline(),
                SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      Text(tr('Price', 'Prix'), style: label),
                      const SizedBox(width: 16),
                      if (symbolFirst) Text(money.symbol, style: inter(17, semibold, D.grey)),
                      Expanded(
                        child: TextField(
                          controller: _price,
                          focusNode: _priceFocus,
                          autofocus: adding && _name.text.isNotEmpty,
                          textAlign: symbolFirst ? TextAlign.left : TextAlign.right,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                            LengthLimitingTextInputFormatter(10),
                          ],
                          style: inter(17, semibold, D.ink),
                          cursorColor: D.ink,
                          decoration: InputDecoration.collapsed(
                            hintText: money.plain(0),
                            hintStyle: inter(17, semibold, D.greyLight),
                          ),
                          onSubmitted: (_) => _save(),
                        ),
                      ),
                      if (!symbolFirst) ...[
                        const SizedBox(width: 5),
                        Text(money.symbol, style: inter(17, semibold, D.grey)),
                      ],
                    ],
                  ),
                ),
                const Hairline(),
                const SizedBox(height: 16),
                Text(tr('Billed', 'Prélèvement'), style: label),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (unit, every) in cycles)
                      Choice(
                        cycleLabel(unit, every),
                        selected: unit == _unit && every == _every,
                        onTap: () => setState(() {
                          _unit = unit;
                          _every = every;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Hairline(),
                Pressable(
                  onTap: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() => _calendarOpen = !_calendarOpen);
                  },
                  child: SizedBox(
                    height: 56,
                    child: Row(
                      children: [
                        Expanded(child: Text(tr('Payment date', 'Date de paiement'), style: label)),
                        Text(fullDate(_date), style: inter(15, medium, D.pillText)),
                        const SizedBox(width: 6),
                        AnimatedRotation(
                          turns: _calendarOpen ? 0.5 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: const GlyphIcon(Glyph.down, size: 18, color: D.pillText),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: _calendarOpen
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: MiniCalendar(
                            selected: _date,
                            today: store.today,
                            weekStart: store.weekStart,
                            onPick: (date) => setState(() => _date = date),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
                Text(
                  tr(
                    'Any day it was or will be charged. The next payments follow from it.',
                    'Un jour où il a été ou sera prélevé. Les paiements suivants en découlent.',
                  ),
                  style: inter(12, regular, D.grey, height: 1.35),
                ),
                const SizedBox(height: 16),
                const Hairline(),
                const SizedBox(height: 16),
                Text(tr('Paid with', 'Payé avec'), style: label),
                const SizedBox(height: 10),
                ..._cardChoices(),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(24, 8, 24, adding ? 20 : 4),
          child: MainButton(adding ? tr('Add', 'Ajouter') : tr('Save', 'Enregistrer'), enabled: _valid, onTap: _save),
        ),
        if (widget.existing?.ended case final ended?)
          Pressable(
            onTap: _bringBack,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Text(
                tr('Cut on ${dayInSentence(ended)}. Bring it back', 'Coupé le ${dayInSentence(ended)}. Le remettre'),
                textAlign: TextAlign.center,
                style: inter(15, medium, D.ink),
              ),
            ),
          ),
        if (!adding)
          Pressable(
            onTap: _delete,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 22),
              child: Text(
                _confirmDelete
                    ? tr('Tap again to delete', 'Touchez encore pour supprimer')
                    : tr('Delete this subscription', 'Supprimer cet abonnement'),
                textAlign: TextAlign.center,
                style: inter(15, _confirmDelete ? semibold : medium, D.red),
              ),
            ),
          ),
      ],
    );
  }

  /// Les cartes déjà notées, « Aucune », et de quoi en noter une autre (la marque et les quatre derniers chiffres).
  List<Widget> _cardChoices() {
    final known = {...store.cards, ?widget.existing?.card}.toList();
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          Choice(
            tr('Not set', 'Non précisé'),
            selected: _card == null && _newBrand == null,
            onTap: () => setState(() {
              _card = null;
              _newBrand = null;
            }),
          ),
          for (final card in known)
            Choice(
              card.full,
              selected: _newBrand == null && card == _card,
              onTap: () => setState(() {
                _card = card;
                _newBrand = null;
              }),
            ),
          Choice(
            tr('New card', 'Nouvelle carte'),
            selected: _newBrand != null,
            onTap: () => setState(() => _newBrand ??= CardBrand.visa),
          ),
        ],
      ),
      if (_newBrand != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: const Color(0xFFF7F7F9), borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final brand in CardBrand.values)
                    Semantics(
                      selected: brand == _newBrand,
                      child: Pressable(
                        label: PayCard.brandName(brand),
                        onTap: () => setState(() => _newBrand = brand),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: brand == _newBrand ? D.ink : const Color(0x00000000), width: 2),
                          ),
                          child: CardMark(brand, width: 39),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(tr('Last 4 digits', '4 derniers chiffres'), style: inter(14, medium, D.pillText)),
                  ),
                  SizedBox(
                    width: 84,
                    child: TextField(
                      key: const ValueKey('last4'),
                      controller: _digits,
                      textAlign: TextAlign.right,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                      style: inter(17, semibold, D.ink, tabular: true),
                      cursorColor: D.ink,
                      decoration: InputDecoration.collapsed(
                        hintText: '1234',
                        hintStyle: inter(17, semibold, D.greyLight),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ];
  }
}

/// Remet un abonnement coupé. La version gratuite garde sa limite : pleine, elle propose Subflip Pro d'abord.
Future<bool> bringBack(BuildContext context, AppStore store, Subscription sub) async {
  if (!sub.example && !store.canAdd) {
    await openPro(context, store);
    if (!store.canAdd) return false;
  }
  store.restore(sub.id);
  return true;
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 6),
      child: Semantics(header: true, child: Text(title, style: inter(13, semibold, D.grey))),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.tile, required this.name, required this.onTap});

  final Widget tile;
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: Row(
          children: [
            tile,
            const SizedBox(width: 14),
            Expanded(
              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(16, medium, D.ink)),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlusTile extends StatelessWidget {
  const _PlusTile();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(color: D.pill, borderRadius: BorderRadius.circular(36 * D.tileRadius)),
      child: const Center(child: GlyphIcon(Glyph.plus, size: 20, color: D.pillText, stroke: 2)),
    );
  }
}

/// Un petit calendrier pour choisir une date, dans le style de la grande page.
class MiniCalendar extends StatefulWidget {
  const MiniCalendar({
    super.key,
    required this.selected,
    required this.today,
    required this.weekStart,
    required this.onPick,
  });

  final DateTime selected;
  final DateTime today;
  final int weekStart;
  final ValueChanged<DateTime> onPick;

  @override
  State<MiniCalendar> createState() => _MiniCalendarState();
}

class _MiniCalendarState extends State<MiniCalendar> {
  late DateTime _month = day(widget.selected.year, widget.selected.month, 1);

  void _move(int months) => setState(() => _month = day(_month.year, _month.month + months, 1));

  @override
  Widget build(BuildContext context) {
    final grid = MonthGrid(_month.year, _month.month, widget.weekStart);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      decoration: BoxDecoration(color: const Color(0xFFF7F7F9), borderRadius: BorderRadius.circular(18)),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 10),
              Expanded(child: Text('${monthTitle(_month.month)} ${_month.year}', style: inter(15, semibold, D.ink))),
              BarButton(Glyph.back, size: 18, label: tr('Previous month', 'Mois précédent'), onTap: () => _move(-1)),
              Transform.flip(
                flipX: true,
                child: BarButton(Glyph.back, size: 18, label: tr('Next month', 'Mois suivant'), onTap: () => _move(1)),
              ),
            ],
          ),
          Row(
            children: [
              for (var col = 0; col < 7; col++)
                Expanded(
                  child: Center(
                    child: Text(
                      weekdayShort((widget.weekStart - 1 + col) % 7 + 1),
                      style: inter(11, regular, D.weekday),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var row = 0; row < grid.rows; row++)
            Row(children: [for (var col = 0; col < 7; col++) Expanded(child: _cell(grid, grid.days[row * 7 + col]))]),
        ],
      ),
    );
  }

  Widget _cell(MonthGrid grid, DateTime date) {
    if (!grid.inMonth(date)) return const SizedBox(height: 38);
    final selected = date == widget.selected;
    final today = date == widget.today;
    return Semantics(
      selected: selected,
      child: Pressable(
        label: fullDate(date),
        onTap: () => widget.onPick(date),
        child: SizedBox(
          height: 38,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? D.ink : const Color(0x00000000),
                border: today && !selected ? Border.all(color: D.greyLight) : null,
              ),
              child: ExcludeSemantics(child: Text('${date.day}', style: inter(14, medium, selected ? D.paper : D.ink))),
            ),
          ),
        ),
      ),
    );
  }
}
