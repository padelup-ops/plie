import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'edit_sheet.dart';
import 'home.dart';
import 'l10n.dart';
import 'model.dart';
import 'money.dart';
import 'pro.dart';
import 'pro_sheet.dart';
import 'reminders.dart';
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
    store.pro.addListener(_changed);
  }

  @override
  void dispose() {
    store.pro.removeListener(_changed);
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
                      _ProRow(store: store),
                      const Hairline(),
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
                      if (store.canRemind) ...[_Reminders(store: store), const Hairline()],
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

/// La ligne de Subflip Pro : où en est la version gratuite, et le bouton qui ouvre la feuille d'achat.
class _ProRow extends StatelessWidget {
  const _ProRow({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final pro = store.pro;
    final used = store.counted > Pro.freeLimit ? Pro.freeLimit : store.counted;
    final row = SizedBox(
      height: 66,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$appName Pro', style: inter(15, medium, D.ink)),
                const SizedBox(height: 3),
                Text(
                  pro.owned
                      ? tr('Unlimited subscriptions and widgets', 'Abonnements illimités et widgets')
                      : tr(
                          '$used of ${Pro.freeLimit} subscriptions in the free version',
                          '$used abonnements sur ${Pro.freeLimit} dans la version gratuite',
                        ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: inter(12, regular, D.grey),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (pro.owned) ...[
            const GlyphIcon(Glyph.check, size: 16, color: D.green, stroke: 2.4),
            const SizedBox(width: 6),
            Text(tr('Unlocked', 'Débloqué'), style: inter(15, medium, D.green)),
          ] else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(color: D.ink, borderRadius: BorderRadius.circular(18)),
              child: Text(tr('Unlock', 'Débloquer'), style: inter(14, medium, D.paper)),
            ),
        ],
      ),
    );
    if (pro.owned) return row;
    return Pressable(onTap: () => openPro(context, store), child: row);
  }
}

/// Les rappels de paiement : l'interrupteur, puis combien de jours avant et à quelle heure.
class _Reminders extends StatefulWidget {
  const _Reminders({required this.store});

  final AppStore store;

  @override
  State<_Reminders> createState() => _RemindersState();
}

class _RemindersState extends State<_Reminders> with WidgetsBindingObserver {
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
    if (_wanted) {
      _set(true);
    } else {
      _check();
    }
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

  @override
  Widget build(BuildContext context) {
    final use24h = MediaQuery.alwaysUse24HourFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 62,
          child: Row(
            children: [
              Expanded(child: Text(tr('Payment reminders', 'Rappels de paiement'), style: inter(15, medium, D.ink))),
              Toggle(value: store.remind, onChanged: _set, label: tr('Payment reminders', 'Rappels de paiement')),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: store.remind
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final days in remindLeads)
                            Choice(
                              remindLeadLabel(days),
                              selected: days == store.remindDays,
                              onTap: () => store.setRemindDays(days),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final time in remindTimes)
                            Choice(
                              remindTimeLabel(time, use24h: use24h),
                              selected: time == store.remindAt,
                              onTap: () => store.setRemindAt(time),
                            ),
                        ],
                      ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        if (_blocked)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    tr(
                      'Notifications are turned off for $appName on this phone, so reminders can’t show.',
                      'Les notifications de $appName sont coupées sur ce téléphone : les rappels ne peuvent pas s’afficher.',
                    ),
                    style: inter(13, regular, D.red, height: 1.35),
                  ),
                ),
                Pressable(
                  onTap: store.openNotificationSettings,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4, right: 12),
                    child: Text(
                      tr('Open the phone’s settings', 'Ouvrir les réglages du téléphone'),
                      style: inter(14, medium, D.ink),
                    ),
                  ),
                ),
              ],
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
