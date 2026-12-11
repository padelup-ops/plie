import { PixelRatio, Share } from 'react-native';
import * as Sharing from 'expo-sharing';
import { captureRef } from 'react-native-view-shot';
import type { CardRef } from './ShareCard';

/** How a share ended: handed to the phone's share sheet, or copied as text where there is none. */
export type Shared = 'shared' | 'copied' | 'failed';

/** The picture is 1080 × 1920 pixels whatever the phone: the upright format of stories. */
const PICTURE = { width: 1080, height: 1920 };

/**
 * Turn the card on screen into a picture and hand it to the share sheet of the phone.
 * If the picture cannot be made, the words alone are shared.
 */
export async function shareLetter(card: CardRef, words: string): Promise<Shared> {
  try {
    const scale = PixelRatio.get();
    const file = await captureRef(card, {
      format: 'png',
      quality: 1,
      result: 'tmpfile',
      width: PICTURE.width / scale,
      height: PICTURE.height / scale,
    });
    // The picture comes back as a plain path on iPhone; the share sheet wants the address of a file.
    const uri = file.startsWith('/') ? `file://${file}` : file;
    await Sharing.shareAsync(uri, { mimeType: 'image/png', UTI: 'public.png' });
    return 'shared';
  } catch {
    try {
      await Share.share({ message: words });
      return 'shared';
    } catch {
      return 'failed';
    }
  }
}
