import 'catalog.dart';
import 'model.dart';

/// Un abonnement reconnu dans un relevé.
class Found {
  Found({required this.service, required this.cents, required this.dates, required this.unit, required this.line});

  final Service service;

  /// Le prix du paiement le plus récent.
  final int cents;

  /// Les jours de paiement trouvés, du plus ancien au plus récent.
  final List<DateTime> dates;
  final CycleUnit unit;

  /// La ligne du relevé où il a été vu en dernier.
  final String line;

  Subscription toSubscription(String id) =>
      Subscription(id: id, name: service.name, serviceId: service.id, cents: cents, start: dates.first, unit: unit);
}

/// Les noms trop ordinaires pour être reconnus seuls : il faut une de ces écritures-là.
const _strict = {
  'x': ['x corp', 'x premium', 'twitter'],
  'box': ['box.com', 'box inc'],
  'max': ['max.com', 'hbo max', 'help.max'],
  'free': ['free mobile', 'free telecom', 'free haut debit'],
  'orange': ['orange sa', 'orange france', 'orange mobile', 'orange internet'],
  'things': ['culturedcode'],
  'hey': ['hey.com', '37signals'],
  'calm': ['calm.com', 'calm premium'],
  'medium': ['medium.com', 'medium membership'],
  'linear': ['linear.app', 'linear orbit'],
  'ea': ['ea play', 'electronic arts'],
  'claude': ['claude', 'anthropic'],
  'chatgpt': ['chatgpt', 'openai'],
  'proton': ['proton ag', 'proton.me'],
  'uber': ['uber one'],
  'canva': ['canva'],
  'mega': ['mega limited', 'mega.nz'],
  'kindle': ['kindle unltd', 'kindle unlimited'],
  'amazonprime': ['amazon prime', 'prime membership', 'amzn prime', 'amazon.fr prime'],
  'primevideo': ['prime video', 'primevideo'],
  'icloud': ['icloud', 'apple.com/bill', 'itunes.com/bill'],
  'youtube': ['youtube premium', 'google youtube', 'youtubepremium'],
  'youtubemusic': ['youtube music'],
  'steam': ['steamgames', 'steam purchase'],
  'canalplus': ['canal+', 'canal plus', 'canalplus'],
  'disneyplus': ['disney+', 'disney plus', 'disneyplus'],
  'paramountplus': ['paramount+', 'paramount plus', 'paramountplus'],
  'nytimes': ['nytimes', 'new york times'],
  'microsoft365': ['microsoft 365', 'microsoft*365', 'office 365', 'microsoft*office'],
  'bouygues': ['bouygues telecom'],
  'sketch': ['sketch b.v', 'sketch.com'],
  'framer': ['framer.com', 'framer b.v'],
  'raycast': ['raycast'],
  'scribd': ['scribd'],
  'bumble': ['bumble'],
  'loom': ['loom.com', 'loom inc'],
  'plex': ['plex inc', 'plex.tv', 'plex pass'],
  'tidal': ['tidal.com', 'tidal music', 'tidal hifi'],
  'cursor': ['cursor.', 'cursor ai', 'anysphere'],
  'monday': ['monday.com'],
  'revolut': ['revolut premium', 'revolut metal', 'revolut plus', 'revolut ultra'],
  'n26': ['n26 smart', 'n26 you', 'n26 metal', 'n26 go'],
  'feedly': ['feedly'],
};

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i', //
  'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u',
};

String _plain(String text) => text.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

