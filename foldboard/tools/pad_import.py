#!/usr/bin/env python3
"""Le pavé de Foldpad dans Foldboard : reprend l'extension Safari de Foldpad (foldpad/web/dist/safari-extension, sur
la branche de Foldpad) et l'adapte pour Foldboard, dans foldboard/Pad/web.

    python3 foldboard/tools/pad_import.py /chemin/vers/foldpad/web/dist/safari-extension

Ce qui change par rapport à Foldpad :
- le nom dans la liste des extensions de Safari (« Foldpad for Foldboard ») ;
- Pro : c'est Foldboard Pro (acheté dans l'app Foldboard, foldboard://pro), pas Foldpad Pro ;
- si l'extension de l'app Foldpad est aussi active sur la page, celle de Foldboard se retire (un seul pavé).
Chaque remplacement doit trouver son texte : sinon le script s'arrête (Foldpad a changé, il faut le relire).
"""
import json, os, re, shutil, sys

src = sys.argv[1] if len(sys.argv) > 1 else sys.exit(__doc__)
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Pad", "web")
out = os.path.normpath(out)
if os.path.isdir(out): shutil.rmtree(out)
shutil.copytree(src, out)

def edit(name, fn):
    p = os.path.join(out, name)
    s = open(p, encoding="utf-8").read()
    t = fn(s)
    open(p, "w", encoding="utf-8").write(t)

def once(s, old, new, count=1):
    n = s.count(old)
    if n != count: sys.exit(f"ÉCHEC : « {old[:60]} » trouvé {n} fois (attendu {count})")
    return s.replace(old, new)

# manifest.json
p = os.path.join(out, "manifest.json")
m = json.load(open(p, encoding="utf-8"))
m["name"] = "Foldpad for Foldboard"
m["description"] = "The trackpad of Foldboard: the lower half of a half-folded phone moves a cursor on any web page."
json.dump(m, open(p, "w", encoding="utf-8"), indent=2, ensure_ascii=False)

# background.js : l'app qui répond est Foldboard.
edit("background.js", lambda s: once(s, "sendNativeMessage('com.padelup.foldpad'", "sendNativeMessage('com.padelup.foldboard'", 2))

# popup : Pro s'achète dans Foldboard.
def popup(s):
    s = once(s, "const url = 'foldpad://pro';", "const url = 'foldboard://pro';")
    def line(mo):
        return mo.group(1) + mo.group(2).replace("Foldpad", "Foldboard") + mo.group(3)
    s, n = re.subn(r"((?:proLine|proBuy|proThanks): ')((?:[^'\\]|\\.)*)(')", line, s)
    if n < 33: sys.exit(f"ÉCHEC : textes Pro du popup, {n} trouvés")
    return s
edit("popup.js", popup)
edit("popup.html", lambda s: once(s, "Foldpad Pro", "Foldboard Pro", s.count("Foldpad Pro")) if "Foldpad Pro" in s else sys.exit("ÉCHEC popup.html"))

# foldpad.js : Foldboard Pro, la marque sur le pavé, et le retrait devant l'extension de Foldpad.
def pad(s):
    if "Foldpad Pro" not in s: sys.exit("ÉCHEC foldpad.js : Foldpad Pro")
    s = s.replace("Foldpad Pro", "Foldboard Pro")
    s = once(s, "state.host = document.createElement('foldpad-host');",
             "state.host = document.createElement('foldpad-host');\n    state.host.setAttribute('data-app', 'foldboard');")
    s = once(s, "  function enable(auto = false, restore = false) {",
             "  function enable(auto = false, restore = false) {\n    if (state.aside) return; // Foldboard: the Foldpad app's own pad is on this page")
    s = once(s, "      addressFor: (text) => addressFor(text),\n    };\n",
             """      addressFor: (text) => addressFor(text),
    };

    // Foldboard: the Foldpad app has its own extension, with the same pad. When both are on for a page, this one
    // steps aside: one pad, one cursor. The other pad's element has no data-app="foldboard".
    const otherPad = () => [...document.documentElement.children].some(el =>
      el !== state.host && el.localName === 'foldpad-host' && el.getAttribute('data-app') !== 'foldboard');
    const stepAside = () => {
      if (state.aside || !otherPad()) return;
      try { if (state.enabled) disable(false); } catch {}
      state.aside = true;
      state.host.style.display = 'none';
    };
    stepAside();
    try { new MutationObserver(stepAside).observe(document.documentElement, { childList: true }); } catch {}
""")
    return s
edit("foldpad.js", pad)
print("ok", out, sorted(os.listdir(out)))
