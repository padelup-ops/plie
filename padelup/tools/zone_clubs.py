"""Construit le fichier des clubs de padel de la zone PadelUp (OpenStreetMap), embarqué dans l'app PadelUp Neo.

Zone : France, Belgique, Suisse, pays frontaliers de la France (Luxembourg, Allemagne, Italie, Monaco, Andorre,
Espagne), Maroc, Algérie, Tunisie. Chaque pays est demandé à Overpass par sa frontière officielle, puis les
terrains sont regroupés en clubs (voir app/opendata.py). Un pays qui échoue (Overpass saturé) est redemandé à la fin,
puis par morceaux de carte ; s'il échoue encore, ses clubs du fichier précédent sont gardés (ZONE_CLUBS_PREVIOUS).

    python3 padelup/tools/zone_clubs.py sortie.json
    ZONE_CLUBS_PREVIOUS=ancien.json python3 padelup/tools/zone_clubs.py sortie.json

Données © contributeurs OpenStreetMap, licence ODbL, et Recensement des équipements sportifs (ministère des Sports,
Licence Ouverte 2.0) et répertoire Sirene (INSEE), voir fr_clubs_merge.py : l'attribution est affichée dans l'app.
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'backend', 'app'))
import opendata  # noqa: E402

BUDGET_S = int(os.environ.get('ZONE_CLUBS_BUDGET', 80 * 60))

# Repli quand la requête par frontière échoue : la boîte englobante du pays (sud, ouest, nord, est), découpée en
# lignes × colonnes. Les éléments déjà reçus pour un autre pays sont écartés (les pays voisins passent avant).
COUNTRY_BBOX = {
    'BE': ((49.49, 2.54, 51.51, 6.41), 1, 2),
    'CH': ((45.81, 5.95, 47.81, 10.50), 2, 2),
    'LU': ((49.44, 5.73, 50.19, 6.53), 1, 1),
    'DE': ((47.27, 5.86, 55.06, 15.05), 3, 3),
    'MC': ((43.72, 7.40, 43.76, 7.44), 1, 1),
    'AD': ((42.42, 1.40, 42.66, 1.79), 1, 1),
    'MA': ((27.66, -13.17, 35.93, -0.99), 2, 2),
    'DZ': ((32.0, -2.2, 37.1, 8.7), 1, 2),
    'TN': ((30.2, 7.5, 37.6, 11.6), 2, 1),
}


def tiles(code):
    box, rows, cols = COUNTRY_BBOX[code]
    s, w, n, e = box
    for i in range(rows):
        for j in range(cols):
            yield (s + (n - s) * i / rows, w + (e - w) * j / cols, s + (n - s) * (i + 1) / rows, w + (e - w) * (j + 1) / cols)


def fetch_by_tiles(code, by_country):
    """Les éléments padel de la boîte du pays, sans ceux déjà reçus pour un autre pays. RuntimeError si un morceau
    échoue (un pays à moitié chargé ne remplace pas ses clubs du fichier précédent)."""
    seen = {(e.get('type'), e.get('id')) for other, els in by_country.items() if other != code for e in els}
    out, ids = [], set()
    for box in tiles(code):
        for e in opendata.run_query(opendata.bbox_query(*box), timeout=200, retries=1, pause=10):
            key = (e.get('type'), e.get('id'))
            if key not in seen and key not in ids:
                ids.add(key)
                out.append(e)
        time.sleep(3)
    return out


def previous_clubs(path):
    """Clubs du fichier précédent, par pays (gardés pour un pays qu'Overpass n'a pas pu donner cette fois)."""
    try:
        with open(path, encoding='utf-8') as f:
            clubs = opendata.from_compact(json.load(f))
    except Exception:
        return {}
    per = {}
    for c in clubs:
        per.setdefault(c.get('country') or '', []).append(c)
    return per


def write(out, by_country, failures, kept=()):
    clubs = list(kept)
    for code, elements in by_country.items():
        for c in opendata.group_clubs(elements):
            c['country'] = c.get('country') or code
            clubs.append(c)
    clubs.sort(key=lambda c: (c['country'], c['lat'], c['lon']))
    data = opendata.to_compact(clubs)
    data['generated'] = time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())
    data['source'] = '© OpenStreetMap contributors (ODbL)'
    data['countries'] = sorted(set(by_country) | {c['country'] for c in kept})
    data['partial'] = bool(failures)
    tmp = out + '.tmp'
    with open(tmp, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    os.replace(tmp, out)
    return clubs


def fetch_country(code, name, by_country, failed, out, attempt):
    """Un pays par sa frontière ; au dernier essai, par morceaux de carte. Renvoie True si le pays est chargé."""
    started = time.time()
    try:
        if attempt < 2:
            elements = opendata.run_query(opendata.country_query(code), timeout=280, retries=2 - attempt, pause=10)
        elif code in COUNTRY_BBOX:
            elements = fetch_by_tiles(code, by_country)
        else:
            raise RuntimeError('pas de découpage prévu pour ce pays')
    except RuntimeError as exc:
        how = ('', ' (nouvel essai)', ' (par morceaux de carte)')[attempt]
        failed[code] = f'{code}: {exc}'
        print(f'ÉCHEC {name} ({code}){how} : {exc}', flush=True)
        return False
    # Second passage, plus léger : les clubs nommés « padel » sans étiquette sport (un seul essai, échec toléré).
    if attempt < 2:
        try:
            named = opendata.run_query(opendata.country_name_query(code), timeout=200, retries=0, pause=5)
            known = {(e.get('type'), e.get('id')) for e in elements}
            elements += [e for e in named if (e.get('type'), e.get('id')) not in known]
        except RuntimeError as exc:
            print(f'  ({name} : recherche par nom indisponible : {exc})', flush=True)
    failed.pop(code, None)
    by_country[code] = elements
    clubs = write(out, by_country, list(failed.values()))
    here = sum(1 for c in clubs if c['country'] == code)
    print(f'{name:<11} {len(elements):>6} éléments OSM → {here:>5} clubs ({time.time() - started:.0f} s)', flush=True)
    time.sleep(3)
    return True


def main(out):
    started_all = time.time()
    by_country, failed = {}, {}
    for code, name in opendata.ZONE_COUNTRIES.items():
        if time.time() - started_all > BUDGET_S:
            failed[code] = f'{code}: budget de temps dépassé'
            continue
        fetch_country(code, name, by_country, failed, out, 0)
    # Les pays en échec, une fois Overpass moins chargé : par la frontière, puis par morceaux de carte.
    for attempt in (1, 2):
        if failed and time.time() - started_all < BUDGET_S:
            time.sleep(60)
        for code in list(failed):
            if time.time() - started_all > BUDGET_S:
                break
            fetch_country(code, opendata.ZONE_COUNTRIES[code], by_country, failed, out, attempt)
    # Pays toujours en échec : leurs clubs du fichier précédent, s'il y en a.
    kept = []
    previous = previous_clubs(os.environ.get('ZONE_CLUBS_PREVIOUS') or '')
    for code in failed:
        if previous.get(code):
            kept += previous[code]
            print(f'{opendata.ZONE_COUNTRIES[code]} : {len(previous[code])} clubs gardés du fichier précédent', flush=True)
    failures = list(failed.values())
    clubs = write(out, by_country, failures, kept)
    # Clubs français absents d'OpenStreetMap : Recensement des équipements sportifs et répertoire Sirene.
    import fr_clubs_merge
    fr_clubs_merge.main(out)
    clubs = opendata.from_compact(json.load(open(out, encoding='utf-8')))
    per = {}
    for c in clubs:
        per[c['country']] = per.get(c['country'], 0) + 1
    print(f'Total : {len(clubs)} clubs, {sum(c["courts"] for c in clubs)} terrains, '
          f'{os.path.getsize(out) / 1e6:.1f} Mo, {(time.time() - started_all) / 60:.0f} min')
    print('Par pays :', ', '.join(f'{k} {v}' for k, v in sorted(per.items(), key=lambda kv: -kv[1])))
    if failures:
        print('Pays en échec :', *failures, sep='\n  ')
    return 0 if clubs else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else 'clubs-zone.json'))
