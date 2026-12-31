import 'cards.dart';
import 'l10n.dart';

/// Une date sans heure. Tout le calcul se fait en UTC pour que les changements d'heure ne décalent rien.
DateTime day(int year, int month, int d) => DateTime.utc(year, month, d);

DateTime dateOnly(DateTime moment) => DateTime.utc(moment.year, moment.month, moment.day);

int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

enum CycleUnit { week, month, year }

/// L'image « une lettre sur la couleur choisie » ([Subscription.icon]).
const letterIcon = 'letter';

/// Un abonnement : un prix, un premier paiement, et un rythme (toutes les [every] semaines, mois ou années).
class Subscription {
  const Subscription({
    required this.id,
    required this.name,
    required this.cents,
    required this.start,
    this.serviceId,
    this.color = 0xFF3B5BDB,
    this.unit = CycleUnit.month,
    this.every = 1,
    this.example = false,
    this.card,
    this.ended,
    this.icon,
    this.category,
    this.note,
    this.until,
    this.trialDays = 0,
  });

  final String id;
  final String name;

  /// Le service du catalogue, ou null pour un abonnement saisi à la main (tuile de couleur [color]).
  final String? serviceId;
  final int color;

  /// Le prix en centièmes de l'unité de la devise.
  final int cents;
  final DateTime start;
  final CycleUnit unit;
  final int every;

  /// Vrai pour un abonnement de l'exemple (« Voir un exemple ») : il ne compte pas dans la limite de la
  /// version gratuite, n'a pas de rappel, et s'en va quand on ajoute un abonnement à soi.
  final bool example;

  /// La carte qui le paie, si elle est notée.
  final PayCard? card;

  /// Le jour à partir duquel il ne se paie plus, une fois marqué comme résilié. Null tant qu'il court.
  final DateTime? ended;

  /// L'image choisie à la place du logo : [letterIcon], ou le nom d'une icône (lib/icons.dart), sur [color].
  final String? icon;

  /// Le rangement choisi ; sans choix, celui du service (lib/categories.dart).
  final String? category;
  final String? note;

  /// Le dernier jour où il peut encore être prélevé, s'il a une fin prévue.
  final DateTime? until;

  /// Les jours d'essai gratuit avant [start], le premier paiement.
  final int trialDays;

  Subscription copyWith({
    String? name,
    String? serviceId,
    bool clearService = false,
    int? color,
    int? cents,
    DateTime? start,
    CycleUnit? unit,
    int? every,
    bool? example,
    PayCard? card,
    DateTime? ended,
    bool clearEnded = false,
    String? icon,
    bool clearIcon = false,
  }) {
    return Subscription(
      id: id,
      name: name ?? this.name,
      serviceId: clearService ? null : serviceId ?? this.serviceId,
      color: color ?? this.color,
      cents: cents ?? this.cents,
      start: start ?? this.start,
      unit: unit ?? this.unit,
      every: every ?? this.every,
      example: example ?? this.example,
      card: card ?? this.card,
      ended: clearEnded ? null : ended ?? this.ended,
      icon: clearIcon ? null : icon ?? this.icon,
      category: category,
      note: note,
      until: until,
      trialDays: trialDays,
    );
  }

  /// Les jours de paiement qui tombent dans le mois donné ; une fois coupé, seuls ceux d'avant restent.
  List<DateTime> occurrencesIn(int year, int month) {
    final end = ended, last = until;
    final all = _occurrencesIn(year, month);
    if (end == null && last == null) return all;
    return [
      for (final date in all)
        if ((end == null || date.isBefore(end)) && (last == null || !date.isAfter(last))) date,
    ];
  }

  /// Vrai s'il reste un paiement à partir de ce jour.
  bool paysAfter(DateTime from) {
    final next = nextFrom(from);
    return !next.isBefore(from) && (ended == null || next.isBefore(ended!)) && (until == null || !next.isAfter(until!));
  }

  /// Tous les paiements du premier jusqu'à [last] compris.
  List<DateTime> paymentsUntil(DateTime last) {
    final out = <DateTime>[];
    for (var y = start.year, m = start.month; !day(y, m, 1).isAfter(last);) {
      out.addAll(occurrencesIn(y, m).where((d) => !d.isAfter(last)));
      if (++m > 12) {
        m = 1;
        y++;
      }
    }
    return out;
  }

