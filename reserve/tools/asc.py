"""Un appel à l'API App Store Connect. Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY."""
import json
import os
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "com.padelup.reserve"
APPLE_ID = "6853281349"


def call(method, path, body=None):
    """En cas de refus, la réponse porte « error » (et « detail ») au lieu de « data »."""
    token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600,
                        "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                       headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    request = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                     headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=30) as answer:
            raw = answer.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as error:
        try:
            errors = json.loads(error.read())["errors"]
            # Apple range souvent la vraie raison dans les erreurs associées.
            errors += [one for e in errors for some in ((e.get("meta") or {}).get("associatedErrors") or {}).values() for one in some]
            detail = " / ".join(f"{e.get('code')} : {e.get('detail')}" for e in errors)
        except (ValueError, KeyError):
            detail = ""
        return {"error": error.code, "detail": detail}
    except (urllib.error.URLError, TimeoutError) as error:
        return {"error": str(error), "detail": ""}
