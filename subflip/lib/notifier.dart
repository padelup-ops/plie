import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'l10n.dart';
import 'reminders.dart';

/// Les rappels posés comme notifications locales : tout se passe sur le téléphone, rien ne part sur un serveur.
class LocalNotifier implements Notifier {
  /// Le pictogramme blanc de la barre d'état d'Android (res/drawable-*/ic_stat_subflip.png).
  static const _icon = 'ic_stat_subflip';
  static const _channel = 'payments';

  final _plugin = FlutterLocalNotificationsPlugin();
  Future<bool>? _ready;

  /// Prépare le module au premier besoin : une app qui n'a pas de rappel ne le réveille jamais.
  Future<bool> _init() => _ready ??= _start();

  Future<bool> _start() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(_icon),
          // La permission n'est demandée qu'au moment où l'on active les rappels, pas à l'ouverture de l'app.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> request() async {
    if (!await _init()) return false;
    try {
      final android = _android;
      if (android != null) return await android.requestNotificationsPermission() ?? false;
      return await _ios?.requestPermissions(alert: true, sound: true) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> allowed() async {
    if (!await _init()) return false;
    try {
      final android = _android;
      if (android != null) return await android.areNotificationsEnabled() ?? false;
      return (await _ios?.checkPermissions())?.isEnabled ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openSettings() async {
    if (!await _init()) return;
    try {
      await _plugin.openAppNotificationSettings();
    } catch (_) {
      // Sans cet écran sur le téléphone, il ne se passe rien.
    }
  }

  @override
  Future<void> replace(List<Reminder> reminders) async {
    if (!await _init()) return;
    try {
      await _plugin.cancelAllPendingNotifications();
    } catch (_) {
      return;
    }
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channel,
        tr('Payment reminders', 'Rappels de paiement'),
        channelDescription: tr('A reminder before each payment.', 'Un rappel avant chaque paiement.'),
        icon: _icon,
        color: const Color(0xFF111111),
        category: AndroidNotificationCategory.reminder,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentSound: true,
        presentBadge: false,
        threadIdentifier: _channel,
      ),
    );
    for (final reminder in reminders) {
      try {
        await _plugin.zonedSchedule(
          id: reminder.id,
          title: reminder.title,
          body: reminder.body,
          scheduledDate: instant(reminder.at),
          notificationDetails: details,
          // Une heure approximative suffit, et ne demande pas la permission des alarmes exactes.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: '${reminder.due.year}-${reminder.due.month}-${reminder.due.day}',
        );
      } catch (_) {
        // Un rappel refusé (une heure qui vient de passer) n'empêche pas de poser les suivants.
      }
    }
  }

  /// L'instant du rappel, donné en temps universel : le téléphone a déjà converti son heure locale
  /// (changements d'heure compris), et aucune base de fuseaux n'est à charger.
  static tz.TZDateTime instant(DateTime at) => tz.TZDateTime.from(at, tz.UTC);
}