  /// Le jour de paiement d'avant et celui d'après [today], même s'ils sont hors de la vie de l'abonnement :
  /// c'est la période que montre le cadran de la fiche.
  (DateTime, DateTime) periodAt(DateTime today) {
    final free = copyWith(clearEnded: true)._forever;
    final next = free.nextFrom(today.add(const Duration(days: 1)));
    final DateTime last;
    if (unit == CycleUnit.week) {
      last = next.subtract(Duration(days: 7 * every));
    } else {
      final months = unit == CycleUnit.year ? 12 * every : every;
      final m = day(next.year, next.month - months, 1);
      final n = daysInMonth(m.year, m.month);
      last = day(m.year, m.month, start.day > n ? n : start.day);
    }
    return (last, next);
  }

  Subscription get _forever =>
      until == null ? this : Subscription(id: id, name: name, cents: cents, start: start, unit: unit, every: every);

  double get centsPerYear => centsPerMonth * 12;

  List<DateTime> _occurrencesIn(int year, int month) {
    if (unit == CycleUnit.week) {
      final first = day(year, month, 1);
      final last = day(year, month, daysInMonth(year, month));
      final step = 7 * every;
      final gap = first.difference(start).inDays;
      var date = gap <= 0 ? start : start.add(Duration(days: ((gap + step - 1) ~/ step) * step));
      final out = <DateTime>[];
      while (!date.isAfter(last)) {
        out.add(date);
        date = date.add(Duration(days: step));
      }
      return out;
    }
    final months = unit == CycleUnit.year ? every * 12 : every;
    final gap = (year - start.year) * 12 + month - start.month;
    if (gap < 0 || gap % months != 0) return const [];
    // Un abonnement pris le 31 est prélevé le dernier jour des mois plus courts.
    final d = start.day > daysInMonth(year, month) ? daysInMonth(year, month) : start.day;
    return [day(year, month, d)];
  }

  /// Le prochain paiement à partir d'un jour donné (ce jour compris).
  DateTime nextFrom(DateTime from) {
    if (!from.isAfter(start)) return start;
    var year = from.year, month = from.month;
    for (var i = 0; i < 12 * 60; i++) {
      for (final date in occurrencesIn(year, month)) {
        if (!date.isBefore(from)) return date;
      }
      month++;
      if (month > 12) {
        month = 1;
        year++;
      }
    }
    return start;
  }

  /// Ce que l'abonnement coûte en moyenne par mois, en centièmes.
  double get centsPerMonth => switch (unit) {
    CycleUnit.week => cents * 52 / 12 / every,
    CycleUnit.month => cents / every,
    CycleUnit.year => cents / (12 * every),
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (serviceId != null) 'service': serviceId,
    'color': color,
    'cents': cents,
    'start': '${start.year}-${start.month}-${start.day}',
    'unit': unit.name,
    'every': every,
    if (example) 'example': true,
    if (card != null) 'card': card!.toJson(),
    if (ended != null) 'ended': '${ended!.year}-${ended!.month}-${ended!.day}',
    'icon': ?icon,
    'category': ?category,
    'note': ?note,
    if (until != null) 'until': '${until!.year}-${until!.month}-${until!.day}',
    if (trialDays > 0) 'trial': trialDays,
  };

  static Subscription? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      DateTime date(Object? text) {
        final parts = (text as String).split('-').map(int.parse).toList();
        return day(parts[0], parts[1], parts[2]);
      }

