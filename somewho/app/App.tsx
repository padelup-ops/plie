import { useCallback, useEffect, useRef, useState } from 'react';
import { View } from 'react-native';
import { useFonts } from 'expo-font';
import { StatusBar } from 'expo-status-bar';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { Toast } from './src/components/Toast';
import { CardScreen } from './src/screens/CardScreen';
import { Chat } from './src/screens/Chat';
import { Home } from './src/screens/Home';
import { Onboarding } from './src/screens/Onboarding';
import { ReceivedLetter, SentLetter } from './src/letters/Letter';
import { Letters } from './src/letters/Letters';
import { useBox } from './src/letters/useBox';
import { Write } from './src/letters/Write';
import { onNotificationOpened, type Opened } from './src/notifications';
import { lang, t } from './src/i18n';
import { loadProofs, usePlusUntil } from './src/plus/proofs';
import { loadVoiceConsent } from './src/voice/consent';
import { refresh as refreshPurchases } from './src/plus/purchases';
import type { Card } from './src/card';
import { loadBoot, saveCard, saveLounge, savePlusChoices, saveRulesAccepted, saveSize, type Boot } from './src/storage';
import { colors } from './src/theme';

type Route =
  | { name: 'home' }
  | { name: 'chat' }
  | { name: 'card'; refused: boolean }
  | { name: 'letters' }
  | { name: 'write' }
  | { name: 'received'; id: string }
  | { name: 'sent'; id: string };

const HOME: Route = { name: 'home' };
const CHAT: Route = { name: 'chat' };
const LETTERS: Route = { name: 'letters' };

/** The app once the rules are accepted: the chat on one side, the mailbox on the other. */
function Main({ boot, card, setBoot }: { boot: Boot; card: Card; setBoot: (boot: Boot) => void }) {
  const plusOn = usePlusUntil() > 0;
  const mailbox = useBox(boot.device);
  const [route, setRoute] = useState<Route>(HOME);
  const [draft, setDraft] = useState(boot.draft);
  const [news, setNews] = useState<string | null>(null);
  const [opened, setOpened] = useState<Opened>(null);
  const goHome = useCallback(() => setRoute(HOME), []);
  const goLetters = useCallback(() => setRoute(LETTERS), []);
  const clearNews = useCallback(() => setNews(null), []);

  // Tapping a notification goes to what it is about: the chat, or the letter once the mailbox has it.
  // A letter never pulls anyone out of a chat: leaving the screen would end the conversation.
  const { refresh } = mailbox;
  const inChat = useRef(false);
  inChat.current = route.name === 'chat';
  useEffect(
    () =>
      onNotificationOpened((about) => {
        if (!about) return setRoute(CHAT);
        if (inChat.current) return;
        setOpened(about);
        setRoute(LETTERS);
        refresh();
      }),
    [refresh],
  );
  useEffect(() => {
    if (!opened || !mailbox.box || route.name === 'chat') return;
    if (opened.kind === 'letter' && mailbox.box.received.some((l) => l.id === opened.id)) {
      setRoute({ name: 'received', id: opened.id });
      setOpened(null);
    } else if (opened.kind === 'reply' && mailbox.box.sent.some((l) => l.id === opened.id)) {
      setRoute({ name: 'sent', id: opened.id });
      setOpened(null);
    }
  }, [opened, mailbox.box, route.name]);

  const received = route.name === 'received' ? mailbox.box?.received.find((l) => l.id === route.id) : undefined;
  const sent = route.name === 'sent' ? mailbox.box?.sent.find((l) => l.id === route.id) : undefined;
  // A letter that has left the mailbox (reported, removed, erased) sends its screen back to the list.
  const lost = (route.name === 'received' && !received) || (route.name === 'sent' && !sent);
  useEffect(() => {
    if (lost) goLetters();
  }, [lost, goLetters]);

  // What waits to be read: letters not opened yet, and replies not seen yet.
  const unread = mailbox.box
    ? mailbox.box.received.filter((l) => !l.opened).length + mailbox.box.sent.filter((l) => l.reply && !l.reply.seen).length
    : 0;

  let screen;
  if (route.name === 'chat') {
    // The choices of the paid options only count while the options are on.
    const loungeLang = plusOn && boot.plusLang ? boot.plusLang : lang;
    screen = (
      <Chat
        device={boot.device}
        card={card}
        size={boot.size}
        lounge={boot.ownLounge ? loungeLang : 'world'}
        country={plusOn ? boot.plusCountry : null}
        onHome={goHome}
        onEditCard={() => setRoute({ name: 'card', refused: true })}
      />
    );
  } else if (route.name === 'card') {
    screen = (
      <CardScreen
        card={card}
        refused={route.refused}
        onBack={goHome}
        onSave={(next) => {
          saveCard(next);
          setBoot({ ...boot, card: next });
          goHome();
        }}
      />
    );
  } else if (route.name === 'write') {
    screen = (
      <Write
        mailbox={mailbox}
        draft={draft}
        onDraft={setDraft}
        share={boot.shareLetters}
        onShare={(shareLetters) => setBoot({ ...boot, shareLetters })}
        onBack={goLetters}
        onSent={() => {
          setNews(t.letters.sentToast);
          goLetters();
        }}
      />
    );
  } else if (received) {
    screen = <ReceivedLetter key={received.id} letter={received} mailbox={mailbox} onBack={goLetters} onNews={setNews} />;
  } else if (sent) {
    screen = <SentLetter key={sent.id} letter={sent} mailbox={mailbox} onBack={goLetters} onNews={setNews} />;
  } else if (route.name === 'home') {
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
        onStart={() => setRoute(CHAT)}
        cardName={card.name}
        onCard={() => setRoute({ name: 'card', refused: false })}
        unread={unread}
        onLetters={goLetters}
      />
    );
  } else {
    screen = (
      <Letters
        mailbox={mailbox}
        onHome={goHome}
        onWrite={() => setRoute({ name: 'write' })}
        onOpenReceived={(id) => setRoute({ name: 'received', id })}
        onOpenSent={(id) => setRoute({ name: 'sent', id })}
        onErased={() => {
          setDraft('');
          setNews(t.letters.erasedToast);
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
    // The purchases kept on the phone are read before the first screen, so it opens with the right options;
    // Apple is then asked, without waiting, whether anything changed (a renewal, a purchase made elsewhere).
    Promise.all([loadBoot(), loadProofs(), loadVoiceConsent()]).then(([loaded]) => {
      setBoot(loaded);
      refreshPurchases();
    });
  }, []);

  let screen = null;
  // If the font files fail to load the app still opens, in the system typeface.
  if (boot && (fontsLoaded || fontError)) {
    screen = boot.rulesAccepted ? (
      boot.card ? (
        <Main boot={boot} card={boot.card} setBoot={setBoot} />
      ) : (
        // Nobody is shown to others without a card: it is asked for once, before the first chat.
        <CardScreen
          card={null}
          onSave={(card) => {
            saveCard(card);
            setBoot({ ...boot, card });
          }}
        />
      )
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
