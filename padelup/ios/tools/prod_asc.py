"""PADELUP (FR), l'app de production (com.padelup.padelup-new), sur App Store Connect.

MODE=lecture (par défaut) : ne modifie rien. Affiche l'app, son identifiant Apple (pour APPLE_APP_IDS sur le serveur),
ses versions, ses derniers builds, ses abonnements et achats, et les droits de son identifiant.
"""
import json
import os
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = os.environ.get("PADELUP_BUNDLE", "").strip() or "com.padelup.padelup-new"

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method,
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


def show(title, res, fmt):
    print(f"\n== {title}")
    if "error" in res:
        print(f"   lecture impossible : HTTP {res['error']} {res['detail']}")
        return []
    data = res.get("data", [])
    if not data:
        print("   (aucun)")
    for d in data:
        print("  ", fmt(d))
    return data


print("identifiant :", BUNDLE)
apps = show("app", call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}"),
            lambda d: f"{d['attributes'].get('name')} | APP_ID {d['id']} | sku {d['attributes'].get('sku')} | "
                      f"langue {d['attributes'].get('primaryLocale')}")
if not apps:
    print("\nAPP INTROUVABLE avec cette clé : elle n'est pas dans ce compte App Store Connect")
    raise SystemExit(0)
app = apps[0]["id"]
print(f"\nAPPLE_APP_IDS={BUNDLE}={app}")

show("versions", call("GET", f"/v1/apps/{app}/appStoreVersions?limit=10"),
     lambda d: f"{d['attributes'].get('platform')} {d['attributes'].get('versionString')} | "
               f"{d['attributes'].get('appStoreState')} | {(d['attributes'].get('createdDate') or '')[:10]}")
show("derniers builds", call("GET", f"/v1/builds?filter[app]={app}&sort=-uploadedDate&limit=8&include=preReleaseVersion"),
     lambda d: f"build {d['attributes'].get('version')} | {d['attributes'].get('processingState')} | "
               f"envoyé {(d['attributes'].get('uploadedDate') or '')[:16]} | expiré {d['attributes'].get('expired')}")
show("versions TestFlight", call("GET", f"/v1/preReleaseVersions?filter[app]={app}&limit=5&sort=-version"),
     lambda d: f"{d['attributes'].get('version')} {d['attributes'].get('platform')}")
groups = show("groupes d'abonnements", call("GET", f"/v1/apps/{app}/subscriptionGroups?include=subscriptions&limit=20"),
              lambda d: f"{d['attributes'].get('referenceName')} | id {d['id']}")
for g in groups:
    show(f"abonnements du groupe {g['attributes'].get('referenceName')}",
         call("GET", f"/v1/subscriptionGroups/{g['id']}/subscriptions?limit=20"),
         lambda d: f"{d['attributes'].get('productId')} | {d['attributes'].get('name')} | "
                   f"{d['attributes'].get('subscriptionPeriod')} | {d['attributes'].get('state')}")
show("achats intégrés", call("GET", f"/v1/apps/{app}/inAppPurchasesV2?limit=50"),
     lambda d: f"{d['attributes'].get('productId')} | {d['attributes'].get('inAppPurchaseType')} | {d['attributes'].get('state')}")
show("fiches (appInfos)", call("GET", f"/v1/apps/{app}/appInfos"),
     lambda d: f"{d['attributes'].get('appStoreState') or d['attributes'].get('state')} | âge {d['attributes'].get('appStoreAgeRating')}")
bids = show("identifiant (Certificates, Identifiers & Profiles)",
            call("GET", f"/v1/bundleIds?filter[identifier]={BUNDLE}&include=bundleIdCapabilities"),
            lambda d: f"{d['attributes'].get('identifier')} | {d['attributes'].get('name')} | {d['attributes'].get('platform')}")
for b in bids:
    show("droits de l'identifiant", call("GET", f"/v1/bundleIds/{b['id']}/bundleIdCapabilities"),
         lambda d: d['attributes'].get('capabilityType'))
show("certificats de distribution", call("GET", "/v1/certificates?filter[certificateType]=DISTRIBUTION,IOS_DISTRIBUTION&limit=20"),
     lambda d: f"{d['attributes'].get('certificateType')} | {d['attributes'].get('displayName')} | "
               f"expire {(d['attributes'].get('expirationDate') or '')[:10]}")

# Ce que la soumission de la 1.0.8 reprend : EULA de l'app, note et contact pour Apple, langues de la fiche.
eula = call("GET", f"/v1/apps/{app}/endUserLicenseAgreement")
e = (eula.get("data") or {}) if isinstance(eula, dict) else {}
print("\n== EULA propre à l'app :", "aucune (contrat standard d'Apple)" if not e else
      f"{len((e.get('attributes') or {}).get('agreementText') or '')} caractères : "
      f"{((e.get('attributes') or {}).get('agreementText') or '')[:300]!r}")
vers = call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS&limit=3").get("data", [])
for v in vers[:2]:
    a = v["attributes"]
    print(f"\n== version {a.get('versionString')} ({a.get('appStoreState')}), sortie {a.get('releaseType')}")
    det = call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
    if det:
        d = det["attributes"]
        print("   contact :", "oui" if d.get("contactEmail") and d.get("contactPhone") else "INCOMPLET",
              "| compte de démo :", "oui" if d.get("demoAccountName") else "non",
              "| connexion exigée :", d.get("demoAccountRequired"),
              "| note :", len(d.get("notes") or ""), "caractères :", (d.get("notes") or "")[:200].replace("\n", " "))
    else:
        print("   pas de détails pour la vérification")
    for loc in call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations?limit=20").get("data", []):
        la = loc["attributes"]
        desc = la.get("description") or ""
        print(f"   fiche {la.get('locale')} : description {len(desc)} car., EULA {'oui' if 'stdeula' in desc else 'non'}, "
              f"nouveautés {(la.get('whatsNew') or '')[:120]!r}")
for info in call("GET", f"/v1/apps/{app}/appInfos").get("data", []):
    for il in call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations").get("data", []):
        a = il["attributes"]
        print(f"\n== infos {a.get('locale')} : nom {a.get('name')!r}, confidentialité {a.get('privacyPolicyUrl')!r}")
print("\n== notifications serveur :", {k: v for k, v in apps[0]["attributes"].items() if "subscriptionStatus" in k})
