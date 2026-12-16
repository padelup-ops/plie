import { test } from 'node:test';
import assert from 'node:assert/strict';
import { asksToMoveElsewhere, statedMinorAge } from '../src/safety.js';

test('someone saying they are under 18 is understood in the languages of the app', () => {
  const said = [
    ["I'm 15", 15], ['im 16 and you?', 16], ['i am 14 f', 14], ['I’m 13 years old', 13], ["i'm a 15 year old girl", 15],
    ["i'm fifteen", true], ["I'm underage", true], ['i just turned 17', 17], ['age: 16', 16],
    ["j'ai 15 ans", 15], ['jai 14 ans et toi', 14], ['J’ai quinze ans', true], ['je suis mineure', true],
    ['tengo 15 años', 15], ['tengo 16', 16], ['soy menor de edad', true], ['tenho 14 anos', 14],
    ['ich bin 15', 15], ['bin 16 w', 16], ['ho 15 anni', 15], ['мне 15', 15], ['мне 16 лет', 16],
    ['15 yaşındayım', 15], ['umur 15', 15], ['aku 16 tahun', 16], ['15歳です', 15], ['私は１６歳', 16],
    ['저는 15살', 15], ['16살이에요', 16], ['我今年15岁', 15], ['عمري 15', 15], ['عمري ١٥ سنة', 15], ['मैं 15 साल', 15], ['meri age 16', 16],
  ];
  for (const [text, age] of said) assert.equal(statedMinorAge(text), age, text);
});

test('an adult, a duration, a past age or someone else’s age is not taken for it', () => {
  const said = [
    "I'm 15 minutes away", "I'm 18", 'i am 25', "j'ai 15 ans d'expérience", "j'ai 20 ans", "j'ai 15 minutes", "j'ai 17h de cours",
    'my sister is 15 years old', 'when I was 15', 'tengo 15 años de experiencia', 'tengo 30 años', 'I have 15 cats',
    'ich bin 15 jahre älter', '妹は15歳です', "I'm 17 years older than him", '15', 'see you at 15:30', "i'm 10/10", 'мне 25',
    'tenho 15 anos de casado', "j'ai 16 ans de plus que toi", "I'm 175 cm", 'soy menor que tu', 'ho 15 anni di esperienza',
    "I'm 9 hours ahead", "i'm 8 years into this job", '',
  ];
  for (const text of said) assert.equal(statedMinorAge(text), null, text);
});

test('a bare number is an age only as the answer to “how old are you?”', () => {
  assert.equal(statedMinorAge('15', ['hey', 'how old are you?']), 15);
  assert.equal(statedMinorAge('16 f', ['age?']), 16);
  assert.equal(statedMinorAge('14 ans', ["t'as quel âge ?"]), 14);
  assert.equal(statedMinorAge('15', ['nice']), null);
  assert.equal(statedMinorAge('22', ['how old are you?']), null);
});

test('naming another app, a handle or a phone number is noticed; ordinary talk is not', () => {
  for (const text of ['add me on snap', "t'as insta ?", "mon snap c'est leo.33", 'my ig is cool', 'whatsapp?', '06 12 34 56 78', '+33612345678', 'ton numéro ?', '@leo_33', 'telegram me', 'دز سناب']) {
    assert.equal(asksToMoveElsewhere(text), true, text);
  }
  for (const text of ["ig that's fine", 'I like music', "j'ai 2 chats", 'see you in 2026', 'what a snappy answer', '1 2 3 soleil']) {
    assert.equal(asksToMoveElsewhere(text), false, text);
  }
});
