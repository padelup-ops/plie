# plie — notes pour les sessions Claude

## RetroFold (`retrofold/`)

**Avant chaque nouvelle version de RetroFold** (demande du propriétaire, 2 janvier 2027 : « pour les prochaines
mises à jour, pense à vérifier si les versions des deux émulateurs sont mises à jour dans le projet d'origine ») :

```
bash retrofold/tools/check_upstream.sh
```

Le script compare les deux moteurs repris d'autres projets avec leur projet d'origine :

- **3DS** : le cœur libretro officiel d'Azahar (`retrofold/tools/fetch_azaharcore.sh`, `VERSION` et `SHA256`),
  projet https://github.com/azahar-emu/azahar.
- **Switch** : le moteur sans JIT (`retrofold/switch-core/`, version dans `retrofold/switch-core/UPSTREAM`),
  projet https://github.com/kestrellab/switch-interp-lab (branche `exp/iphone-share`).

S'il annonce une version plus récente : la reprendre si elle est meilleure (le script dit quels fichiers
changer), reposer les patches propres à RetroFold (`retrofold/switch-core/Tools/patches/melonx/0058` et
suivants), mettre `retrofold/NOTICE.md` à jour, puis refaire les essais (`retrofold-cores.yml` pour le moteur
Switch, `retrofold-gamepak-test.yml` pour l'app) avant d'envoyer la version. Le dire au propriétaire dans le
compte rendu, que la version ait changé ou non.

Rappels utiles :

- Le projet Xcode n'est pas synchronisé avec le dossier : ne pas ajouter de fichier `.swift` (les `.c` / `.h`
  du paquet `retrofold/GBCore` sont pris tout seuls).
- Textes de l'app : `retrofold/RetroCartridge/Localizable.xcstrings` (anglais en source, français traduit).
- RetroFold est sous GPL v3 ; chaque partie reprise et sa licence sont dans `retrofold/NOTICE.md`.
- Ne jamais mettre dans le dépôt de jeux, de firmware ni de clés (`prod.keys`).
