"""Analyse locale de l'export déchiffré des ventes (clapet-sales.yml). Rien ici ne contient de chiffre.
Usage : python3 sales_analyse.py <dossier> [apercu|bilan|fiscal|foldly|foldly2|taux|plus|fb]"""
import collections
import csv
import datetime
import os
import sys

D = sys.argv[1]
CMD = sys.argv[2] if len(sys.argv) > 2 else "apercu"
# Taux approximatifs vers l'euro (décembre 2026 inconnu : ordres de grandeur, à remplacer si besoin)
FX = {"EUR": 1.0, "USD": 0.86, "GBP": 1.15, "CAD": 0.62, "AUD": 0.57, "JPY": 0.0056, "CNY": 0.12, "CHF": 1.07,
      "SEK": 0.091, "NOK": 0.086, "DKK": 0.134, "PLN": 0.235, "CZK": 0.041, "HUF": 0.0026, "RON": 0.197, "BGN": 0.511,
      "TRY": 0.02, "BRL": 0.16, "MXN": 0.047, "INR": 0.0097, "KRW": 0.0006, "TWD": 0.027, "HKD": 0.11, "SGD": 0.67,
      "THB": 0.027, "MYR": 0.21, "IDR": 0.000052, "PHP": 0.0147, "VND": 0.000033, "SAR": 0.229, "AED": 0.234,
      "ILS": 0.26, "ZAR": 0.05, "NZD": 0.5, "CLP": 0.0009, "COP": 0.00023, "PEN": 0.25, "EGP": 0.017, "NGN": 0.0006,
      "KZT": 0.0017, "PKR": 0.003, "QAR": 0.236, "TZS": 0.00035, "RUB": 0.011}


def load(name):
    p = os.path.join(D, name + ".tsv")
    if not os.path.exists(p):
        return []
    rows, head = [], None
    with open(p, encoding="utf-8") as f:
        for line in f:
            c = line.rstrip("\n").split("\t")
            if c[0] == "report_date":
                head = [h.strip() for h in c]
                continue
            rows.append(dict(zip(head, c)))
    return rows


def num(x):
    try:
        return float(x or 0)
    except ValueError:
        return 0.0


def eur(amount, cur):
    if cur not in FX:
        MISSING[cur] += abs(amount)
        return 0.0
    return amount * FX[cur]


MISSING = collections.Counter()
sales = load("sales")

if CMD == "apercu":
    for n in ("sales", "subscription", "subscription_event", "subscriber", "offer_code"):
        r = load(n)
        print(n, len(r), "lignes", "| colonnes :", ", ".join(r[0].keys()) if r else "-")
        if r:
            print("   du", min(x["report_date"] for x in r), "au", max(x["report_date"] for x in r))
    print(open(os.path.join(D, "LISEZ-MOI.txt")).read())
    c = collections.Counter()
    for r in sales:
        c[(r["Title"], r["SKU"], r["Product Type Identifier"], r.get("Parent Identifier", ""))] += int(num(r["Units"]))
    for k, v in sorted(c.items(), key=lambda kv: -abs(kv[1])):
        print(v, k)
    print("devises :", collections.Counter(r["Currency of Proceeds"] for r in sales))

APP = {"clapet-001": "Foldly", "foldboard": "Foldboard", "retrofold": "RetroFold", "plie-001": "Origamo",
       "pince-001": "Peekaclaw", "allonoel": "Allô Père Noël", "com.padelup.padelup-new": "PadelUp",
       "foldpad-001": "Foldpad", "lucarne-001": "Lucarne", "pichenette": "Punching"}


def app_of(r):
    p = r.get("Parent Identifier", "").strip()
    return APP.get(p or r["SKU"].strip(), p or r["SKU"].strip())


def kind(r):
    t = r["Product Type Identifier"].strip()
    if t in ("1", "1F", "1T", "F1"):
        return "dl"
    if t in ("3", "3F"):
        return "redl"
    if t in ("7", "7F", "7T", "F7"):
        return "maj"
    if t.startswith("IA"):
        return "iap"
    return t


def rev(r):
    return eur(num(r["Units"]) * num(r["Developer Proceeds"]), r["Currency of Proceeds"].strip() or "EUR")


