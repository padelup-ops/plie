import * as Notifications from 'expo-notifications';
import type { Opened } from './notifications';

// While the app is open a letter still announces itself, quietly: a banner, no sound.
Notifications.setNotificationHandler({
  handleNotification: async () => ({
    shouldShowBanner: true,
    shouldShowList: true,
    shouldPlaySound: false,
    shouldSetBadge: false,
  }),
});

/** The address to notify this device at, or null. With `ask`, the person is asked for permission if needed. */
export async function registerForPush(ask: boolean): Promise<string | null> {
  try {
    let permission = await Notifications.getPermissionsAsync();
    if (!permission.granted && ask && permission.canAskAgain) {
      permission = await Notifications.requestPermissionsAsync({
        ios: { allowAlert: true, allowBadge: true, allowSound: true },
      });
    }
    if (!permission.granted) return null;
    const token = await Notifications.getDevicePushTokenAsync();
    return typeof token.data === 'string' ? token.data : null;
  } catch {
    // No permission, no network, or a simulator: the app works without notifications.
    return null;
  }
}

/** Remove what is shown in the notification centre and on the app icon. */
export function clearNotifications(): void {
  Notifications.dismissAllNotificationsAsync().catch(() => {});
  Notifications.setBadgeCountAsync(0).catch(() => {});
}

/** Which letter a notification is about, read from what the server put in it. */
function about(response: Notifications.NotificationResponse): Opened {
  const content = response.notification.request.content;
  const trigger = response.notification.request.trigger as { payload?: Record<string, unknown> } | null;
  const data = { ...(trigger?.payload ?? {}), ...(content.data ?? {}) } as Record<string, unknown>;
  const kind = data.kind;
  const id = data.id;
  return (kind === 'letter' || kind === 'reply') && typeof id === 'string' ? { kind, id } : null;
}

/** Call `listener` when the app is opened from a notification. Returns the function that stops listening. */
export function onNotificationOpened(listener: (opened: Opened) => void): () => void {
  // Opened from a notification while the app was closed.
  const last = Notifications.getLastNotificationResponse();
  if (last) {
    Notifications.clearLastNotificationResponse();
    listener(about(last));
  }
  const subscription = Notifications.addNotificationResponseReceivedListener((response) => {
    Notifications.clearLastNotificationResponse();
    listener(about(response));
  });
  return () => subscription.remove();
}

/** Call `listener` when a notification arrives while the app is on screen. */
export function onNotificationReceived(listener: () => void): () => void {
  const subscription = Notifications.addNotificationReceivedListener(() => listener());
  return () => subscription.remove();
}
