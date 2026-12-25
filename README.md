# RimWorld multijoueur : les mods du groupe

Tout ce qu'il faut pour jouer ensemble à RimWorld 1.7 avec le mod **RimWorld Multiplayer**, avec exactement les mêmes mods, les mêmes versions et les mêmes réglages.
Presque tous les mods viennent du Steam Workshop. Les autres sont posés par un petit installateur.

## Installation (une seule fois)

1. **RimSort** : installe [RimSort](https://github.com/RimSort/RimSort/releases/latest) (le fichier qui finit par `Windows_x86_64.msi`). Au premier lancement, laisse-le trouver les dossiers de RimWorld.
2. **L'installateur** : télécharge [**Installer.bat**](https://github.com/MrRaysor/RimWorld-Modpack-Multijoueur/releases/latest/download/Installer.bat) et garde-le, sur ton Bureau par exemple.
   RimWorld fermé, double-clic dessus. Si Windows affiche « Windows a protégé votre ordinateur » : « Informations complémentaires », puis « Exécuter quand même ».
3. **Les mods du Workshop** : la première fois, il en manque beaucoup. Ouvre RimSort, sans lancer RimWorld : il signale les mods manquants. Choisis **Download with Steam client** (Steam ouvert), attends la fin, puis relance `Installer.bat`.

Il doit finir par **« Prêt »**. Sinon, il dit quoi faire.

## Avant chaque session

Ferme RimWorld, laisse Steam finir ses téléchargements, puis relance le même `Installer.bat`. Il :

- met à jour les mods du groupe (il ne retélécharge que ce qui a changé) ;
- écrit la liste de mods de l'hôte, dans le même ordre ;
- recopie ses réglages de mods. Tes réglages de caméra et d'interface ne changent pas ;
- compare chaque mod du Workshop avec la version de l'hôte, et te dit quoi faire si elle diffère ;
- vérifie tout, fichier par fichier.

Ensuite, ne change ni mod, ni réglage de mod avant la partie.

## Ce qu'il touche sur ton PC

- Dans le dossier `Mods` de RimWorld : seulement les mods du groupe listés plus bas. Les anciennes versions sont gardées dans `Anciens mods du groupe`, à côté.
- Ta liste de mods et tes réglages de mods : copiés avant dans `Sauvegardes session`, dans `%USERPROFILE%\AppData\LocalLow\Ludeon Studios\RimWorld by Ludeon Studios`.
- Les mods du Workshop : seulement si tu réponds oui quand il propose de les faire reprendre par Steam.
- **Jamais tes parties sauvegardées.** Il n'envoie rien sur toi : il demande seulement à Steam les numéros de version des mods.

Pour rejouer seul avec ta liste d'avant : recharge-la dans RimSort, ou reprends `ModsConfig.xml` dans `Sauvegardes session`.

## Mods du groupe servis ici

| Mod | Rôle |
|---|---|
| Raysor's Multiplayer Fixes | Corrige des défauts multijoueur rencontrés avec notre liste. Ni contenu, ni équilibrage. |
| Exodia Mechanoids | Mécanoïdes à assembler et à personnaliser. |
| Mecha Outposts | Des mécanoïdes dans les avant-postes. |
| Raysor - Faction Leader Fix | Évite que la création du monde s'arrête quand un chef de faction ne peut pas être généré. |
| Raysor - Loadout Fix | Les colons vont chercher les armes de leur équipement (Rules of Engagement) partout sur la carte. |

Ils sont dans la release [`mods`](https://github.com/MrRaysor/RimWorld-Modpack-Multijoueur/releases/tag/mods) ; chaque session a la sienne, avec la liste et les réglages. Rien n'est à télécharger à la main, sauf `Installer.bat`.

## Licences et crédits

- **RimWorld Multiplayer** est de General1337 : [page du Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3825809806). Il n'est pas redistribué ici ; Steam l'installe, comme tous les mods du Workshop.
- Les cinq mods ci-dessus sont de Raysor. Exodia Mechanoids contient l'API du mod Multiplayer de Zetrith, sous licence MIT. Détail : [LICENCES.txt](LICENCES.txt).
- RimWorld est de Ludeon Studios. Ce dépôt n'est lié ni à Ludeon Studios, ni à l'auteur de RimWorld Multiplayer.

Les scripts lancés par `Installer.bat` sont lisibles dans [scripts](scripts). Nouveautés de l'installateur : [NOTES.md](NOTES.md).