if CMD == "bilan":
    last = max(r["report_date"] for r in sales)
    L = datetime.date.fromisoformat(last)
    def span(a, b):
        out = collections.defaultdict(lambda: [0, 0, 0.0, 0.0])   # dl, achats, revenu, revenu app payante
        for r in sales:
            d = datetime.date.fromisoformat(r["report_date"])
            if a <= d <= b:
                o = out[app_of(r)]
                k = kind(r)
                if k == "dl":
                    o[0] += int(num(r["Units"])); o[3] += rev(r)
                elif k == "iap":
                    o[1] += int(num(r["Units"]))
                o[2] += rev(r)
        return out
    for label, a, b in (("JOUR " + last, L, L), ("7 JOURS", L - datetime.timedelta(6), L),
                        ("7 JOURS D'AVANT", L - datetime.timedelta(13), L - datetime.timedelta(7)),
                        ("30 JOURS", L - datetime.timedelta(29), L), ("TOUT", datetime.date(2026, 1, 1), L)):
        o = span(a, b)
        print(f"\n== {label} ({a} → {b})")
        for app, v in sorted(o.items(), key=lambda kv: -kv[1][2]):
            print(f"  {app:16s} dl {v[0]:6d}  achats {v[1]:5d}  revenu {v[2]:9.2f} €  (dont app payante {v[3]:.2f})")
        print(f"  {'TOTAL':16s} dl {sum(v[0] for v in o.values()):6d}  achats {sum(v[1] for v in o.values()):5d}  revenu {sum(v[2] for v in o.values()):9.2f} €")
    print("\nPar jour (tous produits) :")
    day = collections.defaultdict(float)
    for r in sales:
        day[r["report_date"]] += rev(r)
    for d in sorted(day)[-21:]:
        print(" ", d, f"{day[d]:8.2f}")
    print("devises sans taux :", dict(MISSING))

if CMD == "foldly":
    F = [r for r in sales if app_of(r) == "Foldly"]
    days = sorted({r["report_date"] for r in F})
    print("jour        dl  redl   maj | vie  rembt  an | revenu€ | prix vie EUR/USD vus | codes promo")
    for d in days:
        R = [r for r in F if r["report_date"] == d]
        dl = sum(int(num(r["Units"])) for r in R if kind(r) == "dl")
        redl = sum(int(num(r["Units"])) for r in R if kind(r) == "redl")
        maj = sum(int(num(r["Units"])) for r in R if kind(r) == "maj")
        life = [r for r in R if r["SKU"].strip() == "com.padelup.clapet.plus"]
        year = [r for r in R if r["SKU"].strip() == "com.padelup.clapet.plus.year"]
        lu = sum(int(num(r["Units"])) for r in life if num(r["Units"]) > 0)
        lr = sum(int(num(r["Units"])) for r in life if num(r["Units"]) < 0)
        yu = sum(int(num(r["Units"])) for r in year)
        pe = sorted({r["Customer Price"] for r in life if r["Customer Currency"].strip() == "EUR" and num(r["Units"]) > 0})
        pu = sorted({r["Customer Price"] for r in life if r["Customer Currency"].strip() == "USD" and num(r["Units"]) > 0})
        promo = collections.Counter(r["Promo Code"].strip() for r in R if r["Promo Code"].strip())
        print(d, f"{dl:5d} {redl:5d} {maj:5d} | {lu:3d} {lr:4d} {yu:4d} | {sum(rev(r) for r in R):7.2f} | {'/'.join(pe)} · {'/'.join(pu)} | {dict(promo)}")

