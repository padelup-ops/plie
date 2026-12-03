# Tilawa : suivi de récitation (prototype)

Sourate al-Baqara dans la qirâ'a d'Ibn Kathîr, riwayat d'al-Bazzi et de Qunbul. On récite, le texte suit mot à mot ; la ṣila du hâ' du pronom et du mîm al-jamʿ est en rouge.

- `tilawa.html` : la page telle que publiée dans Claude (dictée de la plateforme).
- `site/` : la même page en site autonome (reconnaissance vocale du navigateur, Safari sur iPhone ou Chrome), publiée sur Netlify par le workflow « Clapet - site » (dossier `tilawa/site`).
- `site/baqara.json` : les 285 versets (compte mecquois), mot par mot ; `q` donne la lecture de Qunbul quand elle diffère de celle d'al-Bazzi.

Texte et polices : Complexe du Roi Fahd pour l'impression du Noble Coran (KFGQPC), via le dépôt public ibnhazm/kfgqpc (BazziData_v07, QumbulData_v07).
