"""FOLDNAVY : ouvre la bêta externe sur TestFlight, pour un petit nombre de testeurs choisis.

Dans l'ordre : retrouve le build (RELEASE_BUILD, sinon le plus récent prêt chez Apple), complète ce que la
vérification bêta d'Apple demande (chiffrement, texte « À tester », description de la bêta, adresse pour les retours,
coordonnées et notes de vérification), crée ou retrouve le groupe de testeurs externes « FoldNavy bêta » avec un
lien public limité à LIMIT places, y ajoute le build et l'envoie à la vérification bêta.

Rien de ce qui a été saisi à la main n'est remplacé. Peut être relancé sans risque : chaque étape regarde d'abord ce
qui existe. Relancé après l'accord d'Apple, il dit simplement où en est la bêta.

Apple ne vérifie qu'un build d'une même version à la fois, et retirer du groupe celui qui attend ne libère pas la
place (essayé). Si un autre build est encore à la vérification, celui-ci est ajouté au groupe, l'outil le dit et
s'arrête : il suffit de le relancer une fois cette vérification finie.

Pour ne pas attendre, BETA_EXPIRE donne le numéro du build à expirer d'abord. Apple ne supprime pas un build : expiré,
il est retiré de TestFlight pour de bon (on ne revient pas en arrière) et sa vérification est annulée, ce qui libère
la place. Ce n'est fait que sur demande, une fois le nouveau build prêt chez Apple et dans le groupe, et jamais sur
le build qu'on envoie.

Le rapport est public. Il ne contient donc ni nom, ni adresse, ni téléphone, ni le lien public lui-même : ce lien
donne une place de testeur à qui l'ouvre, et les places sont réservées aux personnes choisies. Il se lit dans
App Store Connect, TestFlight, groupe « FoldNavy bêta ».

L'adresse pour les retours des testeurs est montrée aux testeurs dans TestFlight. Elle n'est donc jamais inventée ni
reprise des coordonnées de vérification (réservées à Apple) : on garde celle de l'app si elle existe, sinon celle
qu'une autre app du compte montre déjà à ses testeurs, sinon on s'arrête et on le dit.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY ; BUNDLE_ID (une autre app du compte) ; RELEASE_BUILD ;
BETA_LIMIT (nombre de places, 25 par défaut) ; BETA_EXPIRE (numéro d'un build à expirer avant l'envoi).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from listing import BETA_NOTES, REVIEW  # noqa: E402

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.duonavy"
GROUP = "FoldNavy bêta"
LIMIT = int(os.environ.get("BETA_LIMIT") or 25)
BUILD = (os.environ.get("RELEASE_BUILD") or "").strip()
EXPIRE = (os.environ.get("BETA_EXPIRE") or "").strip()
SITE = "https://foldnavy.netlify.app"
SIBLINGS = (os.environ.get("BUNDLE_ID") or "", "com.padelup.savegif", "com.padelup.carrure", "com.padelup.lumenclash",
            "com.padelup.clapet")
# Ce que le testeur lit dans TestFlight avant d'installer.
ABOUT = {
    "en-US": "FoldNavy is a sea battle made for a half-folded iPhone Duo: the enemy's red board stands up, your blue "
             "sea lies flat, and ships, missiles and explosions seem to float above the fold. It also runs on any "
             "iPhone or iPad. Play solo, face to face on one phone, or online through Game Center. Purchases are "
             "free while testing.",
    "fr-FR": "FoldNavy est une bataille navale pensée pour l'iPhone Duo à demi plié : le plateau rouge de l'ennemi se "
             "dresse, votre mer bleue est à plat, et navires, missiles et explosions semblent flotter au-dessus de la "
             "pliure. Le jeu tourne aussi sur tout iPhone ou iPad. Jouez en solo, face à face sur un seul téléphone, "
             "ou en ligne par Game Center. Les achats sont gratuits pendant le test.",
}
PAGES = {"en-US": (SITE + "/en/", SITE + "/en/privacy.html"), "fr-FR": (SITE + "/fr/", SITE + "/fr/privacy.html")}

problems = []
hidden = set()   # valeurs personnelles, et le lien public : jamais dans le rapport
_token = {"at": 0, "value": ""}


def bearer():
    if time.time() - _token["at"] > 600:
        now = int(time.time())
        _token["value"] = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200,
                                      "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                                     headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
        _token["at"] = time.time()
    return _token["value"]


def clean(text):
    for value in hidden:
        if value:
            text = text.replace(value, "…")
    return text


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path if path.startswith("/") else path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + bearer(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            detail = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(text).get("errors", []))
        except Exception:
            detail = text[:600]
        return {"error": e.code, "detail": clean(detail)}


def step(label, result, tolerate=()):
    if isinstance(result, dict) and "error" in result:
        if any(t in result["detail"] for t in tolerate):
            print(f"ok     {label} (déjà fait)")
        else:
            problems.append(label)
            print(f"ÉCHEC  {label} -> HTTP {result['error']} {result['detail']}")
    else:
        print(f"ok     {label}")
    return result


def finish():
    if problems:
        print("\nRESTE À FAIRE :", " ; ".join(problems))
        sys.exit(1)
    sys.exit(0)


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", [])
if not apps:
    print("ÉCHEC  la fiche n'existe pas sur App Store Connect")
    sys.exit(1)
app_id = apps[0]["id"]
print("FICHE  ", app_id, "| bêta externe, groupe «", GROUP, "», lien public limité à", LIMIT, "places")

# ---------------------------------------------------------------- le build
build = None
for attempt in range(60):
    path = f"/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=10" + (f"&filter[version]={BUILD}" if BUILD else "")
    builds = call("GET", path).get("data", [])
    states = [(b["attributes"].get("version"), b["attributes"].get("processingState")) for b in builds]
    build = next((b for b in builds if b["attributes"].get("processingState") == "VALID" and not b["attributes"].get("expired")), None)
    if build or any(s == "FAILED" for _, s in states) or not BUILD:
        break
    print(f"       build {BUILD} pas encore prêt chez Apple ({states or 'pas encore reçu'}), nouvel essai")
    time.sleep(30)
if not build:
    print("ÉCHEC  build :", f"le build {BUILD} n'est pas prêt chez Apple" if BUILD else "aucun build prêt chez Apple")
    sys.exit(1)
bid, number = build["id"], build["attributes"].get("version")
print("BUILD  ", number, "| prêt chez Apple")
if build["attributes"].get("usesNonExemptEncryption") is None:
    # Comme dans Info.plist : l'app n'utilise aucun chiffrement soumis à déclaration.
    step("build : pas de chiffrement soumis à déclaration", call("PATCH", f"/v1/builds/{bid}", {"data": {
        "type": "builds", "id": bid, "attributes": {"usesNonExemptEncryption": False}}}))
notes = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/builds/{bid}/betaBuildLocalizations").get("data", [])}
for loc, text in BETA_NOTES.items():
    if loc in notes:
        if not (notes[loc]["attributes"].get("whatsNew") or "").strip():
            step(f"texte « À tester » {loc}", call("PATCH", f"/v1/betaBuildLocalizations/{notes[loc]['id']}", {"data": {
                "type": "betaBuildLocalizations", "id": notes[loc]["id"], "attributes": {"whatsNew": text}}}))
    else:
        step(f"texte « À tester » {loc}", call("POST", "/v1/betaBuildLocalizations", {"data": {
            "type": "betaBuildLocalizations", "attributes": {"locale": loc, "whatsNew": text},
            "relationships": {"build": {"data": {"type": "builds", "id": bid}}}}}),
            tolerate=("already exists", "ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE"))

# ---------------------------------------------------------------- ce que le testeur lit : description, retours, pages
def beta_texts(of_app):
    return {l["attributes"]["locale"]: l for l in call("GET", f"/v1/apps/{of_app}/betaAppLocalizations?limit=50").get("data", [])}


have = beta_texts(app_id)
mail = next((l["attributes"].get("feedbackEmail") for l in have.values() if l["attributes"].get("feedbackEmail")), None)
source = "déjà sur l'app"
if not mail:
    seen = set()
    for bundle in SIBLINGS:
        if not bundle or bundle == BUNDLE or bundle in seen:
            continue
        seen.add(bundle)
        found = call("GET", f"/v1/apps?filter[bundleId]={bundle}").get("data", [])
        if found:
            mail = next((l["attributes"].get("feedbackEmail") for l in beta_texts(found[0]["id"]).values()
                         if l["attributes"].get("feedbackEmail")), None)
        if mail:
            source = "celle qu'une autre app du compte montre déjà à ses testeurs"
            break
if mail:
    hidden.add(mail)
    print("       adresse pour les retours des testeurs :", source)
else:
    problems.append("adresse pour les retours des testeurs : à saisir dans TestFlight, Informations de test, puis relancer")
    print("ÉCHEC  adresse pour les retours des testeurs : aucune sur l'app ni sur une autre app du compte. Elle est "
          "montrée aux testeurs : à saisir à la main (TestFlight, Informations de test), puis relancer.")
for loc, about in ABOUT.items():
    want = {"description": about, "feedbackEmail": mail, "marketingUrl": PAGES[loc][0], "privacyPolicyUrl": PAGES[loc][1]}
    if loc in have:
        now = have[loc]["attributes"]
        attrs = {k: v for k, v in want.items() if v and not (now.get(k) or "").strip()}
        if attrs:
            step(f"informations de test {loc} complétées ({', '.join(sorted(attrs))})", call(
                "PATCH", f"/v1/betaAppLocalizations/{have[loc]['id']}",
                {"data": {"type": "betaAppLocalizations", "id": have[loc]["id"], "attributes": attrs}}))
        else:
            print(f"ok     informations de test {loc} déjà saisies, gardées")
    else:
        attrs = {k: v for k, v in want.items() if v}
        attrs["locale"] = loc
        step(f"informations de test {loc}", call("POST", "/v1/betaAppLocalizations", {"data": {
            "type": "betaAppLocalizations", "attributes": attrs,
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))

# ---------------------------------------------------------------- coordonnées et notes pour la vérification bêta
KEYS = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")
detail = call("GET", f"/v1/apps/{app_id}/betaAppReviewDetail").get("data") or {}
now = detail.get("attributes") or {}
who = {}
if not all(now.get(k) for k in KEYS):
    # Les coordonnées données à Apple pour la vérification de l'App Store : même destinataire, même usage.
    for v in call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", []):
        d = (call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data") or {}).get("attributes") or {}
        if all(d.get(k) for k in KEYS):
            who = {k: d[k] for k in KEYS if not now.get(k)}
            break
for k in KEYS:
    hidden.add(now.get(k) or who.get(k) or "")
attrs = dict(who)
if not (now.get("notes") or "").strip():
    attrs["notes"] = REVIEW
if now.get("demoAccountRequired") is None:
    attrs["demoAccountRequired"] = False
if not all(now.get(k) or who.get(k) for k in KEYS):
    problems.append("coordonnées de vérification bêta : à saisir dans TestFlight, Informations de test")
    print("ÉCHEC  coordonnées de vérification bêta incomplètes, et rien à reprendre de la fiche")
if attrs and detail.get("id"):
    step("coordonnées et notes pour la vérification bêta" if who else "notes pour la vérification bêta",
         call("PATCH", f"/v1/betaAppReviewDetails/{detail['id']}",
              {"data": {"type": "betaAppReviewDetails", "id": detail["id"], "attributes": attrs}}))
elif not attrs:
    print("ok     coordonnées et notes pour la vérification bêta déjà saisies, gardées")

if problems:
    print("\nLa bêta n'est pas ouverte : ce qui précède doit d'abord être réglé.")
    finish()

# ---------------------------------------------------------------- le groupe de testeurs externes et son lien
LINK = {"publicLinkEnabled": True, "publicLinkLimitEnabled": True, "publicLinkLimit": LIMIT}
groups = call("GET", f"/v1/betaGroups?filter[app]={app_id}&limit=50").get("data", [])
group = next((g for g in groups if g["attributes"].get("name") == GROUP and not g["attributes"].get("isInternalGroup")), None)
if group:
    print("ok     groupe de testeurs externes déjà là")
else:
    body = {"data": {"type": "betaGroups", "attributes": dict({"name": GROUP, "feedbackEnabled": True}, **LINK),
                     "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}
    made = call("POST", "/v1/betaGroups", body)
    if "error" in made:        # certains comptes n'acceptent le lien qu'une fois un build dans le groupe
        body["data"]["attributes"] = {"name": GROUP, "feedbackEnabled": True}
        made = call("POST", "/v1/betaGroups", body)
    step("groupe de testeurs externes créé", made)
    group = made.get("data")
if not group:
    finish()
gid = group["id"]
step(f"build {number} ajouté au groupe", call("POST", f"/v1/betaGroups/{gid}/relationships/builds",
     {"data": [{"type": "builds", "id": bid}]}), tolerate=("already", "ALREADY", "DUPLICATE"))

# ---------------------------------------------------------------- la vérification bêta d'Apple
def review_state(of=None):
    sub = call("GET", f"/v1/builds/{of or bid}/betaAppReviewSubmission").get("data")
    return (sub or {}).get("attributes", {}).get("betaReviewState")


def send():
    return call("POST", "/v1/betaAppReviewSubmissions", {"data": {
        "type": "betaAppReviewSubmissions", "relationships": {"build": {"data": {"type": "builds", "id": bid}}}}})


freed = False       # un build vient d'être expiré : Apple met un moment à libérer la place
if EXPIRE and EXPIRE == str(number):
    problems.append(f"BETA_EXPIRE désigne le build {number}, celui qu'on envoie : rien n'a été expiré")
    print(f"ÉCHEC  le build à expirer ({EXPIRE}) est celui qu'on envoie : rien n'a été expiré")
elif EXPIRE:
    old = [b for b in call("GET", f"/v1/builds?filter[app]={app_id}&filter[version]={EXPIRE}&limit=10").get("data", [])
           if b["attributes"].get("version") == EXPIRE]
    if not old:
        print(f"       build {EXPIRE} : introuvable chez Apple, rien à expirer")
    for b in old:
        if b["attributes"].get("expired"):
            print(f"ok     build {EXPIRE} déjà expiré")
        else:
            r = step(f"build {EXPIRE} expiré : retiré de TestFlight pour de bon, sa vérification bêta est annulée",
                     call("PATCH", f"/v1/builds/{b['id']}", {"data": {"type": "builds", "id": b["id"], "attributes": {"expired": True}}}))
            freed = freed or "error" not in r

waiting = ""        # pourquoi ce build n'est pas encore à la vérification, s'il ne l'est pas
state = review_state()
if state:
    print("ok     build déjà envoyé à la vérification bêta :", state)
else:
    sent = send()
    for attempt in range(9):
        if "error" not in sent or not freed or "ANOTHER_BUILD_IN_REVIEW" not in sent["detail"]:
            break
        time.sleep(20)
        sent = send()
    if "error" in sent:
        print(f"       envoi à la vérification bêta refusé : HTTP {sent['error']} {sent['detail']}")
        for b in call("GET", f"/v1/betaGroups/{gid}/builds?limit=50").get("data", []):
            if b["id"] != bid:
                print(f"       build {b['attributes'].get('version')} du groupe : vérification bêta {review_state(b['id']) or 'pas envoyée'}")
        waiting = "un autre build de la version est encore à la vérification bêta d'Apple, qui n'en prend qu'un à la fois"
    else:
        print("ok     build envoyé à la vérification bêta d'Apple")
    state = review_state()

# ---------------------------------------------------------------- le lien public, limité
now = (call("GET", f"/v1/betaGroups/{gid}").get("data") or {}).get("attributes") or {}
if not now.get("publicLinkEnabled") or not now.get("publicLinkLimitEnabled") or now.get("publicLinkLimit") != LIMIT:
    r = call("PATCH", f"/v1/betaGroups/{gid}", {"data": {"type": "betaGroups", "id": gid, "attributes": LINK}})
    if "error" in r:
        print(f"       lien public : pas encore accepté par Apple (HTTP {r['error']} {r['detail']}).")
        print("       Il s'active une fois le build accepté par la vérification bêta : relancer à ce moment-là.")
    else:
        now = (r.get("data") or {}).get("attributes") or now
hidden.add(now.get("publicLink") or "")
detail = (call("GET", f"/v1/builds/{bid}/buildBetaDetail").get("data") or {}).get("attributes") or {}

print()
print("VÉRIFICATION BÊTA :", state or "pas encore envoyée", "| état du build pour les testeurs externes :", detail.get("externalBuildState"))
print("LIEN PUBLIC       :", f"créé, limité à {now.get('publicLinkLimit')} places" if now.get("publicLink") and now.get("publicLinkEnabled")
      else "pas encore créé")
print("                    Il n'est pas écrit ici (ce rapport est public). À lire dans App Store Connect, TestFlight,")
print(f"                    groupe « {GROUP} », puis à envoyer en message privé aux personnes choisies.")
if state == "APPROVED" and now.get("publicLink"):
    print("\nBÊTA OUVERTE : les personnes qui reçoivent le lien peuvent installer le jeu.")
elif state == "REJECTED":
    problems.append("la vérification bêta d'Apple a refusé le build : lire le motif dans App Store Connect, TestFlight")
elif not state:
    print(f"\nBÊTA EN ATTENTE : le build {number} est dans le groupe mais pas encore à la vérification.")
    why = waiting or "refus d'Apple, voir plus haut"
    problems.append(f"build {number} pas encore envoyé à la vérification bêta ({why}) : relancer plus tard")
else:
    print("\nBÊTA PRÊTE : le lien s'ouvre aux testeurs dès qu'Apple a accepté le build (souvent un jour pour un premier build).")
finish()
