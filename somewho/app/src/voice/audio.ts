import { Platform } from 'react-native';
import { AudioQuality, IOSOutputFormat, type RecordingOptions } from 'expo-audio';
import { HTTP_URL } from '../config';

/** A voice message lasts this long at most; the server holds the same limits. */
export const VOICE_MAX_MS = 30_000;
/** Shorter than this is a slip of the finger, not a message. */
export const VOICE_MIN_MS = 700;
export const VOICE_MAX_BYTES = 300 * 1024;

/**
 * What a browser can record that the most apps can play: AAC in an MP4 file, like the phones, when
 * the browser knows how; Opus in a WebM file otherwise (an iPhone app cannot play that one).
 */
function webMimeType(): string | undefined {
  const Recorder = (globalThis as any).MediaRecorder;
  if (!Recorder?.isTypeSupported) return undefined;
  return ['audio/mp4;codecs=mp4a.40.2', 'audio/mp4', 'audio/webm;codecs=opus', 'audio/webm'].find((type) => Recorder.isTypeSupported(type));
}

/** Speech, not music: one channel and a low bitrate keep thirty seconds around a hundred kilobytes. */
export const VOICE_RECORDING: RecordingOptions = {
  extension: '.m4a',
  sampleRate: 22050,
  numberOfChannels: 1,
  bitRate: 32000,
  android: { outputFormat: 'mpeg4', audioEncoder: 'aac' },
  ios: { outputFormat: IOSOutputFormat.MPEG4AAC, audioQuality: AudioQuality.MEDIUM },
  web: Platform.OS === 'web' ? { mimeType: webMimeType(), bitsPerSecond: 32000 } : {},
};

/** Where the app listens to a voice message of the chat: the server keeps it under this name while the chat lasts. */
export const clipUrl = (key: string, ext: string) => `${HTTP_URL}/voice/${key}.${ext}`;

/** The recording as the server takes it: the bytes of the file, in base64. Null when it cannot be read or is too big. */
export async function readClip(uri: string): Promise<string | null> {
  try {
    const blob = await (await fetch(uri)).blob();
    if (!blob.size || blob.size > VOICE_MAX_BYTES) return null;
    return await new Promise((resolve) => {
      const reader = new FileReader();
      reader.onerror = () => resolve(null);
      reader.onload = () => {
        const url = typeof reader.result === 'string' ? reader.result : '';
        const comma = url.indexOf(',');
        resolve(comma === -1 ? null : url.slice(comma + 1));
      };
      reader.readAsDataURL(blob);
    });
  } catch {
    return null;
  }
}

/** 0:07 */
export function clock(ms: number): string {
  const seconds = Math.max(0, Math.round(ms / 1000));
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}
