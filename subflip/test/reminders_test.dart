// Les rappels de paiement : quel jour, à quelle heure, avec quel texte ; ce que l'app pose sur le téléphone
// quand on les active, les règle ou les coupe ; leur réglage dans le panneau des réglages.
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subflip/design.dart';
import 'package:subflip/l10n.dart';
import 'package:subflip/model.dart';
import 'package:subflip/money.dart';
import 'package:subflip/notifier.dart';
import 'package:subflip/reminders.dart';
import 'package:subflip/store.dart';
import 'package:subflip/widgets.dart';

import 'support.dart';

Subscription sub(String name, int cents, DateTime start, {CycleUnit unit = CycleUnit.month, int every = 1}) {
  return Subscription(id: name, name: name, cents: cents, start: start, unit: unit, every: every);
}

void main() {
  setUpAll(loadFonts);
  setUp(() => L.use(const Locale('en', 'US')));

  final dollars = Money('USD', const Locale('en', 'US'));
  // Le moment de la vidéo : jeudi 17 décembre 2026, 9 h 41.
  final now = DateTime(2026, 12, 17, 9, 41);

  List<Reminder> plan(List<Subscription> subs, {int days = 1, int at = 9 * 60, DateTime? from, int limit = 60}) {
    return planReminders(subs: subs, now: from ?? now, daysBefore: days, minuteOfDay: at, money: dollars, limit: limit);
  }

  group('le calcul des rappels', () {
    test('la veille à 9 h : un rappel par paiement, du plus proche au plus lointain', () {
      final reminders = plan([sub('Netflix', 1799, day(2026, 11, 28))]);
      expect(reminders.first.at, DateTime(2026, 12, 27, 9));
      expect(reminders.first.due, day(2026, 12, 28));
      expect(reminders.first.title, r'Netflix · $17.99');
      expect(reminders.first.body, 'Due tomorrow');
      expect(reminders[1].at, DateTime(2027, 1, 27, 9));
      // Quatorze mois d'avance : décembre 2026 à janvier 2028.
      expect(reminders, hasLength(14));
      expect(reminders.last.due, day(2028, 1, 28));
      for (var i = 1; i < reminders.length; i++) {
        expect(reminders[i].at.isAfter(reminders[i - 1].at), isTrue);
      }
    });

    test('un rappel dont l\'heure est déjà passée n\'est pas posé', () {
      // Paiement demain, rappel la veille à 9 h : il est 9 h 41, c'est trop tard pour celui-là.
      final reminders = plan([sub('Spotify', 1299, day(2026, 11, 18))]);
      expect(reminders.first.due, day(2027, 1, 18));
      // Le même, rappelé à 18 h : il est encore temps.
      expect(plan([sub('Spotify', 1299, day(2026, 11, 18))], at: 18 * 60).first.at, DateTime(2026, 12, 17, 18));
    });

    test('le jour même, trois jours avant, une semaine avant', () {
      final netflix = [sub('Netflix', 1799, day(2026, 11, 28))];
      final same = plan(netflix, days: 0, at: 8 * 60).first;
      expect(same.at, DateTime(2026, 12, 28, 8));
      expect(same.body, 'Due today');
      final three = plan(netflix, days: 3).first;
      expect(three.at, DateTime(2026, 12, 25, 9));
      expect(three.body, 'Due in 3 days (Monday, Dec 28)');
      final week = plan(netflix, days: 7, at: 20 * 60).first;
      expect(week.at, DateTime(2026, 12, 21, 20));
      expect(week.body, 'Due in a week (Monday, Dec 28)');
    });

    test('le rappel d\'un paiement du début du mois tombe à la fin du mois d\'avant', () {
      final reminders = plan([sub('Notion', 1200, day(2026, 11, 2))], days: 3);
      expect(reminders.first.due, day(2027, 1, 2));
      expect(reminders.first.at, DateTime(2026, 12, 30, 9));
    });

    test('plusieurs paiements le même jour : un seul rappel, avec le total et les noms', () {
      final same = day(2026, 11, 28);
      final two = plan([sub('Netflix', 1799, same), sub('Figma', 1600, same)]).first;
      expect(two.title, r'2 payments · $33.99');
      expect(two.body, 'Tomorrow: Figma, Netflix');
      final six = plan([for (final name in 'ABCDEF'.split('')) sub(name, 100, same)], days: 3).first;
      expect(six.title, r'6 payments · $6.00');
      expect(six.body, 'In 3 days (Monday, Dec 28): A, B, C and 3 more');
    });

    test('en français', () {
      L.use(const Locale('fr', 'FR'));
      final euros = Money('EUR', const Locale('fr', 'FR'));
      List<Reminder> planFr(List<Subscription> subs, int days) {
        return planReminders(subs: subs, now: now, daysBefore: days, minuteOfDay: 9 * 60, money: euros);
      }

      final netflix = [sub('Netflix', 1799, day(2026, 11, 28))];
      expect(planFr(netflix, 0).first.body, 'Paiement aujourd’hui');
      expect(planFr(netflix, 1).first.body, 'Paiement demain');
      expect(planFr(netflix, 3).first.body, 'Paiement dans 3 jours (lundi 28 déc.)');
      expect(planFr(netflix, 7).first.body, 'Paiement dans une semaine (lundi 28 déc.)');
      expect(planFr(netflix, 1).first.title, startsWith('Netflix · 17,99'));
      final two = planFr([...netflix, sub('Figma', 1600, day(2026, 11, 28))], 1).first;
      expect(two.title, startsWith('2 paiements · 33,99'));
      expect(two.body, 'Demain : Figma, Netflix');
    });

    test('chaque semaine, chaque année, et le 31 dans un mois plus court', () {
      final weekly = plan([sub('Gym', 900, day(2026, 12, 4), unit: CycleUnit.week)], days: 0);
      expect(weekly.take(3).map((r) => r.due), [day(2026, 12, 18), day(2026, 12, 25), day(2027, 1, 1)]);
      final yearly = plan([sub('Domain', 1500, day(2025, 3, 10), unit: CycleUnit.year)]);
      expect(yearly.map((r) => r.due), [day(2027, 3, 10)]);
      final last = plan([sub('Rent', 90000, day(2026, 10, 31))], days: 0);
      expect(last.take(3).map((r) => r.due), [day(2026, 12, 31), day(2027, 1, 31), day(2027, 2, 28)]);
    });

    test('pas plus de rappels que le téléphone n\'en garde, et les plus proches d\'abord', () {
      final many = [for (var d = 1; d <= 28; d++) sub('S$d', 100, day(2026, 1, d))];
      final reminders = plan(many);
      expect(reminders, hasLength(remindLimit));
      expect(remindLimit, lessThan(64));
      // Dix jours de paiement restent en décembre (du 19 au 28), vingt-huit en janvier, et les vingt-deux
      // premiers de février : soixante.
      expect(reminders.first.due, day(2026, 12, 19));
      expect(reminders.last.due, day(2027, 2, 22));
      expect(plan(many, limit: 5), hasLength(5));
    });

    test('le numéro d\'un rappel ne change pas d\'un calcul à l\'autre, et diffère d\'un jour à l\'autre', () {
      final subs = [sub('Netflix', 1799, day(2026, 11, 28)), sub('Figma', 1600, day(2026, 11, 21))];
      final first = plan(subs), later = plan(subs, from: DateTime(2026, 12, 18, 7));
      expect(later.first.id, first.first.id);
      expect(first.map((r) => r.id).toSet(), hasLength(first.length));
      expect(first.first.id, day(2026, 12, 21).difference(day(1970, 1, 1)).inDays);
    });

    test('les abonnements de l\'exemple n\'ont pas de rappel', () {
      final example = sub('Netflix', 1799, day(2026, 11, 28)).copyWith(example: true);
      expect(plan([example]), isEmpty);
      expect(plan([example, sub('Figma', 1600, day(2026, 11, 21))]).first.title, r'Figma · $16.00');
      expect(plan(const []), isEmpty);
    });

    test('l\'heure du rappel, comme le téléphone l\'écrit', () {
      expect(remindTimeLabel(9 * 60, use24h: false), '9 AM');
      expect(remindTimeLabel(12 * 60, use24h: false), '12 PM');
      expect(remindTimeLabel(18 * 60, use24h: false), '6 PM');
      expect(remindTimeLabel(0, use24h: false), '12 AM');
      expect(remindTimeLabel(18 * 60, use24h: true), '18:00');
      L.use(const Locale('fr', 'FR'));
      expect(remindTimeLabel(18 * 60, use24h: true), '18 h');
      expect(remindLeadLabel(1), 'La veille');
    });

    test('l\'instant donné au téléphone est le bon, en temps universel', () {
      final at = DateTime(2027, 3, 28, 9);
      final instant = LocalNotifier.instant(at);
      expect(instant.millisecondsSinceEpoch, at.millisecondsSinceEpoch);
      expect(instant.isUtc, isTrue);
      expect(instant.location.name, 'Etc/UTC');
      expect(instant.toIso8601String(), endsWith('Z'));
    });
  });

  group('les rappels dans l\'app', () {
    test('activés : la permission est demandée, puis les rappels sont posés et suivent les réglages', () async {
      final notifier = FakeNotifier();
      final store = demoStore(notifier: notifier);
      expect(store.remind, isFalse);
      expect(notifier.posts, isEmpty);

      expect(await store.setRemind(true), isTrue);
      await pumpEventQueue();
      expect(notifier.requests, 1);
      expect(store.remind, isTrue);
      // Spotify est dû demain, mais 9 h est passé : le premier rappel est celui de Figma, lundi.
      expect(notifier.posted.first.title, r'Figma · $16.00');
      expect(notifier.posted.first.at, DateTime(2026, 12, 20, 9));
      expect(notifier.posted, hasLength(remindLimit));

      store.setRemindDays(0);
      await pumpEventQueue();
      expect(notifier.posted.first.title, r'Spotify · $12.99');
      expect(notifier.posted.first.body, 'Due today');
      expect(notifier.posted.first.at, DateTime(2026, 12, 18, 9));

      store.setRemindAt(20 * 60);
      await pumpEventQueue();
      expect(notifier.posted.first.at, DateTime(2026, 12, 18, 20));

      // Un abonnement de plus, un de moins, une autre devise : les rappels suivent.
      store.save(sub('Gym', 2500, day(2026, 12, 18)));
      await pumpEventQueue();
      expect(notifier.posted.first.title, r'2 payments · $37.99');
      store.remove('Gym');
      store.setCurrency('EUR');
      await pumpEventQueue();
      expect(notifier.posted.first.title, 'Spotify · €12.99');
    });

    test('plusieurs changements d\'affilée : ce qui reste posé correspond au dernier état', () async {
      final notifier = FakeNotifier();
      final store = demoStore(notifier: notifier);
      await store.setRemind(true);
      store.setRemindDays(3);
      store.setRemindAt(8 * 60);
      store.remove(store.subs.firstWhere((s) => s.name == 'Figma').id);
      await pumpEventQueue();
      // Dropbox le 24, trois jours avant, à 8 h.
      expect(notifier.posted.first.title, r'Dropbox · $11.99');
      expect(notifier.posted.first.at, DateTime(2026, 12, 21, 8));
    });

    test('coupés : plus aucun rappel posé, et rien n\'est reposé ensuite', () async {
      final notifier = FakeNotifier();
      final store = demoStore(notifier: notifier);
      await store.setRemind(true);
      await pumpEventQueue();
      expect(notifier.posted, isNotEmpty);
      expect(await store.setRemind(false), isTrue);
      await pumpEventQueue();
      expect(notifier.posted, isEmpty);
      final count = notifier.posts.length;
      store.setCurrency('EUR');
      store.dayChanged();
      await pumpEventQueue();
      expect(notifier.posts, hasLength(count));
    });

    test('le téléphone refuse les notifications : les rappels restent coupés', () async {
      final notifier = FakeNotifier(grant: false);
      final store = demoStore(notifier: notifier);
      expect(await store.setRemind(true), isFalse);
      await pumpEventQueue();
      expect(store.remind, isFalse);
      expect(notifier.posts, isEmpty);
      expect(await store.remindersBlocked(), isFalse);
      // Permises plus tard, puis retirées dans les réglages du téléphone : l'app le voit.
      notifier.grant = true;
      expect(await store.setRemind(true), isTrue);
      notifier.grant = false;
      expect(await store.remindersBlocked(), isTrue);
    });

    test('sans notifications sur l\'appareil, les rappels ne s\'activent pas', () async {
      final store = demoStore();
      expect(store.canRemind, isFalse);
      expect(await store.setRemind(true), isFalse);
      expect(store.remind, isFalse);
    });

    test('les réglages des rappels sont gardés, et les rappels reposés à l\'ouverture suivante', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final catalog = loadCatalog();
      const locale = Locale('en', 'US');
      DateTime clock() => now;
      final first = AppStore(catalog: catalog, locale: locale, prefs: prefs, notifier: FakeNotifier(), clock: clock);
      first.save(sub('Netflix', 1799, day(2026, 11, 28)));
      await first.setRemind(true);
      first.setRemindDays(3);
      first.setRemindAt(18 * 60);
      await pumpEventQueue();

      final notifier = FakeNotifier();
      final second = AppStore(catalog: catalog, locale: locale, prefs: prefs, notifier: notifier, clock: clock)..load();
      await pumpEventQueue();
      expect(second.remind, isTrue);
      expect(second.remindDays, 3);
      expect(second.remindAt, 18 * 60);
      expect(notifier.posted.first.at, DateTime(2026, 12, 25, 18));

      // Des réglages inconnus (une version plus récente, un fichier abîmé) : ceux par défaut.
      SharedPreferences.setMockInitialValues({
        'subflip.state.v1': '{"subs":[],"remind":true,"remindDays":9,"remindAt":61}',
      });
      final odd = AppStore(catalog: catalog, locale: locale, prefs: await SharedPreferences.getInstance())..load();
      expect(odd.remind, isTrue);
      expect(odd.remindDays, 1);
      expect(odd.remindAt, 9 * 60);
    });

    test('un nouveau jour : les rappels sont reposés', () async {
      final notifier = FakeNotifier();
      final store = demoStore(notifier: notifier);
      await store.setRemind(true);
      await pumpEventQueue();
      final count = notifier.posts.length;
      store.dayChanged();
      await pumpEventQueue();
      expect(notifier.posts, hasLength(count + 1));
    });
  });

  group('les rappels dans les réglages', () {
    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(RoundToggle));
      await tester.pumpAndSettle();
    }

    testWidgets('l\'interrupteur active les rappels, puis on choisit le délai et l\'heure', (tester) async {
      final notifier = FakeNotifier();
      final store = await start(tester, notifier: notifier);
      await openSettings(tester);
      expect(find.bySemanticsLabel('Payment reminders'), findsOneWidget);
      expect(find.text('1 day before, at '), findsNothing);

      await tester.tap(find.byType(RoundToggle));
      await tester.pumpAndSettle();
      expect(store.remind, isTrue);
      expect(notifier.requests, 1);
      expect(notifier.posted, isNotEmpty);
      expect(find.text('1 day before, at '), findsOneWidget);
      await snap(tester, 'tour_reminders');

      // La cloche glisse le long du fil : trois jours avant.
      final thread = tester.getRect(find.bySemanticsLabel('Days before'));
      await tester.tapAt(Offset(D.margin + (thread.width - 2 * D.margin) * 4.5 / 8, thread.center.dy));
      await tester.pumpAndSettle();
      await tester.tap(find.text('9 AM'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('6 PM'));
      await tester.pumpAndSettle();
      expect(store.remindDays, 3);
      expect(store.remindAt, 18 * 60);
      expect(notifier.posted.first.at, DateTime(2026, 12, 18, 18));
      expect(notifier.posted.first.body, 'Due in 3 days (Monday, Dec 21)');

      await tester.tap(find.byType(RoundToggle));
      await tester.pumpAndSettle();
      expect(store.remind, isFalse);
      expect(notifier.posted, isEmpty);
      expect(find.text('3 days before, at '), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('notifications refusées : l\'app le dit, mène aux réglages, et réessaie au retour', (tester) async {
      final notifier = FakeNotifier(grant: false);
      final store = await start(tester, notifier: notifier);
      await openSettings(tester);
      await tester.tap(find.byType(RoundToggle));
      await tester.pumpAndSettle();
      expect(store.remind, isFalse);
      expect(find.textContaining('Notifications are turned off for Subflip'), findsOneWidget);
      await snap(tester, 'tour_reminders_blocked');

      await tester.ensureVisible(find.text('Open the device’s settings'));
      await tester.tap(find.text('Open the device’s settings'));
      await tester.pumpAndSettle();
      expect(notifier.opened, 1);

      // La personne permet les notifications dans les réglages du téléphone, puis revient dans l'app.
      notifier.grant = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(store.remind, isTrue);
      expect(find.textContaining('Notifications are turned off'), findsNothing);
      expect(notifier.posted, isNotEmpty);
    });

    testWidgets('rappels activés mais notifications coupées depuis : les réglages le signalent', (tester) async {
      final notifier = FakeNotifier();
      final store = await start(tester, notifier: notifier);
      await store.setRemind(true);
      notifier.grant = false;
      await openSettings(tester);
      expect(find.textContaining('Notifications are turned off for Subflip'), findsOneWidget);
      notifier.grant = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.textContaining('Notifications are turned off'), findsNothing);
    });

    testWidgets('en français, avec l\'heure sur 24 heures', (tester) async {
      final store = await start(tester, locale: const Locale('fr', 'FR'), notifier: FakeNotifier());
      await tester.tap(find.bySemanticsLabel('Réglages'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(RoundToggle));
      await tester.tap(find.byType(RoundToggle));
      await tester.pumpAndSettle();
      expect(store.remind, isTrue);
      expect(find.bySemanticsLabel('Rappels de paiement'), findsOneWidget);
      await tester.tap(find.text('9 h'));
      await tester.pumpAndSettle();
      for (final label in ['La veille, à ', 'À quelle heure ?', '8 h', '18 h']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await snap(tester, 'tour_reminders_fr');
    });

    testWidgets('sans notifications sur l\'appareil, le réglage n\'est pas proposé', (tester) async {
      await start(tester);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Payment reminders'), findsNothing);
      expect(find.byType(RoundToggle), findsNothing);
    });
  });
}
