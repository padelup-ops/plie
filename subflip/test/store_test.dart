// Ce que l'app garde : les abonnements résiliés, les cartes, l'apparence, la sauvegarde qu'on exporte et réimporte.
import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subflip/cards.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/model.dart';
import 'package:subflip/pro.dart';
import 'package:subflip/reminders.dart';
import 'package:subflip/store.dart';

import 'support.dart';

final _now = DateTime(2026, 12, 17, 9, 41);
const _visa = PayCard(CardBrand.visa, '4417');

Subscription _sub(String id, int cents, DateTime start, {PayCard? card}) =>
    Subscription(id: id, name: id, serviceId: id, cents: cents, start: start, card: card);

void main() {
  setUp(() => L.use(const Locale('en', 'US')));

  test('un abonnement résilié garde son passé, et ne compte plus ensuite', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    AppStore make() =>
        AppStore(catalog: loadCatalog(), locale: const Locale('en', 'US'), prefs: prefs, clock: () => _now)..load();
    final store = make()
      ..seed([
        _sub('netflix', 1999, day(2026, 11, 4), card: _visa),
        _sub('spotify', 1299, day(2026, 11, 18), card: _visa),
        _sub('icloud', 299, day(2026, 11, 6), card: _visa),
      ]);
    store.cut('netflix'); // payé les 4 novembre et 4 décembre
    store.cut('spotify'); // attendu le 18 décembre, demain
    expect(occurrencesIn(store.history, 2026, 12).map((o) => o.sub.id), containsAll(['netflix', 'icloud']));
    expect(occurrencesIn(store.history, 2026, 12).map((o) => o.sub.id), isNot(contains('spotify')));
    expect(occurrencesIn(store.history, 2027, 1).map((o) => o.sub.id), isNot(contains('netflix')));
    expect(store.savedPerYear, (1999 + 1299) * 12);
    final reminders = planReminders(subs: store.subs, now: _now, daysBefore: 1, minuteOfDay: 540, money: store.money);
    expect(jsonEncode([for (final r in reminders) '${r.title} ${r.body}']), isNot(contains('spotify')));

    // Tout est retrouvé à la réouverture : les résiliés, leur date, les cartes.
    final again = make();
    expect(again.cuts.map((s) => s.id), ['netflix', 'spotify']);
    expect(again.cuts.first.ended, day(2026, 12, 17));
    expect(again.subs.first.card, _visa);
    again.remove('netflix');
    again.restore('spotify', at: 0);
    expect(again.cuts, isEmpty);
    expect(again.subs.first.id, 'spotify');
    expect(again.subs.first.ended, isNull);
  });

  test('résilié à la fin de la période : les paiements s\'arrêtent ce jour-là', () {
    final store = demoStore(empty: true)..seed([_sub('netflix', 1799, day(2026, 11, 28))]);
    store.cut('netflix', from: day(2026, 12, 28));
    expect(store.subs, isEmpty);
    expect(occurrencesIn(store.history, 2026, 11), hasLength(1));
    expect(occurrencesIn(store.history, 2026, 12), isEmpty);
  });

  test('les cartes : lecture, écriture, valeurs abîmées', () {
    expect(PayCard.fromJson(_visa.toJson()), _visa);
    expect(PayCard.fromJson('paypal:'), const PayCard(CardBrand.paypal));
    for (final bad in [null, 3, 'visa', 'visa:12', 'visa:12345', 'carte:1234']) {
      expect(PayCard.fromJson(bad), isNull, reason: '$bad');
    }
  });

  test('l\'apparence choisie est gardée ; sans choix, ou illisible, celle du téléphone', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    AppStore make() => AppStore(catalog: loadCatalog(), locale: const Locale('en', 'US'), prefs: prefs)..load();
    final store = make();
    expect(store.look, Look.system);
    store.setLook(Look.dark);
    expect(make().look, Look.dark);
    await prefs.setString('subflip.state.v1', '{"subs":[],"look":"rose"}');
    expect(make().look, Look.system);
  });

  group('la sauvegarde', () {
    test('elle passe d\'un téléphone à l\'autre, résiliés compris, sans rien doubler', () {
      final from = richStore()..cut('strava');
      final text = from.backup();
      expect(AppStore.backupSize(text), 11);

      final to = demoStore(empty: true);
      expect(to.restoreBackup(text), 11);
      expect(to.subs.map((s) => s.toJson()), from.subs.map((s) => s.toJson()));
      expect(to.cuts.map((s) => s.toJson()), from.cuts.map((s) => s.toJson()));
      // Une deuxième fois : tout est déjà là.
      expect(to.restoreBackup(text), 0);
      expect(to.subs, hasLength(11));
      expect(to.cuts, hasLength(1));
    });

    test('elle s\'ajoute à ce qui est là, et prend la place des exemples', () {
      final text = (demoStore(empty: true)..seed([_sub('spotify', 1299, day(2026, 11, 18))])).backup();
      final to = demoStore(empty: true)..addExamples();
      expect(to.restoreBackup(text), 1);
      expect(to.subs.map((s) => s.id), ['spotify']);
    });

    test('dans la version gratuite, seuls cinq abonnements entrent', () {
      final to = demoStore(empty: true, pro: Pro(shop: FakeShop()));
      expect(to.restoreBackup(richStore().backup()), Pro.freeLimit);
      expect(to.subs, hasLength(Pro.freeLimit));
    });

    test('un autre texte n\'est pas une sauvegarde, et ne change rien', () {
      final store = demoStore();
      for (final text in ['', 'bonjour', '[]', '{"subs":[]}', '{"app":"autre","subs":[]}', '{"app":"subflip"']) {
        expect(AppStore.backupSize(text), isNull, reason: text);
        expect(store.restoreBackup(text), 0, reason: text);
      }
      expect(AppStore.backupSize('{"app":"subflip","subs":[3,{"id":1}]}'), 0);
      expect(store.subs, hasLength(6));
    });

    test('tout supprimer efface les abonnements et garde les réglages', () {
      final store = richStore(look: Look.dark)
        ..cut('strava')
        ..setCurrency('EUR')
        ..clear();
      expect(store.subs, isEmpty);
      expect(store.history, isEmpty);
      expect(store.currency, 'EUR');
      expect(store.look, Look.dark);
    });
  });
}
