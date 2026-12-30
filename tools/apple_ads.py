"""Apple Ads (Search Ads) : lecture et gestion des campagnes.

Entrées : APPLE_ADS_CLIENT_SECRET (secret GitHub, JWT valable 180 jours), MODE (probe | report | create | pause | resume),
          PLAN (JSON des campagnes à créer, voir tools/apple_ads_plan.json), DAYS (période du rapport).
"""
import datetime, json, os, sys, urllib.error, urllib.parse, urllib.request

CID = "SEARCHADS.58f3bbdc-a4ae-4647-bc54-8674d809ee6b"
API = "https://api.searchads.apple.com/api/v5"
MODE = os.environ.get("MODE", "probe")
secret = os.environ["APPLE_ADS_CLIENT_SECRET"].strip()

q = urllib.parse.urlencode({"grant_type": "client_credentials", "client_id": CID, "client_secret": secret, "scope": "searchadsorg"})
tok = json.loads(urllib.request.urlopen(urllib.request.Request("https://appleid.apple.com/auth/oauth2/token?" + q, method="POST",
      headers={"Content-Type": "application/x-www-form-urlencoded"})).read())["access_token"]
ORG = None


def call(method, path, body=None):
    h = {"Authorization": "Bearer " + tok, "Content-Type": "application/json"}
    if ORG: h["X-AP-Context"] = f"orgId={ORG}"
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body is not None else None, headers=h)
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:1500]}


acl = call("GET", "/acls")
print("COMPTES", [(a.get("orgId"), a.get("orgName"), a.get("currency"), a.get("roleNames")) for a in acl.get("data", [])] or acl)
if not acl.get("data"): sys.exit(1)
ORG = acl["data"][0]["orgId"]; CUR = acl["data"][0].get("currency", "EUR")
camps = call("GET", "/campaigns?limit=100").get("data", [])
by_name = {c["name"]: c for c in camps}
print("CAMPAGNES", [(c["id"], c["name"], c["status"], c.get("servingStatus"), c.get("servingStateReasons"), c.get("countriesOrRegions"), (c.get("dailyBudgetAmount") or {}).get("amount")) for c in camps])

if MODE == "probe":
    for name in ("Foldly", "Foldboard"):
        r = call("GET", "/search/apps?query=" + urllib.parse.quote(name) + "&returnOwnedApps=true")
        print("APP", name, [(a.get("adamId"), a.get("appName"), a.get("developerName")) for a in r.get("data", [])][:5] or r)

elif MODE == "create":
    plan = json.loads(os.environ.get("PLAN") or open("tools/apple_ads_plan.json").read())
    for c in plan["campaigns"]:
        if c["name"] in by_name:
            cid = by_name[c["name"]]["id"]
            if call("GET", f"/campaigns/{cid}/adgroups").get("data"):
                print("déjà là :", c["name"]); continue
            print("campagne sans groupe, on complète :", c["name"])
        else:
          r = call("POST", "/campaigns", {"name": c["name"], "adamId": c["adamId"], "countriesOrRegions": c["countries"],
                   "dailyBudgetAmount": {"amount": str(c["daily"]), "currency": CUR}, "adChannelType": "SEARCH",
                 "supplySources": ["APPSTORE_SEARCH_RESULTS"], "billingEvent": "TAPS", "status": "ENABLED"})
          if r.get("error"): print("ÉCHEC campagne", c["name"], r); continue
          cid = r["data"]["id"]; print("ok campagne", c["name"], cid)
        start = (datetime.datetime.utcnow() + datetime.timedelta(minutes=10)).strftime("%Y-%m-%dT%H:%M:%S.000")
        for g in c["groups"]:
            gr = call("POST", f"/campaigns/{cid}/adgroups", {"name": g["name"], "pricingModel": "CPC", "startTime": start,
                      "defaultBidAmount": {"amount": str(g["bid"]), "currency": CUR}, "automatedKeywordsOptIn": bool(g.get("searchMatch")),
                      "status": "ENABLED"})
            if gr.get("error"): print("ÉCHEC groupe", g["name"], gr); continue
            gid = gr["data"]["id"]; print("  ok groupe", g["name"], gid)
            kws = [{"text": k, "matchType": g.get("match", "EXACT"), "bidAmount": {"amount": str(g["bid"]), "currency": CUR}} for k in g.get("keywords", [])]
            if kws:
                kr = call("POST", f"/campaigns/{cid}/adgroups/{gid}/targetingkeywords/bulk", kws)
                print("    mots-clés", len(kws), "ÉCHEC " + str(kr)[:400] if isinstance(kr, dict) and kr.get("error") else "ok")
            neg = [{"text": k, "matchType": "EXACT"} for k in g.get("negatives", [])]
            if neg: print("    négatifs", (lambda x: "ÉCHEC " + str(x)[:300] if isinstance(x, dict) and x.get("error") else "ok")(call("POST", f"/campaigns/{cid}/adgroups/{gid}/negativekeywords/bulk", neg)))

