"""Fold Holo : bêta externe TestFlight avec un lien public (pour les personnes qui demandent à tester).

Crée le groupe externe s'il manque (aucun testeur ajouté : on rejoint par le lien public), écrit les textes TestFlight
(FR et EN), y place le dernier build valide (ou BUILD_NUMBER) et l'envoie à la vérification bêta d'Apple.
Les coordonnées de vérification et l'adresse de retour sont reprises de la fiche App Store (jamais affichées).
Lancé par .github/workflows/holofold-beta-externe.yml. À supprimer quand l'app est en ligne."""
import json, os, sys, time, urllib.error, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.holofold"
GROUP = "Fold Holo bêta publique"
BUILD = os.environ.get("BUILD_NUMBER", "").strip()
if not BUILD:
    # Sans numéro donné à la main : celui de la dernière ligne de beta-run.txt (« build=52 »), s'il y en a un.
    try:
        last = [l for l in open(os.path.join(os.path.dirname(__file__), "beta-run.txt"), encoding="utf-8").read().splitlines() if l.strip()][-1]
        BUILD = next((w.split("=", 1)[1] for w in last.split() if w.startswith("build=")), "")
    except (OSError, IndexError):
        BUILD = ""
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
problems = []

DESCRIPTION = {
    "fr-FR": "Fold Holo affiche des objets en 3D dans le coin de l'iPhone Duo plié à angle droit, comme un petit "
             "ordinateur portable : la moitié du bas posée à plat, celle du haut relevée. La caméra frontale suit vos "
             "yeux pour garder la perspective.",
    "en-US": "Fold Holo shows 3D objects in the corner of an iPhone Duo folded at a right angle, like a small laptop: "
             "the bottom half lying flat, the top half standing up. The front camera follows your eyes to keep the "
             "perspective right.",
}
WHATS_NEW = {
    "fr-FR": "Merci pour vos essais et vos remarques : Fold Holo avance grâce à vous.\n"
             "Nouveau dans cette version :\n"
             "- Un nouveau décor : un fond noir semé de points, qu'une vague parcourt quand un objet apparaît.\n"
             "- Une nouvelle barre en bas de l'écran : touchez le nom de l'objet pour ouvrir la galerie, rangée par onglets (À la une, Objets, Espace, Expériences). Le bouton « ··· » réunit la rotation automatique, les sons, le recentrage et les réglages.\n"
             "- Dix nouveaux objets réalistes : ventilateur, réveil, lampe, balance, guitare, casque, théière et trois statuettes. Le ventilateur et le réveil sont gratuits. (Modèles 3D : NVIDIA SimReady, CC BY 4.0.)\n"
             "Pliez l'iPhone Duo à angle droit et regardez le coin.\n"
             "À nous dire : un objet met-il du temps à apparaître, ou l'image accroche-t-elle quand vous en changez ? Dans TestFlight, ouvrez Fold Holo et touchez « Envoyer un commentaire bêta ».",
    "en-US": "Thank you for your testing and your comments: Fold Holo moves forward thanks to you.\n"
             "New in this version:\n"
             "- A new backdrop: black, sprinkled with dots; a wave runs across them when an object appears.\n"
             "- A new bar at the bottom of the screen: tap the object's name to open the gallery, sorted into tabs (Featured, Objects, Space, Experiences). The \"···\" button gathers auto-rotation, sounds, recentring and settings.\n"
             "- Ten new realistic objects: fan, alarm clock, lamp, scale, guitar, headphones, teapot and three statuettes. The fan and the alarm clock are free. (3D models: NVIDIA SimReady, CC BY 4.0.)\n"
             "Fold your iPhone Duo at a right angle and look at the corner.\n"
             "Tell us: does an object take time to appear, or does the picture stutter when you switch objects? In TestFlight, open Fold Holo and tap \"Send Beta Feedback\".",
}
REVIEW_NOTES = ("Fold Holo needs an iPhone Duo folded at a right angle (bottom half flat, top half standing). "
                "On any other device or posture, an instruction screen explains how to hold the phone. "
                "No account or login is needed. Fold Holo Pro (in-app purchase) opens from the button under that "
                "instruction, from the padlocked objects, or from Settings > Fold Holo Pro.")


def call(method, path, body=None):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body is not None else None, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            detail = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(text).get("errors", []))
        except Exception:
            detail = text[:400]
        return {"error": e.code, "detail": detail}


def step(label, result, tolerate=()):
    if isinstance(result, dict) and "error" in result:
        if any(t in result["detail"] for t in tolerate):
            print(f"ok     {label} (déjà fait)")
            return result
        problems.append(label)
        print(f"ÉCHEC  {label} -> HTTP {result['error']} {result['detail']}")
    else:
        print(f"ok     {label}")
    return result


def upsert(kind, existing, locale, attrs, parent_rel, parent_type, parent_id, label):
    if locale in existing:
        lid = existing[locale]["id"]
        return step(label, call("PATCH", f"/v1/{kind}/{lid}", {"data": {"type": kind, "id": lid, "attributes": attrs}}))
    return step(label, call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"locale": locale, **attrs},
                "relationships": {parent_rel: {"data": {"type": parent_type, "id": parent_id}}}}}))


def read(path, tries=4):
    """Une lecture qui doit réussir : l'API d'Apple échoue parfois un instant. On réessaie, puis on s'arrête plutôt que
    de prendre une réponse vide pour « rien n'existe » (ce qui créerait un second groupe)."""
    for k in range(tries):
        r = call("GET", path)
        if "error" not in r:
            return r
        print(f"lecture refusée ({r['error']}), nouvel essai :", path.split("?")[0])
        time.sleep(4 * (k + 1))
    sys.exit(f"lecture impossible : {path.split('?')[0]} -> HTTP {r['error']} {r['detail']}")


