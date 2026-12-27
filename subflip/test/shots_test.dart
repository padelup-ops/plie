// Fabrique des images de l'app pour les comparer à la vidéo du concept. Ne tourne que sur demande :
//   SHOTS_DIR=/chemin flutter test test/shots_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:subflip/app.dart';
import 'package:subflip/design.dart';
import 'package:subflip/home.dart';
import 'package:subflip/pro.dart';

import 'support.dart';

void main() {
  final dir = Platform.environment['SHOTS_DIR'];

  Future<void> shot(WidgetTester tester, String name) async {
    await expectLater(find.byType(SubflipApp), matchesGoldenFile(Uri.file('$dir/$name.png')));
  }

  // Le centre de la flèche « mois suivant », sur un écran de 393 points de large.
  const next = Offset(D.margin + D.nextX, 59 + 197 + D.headerY);

  testWidgets('captures : au repos puis la page qui tourne', (tester) async {
    // 1,661 pixel par point : le cadrage de la vidéo pendant que la page tourne.
    usePhone(tester, pixelRatio: 1.661);
    await loadFonts();
    await tester.pumpWidget(SubflipApp(store: demoStore()));
    await tester.pump();
    await shot(tester, 'rest');
    final gesture = await tester.startGesture(next);
    await tester.pump(const Duration(milliseconds: 50));
    await shot(tester, 'pressed');
    await gesture.up();
    await tester.pump();
    // La vidéo est à 60 images par seconde et la page se soulève à l'image 80.
    var elapsed = 0;
    for (var frame = 81; frame <= 150; frame++) {
      final ms = ((frame - 80) * 1000 / 60).round();
      await tester.pump(Duration(milliseconds: ms - elapsed));
      elapsed = ms;
      if (frame <= 125) await shot(tester, 'flip_$frame');
      if (frame >= 122) await shot(tester, 'roll_$frame');
    }
    await tester.pumpAndSettle();
    await shot(tester, 'january');
  }, skip: dir == null);

  testWidgets('captures : l\'écran entier au cadrage de la vidéo au repos', (tester) async {
    usePhone(tester, pixelRatio: 1.1145);
    await loadFonts();
    await tester.pumpWidget(SubflipApp(store: demoStore()));
    await tester.pump();
    await shot(tester, 'small_rest');
    await tester.tapAt(next);
    await tester.pumpAndSettle();
    await shot(tester, 'small_january');
    // La fin de la vidéo : la liste de janvier défile sous le calendrier, qui ne bouge pas.
    final list = tester.state<ScrollableState>(
      find.descendant(of: find.byType(ScrollingRows), matching: find.byType(Scrollable)),
    );
    // Où en est la liste à chaque image de la vidéo (numéro de l'image : défilement en points).
    const video = {
      214: 2.69, 216: 6.28, 217: 8.08, 218: 9.87, 219: 12.56, 220: 15.25, 222: 20.64, 224: 26.92, 226: 33.20, //
      228: 39.48, 230: 46.66, 232: 52.94, 234: 59.22, 236: 64.60, 240: 74.47, 244: 82.55, 248: 87.03, 250: 88.83,
    };
    for (final MapEntry(key: frame, value: offset) in video.entries) {
      list.position.jumpTo(offset);
      await tester.pump();
      await tester.pump();
      await shot(tester, 'list_f$frame');
    }
    list.position.jumpTo(list.position.maxScrollExtent);
    await tester.pump();
    await tester.pump();
    await shot(tester, 'list_end');
  }, skip: dir == null);

  // La capture demandée par Apple pour vérifier l'achat : la feuille de Subflip Pro telle qu'un iPhone la montre
  // quand la version gratuite est pleine, à 1242 × 2688 pixels. À copier dans store/iap-review.png.
  testWidgets('capture : la feuille de Subflip Pro, pour la vérification de l\'achat par Apple', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      usePhone(tester, size: const Size(414, 896), pixelRatio: 3);
      await loadFonts();
      final pro = Pro(shop: FakeShop());
      await pro.start();
      final store = demoStore(pro: pro);
      await tester.pumpWidget(SubflipApp(store: store));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Add a subscription'));
      await tester.pumpAndSettle();
      expect(find.text(r'Unlock for $4.99'), findsOneWidget);
      expect(find.text('Yours on every iPhone signed in to your Apple account'), findsOneWidget);
      await shot(tester, 'iap_review');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }, skip: dir == null);
}