elif MODE == "budget":
    # BUDGETS="Foldly – Marque=3;Foldly – Découverte=1" : nouveau budget par jour de chaque campagne.
    for part in os.environ.get("BUDGETS", "").split(";"):
        if "=" not in part:
            continue
        name, amount = part.rsplit("=", 1)
        c = by_name.get(name.strip())
        if not c:
            print("ÉCHEC campagne introuvable", name)
            continue
        r = call("PUT", f"/campaigns/{c['id']}", {"campaign": {"dailyBudgetAmount": {"amount": amount.strip(), "currency": CUR}}})
        print("budget", name.strip(), "→", amount.strip(), "€/jour", "ÉCHEC " + str(r)[:300] if r.get("error") else "ok")

elif MODE == "tune":
    # 11 nov. : Découverte ne gagnait aucune enchère, et les mots-clés Duo sont peu cherchés.
    disc = by_name.get("Foldly – Découverte")
    if disc:
        for g in call("GET", f"/campaigns/{disc['id']}/adgroups").get("data", []):
            r = call("PUT", f"/campaigns/{disc['id']}/adgroups/{g['id']}", {"defaultBidAmount": {"amount": "1", "currency": CUR}})
            print("enchère Découverte → 1 €", g["name"], "ÉCHEC " + str(r)[:300] if r.get("error") else "ok")
    duo = by_name.get("Foldly – iPhone Duo")
    if duo:
        groups = call("GET", f"/campaigns/{duo['id']}/adgroups").get("data", [])
        gid = next((g["id"] for g in groups if g["name"] == "Large (temps d'écran)"), None)
        if not gid:
            start = (datetime.datetime.utcnow() + datetime.timedelta(minutes=5)).strftime("%Y-%m-%dT%H:%M:%S.000")
            gr = call("POST", f"/campaigns/{duo['id']}/adgroups", {"name": "Large (temps d'écran)", "pricingModel": "CPC", "startTime": start,
                      "defaultBidAmount": {"amount": "0.8", "currency": CUR}, "automatedKeywordsOptIn": False, "status": "ENABLED"})
            if gr.get("error"): print("ÉCHEC groupe large", gr)
            else: gid = gr["data"]["id"]; print("ok groupe large", gid)
        if gid:
            words = ["screen time", "screen time tracker", "phone addiction", "digital detox", "phone habits", "flip phone", "foldable",
                     "temps d'écran", "bildschirmzeit", "tiempo de pantalla", "tempo di utilizzo", "schermtijd", "スクリーンタイム"]
            kws = [{"text": k, "matchType": "BROAD", "bidAmount": {"amount": "0.8", "currency": CUR}} for k in words]
            kr = call("POST", f"/campaigns/{duo['id']}/adgroups/{gid}/targetingkeywords/bulk", kws)
            print("mots-clés larges", len(kws), "ÉCHEC " + str(kr)[:500] if isinstance(kr, dict) and kr.get("error") else "ok")

elif MODE == "tune2":
    # 12 nov. : iPhone Duo n'utilise que la moitié de son budget (enchères trop basses) → enchères +40 % (max 2 €) ;
    # Découverte n'a aucune impression → en pause, son euro passe à Marque (3 → 4 €/jour).
    duo = by_name.get("Foldly – iPhone Duo")
    if duo:
        for g in call("GET", f"/campaigns/{duo['id']}/adgroups").get("data", []):
            old = float((g.get("defaultBidAmount") or {}).get("amount") or 0.8)
            new = round(min(2.0, old * 1.4), 2)
            r = call("PUT", f"/campaigns/{duo['id']}/adgroups/{g['id']}", {"defaultBidAmount": {"amount": str(new), "currency": CUR}})
            print("groupe", g["name"], old, "→", new, "ÉCHEC " + str(r)[:300] if r.get("error") else "ok")
            kws = call("GET", f"/campaigns/{duo['id']}/adgroups/{g['id']}/targetingkeywords?limit=1000").get("data", [])
            upd = []
            for k in kws:
                if k.get("status") == "PAUSED" or k.get("deleted"):
                    continue
                kb = float((k.get("bidAmount") or {}).get("amount") or old)
                upd.append({"id": k["id"], "bidAmount": {"amount": str(round(min(2.0, kb * 1.4), 2)), "currency": CUR}})
            if upd:
                kr = call("PUT", f"/campaigns/{duo['id']}/adgroups/{g['id']}/targetingkeywords/bulk", upd)
                print("  mots-clés", len(upd), "+40 %", "ÉCHEC " + str(kr)[:300] if isinstance(kr, dict) and kr.get("error") else "ok")
    disc = by_name.get("Foldly – Découverte")
    if disc:
        r = call("PUT", f"/campaigns/{disc['id']}", {"campaign": {"status": "PAUSED"}})
        print("Découverte en pause", "ÉCHEC " + str(r)[:300] if r.get("error") else "ok")
    brand = by_name.get("Foldly – Marque")
    if brand:
        r = call("PUT", f"/campaigns/{brand['id']}", {"campaign": {"dailyBudgetAmount": {"amount": "4", "currency": CUR}}})
        print("budget Marque → 4 €/jour", "ÉCHEC " + str(r)[:300] if r.get("error") else "ok")

