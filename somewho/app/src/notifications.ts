/**
 * Notifications are an iPhone feature for now (see notifications.ios.ts). On the web
 * and on Android these do nothing: the chat is still kept while the app is away and letters
 * still arrive, the person is simply not told.
 */

/** What a notification is about when it concerns a letter: the letter to open. */
export type Opened = { kind: 'letter' | 'reply'; id: string } | null;

/** The address to notify this device at, or null. With `ask`, the person is asked for permission if needed. */
export async function registerForPush(ask = true): Promise<string | null> {
  void ask;
  return null;
}

/** Remove what is shown in the notification centre and on the app icon. */
export function clearNotifications(): void {}

/** Call `listener` when the app is opened from a notification. Returns the function that stops listening. */
export function onNotificationOpened(listener: (opened: Opened) => void): () => void {
  void listener;
  return () => {};
}

/** Call `listener` when a notification arrives while the app is on screen. */
export function onNotificationReceived(listener: () => void): () => void {
  void listener;
  return () => {};
}
