import { useEffect, useState, useSyncExternalStore } from 'react';
import { ChatClient } from './client';

/** A chat session that lives as long as the component using it. */
export function useChat(device: string) {
  const [client] = useState(() => new ChatClient(device));
  const state = useSyncExternalStore(client.subscribe, client.getSnapshot, client.getSnapshot);

  useEffect(() => {
    client.start();
    return () => client.stop();
  }, [client]);

  return { client, state };
}
