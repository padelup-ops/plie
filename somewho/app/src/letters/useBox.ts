import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { AppState } from 'react-native';
import { createApi, type Box, type ReportReason, type Result } from './api';
import { REFRESH_MS } from '../config';
import { clearNotifications, onNotificationReceived, registerForPush } from '../notifications';

/**
 * The mailbox of this app, kept in step with the server: checked when the app opens,
 * when it comes back to the screen, when a notification arrives, and every so often meanwhile.
 */
export function useBox(device: string) {
  const api = useMemo(() => createApi(device), [device]);
  const [box, setBox] = useState<Box | null>(null);
  const [offline, setOffline] = useState(false);
  const alive = useRef(true);

  const apply = useCallback((result: Result) => {
    if (!alive.current) return result;
    if (result.ok) {
      setBox(result.box);
      setOffline(false);
    } else if (result.error === 'offline') {
      setOffline(true);
    }
    return result;
  }, []);

  const refresh = useCallback(() => api.box().then(apply), [api, apply]);

  /** Ask (once) to be told when a letter arrives, and give the server the address to notify. */
  const enablePush = useCallback(
    (ask: boolean) =>
      registerForPush(ask).then((token) => {
        if (token) api.hello(token).then(apply);
      }),
    [api, apply],
  );

  useEffect(() => {
    alive.current = true;
    api.hello().then(apply);
    // Someone who already allowed notifications keeps getting them; nobody is asked at launch.
    enablePush(false);
    clearNotifications();
    const timer = setInterval(() => AppState.currentState === 'active' && refresh(), REFRESH_MS);
    const state = AppState.addEventListener('change', (next) => {
      if (next !== 'active') return;
      refresh();
      clearNotifications();
    });
    const stop = onNotificationReceived(() => refresh());
    return () => {
      alive.current = false;
      clearInterval(timer);
      state.remove();
      stop();
    };
  }, [api, apply, enablePush, refresh]);

  return {
    box,
    offline,
    refresh,
    enablePush,
    send: (text: string, share: boolean) => api.send(text, share).then(apply),
    open: (id: string) => api.open(id).then(apply),
    reply: (id: string, text: string) => api.reply(id, text).then(apply),
    report: (id: string, reason: ReportReason) => api.report(id, reason).then(apply),
    block: (id: string) => api.block(id).then(apply),
    remove: (id: string) => api.remove(id).then(apply),
    erase: () => api.erase().then(apply),
  };
}

export type Mailbox = ReturnType<typeof useBox>;
