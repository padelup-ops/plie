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
import { loadProofs, usePlusUntil } from './src/plus/proofs';
import { refresh as refreshPurchases } from './src/plus/purchases';
import { loadBoot, saveLounge, savePlusChoices, saveRulesAccepted, saveSize, type Boot } from './src/storage';
import { colors } from './src/theme';

type Route = 'home' | 'chat';

export default function App() {
  const [fontsLoaded, fontError] = useFonts({
    'Satoshi-Medium': require('./assets/fonts/Satoshi-Medium.ttf'),
    'Satoshi-Bold': require('./assets/fonts/Satoshi-Bold.ttf'),
  });
  const [boot, setBoot] = useState<Boot | null>(null);
  const [route, setRoute] = useState<Route>('home');

  const plusOn = usePlusUntil() > 0;

  useEffect(() => {
    // The purchases kept on the phone are read before the first screen, so it opens with the right options;
    // Apple is then asked, without waiting, whether anything changed (a renewal, a purchase made elsewhere).
    Promise.all([loadBoot(), loadProofs()]).then(([loaded]) => {
      setBoot(loaded);
      refreshPurchases();
    });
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
      // The choices of the paid options only count while the options are on.
      const loungeLang = plusOn && boot.plusLang ? boot.plusLang : lang;
      screen = (
        <Chat
          device={boot.device}
          size={boot.size}
          lounge={boot.ownLounge ? loungeLang : 'world'}
          country={plusOn ? boot.plusCountry : null}
          onHome={goHome}
        />
      );
    } else {
      screen = (
        <Home
          size={boot.size}
          ownLounge={boot.ownLounge}
          onLoungeChange={(ownLounge) => {
            saveLounge(ownLounge);
            setBoot({ ...boot, ownLounge });
          }}
          plusLang={boot.plusLang}
          plusCountry={boot.plusCountry}
          onPlusChange={(plusLang, plusCountry) => {
            savePlusChoices(plusLang, plusCountry);
            // Picking a language means wanting its lounge.
            const ownLounge = boot.ownLounge || plusLang !== boot.plusLang;
            if (ownLounge !== boot.ownLounge) saveLounge(ownLounge);
            setBoot({ ...boot, plusLang, plusCountry, ownLounge });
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
