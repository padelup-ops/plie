"""RÉSERVE : crée le groupe de test interne de TestFlight et y met son seul testeur.

Se relance sans risque : ce qui existe déjà est gardé. N'invite personne dans l'équipe et ne donne aucun accès.
Le dépôt et le journal sont publics : le testeur est désigné par l'empreinte SHA-256 de son adresse, jamais affichée.
"""
import hashlib
import sys

from asc import APPLE_ID, call

GROUP = "Interne"
TESTER = "05b009b7b8a9fad865d78a79644f288f8e3441e2ffea08320ffc1b1ad921e903"


def rows(path):
    answer = call("GET", path)
    if "error" in answer:
        sys.exit(f"ÉCHEC  lecture de {path.split('?')[0].split('/')[-1]} : {answer['error']}")
    return answer.get("data", [])


def is_tester(mail):
    return hashlib.sha256((mail or "").strip().lower().encode()).hexdigest() == TESTER


def done(what, answer, mail=None):
    if "error" in answer:
        detail = answer["detail"].replace(mail, "…") if mail else answer["detail"]
        sys.exit(f"ÉCHEC  {what} : {answer['error']} {detail[:300]}")
    print("ok    ", what)
    return answer


group = next((g for g in rows(f"/v1/apps/{APPLE_ID}/betaGroups?limit=50") if g["attributes"].get("isInternalGroup")), None)
if group:
    print("ok     groupe interne déjà là :", group["attributes"]["name"])
else:
    group = done(f"groupe interne « {GROUP} » créé", call("POST", "/v1/betaGroups", {"data": {
        "type": "betaGroups", "attributes": {"name": GROUP, "isInternalGroup": True, "hasAccessToAllBuilds": True},
        "relationships": {"app": {"data": {"type": "apps", "id": APPLE_ID}}}}}))["data"]
members = f"/v1/betaGroups/{group['id']}/betaTesters?limit=200"

if not any(is_tester(t["attributes"].get("email")) for t in rows(members)):
    # Un testeur interne est forcément un membre de l'équipe App Store Connect.
    user = next((u for u in rows("/v1/users?limit=200") if is_tester(u["attributes"].get("username"))), None)
    if not user:
        waiting = any(is_tester(i["attributes"].get("email")) for i in rows("/v1/userInvitations?limit=200"))
        sys.exit("RESTE  cette adresse n'est pas membre de l'équipe App Store Connect"
                 + (" : son invitation attend d'être acceptée" if waiting else ""))
    who = user["attributes"]
    if not who.get("allAppsVisible") and all(a["id"] != APPLE_ID for a in rows(f"/v1/users/{user['id']}/visibleApps?limit=200")):
        sys.exit("RESTE  ce membre de l'équipe n'a pas accès à Réserve")
    mail = who["username"]
    answer = call("POST", "/v1/betaTesters", {"data": {
        "type": "betaTesters", "attributes": {"email": mail, "firstName": who.get("firstName"), "lastName": who.get("lastName")},
        "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": group["id"]}]}}}})
    done("testeur ajouté", answer, mail)

found = rows(members)
if not any(is_tester(t["attributes"].get("email")) for t in found):
    sys.exit("ÉCHEC  le testeur n'apparaît pas dans le groupe")
print("ok     le testeur est dans le groupe | nombre de testeurs :", len(found),
      "| reçoit tous les envois :", group["attributes"].get("hasAccessToAllBuilds"))
for build in rows(f"/v1/builds?filter[app]={APPLE_ID}&sort=-uploadedDate&limit=1"):
    detail = call("GET", f"/v1/builds/{build['id']}/buildBetaDetail").get("data") or {}
    print("       dernier envoi :", build["attributes"].get("version"), build["attributes"].get("processingState"),
          "| pour le groupe interne :", detail.get("attributes", {}).get("internalBuildState"))
if len(found) != 1:
    sys.exit("RESTE  le groupe contient d'autres personnes : à regarder, rien n'a été retiré")
