"""Testeur interne TestFlight : invite une personne dans App Store Connect (rôle le plus restreint qui permet de
tester en interne, une seule app visible), puis, une fois l'invitation acceptée, l'ajoute au groupe interne de l'app.

Le dépôt est public : l'e-mail n'apparaît jamais. On donne son empreinte SHA-256 (EMAIL_SHA256), et le script
retrouve l'adresse parmi les testeurs TestFlight déjà connus de l'app, les utilisateurs et les invitations.
Le journal n'affiche que les deux premières lettres et le domaine."""
import hashlib, json, os, time, urllib.parse, urllib.request, urllib.error
import jwt

API = "https://api.appstoreconnect.apple.com"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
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
        return {"error": e.code, "detail": e.read().decode()[:500]}


def pages(path):
    while path:
        r = call("GET", path)
        if "error" in r:
            print("  lecture impossible", path.split("?")[0], r["error"], r["detail"][:200])
            return
        yield from r.get("data", [])
        nxt = r.get("links", {}).get("next")
        path = nxt[len(API):] if nxt else None


WANT = os.environ["EMAIL_SHA256"].strip().lower()
# APP_ID : une ou plusieurs apps, séparées par des virgules ; « name:pika » cherche l'app dont le nom contient « pika ».
_ALL_APPS = None
def _resolve(x):
    global _ALL_APPS
    x = x.strip()
    if not x.lower().startswith("name:"):
        return [x] if x else []
    if _ALL_APPS is None:
        _ALL_APPS = [(a["id"], a["attributes"]["name"]) for a in pages("/v1/apps?limit=200")]
    want = x[5:].strip().lower().replace(" ", "")
    found = [i for i, n in _ALL_APPS if want in n.lower().replace(" ", "")]
    if not found:
        print("APP INTROUVABLE :", x[5:], "| apps du compte :", ", ".join(n for _, n in _ALL_APPS))
    for i, n in _ALL_APPS:
        if i in found: print("app trouvée :", n, i)
    return found
ROLE = os.environ.get("ROLE", "MARKETING").strip()
FIRST = os.environ.get("FIRST", "").strip() or "Tester"
LAST = os.environ.get("LAST", "").strip() or "Foldboard"


def h(e):
    return hashlib.sha256((e or "").strip().lower().encode()).hexdigest()


APPS = []
for _x in os.environ["APP_ID"].split(","):
    for _i in _resolve(_x):
        if _i not in APPS: APPS.append(_i)
if not APPS:
    raise SystemExit("aucune app")
APP = APPS[0]


def masked(e):
    return e[:2] + "…@" + e.split("@")[-1]


email = None
user = None
invite = None
for u in pages("/v1/users?limit=200"):
    if h(u["attributes"].get("username")) == WANT or h(u["attributes"].get("email")) == WANT:
        user, email = u, u["attributes"].get("username") or u["attributes"].get("email")
for i in pages("/v1/userInvitations?limit=200"):
    if h(i["attributes"].get("email")) == WANT:
        invite, email = i, i["attributes"]["email"]
tester = None
for t in (t for a_ in APPS for t in pages(f"/v1/betaTesters?filter[apps]={a_}&limit=200")):
    if h(t["attributes"].get("email")) == WANT:
        tester = t
        email = email or t["attributes"]["email"]
        FIRST = t["attributes"].get("firstName") or FIRST
        LAST = t["attributes"].get("lastName") or LAST

# Annulation d'une invitation encore en attente (adresse erronée) : rien d'autre n'est fait.
if os.environ.get("CANCEL", "").strip().lower() in ("1", "oui", "yes", "true"):
    if invite:
        r = call("DELETE", f"/v1/userInvitations/{invite['id']}")
        if "error" in r:
            print("ÉCHEC annulation", r["error"], r["detail"].replace(email, masked(email))[:300])
            raise SystemExit(1)
        print("INVITATION ANNULÉE pour", masked(email))
    elif user:
        print("déjà utilisateur App Store Connect : rien n'est annulé (à retirer à la main dans Utilisateurs et accès)")
    else:
        print("aucune invitation en attente pour cette empreinte")
    raise SystemExit(0)

