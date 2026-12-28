"""FOLDLY : répond à un avis de l'App Store. ASC_PATHS = « reply <id de l'avis> <texte> » (\\n = retour à la ligne).
« reply » ne remplace jamais une réponse déjà publiée ; « replace » le fait. N'accepte qu'un avis de Foldly."""
import json, os, sys, time, urllib.request, urllib.error
import jwt
API = "https://api.appstoreconnect.apple.com"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:600]}
mode, review, text = os.environ["ASC_PATHS"].split(" ", 2)
text = text.replace("\\n", "\n").strip()
app = call("GET", "/v1/apps?filter[bundleId]=com.padelup.clapet")["data"][0]["id"]
recent = call("GET", f"/v1/apps/{app}/customerReviews?sort=-createdDate&limit=200&include=response")
found = next((d for d in recent.get("data", []) if d["id"] == review), None)
if not found:
    sys.exit("ÉCHEC avis introuvable parmi ceux de Foldly")
if mode != "replace" and (found.get("relationships", {}).get("response", {}) or {}).get("data"):
    sys.exit("ÉCHEC cet avis a déjà une réponse")
r = call("POST", "/v1/customerReviewResponses", {"data": {"type": "customerReviewResponses", "attributes": {"responseBody": text},
         "relationships": {"review": {"data": {"type": "customerReviews", "id": review}}}}})
if r.get("error"):
    sys.exit(f"ÉCHEC réponse : {r}")
back = call("GET", f"/v1/customerReviews/{review}/response")
print("RÉPONSE", json.dumps(back.get("data", {}).get("attributes", back), ensure_ascii=False))
