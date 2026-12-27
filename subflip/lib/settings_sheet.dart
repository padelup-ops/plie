import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'edit_sheet.dart';
import 'home.dart';
import 'l10n.dart';
import 'model.dart';
import 'money.dart';
import 'store.dart';
import 'widgets.dart';

Future<void> openSettings(BuildContext context, AppStore store) {
  return showSheet<void>(context, (_) => SettingsSheet(store: store));
}

/// Le panneau derrière le « i » : ce que coûtent les abonnements, les réglages, la liste complète.
class SettingsSheet extends StatefulWidget {
  const SettingsSheet({super.key, required this.store});

  final AppStore store;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  bool _currencies = false;

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final money = store.money;
    final perMonth = store.subs.fold(0.0, (sum, s) => sum + s.centsPerMonth);
    final subs = [...store.subs]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final label = inter(15, medium, D.ink);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(tr('Settings', 'Réglages')),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (subs.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F7F9),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _Figure(
                              money.format(perMonth.round()),
                              tr('per month on average', 'par mois en moyenne'),
                            ),
                          ),
                          Container(width: 0.5, height: 34, color: D.line),
                          Expanded(child: _Figure(money.format((perMonth * 12).round()), tr('per year', 'par an'))),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Pressable(
                        onTap: () => setState(() => _currencies = !_currencies),
                        child: SizedBox(
                          height: 54,
                          child: Row(
                            children: [
                              Expanded(child: Text(tr('Currency', 'Devise'), style: label)),
                              Text(
                                money.symbol == store.currency ? store.currency : '${store.currency} · ${money.symbol}',
                                style: inter(15, medium, D.pillText),
                              ),
                              const SizedBox(width: 6),
                              AnimatedRotation(
                                turns: _currencies ? 0.5 : 0,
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
                        child: _currencies
                            ? Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final code in currencies)
                                      Choice(
                                        code,
                                        selected: code == store.currency,
                                        onTap: () => store.setCurrency(code),
                                      ),
                                  ],
                                ),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                      const Hairline(),
                      SizedBox(
                        height: 62,
                        child: Row(
                          children: [
                            Expanded(child: Text(tr('Week starts on', 'La semaine commence le'), style: label)),
                            Choice(
                              weekdayLong(DateTime.monday),
                              selected: store.weekStart == DateTime.monday,
                              onTap: () => store.setWeekStart(DateTime.monday),
                            ),
                            const SizedBox(width: 8),
                            Choice(
                              weekdayLong(DateTime.sunday),
                              selected: store.weekStart == DateTime.sunday,
                              onTap: () => store.setWeekStart(DateTime.sunday),
                            ),
                          ],
                        ),
                      ),
                      const Hairline(),
                    ],
                  ),
                ),
                if (subs.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 6),
                    child: Semantics(
                      header: true,
                      child: Text(tr('All subscriptions', 'Tous les abonnements'), style: inter(13, semibold, D.grey)),
                    ),
                  ),
                  for (final sub in subs)
                    PaymentRow(
                      store: store,
                      occurrence: Occurrence(sub, sub.nextFrom(store.today)),
                      trailing: cycleLabel(sub.unit, sub.every),
                      onTap: () {
                        final navigator = Navigator.of(context);
                        navigator.pop();
                        openEditor(navigator.context, store, existing: sub);
                      },
                    ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
                  child: Text(
                    [
                      tr(
                        'Everything stays on this phone: no account, and nothing is sent anywhere.',
                        'Tout reste sur ce téléphone : pas de compte, et rien n’est envoyé nulle part.',
                      ),
                      tr(
                        'Names and logos belong to their owners and only help you recognise your subscriptions. '
                            '$appName is not affiliated with any of these services.',
                        'Les noms et les logos appartiennent à leurs propriétaires et servent seulement à reconnaître '
                            'vos abonnements. $appName n’est affilié à aucun de ces services.',
                      ),
                    ].join('\n\n'),
                    style: inter(12, regular, D.grey, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.amount, this.caption);

  final String amount;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(amount, style: inter(20, bold, D.ink)),
          ),
        ),
        const SizedBox(height: 3),
        Text(caption, textAlign: TextAlign.center, style: inter(12, regular, D.grey)),
      ],
    );
  }
}
