# Instructions pour Muse : mettre iCloud en place pour le lien familial d'AyahDuo

Rédigé le 2 janvier 2027. À suivre tel quel, dans l'ordre. Compter un quart d'heure. Tout se fait dans un
navigateur, avec le compte développeur Apple de Hamza : aucun Mac, aucun Xcode.

## 1. À quoi ça sert

Dans AyahDuo, un parent peut relier un deuxième appareil (le téléphone d'un parent et la tablette de l'enfant).
Les deux appareils se parlent par l'iCloud de la famille. Pour que cela marche dans l'appli publiée, Apple demande
trois choses faites une fois à la main : un conteneur iCloud, ce conteneur rattaché à l'appli, et le « schéma »
(la liste des types de données) déployé en production.

À ne pas faire :

- ne toucher à aucune autre appli ni à aucun autre conteneur du compte ;
- ne créer aucun autre type ni aucun autre champ que ceux écrits ici. **Ce qui est déployé en production ne se
  supprime plus jamais** : une faute de frappe y reste. Respecter les majuscules : `Member`, `Clip`, `state`, `audio` ;
- ne rien supprimer, ne pas cliquer sur « Reset Environment » ;
- ne rien soumettre à la validation d'Apple.

Si un écran ne ressemble pas à ce qui est décrit, ou si une étape échoue : s'arrêter là et le rapporter (§7), sans
improviser.

## 2. Créer le conteneur iCloud

1. Ouvrir https://developer.apple.com/account → **Certificats, identifiants et profils** → **Identifiants**
   (Identifiers).
2. Bouton **+** à côté du titre. Choisir **iCloud Containers**, puis **Continuer**.
3. Remplir :

   | Champ | Valeur |
   |---|---|
   | Description | `AyahDuo` |
   | Identifier | `iCloud.com.padelup.ayahduo` |

   Si le champ affiche déjà « iCloud. » devant la zone de saisie, ne taper que `com.padelup.ayahduo`.
4. **Continuer**, puis **Enregistrer** (Register).
5. Vérifier dans la liste (filtre en haut à droite : **iCloud Containers**) que la ligne s'appelle exactement
   `iCloud.com.padelup.ayahduo`, avec un seul « iCloud. » au début.

## 3. Rattacher le conteneur à l'appli

1. Toujours dans **Identifiants**, remettre le filtre sur **App IDs** et ouvrir `com.padelup.ayahduo`.
2. Dans la liste des capacités (Capabilities), trouver **iCloud**. La case doit être cochée, avec l'option
   **Include CloudKit support (requires Xcode 6)**. Si elle ne l'est pas, la cocher et choisir cette option.
3. Cliquer sur **Configure** (ou **Edit**) sur la ligne iCloud. Cocher `iCloud.com.padelup.ayahduo` et seulement lui.
   **Continuer**.
4. En haut de la page : **Enregistrer** (Save), puis **Confirmer**. L'avertissement sur les profils
   d'approvisionnement est normal : ils sont refaits automatiquement au prochain build.
5. Ne rien changer d'autre sur cette page. En particulier, **Push Notifications** reste cochée.

## 4. Créer les deux types de données, en développement

1. Ouvrir https://icloud.developer.apple.com → **CloudKit Database**.
2. En haut, choisir le conteneur `iCloud.com.padelup.ayahduo`. Juste à côté, l'environnement doit être
   **Development**.
3. Dans le menu de gauche : **Schema** → **Record Types**.
4. Bouton **+** (New Type). Nom : `Member`. Puis **Add Field** :

   | Nom du champ | Type |
   |---|---|
   | `state` | String |

   **Save**.
5. Bouton **+** de nouveau. Nom : `Clip`. Puis deux champs :

   | Nom du champ | Type |
   |---|---|
   | `state` | String |
   | `audio` | Asset |

   **Save**.

Ne pas ajouter d'index, ne pas toucher aux rôles de sécurité : les réglages par défaut conviennent.

## 5. Faire naître le type `cloudkit.share`

L'appli partage un espace entre les deux appareils. Pour cela, Apple a besoin d'un type de données à lui,
`cloudkit.share`. On ne peut pas le créer à la main comme les deux autres : Apple le crée tout seul la première fois
qu'un partage est fait. S'il manque au moment du déploiement, relier deux appareils échouera dans l'appli publiée.
On fait donc un partage d'essai dans la console.

1. Toujours en **Development**. Menu de gauche : **Data** → **Zones**.
2. Base de données : **Private Database**. Si la console demande avec quel compte iCloud agir (« Act as iCloud
   Account »), se connecter avec le compte Apple en cours.
3. Bouton **+** (New Zone). Nom : `essai-muse`. **Save**.
4. Ouvrir la zone `essai-muse`, puis cliquer sur **Configure Zone Wide Sharing…**. Laisser les réglages proposés
   et valider (**Save**).
5. Retourner dans **Schema** → **Record Types**. La liste doit maintenant contenir quatre types : `Clip`, `Member`,
   `Users` et **`cloudkit.share`**.
   - Si `cloudkit.share` n'y est pas, ou si le bouton de l'étape 4 n'existe pas : **s'arrêter, ne pas déployer**, et
     le rapporter. Il existe un autre moyen, mais ce n'est pas à Muse de le faire.
6. Ménage : revenir dans **Data** → **Zones** → **Private Database**, et supprimer la zone `essai-muse` (elle seule).
   Le type `cloudkit.share` reste.

## 6. Déployer en production

1. Menu de gauche, en bas : **Deploy Schema Changes…**.
2. La fenêtre montre ce qui va partir en production. On doit y voir `Member` (champ `state`) et `Clip` (champs
   `state` et `audio`). S'il y a quoi que ce soit d'autre que ces deux types et `cloudkit.share`, annuler et le
   rapporter.
3. **Deploy**.
4. Vérifier : en haut, passer l'environnement sur **Production**, puis **Schema** → **Record Types**. On doit voir
   `Clip`, `Member`, `Users` et `cloudkit.share`. Si `cloudkit.share` manque en production, ne rien tenter de plus :
   le rapporter.

## 7. Ce qu'il faut rapporter à Hamza

- le nom exact du conteneur créé ;
- le conteneur est rattaché à `com.padelup.ayahduo` : oui ou non ;
- la liste des types visibles en **Development**, puis en **Production** ;
- tout ce qui était différent de ces instructions (un bouton au nom différent, un message d'erreur : le recopier
  mot pour mot).

## 8. Ensuite (ce n'est plus pour Muse)

Un nouveau build TestFlight est lancé : il reçoit alors ses droits iCloud tout seul. Hamza essaie le lien sur deux
appareils : Espace parent › Lien familial › créer le lien sur le premier, ouvrir l'invitation sur le second.
