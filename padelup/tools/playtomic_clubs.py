"""Clubs Playtomic de la zone PadelUp, lus dans l'annuaire public du site Playtomic (collecte autorisée par le
responsable de PadelUp), pour l'onglet « Playtomic » de l'app : quels clubs se réservent sur Playtomic, avec leur
identifiant (créneaux, réservation auto) et leur position (relier le bon club de la carte).

Règles suivies :
  - robots.txt de Playtomic respecté : seulement le sitemap qu'il annonce et les pages /clubs/<slug>, sans paramètre
    (pas de /search, /api, ni ?q=, ?sport=, ?date=) ;
  - identité honnête (pas de faux navigateur), une page toutes les PAUSE secondes, au plus MAX_PAGES par passage ;
  - au premier refus (403, 429, captcha) : arrêt, et ce qui est déjà lu est gardé ;
  - seules les pages dont le nom ressemble à un club de la carte ou contient une ville de la zone sont lues ; une page
    déjà lue ne l'est plus (fichier précédent), sauf après REFRESH_DAYS jours ;
  - gardé : identifiant, slug, nom, position, code postal, ville, pays. Rien d'autre (ni photos, ni prix, ni avis).

Usage : playtomic_clubs.py <clubs-zone.json> <précédent.json ou ''> <sortie.json>
"""
import gzip
import json
import math
import os
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.request

SITE = 'https://playtomic.com'
UA = 'padelup-build/1.0 (+https://github.com/padelup-ops/plie)'
PAUSE = float(os.environ.get('PLAYTOMIC_PAUSE', '2'))
MAX_PAGES = int(os.environ.get('PLAYTOMIC_MAX_PAGES', '2500'))
MAX_MINUTES = float(os.environ.get('PLAYTOMIC_MAX_MINUTES', '100'))
REFRESH_DAYS = 60
ZONE = {'FR', 'BE', 'CH', 'LU', 'MC', 'AD', 'MA', 'DZ', 'TN'}

GENERIC = {
    'padel', 'paddle', 'club', 'clubs', 'de', 'du', 'des', 'la', 'le', 'les', 'the', 'center', 'centre', 'sport',
    'sports', 'and', 'et', 'complexe', 'espace', 'salle', 'terrain', 'terrains', 'tennis', 'indoor', 'outdoor', 'arena',
    'academy', 'academie', 'team', 'pro', 'park', 'city', 'house', 'factory', 'zone', 'point', 'world', 'time', 'box',
    'urban', 'social', 'premium', 'squash', 'fitness', 'racket', 'raquette', 'pickleball', 'association', 'asso',
}
CITY_STOP = {
    'saint', 'sainte', 'sur', 'sous', 'les', 'mont', 'port', 'ville', 'val', 'grand', 'grande', 'petit', 'haut', 'bas',
    'vieux', 'nord', 'sud', 'est', 'ouest', 'pont', 'bourg', 'bois', 'champ', 'champs', 'fort', 'notre', 'dame', 'mer',
    'lac', 'plage', 'village', 'cedex', 'lez', 'aux', 'en', 'sainte', 'neuf', 'neuve', 'vieille', 'mont', 'monts',
    'santa', 'san', 'sant', 'el', 'al', 'ben', 'ain', 'sidi',
}


class Refused(Exception):
    pass


def fold(s):
    s = unicodedata.normalize('NFKD', (s or '').lower())
    return ''.join(c for c in s if not unicodedata.combining(c)).replace('œ', 'oe').replace('æ', 'ae')


def words(s):
    return [w for w in re.split(r'[^a-z0-9]+', fold(s)) if len(w) >= 3]


def get(url, binary=False):
    req = urllib.request.Request(url, headers={
        'User-Agent': UA, 'Accept': 'text/html,application/xml;q=0.9,*/*;q=0.8', 'Accept-Language': 'fr-FR,fr;q=0.9',
        'Accept-Encoding': 'gzip'})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
            if data[:2] == b'\x1f\x8b':
                data = gzip.decompress(data)
    except urllib.error.HTTPError as e:
        if e.code in (403, 429):
            raise Refused(f'{url} : HTTP {e.code}')
        return None
    except Exception as e:  # réseau : page ignorée
        print('  erreur', url, e)
        return None
    text = data.decode('utf-8', 'replace')
    if 'captcha' in text[:20000].lower() and 'tenant_id' not in text:
        raise Refused(f'{url} : captcha')
    return text


def sitemap_slugs():
    index = get(f'{SITE}/sitemap.xml') or ''
    maps = [m for m in re.findall(r'<loc>([^<]+)</loc>', index) if 'sitemap-clubs' in m]
    slugs = []
    for m in maps:
        time.sleep(PAUSE)
        body = get(m) or ''
        found = re.findall(r'<loc>https://playtomic\.com/clubs/([a-z0-9][a-z0-9-]{0,150})</loc>', body)
        print(f'{m} : {len(found)} clubs')
        slugs += found
    return list(dict.fromkeys(slugs))


def targets(zone_path):
    """Mots distinctifs des noms et villes des clubs de la carte dans les pays de la zone."""
    data = json.load(open(zone_path))
    fields = data['fields']
    names, cities = set(), set()
    for row in data['clubs']:
        c = dict(zip(fields, row))
        if (c.get('country') or 'FR') not in ZONE:
            continue
        for w in words(c.get('name', '')):
            if len(w) >= 4 and w not in GENERIC:
                names.add(w)
        for w in words(c.get('city', '')):
            if len(w) >= 4 and w not in CITY_STOP and w not in GENERIC:
                cities.add(w)
    return names, cities