def sealed_email():
    """L'adresse inconnue d'App Store Connect : remise chiffrée. Le job crée une clé jetable, publie sa clé publique
    sur la branche ci-invite-box, et attend l'adresse chiffrée avec elle (seule sa clé privée, qui ne quitte jamais
    la machine du job, peut la lire). Le dépôt public ne voit qu'un bloc chiffré illisible."""
    import base64
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import padding, rsa
    repo, run, gh = os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_RUN_ID"], os.environ["GH_TOKEN"]
    key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
    pub = key.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)

    def gh_call(method, path, body=None):
        req = urllib.request.Request("https://api.github.com" + path, method=method,
                                     data=json.dumps(body).encode() if body else None,
                                     headers={"Authorization": "Bearer " + gh, "Accept": "application/vnd.github+json"})
        try:
            with urllib.request.urlopen(req) as r:
                return json.loads(r.read() or b"{}")
        except urllib.error.HTTPError as e:
            return {"error": e.code}

    ref = gh_call("GET", f"/repos/{repo}/git/ref/heads/ci-invite-box")
    if "error" in ref:
        main = gh_call("GET", f"/repos/{repo}/git/ref/heads/main")
        gh_call("POST", f"/repos/{repo}/git/refs", {"ref": "refs/heads/ci-invite-box", "sha": main["object"]["sha"]})
    r = gh_call("PUT", f"/repos/{repo}/contents/invite/{run}.pub",
                {"message": "Clé publique jetable", "branch": "ci-invite-box", "content": base64.b64encode(pub).decode()})
    print("clé publique jetable publiée :", "ok" if "error" not in r else r)
    for _ in range(90):
        time.sleep(10)
        f = gh_call("GET", f"/repos/{repo}/contents/invite/{run}.sealed?ref=ci-invite-box")
        if "content" not in f and os.environ.get("GITHUB_REF_NAME"):
            # Ou sur la branche d'où le job a été lancé (le bloc chiffré y est poussé avec git).
            f = gh_call("GET", f"/repos/{repo}/contents/invite/{run}.sealed?ref=" + urllib.parse.quote(os.environ["GITHUB_REF_NAME"], safe=""))
        if "content" in f:
            blob = base64.b64decode(base64.b64decode(f["content"]).strip())
            e = key.decrypt(blob, padding.OAEP(mgf=padding.MGF1(algorithm=hashes.SHA256()), algorithm=hashes.SHA256(),
                                               label=None)).decode().strip()
            if h(e) != WANT:
                print("adresse reçue, mais son empreinte ne correspond pas")
                raise SystemExit(2)
            return e
    print("rien reçu en 15 minutes")
    raise SystemExit(2)


if not email:
    print("adresse inconnue d'App Store Connect : on attend l'adresse chiffrée")
    email = sealed_email()
print("personne :", masked(email), "| utilisateur :", bool(user), "| invitée :", bool(invite), "| testeur :", bool(tester))

# 1. L'invitation App Store Connect (rôle restreint, seulement cette app).
if not user and not invite:
    body = {"data": {"type": "userInvitations",
                     "attributes": {"email": email, "firstName": FIRST, "lastName": LAST, "roles": [ROLE],
                                    "allAppsVisible": False, "provisioningAllowed": False},
                     "relationships": {"visibleApps": {"data": [{"type": "apps", "id": a_} for a_ in APPS]}}}}
    r = call("POST", "/v1/userInvitations", body)
    if "error" in r:
        print("ÉCHEC invitation", r["error"], r["detail"].replace(email, masked(email)))
        raise SystemExit(1)
    print(f"INVITÉE : rôle {ROLE}, apps {', '.join(APPS)} seulement (e-mail d'Apple envoyé à {masked(email)})")
elif invite:
    print("invitation déjà envoyée, en attente d'acceptation (expire le", invite["attributes"].get("expirationDate"), ")")

# 2 et 3, pour chaque app : son groupe interne, puis le testeur une fois l'invitation acceptée.
def one_app(APP):
    # 2. Le groupe interne de l'app (créé s'il n'existe pas), qui reçoit tous les builds.
    group = None
    for g in pages(f"/v1/apps/{APP}/betaGroups?limit=50"):
        if g["attributes"].get("isInternalGroup"):
            group = g
            break
    if not group:
        r = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups",
                                                       "attributes": {"name": "Équipe", "isInternalGroup": True,
                                                                      "hasAccessToAllBuilds": True},
                                                       "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})
        if "error" in r:
            print("ÉCHEC groupe interne", r["error"], r["detail"][:300])
            return
        group = r["data"]
        print("groupe interne créé :", group["attributes"]["name"])
    print("groupe interne :", group["attributes"]["name"], "| tous les builds :", group["attributes"].get("hasAccessToAllBuilds"))

    # 3. Une fois l'invitation acceptée : testeur du groupe interne.
    if not user:
        print("EN ATTENTE : il doit d'abord accepter l'e-mail d'Apple ; relancer ensuite pour l'ajouter au groupe interne.")
        return
    r = call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters",
                                                 "attributes": {"email": email, "firstName": FIRST, "lastName": LAST},
                                                 "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": group["id"]}]}}}})
    if "error" in r and r["error"] != 409:
        print("ÉCHEC ajout au groupe interne", r["error"], r["detail"].replace(email, masked(email))[:300])
        return
    print("TESTEUR INTERNE : ajouté au groupe", group["attributes"]["name"])


if user and not user["attributes"].get("allAppsVisible"):
    have = {x["id"] for x in pages(f"/v1/users/{user['id']}/visibleApps?limit=200")}
    missing = [a_ for a_ in APPS if a_ not in have]
    if missing:
        r = call("POST", f"/v1/users/{user['id']}/relationships/visibleApps", {"data": [{"type": "apps", "id": a_} for a_ in missing]})
        print("accès aux apps :", "ok" if "error" not in r else f"ÉCHEC {r['error']}")
for _a in APPS:
    print("== app", _a)
    one_app(_a)
