/**
 * Child safety: what people write that the server acts on by itself.
 *
 *  - `statedMinorAge` : someone says they are under 18 ("j'ai 15 ans", "I'm 16", "tengo 14 años"…).
 *    The app is for adults only: the chat is cut and the device is kept out (see index.js).
 *  - `asksToMoveElsewhere` : someone names another app or gives a phone number. The message goes
 *    through, and the people who receive it are shown a safety reminder once.
 *
 * Both look at what one message says in the first person. They miss what is said in a roundabout
 * way: reports and the moderator remain the main protection.
 */

const DIGITS = [
  [/[٠-٩]/g, 0x0660],
  [/[۰-۹]/g, 0x06f0],
  [/[०-९]/g, 0x0966],
];

/** Lowercase, full-width and regional digits turned into 0-9, curly apostrophes straightened. */
export function plain(text) {
  let out = String(text).normalize('NFKC').toLowerCase().replace(/[’‘`´]/g, "'");
  for (const [re, zero] of DIGITS) out = out.replace(re, (d) => String(d.charCodeAt(0) - zero));
  return out.replace(/\s+/g, ' ').trim();
}

/** An age from 7 to 17, written in digits and not part of a longer number. */
const AGE = '(?<![\\d.,:/])(1[0-7]|[7-9])(?![\\d:/]|[.,]\\d)';
/** What may follow a bare "I'm 15" for it to be an age and not "15 minutes away". */
const END = "(?=\\s*(?:$|[.,!?;)…]|\\p{Extended_Pictographic}))";
const B = '(?<![\\p{L}\\d])'; // start of a word, in any alphabet
const E = '(?![\\p{L}\\d])'; // end of a word

const WORDS = {
  en: 'seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen',
  fr: 'sept|huit|neuf|dix|onze|douze|treize|quatorze|quinze|seize|dix[- ]sept',
  es: 'siete|ocho|nueve|diez|once|doce|trece|catorce|quince|diecis[eé]is|diecisiete',
  pt: 'sete|oito|nove|dez|onze|doze|treze|catorze|quatorze|quinze|dezesseis|dezasseis|dezessete|dezassete',
  de: 'sieben|acht|neun|zehn|elf|zw[oö]lf|dreizehn|vierzehn|f[uü]nfzehn|sechzehn|siebzehn',
  it: 'sette|otto|nove|dieci|undici|dodici|tredici|quattordici|quindici|sedici|diciassette',
};

const re = (source) => new RegExp(source, 'u');

/** First-person statements of an age under 18. Each has one capture: the age in digits, when it has one. */
const AGE_PATTERNS = [
  // English
  re(`${B}(?:i'?m|i am|am)\\s+(?:only\\s+|just\\s+|like\\s+|actually\\s+)?${AGE}(?:${END}|\\s*(?:yo|y\\/o|y\\.o\\.?|yrs?|[mf])${E}|\\s*years?${E}(?!\\s*(?:older|younger|into|in|late|away|ahead|behind|of|sober|clean|married)${E})|\\s+(?:and|but|lol|btw|so|turning|male|female|girl|boy|guy)${E})`),
  re(`${B}(?:i'?m|i am)\\s+an?\\s+${AGE}[\\s-]*(?:yo|y\\/o|yr|years?)[\\s-]*(?:old)?${E}`),
  re(`${B}(?:my age is|i just turned|i turned|i'm turning|age\\s*[:=])\\s*${AGE}${E}`),
  re(`${B}(?:i'?m|i am)\\s+(?:only\\s+|just\\s+)?(?:${WORDS.en})${E}(?!\\s*(?:min|minutes?|hours?|days?|weeks?|months?|miles?|km)${E})`),
  re(`${B}(?:i'?m|i am)\\s+(?:a\\s+minor|underage|under\\s*age|under\\s+18)${E}`),
  // French
  re(`${B}(?:j'?ai|jai|g|moi j'?ai|moi)\\s+(?:que\\s+|seulement\\s+)?${AGE}\\s*(?:ans?|piges|balais)${E}(?!\\s*(?:d'|de\\s))`),
  re(`${B}j'?ai\\s+(?:que\\s+)?(?:${WORDS.fr})\\s+ans${E}(?!\\s*(?:d'|de\\s))`),
  re(`${B}je suis\\s+(?:encore\\s+)?mineure?${E}`),
  // Spanish
  re(`${B}tengo\\s+(?:solo\\s+|s[oó]lo\\s+)?${AGE}(?:\\s*(?:a[nñ]os|a[nñ]itos)${E}(?!\\s*(?:de|en|trabajando)${E})|${END})`),
  re(`${B}tengo\\s+(?:${WORDS.es})\\s+a[nñ]os${E}(?!\\s*(?:de|en|trabajando)${E})`),
  re(`${B}soy\\s+menor(?:\\s+de\\s+edad)?${E}(?!\\s+que)`),
  // Portuguese
  re(`${B}tenho\\s+(?:s[oó]\\s+)?${AGE}(?:\\s*(?:anos|aninhos)${E}(?!\\s*(?:de|em|na|no)${E})|${END})`),
  re(`${B}tenho\\s+(?:${WORDS.pt})\\s+anos${E}(?!\\s*(?:de|em|na|no)${E})`),
  re(`${B}sou\\s+menor(?:\\s+de\\s+idade)?${E}(?!\\s+que)`),
  // German
  re(`${B}(?:ich bin|bin)\\s+(?:erst\\s+)?${AGE}(?:${END}|\\s*(?:jahre?|j|[mw])${E}(?!\\s*(?:[aä]lter|j[uü]nger|dabei|hier|verheiratet)${E})|\\s+(?:und|aber)${E})`),
  re(`${B}ich bin\\s+(?:erst\\s+)?(?:${WORDS.de})${E}(?:${END}|\\s+jahre)`),
  re(`${B}ich bin\\s+minderj[aä]hrig${E}`),
  // Italian
  re(`${B}ho\\s+(?:solo\\s+)?${AGE}\\s*anni${E}(?!\\s*(?:di|in)${E})`),
  re(`${B}ho\\s+(?:${WORDS.it})\\s+anni${E}(?!\\s*(?:di|in)${E})`),
  re(`${B}sono\\s+minorenne${E}`),
  // Russian
  re(`${B}мне\\s+(?:только\\s+|всего\\s+)?${AGE}(?:${END}|\\s*(?:лет|год|года)${E})`),
  // Turkish
  re(`${AGE}\\s*ya[sş][ıi]nday[ıi]m`),
  // Indonesian
  re(`${B}(?:umur|usia)(?:ku)?\\s*(?:saya|aku|gw|gue)?\\s*${AGE}${E}`),
  re(`${B}(?:aku|saya|gw|gue)\\s+(?:baru\\s+|masih\\s+)?${AGE}\\s*(?:tahun|thn|th)${E}`),
  // Japanese, Korean, Chinese: about oneself unless someone else is named just before
  re(`(?<!(?:妹|弟|姉|兄|娘|息子|子供|子ども|子|彼|彼女|犬|猫|友達)(?:は|が|も|、)?\\s*)${AGE}\\s*(?:歳|才|さい)(?:です|だ|だよ|なんだ|[。.!！、\\s]|$)`),
  re(`(?:저는|나는|전|난|저|나)\\s*${AGE}\\s*살`),
  re(`${AGE}\\s*살\\s*(?:이에요|이야|입니다|임|인데)`),
  re(`我(?:今年|才|只有|今年才)?\\s*${AGE}\\s*岁`),
  // Arabic, Hindi
  re(`(?:عمري|انا عمري|أنا عمري|عندي)\\s*${AGE}(?:\\s*(?:سنة|سنه|عام))?${E}`),
  re(`(?:मैं|मेरी उम्र|मेरी आयु)\\s*${AGE}\\s*(?:साल|वर्ष)?`),
  re(`${B}(?:main|mai|mera age|meri age|meri umar|meri umr)\\s+${AGE}\\s*(?:saa?l|ki|ka|hu|hoon)?${E}`),
];

/** Someone asking the other's age: after it, a bare "15" is an answer. */
const AGE_QUESTION = re(
  `${B}(?:age|asl|a\\/s\\/l|how old|quel [aâ]ge|t'?as quel [aâ]ge|ton [aâ]ge|edad|cu[aá]ntos a[nñ]os|idade|quantos anos|wie alt|alter|et[aà]|quanti anni|umur|usia|berapa tahun|ka[cç] ya[sş])${E}|сколько (?:тебе )?лет|возраст|何歳|なんさい|いくつ|몇\\s*살|나이|多大|几岁|كم عمرك|عمرك|उम्र|umar`,
);
const BARE_AGE = re(`^${AGE}\\s*(?:[mf]|ans?|yo|y\\/o|a[nñ]os|anos|anni|jahre|лет|tahun|歳|살|岁)?\\s*[.!]*$`);

/**
 * The age someone says they are, when it is under 18; null otherwise. `before` holds the last
 * messages the others sent in the same chat: a bare number only counts as an answer to "how old are you?".
 * @returns {number | true | null} the age, true when they say they are a minor without a number
 */
export function statedMinorAge(text, before = []) {
  const said = plain(text);
  if (!said || said.length > 400) return null;
  for (const pattern of AGE_PATTERNS) {
    const found = pattern.exec(said);
    if (found) return found[1] ? Number(found[1]) : true;
  }
  const bare = BARE_AGE.exec(said);
  if (bare && before.some((line) => AGE_QUESTION.test(plain(line)))) return Number(bare[1]);
  return null;
}

const ELSEWHERE = re(
  `${B}(?:snap|snapchat|insta|instagram|telegram|whats?app|wh?atsap|discord|kik|tik\\s?tok|messenger|facebook|skype|wechat|kakao(?:talk)?|viber|onlyfans|facetime)${E}` +
    `|${B}(?:my|your|ur|ton|ta|tes|mon|ma|mes|tu|mi|tuo|mio|dein|deine|mein|meine|seu|meu|add|ajoute|agrega)\\s+(?:ig|tg|wa|fb|sc|wsp|num|number|numero|num[eé]ro|n[uú]mero|phone|tel|t[eé]l[eé]phone|tel[eé]fono|telefone|handy|nummer|cell)${E}` +
    `|${B}(?:phone number|num[eé]ro de t[eé]l[eé]phone|n[uú]mero de tel[eé]fono|handynummer|номер телефона|телеграм|ватсап|инста|電話番号|전화번호|رقمك|رقم هاتف|واتساب|سناب|انستا)` +
    `|(?<![\\p{L}\\d@])@[a-z0-9_.]{3,}`,
);
/** Eight digits or more, however they are spaced: a phone number. */
const PHONE = /(?<!\d)\+?\d(?:[\s().-]?\d){7,}(?!\d)/;

/** True when the message names another app, a handle or a phone number: a wish to go on elsewhere. */
export function asksToMoveElsewhere(text) {
  const said = plain(text);
  return ELSEWHERE.test(said) || PHONE.test(said);
}