elif MODE == "tune3":
    # 13 nov. : Duo à 0,72 € par installation pour ~0,30-0,45 $ rapportés par nouvel utilisateur → enchères −30 %
    # (minimum 0,30 €), pour viser ~0,45 € par installation. Marque inchangée.
    duo = by_name.get("Foldly – iPhone Duo")
    if duo:
        for g in call("GET", f"/campaigns/{duo['id']}/adgroups").get("data", []):
            old = float((g.get("defaultBidAmount") or {}).get("amount") or 0.8)
            new = round(max(0.3, old * 0.7), 2)
            r = call("PUT", f"/campaigns/{duo['id']}/adgroups/{g['id']}", {"defaultBidAmount": {"amount": str(new), "currency": CUR}})
            print("groupe", g["name"], old, "→", new, "ÉCHEC " + str(r)[:300] if r.get("error") else "ok")
            kws = call("GET", f"/campaigns/{duo['id']}/adgroups/{g['id']}/targetingkeywords?limit=1000").get("data", [])
            upd = []
            for k in kws:
                if k.get("status") == "PAUSED" or k.get("deleted"):
                    continue
                kb = float((k.get("bidAmount") or {}).get("amount") or old)
                upd.append({"id": k["id"], "bidAmount": {"amount": str(round(max(0.3, kb * 0.7), 2)), "currency": CUR}})
            if upd:
                kr = call("PUT", f"/campaigns/{duo['id']}/adgroups/{g['id']}/targetingkeywords/bulk", upd)
                print("  mots-clés", len(upd), "−30 %", "ÉCHEC " + str(kr)[:300] if isinstance(kr, dict) and kr.get("error") else "ok")

elif MODE == "bids":
    # BUDGETS="Foldboard – Clavier=1.0;Foldboard – Marque=0.8" : enchère par clic (groupes et mots-clés) de chaque campagne.
    for part in os.environ.get("BUDGETS", "").split(";"):
        if "=" not in part:
            continue
        name, amount = [x.strip() for x in part.rsplit("=", 1)]
        c = by_name.get(name)
        if not c:
            print("introuvable", name); continue
        print("campagne", name, c.get("servingStatus"), c.get("servingStateReasons"))
        for g in call("GET", f"/campaigns/{c['id']}/adgroups").get("data", []):
            print("  groupe", g["name"], g.get("servingStatus"), g.get("servingStateReasons"), "enchère", (g.get("defaultBidAmount") or {}).get("amount"), "→", amount)
            r = call("PUT", f"/campaigns/{c['id']}/adgroups/{g['id']}", {"defaultBidAmount": {"amount": amount, "currency": CUR}})
            print("   ", "ÉCHEC " + str(r)[:300] if r.get("error") else "ok")
            kws = call("GET", f"/campaigns/{c['id']}/adgroups/{g['id']}/targetingkeywords?limit=1000").get("data", [])
            upd = [{"id": k["id"], "bidAmount": {"amount": amount, "currency": CUR}} for k in kws if k.get("status") != "PAUSED" and not k.get("deleted")]
            for k in kws[:3]:
                print("    mot-clé", k.get("text"), k.get("status"), (k.get("bidAmount") or {}).get("amount"))
            if upd:
                kr = call("PUT", f"/campaigns/{c['id']}/adgroups/{g['id']}/targetingkeywords/bulk", upd)
                print("    mots-clés", len(upd), "→", amount, "ÉCHEC " + str(kr)[:300] if isinstance(kr, dict) and kr.get("error") else "ok")

elif MODE == "scale":
    # BUDGETS="Foldly – iPhone Duo=1.2" : enchères (groupes et mots-clés) multipliées par ce facteur, entre 0,30 et 2 €.
    for part in os.environ.get("BUDGETS", "").split(";"):
        if "=" not in part:
            continue
        name, factor = [x.strip() for x in part.rsplit("=", 1)]
        f = float(factor)
        c = by_name.get(name)
        if not c:
            print("introuvable", name); continue
        print("campagne", name, c.get("servingStatus"), "facteur", f)
        for g in call("GET", f"/campaigns/{c['id']}/adgroups").get("data", []):
            old = float((g.get("defaultBidAmount") or {}).get("amount") or 0.8)
            new = round(max(0.3, min(2.0, old * f)), 2)
            r = call("PUT", f"/campaigns/{c['id']}/adgroups/{g['id']}", {"defaultBidAmount": {"amount": str(new), "currency": CUR}})
            print("  groupe", g["name"], old, "→", new, "ÉCHEC " + str(r)[:300] if r.get("error") else "ok")
            kws = call("GET", f"/campaigns/{c['id']}/adgroups/{g['id']}/targetingkeywords?limit=1000").get("data", [])
            upd = []
            for k in kws:
                if k.get("status") == "PAUSED" or k.get("deleted"):
                    continue
                kb = float((k.get("bidAmount") or {}).get("amount") or old)
                nb = round(max(0.3, min(2.0, kb * f)), 2)
                upd.append({"id": k["id"], "bidAmount": {"amount": str(nb), "currency": CUR}})
                print("    mot-clé", k.get("text"), kb, "→", nb)
            if upd:
                kr = call("PUT", f"/campaigns/{c['id']}/adgroups/{g['id']}/targetingkeywords/bulk", upd)
                print("  mots-clés", len(upd), "ÉCHEC " + str(kr)[:300] if isinstance(kr, dict) and kr.get("error") else "ok")

