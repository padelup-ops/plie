"""Fabrique Tacot/Donnees/fiabilite.json à partir des contrôles techniques britanniques (DVSA, Open Government Licence v3.0).

Pour chaque modèle, carburant et année : le taux d'échec au premier passage, un indice (100 = les voitures de même âge et de même
kilométrage) et les défauts précis les plus au-dessus de la moyenne. Rien sous 600 voitures contrôlées.

1. Télécharger sur https://open.data.dvsa.gov.uk/mot-anonymised/index.html les fichiers de résultats, de défauts et de tables, puis les
   décompresser dans un dossier : resultats/*.csv, defauts/*.csv, tables/item_detail.csv, tables/item_group.csv.
2. python3 -m pip install duckdb ; python3 tacot/tools/fiabilite.py <dossier>   (environ 25 Go de disque, 10 Go de mémoire)
"""
import collections
import json
import os
import re
import sys

import duckdb

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Tacot", "Donnees", "fiabilite.json")
YEAR_FROM, YEAR_TO, LEAST = 2005, 2021, 600

# Marque et modèle français : (marque britannique, expression du modèle britannique)
M={ # marque: {modele: (make UK, regex sur le modele UK)}
"Renault":{k:("RENAULT",v) for k,v in {"Clio":"^CLIO","Captur":"^CAPTUR","Mégane":"^MEGANE","Scénic":"^(GRAND )?SCENIC","Kadjar":"^KADJAR","Twingo":"^TWINGO","Zoé":"^ZOE"}.items()},
"Dacia":{k:("DACIA",v) for k,v in {"Sandero":"^SANDERO","Duster":"^DUSTER","Logan":"^LOGAN"}.items()},
"Peugeot":{k:("PEUGEOT","^"+k+r"\b") for k in "107 108 206 207 208 2008 307 308 3008 5008 407 508".split()},
"Citroën":{k:("CITROEN",v) for k,v in {"C1":r"^C1\b","C2":r"^C2\b","C3":r"^C3\b(?! (PICASSO|AIRCROSS))","C3 Picasso":"^C3 PICASSO","C3 Aircross":"^C3 AIRCROSS","C4":r"^C4\b(?! (PICASSO|CACTUS|GRAND|SPACETOURER))","C4 Cactus":"^C4 CACTUS","C4 Picasso":"^(C4 PICASSO|C4 GRAND PICASSO|GRAND C4 PICASSO)","C5":r"^C5\b(?! AIRCROSS)","C5 Aircross":"^C5 AIRCROSS","Berlingo":"^BERLINGO"}.items()},
"DS":{"DS 3":("CITROEN|DS",r"^(DS ?3|3)\b(?! CROSSBACK)"),"DS 4":("CITROEN|DS",r"^(DS ?4|4)\b")},
"Volkswagen":{k:("VOLKSWAGEN",v) for k,v in {"Golf":r"^GOLF\b(?! (PLUS|SV))","Polo":"^POLO","Tiguan":"^TIGUAN","Passat":"^PASSAT","Touran":"^TOURAN","Up!":r"^UP\b","T-Roc":"^T-ROC","T-Cross":"^T-CROSS"}.items()},
"Audi":{k:("AUDI","^"+k+r"\b") for k in "A1 A3 A4 A5 A6 Q2 Q3 Q5 TT".split()},
"BMW":{"Série 1":("BMW",r"^(1 SERIES|1\d\d[ID]?\b|1\d\d ?[ID])"),"Série 2":("BMW",r"^(2 SERIES|2\d\d[ID]?\b)"),"Série 3":("BMW",r"^(3 SERIES|3\d\d[ID]?\b)"),"Série 5":("BMW",r"^(5 SERIES|5\d\d[ID]?\b)"),"X1":("BMW",r"^X1\b"),"X3":("BMW",r"^X3\b")},
"Mercedes":{"Classe A":("MERCEDES.*",r"^A[ -]?(CLASS|\d{2,3})"),"Classe B":("MERCEDES.*",r"^B[ -]?(CLASS|\d{3})"),"Classe C":("MERCEDES.*",r"^C[ -]?(CLASS|\d{3})"),"Classe E":("MERCEDES.*",r"^E[ -]?(CLASS|\d{3})"),"GLA":("MERCEDES.*",r"^GLA"),"CLA":("MERCEDES.*",r"^CLA\b")},
"Mini":{"Cooper / One":("MINI|BMW",r"^(MINI|COOPER|ONE)\b(?!.*(COUNTRYMAN|CLUBMAN))"),"Countryman":("MINI|BMW","COUNTRYMAN")},
"Toyota":{k:("TOYOTA",v) for k,v in {"Yaris":r"^YARIS\b(?! CROSS)","Auris":"^AURIS","Corolla":"^COROLLA","C-HR":"^C-HR","Aygo":"^AYGO","RAV4":r"^RAV ?-?4","Prius":"^PRIUS"}.items()},
"Ford":{k:("FORD",v) for k,v in {"Fiesta":"^FIESTA","Focus":"^FOCUS","Kuga":"^KUGA","EcoSport":"^ECOSPORT","C-Max":"^(GRAND )?C-MAX","Puma":"^PUMA","Ka":r"^KA\b|^KA\+","Mondeo":"^MONDEO"}.items()},
"Opel":{k:("VAUXHALL|OPEL","^"+k.upper()) for k in "Corsa Astra Mokka Insignia Meriva Zafira Adam Crossland Grandland".split()},
"Nissan":{k:("NISSAN",v) for k,v in {"Qashqai":"^QASHQAI","Juke":"^JUKE","Micra":"^MICRA","X-Trail":"^X-TRAIL","Note":r"^NOTE\b","Leaf":"^LEAF"}.items()},
"Fiat":{k:("FIAT",v) for k,v in {"500":r"^500C?\b(?! ?[XL]\b)","500X":r"^500 ?X\b","500L":r"^500 ?L\b","Panda":"^PANDA","Punto":"^(GRANDE )?PUNTO","Tipo":"^TIPO"}.items()},
"Hyundai":{k:("HYUNDAI",v) for k,v in {"i10":"^I10","i20":"^I20","i30":"^I30","Tucson":"^TUCSON","ix35":"^IX35","Kona":"^KONA"}.items()},
"Kia":{k:("KIA",v) for k,v in {"Picanto":"^PICANTO","Rio":"^RIO","Ceed":"^(PRO )?CEE ?'?D","Sportage":"^SPORTAGE","Stonic":"^STONIC","Niro":"^NIRO"}.items()},
"Seat":{k:("SEAT","^"+k.upper()) for k in "Ibiza Leon Ateca Arona".split()},
"Skoda":{k:("SKODA","^"+k.upper()) for k in "Fabia Octavia Karoq Kodiaq Superb Yeti".split()},
"Honda":{k:("HONDA","^"+k.upper()) for k in "Civic Jazz CR-V".split()},
"Mazda":{"2":("MAZDA",r"^(MAZDA ?)?2\b"),"3":("MAZDA",r"^(MAZDA ?)?3\b"),"CX-3":("MAZDA","^CX-3"),"CX-5":("MAZDA","^CX-5")},
"Suzuki":{k:("SUZUKI",v) for k,v in {"Swift":"^SWIFT","Vitara":"^VITARA","Ignis":"^IGNIS"}.items()},
"Volvo":{k:("VOLVO","^"+k) for k in "V40 XC40 XC60".split()},
"Jeep":{"Renegade":("JEEP","^RENEGADE"),"Compass":("JEEP","^COMPASS")},
"Land Rover":{"Range Rover Evoque":("LAND ROVER","EVOQUE"),"Discovery Sport":("LAND ROVER","^DISCOVERY SPORT")},
"Alfa Romeo":{"Giulietta":("ALFA ROMEO","^GIULIETTA"),"MiTo":("ALFA ROMEO","^MITO")},
"Smart":{"Fortwo":("SMART.*","^FORTWO")},
}

