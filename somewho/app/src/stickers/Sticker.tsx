import { memo } from "react";
import { SvgXml } from "react-native-svg";
import { STICKER_SVG, type StickerId } from "./art";

/** One sticker, drawn at the given size. */
export const Sticker = memo(function Sticker({
  id,
  size,
}: {
  id: StickerId;
  size: number;
}) {
  return <SvgXml xml={STICKER_SVG[id]} width={size} height={size} />;
});
