import { useCallback, useEffect, useState } from 'react';
import { View } from 'react-native';
import { useFonts } from 'expo-font';
import { StatusBar } from 'expo-status-bar';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { Toast } from './src/components/Toast';
import { t } from './src/i18n';
import { onNotificationOpened, type Opened } from './src/notifications';
import { Home } from './src/screens/Home';
import { ReceivedLetter, SentLetter } from './src/screens/Letter';
import { Onboarding } from './src/screens/Onboarding';
import { Write } from './src/screens/Write';
import { loadBoot, saveRulesAccepted, type Boot } from './src/storage';
import { colors } from './src/theme';
import { useBox } from './src/useBox';

type Route = { name: 'home' } | { name: 'write' } | { name: 'received'; id: string } | { name: 'sent'; id: string };

/** The app once the rules are accepted: a mailbox, and the screens around it. */
function Mail({ boot }: { boot: Boot }) {
  const mailbox = useBox(boot.device);
  const [route, setRoute] = useState<Route>({ name: 'home' });
  const [draft, setDraft] = useState(boot.draft);
  const [news, setNews] = useState<string | null>(null);
  const [opened, setOpened] = useState<Opened>(null);
  const goHome = useCallback(() => setRoute({ name: 'home' }), []);
  const clearNews = useCallback(() => setNews(null), []);

  // Tapping a notification opens the letter it is about, once the mailbox has it.
  const { refresh } = mailbox;
  useEffect(
    () =>
      onNotificationOpened((about) => {
        setOpened(about);
        setRoute({ name: 'home' });
        refresh();
      }),
    [refresh],
  );
  useEffect(() => {
    if (!opened || !mailbox.box) return;
    if (opened.kind === 'letter' && mailbox.box.received.some((l) => l.id === opened.id)) {
      setRoute({ name: 'received', id: opened.id });
      setOpened(null);
    } else if (opened.kind === 'reply' && mailbox.box.sent.some((l) => l.id === opened.id)) {
      setRoute({ name: 'sent', id: opened.id });
      setOpened(null);
    }
  }, [opened, mailbox.box]);

  const received = route.name === 'received' ? mailbox.box?.received.find((l) => l.id === route.id) : undefined;
  const sent = route.name === 'sent' ? mailbox.box?.sent.find((l) => l.id === route.id) : undefined;
  // A letter that has left the mailbox (reported, removed, erased) sends its screen back home.
  const lost = (route.name === 'received' && !received) || (route.name === 'sent' && !sent);
  useEffect(() => {
    if (lost) goHome();
  }, [lost, goHome]);

  let screen;
  if (route.name === 'write') {
    screen = (
      <Write
        mailbox={mailbox}
        draft={draft}
        onDraft={setDraft}
        onBack={goHome}
        onSent={() => {
          setNews(t.sentToast);
          goHome();
        }}
      />
    );
  } else if (received) {
    screen = <ReceivedLetter key={received.id} letter={received} mailbox={mailbox} onBack={goHome} onNews={setNews} />;
  } else if (sent) {
    screen = <SentLetter key={sent.id} letter={sent} mailbox={mailbox} onBack={goHome} onNews={setNews} />;
  } else {
    screen = (
      <Home
        mailbox={mailbox}
        onWrite={() => setRoute({ name: 'write' })}
        onOpenReceived={(id) => setRoute({ name: 'received', id })}
        onOpenSent={(id) => setRoute({ name: 'sent', id })}
        onErased={() => {
          setDraft('');
          setNews(t.erasedToast);
        }}
      />
    );
  }
  return (
    <>
      {screen}
      <Toast message={news} onDone={clearNews} />
    </>
  );
}

export default function App() {
  const [fontsLoaded, fontError] = useFonts({
    'Satoshi-Medium': require('./assets/fonts/Satoshi-Medium.ttf'),
    'Satoshi-Bold': require('./assets/fonts/Satoshi-Bold.ttf'),
  });
  const [boot, setBoot] = useState<Boot | null>(null);

  useEffect(() => {
    loadBoot().then(setBoot);
  }, []);

  let screen = null;
  // If the font files fail to load the app still opens, in the system typeface.
  if (boot && (fontsLoaded || fontError)) {
    screen = boot.rulesAccepted ? (
      <Mail boot={boot} />
    ) : (
      <Onboarding
        onAccept={() => {
          saveRulesAccepted();
          setBoot({ ...boot, rulesAccepted: true });
        }}
      />
    );
  }

  return (
    <SafeAreaProvider>
      <View style={{ flex: 1, backgroundColor: colors.bg }}>{screen}</View>
      <StatusBar style="dark" />
    </SafeAreaProvider>
  );
}
