import type { ReactNode } from 'react';
import { StyleSheet, View, type StyleProp, type ViewStyle } from 'react-native';
import { colors } from '../theme';
import { Airmail } from './Airmail';

type Props = { children: ReactNode; style?: StyleProp<ViewStyle>; /** Draw the airmail dashes along the top. */ airmail?: boolean; testID?: string };

/** A sheet of letter paper: an inked outline standing on a hard shadow. */
export function Paper({ children, style, airmail = true, testID }: Props) {
  return (
    <View style={[styles.wrap, style]} testID={testID}>
      <View style={styles.shadow} />
      <View style={styles.sheet}>
        {airmail && <Airmail />}
        <View style={styles.inner}>{children}</View>
      </View>
    </View>
  );
}

const DEPTH = 4;
const styles = StyleSheet.create({
  wrap: { paddingRight: DEPTH, paddingBottom: DEPTH },
  shadow: { position: 'absolute', top: DEPTH, left: DEPTH, right: 0, bottom: 0, borderRadius: 14, backgroundColor: colors.ink },
  sheet: { borderWidth: 2, borderColor: colors.ink, borderRadius: 14, backgroundColor: colors.card, overflow: 'hidden' },
  inner: { paddingHorizontal: 18, paddingTop: 16, paddingBottom: 18 },
});
