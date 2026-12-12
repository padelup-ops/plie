import { useSyncExternalStore } from 'react';
import { createAudioPlayer, setAudioModeAsync, type AudioPlayer } from 'expo-audio';

/**
 * One voice message plays at a time, and only when the person taps it: nothing is ever played on
 * arrival. `id` is the message being listened to; `failed` holds the last one that could not be
 * played (the server no longer has it, or this device cannot read that kind of file).
 */
type Playing = { id: number | null; playing: boolean; position: number; duration: number; failed: number | null };

let state: Playing = { id: null, playing: false, position: 0, duration: 0, failed: null };
let player: AudioPlayer | null = null;
let loadTimer: ReturnType<typeof setTimeout> | null = null;
const listeners = new Set<() => void>();

function set(patch: Partial<Playing>) {
  state = { ...state, ...patch };
  for (const l of listeners) l();
}

function fail() {
  if (loadTimer) clearTimeout(loadTimer);
  loadTimer = null;
  const id = state.id;
  try {
    player?.pause();
  } catch {
    // Nothing was playing.
  }
  set({ id: null, playing: false, position: 0, duration: 0, failed: id });
}

function ensurePlayer(): AudioPlayer {
  if (player) return player;
  player = createAudioPlayer(null, { updateInterval: 120 });
  player.addListener('playbackStatusUpdate', (status) => {
    if (state.id === null) return;
    if (status.error) return fail();
    if (status.isLoaded && loadTimer) {
      clearTimeout(loadTimer);
      loadTimer = null;
    }
    if (status.didJustFinish) return stopVoice();
    set({
      playing: status.playing,
      position: Number.isFinite(status.currentTime) ? status.currentTime * 1000 : 0,
      duration: Number.isFinite(status.duration) && status.duration > 0 ? status.duration * 1000 : state.duration,
    });
  });
  return player;
}

/** Stop whatever is playing (the chat is left, a recording starts). */
export function stopVoice() {
  if (loadTimer) clearTimeout(loadTimer);
  loadTimer = null;
  try {
    player?.pause();
  } catch {
    // Nothing was playing.
  }
  if (state.id !== null || state.playing) set({ id: null, playing: false, position: 0, duration: 0 });
}

/** Tap on a voice message: listen to it, pause it, or carry on. */
export function toggleVoice(id: number, uri: string) {
  const p = ensurePlayer();
  if (state.id === id) {
    if (state.playing) p.pause();
    else p.play();
    return;
  }
  stopVoice();
  set({ id, playing: false, position: 0, duration: 0, failed: state.failed === id ? null : state.failed });
  // Through the loudspeaker, and even when the phone's ringer is switched off.
  setAudioModeAsync({ playsInSilentMode: true, allowsRecording: false }).catch(() => {});
  try {
    p.replace({ uri });
    p.play();
  } catch {
    return fail();
  }
  // A file that never loads (the server let go of it) must not leave the button spinning.
  loadTimer = setTimeout(() => state.id === id && !state.playing && state.position === 0 && fail(), 8000);
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
};
const snapshot = () => state;

export function useVoicePlayback(): Playing {
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}
