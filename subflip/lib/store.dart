import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';
import 'model.dart';
import 'money.dart';

/// L'état de l'app : les abonnements et les réglages, gardés sur le téléphone.
class AppStore extends ChangeNotifier {
  AppStore({
    required this.catalog,
    required this.locale,
    this._prefs,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _currency = Money.guess(locale) {
    _money = Money(_currency, locale);
  }

  static const _key = 'subflip.state.v1';

  final Catalog catalog;
  final Locale locale;
  final SharedPreferences? _prefs;
  final DateTime Function() _clock;

  List<Subscription> _subs = const [];
  String _currency;
  late Money _money;
  int _weekStart = DateTime.monday;
  SortMode _sort = SortMode.date;
  int _revision = 0;
  int _counter = 0;

  List<Subscription> get subs => _subs;
  String get currency => _currency;
  Money get money => _money;

  /// Le premier jour de la semaine dans le calendrier : lundi ou dimanche.
  int get weekStart => _weekStart;
  SortMode get sort => _sort;

  /// Change à chaque modification : sert à savoir quand redessiner les pages du calendrier.
  int get revision => _revision;

  DateTime get today => dateOnly(_clock());

  void load() {
    final text = _prefs?.getString(_key);
    if (text == null) return;
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      _subs = [
        for (final e in (json['subs'] as List? ?? const [])) ?Subscription.fromJson(e),
      ];
      final currency = json['currency'];
      if (currency is String && currencies.contains(currency)) {
        _currency = currency;
        _money = Money(_currency, locale);
      }
      if (json['weekStart'] == DateTime.sunday) _weekStart = DateTime.sunday;
      _sort = SortMode.values.firstWhere((m) => m.name == json['sort'], orElse: () => SortMode.date);
    } catch (_) {
      // Des données illisibles : l'app repart d'une liste vide.
      _subs = const [];
    }
  }

  void _changed() {
    _revision++;
    notifyListeners();
    _prefs?.setString(
      _key,
      jsonEncode({
        'subs': [for (final s in _subs) s.toJson()],
        'currency': _currency,
        'weekStart': _weekStart,
        'sort': _sort.name,
      }),
    );
  }

  String newId() => '${_clock().microsecondsSinceEpoch.toRadixString(36)}-${_counter++}';

  /// Ajoute l'abonnement, ou remplace celui qui a le même identifiant.
  void save(Subscription sub) {
    final index = _subs.indexWhere((s) => s.id == sub.id);
    _subs = index < 0 ? [..._subs, sub] : [for (final s in _subs) s.id == sub.id ? sub : s];
    _changed();
  }

  void remove(String id) {
    _subs = [
      for (final s in _subs)
        if (s.id != id) s,
    ];
    _changed();
  }

  void setCurrency(String code) {
    if (code == _currency || !currencies.contains(code)) return;
    _currency = code;
    _money = Money(code, locale);
    _changed();
  }

  void setWeekStart(int weekday) {
    if (weekday == _weekStart) return;
    _weekStart = weekday == DateTime.sunday ? DateTime.sunday : DateTime.monday;
    _changed();
  }

  void setSort(SortMode mode) {
    if (mode == _sort) return;
    _sort = mode;
    _changed();
  }

  /// À appeler quand le jour a pu changer (retour dans l'app, minuit).
  void dayChanged() {
    _revision++;
    notifyListeners();
  }

  /// Remplace toute la liste (données de démonstration des captures).
  void seed(List<Subscription> subs) {
    _subs = subs;
    _changed();
  }

  /// Les six abonnements de l'exemple, pris le mois dernier pour que le mois en cours en montre de payés.
  void addExamples() {
    final now = today;
    final first = day(now.year, now.month - 1, 1);
    _subs = [..._subs, ...examples(first.year, first.month, newId)];
    _changed();
  }

  static List<Subscription> examples(int year, int month, String Function() id) {
    Subscription sub(String service, String name, int cents, int d) {
      return Subscription(id: id(), name: name, serviceId: service, cents: cents, start: day(year, month, d));
    }

    return [
      sub('notion', 'Notion', 1200, 2),
      sub('googleone', 'Google One', 299, 6),
      sub('spotify', 'Spotify', 1299, 18),
      sub('figma', 'Figma', 1600, 21),
      sub('dropbox', 'Dropbox', 1199, 24),
      sub('netflix', 'Netflix', 1799, 28),
    ];
  }
}
