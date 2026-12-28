import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cards.dart';
import 'catalog.dart';
import 'model.dart';
import 'money.dart';
import 'pro.dart';
import 'reminders.dart';
import 'watch_data.dart';
import 'widget_data.dart';

/// L'apparence choisie dans les réglages.
enum Look { light, system, dark }

/// L'état de l'app : les abonnements et les réglages, gardés sur le téléphone.
class AppStore extends ChangeNotifier {
  AppStore({
    required this.catalog,
    required this.locale,
    this._prefs,
    this._notifier,
    this._board,
    Pro? pro,
    DateTime Function()? clock,
  }) : pro = pro ?? Pro(),
       _clock = clock ?? DateTime.now,
       _currency = Money.guess(locale) {
    _money = Money(_currency, locale);
    // Les widgets font partie de Subflip Pro : ils changent dès qu'il est débloqué.
    this.pro.addListener(_publish);
  }

  static const _key = 'subflip.state.v1';
  static const _introKey = 'subflip.intro.v1';

  final Catalog catalog;
  final Locale locale;

  /// Subflip Pro ; sans boutique, l'app reste à la version gratuite.
  final Pro pro;
  final SharedPreferences? _prefs;

  /// Les notifications du téléphone ; sans elles, les rappels ne peuvent pas être activés.
  final Notifier? _notifier;

  /// Les widgets de l'écran d'accueil ; sans eux (démonstration, tests), rien n'est publié.
  final WidgetBoard? _board;
  final DateTime Function() _clock;

  List<Subscription> _subs = const [];
  List<Subscription> _cuts = const [];
  String _currency;
  late Money _money;
  int _weekStart = DateTime.monday;
  SortMode _sort = SortMode.date;
  bool _remind = false;
  int _remindDays = 1;
  int _remindAt = 9 * 60;
  Look _look = Look.system;
  int _revision = 0;
  bool _introSeen = true;
  int _counter = 0;
  bool _planning = false;
  bool _planAgain = false;
  String? _published;
  String? _watched;

  List<Subscription> get subs => _subs;

  /// Les abonnements coupés, du plus ancien au plus récent.
  List<Subscription> get cuts => _cuts;

  /// Tout ce que le calendrier montre : ceux qui courent, et ce que les coupés ont déjà coûté.
  List<Subscription> get history => _cuts.isEmpty ? _subs : [..._subs, ..._cuts];

  /// Ce que les abonnements coupés ne coûtent plus en un an, en centièmes.
  int get savedPerYear => _cuts.fold(0.0, (sum, s) => sum + s.centsPerMonth * 12).round();

  /// Les cartes notées sur les abonnements qui courent, dans l'ordre où elles apparaissent.
  List<PayCard> get cards => {for (final s in _subs) ?s.card}.toList();
  String get currency => _currency;
  Money get money => _money;

  /// Le premier jour de la semaine dans le calendrier : lundi ou dimanche.
  int get weekStart => _weekStart;
  SortMode get sort => _sort;
  Look get look => _look;

  /// Les rappels de paiement : activés ou non, combien de jours avant, et à quelle heure (minutes depuis minuit).
  bool get remind => _remind;
  int get remindDays => _remindDays;
  int get remindAt => _remindAt;

  /// Vrai si le téléphone sait afficher des notifications (faux dans la démonstration et les tests sans faux).
  bool get canRemind => _notifier != null;

  /// Les abonnements qui comptent pour la limite de la version gratuite : ceux de l'exemple n'en font pas partie.
  int get counted => _subs.where((s) => !s.example).length;
  bool get hasExamples => _subs.any((s) => s.example) || _cuts.any((s) => s.example);

  /// Vrai s'il reste de la place pour un abonnement de plus.
  bool get canAdd => pro.canAdd(counted);

  /// Change à chaque modification : sert à savoir quand redessiner les pages du calendrier.
  int get revision => _revision;

  /// Vrai quand la présentation du premier lancement a déjà été vue. Sans stockage (démonstration, tests),
  /// elle ne se montre pas : l'app ne pourrait pas retenir qu'elle l'a été.
  bool get introSeen => _introSeen;

  void finishIntro() {
    if (_introSeen) return;
    _introSeen = true;
    _prefs?.setBool(_introKey, true);
  }

  DateTime get today => dateOnly(_clock());
  DateTime get now => _clock();

