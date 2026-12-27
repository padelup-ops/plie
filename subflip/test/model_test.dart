// Les calculs de l'app, sans écran : dates de paiement, montants, lecture d'un prix, sauvegarde,
// catalogue de services et mouvement de la page.
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subflip/flip.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/model.dart';
import 'package:subflip/money.dart';
import 'package:subflip/store.dart';

import 'support.dart';

Subscription sub(String name, int cents, DateTime start, {CycleUnit unit = CycleUnit.month, int every = 1}) {
  return Subscription(id: name, name: name, cents: cents, start: start, unit: unit, every: every);
}

void main() {
  setUp(() => L.use(const Locale('en', 'US')));

  group('les jours de paiement', () {
    test('chaque mois, le même jour, à partir du premier paiement', () {
      final s = sub('a', 100, day(2026, 11, 18));
      expect(s.occurrencesIn(2026, 10), isEmpty);
      expect(s.occurrencesIn(2026, 11), [day(2026, 11, 18)]);
      expect(s.occurrencesIn(2027, 1), [day(2027, 1, 18)]);
    });

    test('pris le 31 : le dernier jour des mois plus courts, puis de nouveau le 31', () {
      final s = sub('a', 100, day(2027, 1, 31));
      expect(s.occurrencesIn(2027, 2), [day(2027, 2, 28)]);
      expect(s.occurrencesIn(2028, 2), [day(2028, 2, 29)]);
      expect(s.occurrencesIn(2027, 4), [day(2027, 4, 30)]);
      expect(s.occurrencesIn(2027, 3), [day(2027, 3, 31)]);
    });

    test('tous les trois mois et tous les ans', () {
      final quarterly = sub('q', 100, day(2026, 11, 5), every: 3);
      expect(quarterly.occurrencesIn(2026, 12), isEmpty);
      expect(quarterly.occurrencesIn(2027, 2), [day(2027, 2, 5)]);
      final yearly = sub('y', 100, day(2024, 2, 29), unit: CycleUnit.year);
      expect(yearly.occurrencesIn(2025, 2), [day(2025, 2, 28)]);
      expect(yearly.occurrencesIn(2025, 3), isEmpty);
      expect(yearly.occurrencesIn(2028, 2), [day(2028, 2, 29)]);
    });

    test('chaque semaine : quatre ou cinq paiements selon le mois, sans dérive au changement d\'heure', () {
      final weekly = sub('w', 100, day(2026, 12, 3), unit: CycleUnit.week);
      expect(weekly.occurrencesIn(2026, 12).map((d) => d.day), [3, 10, 17, 24, 31]);
      expect(weekly.occurrencesIn(2027, 1).map((d) => d.day), [7, 14, 21, 28]);
      // Mars et octobre : le changement d'heure ne décale pas le jour.
      expect(weekly.occurrencesIn(2027, 3).map((d) => d.weekday).toSet(), {DateTime.thursday});
      expect(weekly.occurrencesIn(2027, 10).map((d) => d.weekday).toSet(), {DateTime.thursday});
      final fortnight = sub('f', 100, day(2026, 12, 3), unit: CycleUnit.week, every: 2);
      expect(fortnight.occurrencesIn(2027, 1).map((d) => d.day), [14, 28]);
    });

    test('le prochain paiement', () {
      final s = sub('a', 100, day(2026, 11, 18));
      expect(s.nextFrom(day(2026, 10, 1)), day(2026, 11, 18));
      expect(s.nextFrom(day(2026, 12, 18)), day(2026, 12, 18));
      expect(s.nextFrom(day(2026, 12, 19)), day(2027, 1, 18));
    });

    test('le coût moyen par mois', () {
      expect(sub('m', 1200, day(2026, 1, 1)).centsPerMonth, 1200);
      expect(sub('y', 12000, day(2026, 1, 1), unit: CycleUnit.year).centsPerMonth, 1000);
      expect(sub('q', 3000, day(2026, 1, 1), every: 3).centsPerMonth, 1000);
      expect(sub('w', 300, day(2026, 1, 1), unit: CycleUnit.week).centsPerMonth, closeTo(1300, 0.001));
    });
  });

  group('le mois affiché', () {
    final subs = AppStore.examples(2026, 11, () => 'x');
    final today = day(2026, 12, 17);

    test('les chiffres de la vidéo : 58,97 restent à payer en décembre, 73,96 en janvier', () {
      final december = MonthView(subs, 2026, 12, today);
      expect(december.when, 0);
      expect(december.all, hasLength(6));
      expect(december.listed.map((o) => o.sub.name), ['Spotify', 'Figma', 'Dropbox', 'Netflix']);
      expect(december.cents, 5897);
      expect(december.caption, 'Remaining this month');
      final january = MonthView(subs, 2027, 1, today);
      expect(january.when, 1);
      expect(january.cents, 7396);
      expect(january.caption, 'Due in January');
      final november = MonthView(subs, 2026, 11, today);
      expect(november.when, -1);
      expect(november.cents, 7396);
      expect(november.caption, 'Paid in November');
      expect(MonthView(subs, 2026, 10, today).cents, 0);
    });

    test('un paiement du jour compte encore dans ce qui reste', () {
      final view = MonthView([sub('a', 500, day(2026, 12, 17))], 2026, 12, today);
      expect(view.cents, 500);
    });

    test('le tri', () {
      final list = MonthView(subs, 2027, 1, today).listed;
      expect(sorted(list, SortMode.date).first.sub.name, 'Notion');
      expect(sorted(list, SortMode.price).first.sub.name, 'Netflix');
      expect(sorted(list, SortMode.name).map((o) => o.sub.name).first, 'Dropbox');
    });
  });

  group('les textes', () {
    test('la ligne de date, en anglais et en français', () {
      final today = day(2026, 12, 17);
      expect(dueLine(day(2026, 12, 17), today), 'Today, Dec 17');
      expect(dueLine(day(2026, 12, 18), today), 'Tomorrow, Dec 18');
      expect(dueLine(day(2026, 12, 21), today), 'Monday, Dec 21');
      L.use(const Locale('fr', 'FR'));
      expect(dueLine(day(2026, 12, 18), today), 'Demain, 18 déc.');
      expect(dueLine(day(2026, 12, 21), today), 'Lundi 21 déc.');
      expect(amountCaption(2027, 1, today), 'À payer en janvier');
    });

    test('un prix tapé à la main', () {
      expect(parseCents('12,99'), 1299);
      expect(parseCents('12.99'), 1299);
      expect(parseCents('12'), 1200);
      expect(parseCents('12.5'), 1250);
      expect(parseCents('1 299,00'), 129900);
      expect(parseCents('1,299.00'), 129900);
      expect(parseCents('1.299'), 129900);
      expect(parseCents(',5'), 50);
      expect(parseCents(''), isNull);
      expect(parseCents('abc'), isNull);
      expect(parseCents('12,9x'), isNull);
    });

    test('les montants selon la devise et la langue', () {
      expect(Money('USD', const Locale('en', 'US')).format(5897), r'$58.97');
      expect(Money('EUR', const Locale('fr', 'FR')).format(5897).replaceAll(RegExp(r'\s'), ' '), '58,97 €');
      expect(Money('JPY', const Locale('en', 'US')).format(120000), '¥1,200');
      expect(Money.guess(const Locale('fr', 'FR')), 'EUR');
      expect(Money.guess(const Locale('en', 'GB')), 'GBP');
      expect(currencies, contains(Money.guess(const Locale('xx', 'ZZ'))));
    });
  });

  group('ce que le téléphone garde', () {
    test('abonnements et réglages se relisent tels quels', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const locale = Locale('en', 'US');
      final first = AppStore(catalog: loadCatalog(), locale: locale, prefs: prefs)..load();
      expect(first.subs, isEmpty);
      first.save(Subscription(id: 'n', name: 'Netflix', serviceId: 'netflix', cents: 1799, start: day(2026, 11, 28)));
      first.save(sub('Gym', 24000, day(2026, 1, 31), unit: CycleUnit.year));
      first.setCurrency('EUR');
      first.setWeekStart(DateTime.sunday);
      first.setSort(SortMode.price);

      final second = AppStore(catalog: loadCatalog(), locale: locale, prefs: prefs)..load();
      expect(second.subs.map((s) => s.name), ['Netflix', 'Gym']);
      expect(second.subs.first.serviceId, 'netflix');
      expect(second.subs.last.unit, CycleUnit.year);
      expect(second.subs.last.start, day(2026, 1, 31));
      expect(second.currency, 'EUR');
      expect(second.weekStart, DateTime.sunday);
      expect(second.sort, SortMode.price);

      second.remove('n');
      final third = AppStore(catalog: loadCatalog(), locale: locale, prefs: prefs)..load();
      expect(third.subs.single.name, 'Gym');
    });

    test('des données abîmées ne font pas planter l\'app', () async {
      SharedPreferences.setMockInitialValues({
        'subflip.state.v1':
            '{"subs":[{"id":"a"},{"id":"b","name":"Ok","cents":100,"start":"2026-1-5"},7],"currency":"???"}',
      });
      final store = AppStore(
        catalog: loadCatalog(),
        locale: const Locale('en', 'US'),
        prefs: await SharedPreferences.getInstance(),
      )..load();
      expect(store.subs.single.name, 'Ok');
      expect(store.currency, 'USD');
      SharedPreferences.setMockInitialValues({'subflip.state.v1': 'pas du json'});
      final broken = AppStore(
        catalog: loadCatalog(),
        locale: const Locale('en', 'US'),
        prefs: await SharedPreferences.getInstance(),
      )..load();
      expect(broken.subs, isEmpty);
    });
  });

  group('le catalogue', () {
    final catalog = loadCatalog();

    test('chaque service a un nom, un identifiant unique et un dessin lisible', () {
      expect(catalog.all.length, greaterThan(100));
      expect(catalog.all.map((s) => s.id).toSet().length, catalog.all.length);
      for (final service in catalog.all) {
        expect(service.name.trim(), isNotEmpty, reason: service.id);
        // Le dessin (ou les lettres à défaut) se construit sans erreur et n'est pas vide.
        final glyph = service.glyph;
        if (glyph.isEmpty) {
          expect(service.mono, isNotEmpty, reason: service.id);
        } else {
          for (final layer in glyph) {
            expect(layer.$2.getBounds().isEmpty, isFalse, reason: service.id);
          }
        }
      }
    });

    test('les six abonnements de la vidéo sont dessinés, pas en lettres', () {
      for (final id in ['netflix', 'spotify', 'notion', 'figma', 'googleone', 'dropbox']) {
        expect(catalog.byId(id)?.glyph, isNotEmpty, reason: id);
      }
      expect(catalog.byId('inconnu'), isNull);
    });
  });

  group('la page qui tourne', () {
    test('à plat au départ, disparue à la fin, et jamais de valeur absurde entre les deux', () {
      final start = poseAt(0);
      expect(start.lift, 1);
      expect(start.angle, 0);
      expect(start.alpha, 1);
      final end = poseAt(flipSeconds);
      expect(end.fold, 0);
      expect(end.alpha, 0);
      for (var t = 0.0; t <= flipSeconds + 0.05; t += 0.004) {
        final pose = poseAt(t);
        expect(pose.lift, inInclusiveRange(0, 1), reason: '$t');
        expect(pose.angle, inInclusiveRange(0, 140), reason: '$t');
        expect(pose.radius, greaterThan(0), reason: '$t');
        expect(pose.fold, inInclusiveRange(0, 1), reason: '$t');
        expect(pose.alpha, inInclusiveRange(0, 1), reason: '$t');
      }
      // La feuille se décolle de plus en plus, sans revenir en arrière.
      var lift = 1.0;
      for (var t = 0.0; t <= flipSeconds; t += 0.004) {
        expect(poseAt(t).lift, lessThanOrEqualTo(lift + 1e-9));
        lift = poseAt(t).lift;
      }
      expect(ringsHiddenFrom, lessThan(ringsHiddenUntil));
      expect(ringsHiddenUntil, lessThan(flipSeconds));
    });
  });
}