# Défaut de Tacot : les rubriques du manuel de contrôle britannique (rubrique, rubrique parente)
D=[ # id, (item, parent) list
("feux_position",[("Position lamp","Position lamps")]),
("phares",[("Headlamp","Headlamps")]),
("plaquettes",[("Brake pads","Brake linings and pads")]),
("disques",[("Brake discs","Brake discs and  drums")]),
("frein_main",[("Rbt (sp)","Parking brake efficiency (sp)"),("Parking brake performance","Rbt"),("Lever","Parking brake control")]),
("freinage",[("Service brake performance","Rbt"),("Service brake performance","Rbt (sp)"),("Service brake performance","Plate brake tester"),("Service brake imbalance","Rbt"),("Service brake imbalance","Rbt (sp)")]),
("tuyaux_frein",[("Rigid brake pipes","Brakes"),("Flexible brake hoses","Brakes")]),
("ressorts",[("Coil spring","Coil springs")]),
("amortisseurs",[("Shock absorbers","Suspension")]),
("rotules_direction",[("Track rod end","Steering linkage components"),("Steering rack","Steering gear")]),
("rotules_suspension",[("Ball joint","Suspension arms"),("Ball joint dust cover","Suspension arms")]),
("silentblocs",[("Pins and bushes","Suspension arms")]),
("barre_stab",[("Linkage ball joints","Anti-roll bars"),("Linkage ball joint dust cover","Anti-roll bars"),("Ball joint dust cover","Anti-roll bars"),("Ball joint","Anti-roll bars"),("Linkage","Anti-roll bars"),("Linkage pins and bushes","Anti-roll bars"),("Pins and bushes","Anti-roll bars")]),
("cardans",[("Joints","Drive shafts")]),
("roulements",[("Wheel bearings","Suspension")]),
("voyant_moteur",[("Malfunction indicator lamp","Spark ignition"),("Malfunction indicator lamp","Compression ignition")]),
("pollution",[("Catalyst emissions","Spark ignition"),("On or after 01/07/2008","Compression ignition"),("On or after 01/01/2014","Compression ignition"),("Pre 01/07/2008 Turbo","Compression ignition")]),
("echappement",[("Exhaust system","Body, chassis, structure")]),
("voyant_airbag",[("SRS malfunction indicator lamp","Seat belts and supplementary restraint systems")]),
("abs_esp",[("Anti-lock braking system","ABS / EBS / ESC"),("Electronic stability control","ABS / EBS / ESC")]),
("corrosion",[("Component mounting prescribed areas","Suspension"),("Prescribed areas","Seat belts"),("Chassis condition","Chassis"),("Integral vehicle structure condition","Integral vehicle structure"),("Sub-frame","Sub-frames")]),
("fuite_huile",[("Engine oil leaks","Fluid leaks")]),
]

