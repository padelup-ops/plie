import 'dart:convert';
import 'dart:math' as math;

import 'catalog.dart';
import 'coin.dart';
import 'pickers.dart';
import 'l10n.dart';
import 'model.dart';
import 'money.dart';
import 'widget_data.dart';

/// Ce que l'app Apple Watch affiche, écrit par l'iPhone à chaque changement et envoyé à la montre jumelée.
///
/// C'est la fiche des widgets ([widgetSnapshot]), avec de quoi dessiner le mois entier : elle commence au premier
/// jour du mois, et porte le total de chaque mois. Comme eux, la montre n'a plus qu'à regarder quel jour on est :
/// elle reste juste jour après jour, même loin du téléphone.
///
/// L'app de la montre est gratuite. Les complications, comme les widgets, font partie de Subflip Pro : elles lisent
/// `pro` dans la même fiche.
String watchSnapshot({
  required List<Subscription> subs,
  required Catalog catalog,
  required DateTime today,
  required Money money,
  required bool pro,
  required int weekStart,
  int limit = 500,
}) {
  final start = day(today.year, today.month, 1);
  final end = dateOnly(today).add(const Duration(days: widgetDays));
  var (table, due) = dueTable(
    subs: subs,
    catalog: catalog,
    money: money,
    start: start,
    end: end,
    more: (sub) {
      final look = CoinLook.of(sub, catalog);
      return {'b': hexOf(look.brand), 'o': hexOf(onColor(look.brand)), 'y': cycleLabel(sub.unit, sub.every)};
    },
  );
  var until = epochDay(end) - 35;
  if (due.length > limit) {
    until = math.min(until, due[limit - widgetRows][0] as int);
    due = due.sublist(0, limit);
  }
  final first = start.year * 12 + start.month - 1;
  // Le dernier mois de la fiche peut être coupé : la montre ne le montre pas.
  final last = DateTime.fromMillisecondsSinceEpoch((until + 1) * Duration.millisecondsPerDay, isUtc: true);
  return jsonEncode({
    'v': 1,
    'pro': pro,
    'until': until,
    't': {
      'left': tr('Left to pay', 'Reste à payer'),
      'zero': money.format(0),
      'today': tr('Today', 'Aujourd’hui'),
      'tomorrow': tr('Tomorrow', 'Demain'),
      'in': tr('in # days', 'dans # jours'),
      'next': tr('Next up', 'À venir'),
      'none': tr('No payments ahead', 'Aucun paiement à venir'),
      'empty': tr('Add a subscription on your iPhone', 'Ajoutez un abonnement sur votre iPhone'),
      'stale': tr('Open $appName on your iPhone', 'Ouvrez $appName sur votre iPhone'),
      'lock': tr('Comes with $appName Pro', 'Fait partie de $appName Pro'),
      'price': tr('Price', 'Prix'),
      'cycle': tr('Billing cycle', 'Rythme'),
      'date': tr('Next payment', 'Prochain paiement'),
    },
    // Les jours de la semaine, dans l'ordre choisi dans l'app, et le premier d'entre eux (1 = lundi).
    'w': [for (var i = 0; i < 7; i++) weekdayInitial((weekStart - 1 + i) % 7 + 1)],
    'ws': weekStart,
    'months': [
      for (var i = first; i < last.year * 12 + last.month - 1; i++)
        [
          i,
          monthTitle(i % 12 + 1),
          money.format(occurrencesIn(subs, i ~/ 12, i % 12 + 1).fold(0, (sum, o) => sum + o.sub.cents)),
        ],
    ],
    'subs': table,
    'due': due,
  });
}
