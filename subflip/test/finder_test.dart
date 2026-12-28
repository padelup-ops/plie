// La recherche dans un relevé collé : les noms, les prix, les dates, le rythme, et ce qui ne doit pas être pris
// pour un abonnement.
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/finder.dart';
import 'package:subflip/model.dart';

import 'support.dart';

final _today = day(2026, 12, 14);
final _catalog = loadCatalog();

List<Found> _find(String text, {bool monthFirst = true}) =>
    findSubscriptions(text, _catalog, _today, monthFirst: monthFirst);

void main() {
  test('un relevé américain : le nom, le prix, les dates, du plus cher au moins cher', () {
    final found = _find('''
Oct 12 NETFLIX.COM 17.99
Nov 12 NETFLIX.COM 17.99
Dec 12 NETFLIX.COM 17.99
Dec 8 SPOTIFY P2A4 12.99
Dec 3 OPENAI *CHATGPT SUBSCR 20.00
Dec 2 GROCERY 45.10
''');
    expect(found.map((f) => (f.service.id, f.cents)), [('chatgpt', 2000), ('netflix', 1799), ('spotify', 1299)]);
    final netflix = found[1];
    expect(netflix.dates, [day(2026, 10, 12), day(2026, 11, 12), day(2026, 12, 12)]);
    expect(netflix.unit, CycleUnit.month);
    expect(netflix.line, 'Dec 12 NETFLIX.COM 17.99');
    final sub = netflix.toSubscription('n');
    expect(sub.start, day(2026, 10, 12));
    expect(sub.name, 'Netflix');
    expect(sub.serviceId, 'netflix');
  });

  test('un relevé français : la virgule, le jour avant le mois, les accents', () {
    final found = _find('''
05/12/2026 PRLV SEPA NETFLIX.COM -17,99 EUR
12 déc. Spotify 12,14 €
3 février 2026 CARTE CANAL+ 1 022,99
''', monthFirst: false);
    expect(found.map((f) => (f.service.id, f.cents, f.dates.single)), [
      ('canalplus', 102299, day(2026, 2, 3)),
      ('netflix', 1799, day(2026, 12, 5)),
      ('spotify', 1214, day(2026, 12, 12)),
    ]);
  });

  test('12/05 se lit selon le pays, sauf quand un nombre dépasse douze', () {
    DateTime of(String date, bool monthFirst) =>
        _find('$date SPOTIFY 9.99', monthFirst: monthFirst).single.dates.single;
    expect(of('12/05/26', true), day(2026, 12, 5));
    expect(of('12/05/26', false), day(2026, 5, 12));
    expect(of('11/20/26', false), day(2026, 11, 20));
    expect(of('20/11/26', true), day(2026, 11, 20));
    expect(of('2026-11-20', true), day(2026, 11, 20));
    // Sans année, un jour pas encore passé est celui de l'an dernier.
    expect(of('Dec 28', true), day(2025, 12, 28));
  });

  test('le rythme vient de l\'écart entre deux paiements', () {
    expect(_find('Dec 1 SPOTIFY 3.99\nDec 8 SPOTIFY 3.99').single.unit, CycleUnit.week);
    expect(_find('2025-12-01 SPOTIFY 99.00\n2026-12-01 SPOTIFY 99.00').single.unit, CycleUnit.year);
    expect(_find('Nov 1 SPOTIFY 9.99\nDec 1 SPOTIFY 9.99').single.unit, CycleUnit.month);
    // Le prix a changé : c'est le dernier payé qui compte, même si les lignes vont à l'envers.
    expect(_find('Dec 1 SPOTIFY 12.99\nNov 1 SPOTIFY 9.99').single.cents, 1299);
  });

  test('le prix à la ligne suivante, comme dans un relevé copié depuis une page', () {
    final found = _find('NETFLIX.COM\nDec 5\n\$17.99\nSpotify\nDec 8 12.99');
    expect(found.map((f) => f.service.id), ['spotify']);
    expect(found.single.cents, 1299);
    expect(found.single.dates.single, day(2026, 12, 8));
  });

  test('ce qui n\'est pas un abonnement connu est laissé de côté', () {
    for (final line in const [
      'Dec 2 GROCERY STORE 45.10',
      'Dec 2 FEDEX BOX 12.00', // « Box » est aussi un mot courant
      'Dec 2 CINEMAX THEATRE 14.00',
      'Dec 2 ORANGE JUICE BAR 8.50',
      'Dec 2 UBER TRIP 23.40',
      'Dec 2 AMAZON MARKETPLACE 31.99',
      'Dec 2 NETFLIX.COM', // pas de prix
      'NETFLIX.COM 0.00',
      '',
    ]) {
      expect(_find(line), isEmpty, reason: line);
    }
  });

  test('un texte quelconque, vide ou énorme ne fait rien planter', () {
    expect(_find(''), isEmpty);
    expect(_find('\n\n   \n'), isEmpty);
    expect(_find('99/99/9999 SPOTIFY 9.99 31/02'), hasLength(1));
    expect(_find('${'é' * 5000}\n${'12/12 ' * 2000}'), isEmpty);
  });
}