c = duckdb.connect(os.path.join(SRC, "tacot.db"))
c.execute("SET preserve_insertion_order=false")
c.execute("SET memory_limit='8GB'")
c.execute(f"SET temp_directory='{SRC}/tmp'")


def table(name, sql):
    c.execute(f"create or replace table {name} as {sql}")


def csv(path, extra=""):
    return f"read_csv('{SRC}/{path}', header=true, all_varchar=true, ignore_errors=true{extra})"


# Certaines lignes sont en double, parfois avec une autre date de mise en circulation : min() garde toujours la même.
# Copie brute d'abord : regrouper pendant la lecture des fichiers demande trop de mémoire.
table("brut", f"""select try_cast(test_id as bigint) test_id, make, model, fuel_type, test_result, test_mileage, test_date, first_use_date
  from {csv('resultats/*.csv')} where test_class_id='4' and test_type='NT' and test_result in ('P','F','PRS')""")
# Une ligne par contrôle normal (NT) d'une voiture (classe 4), première présentation. PRS = réparée pendant le contrôle : comptée en échec.
table("v", f"""select *, case when r='P' then 0 else 1 end fail, year(f) an, least(round(date_diff('month', f, d)/12.0),18) a, least(floor(km/20000),14) k,
  case when fuel='PE' then 'essence' when fuel='DI' then 'diesel' when fuel in ('HY','Hybrid Electric (Clean)','ED') then 'hybride'
       when fuel in ('EL','Electric') then 'electrique' else 'autre' end carb
  from (select test_id, min(make) make, min(model) model, min(fuel_type) fuel, min(test_result) r,
               try_cast(min(test_mileage) as double)*1.609344 km, try_cast(min(test_date) as date) d, try_cast(min(first_use_date) as date) f
        from brut group by test_id)
  where km between 1000 and 500000 and year(f) between {YEAR_FROM} and {YEAR_TO}""")

names = c.execute("select distinct make, model from v where make is not null and model is not null").fetchall()
pairs = []
for marque, models in M.items():
    for modele, (mk, rx) in models.items():
        a, b = re.compile("^(" + mk + ")$"), re.compile(rx)
        pairs += [(make, model, marque, modele) for make, model in names if a.match(make) and b.search(model)]
