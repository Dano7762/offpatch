# Journal des versions

Les dates sont celles de la publication sur GitHub. Le détail session par session est dans [docs/TODO.md](docs/TODO.md), la référence fonctionnelle dans le [cahier des charges](docs/CAHIER-DES-CHARGES.md).

## 1.1.3 (24 décembre 2026)

### Corrigé

- La fenêtre se fermait seule à la fin de « Vérifier les nouveautés » ou de « Mettre à jour le dépôt », au moment d'afficher le bilan. Le dépôt, lui, était complet : la mise à jour et la purge étaient déjà terminées. Une erreur d'affichage ne ferme plus la fenêtre pendant un traitement, et un arrêt sur erreur affiche désormais un message.

## 1.1.2 (24 décembre 2026)

### Corrigé

- Windows 11 : les cumulatives de novembre et décembre 2026 exigent une version minimale de Windows (mise à jour du 10 juin 2025 en 24H2 et 25H2, du 22 septembre 2026 en 26H2). Sur un PC plus ancien, OffPatch installe d'abord une cumulative relais (KB5124010), redémarre, puis installe la cumulative du mois. Si le relais manque au dépôt, la cumulative est ignorée avec son motif. **Mettre à jour le dépôt après l'installation de cette version** : environ 4,4 Go de plus en x64 et 4,1 Go en ARM64, une seule fois.
- Purge du dépôt : la dernière cumulative d'une version de Windows 11 sortie du support est conservée. Elle aurait été effacée dès que Microsoft aurait cessé de couvrir cette version dans les nouvelles cumulatives.
- Erreur DISM 0x800f081f : le journal et le rapport indiquent la réparation proposée par Microsoft.

### Sécurité

- `C:\ProgramData\OffPatch` n'est plus modifiable que par les administrateurs. Un compte sans privilège pouvait créer ce dossier d'avance et remplacer le script de reprise, lancé avec les droits d'administrateur après un redémarrage. Un dossier existant aux droits trop larges est renommé en `OffPatch.ancien_<horodatage>`, sans rien supprimer. Terminer les sessions en cours avant de changer de version : une reprise en attente dans l'ancien dossier ne serait pas retrouvée.
- Sans droits d'administrateur (`Plan` et `Report` en ligne de commande), les journaux vont dans `%LOCALAPPDATA%\OffPatch\logs\`.

## 1.1.1 (3 décembre 2026)

### Corrigé

- La mise à jour du dépôt cherchait dans le catalogue sur deux mois seulement (le mois courant et le précédent). Microsoft ne publie pas de cumulative .NET tous les mois, et avant le Patch Tuesday le mois courant est encore vide : début décembre 2026, aucune cumulative .NET n'était retenue pour Windows 10 (la dernière date d'octobre). La recherche porte maintenant sur trois mois (`monthsToSearch` à 3 dans `config\catalog-queries.json`). Pour mettre à jour une installation 1.1.0, il suffit de remplacer ce fichier.

## 1.1.0 (12 novembre 2026)

### Ajouté

- Onglet Dépôt : barre de progression globale du téléchargement, calculée en octets sur l'ensemble des fichiers. Le texte garde le fichier en cours (« Fichier 2/8 : nom, reçu / taille (%) ; total % ») et se rafraîchit toutes les 2 s. Pour l'ODT et les sources Office, qui n'indiquent pas leur progression, la barre tourne sans pourcentage.
- Onglets Dépôt et Ce PC : la zone des dernières lignes du journal se redimensionne en faisant glisser la séparation avec la liste du dessus.

### Corrigé

- Quand BITS croit le PC sans réseau alors qu'il a Internet (« Il n'existe actuellement aucune connexion réseau active »), chaque fichier échouait au bout de 5 min sans qu'un seul octet soit reçu. Après 60 s en erreur passagère sans aucun octet, BITS est maintenant jugé indisponible (avertissement au journal) et le téléchargement passe par HttpClient, avec les mêmes contrôles : domaines autorisés, https, aucune redirection suivie.

## 1.0.0 (25 octobre 2026)

Première version stable.

### Ajouté depuis la bêta

- Assistant « Préparer un support… » dans l'onglet Dépôt, et action `Support` de la ligne de commande. On choisit le lecteur, les versions de Windows et les sources Office à embarquer. L'assistant refuse un lecteur en FAT32 (la cumulative Windows 11 x64 dépasse 4 Go), un lecteur trop petit, le lecteur de l'outil, ou un lecteur qui porte des dossiers `app`, `config`, `tools` ou `depot` étrangers à OffPatch.
- Copie de l'outil et du dépôt filtré, dossier par dossier, avec un manifeste réduit à ce que porte la clé. Les dossiers du dépôt qui ne servent plus sont retirés de la clé, son dossier `rapports\` n'est jamais touché.
- Rapatriement sur le PC du dépôt des rapports d'intervention restés sur la clé, avant la copie.
- Vérification de la clé après la copie : tailles, puis SHA-256 de chaque fichier du dépôt. En cas d'écart, le bilan dit de ne pas utiliser la clé en l'état.

### Modifié

- Point de restauration avant la première étape : désactivé par défaut (`client.createRestorePointBeforeSession` à `false`). Seul le cas « protection du système inactive » a pu être vérifié sur des PC réels. L'option se réactive dans `config\settings.json`.
- README refait : mise en place, routine mensuelle, déroulé sur le PC client, dépannage.

### Corrigé

- Avec `-WhatIf` sur un outil neuf, le dossier `logs` n'était pas créé et chaque ligne du journal affichait « Journal inaccessible ». Le journal s'ouvre maintenant aussi en essai à blanc.

### Validé

- T2 (partie Windows), T3, T5, T7 et T8 conformes, sur machines virtuelles, sur clé réelle et sur runners GitHub.
- Restent à voir sur de vrais PC clients, après la 1.0.0 : T1 (Windows 11 26H2 installé depuis une ISO), T4 (Windows 10 inscrit à l'ESU), T6 (Windows 11 ARM64 avec Office), et la mise à jour d'un Office Click-to-Run installé (partie Office de T2).

## 0.6.0-beta.1 (22 octobre 2026)

Première pré-version publique.

- Dépôt : cumulatives Windows 11 (24H2, 25H2, 26H2, x64 et ARM64) et Windows 10 22H2 (ESU) avec leurs prérequis, enablement package 26H2, cumulatives .NET Framework, plateforme et définitions Defender, sources Office par canal (Current, LTSC 2024, LTSC 2021) par l'Office Deployment Tool. Interrogation directe du Microsoft Update Catalog, contrôle de la signature et du SHA-256, dépôt sans doublons, purge selon la rétention.
- PC client : relevé du système, contrôles préalables, plan avec les redémarrages, installation manuelle ou automatique, reprise seule après chaque redémarrage (même si la clé change de lettre), rapport d'intervention HTML.
- Interface WPF (onglets Ce PC, Dépôt, Journal) et ligne de commande `app\OffPatch-Cli.ps1`.