  void load() {
    _introSeen = _prefs == null || (_prefs.getBool(_introKey) ?? false);
    final text = _prefs?.getString(_key);
    if (text == null) {
      _publish();
      return;
    }
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      _subs = [for (final e in (json['subs'] as List? ?? const [])) ?Subscription.fromJson(e)];
      _cuts = [
        for (final e in (json['cuts'] as List? ?? const []))
          if (Subscription.fromJson(e) case final sub? when sub.ended != null) sub,
      ];
      final currency = json['currency'];
      if (currency is String && currencies.contains(currency)) {
        _currency = currency;
        _money = Money(_currency, locale);
      }
      if (json['weekStart'] == DateTime.sunday) _weekStart = DateTime.sunday;
      _sort = SortMode.values.firstWhere((m) => m.name == json['sort'], orElse: () => SortMode.date);
      _remind = json['remind'] == true;
      if (remindLeads.contains(json['remindDays'])) _remindDays = json['remindDays'] as int;
      _look = Look.values.firstWhere((l) => l.name == json['look'], orElse: () => Look.system);
      if (remindTimes.contains(json['remindAt'])) _remindAt = json['remindAt'] as int;
    } catch (_) {
      // Des données illisibles : l'app repart d'une liste vide.
      _subs = const [];
      _cuts = const [];
    }
    // Les rappels sont reposés à chaque ouverture : les plus lointains n'avaient pas tous été posés.
    if (_remind) _plan();
    _publish();
  }

  @override
  void dispose() {
    pro.removeListener(_publish);
    super.dispose();
  }

  /// Donne aux widgets et à l'Apple Watch ce qu'ils doivent afficher, si cela a changé depuis la dernière fois.
  void _publish() {
    final board = _board;
    if (board == null) return;
    final snapshot = widgetSnapshot(subs: _subs, catalog: catalog, today: today, money: _money, pro: pro.owned);
    if (snapshot != _published) {
      _published = snapshot;
      board.publish(snapshot);
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    final watch = watchSnapshot(
      subs: history,
      catalog: catalog,
      today: today,
      money: _money,
      pro: pro.owned,
      weekStart: _weekStart,
    );
    if (watch == _watched) return;
    _watched = watch;
    board.publishWatch(watch);
  }

  Map<String, Object> _json() => {
    'subs': [for (final s in _subs) s.toJson()],
    if (_cuts.isNotEmpty) 'cuts': [for (final s in _cuts) s.toJson()],
    'currency': _currency,
    'weekStart': _weekStart,
    'sort': _sort.name,
    'remind': _remind,
    'remindDays': _remindDays,
    'remindAt': _remindAt,
    'look': _look.name,
  };

  /// Une copie de tout ce que l'app garde, à mettre de côté ou à rendre à un autre téléphone.
  String backup() => jsonEncode({'app': 'subflip', 'v': 1, ..._json()});

  /// Lit une copie faite par [backup] : combien d'abonnements elle contient, ou null si ce n'en est pas une.
  static List<Subscription>? _read(String text, String key) {
    try {
      final json = jsonDecode(text.trim());
      if (json is! Map || json['app'] != 'subflip') return null;
      return [for (final e in (json[key] as List? ?? const [])) ?Subscription.fromJson(e)];
    } catch (_) {
      return null;
    }
  }

  static int? backupSize(String text) => _read(text, 'subs')?.length;

  /// Ajoute les abonnements d'une copie à ceux déjà là, sans doubler ceux qui y sont encore. Dans la version
  /// gratuite, seuls ceux qui tiennent dans la limite entrent. Rend le nombre d'abonnements ajoutés.
  int restoreBackup(String text) {
    final subs = _read(text, 'subs'), cuts = _read(text, 'cuts');
    if (subs == null) return 0;
    _subs = _subs.where((s) => !s.example).toList();
    final known = {for (final s in history) s.id};
    var added = 0;
    for (final sub in subs) {
      if (sub.example || known.contains(sub.id) || !canAdd) continue;
      _subs = [..._subs, sub];
      added++;
    }
    _cuts = [
      ..._cuts,
      for (final sub in cuts ?? const <Subscription>[])
        if (sub.ended != null && !sub.example && !known.contains(sub.id)) sub,
    ];
    _changed();
    return added;
  }

  /// Efface tous les abonnements, résiliés compris ; les réglages restent.
  void clear() {
    _subs = const [];
    _cuts = const [];
    _changed();
  }

  void setLook(Look look) {
    if (look == _look) return;
    _look = look;
    _changed();
  }

  void _changed() {
    _revision++;
    notifyListeners();
    _prefs?.setString(_key, jsonEncode(_json()));
    if (_remind) _plan();
    _publish();
  }

  /// Repose les rappels d'après l'état du moment (aucun si les rappels sont coupés). Les demandes qui arrivent
  /// pendant qu'on pose sont regroupées en une seule passe de plus.
  Future<void> _plan() async {
    final notifier = _notifier;
    if (notifier == null) return;
    if (_planning) {
      _planAgain = true;
      return;
    }
    _planning = true;
    try {
      do {
        _planAgain = false;
        await notifier.replace(
          _remind
              ? planReminders(
                  subs: _subs,
                  now: _clock(),
                  daysBefore: _remindDays,
                  minuteOfDay: _remindAt,
                  money: _money,
                )
              : const [],
        );
      } while (_planAgain);
    } catch (_) {
      // Un téléphone qui refuse de poser les rappels ne doit pas arrêter l'app.
    } finally {
      _planning = false;
    }
  }

  String newId() => '${_clock().microsecondsSinceEpoch.toRadixString(36)}-${_counter++}';

  /// Ajoute l'abonnement, ou remplace celui qui a le même identifiant. Au premier abonnement ajouté, ceux de
  /// l'exemple laissent la place ; un exemple qu'on modifie devient un abonnement comme les autres.
  void save(Subscription sub) {
    if (_cuts.any((s) => s.id == sub.id)) {
      _cuts = [for (final s in _cuts) s.id == sub.id ? sub : s];
      _changed();
      return;
    }
    final index = _subs.indexWhere((s) => s.id == sub.id);
    _subs = index < 0
        ? [
            for (final s in _subs)
              if (!s.example) s,
            sub,
          ]
        : [for (final s in _subs) s.id == sub.id ? sub : s];
    if (index < 0) _cuts = _cuts.where((s) => !s.example).toList();
    _changed();
  }

  /// Marque un abonnement comme résilié : il ne se paie plus à partir de [from] (aujourd'hui sans précision) et
  /// ne compte plus (total, rappels, widgets). Ce qu'il a déjà coûté reste dans les mois passés.
  void cut(String id, {DateTime? from}) {
    final index = _subs.indexWhere((s) => s.id == id);
    if (index < 0) return;
    _cuts = [..._cuts, _subs[index].copyWith(ended: from ?? today)];
    _subs = [..._subs]..removeAt(index);
    _changed();
  }

  /// Remet un abonnement coupé, comme s'il ne l'avait jamais été ; [at] : sa place dans la liste.
  void restore(String id, {int? at}) {
    final index = _cuts.indexWhere((s) => s.id == id);
    if (index < 0) return;
    final sub = _cuts[index].copyWith(clearEnded: true);
    _cuts = [..._cuts]..removeAt(index);
    _subs = [..._subs]..insert((at ?? _subs.length).clamp(0, _subs.length), sub);
    _changed();
  }

  void remove(String id) {
    _subs = [
      for (final s in _subs)
        if (s.id != id) s,
    ];
    _cuts = [
      for (final s in _cuts)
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

  /// Active ou coupe les rappels. Pour les activer, le téléphone doit permettre les notifications :
  /// s'il refuse, rien ne change et la réponse est fausse.
  Future<bool> setRemind(bool on) async {
    if (on == _remind) return true;
    if (on) {
      final notifier = _notifier;
      if (notifier == null || !await notifier.request()) return false;
    }
    _remind = on;
    _changed();
    // Coupés : il reste à retirer ceux qui étaient posés.
    if (!on) _plan();
    return true;
  }

  void setRemindDays(int days) {
    if (days == _remindDays || !remindLeads.contains(days)) return;
    _remindDays = days;
    _changed();
  }

  void setRemindAt(int minuteOfDay) {
    if (minuteOfDay == _remindAt || !remindTimes.contains(minuteOfDay)) return;
    _remindAt = minuteOfDay;
    _changed();
  }

  /// Vrai si les rappels sont activés mais que le téléphone n'affiche plus les notifications de l'app.
  Future<bool> remindersBlocked() async {
    final notifier = _notifier;
    return _remind && notifier != null && !await notifier.allowed();
  }

  Future<void> openNotificationSettings() async => _notifier?.openSettings();

  /// À appeler quand le jour a pu changer (retour dans l'app, minuit).
  void dayChanged() {
    _revision++;
    notifyListeners();
    if (_remind) _plan();
    _publish();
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
    _cuts = _cuts.where((s) => !s.example).toList();
    _subs = [..._subs, for (final sub in examples(first.year, first.month, newId)) sub.copyWith(example: true)];
    _changed();
  }

  void removeExamples() {
    if (!hasExamples) return;
    _subs = [
      for (final s in _subs)
        if (!s.example) s,
    ];
    _cuts = _cuts.where((s) => !s.example).toList();
    _changed();
  }

  static List<Subscription> examples(int year, int month, String Function() id) {
    const visa = PayCard(CardBrand.visa, '4417'), master = PayCard(CardBrand.mastercard, '4962');
    Subscription sub(String service, String name, int cents, int d, PayCard card) {
      return Subscription(
        id: id(),
        name: name,
        serviceId: service,
        cents: cents,
        start: day(year, month, d),
        card: card,
      );
    }

    return [
      sub('notion', 'Notion', 1200, 2, visa),
      sub('googleone', 'Google One', 299, 6, visa),
      sub('spotify', 'Spotify', 1299, 18, visa),
      sub('figma', 'Figma', 1600, 21, master),
      sub('dropbox', 'Dropbox', 1199, 24, master),
      sub('netflix', 'Netflix', 1799, 28, visa),
    ];
  }
}
