import 'l10n.dart';
import 'model.dart';
import 'money.dart';

/// Quand rappeler un paiement : le jour même, la veille, trois jours ou une semaine avant.
const remindLeads = [0, 1, 2, 3, 4, 5, 6, 7];

/// Les heures proposées pour le rappel, en minutes depuis minuit.
const remindTimes = [8 * 60, 9 * 60, 12 * 60, 18 * 60, 20 * 60];

/// iOS ne garde que 64 notifications en attente par app : on en pose un peu moins, les plus proches.
const remindLimit = 60;

/// Un rappel à poser sur le téléphone : un par jour de paiement, même si plusieurs abonnements tombent ce jour-là.
class Reminder {
  const Reminder({required this.id, required this.at, required this.due, required this.title, required this.body});

  /// Le jour du paiement compté depuis 1970 : le même d'un calcul à l'autre, donc un rappel reposé remplace
  /// l'ancien au lieu de s'y ajouter.
  final int id;

  /// L'heure du téléphone à laquelle le rappel doit s'afficher.
  final DateTime at;

  /// Le jour du paiement.
  final DateTime due;
  final String title;
  final String body;
}

/// Les notifications du téléphone, vues par l'app. Les tests les remplacent par un faux.
abstract class Notifier {
  /// Demande au téléphone le droit d'afficher des notifications ; vrai s'il est accordé.
  Future<bool> request();

  /// Vrai si les notifications sont permises, sans rien demander.
  Future<bool> allowed();

  /// Ouvre les réglages de notification de l'app sur le téléphone.
  Future<void> openSettings();

  /// Remplace tous les rappels en attente par ceux-ci.
  Future<void> replace(List<Reminder> reminders);
}

/// Les rappels à poser à partir de [now] (l'heure du téléphone) : un par jour de paiement, [daysBefore] jours
/// avant, à [minuteOfDay] ; les [limit] plus proches, sur un peu plus d'un an. Les abonnements de l'exemple
/// n'ont pas de rappel.
List<Reminder> planReminders({
  required List<Subscription> subs,
  required DateTime now,
  required int daysBefore,
  required int minuteOfDay,
  required Money money,
  int limit = remindLimit,
  int months = 14,
}) {
  final real = [
    for (final sub in subs)
      if (!sub.example) sub,
  ];
  final out = <Reminder>[];
  if (real.isEmpty) return out;
  final epoch = day(1970, 1, 1);
  // Un rappel dont l'heure vient juste de passer, ou passe dans l'instant, n'est pas posé.
  final earliest = now.add(const Duration(minutes: 1));
  var year = now.year, month = now.month;
  for (var i = 0; i < months && out.length < limit; i++) {
    // Les paiements du mois arrivent rangés par date : les jours restent dans l'ordre.
    final byDay = <DateTime, List<Subscription>>{};
    for (final o in occurrencesIn(real, year, month)) {
      (byDay[o.date] ??= []).add(o.sub);
    }
    for (final MapEntry(key: due, value: paying) in byDay.entries) {
      final at = DateTime(due.year, due.month, due.day - daysBefore, minuteOfDay ~/ 60, minuteOfDay % 60);
      if (!at.isAfter(earliest)) continue;
      final (title, body) = reminderText(paying, due, daysBefore, money);
      out.add(Reminder(id: due.difference(epoch).inDays, at: at, due: due, title: title, body: body));
      if (out.length >= limit) break;
    }
    month++;
    if (month > 12) {
      month = 1;
      year++;
    }
  }
  return out;
}

/// « today », « tomorrow », « in 3 days (Thursday, Jan 28) » : quand tombe le paiement, vu du rappel.
String _when(int daysBefore, DateTime due) => switch (daysBefore) {
  0 => tr('today', 'aujourd’hui'),
  1 => tr('tomorrow', 'demain'),
  7 => tr('in a week (${dayInSentence(due)})', 'dans une semaine (${dayInSentence(due)})'),
  _ => tr('in $daysBefore days (${dayInSentence(due)})', 'dans $daysBefore jours (${dayInSentence(due)})'),
};

/// Le titre et le texte du rappel d'un jour de paiement.
(String, String) reminderText(List<Subscription> due, DateTime date, int daysBefore, Money money) {
  final when = _when(daysBefore, date);
  if (due.length == 1) {
    final sub = due.first;
    return ('${sub.name} · ${money.format(sub.cents)}', tr('Due $when', 'Paiement $when'));
  }
  final total = money.format(due.fold(0, (sum, sub) => sum + sub.cents));
  final names = [for (final sub in due) sub.name];
  final shown = names.length > 4
      ? '${names.take(3).join(', ')} ${tr('and ${names.length - 3} more', 'et ${names.length - 3} autres')}'
      : names.join(', ');
  final start = when[0].toUpperCase() + when.substring(1);
  return (
    tr('${due.length} payments · $total', '${due.length} paiements · $total'),
    tr('$start: $shown', '$start : $shown'),
  );
}

/// « 9 AM », « 9:00 » ou « 9 h » : une heure de rappel, comme le téléphone l'écrit.
String remindTimeLabel(int minuteOfDay, {required bool use24h}) {
  final hour = minuteOfDay ~/ 60, minute = minuteOfDay % 60;
  final minutes = minute.toString().padLeft(2, '0');
  if (L.fr) return minute == 0 ? '$hour h' : '$hour h $minutes';
  if (use24h) return '$hour:$minutes';
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '${minute == 0 ? '$h' : '$h:$minutes'} ${hour < 12 ? 'AM' : 'PM'}';
}

/// « Same day », « 1 day before »… : le choix du délai dans les réglages.
String remindLeadLabel(int daysBefore) => switch (daysBefore) {
  0 => tr('Same day', 'Le jour même'),
  1 => tr('1 day before', 'La veille'),
  7 => tr('1 week before', '1 semaine avant'),
  _ => tr('$daysBefore days before', '$daysBefore jours avant'),
};
