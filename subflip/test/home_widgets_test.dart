import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/links.dart';
import 'package:subflip/model.dart';
import 'package:subflip/money.dart';
import 'package:subflip/pro.dart';
import 'package:subflip/pro_sheet.dart';
import 'package:subflip/home.dart';
import 'package:subflip/store.dart';
import 'package:subflip/tile.dart';
import 'package:subflip/widget_data.dart';

import 'support.dart';

/// Ce qu'un widget montre un jour donné, lu dans la fiche comme le font les widgets de l'iPhone et d'Android :
/// le montant qui reste à payer dans le mois, puis les paiements à venir (nom, quand, prix).
({String amount, List<String> rows}) shownOn(Map<String, dynamic> snapshot, DateTime date, {int rows = 3}) {
  final texts = snapshot['t'] as Map<String, dynamic>;
  final due = (snapshot['due'] as List).cast<List<dynamic>>();
  final subs = (snapshot['subs'] as List).cast<Map<String, dynamic>>();
  final today = epochDay(date);
  final first = due.indexWhere((d) => (d[0] as int) >= today);
  final month = date.year * 12 + date.month - 1;
  return (
    amount: first >= 0 && due[first][4] == month ? due[first][2] as String : texts['zero'] as String,
    rows: [
      if (first >= 0)
        for (final d in due.skip(first).take(rows))
          '${subs[d[1] as int]['n']} | ${switch ((d[0] as int) - today) {
            0 => texts['today'],
            1 => texts['tomorrow'],
            _ => d[3],
          }} | ${subs[d[1] as int]['p']}',
    ],
  );
}

Map<String, dynamic> read(String snapshot) => jsonDecode(snapshot) as Map<String, dynamic>;

/// Ce que l'app elle-même affiche un jour donné, par son propre calcul du mois et sans passer par la fiche :
/// le montant du haut, puis les prochains paiements (ceux du mois, puis ceux des mois suivants).
Map<String, Object> appShows(AppStore store, DateTime date, {int rows = widgetRows}) {
  final month = MonthView(store.subs, date.year, date.month, date);
  final next = [...month.listed];
  for (var m = 1; next.length < rows && m <= 14; m++) {
    final later = DateTime.utc(date.year, date.month + m);
    next.addAll(occurrencesIn(store.subs, later.year, later.month));
  }
  return {
    'date': [date.year, date.month, date.day],
    'day': epochDay(date),
    'month': date.year * 12 + date.month - 1,
    'amount': store.money.format(month.cents),
    'rows': [
      for (final o in next.take(rows))
        [
          o.sub.name,
          switch (epochDay(o.date) - epochDay(date)) {
            0 => tr('Today', 'Aujourd’hui'),
            1 => tr('Tomorrow', 'Demain'),
            _ => dayShort(o.date),
          },
          store.money.format(o.sub.cents),
        ],
    ],
  };
}

/// Les jours d'exemple : ce que l'app affiche chacun des [count] jours qui suivent le 17 décembre 2026.
/// Les widgets de l'iPhone et d'Android doivent lire la même chose dans la fiche, ces jours-là.
List<Map<String, Object>> exampleDays(AppStore store, {int count = 100}) => [
  for (var i = 0; i < count; i++) appShows(store, day(2026, 12, 17 + i)),
];