if CMD == "foldly2":
    F = [r for r in sales if app_of(r) == "Foldly"]
    print("-- achats intégrés du 8 au 17 déc.")
    for r in F:
        if kind(r) == "iap" and r["report_date"] >= "2026-12-08":
            print(r["report_date"], r["SKU"].strip()[-9:], "u", r["Units"], r["Country Code"], "prix", r["Customer Price"], r["Customer Currency"],
                  "net", r["Developer Proceeds"], r["Currency of Proceeds"], "promo", r["Promo Code"].strip() or "-", "sub", r["Subscription"].strip() or "-", r["Period"].strip(), r["Proceeds Reason"].strip(), r["Order Type"].strip())
    P = [("A lancement 2,99 (4-12 nov.)", "2026-11-04", "2026-11-12"), ("B 1,99 (13-17 nov.)", "2026-11-13", "2026-11-17"),
         ("C 0,99 (19-20 nov.)", "2026-11-19", "2026-11-20"), ("D 3,99 (21-24 nov.)", "2026-11-21", "2026-11-24"),
         ("E 3,99 + codes -50 % (25 nov.-7 déc.)", "2026-11-25", "2026-12-07"), ("F vie 9,99 + 1 an 3,99 (8-17 déc.)", "2026-12-08", "2026-12-17")]
    print("\npériode | jours | dl/j | achats payés/j | gratuits | abos | revenu/j | revenu par dl | net moyen par achat payé | achats payés / dl")
    for name, a, b in P:
        R = [r for r in F if a <= r["report_date"] <= b]
        n = (datetime.date.fromisoformat(b) - datetime.date.fromisoformat(a)).days + 1
        dl = sum(int(num(r["Units"])) for r in R if kind(r) == "dl")
        iap = [r for r in R if kind(r) == "iap"]
        paid = sum(int(num(r["Units"])) for r in iap if num(r["Customer Price"]) != 0 and num(r["Units"]) > 0)
        ref = sum(int(num(r["Units"])) for r in iap if num(r["Units"]) < 0)
        free = sum(int(num(r["Units"])) for r in iap if num(r["Customer Price"]) == 0)
        subs = sum(int(num(r["Units"])) for r in iap if r["SKU"].strip().endswith(".year"))
        rv = sum(rev(r) for r in R)
        print(f"{name} | {n} | {dl/n:.0f} | {paid/n:.1f} | {free} | {subs} | {rv/n:.2f} € | {rv/dl:.3f} € | {rv/max(paid,1):.2f} € | {100*paid/dl:.1f} % | rembt {ref}")
    print("\n-- taux net / prix (USA, sans TVA)")
    seen = set()
    for r in F:
        if kind(r) == "iap" and r["Country Code"].strip() == "US" and num(r["Customer Price"]) > 0:
            k = (r["Customer Price"], r["Developer Proceeds"], r["SKU"].strip()[-9:])
            if k not in seen:
                seen.add(k); print("  ", k, f"{num(r['Developer Proceeds'])/num(r['Customer Price']):.2f}")
    print("\n-- pays (tout Foldly) : dl, achats payés, revenu, revenu par dl")
    C = collections.defaultdict(lambda: [0, 0, 0.0])
    for r in F:
        c = C[r["Country Code"].strip()]
        if kind(r) == "dl": c[0] += int(num(r["Units"]))
        if kind(r) == "iap" and num(r["Customer Price"]) > 0 and num(r["Units"]) > 0: c[1] += int(num(r["Units"]))
        c[2] += rev(r)
    for k, v in sorted(C.items(), key=lambda kv: -kv[1][2])[:14]:
        print(f"  {k} dl {v[0]:5d} achats {v[1]:4d} revenu {v[2]:7.2f} €  par dl {v[2]/max(v[0],1):.2f} €  conv {100*v[1]/max(v[0],1):.0f} %")
    print("\n-- évènements d'abonnement")
    for r in load("subscription_event"):
        print(r["report_date"], r["Event"], r["Subscription Name"], r["Country"], "qté", r["Quantity"], r["Subscription Offer Type"].strip() or "-", r["App Name"])
    print("\n-- codes d'offre (rapport dédié)")
    oc = collections.Counter()
    for r in load("offer_code"):
        oc[(r["App Name"], r["Subscription Name"], r["Offer Reference Name"], r["Offer Code"])] += int(num(r["Redemptions"]))
    for k, v in oc.most_common(): print("  ", v, k)

if CMD == "taux":
    by = collections.defaultdict(collections.Counter)
    for r in sales:
        if kind(r) == "iap" and r["Country Code"].strip() == "US" and num(r["Customer Price"]) > 0 and num(r["Units"]) > 0:
            by[r["report_date"]][round(num(r["Developer Proceeds"]) / num(r["Customer Price"]), 2)] += int(num(r["Units"]))
    for d in sorted(by): print(d, dict(by[d]))
    print("Proceeds Reason :", collections.Counter(r["Proceeds Reason"].strip() for r in sales if kind(r) == "iap"))

if CMD == "plus":
    eu = {"DE", "FR", "ES", "IT", "NL", "AT", "BE", "IE", "PT", "FI", "GR"}
    rat = collections.defaultdict(list)
    for r in sales:
        if kind(r) == "iap" and num(r["Customer Price"]) > 0 and num(r["Units"]) > 0 and r["Country Code"].strip() in ("DE", "FR", "GB", "JP", "AU"):
            rat[(r["Country Code"].strip(), "avant" if r["report_date"] <= "2026-11-12" else ("après" if r["report_date"] >= "2026-11-15" else "x"))].append(num(r["Developer Proceeds"]) / num(r["Customer Price"]))
    for k in sorted(rat):
        v = rat[k]; print(k, f"net/prix TTC min {min(v):.3f} max {max(v):.3f} n {len(v)}")
    since = sum(rev(r) for r in sales if r["report_date"] >= "2026-11-14")
    print(f"revenu net depuis le 14 nov. (toutes apps) : {since:.2f} €  → à 85 % : {since*0.85/0.70:.2f} € (écart {since*0.15/0.70:.2f} €)")
    last30 = sum(rev(r) for r in sales if r["report_date"] >= "2026-11-18")
    print(f"30 derniers jours : {last30:.2f} → écart {last30*0.15/0.70:.2f} €/mois")
    F = [r for r in sales if app_of(r) == "Foldly" and r["report_date"] >= "2026-12-08" and kind(r) == "iap"]
    life = [r for r in F if not r["SKU"].strip().endswith(".year")]
    year = [r for r in F if r["SKU"].strip().endswith(".year")]
    print(f"F : à vie payés {sum(int(num(r['Units'])) for r in life if num(r['Customer Price'])>0 and num(r['Units'])>0)} revenu {sum(rev(r) for r in life):.2f} € | 1 an {sum(int(num(r['Units'])) for r in year)} revenu {sum(rev(r) for r in year):.2f} €")
    for a, b in (("2026-12-08", "2026-12-12"), ("2026-12-13", "2026-12-17")):
        R = [r for r in F if a <= r["report_date"] <= b]
        print(a, b, "vie payés", sum(int(num(r['Units'])) for r in R if not r["SKU"].strip().endswith(".year") and num(r['Customer Price'])>0 and num(r['Units'])>0),
              "an", sum(int(num(r['Units'])) for r in R if r["SKU"].strip().endswith(".year")), f"revenu {sum(rev(r) for r in R):.2f}",
              "dl", sum(int(num(r["Units"])) for r in sales if app_of(r) == "Foldly" and a <= r["report_date"] <= b and kind(r) == "dl"))
    m = collections.defaultdict(float)
    for r in sales: m[(r["report_date"][:7], app_of(r))] += rev(r)
    for k in sorted(m):
        if abs(m[k]) > 1: print(k, f"{m[k]:.2f}")
    w = collections.defaultdict(float)
    for r in sales:
        d = datetime.date.fromisoformat(r["report_date"]); w[d - datetime.timedelta(days=(d.weekday() - 4) % 7)] += rev(r)
    print("semaines (ven→jeu) :", " | ".join(f"{k} {v:.0f}" for k, v in sorted(w.items())))

