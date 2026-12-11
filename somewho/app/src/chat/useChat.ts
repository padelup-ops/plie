import { useEffect, useState, useSyncExternalStore } from 'react';
import { AppState, Platform } from 'react-native';
import { clearNotifications, registerForPush } from '../notifications';
import type { Card } from '../card';
import { ChatClient, type GroupSize } from './client';

/** A chat session that lives as long as the component using it. */
export function useChat(device: string, card: Card, size: GroupSize, lounge: string, country: string | null) {
  const [client] = useState(() => new ChatClient(device, card, size, lounge, country));
  const state = useSyncExternalStore(client.subscribe, client.getSnapshot, client.getSnapshot);

  useEffect(() => {
    client.start();
    return () => client.stop();
  }, [client]);

  // On a phone the app does not run in the background: the server keeps our place and
  // notifies us, and we catch up on return. A browser tab keeps its connection instead.
  useEffect(() => {
    if (Platform.OS === 'web') return;
    let active = true;
    clearNotifications();
    registerForPush().then((token) => {
      if (active && token) client.setPushToken(token);
    });
    const subscription = AppState.addEventListener('change', (next) => {
      if (next === 'background') client.sleep();
      else if (next === 'active') {
        client.wake();
        clearNotifications();
      }
    });
    return () => {
      active = false;
      subscription.remove();
    };
  }, [client]);

  return { client, state };
}