apps = read(f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", [])
if not apps:
    sys.exit("app introuvable")
app_id = apps[0]["id"]
print("APP", app_id, apps[0]["attributes"]["name"])

# Coordonnées : celles de la vérification App Store de la version 1.0 (jamais affichées : le journal est public).
contact = {}
for v in call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=5").get("data", []):
    d = call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data") or {}
    a = d.get("attributes") or {}
    if a.get("contactEmail"):
        contact = {k: a[k] for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail") if a.get(k)}
        break
print("coordonnées de la fiche trouvées :", bool(contact))

# 1. Textes TestFlight de l'app
locs = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/apps/{app_id}/betaAppLocalizations").get("data", [])}
for loc, text in DESCRIPTION.items():
    attrs = {"description": text}
    if contact.get("contactEmail"):
        attrs["feedbackEmail"] = contact["contactEmail"]
    upsert("betaAppLocalizations", locs, loc, attrs, "app", "apps", app_id, f"texte TestFlight {loc}")

# 2. Coordonnées pour la vérification bêta d'Apple
mine = call("GET", f"/v1/apps/{app_id}/betaAppReviewDetail").get("data") or {}
if mine:
    step("coordonnées et notes pour la vérification bêta", call("PATCH", f"/v1/betaAppReviewDetails/{mine['id']}", {"data": {
         "type": "betaAppReviewDetails", "id": mine["id"],
         "attributes": {**contact, "demoAccountRequired": False, "notes": REVIEW_NOTES}}}))

# 3. Le build : BUILD_NUMBER, sinon le plus récent qui est valide
build = None
for attempt in range(22):
    builds = call("GET", f"/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=20").get("data", [])
    build = next((b for b in builds if (not BUILD or b["attributes"].get("version") == BUILD)
                  and b["attributes"].get("processingState") == "VALID" and not b["attributes"].get("expired")), None)
    # Un build demandé par son numéro peut être encore en traitement chez Apple : on l'attend, on n'en prend pas un autre.
    if build or not BUILD:
        break
    print("build", BUILD, "pas encore prêt, nouvel essai dans 30 s")
    time.sleep(30)
if not build:
    print("aucun build valide", BUILD)
    sys.exit(1)
bid = build["id"]
print("BUILD", build["attributes"].get("version"))
blocs = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/builds/{bid}/betaBuildLocalizations").get("data", [])}
for loc, text in WHATS_NEW.items():
    upsert("betaBuildLocalizations", blocs, loc, {"whatsNew": text}, "build", "builds", bid, f"notes À tester {loc}")

# 4. Le groupe externe, avec lien public et retours activés
groups = read(f"/v1/apps/{app_id}/betaGroups?limit=50").get("data", [])
same = [g for g in groups if not g["attributes"].get("isInternalGroup") and g["attributes"].get("name") == GROUP]
testers = {g["id"]: len(read(f"/v1/betaGroups/{g['id']}/betaTesters?limit=200").get("data", [])) for g in same}
# Le groupe qui a des testeurs est le bon. Un doublon vide (créé par erreur) est supprimé : personne n'y est inscrit.
group = max(same, key=lambda g: testers[g["id"]]) if same else None
for g in same:
    if group and g["id"] != group["id"] and testers[g["id"]] == 0 and testers[group["id"]] > 0:
        step(f"doublon vide du groupe supprimé ({g['id'][:8]}…)", call("DELETE", f"/v1/betaGroups/{g['id']}"))
if not group:
    r = step(f"groupe externe « {GROUP} » créé", call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups",
             "attributes": {"name": GROUP, "publicLinkEnabled": True, "publicLinkLimitEnabled": False, "feedbackEnabled": True},
             "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
    if "error" in r:
        sys.exit(1)
    group = r["data"]
r_ = call("POST", f"/v1/betaGroups/{group['id']}/relationships/builds", {"data": [{"type": "builds", "id": bid}]})
step("build ajouté au groupe", r_, tolerate=("already",))

# 5. Vérification bêta d'Apple
state = (call("GET", f"/v1/builds/{bid}/buildBetaDetail").get("data") or {}).get("attributes", {}).get("externalBuildState")
print("état pour les testeurs externes :", state)
if state not in ("IN_BETA_TESTING", "READY_FOR_BETA_TESTING", "WAITING_FOR_BETA_REVIEW", "IN_BETA_REVIEW", "BETA_APPROVED"):
    step("envoi à la vérification bêta d'Apple", call("POST", "/v1/betaAppReviewSubmissions", {"data": {
         "type": "betaAppReviewSubmissions", "relationships": {"build": {"data": {"type": "builds", "id": bid}}}}}),
         tolerate=("already",))
time.sleep(5)
state = (call("GET", f"/v1/builds/{bid}/buildBetaDetail").get("data") or {}).get("attributes", {}).get("externalBuildState")
print("état final pour les testeurs externes :", state)

# 6. Le lien public
g = call("GET", f"/v1/betaGroups/{group['id']}").get("data") or group
if not g["attributes"].get("publicLinkEnabled"):
    r = step("lien public activé", call("PATCH", f"/v1/betaGroups/{g['id']}", {"data": {"type": "betaGroups", "id": g["id"],
             "attributes": {"publicLinkEnabled": True, "publicLinkLimitEnabled": False}}}))
    g = r.get("data") or g
n = len(call("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=200").get("data", []))
print(f"groupe « {g['attributes'].get('name')} » : {n} testeur(s) · lien public :",
      g["attributes"].get("publicLink") if g["attributes"].get("publicLinkEnabled") else "aucun")
print("\nBÊTA EXTERNE PRÊTE" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
sys.exit(1 if problems else 0)
