import { Text, type TextProps } from 'react-native';
import { colors, fonts } from '../theme';

/** Text in the app's typeface. `bold` switches to the bold cut. */
export function Txt({ bold, style, ...rest }: TextProps & { bold?: boolean }) {
  return (
    <Text
      {...rest}
      style={[{ fontFamily: bold ? fonts.bold : fonts.medium, color: colors.ink }, style]}
    />
  );
}
