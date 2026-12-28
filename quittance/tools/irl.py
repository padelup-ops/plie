#!/usr/bin/env python3
"""Met à jour le tableau d'indices (IRL) livré avec l'app, depuis la base de données de l'Insee.

À lancer après chaque publication, vers le 15 janvier, avril, juillet et octobre :

    python3 quittance/tools/irl.py

puis relire la différence (`git diff`) : un ancien indice ne doit jamais changer.
"""
import datetime
import json
import pathlib
import urllib.request
import xml.etree.ElementTree as ET

SERIES = {
    "metropole": "001515333",
    "corse": "010760507",
    "outreMer": "010760509",
}
PREMIER_TRIMESTRE = "2008-Q1"  # l'indice actuel date de février 2008
SORTIE = pathlib.Path(__file__).parent.parent / "QuittanceKit/Sources/QuittanceEngine/Resources/irl.json"


def serie(identifiant):
    url = f"https://bdm.insee.fr/series/sdmx/data/SERIES_BDM/{identifiant}?startPeriod={PREMIER_TRIMESTRE}"
    with urllib.request.urlopen(url, timeout=60) as reponse:
        racine = ET.fromstring(reponse.read())
    lignes = []
    for obs in racine.iter("Obs"):
        annee, trimestre = obs.get("TIME_PERIOD").split("-Q")
        valeur = f"{float(obs.get('OBS_VALUE')):.2f}"
        lignes.append((f"{annee}-T{trimestre}", valeur))
    if not lignes:
        raise SystemExit(f"La série {identifiant} est vide : rien n'a été écrit.")
    return dict(sorted(lignes))


def main():
    zones = {zone: serie(identifiant) for zone, identifiant in SERIES.items()}
    contenu = {
        "lisezMoi": [
            "Indice de référence des loyers, base 100 au 4e trimestre 1998. Source : Insee, séries "
            + ", ".join(SERIES.values()) + ".",
            "Fichier écrit par quittance/tools/irl.py : ne pas le modifier à la main.",
        ],
        "releveLe": datetime.date.today().isoformat(),
        "indices": zones,
    }
    SORTIE.write_text(json.dumps(contenu, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    for zone, valeurs in zones.items():
        dernier = max(valeurs)
        print(f"{zone} : {len(valeurs)} trimestres, le dernier est {dernier} = {valeurs[dernier]}")


if __name__ == "__main__":
    main()
