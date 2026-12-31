import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'catalog.dart';
import 'l10n.dart';
import 'model.dart';
import 'money.dart';

/// Le nombre de jours pendant lesquels un widget reste juste sans que l'app soit rouverte.
const widgetDays = 400;

/// Le nombre de paiements à venir qu'un widget peut montrer.
const widgetRows = 6;

/// Le lien d'un widget verrouillé : il ouvre l'app sur la feuille de Subflip Pro.
const proLink = 'subflip://pro';

/// Un jour, compté depuis le 1er janvier 1970 : c'est ainsi que les widgets comparent les dates.
int epochDay(DateTime date) => date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

String hexOf(Color color) => '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Ce que les widgets de l'écran d'accueil affichent, écrit par l'app à chaque changement.
///
/// Les widgets font partie de Subflip Pro : sans lui, la fiche ne contient aucun abonnement, seulement de quoi
/// inviter à débloquer. Avec lui, elle porte les paiements des [days] jours à venir, déjà mis en forme (prix,
/// dates, ce qui reste à payer dans le mois à partir de chaque paiement) : le widget n'a plus qu'à regarder quel
/// jour on est. Il reste donc juste jour après jour sans que l'app soit rouverte, jusqu'au jour `until`.
String widgetSnapshot({
  required List<Subscription> subs,
  required Catalog catalog,
  required DateTime today,
  required Money money,
  required bool pro,
  int days = widgetDays,
  int limit = 600,
}) {
  final texts = {
    'left': tr('Left this month', 'Reste ce mois-ci'),
    'zero': money.format(0),
    'today': tr('Today', 'Aujourd’hui'),
    'tomorrow': tr('Tomorrow', 'Demain'),
    'none': tr('No payments ahead', 'Aucun paiement à venir'),
    'empty': tr('Add a subscription in $appName', 'Ajoutez un abonnement dans $appName'),
    'stale': tr('Open $appName to refresh', 'Ouvrez $appName pour actualiser'),
    'lock': tr('Widgets come with $appName Pro', 'Les widgets font partie de $appName Pro'),
    'unlock': tr('Unlock', 'Débloquer'),
  };
  if (!pro) return jsonEncode({'v': 1, 'pro': false, 't': texts});

  final start = dateOnly(today);
  final end = start.add(Duration(days: days));
  var (table, due) = dueTable(subs: subs, catalog: catalog, money: money, start: start, end: end);
  // Le dernier jour où la fiche suffit encore : il faut qu'il reste après lui de quoi remplir un widget.
  var until = epochDay(end) - 35;
  if (due.length > limit) {
    until = math.min(until, due[limit - widgetRows][0] as int);
    due = due.sublist(0, limit);
  }
  return jsonEncode({'v': 1, 'pro': true, 'until': until, 't': texts, 'subs': table, 'due': due});
}

/// Les abonnements et leurs paiements du jour [start] au jour [end], déjà mis en forme pour un widget ou une montre.
///
/// Un paiement : son jour, le rang de son abonnement, ce qui reste à payer dans le mois à partir de lui, sa date en
/// peu de place, et son mois (année x 12 + mois, janvier = 0). [more] complète la fiche d'un abonnement.
(List<Map<String, Object>>, List<List<Object>>) dueTable({
  required List<Subscription> subs,
  required Catalog catalog,
  required Money money,
  required DateTime start,
  required DateTime end,
  Map<String, Object> Function(Subscription sub)? more,
}) {
  final index = <String, int>{};
  final table = <Map<String, Object>>[];
  final due = <List<Object>>[];
  for (var year = start.year, month = start.month; !day(year, month, 1).isAfter(end);) {
    final all = occurrencesIn(subs, year, month);
    // Ce qui reste à payer dans le mois à partir de chaque paiement, lui compris.
    final left = List<int>.filled(all.length, 0);
    for (var i = all.length - 1, sum = 0; i >= 0; i--) {
      left[i] = sum += all[i].sub.cents;
    }
    for (var i = 0; i < all.length; i++) {
      final Occurrence(:sub, :date) = all[i];
      if (date.isBefore(start) || date.isAfter(end)) continue;
      final at = index.putIfAbsent(sub.id, () {
        final service = catalog.of(sub);
        table.add({
          'n': sub.name,
          'p': money.format(sub.cents),
          // Le dessin du service (une image livrée avec le widget), ou l'initiale sur la couleur choisie.
          if (service.id.isNotEmpty) 's': service.id,
          'c': hexOf(service.bg),
          'f': hexOf(service.fg),
          'l': service.mono ?? (sub.name.trim().isEmpty ? '?' : sub.name.trim().characters.first.toUpperCase()),
          ...?more?.call(sub),
        });
        return table.length - 1;
      });
      due.add([epochDay(date), at, money.format(left[i]), dayShort(date), year * 12 + month - 1]);
    }
    month++;
    if (month > 12) {
      month = 1;
      year++;
    }
  }
  return (table, due);
}

/// L'écran d'accueil du téléphone, vu par l'app : elle y dépose ce que ses widgets affichent.
/// Les tests le remplacent par un faux.
abstract class WidgetBoard {
  Future<void> publish(String snapshot);

  /// Envoie à l'Apple Watch ce qu'elle affiche (lib/watch_data.dart).
  Future<void> publishWatch(String snapshot) async {}
}

/// Les widgets du téléphone (iPhone et Android), joints par un canal de l'app.
class PhoneWidgetBoard extends WidgetBoard {
  static const _channel = MethodChannel('subflip/widget');

  @override
  Future<void> publish(String snapshot) => _send('save', snapshot);

  @override
  Future<void> publishWatch(String snapshot) => _send('watch', snapshot);

  Future<void> _send(String what, String snapshot) async {
    try {
      await _channel.invokeMethod<void>(what, snapshot);
    } catch (_) {
      // Un téléphone sans widgets ni montre ne doit pas arrêter l'app.
    }
  }
}
