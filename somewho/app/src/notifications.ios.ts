import * as Notifications from 'expo-notifications';
import type { Opened } from './notifications';

/** What the server put in a notification about a letter. */
function letterOf(content: Notifications.NotificationContent, trigger: unknown): Opened {
  const payload = (trigger as { payload?: Record<string, unknown> } | null)?.payload ?? {};
  const data = { ...payload, ...(content.data ?? {}) } as Record<string, unknown>;
  const { kind, id } = data;
  return (kind === 'letter' || kind === 'reply') && typeof id === 'string' ? { kind, id } : null;
}

// While the app is open the chat itself shows a message: no banner, no sound.
// A letter still announces itself, quietly: a banner, no sound.
Notifications.setNotificationHandler({
  handleNotification: async (notification) => {
    const letter = letterOf(notification.request.content, notification.request.trigger) !== null;
    return { shouldShowBanner: letter, shouldShowList: letter, shouldPlaySound: false, shouldSetBadge: false };
  },
});

/**
 * The address to notify this device at, or null. With `ask` (the default), the person is asked
 * for permission if needed; without it, only someone who already agreed gets an address.
 */
export async function registerForPush(ask = true): Promise<string | null> {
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

/**
 * Call `listener` when the app is opened from a notification, with the letter it is about
 * (null for a notification of the chat). Returns the function that stops listening.
 */
export function onNotificationOpened(listener: (opened: Opened) => void): () => void {
  const about = (response: Notifications.NotificationResponse) =>
    letterOf(response.notification.request.content, response.notification.request.trigger);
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