c.execute("create or replace table mp(make varchar, model varchar, mq varchar, mo varchar)")
c.executemany("insert into mp values (?,?,?,?)", pairs)
assert not c.execute("select 1 from mp group by make, model having count(*)>1").fetchall(), "un modèle compté deux fois"

pipe = ", delim='|', quote=''"
c.execute("drop table brut")
table("detail", f"select try_cast(rfr_id as int) rfr, min(try_cast(test_item_id as int)) ti from {csv('tables/item_detail.csv', pipe)} where test_class_id='4' group by 1")
table("rubrique", f"select try_cast(test_item_id as int) id, item_name nm, try_cast(parent_id as int) p from {csv('tables/item_group.csv', pipe)} where test_class_id='4'")
c.execute("create or replace table md(did varchar, nm varchar, p varchar)")
c.executemany("insert into md values (?,?,?)", [(d, x, y) for d, l in D for x, y in l])
table("fd", f"""select distinct try_cast(i.test_id as bigint) test_id, md.did from {csv('defauts/*.csv')} i join detail on detail.rfr=try_cast(i.rfr_id as int)
  join rubrique g on g.id=detail.ti join rubrique h on h.id=g.p join md on md.nm=g.nm and md.p=h.nm where i.rfr_type_code in ('F','P')""")

# L'attendu : la moyenne de toutes les voitures de même âge (a) et de même tranche de 20 000 km (k)
table("en", "select a, k, count(*) n, avg(fail) ef from v group by 1, 2")
table("ed", "select a, k, did, count(*) o from v join fd using(test_id) group by 1, 2, 3")
table("z", "select v.test_id, v.a, v.k, v.an, v.carb, v.fail, mp.mq, mp.mo from v join mp using(make, model) where carb<>'autre'")
table("cell", "select mq, mo, carb, an, a, k, count(*) n from z group by all")
years = collections.defaultdict(dict)
for mq, mo, cb, an, n, o, x in c.execute("select mq,mo,carb,an,count(*),sum(fail),sum(ef) from z join en using(a,k) group by 1,2,3,4").fetchall():
    years[(mq, mo, cb)][an] = [n, float(o), float(x)]
X = {r[:5]: float(r[5]) for r in c.execute("select mq,mo,carb,an,did,sum(cell.n*ed.o/en.n) from cell join ed using(a,k) join en using(a,k) group by 1,2,3,4,5").fetchall()}
O = {r[:5]: float(r[5]) for r in c.execute("select mq,mo,carb,an,did,count(*) from z join fd using(test_id) group by 1,2,3,4,5").fetchall()}

rows = []
for (mq, mo, cb), ys in sorted(years.items()):
    kept = {}
    for y in sorted(ys):
        for w in (1, 2):
            span = [a for a in range(y - w, y + w + 1) if a in ys]
            n = sum(ys[a][0] for a in span)
            if n >= LEAST:
                break
        if n < LEAST:
            continue
        weak = []
        for d, _ in D:
            oo, xx = (sum(t.get((mq, mo, cb, a, d), 0) for a in span) for t in (O, X))
            # Un point faible touche au moins 8 voitures sur 1 000, et 1,5 fois plus que la moyenne.
            if xx > 0 and oo / n >= 0.008 and oo / xx >= 1.5:
                weak.append((oo / xx * min(1, oo / n * 30), d, round(1000 * oo / n), round(10 * oo / xx)))
        weak.sort(reverse=True)
        kept[str(y)] = [n, round(1000 * sum(ys[a][1] for a in span) / n), round(100 * sum(ys[a][1] for a in span) / sum(ys[a][2] for a in span)), w,
                        [[d, a, b] for _, d, a, b in weak[:4]]]
    if kept:
        rows.append({"marque": mq, "modele": mo, "carburant": cb, "annees": kept})
json.dump({"source": "DVSA, Anonymised MOT tests and results, 2024", "licence": "Open Government Licence v3.0",
           "tests": sum(v[0] for ys in years.values() for v in ys.values()),
           "lecture": "annees[année] = [nombre de contrôles, échecs pour mille au premier passage, indice (100 = moyenne des voitures de même âge et de même "
                      "kilométrage), demi-fenêtre d'années, [[défaut, pour mille, dixièmes de fois la moyenne]…]]",
           "modeles": rows}, open(OUT, "w"), ensure_ascii=False, separators=(",", ":"))
print("OK :", len(rows), "lignes")