      final every = (json['every'] as num?)?.toInt() ?? 1;
      return Subscription(
        id: json['id'] as String,
        name: json['name'] as String,
        serviceId: json['service'] as String?,
        color: (json['color'] as num?)?.toInt() ?? 0xFF3B5BDB,
        cents: (json['cents'] as num).toInt(),
        start: date(json['start']),
        unit: CycleUnit.values.firstWhere((u) => u.name == json['unit'], orElse: () => CycleUnit.month),
        every: every < 1 ? 1 : every,
        example: json['example'] == true,
        card: PayCard.fromJson(json['card']),
        ended: json['ended'] == null ? null : date(json['ended']),
        icon: json['icon'] is String ? json['icon'] as String : null,
        category: json['category'] is String ? json['category'] as String : null,
        note: json['note'] is String ? json['note'] as String : null,
        until: json['until'] == null ? null : date(json['until']),
        trialDays: (json['trial'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      // Une entrée abîmée est ignorée plutôt que de faire perdre toute la liste.
      return null;
    }
  }
}

/// La grille d'un mois : ses semaines, complétées par les jours des mois voisins.
class MonthGrid {
  MonthGrid(this.year, this.month, int weekStart) {
    lead = (day(year, month, 1).weekday - weekStart + 7) % 7;
    rows = ((lead + daysInMonth(year, month)) / 7).ceil();
    days = [for (var i = 0; i < rows * 7; i++) day(year, month, 1 - lead + i)];
  }

  final int year;
  final int month;

  /// Le nombre de cases avant le 1er.
  late final int lead;
  late final int rows;
  late final List<DateTime> days;

  bool inMonth(DateTime date) => date.month == month && date.year == year;
}

/// Un paiement : tel abonnement, tel jour.
class Occurrence {
  const Occurrence(this.sub, this.date);
  final Subscription sub;
  final DateTime date;
}

List<Occurrence> occurrencesIn(List<Subscription> subs, int year, int month) {
  final out = <Occurrence>[
    for (final sub in subs)
      for (final date in sub.occurrencesIn(year, month)) Occurrence(sub, date),
  ];
  out.sort((a, b) {
    final byDate = a.date.compareTo(b.date);
    return byDate != 0 ? byDate : a.sub.name.toLowerCase().compareTo(b.sub.name.toLowerCase());
  });
  return out;
}

/// Ce que l'écran montre pour un mois : les paiements, le montant du haut et la liste du bas.
class MonthView {
  MonthView(List<Subscription> subs, this.year, this.month, this.today) : all = occurrencesIn(subs, year, month);

  final int year;
  final int month;
  final DateTime today;
  final List<Occurrence> all;

  /// -1 mois passé, 0 mois en cours, 1 mois à venir.
  int get when {
    final gap = (year - today.year) * 12 + month - today.month;
    return gap.sign;
  }

  /// Les paiements de la liste : ceux qui restent ce mois-ci, ou tous ceux d'un autre mois.
  List<Occurrence> get listed => when == 0 ? all.where((o) => !o.date.isBefore(today)).toList() : all;

  /// Le montant du haut, en centièmes.
  int get cents => listed.fold(0, (sum, o) => sum + o.sub.cents);

  String get caption => amountCaption(year, month, today);
}

enum SortMode { date, price, name }

List<Occurrence> sorted(List<Occurrence> list, SortMode mode) {
  final out = [...list];
  switch (mode) {
    case SortMode.date:
      break;
    case SortMode.price:
      out.sort((a, b) => b.sub.cents.compareTo(a.sub.cents));
    case SortMode.name:
      out.sort((a, b) => a.sub.name.toLowerCase().compareTo(b.sub.name.toLowerCase()));
  }
  return out;
}

/// Lit un prix tapé à la main (« 12,99 », « 12.99 », « 1 299,00 ») ; null si ce n'est pas un prix.
int? parseCents(String text) {
  var s = text.trim().replaceAll(RegExp(r'[\s\u00A0\u202F]'), '');
  if (s.isEmpty) return null;
  final comma = s.lastIndexOf(','), dot = s.lastIndexOf('.');
  final mark = comma > dot ? comma : dot;
  String whole = s, fraction = '';
  // Le dernier signe est la virgule des centimes s'il est suivi d'un ou deux chiffres.
  if (mark >= 0 && s.length - mark - 1 <= 2) {
    whole = s.substring(0, mark);
    fraction = s.substring(mark + 1);
  }
  whole = whole.replaceAll(RegExp(r'[.,]'), '');
  if (whole.isEmpty && fraction.isEmpty) return null;
  if (!RegExp(r'^\d*$').hasMatch(whole) || !RegExp(r'^\d*$').hasMatch(fraction)) return null;
  if (whole.length > 9) return null;
  final units = whole.isEmpty ? 0 : int.parse(whole);
  final hundredths = fraction.isEmpty ? 0 : int.parse(fraction.padRight(2, '0'));
  return units * 100 + hundredths;
}
