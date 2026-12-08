"""Liste des clubs Playtomic pour l'app : le fichier de collecte sans le suivi des pages lues."""
import json
import sys

data = json.load(open(sys.argv[1]))
data.pop('pages', None)
json.dump(data, open(sys.argv[2], 'w'), ensure_ascii=False, separators=(',', ':'))
print('clubs Playtomic embarqués :', len(data.get('clubs', [])))
