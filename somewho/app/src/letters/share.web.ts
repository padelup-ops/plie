import type { Shared } from './share';
import type { CardRef } from './ShareCard';

/** In a browser the words are shared, not the picture: through the browser's share sheet, or the clipboard. */
export async function shareLetter(_card: CardRef, words: string): Promise<Shared> {
  if (typeof navigator.share === 'function') {
    try {
      await navigator.share({ text: words });
      return 'shared';
    } catch (err) {
      // Closing the share sheet is not a failure.
      if (err instanceof Error && err.name === 'AbortError') return 'shared';
    }
  }
  try {
    await navigator.clipboard.writeText(words);
    return 'copied';
  } catch {
    return 'failed';
  }
}
