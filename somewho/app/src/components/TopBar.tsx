import { Pressable, StyleSheet, View } from 'react-native';
import { colors, MAX_WIDTH } from '../theme';
import { Txt } from './Txt';

type Props = {
  back: string;
  onBack: () => void;
  title: string;
  /** An optional action on the right (reporting, for instance). */
  action?: { label: string; onPress: () => void; testID?: string };
};

/** The bar at the top of a screen one comes back from. */
export function TopBar({ back, onBack, title, action }: Props) {
  return (
    <View style={styles.bar}>
      <View style={styles.inner}>
        <Pressable onPress={onBack} hitSlop={10} accessibilityRole="button" testID="back" style={styles.side}>
          <Txt bold style={styles.link}>
            ‹ {back}
          </Txt>
        </Pressable>
        <Txt bold numberOfLines={1} style={styles.title}>
          {title}
        </Txt>
        <View style={[styles.side, styles.right]}>
          {action && (
            <Pressable onPress={action.onPress} hitSlop={10} accessibilityRole="button" testID={action.testID}>
              <Txt bold style={[styles.link, { color: colors.danger, textAlign: 'right' }]}>
                {action.label}
              </Txt>
            </Pressable>
          )}
        </View>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  bar: { borderBottomWidth: 1, borderBottomColor: colors.line, paddingHorizontal: 18 },
  inner: { width: '100%', maxWidth: MAX_WIDTH, alignSelf: 'center', height: 50, flexDirection: 'row', alignItems: 'center' },
  side: { flex: 1 },
  right: { alignItems: 'flex-end' },
  title: { fontSize: 14.5, letterSpacing: -0.1 },
  link: { fontSize: 13.5, textAlign: 'left' },
});
