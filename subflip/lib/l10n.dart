import 'dart:ui';

/// Le nom de l'app, tel qu'il s'écrit dans ses textes.
const appName = 'Subflip';

/// Les textes de l'app : en anglais, ou en français quand le téléphone est en français.
abstract final class L {
  static bool fr = false;

  static void use(Locale locale) {
    fr = locale.languageCode == 'fr';
  }
}

String tr(String en, String fr) => L.fr ? fr : en;

const _monthsEn = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _monthsFr = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin', //
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
];
const _shortEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _shortFr = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
const _daysEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _daysFr = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];

String _capital(String s) => s[0].toUpperCase() + s.substring(1);

/// « December » ou « Décembre » : le nom du mois en tête de page.
String monthTitle(int month) => L.fr ? _capital(_monthsFr[month - 1]) : _monthsEn[month - 1];

/// Le nom du mois au milieu d'une phrase.
String monthInSentence(int month) => L.fr ? _monthsFr[month - 1] : _monthsEn[month - 1];

String monthShort(int month) => L.fr ? _shortFr[month - 1] : _shortEn[month - 1];

/// [weekday] comme dans DateTime : 1 = lundi, 7 = dimanche.
String weekdayLong(int weekday) => L.fr ? _daysFr[weekday - 1] : _daysEn[weekday - 1];

String weekdayShort(int weekday) => weekdayLong(weekday).substring(0, 3);

/// « Tomorrow, Dec 18 », « Monday, Dec 21 » : la date d'un paiement dans la liste.
String dueLine(DateTime date, DateTime today) {
  final days = date.difference(today).inDays;
  if (L.fr) {
    final day = '${date.day} ${_shortFr[date.month - 1]}';
    if (days == 0) return "Aujourd'hui, $day";
    if (days == 1) return 'Demain, $day';
    if (days == -1) return 'Hier, $day';
    return '${_daysFr[date.weekday - 1]} $day';
  }
  final day = '${_shortEn[date.month - 1]} ${date.day}';
  if (days == 0) return 'Today, $day';
  if (days == 1) return 'Tomorrow, $day';
  if (days == -1) return 'Yesterday, $day';
  return '${_daysEn[date.weekday - 1]}, $day';
}

/// « Mon, Dec 28 » ou « lun. 28 déc. » : un jour en peu de place, dans un widget.
String dayShort(DateTime date) {
  if (L.fr) {
    return '${_daysFr[date.weekday - 1].substring(0, 3).toLowerCase()}. ${date.day} ${_shortFr[date.month - 1]}';
  }
  return '${_daysEn[date.weekday - 1].substring(0, 3)}, ${_shortEn[date.month - 1]} ${date.day}';
}

/// « Thursday, Jan 28 » ou « jeudi 28 janv. » : un jour au milieu d'une phrase.
String dayInSentence(DateTime date) {
  if (L.fr) return '${_daysFr[date.weekday - 1].toLowerCase()} ${date.day} ${_shortFr[date.month - 1]}';
  return '${_daysEn[date.weekday - 1]}, ${_shortEn[date.month - 1]} ${date.day}';
}

/// « December 18, 2026 » : une date entière, dans le formulaire.
String fullDate(DateTime date) {
  if (L.fr) return '${date.day == 1 ? '1er' : date.day} ${_monthsFr[date.month - 1]} ${date.year}';
  return '${_monthsEn[date.month - 1]} ${date.day}, ${date.year}';
}

/// La phrase sous le montant : ce qui reste ce mois-ci, ce qui est dû un mois à venir, ce qui a été payé.
String amountCaption(int year, int month, DateTime today) {
  final gap = (year - today.year) * 12 + month - today.month;
  if (gap == 0) return tr('Remaining this month', 'Reste à payer ce mois-ci');
  final name = monthInSentence(month) + (gap.abs() >= 12 ? ' $year' : '');
  if (gap > 0) return tr('Due in $name', 'À payer en $name');
  return tr('Paid in $name', 'Payé en $name');
}
