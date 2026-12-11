import { useCallback, useEffect, useState } from 'react';
import { View } from 'react-native';
import { useFonts } from 'expo-font';
import { StatusBar } from 'expo-status-bar';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { Chat } from './src/screens/Chat';
import { Home } from './src/screens/Home';
import { Onboarding } from './src/screens/Onboarding';
import { onNotificationOpened } from './src/notifications';
import { lang } from './src/i18n';
import { loadBoot, saveLounge, saveRulesAccepted, saveSize, type Boot } from './src/storage';
import { colors } from './src/theme';

type Route = 'home' | 'chat';

export default function App() {
  const [fontsLoaded, fontError] = useFonts({
    'Satoshi-Medium': require('./assets/fonts/Satoshi-Medium.ttf'),
    'Satoshi-Bold': require('./assets/fonts/Satoshi-Bold.ttf'),
  });
  const [boot, setBoot] = useState<Boot | null>(null);
  const [route, setRoute] = useState<Route>('home');

  useEffect(() => {
    loadBoot().then(setBoot);
  }, []);

  const goHome = useCallback(() => setRoute('home'), []);

  // Tapping a notification goes straight back to the chat it is about.
  useEffect(() => onNotificationOpened(() => setRoute('chat')), []);

  let screen = null;
  // If the font files fail to load the app still opens, in the system typeface.
  if (boot && (fontsLoaded || fontError)) {
    if (!boot.rulesAccepted) {
      screen = (
        <Onboarding
          onAccept={() => {
            saveRulesAccepted();
            setBoot({ ...boot, rulesAccepted: true });
          }}
        />
      );
    } else if (route === 'chat') {
      screen = <Chat device={boot.device} size={boot.size} lounge={boot.ownLounge ? lang : 'world'} onHome={goHome} />;
    } else {
      screen = (
        <Home
          size={boot.size}
          ownLounge={boot.ownLounge}
          onLoungeChange={(ownLounge) => {
            saveLounge(ownLounge);
            setBoot({ ...boot, ownLounge });
          }}
          onSizeChange={(size) => {
            saveSize(size);
            setBoot({ ...boot, size });
          }}
          onStart={() => setRoute('chat')}
        />
      );
    }
  }

  return (
    <SafeAreaProvider>
      <View style={{ flex: 1, backgroundColor: colors.bg }}>{screen}</View>
      <StatusBar style="dark" />
    </SafeAreaProvider>
  );
}
