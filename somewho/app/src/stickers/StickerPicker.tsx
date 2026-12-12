import {
  Pressable,
  ScrollView,
  StyleSheet,
  useWindowDimensions,
  View,
} from "react-native";
import { colors, MAX_WIDTH } from "../theme";
import { STICKER_EMOJI, STICKER_IDS, type StickerId } from "./art";
import { Sticker } from "./Sticker";

/**
 * The stickers one can send, in a panel above the composer. They are the app's own drawings: nothing
 * of the person's goes with them, so there is nothing in them to filter or to report.
 */
export function StickerPicker({ onPick }: { onPick: (id: StickerId) => void }) {
  const { width } = useWindowDimensions();
  // Four to a row on a phone, all sixteen in two rows where there is room.
  const columns = Math.min(width, MAX_WIDTH) >= 520 ? 8 : 4;
  return (
    <View style={styles.panel} testID="sticker-panel">
      <ScrollView
        style={styles.scroll}
        contentContainerStyle={styles.grid}
        keyboardShouldPersistTaps="handled"
      >
        {STICKER_IDS.map((id) => (
          <Pressable
            key={id}
            onPress={() => onPick(id)}
            accessibilityRole="button"
            accessibilityLabel={STICKER_EMOJI[id]}
            testID={`sticker-${id}`}
            style={({ pressed }) => [
              styles.cell,
              { width: `${100 / columns}%` },
              pressed && styles.pressed,
            ]}
          >
            <Sticker id={id} size={62} />
          </Pressable>
        ))}
      </ScrollView>
    </View>
  );
}

const styles = StyleSheet.create({
  panel: {
    borderTopWidth: 1,
    borderTopColor: colors.line,
    backgroundColor: colors.card,
  },
  scroll: {
    maxHeight: 196,
    width: "100%",
    maxWidth: MAX_WIDTH,
    alignSelf: "center",
  },
  grid: {
    flexDirection: "row",
    flexWrap: "wrap",
    paddingHorizontal: 8,
    paddingVertical: 6,
  },
  cell: {
    alignItems: "center",
    justifyContent: "center",
    paddingVertical: 6,
    borderRadius: 12,
  },
  pressed: { backgroundColor: colors.line, transform: [{ scale: 0.94 }] },
});