def candidates(slugs, names, cities, done):
    """Slugs à lire, les plus probables d'abord : une ville de la zone dans le slug, puis un mot du nom d'un club."""
    first, second = [], []
    for s in slugs:
        if s in done:
            continue
        ws = [w for w in s.split('-') if len(w) >= 4 and w not in GENERIC]
        if any(w in cities for w in ws):
            first.append(s)
        elif any(w in names for w in ws):
            second.append(s)
    return first + second


def balanced(text, start):
    depth, in_str, i = 0, False, start
    while i < len(text):
        ch = text[i]
        if in_str:
            if ch == '\\':
                i += 1
            elif ch == '"':
                in_str = False
        elif ch == '"':
            in_str = True
        elif ch == '{':
            depth += 1
        elif ch == '}':
            depth -= 1
            if depth == 0:
                return text[start:i + 1]
        i += 1
    return None


def fallback(obj):
    """Objet illisible en JSON (échappement inattendu) : les champs utiles lus un par un."""
    def val(key):
        m = re.search(r'"%s"\s*:\s*"([^"]*)"' % key, obj)
        return m.group(1) if m else ''
    co = re.search(r'"coordinate"\s*:\s*\{\s*"lat"\s*:\s*(-?[0-9.]+)\s*,\s*"lon"\s*:\s*(-?[0-9.]+)', obj)
    sports = re.search(r'"sport_ids"\s*:\s*\[([^\]]*)\]', obj)
    return {
        'tenant_id': val('tenant_id'), 'tenant_name': val('tenant_name'), 'slug': val('slug'),
        'address': {'postal_code': val('postal_code'), 'city': val('city'), 'country_code': val('country_code'),
                    'coordinate': {'lat': co.group(1), 'lon': co.group(2)} if co else {}},
        'sport_ids': re.findall(r'"([A-Z_]+)"', sports.group(1)) if sports else [],
    }


def parse_club(page, slug):
    """Le club d'une page /clubs/<slug> (objet « tenant » de la page)."""
    text = page.replace('\\"', '"').replace('\\\\', '\\')
    for m in re.finditer(r'"tenant"\s*:\s*\{', text):
        obj = balanced(text, m.end() - 1)
        if not obj or '"tenant_id"' not in obj:
            continue
        try:
            t = json.loads(obj)
        except ValueError:
            t = fallback(obj)
        if not isinstance(t, dict):
            continue
        if t.get('slug') and t.get('slug') != slug:
            continue
        addr = t.get('address') or {}
        co = addr.get('coordinate') or {}
        try:
            lat, lon = float(co.get('lat')), float(co.get('lon'))
        except (TypeError, ValueError):
            lat = lon = None
        sports = t.get('sport_ids') or []
        return {
            'id': str(t.get('tenant_id') or '').lower(),
            'slug': slug,
            'name': (t.get('tenant_name') or '').strip(),
            'lat': round(lat, 6) if lat is not None else None,
            'lon': round(lon, 6) if lon is not None else None,
            'cc': str(addr.get('country_code') or '').upper(),
            'pc': str(addr.get('postal_code') or '').strip(),
            'city': str(addr.get('city') or '').strip(),
            'padel': (not sports) or ('PADEL' in sports),
        }
    return None


def main():
    zone_path, previous_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
    previous = {}
    if previous_path and os.path.exists(previous_path):
        try:
            previous = json.load(open(previous_path)).get('pages', {})
        except ValueError:
            previous = {}
    now = int(time.time())
    done = {s for s, p in previous.items() if now - p.get('at', 0) < REFRESH_DAYS * 86400}
    pages = dict(previous)
    started = time.time()
    stopped = ''
    try:
        slugs = sitemap_slugs()
        print(f'clubs dans le sitemap : {len(slugs)}')
        names, cities = targets(zone_path)
        todo = candidates(slugs, names, cities, done)
        print(f'pages à lire : {len(todo)} (déjà lues : {len(done)}) ; au plus {MAX_PAGES} cette fois')
        read = 0
        for slug in todo:
            if read >= MAX_PAGES or time.time() - started > MAX_MINUTES * 60:
                stopped = 'limite du passage atteinte (la suite au prochain passage)'
                break
            time.sleep(PAUSE)
            page = get(f'{SITE}/clubs/{slug}')
            read += 1
            club = parse_club(page, slug) if page else None
            # Hors de la zone : seulement le pays (pour ne pas relire la page), rien d'autre n'est gardé.
            pages[slug] = {'at': now, **({'club': club} if club and club['cc'] in ZONE else {'cc': club['cc']} if club else {})}
            if read % 100 == 0:
                print(f'  {read} pages lues, {sum(1 for p in pages.values() if p.get("club", {}).get("cc") in ZONE)} clubs de la zone')
    except Refused as e:
        stopped = f'REFUS de Playtomic, arrêt : {e}'
    clubs = [p['club'] for p in pages.values()
             if p.get('club') and p['club']['cc'] in ZONE and p['club']['padel'] and p['club']['lat'] is not None
             and p['club']['id']]
    clubs.sort(key=lambda c: (c['cc'], c['pc'], c['slug']))
    out = {
        'v': 1,
        'generated': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
        'source': 'playtomic.com (annuaire public)',
        'fields': ['id', 'slug', 'name', 'lat', 'lon', 'cc', 'pc', 'city'],
        'clubs': [[c['id'], c['slug'], c['name'], c['lat'], c['lon'], c['cc'], c['pc'], c['city']] for c in clubs],
        'pages': pages,
    }
    json.dump(out, open(out_path, 'w'), ensure_ascii=False, separators=(',', ':'))
    by = {}
    for c in clubs:
        by[c['cc']] = by.get(c['cc'], 0) + 1
    print(f'clubs Playtomic de la zone : {len(clubs)} {by}')
    if stopped:
        print(stopped)


if __name__ == '__main__':
    main()
