import * as Notifications from 'expo-notifications';

// While the app is open the chat itself shows the message: no banner, no sound.
Notifications.setNotificationHandler({
  handleNotification: async () => ({
    shouldShowBanner: false,
    shouldShowList: false,
    shouldPlaySound: false,
    shouldSetBadge: false,
  }),
});

/** Ask for permission if needed and return the address to notify this device at, or null. */
export async function registerForPush(): Promise<string | null> {
  try {
    let permission = await Notifications.getPermissionsAsync();
    if (!permission.granted && permission.canAskAgain) {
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

/** Call `listener` when the app is opened from a notification. Returns the function that stops listening. */
export function onNotificationOpened(listener: () => void): () => void {
  // Opened from a notification while the app was closed.
  if (Notifications.getLastNotificationResponse()) {
    Notifications.clearLastNotificationResponse();
    listener();
  }
  const subscription = Notifications.addNotificationResponseReceivedListener(() => {
    Notifications.clearLastNotificationResponse();
    listener();
  });
  return () => subscription.remove();
}