if CMD == "fb":
    for app in ("Foldboard", "RetroFold"):
        print("==", app)
        w = collections.defaultdict(lambda: [0, 0, 0, 0, 0.0, set()])
        for r in sales:
            if app_of(r) != app: continue
            d = datetime.date.fromisoformat(r["report_date"]); k = d - datetime.timedelta(days=(d.weekday() - 4) % 7)
            o = w[k]
            if kind(r) == "dl": o[0] += int(num(r["Units"]))
            if kind(r) == "iap":
                if "trial" in r["SKU"]: o[1] += int(num(r["Units"]))
                elif num(r["Customer Price"]) > 0: o[2] += int(num(r["Units"])); 
                else: o[3] += int(num(r["Units"]))
                if r["Customer Currency"].strip() == "USD" and "trial" not in r["SKU"] and num(r["Customer Price"]) > 0: o[5].add(r["Customer Price"])
            o[4] += rev(r)
        for k in sorted(w):
            o = w[k]; print(k, "dl", o[0], "essais", o[1], "Pro payés", o[2], "Pro gratuits", o[3], f"revenu {o[4]:.2f}", "prix USD", sorted(o[5]))

if CMD == "fiscal":
    P = [("P2 novembre Apple", "2026-11-01", "2026-11-28"), ("P3 décembre Apple", "2026-11-29", "2026-12-26"),
         ("P4 janvier Apple", "2026-12-27", "2027-01-30")]
    for name, a, b in P:
        R = [r for r in sales if a <= r["report_date"] <= b]
        last = max(r["report_date"] for r in R)
        n = (datetime.date.fromisoformat(last) - datetime.date.fromisoformat(a)).days + 1
        tot = sum(rev(r) for r in R)
        print(f"\n== {name} ({a} → {b}) : lu jusqu'au {last} ({n} j sur 28) total {tot:.2f} €  moyenne {tot/n:.2f} €/j  7 derniers j {sum(rev(r) for r in R if r['report_date'] > (datetime.date.fromisoformat(last)-datetime.timedelta(7)).isoformat())/7:.2f} €/j")
        A = collections.defaultdict(float); C = collections.defaultdict(float); CU = collections.defaultdict(lambda: [0.0, 0.0])
        for r in R:
            A[app_of(r)] += rev(r); C[r["Country Code"].strip()] += rev(r)
            cu = r["Currency of Proceeds"].strip() or "EUR"; CU[cu][0] += num(r["Units"]) * num(r["Developer Proceeds"]); CU[cu][1] += rev(r)
        print("  apps :", " | ".join(f"{k} {v:.2f}" for k, v in sorted(A.items(), key=lambda kv: -kv[1]) if abs(v) > 0.5))
        print("  pays :", " | ".join(f"{k} {v:.2f}" for k, v in sorted(C.items(), key=lambda kv: -kv[1])[:16]), "| autres", f"{sum(v for k, v in sorted(C.items(), key=lambda kv: -kv[1])[16:]):.2f}", "| nb pays", len([1 for v in C.values() if v > 0]))
        print("  devises :", " | ".join(f"{k} {v[0]:.2f} (≈{v[1]:.2f} €)" for k, v in sorted(CU.items(), key=lambda kv: -kv[1][1])[:12]))
