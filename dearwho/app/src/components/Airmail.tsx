import { useState } from 'react';
import { View, type StyleProp, type ViewStyle } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { colors } from '../theme';

/** The slanted red and blue dashes that run along the edge of an airmail envelope. */
export function Airmail({ height = 7, style }: { height?: number; style?: StyleProp<ViewStyle> }) {
  const [width, setWidth] = useState(0);
  const dash = height * 1.5;
  const step = dash * 2;
  let red = '';
  let blue = '';
  for (let x = -height, i = 0; x < width; x += step, i += 1) {
    const shape = `M${x} ${height}L${x + height} 0h${dash}L${x + dash} ${height}Z`;
    if (i % 2 === 0) red += shape;
    else blue += shape;
  }
  return (
    <View style={[{ height, overflow: 'hidden' }, style]} onLayout={(e) => setWidth(Math.ceil(e.nativeEvent.layout.width))}>
      {width > 0 && (
        <Svg width={width} height={height}>
          <Path d={red} fill={colors.airRed} />
          <Path d={blue} fill={colors.airBlue} />
        </Svg>
      )}
    </View>
  );
}