const _monthNames = {
  'jan': 1, 'feb': 2, 'fev': 2, 'mar': 3, 'apr': 4, 'avr': 4, 'may': 5, 'mai': 5, 'jun': 6, 'juin': 6, //
  'jul': 7, 'juil': 7, 'aug': 8, 'aou': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

int? _month(String word) =>
    word.startsWith('juin') ? 6 : (word.startsWith('juil') ? 7 : _monthNames[word.substring(0, 3)]);

final _iso = RegExp(r'\b(20\d\d)[-/.](\d{1,2})[-/.](\d{1,2})\b');
final _numeric = RegExp(r'\b(\d{1,2})[/.-](\d{1,2})(?:[/.-](20\d\d|\d\d))?\b(?![.,]\d)');
const _names = r'(jan|feb|fev|mar|apr|avr|may|mai|jun|juin|jul|juil|aug|aou|sep|oct|nov|dec)[a-z]*\.?';
final _dayName = RegExp('\\b(\\d{1,2})(?:er|st|nd|rd|th)?\\s+$_names(?:\\s+(20\\d\\d))?\\b');
final _nameDay = RegExp('\\b$_names\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(20\\d\\d))?\\b');
final _amount = RegExp(r'(?<![\d.,])(\d{1,3}(?:[ \u00A0\u202F.,]\d{3})+|\d{1,6})[.,](\d{2})(?!\d)');

/// La date écrite dans une ligne, et la ligne sans elle (un « 12.01 » ne doit pas passer pour un prix).
(DateTime?, String) _dateIn(String line, DateTime today, bool monthFirst) {
  DateTime? make(int? y, int m, int d) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    if (y != null) return day(y < 100 ? 2000 + y : y, m, d);
    // Sans année : la dernière fois que ce jour est passé.
    final date = day(today.year, m, d);
    return date.isAfter(today) ? day(today.year - 1, m, d) : date;
  }

  var m = _iso.firstMatch(line);
  if (m != null) {
    return (make(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!)), line.replaceRange(m.start, m.end, ' '));
  }
  m = _dayName.firstMatch(line);
  if (m != null) {
    return (make(int.tryParse(m[3] ?? ''), _month(m[2]!)!, int.parse(m[1]!)), line.replaceRange(m.start, m.end, ' '));
  }
  m = _nameDay.firstMatch(line);
  if (m != null) {
    return (make(int.tryParse(m[3] ?? ''), _month(m[1]!)!, int.parse(m[2]!)), line.replaceRange(m.start, m.end, ' '));
  }
  m = _numeric.firstMatch(line);
  if (m != null) {
    final a = int.parse(m[1]!), b = int.parse(m[2]!);
    // 12/01 se lit selon le pays, sauf quand un des deux nombres dépasse douze.
    final first = a > 12 ? false : (b > 12 ? true : monthFirst);
    return (make(int.tryParse(m[3] ?? ''), first ? a : b, first ? b : a), line.replaceRange(m.start, m.end, ' '));
  }
  return (null, line);
}

int? _centsIn(String line) {
  final m = _amount.firstMatch(line);
  if (m == null) return null;
  final cents = int.parse(m[1]!.replaceAll(RegExp(r'\D'), '')) * 100 + int.parse(m[2]!);
  return cents == 0 ? null : cents;
}

/// Cherche les services connus dans le texte d'un relevé, ligne par ligne, sans rien envoyer nulle part : le nom,
/// le prix, les dates, et le rythme d'après l'écart entre deux paiements. Du plus cher au moins cher.
List<Found> findSubscriptions(String text, Catalog catalog, DateTime today, {bool monthFirst = true}) {
  final keys = <(String, Service)>[
    for (final s in catalog.all)
      for (final key in _strict[s.id] ?? [_plain(s.name)]) (key, s),
  ]..sort((a, b) => b.$1.length.compareTo(a.$1.length));
  bool holds(String line, String key) {
    for (var at = line.indexOf(key); at >= 0; at = line.indexOf(key, at + 1)) {
      final before = at == 0 ? ' ' : line[at - 1];
      final after = at + key.length >= line.length ? ' ' : line[at + key.length];
      final letter = RegExp('[a-z0-9]');
      if (!letter.hasMatch(before) && (!letter.hasMatch(after) || !letter.hasMatch(key[key.length - 1]))) return true;
    }
    return false;
  }

  final lines = [
    for (final l in text.split('\n'))
      if (l.trim().isNotEmpty) l.trim(),
  ];
  final hits = <String, List<(DateTime, int, String)>>{};
  final byId = <String, Service>{};
  DateTime? lastDate;
  for (var i = 0; i < lines.length; i++) {
    final (date, rest) = _dateIn(_plain(lines[i]), today, monthFirst);
    if (date != null) lastDate = date;
    final service = keys.where((k) => holds(rest, k.$1)).firstOrNull?.$2;
    if (service == null) continue;
    // Un relevé copié met parfois le prix, ou la date, à la ligne suivante.
    var cents = _centsIn(rest);
    var when = date;
    if ((cents == null || when == null) && i + 1 < lines.length) {
      final (nextDate, nextRest) = _dateIn(_plain(lines[i + 1]), today, monthFirst);
      if (keys.every((k) => !holds(nextRest, k.$1))) {
        cents ??= _centsIn(nextRest);
        when ??= nextDate;
      }
    }
    if (cents == null) continue;
    byId[service.id] = service;
    final at = when ?? lastDate ?? today;
    (hits[service.id] ??= []).add((at.isAfter(today) ? today : at, cents, lines[i]));
  }
  final out = <Found>[];
  for (final MapEntry(key: id, value: list) in hits.entries) {
    list.sort((a, b) => a.$1.compareTo(b.$1));
    final dates = {for (final h in list) h.$1}.toList();
    var unit = CycleUnit.month;
    if (dates.length > 1) {
      final gap = dates.last.difference(dates[dates.length - 2]).inDays;
      if (gap >= 6 && gap <= 8) unit = CycleUnit.week;
      if (gap > 330) unit = CycleUnit.year;
    }
    out.add(Found(service: byId[id]!, cents: list.last.$2, dates: dates, unit: unit, line: list.last.$3));
  }
  out.sort((a, b) => b.cents.compareTo(a.cents));
  return out;
}
