import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'l10n.dart';
import 'model.dart';
import 'phone.dart';
import 'pro_sheet.dart';
import 'store.dart';
import 'widgets.dart';

/// Les rythmes proposés.
const cycles = [
  (CycleUnit.week, 1),
  (CycleUnit.week, 2),
  (CycleUnit.month, 1),
  (CycleUnit.month, 2),
  (CycleUnit.month, 3),
  (CycleUnit.month, 6),
  (CycleUnit.year, 1),
  (CycleUnit.year, 2),
];

String cycleLabel(CycleUnit unit, int every) => switch ((unit, every)) {
  (CycleUnit.week, 1) => tr('Weekly', 'Chaque semaine'),
  (CycleUnit.month, 1) => tr('Monthly', 'Chaque mois'),
  (CycleUnit.year, 1) => tr('Yearly', 'Chaque année'),
  (CycleUnit.week, _) => tr('Every $every weeks', 'Toutes les $every semaines'),
  (CycleUnit.month, _) => tr('Every $every months', 'Tous les $every mois'),
  (CycleUnit.year, _) => tr('Every $every years', 'Tous les $every ans'),
};

/// Le rythme au milieu d'une phrase : « every month », « tous les mois ».
String cyclePhrase(CycleUnit unit, int every) => switch ((unit, every)) {
  (CycleUnit.week, 1) => tr('every week', 'chaque semaine'),
  (CycleUnit.month, 1) => tr('every month', 'chaque mois'),
  (CycleUnit.year, 1) => tr('every year', 'chaque année'),
  _ => cycleLabel(unit, every).toLowerCase(),
};

/// Le rythme après un prix : « a month », « par mois ».
String perCycle(CycleUnit unit, int every) => switch ((unit, every)) {
  (CycleUnit.week, 1) => tr('a week', 'par semaine'),
  (CycleUnit.month, 1) => tr('a month', 'par mois'),
  (CycleUnit.year, 1) => tr('a year', 'par an'),
  _ => cycleLabel(unit, every).toLowerCase(),
};

/// Remet un abonnement résilié. La version gratuite garde sa limite : pleine, elle propose Subflip Pro d'abord.
Future<bool> bringBack(BuildContext context, AppStore store, Subscription sub) async {
  if (!sub.example && !store.canAdd) {
    await openPro(context, store);
    if (!store.canAdd) return false;
  }
  store.restore(sub.id);
  return true;
}

/// Un choix dans une liste, présenté dans un panneau. Rend null si on le referme.
Future<T?> pickOne<T>(BuildContext context, String title, List<(T, String)> options, {T? selected}) {
  return showSheet<T>(
    context,
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(title),
        const SizedBox(height: 10),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(D.margin, 0, D.margin, MediaQuery.paddingOf(context).bottom + 16),
            children: [
              for (final (value, label) in options)
                Semantics(
                  selected: value == selected,
                  child: Pressable(
                    onTap: () {
                      tick();
                      Navigator.of(context).pop(value);
                    },
                    child: SizedBox(
                      height: 52,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              style: inter(17, value == selected ? semibold : medium, D.ink, spacing: -0.3),
                            ),
                          ),
                          if (value == selected) Icon(Icons.check_rounded, size: 22, color: D.green),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Le choix d'une date. [none] : le texte du choix « pas de date », s'il existe ; il rend alors `(null,)`.
Future<(DateTime?,)?> pickDate(
  BuildContext context,
  AppStore store, {
  required String title,
  required DateTime selected,
  String? none,
}) {
  return showSheet<(DateTime?,)>(
    context,
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(title),
        const SizedBox(height: 8),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.paddingOf(context).bottom + 14),
            child: Column(
              children: [
                MiniCalendar(
                  selected: selected,
                  today: store.today,
                  weekStart: store.weekStart,
                  onPick: (date) {
                    tick();
                    Navigator.of(context).pop((date,));
                  },
                ),
                if (none != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: TextAction(
                      none,
                      icon: Icons.all_inclusive_rounded,
                      onTap: () => Navigator.of(context).pop((null,)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Un texte à écrire, dans un panneau. Rend null si on le referme, une chaîne vide si on l'efface.
Future<String?> pickText(
  BuildContext context,
  String title, {
  String text = '',
  String hint = '',
  int max = 40,
  int lines = 1,
}) {
  return showSheet<String>(context, (_) => _TextSheet(title: title, text: text, hint: hint, max: max, lines: lines));
}

class _TextSheet extends StatefulWidget {
  const _TextSheet({
    required this.title,
    required this.text,
    required this.hint,
    required this.max,
    required this.lines,
  });

  final String title;
  final String text;
  final String hint;
  final int max;
  final int lines;

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_text.text.trim());

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(widget.title),
        Padding(
          padding: const EdgeInsets.fromLTRB(D.margin, 16, D.margin, 16),
          child: TextField(
            controller: _text,
            autofocus: true,
            maxLength: widget.max,
            maxLines: widget.lines,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: widget.lines == 1 ? TextInputAction.done : TextInputAction.newline,
            onSubmitted: (_) => _done(),
            style: inter(22, medium, D.ink, spacing: -0.5),
            cursorColor: D.green,
            decoration: InputDecoration.collapsed(
              hintText: widget.hint,
              hintStyle: inter(22, medium, D.greyLight, spacing: -0.5),
            ).copyWith(counterText: ''),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(D.margin, 0, D.margin, MediaQuery.paddingOf(context).bottom + 14),
          child: MainButton(tr('Done', 'Terminé'), onTap: _done),
        ),
      ],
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

      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 10),
              Expanded(child: Text('${monthTitle(_month.month)} ${_month.year}', style: inter(15, semibold, D.ink))),
              IconAction(
                Icons.chevron_left_rounded,
                label: tr('Previous month', 'Mois précédent'),
                onTap: () => _move(-1),
              ),
              IconAction(Icons.chevron_right_rounded, label: tr('Next month', 'Mois suivant'), onTap: () => _move(1)),
            ],
          ),
          Row(
            children: [
              for (var col = 0; col < 7; col++)
                Expanded(
                  child: Center(
                    child: Text(weekdayShort((widget.weekStart - 1 + col) % 7 + 1), style: inter(11, regular, D.grey)),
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
    if (!grid.inMonth(date)) return const SizedBox(height: 42);
    final selected = date == widget.selected;
    final today = date == widget.today;
    return Semantics(
      selected: selected,
      child: Pressable(
        label: fullDate(date),
        onTap: () => widget.onPick(date),
        child: SizedBox(
          height: 42,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? D.green : const Color(0x00000000),
                border: today && !selected ? Border.all(color: D.greyLight) : null,
              ),
              child: ExcludeSemantics(
                child: Text('${date.day}', style: inter(15, medium, selected ? D.onGreen : D.ink)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