void main() {
  setUpAll(loadFonts);

  group('ce que les widgets affichent', () {
    test('les chiffres de la vidéo : 58,97 restent à payer, Spotify demain', () {
      final board = FakeBoard();
      demoStore(board: board);
      final snapshot = read(board.shown);
      expect(snapshot['pro'], true);
      final shown = shownOn(snapshot, day(2026, 12, 17));
      expect(shown.amount, r'$58.97');
      expect(shown.rows, [
        r'Spotify | Tomorrow | $12.99',
        r'Figma | Mon, Dec 21 | $16.00',
        r'Dropbox | Thu, Dec 24 | $11.99',
      ]);
    });

    test('les jours passent sans que l’app soit rouverte : le widget reste juste', () {
      final board = FakeBoard();
      demoStore(board: board);
      final snapshot = read(board.shown);
      // Le jour du paiement, il compte encore ; le lendemain, il est sorti du reste à payer.
      expect(shownOn(snapshot, day(2026, 12, 18)).amount, r'$58.97');
      expect(shownOn(snapshot, day(2026, 12, 18)).rows.first, r'Spotify | Today | $12.99');
      expect(shownOn(snapshot, day(2026, 12, 19)).amount, r'$45.98');
      // Après le dernier paiement du mois, plus rien à payer ; la liste montre déjà janvier.
      final end = shownOn(snapshot, day(2026, 12, 29));
      expect(end.amount, r'$0.00');
      expect(end.rows.first, r'Notion | Sat, Jan 2 | $12.00');
      // Le 1er janvier, le mois entier est à payer : 73,96 comme dans l'app.
      expect(shownOn(snapshot, day(2027, 1, 1)).amount, r'$73.96');
      // Dix mois plus tard, la fiche suffit toujours.
      final later = day(2027, 10, 20);
      expect(epochDay(later), lessThanOrEqualTo(snapshot['until'] as int));
      expect(shownOn(snapshot, later).rows.first, r'Figma | Tomorrow | $16.00');
      expect(shownOn(snapshot, later).amount, r'$45.98');
      // Au-delà du dernier jour annoncé, le widget demande de rouvrir l'app.
      expect(snapshot['until'], epochDay(day(2026, 12, 17)) + widgetDays - 35);
      expect((snapshot['t'] as Map)['stale'], 'Open Subflip to refresh');
    });

    test('jour après jour, la fiche donne ce que l’app affiche', () {
      for (final locale in const [ui.Locale('en', 'US'), ui.Locale('fr', 'FR')]) {
        final board = FakeBoard();
        final store = demoStore(board: board, locale: locale);
        final snapshot = read(board.shown);
        // Cent jours : la fin de décembre, le changement d'année, un mois de février, des mois de 30 et 31 jours.
        for (final shown in exampleDays(store)) {
          final [int y, int m, int d] = shown['date'] as List;
          final read = shownOn(snapshot, day(y, m, d), rows: widgetRows);
          expect(read.amount, shown['amount'], reason: '$locale $y-$m-$d');
          expect(read.rows, [
            for (final row in shown['rows'] as List) (row as List).join(' | '),
          ], reason: '$locale $y-$m-$d');
        }
      }
    });

    test('sans Subflip Pro, la fiche ne contient aucun abonnement', () {
      final board = FakeBoard();
      demoStore(board: board, pro: Pro());
      final snapshot = read(board.shown);
      expect(snapshot['pro'], false);
      expect(snapshot.containsKey('subs'), false);
      expect(snapshot.containsKey('due'), false);
      expect(board.shown.contains('Netflix'), false);
      expect((snapshot['t'] as Map)['lock'], 'Widgets come with Subflip Pro');
    });

    test('débloquer Subflip Pro remplit les widgets ; rien n’est renvoyé quand rien ne change', () async {
      final board = FakeBoard();
      final pro = Pro(shop: FakeShop());
      final store = demoStore(board: board, pro: pro);
      expect(read(board.shown)['pro'], false);
      final before = board.posts.length;
      await pro.buy();
      expect(read(board.shown)['pro'], true);
      expect(board.posts.length, before + 1);
      // Un réglage qui ne change rien à ce que montrent les widgets.
      store.setSort(SortMode.price);
      store.dayChanged();
      expect(board.posts.length, before + 1);
      // Un abonnement de plus : les widgets suivent.
      store.save(Subscription(id: 'x', name: 'Gym', cents: 2500, start: day(2026, 12, 20), color: 0xFFE8590C));
      expect(board.posts.length, before + 2);
      expect(shownOn(read(board.shown), day(2026, 12, 17)).amount, r'$83.97');
      expect(shownOn(read(board.shown), day(2026, 12, 19)).rows.first, r'Gym | Tomorrow | $25.00');
    });

    test('un abonnement saisi à la main : son initiale et sa couleur ; un service : son dessin', () {
      final store = demoStore(empty: true);
      final snapshot = read(
        widgetSnapshot(
          subs: [
            Subscription(id: 'a', name: ' gym ', cents: 2500, start: day(2026, 12, 20), color: 0xFFE8590C),
            Subscription(id: 'b', name: 'Netflix', serviceId: 'netflix', cents: 1799, start: day(2026, 12, 28)),
          ],
          catalog: store.catalog,
          today: day(2026, 12, 17),
          money: store.money,
          pro: true,
        ),
      );
      final subs = (snapshot['subs'] as List).cast<Map<String, dynamic>>();
      expect(subs[0], {'n': ' gym ', 'p': r'$25.00', 'c': '#e8590c', 'f': '#ffffff', 'l': 'G'});
      expect(subs[1]['s'], 'netflix');
    });

    test('en français et en euros', () {
      final board = FakeBoard();
      demoStore(board: board, locale: const ui.Locale('fr', 'FR'));
      final snapshot = read(board.shown);
      expect((snapshot['t'] as Map)['left'], 'Reste ce mois-ci');
      final shown = shownOn(snapshot, day(2026, 12, 17));
      expect(shown.amount, '58,97\u00A0€');
      expect(shown.rows.first, 'Spotify | Demain | 12,99\u00A0€');
      expect(shown.rows[1], 'Figma | lun. 21 déc. | 16,00\u00A0€');
    });

    test('beaucoup de paiements : la fiche reste courte et dit jusqu’à quel jour elle suffit', () {
      final store = demoStore(empty: true);
      final subs = [
        for (var i = 0; i < 40; i++)
          Subscription(id: 's$i', name: 'Sub $i', cents: 100 + i, start: day(2026, 12, 1), unit: CycleUnit.week),
      ];
      final text = widgetSnapshot(
        subs: subs,
        catalog: store.catalog,
        today: day(2026, 12, 17),
        money: store.money,
        pro: true,
      );
      final snapshot = read(text);
      final due = (snapshot['due'] as List).cast<List<dynamic>>();
      expect(due.length, 600);
      expect(text.length, lessThan(60000));
      // Jusqu'au dernier jour annoncé, un widget trouve encore tous ses paiements à venir.
      final until = snapshot['until'] as int;
      expect(until, lessThan(epochDay(day(2026, 12, 17)) + widgetDays - 35));
      expect(due.where((d) => (d[0] as int) >= until).length, greaterThanOrEqualTo(widgetRows));
    });

    test('aucun abonnement : zéro, et rien à venir', () {
      final board = FakeBoard();
      // À l'ouverture de l'app, même sans rien à relire, les widgets reçoivent leur fiche.
      demoStore(board: board, empty: true).load();
      final shown = shownOn(read(board.shown), day(2026, 12, 17));
      expect(shown.amount, r'$0.00');
      expect(shown.rows, isEmpty);
    });
  });

  group('toucher un widget', () {
    Future<void> open(WidgetTester tester, String link) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec().encodeMethodCall(MethodCall('pushRouteInformation', {'location': link})),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    Links links(WidgetTester tester, {String? initial}) {
      final links = Links(initial: initial);
      tester.binding.addObserver(links);
      addTearDown(() => tester.binding.removeObserver(links));
      return links;
    }

    testWidgets('le widget verrouillé ouvre la feuille de Subflip Pro, une seule fois', (tester) async {
      await start(
        tester,
        pro: Pro(shop: FakeShop()),
        links: links(tester),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProSheet), findsNothing);
      await open(tester, proLink);
      expect(find.byType(ProSheet), findsOneWidget);
      // Touché une deuxième fois pendant que la feuille est là : pas de deuxième feuille, pas de deuxième écran.
      await open(tester, proLink);
      expect(find.byType(ProSheet), findsOneWidget);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('l’app lancée par le widget verrouillé s’ouvre sur la feuille', (tester) async {
      await start(
        tester,
        pro: Pro(shop: FakeShop()),
        links: links(tester, initial: proLink),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(ProSheet), findsOneWidget);
    });

    testWidgets('avec Subflip Pro, ou depuis un widget ordinaire, l’app s’ouvre simplement', (tester) async {
      await start(tester, links: links(tester));
      await open(tester, proLink);
      expect(find.byType(ProSheet), findsNothing);
      await open(tester, 'subflip://open');
      expect(find.byType(ProSheet), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('les fiches d’exemple', () {
    // Les widgets de l'iPhone et d'Android sont vérifiés sur ces fiches : elles doivent rester celles que l'app écrit.
    const french = ui.Locale('fr', 'FR');

    Map<String, String> samples() {
      String of({ui.Locale locale = const ui.Locale('en', 'US'), Pro? pro, bool empty = false}) {
        final board = FakeBoard();
        final store = demoStore(board: board, locale: locale, pro: pro, empty: empty);
        if (empty) store.load();
        return board.shown;
      }

      // Des noms longs et de gros montants, pour voir ce que les widgets coupent.
      String long() {
        final board = FakeBoard();
        demoStore(board: board, locale: french, empty: true).seed([
          Subscription(
            id: 'l1',
            name: 'Adobe Creative Cloud Toutes les applications',
            serviceId: 'adobe',
            cents: 123456,
            start: day(2026, 12, 18),
          ),
          Subscription(
            id: 'l2',
            name: 'Salle de sport du quartier',
            cents: 4990,
            start: day(2026, 12, 19),
            color: 0xFF2F9E44,
          ),
          Subscription(
            id: 'l3',
            name: 'YouTube Premium Famille',
            serviceId: 'youtube',
            cents: 2399,
            start: day(2026, 12, 21),
          ),
          Subscription(
            id: 'l4',
            name: 'Assurance habitation',
            cents: 1234567,
            start: day(2026, 12, 30),
            unit: CycleUnit.year,
            color: 0xFF7048E8,
          ),
        ]);
        return board.shown;
      }

      String days({ui.Locale locale = const ui.Locale('en', 'US')}) =>
          '[\n${exampleDays(demoStore(locale: locale)).map(jsonEncode).join(',\n')}\n]\n';

      return {
        'widget': of(),
        'widget_fr': of(locale: french),
        'widget_locked': of(pro: Pro()),
        'widget_locked_fr': of(locale: french, pro: Pro()),
        'widget_empty': of(empty: true),
        'widget_long': long(),
        'widget_days': days(),
        'widget_fr_days': days(locale: french),
      };
    }

    test('sont à jour', () {
      for (final MapEntry(key: name, value: text) in samples().entries) {
        final file = File('test/fixtures/$name.json');
        expect(
          file.existsSync() ? file.readAsStringSync() : null,
          text,
          reason: '$name : à refaire avec TILES=1 flutter test test/home_widgets_test.dart',
        );
      }
    });

    test('récrire les fiches', skip: Platform.environment['TILES'] == null, () {
      Directory('test/fixtures').createSync(recursive: true);
      for (final MapEntry(key: name, value: text) in samples().entries) {
        File('test/fixtures/$name.json').writeAsStringSync(text);
      }
    });
  });

  group('les dessins des services pour les widgets', () {
    const dir = 'widget_assets/tiles';

    test('chaque service du catalogue a son image', () {
      final missing = [
        for (final service in loadCatalog().all)
          if (!File('$dir/${service.id}.png').existsSync()) service.id,
      ];
      expect(missing, isEmpty, reason: 'à refaire avec : TILES=1 flutter test test/home_widgets_test.dart');
    });

    // TILES=1 flutter test test/home_widgets_test.dart : redessine les images des services.
    testWidgets('redessiner les images', skip: Platform.environment['TILES'] == null, (tester) async {
      const size = 96;
      await tester.runAsync(() async {
        Directory(dir).createSync(recursive: true);
        for (final service in loadCatalog().all) {
          final recorder = ui.PictureRecorder();
          paintTile(ui.Canvas(recorder), service, const ui.Offset(size / 2, size / 2), size.toDouble());
          final image = await recorder.endRecording().toImage(size, size);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/${service.id}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        }
      });
    });
  });

  test('la devise de la fiche suit celle de l’app', () {
    final store = demoStore(empty: true);
    final text = widgetSnapshot(
      subs: const [],
      catalog: store.catalog,
      today: day(2026, 12, 17),
      money: Money('EUR', const ui.Locale('en', 'US')),
      pro: true,
    );
    expect((read(text)['t'] as Map)['zero'], '€0.00');
  });
}