elif MODE == "kwtrim":
    # 18 nov. : baisse les enchères des mots-clés chers d'une campagne (BUDGETS="Foldly – iPhone Duo"), sur les DAYS derniers jours :
    # au moins 2 € dépensés et aucune installation → enchère ÷ 2 ; coût par installation au-dessus de 0,90 € → enchère −25 %. Minimum 0,30 €.
    days = int(os.environ.get("DAYS", "7"))
    end = datetime.date.today(); start = end - datetime.timedelta(days=days - 1)
    for name in [n.split("=")[0].strip() for n in os.environ.get("BUDGETS", "").split(";") if n.strip()]:
        c = by_name.get(name)
        if not c:
            print("introuvable", name); continue
        r = call("POST", f"/reports/campaigns/{c['id']}/keywords", {"startTime": str(start), "endTime": str(end), "granularity": None,
                 "selector": {"orderBy": [{"field": "localSpend", "sortOrder": "DESCENDING"}], "pagination": {"offset": 0, "limit": 1000}},
                 "returnRowTotals": True, "returnRecordsWithNoMetrics": False})
        if r.get("error"):
            print("rapport mots-clés ÉCHEC", str(r)[:400]); continue
        changes = {}
        for row in r.get("data", {}).get("reportingDataResponse", {}).get("row", []):
            m, t = row.get("metadata", {}), row.get("total", {})
            spend = float((t.get("localSpend") or {}).get("amount") or 0)
            inst = int(t.get("totalInstalls", t.get("installs")) or 0)
            bid = float((m.get("bidAmount") or {}).get("amount") or 0)
            cpi = spend / inst if inst else None
            verdict = "garde"
            if bid and spend >= 2 and inst == 0:
                nb = round(max(0.3, bid * 0.5), 2); verdict = f"÷2 → {nb}"
            elif bid and cpi is not None and cpi > 0.9:
                nb = round(max(0.3, bid * 0.75), 2); verdict = f"−25 % → {nb}"
            else:
                nb = None
            print(f"  {m.get('keyword')!r} [{m.get('matchType')}] dépensé {spend:.2f} · installs {inst} · coût/install {('%.2f' % cpi) if cpi else '—'} · enchère {bid} · {verdict}")
            if nb is not None and nb < bid:
                changes.setdefault(m.get("adGroupId"), []).append({"id": m.get("keywordId"), "bidAmount": {"amount": str(nb), "currency": CUR}})
        for gid, upd in changes.items():
            kr = call("PUT", f"/campaigns/{c['id']}/adgroups/{gid}/targetingkeywords/bulk", upd)
            print("  groupe", gid, len(upd), "mot(s)-clé(s) baissé(s)", "ÉCHEC " + str(kr)[:300] if isinstance(kr, dict) and kr.get("error") else "ok")
        if not changes:
            print("  aucun mot-clé à baisser")

elif MODE == "kwadd":
    # Ajoute des mots-clés exacts au groupe actif d'UNE campagne déjà active : BUDGETS="Campagne=mot 1,mot 2". L'enchère est celle du groupe.
    # Ne touche ni au budget, ni aux dates, ni à l'état d'aucune campagne (le mode duo, lui, réactiverait aussi Foldly – Duo).
    name, _, words = os.environ.get("BUDGETS", "").partition("=")
    c = by_name.get(name.strip())
    if not c or c.get("status") != "ENABLED":
        raise SystemExit(f"ÉCHEC campagne introuvable ou en pause : {name}")
    live = [g for g in call("GET", f"/campaigns/{c['id']}/adgroups?limit=100").get("data", []) if not g.get("deleted") and g.get("status") == "ENABLED"]
    if len(live) != 1:
        raise SystemExit(f"ÉCHEC il faut un seul groupe actif, il y en a {len(live)}")
    g = live[0]; base = f"/campaigns/{c['id']}/adgroups/{g['id']}/targetingkeywords"
    have = {k.get("text") for k in call("GET", base + "?limit=1000").get("data", []) if not k.get("deleted")}
    todo = [w for w in dict.fromkeys(x.strip().lower() for x in words.split(",")) if w and w not in have]
    if todo:
        r = call("POST", base + "/bulk", [{"text": w, "matchType": "EXACT", "bidAmount": g["defaultBidAmount"]} for w in todo])
        if isinstance(r, dict) and r.get("error"):
            raise SystemExit("ÉCHEC ajout " + str(r)[:500])
    for k in call("GET", base + "?limit=1000").get("data", []):
        if not k.get("deleted"):
            print("MOT-CLÉ", "(nouveau)" if k.get("text") in todo else "", repr(k.get("text")), k.get("matchType"), k.get("status"), (k.get("bidAmount") or {}).get("amount"))

