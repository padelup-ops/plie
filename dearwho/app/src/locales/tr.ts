import { APP_NAME } from '../brand';
import type { Strings } from './fr';

export const tr: Strings = {
  welcomeTitle: 'Bir yabancıya\nyaz.',
  welcomeText: 'Bir mektup, dünyanın bir yerinde tek bir kişi, tek bir cevap. İsim yok, hesap yok.',
  welcomeCta: 'Başla',

  rulesTitle: 'Yazmadan önce',
  rules: [
    `${APP_NAME} yalnızca 18 yaş ve üzeri içindir.`,
    'Taciz, nefret söylemi, cinsel içerik, spam ve dolandırıcılık yasaktır.',
    'Bağlantı, adres, numara veya kullanıcı adı yok: mektup, başka bir yerde buluşmanın yolu değildir.',
    'Aldığın her mektubu veya cevabı şikâyet edebilirsin. Birden fazla şikâyet erişimin askıya alınmasına yol açar.',
    'Mektubunu yalnızca tek bir kişi okur; o da sadece ülkeni görür.',
  ],
  accept: '18 yaşında veya daha büyüğüm ve bu kuralları kabul ediyorum',
  continue: 'Devam',
  readMore: 'Ayrıntıları oku',

  tagline: 'Bir yabancıya yaz.',
  pitch: 'Mektubun dünyanın bir yerindeki tek bir kişiye gider. Karşılığında, yazılan bir sonraki mektup sana gelir.',
  write: 'Mektup yaz',
  onItsWay: 'Sana bir mektup yolda',
  onItsWayMany: (n: number) => `Sana ${n} mektup yolda`,
  onItsWayHint: 'Başka biri yazar yazmaz ulaşır. Uygulamadan çıkabilirsin.',
  delivered: (n: string) => `Dünya çapında ${n} mektup teslim edildi`,
  tabReceived: 'Gelen',
  tabSent: 'Giden',
  emptyReceived: 'Bir mektup yaz: bundan sonra gelen ilk mektup senin olacak.',
  emptySent: 'Henüz hiçbir şey göndermedin.',
  isNew: 'Yeni',
  fromTeam: `${APP_NAME} ekibi`,
  unknownPlace: '🏳️ Bir yerlerde',
  stateWaiting: 'Yolda',
  stateDelivered: 'Ulaştı',
  stateOpened: 'Okundu',
  stateReplied: 'Cevap',

  writeTitle: 'Mektubun',
  placeholder: 'Gerçek bir şey anlat: günün, bir anı, bir soru…',
  writeHint: 'Onu tek bir kişi okuyacak. Yalnızca ülkeni görecek.',
  idea: 'Fikir lazım mı?',
  ideas: [
    'Bu hafta gördüğün güzel bir şey neydi?',
    '15 yaşındaki kendine ne tavsiye verirdin?',
    'Kendini evinde hissettiğin yeri anlat.',
    'Bugüne kadar kimseye söylemediğin şey ne?',
    'Bugün seni gülümseten küçük şey neydi?',
  ],
  send: 'Gönder',
  charsLeft: (n: number) => `${n} karakter daha`,
  cancel: 'İptal',
  sentToast: 'Mektubun yolda.',

  back: 'Geri',
  receivedTitle: 'Gelen mektup',
  sentTitle: 'Mektubun',
  replyPlaceholder: 'Cevabın…',
  replyHint: 'Yalnızca bir kez cevap yazabilirsin. Sonrasında mektup kapanır.',
  sendReply: 'Cevapla',
  yourReply: 'Cevabın',
  theirReply: 'Cevap',
  waitingHint: 'Mektubun okurunu bekliyor. Biri yazar yazmaz ona ulaşacak.',
  deliveredHint: 'Mektubun ulaştı. Henüz açılmadı.',
  openedHint: 'Mektubun okundu. Şimdilik cevap yok.',
  report: 'Şikâyet et',
  remove: 'Posta kutumdan kaldır',
  withdraw: 'Mektubumu geri al',
  confirm: 'Emin misin?',

  reportTitle: 'Bu mektubu şikâyet et',
  reportTitleReply: 'Bu cevabı şikâyet et',
  reportText: 'Posta kutundan kaybolur ve bir daha asla mektuplaşmazsınız. Yazılanlar moderasyona iletilir.',
  reasons: {
    harassment: 'Taciz veya nefret söylemi',
    sexual: 'Cinsel içerik',
    spam: 'Spam, dolandırıcılık veya iletişim bilgisi',
    minor: 'Reşit olmayan kişi veya tehlike',
    distress: 'Bu kişi tehlikede gibi görünüyor',
    other: 'Diğer',
  },
  reportConfirm: 'Şikâyet et',
  reportedToast: 'Şikâyet gönderildi. Teşekkürler.',
  reportedLetterToast: 'Şikâyet gönderildi. Başka bir mektup yolda.',
  removedToast: 'Posta kutundan kaldırıldı.',

  errors: {
    short: (n: number) => `Bir mektup en az ${n} karakter olmalı.`,
    long: 'Bu metin çok uzun.',
    link: 'Bağlantılara izin verilmiyor.',
    contact: 'İletişim bilgisi veya başka uygulama adı yok: mektup, başka bir yerde buluşmanın yolu değildir.',
    term: 'Bu metin kuralları ihlal ediyor. Lütfen başka şekilde ifade et.',
    rate: 'Bugün çok yazdın. Yarın yine gel.',
    waiting: 'Önceki mektupların hâlâ bir okur bekliyor.',
    banned: (when: string) => `Şikâyetler nedeniyle erişimin ${when} tarihine kadar askıya alındı.`,
    gone: 'Bu mektup artık mevcut değil.',
    replied: 'Bu mektuba zaten cevap verdin.',
    offline: 'Sunucuya bağlanılamadı.',
  },
  retry: 'Tekrar dene',

  careTitle: 'Yalnız değilsin',
  careText:
    'Mektubun gönderilmedi: bir yabancı sana nasıl cevap vereceğini bilemeyebilir. Eğitimli kişiler seni şu anda, ücretsiz ve yargılamadan dinleyebilir.',
  careCta: 'Yardım hattı bul',
  careEmergency: 'Acil bir durumda bulunduğun yerin acil yardım numarasını ara.',
  careBack: 'Mektubuma dön',

  menuRules: 'Kurallar ve gizlilik',
  menuHelp: 'Yardım ve iletişim',
  menuErase: 'Mektuplarımı sil',
  eraseText:
    'Yazdığın tüm mektuplar ve cevaplar hem senin posta kutundan hem de onları alan kişilerin posta kutularından silinir. Bu işlem geri alınamaz.',
  eraseConfirm: 'Hepsini sil',
  erasedToast: 'Mektupların silindi.',
  close: 'Kapat',

  welcomeLetter: `Hoş geldin.

Burada insanlar birbirini tanımadan mektuplaşır. Bir mektup yaz: dünyanın bir yerindeki tek bir kişiye teslim edilecek. Karşılığında, başka birinin yazdığı bir sonraki mektup sana gelecek.

Bir mektup, bir cevap, fazlası yok. Ülken dışında seninle ilgili hiçbir şeyi kimse göremez.

Sana nasıl yazılmasını istiyorsan öyle yaz.`,
};
