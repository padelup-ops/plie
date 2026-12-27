"""Sonde : où en est une app sur l'App Store (versions, builds, demandes, EULA, liens de la fiche, achats,
identifiants et leurs droits).
Lecture seule. BUNDLE choisit l'app. N'écrit ni adresse, ni clé, ni chiffre."""
import base64, json, os, plistlib, time, urllib.request, urllib.error
import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = os.environ.get("BUNDLE", "").strip() or "com.padelup.vicefold"
EULA_URL = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(p):
    req = urllib.request.Request(API + p, headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode(errors="replace")[:300]}


def attrs(x):
    return (x or {}).get("attributes") or {}


apps = call(f"/v1/apps?filter[bundleId]={BUNDLE}&limit=5").get("data", [])
app = next((a for a in apps if attrs(a).get("bundleId") == BUNDLE), None)
if not app:
    print("app introuvable")
    raise SystemExit(1)
aid = app["id"]
print("APP", aid, attrs(app).get("name"))

for v in call(f"/v1/apps/{aid}/appStoreVersions?filter[platform]=IOS&limit=6").get("data", []):
    a = attrs(v)
    b = attrs(call(f"/v1/appStoreVersions/{v['id']}/build").get("data"))
    print("VERSION", a.get("versionString"), a.get("appStoreState"), "sortie", a.get("releaseType"),
          "build", b.get("version"), "créée", (a.get("createdDate") or "")[:16])
    if a.get("appStoreState") not in ("READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION", "REMOVED_FROM_SALE"):
        for l in call(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations?limit=50").get("data", []):
            la = attrs(l)
            d = la.get("description") or ""
            print("   FICHE", la.get("locale"), "description", len(d), "lien EULA", "oui" if EULA_URL in d else "NON",
                  "nouveautés", len(la.get("whatsNew") or ""), "| assistance", la.get("supportUrl") or "ABSENTE")

for b in call(f"/v1/builds?filter[app]={aid}&sort=-uploadedDate&limit=6").get("data", []):
    a = attrs(b)
    print("BUILD", a.get("version"), a.get("processingState"), "expiré" if a.get("expired") else "valide",
          (a.get("uploadedDate") or "")[:16])

for s in call(f"/v1/reviewSubmissions?filter[app]={aid}&limit=8").get("data", []):
    a = attrs(s)
    print("DEMANDE", s["id"][:8], a.get("state"), (a.get("submittedDate") or "")[:16])
    for it in call(f"/v1/reviewSubmissions/{s['id']}/items?limit=20").get("data", []):
        kinds = [k for k, x in (it.get("relationships") or {}).items()
                 if k != "reviewSubmission" and isinstance(x, dict) and x.get("data")]
        print("   élément", attrs(it).get("state"), ",".join(kinds))

e = call(f"/v1/apps/{aid}/endUserLicenseAgreement")
text = attrs(e.get("data") if isinstance(e.get("data"), dict) else None).get("agreementText") or ""
if text:
    print("EULA propre à l'app : oui,", len(text), "caractères, lien Apple", "oui" if EULA_URL in text else "non")
    print("   ", text[:200].replace("\n", " "))
else:
    print("EULA propre à l'app : non", e.get("error") or "")

for info in call(f"/v1/apps/{aid}/appInfos?limit=5").get("data", []):
    print("INFOS", attrs(info).get("appStoreState") or attrs(info).get("state"))
    for l in call(f"/v1/appInfos/{info['id']}/appInfoLocalizations?limit=50").get("data", []):
        la = attrs(l)
        print("   ", la.get("locale"), "|", la.get("name"), "| confidentialité", la.get("privacyPolicyUrl") or "ABSENTE")

def rel_id(item, name):
    return (((item.get("relationships") or {}).get(name) or {}).get("data") or {}).get("id")


# Le prix de l'app elle-même (0 = gratuite), dans le pays de référence et là où un prix a été fixé à la main.
base = call(f"/v1/appPriceSchedules/{aid}/baseTerritory")
r = call(f"/v1/appPriceSchedules/{aid}/manualPrices?include=appPricePoint,territory&limit=20")
points = {i["id"]: attrs(i).get("customerPrice") for i in r.get("included", []) if i.get("type") == "appPricePoints"}
if r.get("data"):
    for p in r["data"]:
        print("PRIX DE L'APP", rel_id(p, "territory"), points.get(rel_id(p, "appPricePoint")),
              "du", attrs(p).get("startDate"), "au", attrs(p).get("endDate"),
              "| pays de référence", (base.get("data") or {}).get("id"))
else:
    print("PRIX DE L'APP : pas encore fixé", r.get("error") or "")

for x in call(f"/v1/apps/{aid}/inAppPurchasesV2?limit=20").get("data", []):
    a = attrs(x)
    print("ACHAT", a.get("productId"), a.get("state"), a.get("inAppPurchaseType"))
    for l in call(f"/v2/inAppPurchases/{x['id']}/inAppPurchaseLocalizations?limit=50").get("data", []):
        la = attrs(l)
        print("   texte", la.get("locale"), "|", la.get("name"), "|", la.get("description"))
    ibase = call(f"/v1/inAppPurchasePriceSchedules/{x['id']}/baseTerritory")
    r = call(f"/v1/inAppPurchasePriceSchedules/{x['id']}/manualPrices?include=inAppPurchasePricePoint,territory&limit=20")
    points = {i["id"]: attrs(i).get("customerPrice") for i in r.get("included", []) if i.get("type") == "inAppPurchasePricePoints"}
    if r.get("data"):
        for p in r["data"]:
            print("   prix", rel_id(p, "territory"), points.get(rel_id(p, "inAppPurchasePricePoint")),
                  "du", attrs(p).get("startDate"), "au", attrs(p).get("endDate"),
                  "| pays de référence", (ibase.get("data") or {}).get("id"))
    else:
        print("   prix : pas encore fixé", r.get("error") or "")
    shot = call(f"/v2/inAppPurchases/{x['id']}/appStoreReviewScreenshot")
    print("   capture pour la vérification :", "oui" if isinstance(shot.get("data"), dict) else "non")
for g in call(f"/v1/apps/{aid}/subscriptionGroups?limit=10").get("data", []):
    print("GROUPE", attrs(g).get("referenceName"))
    for s in call(f"/v1/subscriptionGroups/{g['id']}/subscriptions?limit=20").get("data", []):
        a = attrs(s)
        print("   ABONNEMENT", a.get("productId"), a.get("state"), a.get("subscriptionPeriod"))


# Les identifiants de l'app et de ses extensions, avec leurs droits. L'API ne sait pas dire si un groupe d'app
# existe : on lit seulement si le droit « App Groups » est coché et, quand un profil existe déjà, les groupes
# qu'il porte.
for b in call(f"/v1/bundleIds?filter[identifier]={BUNDLE}&limit=50").get("data", []):
    ident = attrs(b).get("identifier") or ""
    if ident != BUNDLE and not ident.startswith(BUNDLE + "."):
        continue
    r = call(f"/v1/bundleIds/{b['id']}/bundleIdCapabilities")
    caps = sorted(attrs(c).get("capabilityType") or "?" for c in r.get("data", []))
    print("IDENTIFIANT", ident, "| droits :", ("non lus, erreur %s" % r["error"]) if "error" in r else (", ".join(caps) or "aucun"))
    for p in call(f"/v1/bundleIds/{b['id']}/profiles?limit=20").get("data", []):
        pa = attrs(p)
        groups = "non lus"
        try:
            raw = base64.b64decode(pa.get("profileContent") or "")
            ent = plistlib.loads(raw[raw.index(b"<?xml"):raw.index(b"</plist>") + 8]).get("Entitlements", {})
            groups = ", ".join(ent.get("com.apple.security.application-groups") or []) or "aucun"
        except Exception:
            pass
        print("   profil", pa.get("profileType"), pa.get("profileState"), "| groupes d'app :", groups)