elif MODE == "kwreport":
    # Lecture seule : ce que chaque mot-clé a coûté et rapporté sur les DAYS derniers jours (BUDGETS="Campagne A;Campagne B").
    days = int(os.environ.get("DAYS", "7"))
    end = datetime.date.today(); start = end - datetime.timedelta(days=days - 1)
    for name in [n.split("=")[0].strip() for n in os.environ.get("BUDGETS", "").split(";") if n.strip()]:
        c = by_name.get(name)
        if not c:
            print("introuvable", name); continue
        print("MOTS-CLÉS", name, start, "→", end)
        r = call("POST", f"/reports/campaigns/{c['id']}/keywords", {"startTime": str(start), "endTime": str(end), "granularity": None,
                 "selector": {"orderBy": [{"field": "localSpend", "sortOrder": "DESCENDING"}], "pagination": {"offset": 0, "limit": 1000}},
                 "returnRowTotals": True, "returnRecordsWithNoMetrics": True})
        if r.get("error"):
            print("  rapport mots-clés ÉCHEC", str(r)[:400]); continue
        for row in r.get("data", {}).get("reportingDataResponse", {}).get("row", []):
            m, t = row.get("metadata", {}), row.get("total", {})
            print(f"  {m.get('keyword')!r} [{m.get('matchType')}] {m.get('keywordStatus')} · dépensé {(t.get('localSpend') or {}).get('amount')} · impressions {t.get('impressions')}"
                  f" · appuis {t.get('taps')} · installations {t.get('totalInstalls', t.get('installs'))} · enchère {(m.get('bidAmount') or {}).get('amount')}")
        r = call("POST", f"/reports/campaigns/{c['id']}/adgroups", {"startTime": str(start), "endTime": str(end), "granularity": None,
                 "groupBy": ["countryOrRegion"], "selector": {"orderBy": [{"field": "localSpend", "sortOrder": "DESCENDING"}], "pagination": {"offset": 0, "limit": 1000}},
                 "returnRowTotals": True, "returnRecordsWithNoMetrics": False})
        if r.get("error"):
            print("  rapport par pays ÉCHEC", str(r)[:300]); continue
        for row in r.get("data", {}).get("reportingDataResponse", {}).get("row", []):
            m, t = row.get("metadata", {}), row.get("total", {})
            print(f"  pays {m.get('countryOrRegion')} ({m.get('adGroupName')}) · dépensé {(t.get('localSpend') or {}).get('amount')} · impressions {t.get('impressions')}"
                  f" · appuis {t.get('taps')} · installations {t.get('totalInstalls', t.get('installs'))}")

