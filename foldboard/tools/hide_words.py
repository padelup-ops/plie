"""Écrit Shared/words-hide-en.txt : les mots de words-en.txt (sous-titres de films) que la barre ne doit pas proposer.

Le juge : le dictionnaire anglais SCOWL (paquets Debian wamerican et wbritish, taille 50). Un mot absent en minuscules
(noms, sigles, mots d'autres langues, erreurs de lecture des sous-titres) n'est plus proposé, sauf les mots du
langage parlé (ok, gonna, nah…), les « -in' » (goin, nothin) et les jours, mois, fêtes et nationalités. S'y ajoutent
les mots du dictionnaire relevés par Brett (sigles, chiffres romains, archaïsmes). Les mots restent connus : ils ne sont
jamais « corrigés », ils ne sont simplement plus proposés.

Utilisation : python3 foldboard/tools/hide_words.py   (après apt-get install wamerican wbritish)
"""
import os, re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

def load(name):
    with open('/usr/share/dict/' + name, encoding='utf-8', errors='replace') as f:
        return {l.strip() for l in f if l.strip()}

dic = load('american-english') | load('british-english')
lower = {w.replace('’', "'") for w in dic if w == w.lower()}

SPOKEN = set("""ok okay hmm hm mm mmm uh um huh ooh ohh oh aah ahh ah aw aww eh heh hey hi ya yeah yep yup nope nah yay whoa
wow whoo woo oops ouch ugh yikes bro dude gonna wanna gotta gimme lemme dunno kinda sorta outta cos cuz lol omg btw idk tbh
imo fyi asap thx pls plz bday lmao haha hahaha hehe yo ma pa mom mum dad mommy daddy grandma grandpa tv dr mr mrs ms st
ain didn doesn isn wasn wouldn couldn aren shouldn weren hasn hadn mustn needn won don can im ive id ill youre youve youll
youd hes shes its were weve well wed theyre theyve theyll theyd thats whats wheres whos hows lets dont cant wont didnt
doesnt isnt wasnt wouldnt couldnt shouldnt arent werent hasnt havent hadnt mustnt aint ya'll y'all selfie emoji online email
emails app apps website internet wifi""".split())

ALLOWED_PROPER = set("""monday tuesday wednesday thursday friday saturday sunday mondays tuesdays wednesdays thursdays fridays
saturdays sundays january february march april may june july august september october november december christmas easter
halloween thanksgiving english french spanish german italian chinese japanese korean russian american british canadian
mexican european african asian australian indian irish scottish dutch swedish portuguese brazilian greek turkish arabic
christian christians jewish muslim catholic americans god jesus internet""".split())

# Dans le dictionnaire, mais pas des mots qu'on propose en écrivant (liste de Brett, 7/12).
EXTRA = set("""rte tbs yrs ifs xterm xterms pwn pwned pct ftp gnu hrs lbs bpm rpm tog nth tiff diff wen tom john meg poi trig
khan jasper optima thither wouldst didst hast thou thee thy thine shalt hath doth wilt ere qwerty rms ppm ppd ssh kph ltd lbw cts
cwm coz vas roc vhf val quo bps mfd mgr cir cero gar pya donee sayyid sjambok kvass zloty zlotys bwana xu jo ki kris tit""".split())

ROMAN = re.compile(r'^m{0,3}(cm|cd|d?c{0,3})(xc|xl|l?x{0,3})(ix|iv|v?i{0,3})$')
ROMAN_WORDS = {"mix", "dim", "mid", "did", "lid", "mild", "civic", "vivid", "livid", "dill", "mill", "ill", "id", "mi", "di", "li", "mic"}

def hide(w):
    l = w.lower().replace('’', "'")
    if not l or '-' in l or not l.isalpha() and "'" not in l:
        return False                       # tirets, chiffres : déjà refusés par le clavier
    if l in EXTRA:
        return True
    if len(l) >= 2 and ROMAN.match(l) and l not in ROMAN_WORDS:
        return True
    if l in lower or l in SPOKEN or l in ALLOWED_PROPER:
        return False
    if l.endswith('in') and (l + 'g') in lower:
        return False                       # goin, nothin, somethin
    if l.endswith('s') and l[:-1] in lower:
        return False                       # pluriels absents du dictionnaire
    return True

with open(os.path.join(ROOT, 'Shared', 'words-en.txt'), encoding='utf-8') as f:
    words = [w for w in f.read().split('\n') if w]
out = sorted({w.lower() for w in words if hide(w)})
with open(os.path.join(ROOT, 'Shared', 'words-hide-en.txt'), 'w', encoding='utf-8') as f:
    f.write('\n'.join(out) + '\n')
print(f'{len(out)} mots cachés sur {len(words)}')
