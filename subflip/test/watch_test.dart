// Ce que l'iPhone envoie à l'Apple Watch, et les pièces dessinées pour elle.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/coin.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/model.dart';
import 'package:subflip/pro.dart';
import 'package:subflip/watch_data.dart';
import 'package:subflip/widget_data.dart';

import 'support.dart';

Map<String, dynamic> read(String snapshot) => jsonDecode(snapshot) as Map<String, dynamic>;

void main() {
  final redo = Platform.environment['TILES'] != null;

  String fiche({ui.Locale locale = const ui.Locale('en', 'US'), bool pro = true}) {
    final store = richStore(locale: locale);
    return watchSnapshot(
      subs: store.history,
      catalog: store.catalog,
      today: store.today,
      money: store.money,
      pro: pro,
      weekStart: store.weekStart,
    );
  }

  test('le mois entier, son total et ce qui reste chaque jour', () {
    final data = read(fiche());
    final due = (data['due'] as List).cast<List<dynamic>>();
    final months = (data['months'] as List).cast<List<dynamic>>();
    final store = richStore();
    // Elle commence au premier paiement du mois, déjà passé.
    expect(due.first[0], epochDay(day(2026, 12, 2)));
    expect(months.first, [2026 * 12 + 11, 'December', store.money.format(16192)]);
    // Un mois entier par ligne, dans l'ordre, et leur total est celui de l'app.
    for (final (i, m) in months.indexed) {
      final at = 2026 * 12 + 11 + i;
      expect(m[0], at);
      final all = occurrencesIn(store.subs, at ~/ 12, at % 12 + 1);
      expect(m[2], store.money.format(all.fold(0, (s, o) => s + o.sub.cents)));
      expect(due.where((d) => d[4] == at).length, all.length, reason: 'mois $at entier');
    }
    expect(months.length, greaterThanOrEqualTo(12));
    // Ce qui reste, chaque jour de l'année qui vient.
    for (var i = 0; i < 360; i++) {
      final date = day(2026, 12, 14 + i);
      final next = due.where((d) => (d[0] as int) >= epochDay(date)).first;
      final left = occurrencesIn(store.subs, date.year, date.month).where((o) => !o.date.isBefore(date));
      if (left.isEmpty) {
        expect(next[4], isNot(date.year * 12 + date.month - 1));
      } else {
        expect(next[2], store.money.format(left.fold(0, (s, o) => s + o.sub.cents)), reason: '$date');
      }
    }
    expect(data['w'], ['M', 'T', 'W', 'T', 'F', 'S', 'S']);
    expect(fiche().length, lessThan(60000), reason: 'WatchConnectivity refuse les envois trop gros');
  });

  test('sans Subflip Pro, l\'app de la montre garde ses abonnements ; les complications savent qu\'il manque', () {
    final data = read(fiche(pro: false));
    expect(data['pro'], false);
    expect((data['subs'] as List).length, 12);
  });

  test('beaucoup d\'abonnements : la fiche reste courte et dit jusqu\'à quand elle suffit', () {
    final store = demoStore(empty: true);
    final subs = [
      for (var i = 0; i < 80; i++)
        Subscription(id: 's$i', name: 'Service $i', cents: 999, start: day(2026, 1, i % 28 + 1)),
    ];
    final data = read(
      watchSnapshot(
        subs: subs,
        catalog: store.catalog,
        today: day(2026, 12, 14),
        money: store.money,
        pro: true,
        weekStart: 1,
      ),
    );
    final due = data['due'] as List;
    expect(due.length, 500);
    expect(data['until'] as int, lessThan((due.last as List)[0] as int));
    for (final m in (data['months'] as List).cast<List<dynamic>>()) {
      expect(due.where((d) => (d as List)[4] == m[0]).length, 80, reason: 'aucun mois coupé');
    }
  });

  test('l\'iPhone envoie à la montre, un autre téléphone non', () {
    for (final (platform, count) in [(TargetPlatform.iOS, 1), (TargetPlatform.android, 0)]) {
      debugDefaultTargetPlatformOverride = platform;
      final board = FakeBoard();
      final store = demoStore(board: board, pro: Pro());
      expect(board.watch.length, count);
      // Rien n'a changé : rien ne repart. Un abonnement de moins : la fiche repart.
      store.dayChanged();
      expect(board.watch.length, count);
      store.remove(store.subs.first.id);
      expect(board.watch.length, count * 2);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  group('pour les images et les vérifications', () {
    const coins = 'watch_assets/coins';
    final samples = {'watch': fiche(), 'watch_fr': fiche(locale: const ui.Locale('fr', 'FR'))};
    L.use(const ui.Locale('en', 'US'));

    test('les fiches d\'exemple sont à jour', () {
      for (final MapEntry(key: name, value: text) in samples.entries) {
        final file = File('test/fixtures/$name.json');
        if (redo) file.writeAsStringSync(text);
        expect(file.readAsStringSync(), text, reason: 'à refaire avec : TILES=1 flutter test test/watch_test.dart');
      }
    });

    // TILES=1 flutter test test/watch_test.dart : redessine les pièces.
    testWidgets('redessiner les pièces', skip: !redo, (tester) async {
      const size = 120;
      await tester.runAsync(() async {
        // Sans la police, les initiales (« Cc » pour Adobe) seraient des rectangles.
        await loadFonts();
        Directory(coins).createSync(recursive: true);
        for (final service in loadCatalog().all) {
          final recorder = ui.PictureRecorder();
          paintCoin(ui.Canvas(recorder), CoinLook.service(service), const ui.Offset(size / 2, size / 2), size / 2);
          final image = await recorder.endRecording().toImage(size, size);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$coins/${service.id}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        }
      });
    });

    test('chaque service du catalogue a sa pièce', () {
      expect(
        [
          for (final service in loadCatalog().all)
            if (!File('$coins/${service.id}.png').existsSync()) service.id,
        ],
        isEmpty,
        reason: 'à refaire avec : TILES=1 flutter test test/watch_test.dart',
      );
    });
  });
}