elif MODE == "relaunch":
    # BUDGETS="Foldly – Marque=2;Foldly – Découverte=5" et DAYS=5 : relance ces campagnes pour DAYS jours avec ce budget par jour,
    # avec un plafond strict : les groupes s'arrêtent tout seuls dans DAYS jours.
    days = int(os.environ.get("DAYS", "5"))
    spent = {}
    r = call("POST", "/reports/campaigns", {"startTime": "2026-09-01", "endTime": str(datetime.date.today()), "granularity": None,
             "selector": {"orderBy": [{"field": "localSpend", "sortOrder": "DESCENDING"}], "pagination": {"offset": 0, "limit": 100}},
             "returnRowTotals": True, "returnRecordsWithNoMetrics": True})
    if r.get("error"):
        print("ÉCHEC rapport des dépenses", str(r)[:400]); sys.exit(1)
    for row in r.get("data", {}).get("reportingDataResponse", {}).get("row", []):
        spent[row["metadata"]["campaignId"]] = float((row.get("total", {}).get("localSpend") or {}).get("amount") or 0)
    end = (datetime.datetime.utcnow() + datetime.timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%S.000")
    total = 0.0
    for part in os.environ.get("BUDGETS", "").split(";"):
        if "=" not in part:
            continue
        name, daily = [x.strip() for x in part.rsplit("=", 1)]
        c = by_name.get(name)
        if not c:
            print("ÉCHEC campagne introuvable", name); continue
        cap = round(spent.get(c["id"], 0.0) + float(daily) * days, 2)
        total += float(daily) * days
        for g in call("GET", f"/campaigns/{c['id']}/adgroups").get("data", []):
            if g.get("deleted"):
                continue
            gr = call("PUT", f"/campaigns/{c['id']}/adgroups/{g['id']}", {"endTime": end})
            print("  groupe", g["name"], g.get("status"), "fin", end, "ÉCHEC " + str(gr)[:300] if gr.get("error") else "ok")
        # Le budget total d'une campagne n'existe pas sur ce compte (LIFETIME_BUDGET_NOT_SUPPORTED) : le plafond tient par
        # le budget par jour et la fin des groupes.
        r = call("PUT", f"/campaigns/{c['id']}", {"campaign": {"dailyBudgetAmount": {"amount": daily, "currency": CUR}, "status": "ENABLED"}})
        print(name, "→", daily, "€/jour ·", f"déjà dépensé {spent.get(c['id'], 0.0):.2f} €", "· ÉCHEC " + str(r)[:400] if r.get("error") else "· relancée")
    print(f"BUDGET MAXIMUM DE LA RELANCE : {total:.2f} € sur {days} jours")
    for c in call("GET", "/campaigns?limit=100").get("data", []):
        print("  état", c["name"], c["status"], c.get("servingStatus"), c.get("servingStateReasons"),
              (c.get("dailyBudgetAmount") or {}).get("amount"), "€/jour · total", (c.get("budgetAmount") or {}).get("amount"))

elif MODE in ("noel", "etat", "duo"):
    # Test de Noël de Foldly (24 déc. → 1er janv., heure de Paris) : une campagne aux États-Unis sur quatre mots-clés exacts,
    # et Marque relancée à petit budget. Les groupes commencent et s'arrêtent tout seuls chez Apple ; le garde-fou (mode guard)
    # ajoute le plafond de dépense. « etat » ne fait que lire. On peut relancer « noel » sans risque : rien n'est créé deux fois.
    START, END = "2026-12-23T23:00:00.000", "2027-01-01T23:00:00.000"   # UTC
    TEST = {"name": "Foldly – Noël (US)", "daily": "3.5", "group": "Noël (exact)", "bid": "0.25",
            "keywords": ["fold counter", "hinge counter", "fold tracker", "iphone duo"]}
    BRAND = {"name": "Foldly – Marque", "daily": "1", "group": "Marque (Noël)", "bid": "0.3", "keywords": ["foldly"]}
    # Tests du 27 déc. au 3 janv. (7 jours, lancés à la demande sans attendre la fin de la promo de Foldly) :
    #  - Foldly : mêmes mots-clés exacts que le test de Noël, enchère à 0,60 € au lieu de 0,25 € (il ne s'affichait presque pas),
    #    dans les sept pays où l'app est la plus téléchargée (la Chine exclue : Apple y demande un dossier à part) ;
    #  - RetroFold : petit test sur son nom et les recherches de jeux pour le Duo, dans les cinq pays où un téléchargement rapporte le plus.
    # Les groupes commencent et s'arrêtent tout seuls chez Apple ; le garde-fou (mode guard) plafonne la dépense.
    DUO = [{"name": "Foldly – Duo (janvier)", "adam": 6827349081, "daily": "5", "group": "Duo (27 déc.)", "bid": "0.6",
            "countries": ["US", "GB", "DE", "JP", "FR", "AU", "CA"],
            # 27 déc. au soir : « iphone duo » prenait 91 % de la dépense sans aucune installation (8 appuis) : mis en pause.
            "keywords": ["fold counter", "hinge counter", "fold tracker"], "paused": ["iphone duo"]},
           {"name": "RetroFold – Duo", "adam": 6836120890, "daily": "2", "group": "Duo (27 déc.)", "bid": "0.3",
            "countries": ["US", "GB", "DE", "CA", "AU"],
            # 27 déc. au soir : l'app ne s'adresse pas qu'au Duo, on ajoute les recherches de jeux rétro (même enchère, même budget).
            "keywords": ["retrofold", "retro fold", "iphone duo games", "duo games", "foldable games", "fold games",
                         "retro games", "retro console", "retro arcade", "pocket console", "handheld console", "8 bit games",
                         "classic games", "arcade games", "snake game", "brick breaker", "retro spiele",
                         "switch", "nintendo switch"]}]
    if MODE == "duo":
        START, END = "2026-12-27T02:00:00.000", "2027-01-03T02:00:00.000"   # UTC
    ok = True

    def groups_of(cid):
        return [g for g in call("GET", f"/campaigns/{cid}/adgroups?limit=100").get("data", []) if not g.get("deleted")]

    def show(c):
        print("campagne", c["name"], c["status"], c.get("servingStatus"), c.get("servingStateReasons"), c.get("countriesOrRegions"),
              (c.get("dailyBudgetAmount") or {}).get("amount"), "€/jour")
        for g in groups_of(c["id"]):
            print("  groupe", repr(g["name"]), g.get("status"), g.get("servingStatus"), g.get("servingStateReasons"), "début", g.get("startTime"),
                  "fin", g.get("endTime"), "enchère", (g.get("defaultBidAmount") or {}).get("amount"), "search match", g.get("automatedKeywordsOptIn"))
            for k in call("GET", f"/campaigns/{c['id']}/adgroups/{g['id']}/targetingkeywords?limit=1000").get("data", []):
                if not k.get("deleted"):
                    print("    mot-clé", repr(k.get("text")), k.get("matchType"), k.get("status"), (k.get("bidAmount") or {}).get("amount"))

    def group(cid, spec):
        """Le groupe daté de l'opération : créé s'il manque, avec ses mots-clés exacts."""
        global ok
        g = next((x for x in groups_of(cid) if x["name"] == spec["group"]), None)
        if g:
            print("  groupe déjà là :", spec["group"]); gid = g["id"]
        else:
            gr = call("POST", f"/campaigns/{cid}/adgroups", {"name": spec["group"], "pricingModel": "CPC", "startTime": START, "endTime": END,
                      "defaultBidAmount": {"amount": spec["bid"], "currency": CUR}, "automatedKeywordsOptIn": False, "status": "ENABLED"})
            if gr.get("error"):
                print("  ÉCHEC groupe", spec["group"], gr); ok = False; return None
            gid = gr["data"]["id"]; print("  ok groupe", spec["group"], gid)
        have = {k.get("text") for k in call("GET", f"/campaigns/{cid}/adgroups/{gid}/targetingkeywords?limit=1000").get("data", []) if not k.get("deleted")}
        kws = [{"text": k, "matchType": "EXACT", "bidAmount": {"amount": spec["bid"], "currency": CUR}} for k in spec["keywords"] if k not in have]
        if kws:
            kr = call("POST", f"/campaigns/{cid}/adgroups/{gid}/targetingkeywords/bulk", kws)
            bad = isinstance(kr, dict) and kr.get("error")
            print("    mots-clés", len(kws), "ÉCHEC " + str(kr)[:500] if bad else "ok")
            if bad: ok = False
        return gid

    if MODE == "noel":
        # 1. La campagne du test : créée en pause, activée seulement quand son groupe daté et ses mots-clés sont en place.
        t = by_name.get(TEST["name"])
        if not t:
            r = call("POST", "/campaigns", {"name": TEST["name"], "adamId": 6827349081, "countriesOrRegions": ["US"],
                     "dailyBudgetAmount": {"amount": TEST["daily"], "currency": CUR}, "adChannelType": "SEARCH",
                     "supplySources": ["APPSTORE_SEARCH_RESULTS"], "billingEvent": "TAPS", "status": "PAUSED"})
            if r.get("error"):
                print("ÉCHEC campagne", TEST["name"], r); ok = False
            else:
                t = r["data"]; print("ok campagne", TEST["name"], t["id"])
        todo = [(t, TEST)] if t else []
        # 2. Marque : seul le groupe daté doit servir. Les anciens groupes sont mis en pause avant d'activer la campagne.
        b = by_name.get(BRAND["name"])
        if not b:
            print("ÉCHEC campagne introuvable", BRAND["name"]); ok = False
        else:
            todo.append((b, BRAND))
        for c, spec in todo:
            print("—", spec["name"])
            gid = group(c["id"], spec)
            if not gid:
                continue
            clean = True
            for g in groups_of(c["id"]):
                if g["id"] != gid and g.get("status") != "PAUSED":
                    pr = call("PUT", f"/campaigns/{c['id']}/adgroups/{g['id']}", {"status": "PAUSED"})
                    print("  ancien groupe en pause :", g["name"], "ÉCHEC " + str(pr)[:300] if pr.get("error") else "ok")
                    if pr.get("error"): clean = False
            fresh = next((x for x in groups_of(c["id"]) if x["id"] == gid), {})
            if not clean or fresh.get("endTime") is None or (fresh.get("startTime") or "")[:13] != START[:13]:
                print("  PAS ACTIVÉE : groupe daté non conforme", fresh.get("startTime"), fresh.get("endTime")); ok = False; continue
            r = call("PUT", f"/campaigns/{c['id']}", {"campaign": {"dailyBudgetAmount": {"amount": spec["daily"], "currency": CUR}, "status": "ENABLED"}})
            print("  activée à", spec["daily"], "€/jour", "ÉCHEC " + str(r)[:400] if r.get("error") else "ok")
            if r.get("error"): ok = False
    if MODE == "duo":
        # Chaque campagne est créée en pause, puis activée seulement quand son seul groupe actif est le groupe daté.
        # On peut relancer ce mode sans risque : rien n'est créé deux fois.
        for spec in DUO:
            print("—", spec["name"])
            t = by_name.get(spec["name"])
            if not t:
                r = call("POST", "/campaigns", {"name": spec["name"], "adamId": spec["adam"], "countriesOrRegions": spec["countries"],
                         "dailyBudgetAmount": {"amount": spec["daily"], "currency": CUR}, "adChannelType": "SEARCH",
                         "supplySources": ["APPSTORE_SEARCH_RESULTS"], "billingEvent": "TAPS", "status": "PAUSED"})
                if r.get("error"):
                    print("ÉCHEC campagne", spec["name"], r); ok = False; continue
                t = r["data"]; print("ok campagne", spec["name"], t["id"])
            gid = group(t["id"], spec)
            if not gid:
                continue
            stop = [{"id": k["id"], "status": "PAUSED"} for k in call("GET", f"/campaigns/{t['id']}/adgroups/{gid}/targetingkeywords?limit=1000").get("data", [])
                    if k.get("text") in spec.get("paused", []) and k.get("status") != "PAUSED" and not k.get("deleted")]
            if stop:
                kr = call("PUT", f"/campaigns/{t['id']}/adgroups/{gid}/targetingkeywords/bulk", stop)
                bad = isinstance(kr, dict) and kr.get("error")
                print("  mots-clés mis en pause :", spec["paused"], "ÉCHEC " + str(kr)[:300] if bad else "ok")
                if bad: ok = False
            clean = True
            for g in groups_of(t["id"]):
                if g["id"] != gid and g.get("status") != "PAUSED":
                    pr = call("PUT", f"/campaigns/{t['id']}/adgroups/{g['id']}", {"status": "PAUSED"})
                    print("  autre groupe en pause :", g["name"], "ÉCHEC " + str(pr)[:300] if pr.get("error") else "ok")
                    if pr.get("error"): clean = False
            fresh = next((x for x in groups_of(t["id"]) if x["id"] == gid), {})
            if not clean or (fresh.get("startTime") or "")[:13] != START[:13] or (fresh.get("endTime") or "")[:13] != END[:13]:
                print("  PAS ACTIVÉE : groupe daté non conforme", fresh.get("startTime"), fresh.get("endTime")); ok = False; continue
            if sorted(t.get("countriesOrRegions") or []) != sorted(spec["countries"]):
                print("  PAS ACTIVÉE : pays non conformes", t.get("countriesOrRegions")); ok = False; continue
            r = call("PUT", f"/campaigns/{t['id']}", {"campaign": {"dailyBudgetAmount": {"amount": spec["daily"], "currency": CUR}, "status": "ENABLED"}})
            print("  activée à", spec["daily"], "€/jour", "ÉCHEC " + str(r)[:400] if r.get("error") else "ok")
            if r.get("error"): ok = False
    print("ÉTAT")
    for c in call("GET", "/campaigns?limit=100").get("data", []):
        if c["name"].startswith(("Foldly", "RetroFold")):
            show(c)
    print("RÉSULTAT", MODE, "ok" if ok else "À REVOIR")

elif MODE == "guard":
    # Garde-fou d'une relance (lancé toutes les heures) : BUDGETS="Foldly – Marque;…", LIMIT (€), SINCE (date UTC du début),
    # UNTIL (fin, UTC). Si la dépense depuis SINCE atteint LIMIT, ou à la fin, ces campagnes passent en pause.
    # En dehors de la relance (plus de 12 h après la fin), il ne touche à rien.
    names = [n.split("=")[0].strip() for n in os.environ.get("BUDGETS", "").split(";") if n.strip()]
    limit = float(os.environ["LIMIT"]); since = os.environ["SINCE"]
    until = datetime.datetime.strptime(os.environ["UNTIL"], "%Y-%m-%dT%H:%M")
    now = datetime.datetime.utcnow()
    if now > until + datetime.timedelta(hours=12):
        print("relance terminée depuis plus de 12 h : rien à faire"); sys.exit(0)
    r = call("POST", "/reports/campaigns", {"startTime": since, "endTime": str(now.date()), "granularity": None, "timeZone": "UTC",
             "selector": {"orderBy": [{"field": "localSpend", "sortOrder": "DESCENDING"}], "pagination": {"offset": 0, "limit": 100}},
             "returnRowTotals": True, "returnRecordsWithNoMetrics": True})
    if r.get("error"):
        print("ÉCHEC rapport", str(r)[:400])
    spend = 0.0
    for row in r.get("data", {}).get("reportingDataResponse", {}).get("row", []):
        if row["metadata"].get("campaignName") in names:
            v = float((row.get("total", {}).get("localSpend") or {}).get("amount") or 0)
            spend += v
            print(f"  {row['metadata']['campaignName']} : {v:.2f} € depuis le {since}")
    print(f"DÉPENSE DE LA RELANCE : {spend:.2f} € (plafond {limit:.2f} €, fin {until} UTC)")
    # Rapport illisible : par prudence, on arrête aussi.
    if spend >= limit or now >= until or r.get("error"):
        for c in camps:
            if c["name"] in names and c["status"] != "PAUSED":
                pr = call("PUT", f"/campaigns/{c['id']}", {"campaign": {"status": "PAUSED"}})
                print("PAUSE", c["name"], "ÉCHEC " + str(pr)[:300] if pr.get("error") else "ok")

elif MODE in ("pause", "resume"):
    # Avec « budgets » (noms séparés par ;) : seulement ces campagnes. Sans : toutes.
    only = [n.split("=")[0].strip() for n in os.environ.get("BUDGETS", "").split(";") if n.strip()]
    for c in camps:
        if only and c["name"] not in only:
            continue
        r = call("PUT", f"/campaigns/{c['id']}", {"campaign": {"status": "PAUSED" if MODE == "pause" else "ENABLED"}})
        print(c["name"], "ÉCHEC" if r.get("error") else MODE)

if MODE in ("report", "create", "probe", "tune", "tune2", "tune3", "budget") and camps:
    days = int(os.environ.get("DAYS", "7"))
    end = datetime.date.today(); start = end - datetime.timedelta(days=days - 1)
    r = call("POST", "/reports/campaigns", {"startTime": str(start), "endTime": str(end), "granularity": None,
             "selector": {"orderBy": [{"field": "localSpend", "sortOrder": "DESCENDING"}], "pagination": {"offset": 0, "limit": 100}},
             "returnRowTotals": True, "returnRecordsWithNoMetrics": True})
    rows = r.get("data", {}).get("reportingDataResponse", {}).get("row", [])
    print(f"RAPPORT {start} → {end}")
    for row in rows:
        m, t = row.get("metadata", {}), row.get("total", {})
        print(f"  {m.get('campaignName')}: dépensé {t.get('localSpend', {}).get('amount')} · impressions {t.get('impressions')} · appuis {t.get('taps')} · installations {t.get('totalInstalls', t.get('installs'))} · coût/install {t.get('totalAvgCPI', t.get('avgCPA', {})).get('amount') if isinstance(t.get('totalAvgCPI', t.get('avgCPA')), dict) else ''}")
    if r.get("error"): print("rapport :", r)
