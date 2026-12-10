/**
 * Notifications are an iPhone feature for now (see notifications.ios.ts). On the web
 * and on Android these do nothing: the chat is still kept while the app is away, the
 * person is simply not told about new messages.
 */

/** Ask for permission if needed and return the address to notify this device at, or null. */
export async function registerForPush(): Promise<string | null> {
  return null;
}

/** Remove what is shown in the notification centre and on the app icon. */
export function clearNotifications(): void {}

/** Call `listener` when the app is opened from a notification. Returns the function that stops listening. */
export function onNotificationOpened(listener: () => void): () => void {
  void listener;
  return () => {};
}
