"""Complète le fichier des clubs embarqué dans l'app avec deux sources ouvertes françaises (Licence Ouverte 2.0) :

  1. le Recensement des équipements sportifs (ministère des Sports) : installations ayant des pistes de padel ;
  2. le répertoire Sirene (INSEE) : centres de padel exploités par une société (voir app/sirene_clubs.py pour le
     tri entre lieux de jeu et simples sièges sociaux).

Un club OpenStreetMap à moins de 300 m garde ses données et prend seulement ce qui lui manque ; sinon le club est
ajouté (identifiants « res/I… » et « sirene/<siret> »).

    python3 padelup/tools/fr_clubs_merge.py clubs-zone.json      # modifie le fichier sur place

Une source injoignable est sautée (code de sortie 0 : la construction de l'app continue).
"""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'backend', 'app'))
import opendata  # noqa: E402
import res_clubs  # noqa: E402
import sirene_clubs  # noqa: E402

OSM_SOURCE = '© OpenStreetMap contributors (ODbL)'


def merge_file(path, res_records=None, sirene_rows=None):
    """Renvoie un résumé par source ; une source à None est relue en ligne, une erreur la fait sauter."""
    with open(path, encoding='utf-8') as f:
        data = json.load(f)
    clubs = opendata.from_compact(data)
    report, sources = [], [OSM_SOURCE]

    try:
        records = res_clubs.fetch_all() if res_records is None else res_records
        res = res_clubs.group(records)
        clubs, added, completed = res_clubs.merge(clubs, res, drop_prefixes=(res_clubs.PREFIX,))
        report.append(f'Recensement des équipements sportifs : {len(res)} installations, {added} ajoutées, {completed} clubs complétés')
        sources.append(res_clubs.SOURCE)
    except Exception as exc:
        # Les clubs du recensement déjà dans le fichier (construction hebdomadaire) sont gardés.
        report.append(f'Recensement des équipements sportifs indisponible : {exc}')

    try:
        all_rows = sirene_clubs.fetch_all() if sirene_rows is None else sirene_rows
        venues, completers = sirene_clubs.split(all_rows)
        clubs, added, completed = res_clubs.merge(clubs, venues, drop_prefixes=(sirene_clubs.PREFIX,))
        clubs, _, completed2 = res_clubs.merge(clubs, completers, drop_prefixes=(), add=False)
        report.append(f'Répertoire Sirene : {len(all_rows)} établissements « padel », {len(venues)} lieux de jeu, '
                      f'{added} ajoutés, {completed + completed2} clubs complétés')
        sources.append(sirene_clubs.SOURCE)
    except Exception as exc:
        report.append(f'Répertoire Sirene indisponible : {exc}')

    clubs.sort(key=lambda c: (c.get('country', ''), c['lat'], c['lon']))
    out = opendata.to_compact(clubs)
    for key in ('generated', 'countries', 'partial'):
        if key in data:
            out[key] = data[key]
    out['source'] = ' ; '.join(sources)
    tmp = path + '.tmp'
    with open(tmp, 'w', encoding='utf-8') as f:
        json.dump(out, f, ensure_ascii=False, separators=(',', ':'))
    os.replace(tmp, path)
    report.append(f'{len(clubs)} clubs au total')
    return report


def main(path):
    try:
        for line in merge_file(path):
            print(line)
    except Exception as exc:  # fichier illisible : on le laisse tel quel
        print(f'Sources françaises non ajoutées : {exc}')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else 'clubs-zone.json'))
