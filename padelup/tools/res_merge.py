"""Ajoute au fichier des clubs embarqué dans l'app les pistes de padel du Recensement des équipements sportifs
(ministère des Sports, Licence Ouverte 2.0) qui manquent à OpenStreetMap.

    python3 padelup/tools/res_merge.py clubs-zone.json      # modifie le fichier sur place

Sans réseau ou en cas d'erreur, le fichier reste tel quel (code de sortie 0 : la construction de l'app continue).
"""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'backend', 'app'))
import opendata  # noqa: E402
import res_clubs  # noqa: E402

OSM_SOURCE = '© OpenStreetMap contributors (ODbL)'


def merge_file(path, records=None):
    with open(path, encoding='utf-8') as f:
        data = json.load(f)
    if records is None:
        records = res_clubs.fetch_all()
    res = res_clubs.group(records)
    clubs, added, completed = res_clubs.merge(opendata.from_compact(data), res)
    clubs.sort(key=lambda c: (c.get('country', ''), c['lat'], c['lon']))
    out = opendata.to_compact(clubs)
    for key in ('generated', 'countries', 'partial'):
        if key in data:
            out[key] = data[key]
    out['source'] = f'{OSM_SOURCE} ; {res_clubs.SOURCE}'
    tmp = path + '.tmp'
    with open(tmp, 'w', encoding='utf-8') as f:
        json.dump(out, f, ensure_ascii=False, separators=(',', ':'))
    os.replace(tmp, path)
    return len(res), added, completed, len(clubs)


def main(path):
    try:
        found, added, completed, total = merge_file(path)
    except Exception as exc:  # réseau, format : l'app garde les clubs OpenStreetMap
        print(f'Recensement des équipements sportifs indisponible : {exc}')
        return 0
    print(f'Recensement des équipements sportifs : {found} installations de padel, {added} ajoutées, '
          f'{completed} clubs OpenStreetMap complétés ; {total} clubs au total')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else 'clubs-zone.json'))
