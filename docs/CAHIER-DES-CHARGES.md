# OffPatch : cahier des charges

Version 1.45 du 24 décembre 2026.

## 1. Contexte

J'utilisais WSUS Offline Update pour télécharger une seule fois les mises à jour Windows et Office, puis les installer sur des PC fraîchement installés sans tout retélécharger à chaque fois. L'outil n'est plus en état de servir. La dernière version stable de la Community Edition (12.6.1) date de décembre 2021. Un fork a sorti des bêtas 12.7 en février 2025 pour Windows 11 24H2, mais elles reposent sur des listes de liens statiques à maintenir à la main. Le volet Office ne gère que les versions MSI, qui ne sont plus supportées.

La maintenance de Windows a changé et rend un outil plus simple possible :

- Windows 11 24H2, 25H2 et 26H2 partagent la même branche de maintenance et reçoivent les mêmes cumulatives mensuelles. La 26H2 est sortie le 29 septembre 2026 sous forme d'enablement package. Les éditions Famille et Professionnel de la 24H2 ne reçoivent plus de mises à jour après le 13 octobre 2026.
- Windows 10 22H2 est sorti du support le 14 octobre 2025. Le 25 juin 2026, Microsoft a prolongé l'ESU grand public jusqu'au 12 octobre 2027. L'ESU commercial peut aller jusqu'au 10 octobre 2028.
- Office 2016 et 2019 ne sont plus supportés depuis octobre 2025. Office 2021 et 2024, en boîte comme en LTSC, sont en Click-to-Run et se déploient avec l'Office Deployment Tool (ODT).

Pour chaque cible, il y a donc chaque mois une poignée de fichiers : la cumulative Windows et ses éventuels prérequis, la cumulative .NET, les définitions Defender et, pour Office, une source par canal.

Usage visé : je prépare les PC un par un, à l'atelier ou chez le client. Il n'y a ni parc à gérer, ni serveur, ni réseau à exploiter.

## 2. Objectifs

1. Télécharger une fois par mois et installer sur autant de PC que nécessaire sans retélécharger.
2. Un PC ressort à jour : Windows, .NET, Defender et, s'il en a un, son Office Click-to-Run dans la dernière build de son canal. OffPatch installe uniquement des mises à jour : il n'installe jamais Windows ni Office, ne gère aucune clé de produit et ne retire aucun produit.
3. Le même outil sert dans deux situations :
   - le dépôt est mis à jour sur mon poste, puis copié sur un support (clé ou SSD) ;
   - le support est autonome : on y lance aussi le téléchargement, depuis n'importe quel PC connecté.
4. Deux modes d'installation au choix : automatique, avec redémarrages et reprise gérés, ou manuel, étape par étape.
5. Chaque intervention laisse un rapport par PC.

## 3. Périmètre

### 3.1 Systèmes cibles

| Code cible | Système | Versions | Architecture | Remarque |
|---|---|---|---|---|
| `win11-x64` | Windows 11 | 24H2, 25H2, 26H2 | x64 | Branche de maintenance commune |
| `win11-arm64` | Windows 11 | 24H2, 25H2, 26H2 | ARM64 | Tests sur matériel réel uniquement |
| `win10-x64` | Windows 10 | 22H2 (build 19045) | x64 | Seulement si l'ESU est actif sur le PC |

Tout le reste est détecté puis refusé avec un message clair, sans rien installer : Windows 11 23H2 et antérieurs, Windows 10 avant 22H2, x86, Windows Server, Windows 11 26H1 (plateforme différente, réservée à certains PC ARM).

### 3.2 Contenus gérés

| Code catégorie | Contenu | Cibles | Source |
|---|---|---|---|
| `windows-checkpoint` | Cumulatives « checkpoint » prérequises | Windows 11 | Microsoft Update Catalog |
| `windows-bridge` | Cumulative relais : minimum exigé par Microsoft avant les cumulatives récentes (R-20) | Windows 11 | Élément épinglé (`config/pinned-items.json`) |
| `windows-ssu` | Mise à jour autonome de la pile de maintenance (SSU), prérequise sur les images anciennes | Windows 10 | Élément épinglé (`config/pinned-items.json`) |
| `windows-lcu` | Dernière cumulative Windows | Toutes | Microsoft Update Catalog |
| `windows-ekb` | Enablement package 26H2 | Windows 11 24H2 et 25H2 | Élément épinglé (`config/pinned-items.json`) : lien direct Microsoft, l'enablement package n'est pas indexé au catalogue (R-03) |
| `dotnet` | Cumulative .NET Framework | Toutes | Microsoft Update Catalog |
| `defender-platform` | Mise à jour de la plateforme Microsoft Defender (KB4052623) | Toutes | Microsoft Update Catalog, canal « Current Channel (Broad) » uniquement |
| `defender` | Définitions Microsoft Defender (mpam-fe.exe) | Toutes | Lien de téléchargement Microsoft |
| `office-source` | Source locale d'un canal Office, pour mettre à jour l'Office Click-to-Run déjà installé sur ce canal | Toutes | ODT `/download` |

Les points encore incertains (titres exacts du catalogue, prérequis checkpoint, enablement package, ESU) sont listés dans `RECHERCHE.md` et tranchés en phase 0.

### 3.3 Office : sources par canal

OffPatch met à jour l'Office Click-to-Run déjà installé sur le PC, depuis la source locale de son canal. Il n'installe pas Office, ne retire aucun produit et ne gère aucune clé de produit ni activation : le XML de mise à jour ne contient aucun élément de licence (6.3). Mesuré sur runner (R-08) : un Office LTSC 2024 muni d'une clé garde la même licence et les mêmes 5 derniers caractères de clé après la mise à jour par `/configure` ; le cas d'un Office en boîte activé par compte Microsoft reste à observer sur intervention réelle.

| Source | Canal ODT | Office mis à jour (exemples) | Langues par défaut |
|---|---|---|---|
| `current` | Current | Office 2024 et 2021 en boîte, Microsoft 365 Famille ou Personnel préinstallés | `fr-fr`, `en-us` |
| `perpetualvl2024` | PerpetualVL2024 | Office LTSC 2024 | `fr-fr` |
| `perpetualvl2021` | PerpetualVL2021 | Office LTSC 2021 | `fr-fr` |

Le canal de l'Office installé est lu dans le registre Click-to-Run (8.3) ; il désigne la source à utiliser. Un Office sur un canal absent du dépôt est laissé tel quel, `NotApplicable` avec le motif « canal absent du dépôt ». Office 2016 et Office 2019, en boîte comme en LTSC, ne sont plus pris en charge par Microsoft depuis octobre 2025 : détectés, ils ne sont pas mis à jour, étape `NotApplicable` avec le motif « Office 2016/2019 : fin de support Microsoft (octobre 2025) », et le rapport recommande de passer à une version prise en charge (décision de David du 2026-10-06, sans essai). Office 2019 en boîte est pourtant sur le canal Current, avec le même identifiant que Office 2024 (R-08) : la règle de fin de support passe donc avant celle du canal. Office est en 64 bits, y compris sur les PC ARM64 (R-07). La liste des langues est réglable par source ; une mise à jour ne peut utiliser que des langues présentes dans la source, puisque le repli sur le CDN est désactivé (8.5).

### 3.4 Hors périmètre de la v1

- Gestion de parc, déploiement réseau, serveur WSUS.
- Pilotes, runtimes Visual C++, logiciels tiers.
- Installation de Windows ou d'Office, retrait d'un produit, clés de produit et activation : OffPatch n'installe que des mises à jour.
- Office installé en MSI : non applicable (« aucun Office Click-to-Run »).
- Canaux Microsoft 365 Apps d'entreprise (Monthly Enterprise, Semi-Annual Enterprise) : aucune source dans le dépôt, `NotApplicable` « canal absent du dépôt ». Voir la section 14.
- Création ou modification d'ISO.
- Mises à niveau de version majeure (Windows 11 23H2 vers 24H2, Windows 10 vers 11). Elles passent par une ISO récente.
- Windows Server, Windows x86, Office 32 bits.
- Ouverture de session automatique après redémarrage.

## 4. Principes d'architecture

1. Un seul outil avec deux faces. La face Dépôt télécharge et a besoin d'Internet. La face Installation applique les mises à jour et ne contacte jamais Internet.
2. Le manifeste `depot/manifest.json` est le contrat entre les deux faces. L'installation ne lit que lui et les fichiers qu'il référence.
3. Toute la logique vit dans un module PowerShell. L'interface WPF et le script en ligne de commande ne sont que deux façades sur ce module.
4. L'outil est portable. Sa racine est retrouvée grâce au fichier marqueur `offpatch.root` et le dépôt ne stocke aucun chemin absolu.
5. Les données qui changent avec Microsoft (titres du catalogue, product IDs, URL, domaines) sont dans `config/`. Le code n'en contient aucune.
6. Windows PowerShell 5.1, x64 et ARM64, aucune installation sur le PC client.

## 5. Arborescence

```text
OffPatch/
├── Lancer-OffPatch.cmd            Point d'entrée : élévation UAC, stratégie d'exécution contournée
├── offpatch.root                  Fichier marqueur de la racine (contient un identifiant d'installation)
├── CLAUDE.md
├── README.md
├── PSScriptAnalyzerSettings.psd1
├── app/
│   ├── OffPatch.ps1               Lance l'interface WPF (paramètre -Resume pour la reprise)
│   ├── OffPatch-Cli.ps1           Mêmes opérations sans interface
│   ├── resume.ps1                 Amorce de reprise, copiée dans ProgramData avant un redémarrage
│   ├── module/OffPatch/
│   │   ├── OffPatch.psd1
│   │   ├── OffPatch.psm1
│   │   ├── Public/                Une fonction exportée par fichier
│   │   └── Private/
│   └── gui/
│       ├── MainWindow.xaml
│       ├── OffPatch.png           Logo, PNG à fond transparent (en-tête et icône de la fenêtre)
│       ├── Dialogs/               Récapitulatif du mode auto, préparation de support, attente du support
│       └── *.ps1                  Câblage des événements
├── config/
│   ├── settings.json
│   ├── catalog-queries.json
│   ├── pinned-items.json
│   └── office/
│       ├── sources.json            Sources par canal et par langue (6.3)
│       ├── download.xml.template
│       └── update.xml.template
├── tools/
│   └── odt/                       setup.exe de l'ODT, récupéré par l'outil (hors git)
├── depot/                         Données téléchargées (hors git)
│   ├── manifest.json
│   ├── files/                     Fichiers Windows, .NET et Defender, dédoublonnés
│   │   └── <sha256>/              Un dossier par fichier, nommé par son SHA-256
│   │       └── <nom d'origine>    ex. windows11.0-kb5129195-x64_<sha1>.msu
│   └── office/                    current/ perpetualvl2024/ perpetualvl2021/
├── rapports/                      Rapports d'intervention, un par PC (hors git)
├── logs/                          Journaux de la face Dépôt (hors git)
├── scratch/                       Scripts jetables de la phase de recherche (hors git)
├── tests/
│   ├── Unit/
│   ├── Fixtures/                  Manifestes, sorties DISM et registres simulés
│   └── runner/                    Scripts exécutés sur les runners GitHub (jamais livrés)
├── .github/
│   └── workflows/                 ci.yml, essais sur runners hébergés
└── docs/
    ├── CAHIER-DES-CHARGES.md
    ├── RECHERCHE.md
    └── TODO.md
```

Chaque fichier Windows, .NET ou Defender est rangé seul dans un dossier nommé par son SHA-256, sous son nom d'origine. Un fichier partagé par plusieurs éléments du manifeste (par exemple une cumulative checkpoint jointe à chaque cumulative) n'est stocké qu'une fois. Le dossier ne contient jamais d'autre fichier : DISM cherche les checkpoints dans le dossier du paquet qu'on lui passe et traite toutes les cumulatives qu'il y trouve (R-02).

Sur le PC client, l'outil écrit uniquement dans `C:\ProgramData\OffPatch\` : `state.json`, `resume.ps1`, `temp\` (XML Office générés) et `logs\`. Tout est nettoyé en fin de session, sauf les journaux. Ce dossier est réservé aux administrateurs (11) : lancé sans élévation (`Plan`, `Report` en ligne de commande), l'outil écrit ses journaux dans `%LOCALAPPDATA%\OffPatch\logs\`.

## 6. Configuration

### 6.1 `config/settings.json`

```json
{
  "schemaVersion": 1,
  "targets": ["win11-x64", "win11-arm64", "win10-x64"],
  "windows": {
    "includeEnablementPackage": true,
    "supportedBuilds": { "win10": [19045], "win11": [26100, 26200, 26300] },
    "esuActivationIds": ["f520e45e-7413-4a34-a497-d2765967d094", "1043add5-23b1-4afb-9a0f-64343c8f3f8d", "83d49986-add3-41d7-ba33-87c7bfb5c0fb"]
  },
  "office": {
    "clientEdition": "64"
  },
  "retention": {
    "windowsMonths": { "win11-x64": 1, "win11-arm64": 1, "win10-x64": 2 },
    "officeVersions": 1
  },
  "client": {
    "minFreeSpaceGB": 17,
    "maxAutoReboots": 5,
    "rebootCountdownSeconds": 30,
    "staleDepotWarningDays": 35,
    "odtTimeoutMinutes": 30,
    "createRestorePointBeforeSession": false
  },
  "logging": {
    "level": "INFO"
  },
  "integrity": {
    "trustedRootThumbprints": ["3B1EFD3A66EA28B16697394703A72CA340A05BD5", "8F43288AD272F3103B6FB1428485EA3014C0BCFE"]
  },
  "downloadPages": {
    "defenderDefinitions": {
      "x64": "https://go.microsoft.com/fwlink/?LinkID=121721&arch=x64",
      "arm64": "https://go.microsoft.com/fwlink/?LinkID=121721&arch=arm64"
    },
    "officeDeploymentToolPage": "https://www.microsoft.com/en-us/download/details.aspx?id=49117",
    "windows10ReleaseInformation": "https://learn.microsoft.com/en-us/windows/release-health/release-information"
  },
  "allowedDomains": [
    "www.catalog.update.microsoft.com",
    "catalog.sf.dl.delivery.mp.microsoft.com",
    "catalog.s.download.windowsupdate.com",
    "go.microsoft.com",
    "definitionupdates.microsoft.com",
    "www.microsoft.com",
    "download.microsoft.com",
    "learn.microsoft.com"
  ]
}
```

`downloadPages` regroupe les liens Microsoft hors catalogue : définitions Defender par architecture (redirection vers `definitionupdates.microsoft.com`, R-06) et page de l'Office Deployment Tool, d'où l'outil tire le lien versionné du fichier (`download.microsoft.com`, R-07), page release-information de Windows 10, qui donne l'UBR de chaque cumulative Windows 10 pour la sélection (6.2, R-01). `windows10ReleaseInformation` est obligatoire dès qu'une entrée de `catalog-queries.json` utilise la règle `highestUbrFromReleaseInformation`. Les hôtes atteints restent soumis à `allowedDomains` ; le contrat en ligne hebdomadaire lit ces liens ici.

`windows.supportedBuilds` : builds de base prises en charge par famille (3.1) : `win10` 19045 (22H2), `win11` 26100, 26200 et 26300 (24H2, 25H2, 26H2). Un PC dont la build courante n'y figure pas est refusé au contrôle préalable « cible reconnue » (8.2). Ajouter une version de Windows 11 se fait ici, sans changer le code. Obligatoire, non vide, pour chaque famille présente dans `targets`.

`windows.esuActivationIds` : identifiants d'activation de l'ESU Windows 10 entreprise, années 1, 2 et 3 dans cet ordre, publiés par Microsoft et identiques sur tous les PC (R-04). Un PC Windows 10 a l'ESU « actif (entreprise, année N) » si la classe WMI `SoftwareLicensingProduct` porte l'un d'eux avec `LicenseStatus` 1 ; sinon son ESU est « indétectable » (8.2). Obligatoire, avec des GUID en minuscules, dès que `targets` contient `win10-x64`.

Les valeurs chiffrées sont des valeurs de départ. `minFreeSpaceGB` (en Gio) vaut le pic d'espace consommé sur C: par l'installation d'une cumulative Windows 11 mesuré sur runner, sans redémarrage (10,7 Gio, le plus fort de trois essais), multiplié par 1,5 et arrondi au-dessus : la mesure est un minimum, puisque la phase de redémarrage n'est pas comptée (R-12). La liste `allowedDomains` contient les noms d'hôte réellement atteints, redirections comprises, mesurés en R-13. Règle : nom d'hôte exact, sans joker ni suffixe, `https` seulement. Un lien `http` renvoyé par une source (catalogue, redirection) est réécrit en `https` sur le même hôte ; rien n'est jamais téléchargé en `http`. Un hôte absent de la liste fait refuser le téléchargement, avec un message qui donne l'hôte, l'URL complète et la ligne exacte à ajouter à `allowedDomains`. Elle s'applique aux téléchargements faits par OffPatch lui-même (catalogue, mpam-fe.exe, plateforme Defender, éléments épinglés, ODT). Elle ne s'applique pas au trafic propre de l'ODT pendant `setup.exe /download`, qui contacte ses propres domaines (CDN Office, mais aussi par exemple `ecs.office.com` ou `mrodevicemgr.officeapps.live.com`) : OffPatch ne le contrôle pas, il se contente de le journaliser. L'interface modifie ce fichier quand je change les cibles dans l'onglet Dépôt ; les langues des sources Office sont dans `config/office/sources.json` (6.3).

### 6.2 `config/catalog-queries.json`

Pour chaque cible et chaque catégorie : les recherches à envoyer au catalogue, un motif d'inclusion et un motif d'exclusion sur le titre, la règle de sélection. Le motif d'exclusion écarte au minimum les préversions, les mises à jour dynamiques, les hotpatchs, les éditions Server et les mauvaises architectures. Les chaînes réelles, établies en R-01, R-05 et R-06, sont dans le fichier du dépôt ; extrait :

```json
{
  "schemaVersion": 1,
  "monthsToSearch": 3,
  "checkpointUbr": { "KB5043080": 1742 },
  "targets": {
    "win11-x64": [
      {
        "category": "windows-lcu",
        "searches": [
          "{month} Cumulative Update for Windows 11, version 24H2",
          "{month} Cumulative Update for Windows 11, version 25H2",
          "{month} Cumulative Update for Windows 11, version 26H2"
        ],
        "includeTitlePattern": "^\\d{4}-\\d{2} Cumulative Update for Windows 11, version (24H2|25H2|26H2) for x64-based Systems \\(KB\\d+\\) \\(\\d+\\.\\d+\\)$",
        "excludeTitlePattern": "Preview|Dynamic|Hotpatch|Server|\\.NET|26H1|arm64",
        "pick": "highestUbr",
        "prerequisites": ["windows-checkpoint", "windows-bridge"],
        "runsAfter": []
      }
    ]
  }
}
```

- `searches` : une recherche par version, le catalogue s'arrêtant à 25 lignes par page (R-01) ; les pages suivantes sont demandées par la pagination (7.1, R-11).
- `{month}` est remplacé par le mois au format `AAAA-MM`, pour chacun des `monthsToSearch` derniers mois (3 : le mois courant et les deux précédents ; Microsoft ne publie pas de cumulative .NET tous les mois, et avant le Patch Tuesday le mois courant est encore vide, R-01).
- `pick`, règle de sélection parmi les titres retenus :
  - `highestUbr` (cumulatives Windows 11) : regroupement par KB, puis KB dont l'UBR, dernier nombre du titre, est le plus élevé ; une seule copie des fichiers par architecture, quelle que soit la version citée dans le titre (R-01) ;
  - `highestUbrFromReleaseInformation` (cumulative Windows 10) : même règle, l'UBR étant tiré de la correspondance KB → build de la page release-information (`downloadPages.windows10ReleaseInformation`, 6.1). La page est lue une fois par mise à jour du dépôt, ligne par ligne de ses tableaux (cellule de build `19045.<UBR>`, lien `KB<n>`), en ne gardant que la build de base donnée par le champ `releaseInformationBuild` de l'entrée (19045) : la page couvre aussi d'autres builds, dont 19044 (LTSC) avec les mêmes KB. Si aucun KB candidat n'y figure, ou si la page est inaccessible ou non reconnue, repli sur `latestMonth`, avec un avertissement, et l'UBR reste inconnu (R-01) ;
  - `latestMonth` (.NET) : tri sur le préfixe `AAAA-MM` du titre ; la date affichée par le catalogue ne sert qu'à départager deux entrées du même mois, avec un avertissement dans le journal (elle dépend de l'entrée : une entrée ajoutée plus tard pour une nouvelle version porte une date plus récente pour le même fichier, R-01) ;
  - `highestVersion` (plateforme Defender) : version la plus élevée citée dans le titre.
- Toutes les règles regroupent d'abord les entrées retenues par KB (par KB et version pour `highestVersion`) : un même KB publié pour plusieurs versions de Windows devient un seul élément, dont `baseBuilds` réunit les builds des titres (Windows 11) ou vaut `releaseInformationBuild` (Windows 10). Deux KB à égalité sont départagés par la date du catalogue, avec un avertissement ; une catégorie sans aucune entrée retenue est signalée par un avertissement.
- `releaseInformationBuild` (obligatoire avec `highestUbrFromReleaseInformation`) : build de base lue sur la page release-information.
- `fileNamePattern` (facultatif) : choix du fichier d'une entrée qui en contient plusieurs, par exemple l'exécutable de la plateforme Defender pour l'architecture de la cible.
- `versionBuilds` (facultatif, avec `latestMonth`) : table version de Windows → build de base (`{ "24H2": 26100, "25H2": 26200, "26H2": 26300 }`). Chaque KB du mois retenu devient alors un élément, dont `baseBuilds` réunit les builds des versions citées dans ses titres ; une build revient au KB le plus récent qui la couvre ; un KB sans version connue est écarté avec un avertissement. Sert aux cumulatives .NET de Windows 11, publiées par version depuis octobre 2026 (KB5127690 pour 24H2 et 25H2, KB5127694 pour 26H2, R-05). Contrôlé par `Test-OpConfiguration`.

`checkpointUbr` : UBR atteint par chaque cumulative checkpoint, par KB. Le titre d'une checkpoint ne porte pas de build et la page release-information n'associe aucun KB à la sortie 26100.1742 (R-02) : la valeur vient du paquet relevé dans la liste DISM (`Package_for_RollupFix~…~26100.1742`). Elle est recopiée dans `resultingUbr` de l'élément `windows-checkpoint` (7.2) et sert à sa détection (8.3). Une checkpoint absente de la table est signalée à la mise à jour du dépôt ; sur le PC, son état est `Error` jusqu'à ce que la table soit complétée.

Quand Microsoft change la formulation d'un titre, on corrige ce fichier sans toucher au code.

Une entrée peut porter les champs de dépendance `prerequisites` et `runsAfter` décrits en 8.3 ; l'outil les recopie dans les éléments du manifeste. Exemples : la cumulative Windows 11 a pour prérequis les catégories `windows-checkpoint` et `windows-bridge`, la cumulative Windows 10 la catégorie `windows-ssu` ; les définitions Defender (`defender`) s'exécutent après `defender-platform` (`runsAfter`). Pour `defender-platform`, le motif d'inclusion n'accepte que « Current Channel (Broad) » et le motif d'exclusion écarte `Preview|Staged|Beta` (R-06).

### 6.3 Office

`config/office/sources.json` décrit les sources du tableau 3.3, une par canal, avec leurs langues et les valeurs du registre Click-to-Run qui désignent ce canal sur un PC (8.3) :

```json
{
  "schemaVersion": 1,
  "sources": [
    {
      "id": "current",
      "channel": "Current",
      "downloadProductId": "Home2024Retail",
      "folder": "office/current",
      "languages": ["fr-fr", "en-us"],
      "installedChannelIds": ["…"]
    }
  ]
}
```

Les langues se règlent par source. Par défaut, la source `current` porte `fr-fr` et `en-us` : les Office en boîte ou Microsoft 365 préinstallés par les fabricants sont souvent bilingues, et une langue installée absente de la source empêche leur mise à jour (8.5, R-08). L'anglais ajoute environ 350 Mo à la source Current (3 955 Mo au lieu de 3 605 Mo, mesuré le 5 octobre 2026). Les sources `perpetualvl2024` et `perpetualvl2021` portent `fr-fr` seul. `installedChannelIds` : identifiants de canal relevés dans `CDNBaseUrl` du registre Click-to-Run, mesurés sur runner (R-08). `downloadProductId` : product ID demandé à l'ODT pour le `/download` de la source, que l'ODT exige ; il ne limite pas la source, qui met à jour tout produit du canal et de la langue (R-08). Valeurs mesurées sur runner (R-07, R-08) : `Home2024Retail` pour `current`, `ProPlus2024Volume` pour `perpetualvl2024` ; `ProPlus2021Volume` (liste officielle de l'ODT) pour `perpetualvl2021`.

Champ facultatif `enabled` d'une source (booléen, absent vaut `true`) : une source décochée dans l'onglet Dépôt porte `"enabled": false` et n'est ni téléchargée ni mise à jour par `setup.exe /download` ; ses éléments déjà au manifeste restent, et l'installation continue de reconnaître son canal (8.3). L'interface n'écrit que les lignes `enabled` et `languages` de la source, et la ligne `targets` de `settings.json` : la présentation des fichiers, tenus à la main, est conservée, et une saisie invalide n'écrit rien (9).

`download.xml.template` sert à générer le XML de `/download` de chaque source, avec le chemin absolu de son dossier dans le dépôt (7.1) :

```xml
<Configuration>
  <Add SourcePath="{{SourcePath}}" OfficeClientEdition="64" Channel="{{Channel}}">
    <Product ID="{{ProductId}}">
{{LanguageElements}}
    </Product>
  </Add>
</Configuration>
```

`{{LanguageElements}}` contient un `<Language ID="…" />` par langue de la source. Sans attribut `Version`, l'ODT télécharge la dernière version du canal et écrit `v64.cab`, dont dépend la purge (7.3, R-07).

`update.xml.template` sert à générer, au moment de la mise à jour, un XML avec le chemin absolu de la source sur le support, les produits et les langues déjà installés (lus dans le registre Click-to-Run). Aucune clé de produit, aucun `<Remove>` :

```xml
<Configuration>
  <Add OfficeClientEdition="64" Channel="{{Channel}}" SourcePath="{{SourcePath}}" AllowCdnFallback="FALSE">
{{ProductElements}}
  </Add>
  <Updates Enabled="TRUE" Channel="{{Channel}}" />
  <Display Level="None" AcceptEULA="TRUE" />
</Configuration>
```

`{{ProductElements}}` contient un élément `<Product ID="…">` par produit installé, avec ses `<Language ID="…" />`. `AllowCdnFallback="FALSE"` garantit que la mise à jour n'utilise que la source locale. Les mises à jour ultérieures du PC client restent activées sur le canal normal de Microsoft. Une source d'un canal et d'une langue n'est pas propre à un produit : la source Current met à jour un Microsoft 365 Famille comme un Office Famille 2024 (R-08).

### 6.4 `config/pinned-items.json`

Éléments épinglés : fichiers Microsoft qui ne sont pas indexés au Microsoft Update Catalog mais dont le lien direct est stable, comme l'enablement package 26H2 (R-03). Pour ces catégories, aucune recherche au catalogue.

```json
{
  "items": [
    {
      "id": "win11-x64-ekb-26H2",
      "category": "windows-ekb",
      "kb": "KB0000000",
      "arch": "x64",
      "url": "https://catalog.sf.dl.delivery.mp.microsoft.com/…/windows11.0-kb0000000-x64_<sha1>.msu",
      "sha1": "<empreinte de 40 caractères, identique à celle du nom de fichier>",
      "appliesToBaseBuilds": [26100, 26200],
      "minUbr": 0,
      "resultingBuild": 26300,
      "prerequisites": [],
      "runsAfter": ["windows-lcu"]
    }
  ]
}
```

- Un élément épinglé est téléchargé une fois, puis vérifié : domaine autorisé (`allowedDomains`), SHA-1 égal à la valeur de la configuration et à l'empreinte du nom de fichier, signature Authenticode valide au nom de Microsoft. Un échec de vérification écarte le fichier.
- Il n'est jamais purgé (7.3).
- Cumulative relais (R-20) : KB5124010, indexée au catalogue mais épinglée parce que la purge et la recherche sur trois mois la feraient disparaître. Deux éléments par architecture pour un même fichier, téléchargé et stocké une seule fois : 24H2 et 25H2 sous l'UBR 4349, 26H2 sous l'UBR 9550.
- Le lien est mis à jour à la main, une fois par an, à la sortie d'une nouvelle version de Windows.
- `appliesToBaseBuilds` : builds de base sur lesquelles l'élément s'applique. Champs facultatifs selon la catégorie : `minUbr`, UBR minimal du PC exigé par Microsoft avant l'installation ; `applyBelowUbr`, l'élément n'est utile que si l'UBR du PC est inférieur à cette valeur (SSU autonome des images anciennes, cumulative relais) ; `resultingUbr`, UBR obtenu (cumulative relais, obligatoire avec `applyBelowUbr`) ; `resultingBuild`, build de base obtenue après installation et redémarrage ; `prerequisites` et `runsAfter`, dépendances bloquantes et dépendances d'ordre (8.3).

## 7. Face Dépôt

### 7.1 Mise à jour du dépôt

Pour chaque cible cochée :

1. Vérifier l'accès à Internet et aux domaines autorisés.
2. Interroger le catalogue avec les requêtes de `catalog-queries.json`, par les fonctions du module, sans dépendance tierce (R-11) : `Search.aspx`, page après page (paramètre `p`) tant que la page reçue est pleine et que le compteur du site annonce une suite, avec un plafond de pages au-delà duquel la recherche échoue plutôt que de renvoyer un résultat tronqué ; puis `DownloadDialog.aspx` pour résoudre les liens. Une page de structure inconnue lève une erreur explicite. Le téléchargement est fait par l'outil, pour maîtriser la reprise, le dossier temporaire et le contrôle d'intégrité.
3. Comparer avec le manifeste. Un élément déjà présent avec le même hash n'est pas retéléchargé. Comparer ensuite la taille des nouveautés (taille annoncée par le catalogue, 4 Go par source Office qui change de version) à l'espace libre du volume du dépôt : la purge ne passe qu'en fin de mise à jour, l'ancien et le nouveau mois coexistent jusque-là (R-12). Espace insuffisant : arrêt avant tout téléchargement, avec l'espace manquant.
4. Résoudre la chaîne de redirections de chaque lien sans redirection automatique (requêtes HEAD successives), valider l'hôte de chaque étape (6.1), puis télécharger l'URL finale dans `depot/.tmp/` avec BITS (`Start-BitsTransfer`, reprise possible), et un repli sur `HttpClient` en flux si BITS n'est pas disponible. Aucune redirection n'est suivie pendant le transfert : travail BITS créé suspendu, redirections refusées par `Set-BitsTransfer` (`RedirectPolicyDisallow`, relu avant le lancement ; `Start-BitsTransfer -SecurityFlags` est ignoré, R-16), `HttpClient` sans redirection automatique. Reprise : un travail BITS « OffPatch <fichier> » laissé par un lancement interrompu est repris ; sans progrès pendant 5 min, il est conservé pour le lancement suivant ; le repli `HttpClient` reprend son fichier `<nom>.part` par un en-tête `Range`. BITS est jugé indisponible (repli) quand le module manque, quand le travail ne peut pas être créé ou protégé, ou quand il reste 60 s en file d'attente sans aucun octet reçu (BITS ne transfère que pour un propriétaire en session interactive) ; une autre erreur de BITS est une erreur du téléchargement. Un fichier dont la taille diffère de la taille annoncée est supprimé.
5. Vérifier l'authenticité, en ligne, au téléchargement, et calculer le SHA-256 (R-10). Critères Authenticode pour les fichiers signés (.msu, .exe, .cab) : `Status` = `Valid`, signataire de l'organisation Microsoft Corporation (`O=Microsoft Corporation`), chaîne jusqu'à une racine dont l'empreinte figure dans `integrity.trustedRootThumbprints` (6.1 ; au départ, Microsoft Root Certificate Authority 2010). Racine inconnue : téléchargement refusé, avec un message qui nomme la racine rencontrée et son empreinte. Un certificat expiré mais horodaté reste valide ; aucun contrôle sur la date d'expiration du certificat. Pour une source Office, le SHA-256 de chaque fichier est enregistré dans le manifeste ; ses fichiers `.dat` ne portent pas de signature Authenticode (ils sont couverts par des catalogues `.dat.cat` signés) et l'ODT les valide lui-même pendant `/download`.
6. Pour une cumulative Windows ou .NET, lire dans le .msu le nom et la version du paquet (fichier `update.mum` du .cab, extrait avec `expand.exe`) et les inscrire dans le manifeste (7.2).
7. Déplacer le fichier à sa place définitive et ajouter l'élément au manifeste.

Ensuite :

- Defender : télécharger la mise à jour de plateforme (KB4052623, recherche au catalogue) et mpam-fe.exe pour chaque architecture, et lire leur version (`FileVersion`).
- Office : vérifier ou récupérer l'ODT dans `tools/odt/`, générer le XML de téléchargement de chaque source (canal et langues), lancer `setup.exe /download`, relever la version obtenue.
- Écrire le manifeste de façon atomique, appliquer la purge, afficher un résumé des nouveautés du mois.

L'option `-ListOnly` fait tout sauf les téléchargements : elle affiche ce qui serait récupéré. Un téléchargement interrompu peut être relancé sans tout reprendre.

Règles de la liste (étapes 2 à 4, communes à `-ListOnly` et au téléchargement) :

- Fichiers d'une entrée du catalogue : `fileNamePattern` choisit le fichier quand il est défini. Quand un fichier porte le KB retenu (`kb<numéro>` dans son nom), les autres fichiers de l'entrée sont des prérequis joints et forment un élément `windows-checkpoint` de la même cible, identifié par le KB lu dans leur nom (R-02, aucun numéro en dur). Quand aucun fichier ne porte le KB retenu (cumulative .NET Windows 10, deux fichiers `ndp48` et `ndp481`), tous les fichiers restent dans l'élément.
- Éléments épinglés : ceux dont l'identifiant commence par le nom de la cible ; l'enablement package seulement si `windows.includeEnablementPackage` est vrai.
- Identifiants des éléments : `<cible>-<catégorie sans « windows- »>-<KB>` (`win11-x64-lcu-KB…`, `win11-x64-checkpoint-KB…`, `win10-x64-dotnet-KB…`) ; pour la plateforme Defender, dont le KB ne change pas, la version remplace le KB (`win11-x64-defender-platform-4.18.…`) ; un élément épinglé garde son identifiant de `pinned-items.json`.
- Un fichier est déjà au dépôt quand le manifeste contient un fichier du même nom, ce nom portant le SHA-1 publié par Microsoft ; il n'est alors ni résolu ni retéléchargé.
- Les autres liens sont résolus par requêtes HEAD (6.1) ; la taille annoncée par le serveur final (`Content-Length`) sert au calcul de l'espace. Un fichier partagé par plusieurs éléments (plateforme Defender commune à `win11-x64` et `win10-x64`) n'est compté qu'une fois. Un lien refusé ou inaccessible est signalé sur sa ligne sans arrêter la liste ; la CLI sort alors avec le code 1.

### 7.2 Manifeste

```json
{
  "schemaVersion": 1,
  "generatedAt": "2026-10-14T09:12:00Z",
  "toolVersion": "1.0.0",
  "items": [
    {
      "id": "win11-x64-lcu-KB0000000",
      "category": "windows-lcu",
      "target": { "os": "win11", "arch": "x64", "minBuild": 26100, "maxBuild": 26399 },
      "kb": "KB0000000",
      "title": "Titre exact relevé dans le catalogue",
      "releaseDate": "2026-10-13",
      "baseBuilds": [26100, 26200, 26300],
      "resultingUbr": 0,
      "order": 20,
      "requiresReboot": true,
      "prerequisites": ["win11-x64-checkpoint-KB0000001"],
      "runsAfter": [],
      "files": [
        {
          "path": "files/<sha256>/nom-du-fichier.msu",
          "sha256": "…",
          "size": 0,
          "package": { "name": "Package_for_RollupFix", "version": "26100.0000.1.0" }
        }
      ],
      "sourceUrl": "https://catalog.update.microsoft.com/…"
    },
    {
      "id": "win10-x64-dotnet-KB0000002",
      "category": "dotnet",
      "target": { "os": "win10", "arch": "x64", "minBuild": 19045, "maxBuild": 19045 },
      "kb": "KB0000002",
      "title": "Titre exact relevé dans le catalogue",
      "releaseDate": "2026-10-13",
      "order": 40,
      "requiresReboot": false,
      "files": [
        {
          "path": "files/<sha256>/windows10.0-kb0000003-x64-ndp48_<sha1>.msu",
          "sha256": "…",
          "size": 0,
          "package": { "name": "Package_for_DotNetRollup", "version": "10.0.0000.0" },
          "netRelease": { "min": 528040, "max": 533319 }
        },
        {
          "path": "files/<sha256>/windows10.0-kb0000004-x64-ndp481_<sha1>.msu",
          "sha256": "…",
          "size": 0,
          "package": { "name": "Package_for_DotNetRollup_481", "version": "10.0.0000.0" },
          "netRelease": { "min": 533320 }
        }
      ],
      "sourceUrl": "https://catalog.update.microsoft.com/…"
    }
  ]
}
```

Les valeurs ci-dessus illustrent le format. Les chemins dans `files` sont relatifs à `depot/`. Les champs `baseBuilds` et `resultingUbr` servent à la détection des cumulatives Windows ; `baseBuilds` limite aussi un élément .NET de Windows 11 aux versions de son KB (6.2, `versionBuilds`). Un même paquet s'applique à plusieurs versions qui partagent une branche de maintenance : chacune a sa build de base (26100 pour 24H2, 26200 pour 25H2, 26300 pour 26H2) et toutes reçoivent le même UBR. `baseBuilds` liste ces builds de base, `resultingUbr` est l'UBR obtenu après installation. Pour Windows 11, l'UBR est relevé dans le titre du catalogue. Pour Windows 10, dont le titre ne porte pas de build, il vient de la correspondance KB → build publiée par Microsoft (page release-information), ce qui permet de sélectionner la cumulative avant tout téléchargement (R-01, R-09). Après téléchargement, la version du paquet lue dans le .msu sert de contre-vérification de `resultingUbr` : en cas de divergence, l'outil écrit un avertissement dans le journal et la valeur lue dans le .msu fait foi pour la détection.

`prerequisites` et `runsAfter` : dépendances bloquantes et dépendances d'ordre (8.3). Chaque valeur est l'identifiant d'un élément ou un code de catégorie ; un code de catégorie désigne tous les éléments de cette catégorie applicables au PC.

`package` (par fichier) : nom et version du paquet lus dans le .msu au téléchargement (7.1). Pour une cumulative .NET, c'est la référence de détection (8.3). `netRelease` (par fichier, cumulatives .NET Windows 10) : plage de la valeur `Release` de .NET Framework 4 pour laquelle le fichier s'applique ; 4.8 de 528040 à 533319, 4.8.1 à partir de 533320 (R-05). Un élément .NET Windows 10 porte les deux fichiers ; l'outil installe celui qui correspond au PC. Une source Office est un élément de catégorie `office-source` avec son canal, sa version, ses langues et le dossier concerné.

### 7.3 Purge

- Cumulatives Windows et .NET : pour chaque cible, on garde les `retention.windowsMonths.<cible>` plus récentes (6.1). Le compte se fait par build de `baseBuilds` : un élément est gardé s'il est parmi les plus récents d'au moins une de ses builds. La dernière cumulative d'une version de Windows sortie du support reste donc au dépôt, sans limite de durée. Chaque cible de `targets` doit avoir sa valeur, au moins 1 ; sinon la configuration est refusée. Valeurs par défaut (R-12) : 1 pour `win11-x64` et `win11-arm64`, 2 pour `win10-x64`. Une cumulative contient tout le mois précédent ; garder le mois précédent ne sert que de repli si la courante pose problème, et coûte environ 4,4 Go par cible Windows 11 contre 1 Go pour Windows 10. La purge passe après la vérification du mois nouveau : pendant la mise à jour, l'ancien mois reste disponible.
- Defender (définitions et plateforme) : seulement la dernière version de chacune.
- Éléments épinglés (6.4) : jamais purgés.
- Office : seulement la dernière version par source, après avoir vérifié que l'index de la source (`v64.cab`) pointe bien sur elle (R-07).
- Les fichiers étant partagés entre éléments (section 5), un fichier n'est supprimé que lorsque plus aucun élément conservé du manifeste ne le référence (comptage de références).
- La purge ne supprime que des éléments connus du manifeste. Les fichiers orphelins trouvés dans `depot/` sont listés et ne sont supprimés qu'après confirmation.

### 7.4 Préparer un support

Assistant accessible depuis l'onglet Dépôt :

1. Choisir le lecteur de destination (clé ou disque externe).
2. Choisir les cibles et les sources Office à embarquer, pour ne copier que l'utile.
3. Contrôler le lecteur : prêt, autre que celui de l'outil ; contrôler le système de fichiers : NTFS ou exFAT. Le FAT32 est refusé, car la cumulative Windows 11 x64 dépasse 4 Gio (4 639 422 594 octets en septembre 2026, R-12). Contrôler l'espace libre. Taille de support recommandée : 64 Go pour un dépôt complet (trois cibles Windows, trois sources Office, rétention par défaut : environ 23 Gio en octobre 2026 ; un support de 32 Go, soit environ 29 Gio utiles, laisse trop peu de marge pour la croissance des cumulatives) ; 32 Go suffisent pour un dépôt filtré, par exemple une cible Windows 11 et une source Office (environ 9 Gio). L'assistant avertit quand le support fait moins du double du dépôt retenu, et refuse quand l'espace libre ne suffit pas pour les fichiers à copier (ceux déjà présents avec la bonne taille ne comptent pas).
4. Si le support contient déjà OffPatch, rapatrier d'abord ses rapports dans `rapports/` du poste.
5. Copier à la racine du support `Lancer-OffPatch.cmd`, `offpatch.root`, `README.md`, `LICENSE`, `app/`, `config/`, `tools/` et les fichiers du dépôt retenus (un élément incomplet au dépôt est écarté, avec un avertissement), avec robocopy en miroir dossier par dossier. Le dossier `rapports/` du support n'est jamais mis en miroir, pour ne pas effacer de rapports.
6. Écrire sur le support un manifeste filtré qui ne contient que les éléments copiés, avec la date du dépôt d'origine, seulement si toutes les copies ont réussi ; puis supprimer de `depot/files` et `depot/office` du support les dossiers que ce manifeste ne connaît plus (anciennes cumulatives, cibles décochées). Un lecteur qui contient déjà des dossiers `app`, `config`, `tools` ou `depot` sans `offpatch.root` est refusé : la copie en miroir les viderait. Annulation possible entre deux dossiers.
7. Vérifier la copie (tailles, puis hash des fichiers du manifeste) et afficher un bilan.

## 8. Face Installation

### 8.1 Lancement

`Lancer-OffPatch.cmd` demande l'élévation, puis lance le PowerShell natif du système, `powershell.exe -NoProfile -ExecutionPolicy Bypass -File app\OffPatch.ps1` (si le script de commande tourne lui-même en 32 bits sur un Windows 64 bits, par `%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe`). Au premier lancement depuis un support, l'outil retire la marque « fichier téléchargé » de ses propres fichiers (`Unblock-File`). Tout fonctionne quelle que soit la lettre du lecteur.

### 8.2 Contrôles préalables

| Contrôle | Comportement |
|---|---|
| Droits administrateur | Bloquant |
| Processus PowerShell 32 bits sur un Windows 64 bits (`[Environment]::Is64BitOperatingSystem` vrai et `[Environment]::Is64BitProcess` faux) | Bloquant : DISM et le registre seraient vus à travers la redirection 32 bits. `Lancer-OffPatch.cmd` doit lancer le PowerShell natif (8.1) |
| Cible reconnue (système, version, build, architecture, édition) | Hors périmètre : bloquant, avec le motif. Windows 10 et Windows 11 se distinguent par `CurrentBuild` (22000 et plus = Windows 11), jamais par `ProductName`, qui vaut encore « Windows 10 … » sur Windows 11. Le libellé affiché vient de `Win32_OperatingSystem.Caption` (R-09) |
| Windows 10 : ESU actif | Absent ou indétectable : avertissement. En mode auto, les étapes Windows et .NET sont ignorées sauf si je les force dans le récapitulatif (R-04). .NET aussi : sans ESU, sa cumulative s'installe puis est écartée au redémarrage, sans erreur (R-19) |
| Redémarrage en attente (CBS, Windows Update, renommages de fichiers en attente) | Proposer de redémarrer avant de commencer |
| Espace libre sur C: | Sous `minFreeSpaceGB` : bloquant |
| Portable sur batterie | Avertissement, confirmation demandée avant le mode auto |
| Âge du dépôt | Au-delà de `staleDepotWarningDays` : avertissement |
| Point de restauration (`createRestorePointBeforeSession`, désactivé par défaut en v1, voir 13) | Juste avant la première étape. Protection du système jugée active seulement si les deux indicateurs ci-dessous concordent (volume système sous `SPP\Clients` et réservation `Win32_ShadowStorage` pour ce volume). Inactive ou désaccord entre les deux : aucun appel à `Checkpoint-Computer`, avertissement : OffPatch n'active jamais la protection, et `Checkpoint-Computer` l'active de lui-même si on l'appelle (mesuré, voir ci-dessous). Active : `Checkpoint-Computer`, puis vérification par `Get-ComputerRestorePoint` qu'un point existe vraiment. Si Windows en a créé un dans les 24 heures, aucun nouveau point (avertissement de `Checkpoint-Computer`, pas d'erreur) : le rapport cite ce point existant (description, date). Après l'appel, les indicateurs sont relus : s'ils montrent une protection activée alors qu'elle ne l'était pas avant, le rapport l'indique explicitement (« protection du système activée par Checkpoint-Computer, à vérifier »). Jamais bloquant |
| PC connecté à un réseau | Avertissement : Windows Update peut travailler en parallèle. L'outil recommande d'activer le mode Avion pendant la session (il survit aux redémarrages) ; rappel dans l'écran récapitulatif du mode auto (8.6). OffPatch ne suspend pas Windows Update lui-même : aucune méthode documentée qui expire d'elle-même (R-15) |
| Intégrité des fichiers nécessaires | Hash différent du manifeste : l'étape passe en erreur, les autres continuent |

Point de restauration, mesures sur runner `windows-11-arm` (6 octobre 2026, bilan de phase 0) :

- `Checkpoint-Computer` crée le point en 16 à 21 s ; clichés utilisés : 4 à 14 Mo, 512 Mo réservés, plafond de 10 Go (3 % du disque).
- Un second appel dans les 24 heures ne crée rien et n'échoue pas : il émet seulement l'avertissement « A new system restore point cannot be created because one has already been created within the past 1440 minutes » ; seule la liste de `Get-ComputerRestorePoint` permet de le constater.
- Sur un C: sans protection (aucune entrée pour le volume sous `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SPP\Clients`, aucun stockage de clichés), `Checkpoint-Computer` **active la protection** puis crée le point : le volume apparaît sous `SPP\Clients`, 512 Mo de clichés sont réservés. C'est une modification durable : l'appel n'est donc fait que si la protection est déjà active.
- Deux indicateurs, qui doivent concorder :
  - présence du volume système dans les valeurs de `SPP\Clients` : mesuré, non documenté ;
  - réservation de clichés pour le volume système dans la classe WMI documentée `Win32_ShadowStorage` (https://learn.microsoft.com/en-us/previous-versions/windows/desktop/vsswmi/win32-shadowstorage : association entre un volume dont on fait des clichés et le volume qui reçoit les données différentielles).
- Relevé des deux indicateurs dans chaque état (run https://github.com/Dano7762/offpatch/actions/runs/37476821152) :

  | État | `SPP\Clients` | `Win32_ShadowStorage` | Verdict |
  |---|---|---|---|
  | Protection inactive (image du runner) | non | non | inactive |
  | Protection activée, aucun point encore | oui | non | désaccord : inactive |
  | Protection active, un point créé | oui | oui (512 Mo alloués) | active |
  | Protection désactivée ensuite | non | oui (la réservation reste) | désaccord : inactive |

  `Win32_ShadowStorage` seul jugerait active une protection qui vient d'être désactivée ; `SPP\Clients` seul jugerait active une protection qui n'a encore aucun point : d'où la concordance exigée. À confirmer sur intervention réelle sur un PC où la protection est active d'origine (`RECHERCHE.md`, critère d'acceptation, section 13).

### 8.3 Détection et plan

Pour chaque élément du manifeste applicable au PC, l'outil calcule un état :

| État (code) | Libellé affiché |
|---|---|
| `UpToDate` | À jour |
| `Pending` | À installer |
| `NotApplicable` | Non applicable |
| `MissingFromDepot` | Absent du dépôt |
| `SkippedPrerequisite` | Ignorée (prérequis) |
| `Error` | Erreur |

Méthodes de détection, établies en R-09. La famille (Windows 10 ou 11) se lit sur `CurrentBuild`, jamais sur `ProductName` (8.2). Pour les cumulatives, la détection repose sur l'UBR ; la liste des paquets DISM ne sert qu'au diagnostic (son nom de paquet porte la build 26100 même sur une 25H2, et une checkpoint y figure à l'état « Staged », R-02) :

- Cumulative Windows : non applicable si la build courante ne figure pas dans `baseBuilds`. Sinon, à jour si l'UBR courant est supérieur ou égal à `resultingUbr`, à installer dans le cas contraire.
- Checkpoint : présente si la build courante est une build de base de la branche (26100, 26200 ou 26300) et que l'UBR courant est supérieur ou égal à l'UBR de la checkpoint (`resultingUbr`, tiré de `checkpointUbr`, 6.2 ; 1742 pour KB5043080).
- Cumulative relais (élément épinglé, 6.4) : à installer si la build courante figure dans `baseBuilds` et que l'UBR courant est inférieur à `applyBelowUbr`, non applicable sinon. Si le PC en a besoin et qu'elle manque au manifeste, elle est `MissingFromDepot` et la cumulative passe en `SkippedPrerequisite` : elle n'est pas lancée sous le minimum exigé par Microsoft (R-20).
- SSU autonome Windows 10 (élément épinglé, 6.4) : à installer si la build est 19045 et que l'UBR courant est inférieur à `applyBelowUbr` (3271 pour KB5031539, prérequis des images sans KB5028244), non applicable sinon. Une réinstallation est sans effet : l'état se juge sur l'UBR, pas sur le code retour (R-02).
- Enablement package (élément épinglé, 6.4) : non applicable si la build courante ne figure pas dans `appliesToBaseBuilds` (déjà en 26300, ou autre branche) ou si l'option est désactivée ; à installer sinon. Prérequis : UBR du PC supérieur ou égal à `minUbr` (voir les règles de prérequis ci-dessous).
- .NET : un élément à `baseBuilds` (Windows 11, une cumulative par version) ne s'applique qu'aux builds qu'il cite, sinon `NotApplicable` ; aucun élément pour la build du PC : `MissingFromDepot`. à jour si la liste des paquets DISM contient un paquet de même nom que `package.name`, à l'état `Installed`, de version supérieure ou égale à `package.version` ; à installer sinon. Sous Windows 10, le fichier est choisi d'après la valeur `Release` de `HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full` (`netRelease`). `Get-HotFix` ne sert qu'au diagnostic : une cumulative plus récente fait disparaître le KB du dépôt de sa liste (R-05).
- Plateforme Defender : mêmes règles d'applicabilité que les définitions ci-dessous ; à jour si `AMProductVersion` est supérieure ou égale à la version du fichier du dépôt (`FileVersion`), à installer sinon (R-06).
- Defender : applicable si `Get-MpComputerStatus` répond et que `AMRunningMode` indique un Defender actif (`Normal`) ou passif (`Passive Mode`, `EDR Block Mode`). Une plateforme ancienne ne fournit pas `AMRunningMode` (4.18.1909.6 sur un Windows 10 22H2, R-06) : Defender y est jugé actif si `AMServiceEnabled` et `AntivirusEnabled` sont vrais. Si Defender est désactivé (antivirus tiers, service arrêté) ou si `Get-MpComputerStatus` échoue, l'étape est non applicable avec son motif dans le rapport, jamais en erreur. Sinon, à jour si `AntivirusSignatureVersion` est supérieure ou égale à la version de mpam-fe.exe (`FileVersion`), à installer dans le cas contraire (R-06).
- Office : registre Click-to-Run (`HKLM\SOFTWARE\Microsoft\Office\ClickToRun\Configuration`). Absent : `NotApplicable`, « aucun Office Click-to-Run ». Produits installés : `ProductReleaseIds` ; langues : clés déclarées sous `ProductReleaseIDs`. Fin de support, contrôlée avant le canal : un produit dont l'identifiant correspond au motif `endOfSupport.productIdPattern` de `config/office/sources.json` (`2019(Retail|Volume)$` : Office 2019 en boîte et LTSC) donne `NotApplicable`, « Office 2016/2019 : fin de support Microsoft (octobre 2025) ». Office 2016 Click-to-Run n'a pas d'année dans ses identifiants de produit, et la liste actuelle des identifiants de l'ODT (Learn, « Product IDs that are supported by the Office Deployment Tool for Click-to-Run », consultée le 6 octobre 2026) ne cite plus ni 2016 ni 2019 : sa reconnaissance reste à établir sur intervention réelle avant d'être ajoutée au motif. Office 32 bits (`Platform` = `x86`), contrôlé après la fin de support : `NotApplicable`, « Office 32 bits : la source du dépôt est en 64 bits » (sources en 64 bits seulement, 6.3). Canal : identifiant final de `CDNBaseUrl` (par exemple `http://officecdn.microsoft.com/pr/492350f6-3a01-4f97-b9c0-c7c6ddf67d60`), comparé aux `installedChannelIds` des sources (6.3) ; sans source correspondante : `NotApplicable`, « canal absent du dépôt ». Mesuré sur runner (R-08) : `CDNBaseUrl`, `UpdateChannel` et `AudienceId` portent le même identifiant (`492350f6-…` pour Current, `7983bac0-…` pour PerpetualVL2024, `5030841d-…` pour PerpetualVL2021), `AudienceData` le nomme (`Production::CC`, `Production::LTSC2024`, `Production::LTSC2021`) ; en cas de désaccord entre `CDNBaseUrl` et `UpdateChannel`, `UpdateChannel` (canal visé par Office pour ses prochaines mises à jour) fait foi, avec un avertissement. La version installée est la version de fichier de `WINWORD.EXE`, à défaut `EXCEL.EXE`, puis `POWERPNT.EXE`, dans le dossier tiré de `InstallationPath` (registre Click-to-Run). `VersionToReport` ne sert qu'au diagnostic : il peut annoncer une version que les applications n'ont pas après un échec de l'ODT (R-08). En cas d'écart entre les deux, avertissement dans le rapport, et Office est « À installer » (la mise à jour est relancée). Avant toute mise à jour, les langues installées sont comparées à celles de la source du canal : s'il en manque une, l'étape est `NotApplicable` avec le motif « langue absente de la source », et l'ODT n'est pas lancé (8.5, R-08).

Le plan est la liste ordonnée des étapes, avec les points de redémarrage. Ordre par défaut :

1. Plateforme Defender, puis définitions Defender (pas de redémarrage). La plateforme est une dépendance d'ordre des définitions : si elle échoue, les définitions sont tentées quand même.
2. SSU autonome Windows 10 si nécessaire, checkpoints ; cumulative relais si nécessaire, puis redémarrage ; cumulative Windows, puis redémarrage.
3. Enablement package 26H2 si l'option est active et que l'UBR du PC, après le redémarrage de l'étape 2, est supérieur ou égal à `minUbr` ; puis redémarrage.
4. Cumulative .NET, redémarrage si demandé. Le paquet .NET est le même fichier pour 24H2, 25H2 et 26H2 (R-05) : il ne dépend pas de l'enablement package.
5. Office : mise à jour de l'Office Click-to-Run déjà installé, depuis la source de son canal.
6. Contrôle final : nouvelle détection et rapport.

Regroupement des redémarrages (R-02, R-03) : les checkpoints et la cumulative s'enchaînent dans la même étape, avant un seul redémarrage. La cumulative relais fait exception : elle est suivie de son propre redémarrage, pour être réellement appliquée avant la cumulative qui l'exige (R-20). L'enablement package reste installé après le redémarrage de la cumulative : son regroupement avec elle n'est pas prouvé (essai à mener sur intervention réelle, `RECHERCHE.md`).

Règles de dépendance. Deux types, déclarés dans le manifeste (7.2) et dans `pinned-items.json` (6.4) :

- **Prérequis bloquant** (`prerequisites`, ou condition comme `minUbr`) : l'étape n'est exécutée que si la condition est remplie. Exemples : l'enablement package exige `minUbr` ; une cumulative Windows 11 exige la checkpoint ; une cumulative Windows 10 sur image ancienne exige le SSU autonome.
- **Dépendance d'ordre** (`runsAfter`) : l'étape est placée après celle dont elle dépend, sans condition sur le résultat de celle-ci. Exemples : les définitions Defender après la plateforme Defender ; l'enablement package après la cumulative Windows (et son redémarrage).
- Un prérequis bloquant qui n'est pas applicable au PC (par exemple le SSU autonome sur un Windows 10 récent) ou déjà à jour est réputé rempli.

Règles de prérequis :

- `minUbr` est contrôlé par OffPatch seul : DISM n'offre aucune protection. Il accepte l'enablement package sous l'UBR requis (code 3010 à l'UBR 9457 pour un `minUbr` de 9550, paquet « Install Pending », R-03), sans que l'issue au redémarrage soit connue. Le planificateur ne lance donc jamais l'étape si le prérequis n'est pas rempli (cas de test P6).
- Un prérequis peut être satisfait par une étape antérieure du même plan. L'UBR projeté après une cumulative prévue est son `resultingUbr` ; c'est lui qui sert à évaluer les étapes suivantes (par exemple l'enablement package et son `minUbr`).
- Juste avant chaque étape, et donc après chaque redémarrage, l'outil revérifie l'état réel du PC (build, UBR, détection de la catégorie) au lieu de se fier au plan.
- Si un prérequis n'est pas rempli, à la planification ou au moment de l'étape, l'étape passe à l'état `SkippedPrerequisite` (« Ignorée (prérequis) ») avec son motif dans le rapport. Les étapes qui en dépendent par un prérequis bloquant sont ignorées de la même façon ; celles qui n'en dépendent que par l'ordre sont exécutées normalement. Le reste du plan continue.

### 8.4 Exécution des étapes Windows

- Installation des paquets par DISM en ligne, sans redémarrage automatique, avec un journal DISM par étape : `%SystemRoot%\System32\dism.exe`, appelé par son chemin complet, avec `/English /Online /Add-Package /PackagePath:<fichier> /NoRestart /LogPath:<journal de l'étape>` (R-14 ; `Add-WindowsPackage` écarté). Pas de délai maximal sur DISM.
- Windows 10 : DISM n'installe un .msu en ligne qu'à partir de Windows 11 21H2 (R-19). Les .msu de Windows 10 (SSU, cumulative, .NET) passent par `%SystemRoot%\System32\wusa.exe <fichier> /quiet /norestart`, seul moyen documenté par Microsoft. Pas de journal par étape : wusa écrit dans le journal Setup de Windows. Codes mesurés : 0 (installé), 3010 (redémarrage nécessaire), 2359302 (0x00240006, déjà installé), jugés ensuite sur la liste DISM comme ci-dessous ; tout autre code : `Error`.
- Juste avant chaque étape, revérification du SHA-256 des seuls fichiers utilisés par l'étape, par rapport au manifeste. Côté client, pas de contrôle Authenticode : l'authenticité a été établie au téléchargement (R-10).
- Jugement d'une étape (R-14). Le code retour seul ne suffit pas : un paquet non applicable sort en 0, avec le même message qu'une installation réussie, et 0x800f081e n'apparaît que dans le journal DISM.
  - Autre opération de maintenance en cours : code 1618 ou 0x80070652 (`ERROR_INSTALL_ALREADY_RUNNING`, seul code documenté pour ce cas) : attente de 5 minutes, puis une seule nouvelle tentative, notée dans le journal ; le résultat est ensuite jugé comme ci-dessous. Mesuré entre deux DISM : le second attend la fin du premier au lieu d'échouer (R-14).
  - Code autre que 0 ou 3010 : `Error`, avec le code dans le journal et le rapport (exemples mesurés : 3, chemin introuvable ; 0xCA00A009, .msu altéré). Pour 0x800f081f (fichiers du magasin de composants manquants ou endommagés, problème connu de Microsoft sur Windows 11), le motif donne en plus la réparation documentée par Microsoft (R-20).
  - Code 0 ou 3010 : vérification en deux temps pour les cumulatives, l'enablement package et .NET.
    1. Juste après DISM, liste DISM (`/Get-Packages`) : le paquet doit être à l'état `Install Pending` ou `Installed`. Repérage : cumulative par la version `<build>.<resultingUbr>` de `Package_for_RollupFix` (la build y vaut 26100 même sur 25H2 et 26H2, R-02) ; enablement package par son numéro de KB ; .NET par la version du paquet lue dans le .msu (7.2).
    2. Après le redémarrage, pour les cumulatives et l'enablement package : UBR du PC supérieur ou égal à `resultingUbr` (pour l'enablement package, build égale à `resultingBuild`). Sinon : `Error` « non appliquée après redémarrage (retour arrière probable) ».
  - Paquet ni `Install Pending` ni `Installed` après un code 0 ou 3010 : si le journal de l'étape contient `CBS HRESULT=0x800f081e`, état `NotApplicable` avec le motif, et avertissement dans le journal « jugé applicable par le planificateur » pour corriger la détection ; sans cette ligne, `Error` « DISM a réussi sans installer le paquet ».
  - 3010 : redémarrage nécessaire, comme la clé `RebootPending` de CBS.
- Plateforme Defender : exécution de `updateplatform.<arch>fre_….exe`, puis attente du retour de Defender en mode `Normal`, bornée à 120 s. En cas de dépassement, avertissement dans le journal, et les définitions sont tentées quand même. Réussite constatée par `AMProductVersion`, pas par le code retour.
- Defender : exécution de mpam-fe.exe, puis lecture de la nouvelle version pour confirmer. Le code retour ne suffit pas : mpam-fe.exe peut renvoyer 0 sans rien appliquer (R-06).

### 8.5 Office

OffPatch met à jour l'Office Click-to-Run déjà installé ; il n'installe ni ne retire aucun produit, et ne touche pas à la licence (3.3).

| Situation détectée | Action |
|---|---|
| Aucun Office Click-to-Run (aucun Office, ou Office MSI) | `NotApplicable`, motif « aucun Office Click-to-Run » |
| Office 2016 ou 2019, en boîte ou LTSC (8.3) | Non mis à jour, `NotApplicable`, motif « Office 2016/2019 : fin de support Microsoft (octobre 2025) » ; le rapport recommande de passer à une version prise en charge |
| Office Click-to-Run 32 bits (`Platform` = `x86` dans le registre Click-to-Run) | `NotApplicable`, motif « Office 32 bits : la source du dépôt est en 64 bits » ; l'ODT n'est pas lancé |
| Office Click-to-Run sur un canal présent dans le dépôt, version plus ancienne que la source (par exemple Office Famille 2024, Microsoft 365 Famille préinstallé, Office LTSC 2024) | Mise à jour depuis la source locale de ce canal |
| Office Click-to-Run sur un canal présent dans le dépôt, version égale ou plus récente | À jour |
| Office Click-to-Run sur un canal absent du dépôt | Conservé tel quel, `NotApplicable`, motif « canal absent du dépôt » |
| Langue installée absente de la source du canal | `NotApplicable`, motif « langue absente de la source » ; l'ODT n'est pas lancé |

Mécanisme (R-08) :

- Mise à jour d'un Office existant : uniquement `setup.exe /configure` relancé, avec `<Add SourcePath="…" AllowCdnFallback="FALSE">`, les produits et les langues déjà installés. `OfficeC2RClient.exe` n'est pas utilisé (options non documentées, modification du registre du client). En cas d'échec, l'étape passe en erreur avec le code retour de l'ODT dans le rapport.
- Intégrité de la source avant l'ODT : avant tout `setup.exe /configure`, revérification du SHA-256 de tous les fichiers de la source utilisée, par rapport au manifeste. Au moindre écart, l'étape passe en erreur, l'ODT n'est pas lancé, et les fichiers fautifs sont listés dans le rapport. Mesuré en R-10 : hors ligne, l'ODT face à un fichier de source corrompu n'échoue pas, il attend le retour du réseau.
- Garde-fou de durée : `setup.exe` est arrêté au-delà de `client.odtTimeoutMinutes` (30 min par défaut, 6.1). L'étape passe alors en erreur avec le motif « délai dépassé », les journaux de l'ODT sont conservés, et Office est détecté de nouveau par la version de `WINWORD.EXE` (8.3).
- Langues : le contrôle de 8.3 se fait avant de lancer l'ODT. Mesuré sur runner : un Office installé en fr-fr et en-us mis à jour depuis une source fr-fr seule fait échouer l'ODT (code 17002), avec ou sans `Language ID="MatchInstalled"`, après qu'il a déjà mis à jour le client Click-to-Run.
- Journaux de l'ODT : il les écrit dans le TEMP de l'utilisateur, sous la forme `<NOMDUPC>-AAAAMMJJ-HHMM.log`, et n'applique pas l'élément `<Logging Path>` du XML (il le lit, mais le dossier demandé reste vide, mesuré sur quatre passages, R-08). OffPatch copie dans le sous-dossier de session (10) les journaux de l'ODT créés ou modifiés depuis le début de l'étape.

Le XML de mise à jour est généré dans `C:\ProgramData\OffPatch\temp\` avec le chemin absolu de la source (6.3). La copie des journaux et la suppression du XML s'exécutent dans un bloc `finally` de l'étape Office, donc sur tous ses chemins de sortie : réussite, erreur de l'ODT, délai `odtTimeoutMinutes` dépassé, exception ; un échec de ces opérations est journalisé sans masquer l'erreur d'origine de l'étape.

### 8.6 Mode automatique

Toutes les décisions sont prises avant le démarrage, sur un écran récapitulatif : étapes prévues (dont la mise à jour de l'Office détecté, avec son canal et la source utilisée, ou le motif de non-application), forçage éventuel pour Windows 10, rappel du mode Avion si le PC est connecté à un réseau (8.2). Je valide une seule fois, puis plus aucune question n'est posée.

Pendant la session :

- `C:\ProgramData\OffPatch\state.json` contient l'identifiant de session, l'état de chaque étape, le nombre de redémarrages, le numéro de série du volume du support et le chemin relatif de la racine.
- Avant un redémarrage : copie de `resume.ps1` dans ProgramData, création de la tâche planifiée `OffPatch-Reprise` (à l'ouverture de session de l'utilisateur courant, privilèges les plus élevés), compte à rebours de `rebootCountdownSeconds` avec bouton Annuler, puis redémarrage.
- À l'ouverture de session suivante, `resume.ps1` cherche le support sur tous les lecteurs (fichier `offpatch.root` et numéro de série du volume) et relance l'interface avec `-Resume`. Si le support est absent, une petite fenêtre demande de le rebrancher et vérifie toutes les 5 secondes.
- Pas de mise en veille automatique du PC pendant la session et pendant chaque installation (mode auto et étapes de la CLI) : demande d'activité du processus (`SetThreadExecutionState`), retirée en fin de traitement, aucun réglage d'alimentation modifié. La fermeture du capot d'un portable reste prioritaire.
- Garde-fous : au plus `maxAutoReboots` redémarrages. Une étape qui échoue deux fois est abandonnée et signalée, la session continue avec les suivantes.
- En fin de session : suppression de la tâche, de `resume.ps1` et de `temp\`, archivage de `state.json` dans les journaux, bilan à l'écran, rapport écrit. Si le PC est hors ligne (aucune connexion réseau active), l'écran de fin rappelle de désactiver le mode Avion ou de rebrancher le réseau ; si un redémarrage est en attente (une dernière étape en code 3010, comme .NET), il rappelle de redémarrer pour terminer l'installation, pour que Windows et Defender se mettent à jour d'eux-mêmes.
- Pas d'ouverture de session automatique : je rouvre la session moi-même après chaque redémarrage.
- Si je ferme la fenêtre en cours de route, l'outil demande confirmation et conserve l'état. Un bouton « Reprendre la session interrompue » apparaît au lancement suivant.

### 8.7 Mode manuel

Le même plan est affiché avec une case à cocher par étape. « Installer la sélection » lance les étapes cochées dans l'ordre du plan. Quand une étape demande un redémarrage, un bandeau l'indique avec un bouton « Redémarrer maintenant ». Aucune tâche planifiée n'est créée : au lancement suivant, l'outil refait simplement la détection.

### 8.8 Rapport d'intervention

En fin de session, ou en cas d'abandon, un rapport HTML autonome et imprimable est écrit dans `rapports/AAAA-MM-JJ_NomPC_NumeroDeSerie.html` sur le support (suffixe `_2`, `_3`… si un rapport de ce nom existe déjà, pour ne jamais en écraser un), avec une copie dans `C:\ProgramData\OffPatch\logs\`. Il contient :

- date et heures de début et de fin ;
- nom du PC, fabricant, modèle, numéro de série BIOS ;
- Windows avant et après (édition, version, build et UBR), statut ESU pour Windows 10 ;
- Defender : version des définitions installées (et de la plateforme), ou motif de non-application, avec le rappel que Defender se met à jour seul dès que le PC est connecté à Internet ;
- chaque étape avec son résultat, son code retour éventuel et sa durée ;
- Office détecté (produits, canal, langues), version avant et après, ou motif de non-application (« aucun Office Click-to-Run », « Office 2016/2019 : fin de support Microsoft (octobre 2025) » avec la recommandation de passer à une version prise en charge, « canal absent du dépôt », « langue absente de la source ») ;
- erreurs et avertissements ;
- si le PC était hors ligne en fin de session : rappel de désactiver le mode Avion ou de rebrancher le réseau ;
- si un redémarrage était en attente en fin de session : rappel de redémarrer pour terminer l'installation ;
- point de restauration : point créé par OffPatch (description, date), ou point existant de moins de 24 heures cité à sa place, ou motif de l'absence (protection du système inactive, indicateurs en désaccord, option désactivée) ; le cas échéant, « protection du système activée par Checkpoint-Computer, à vérifier » ;
- version de l'outil et date du dépôt utilisé.

## 9. Interface graphique

Fenêtre WPF unique. En-tête : logo, nom et version de l'outil, date du dépôt, alerte si le dépôt est ancien. Le logo sert aussi d'icône de la fenêtre ; s'il manque, l'outil démarre sans lui. Pied de fenêtre : « © 2026 David Informaticien · Licence MIT » et lien vers le dépôt du projet sur GitHub, ouvert dans le navigateur par défaut. Trois onglets.

**Onglet « Ce PC »**

- Bandeau système : édition, version, build et UBR, architecture, statut ESU (Windows 10), Office détecté, espace libre, alimentation, fabricant, modèle, numéro de série.
- Tableau des étapes : étape, détail (KB ou version), état, case à cocher en mode manuel.
- Bloc Office (lecture seule) : Office détecté (produits, canal, langues, version), source du dépôt correspondante et ses langues, ou motif de non-application.
- Boutons : « Installation automatique », « Installer la sélection », « Redémarrer maintenant » (visible si nécessaire), « Reprendre la session interrompue » (si un état existe).
- Barre de progression globale, étape en cours, dernières lignes du journal.

**Onglet « Dépôt »**

- Résumé : date de la dernière mise à jour, taille totale, alerte de fraîcheur.
- Cibles et sources Office à cocher, langues de chaque source saisies sous la forme `xx-xx` séparées par des virgules, enregistrées dans `settings.json` (`targets`) et `config/office/sources.json` (`enabled`, `languages`, 6.3) par « Enregistrer la sélection ».
- Tableau du manifeste : cible, catégorie, KB ou version, date, taille, état de l'intégrité.
- Boutons : « Vérifier les nouveautés » (`-ListOnly`), « Mettre à jour le dépôt », « Purger », « Préparer un support… », « Annuler ».

**Onglet « Journal »**

- Journal en direct, filtre par niveau, boutons d'ouverture du dossier des journaux et du dossier des rapports.

Règles de comportement :

- Pendant un traitement, les boutons qui entreraient en conflit sont désactivés.
- Un téléchargement peut être annulé. Une étape DISM en cours ne peut pas l'être : le bouton est grisé, avec une infobulle qui l'explique.
- Contrôles WPF standard, présentation sobre, libellés en français, fenêtre redimensionnable et lisible en haute résolution.

## 10. Journalisation

- Face Dépôt : `logs/depot_AAAA-MM-JJ_HHMMSS.log` dans la racine de l'outil.
- Face Installation : `C:\ProgramData\OffPatch\logs\session_AAAA-MM-JJ_HHMMSS.log`, avec une copie à côté du rapport ; sans élévation, `%LOCALAPPDATA%\OffPatch\logs\` (11).
- Format d'une ligne : `2026-10-14 09:12:03 [INFO] message`. Niveaux : DEBUG, INFO, WARN, ERROR. Le niveau minimal est réglé dans `settings.json`.
- Les journaux propres à DISM et à l'ODT sont rangés dans un sous-dossier de la session.

## 11. Sécurité et intégrité

- Téléchargements limités aux noms d'hôte de `allowedDomains`, contrôlés sur toute la chaîne de redirections avant le téléchargement, en `https` seulement (6.1, 7.1). Aucune redirection n'est suivie pendant le transfert, ni par BITS (`RedirectPolicyDisallow`) ni par `HttpClient` : une redirection survenant à ce moment fait échouer le téléchargement (R-16). La garantie principale reste la signature Authenticode et l'empreinte de la racine, vérifiées sur chaque fichier reçu ; la liste des domaines est une défense en profondeur.
- Authenticité vérifiée côté dépôt, en ligne, au téléchargement : `Status` = `Valid`, signataire de l'organisation Microsoft Corporation, chaîne jusqu'à une racine dont l'empreinte figure dans `integrity.trustedRootThumbprints` (racine inconnue : téléchargement refusé avec un message explicite) ; un certificat expiré mais horodaté reste valide, sans contrôle de date d'expiration (7.1, R-10).
- SHA-256 calculé au téléchargement et stocké dans le manifeste, y compris pour chaque fichier d'une source Office. Côté client : revérification du SHA-256 seulement, sur les fichiers utilisés, juste avant l'étape ; toute la source Office avant `setup.exe /configure` (8.4, 8.5).
- Aucune clé de produit : OffPatch n'installe ni n'active aucun produit (3.3). Par précaution, `Write-OpLog` masque toute chaîne de forme de clé dans les journaux d'OffPatch.
- `C:\ProgramData\OffPatch\` porte `resume.ps1` et `state.json`, relus avec les privilèges les plus élevés : contrôle total aux Administrateurs et à Système seulement, lecture aux Utilisateurs, propriétaire Administrateurs, héritage coupé. Contrôle à l'ouverture de chaque session élevée ; un dossier qui ne respecte pas ces droits, ou un lien, est renommé en `OffPatch.ancien_<horodatage>` (rien n'est supprimé, avertissement au journal) et remplacé par un dossier neuf ; en cas d'échec, l'opération s'arrête (R-20). Limite : `resume.ps1` lance l'outil depuis le support, qu'exFAT ne protège par aucun droit.
- Aucune élévation persistante : la tâche planifiée disparaît en fin de session.
- Écriture atomique du manifeste et de `state.json`.

## 12. Tests

Tests unitaires Pester, avec des mocks pour DISM, `Invoke-OpProcess` (fonction unique de lancement des processus, R-14), le registre, `Get-CimInstance`, BITS et le réseau. Les jeux de données de test (manifestes, sorties DISM, clés de registre simulées) sont dans `tests/Fixtures/`.

Tests de planification (`tests/Unit/Planner/`) : chaque cas associe une fixture d'état du PC et une fixture de manifeste au plan attendu, étapes dans l'ordre avec leur état et leurs points de redémarrage :

| Cas | État du PC | Plan attendu (principe) |
|---|---|---|
| P1 | Windows 11 24H2, 26100.1742 | Cumulative relais, redémarrage ; cumulative du dépôt, redémarrage ; enablement package si l'UBR projeté atteint `minUbr`, sinon « Ignorée (prérequis) » |
| P2 | Windows 11 25H2, 26200.9457, cumulative d'octobre au dépôt | Cumulative d'octobre, redémarrage, puis enablement package (UBR projeté ≥ `minUbr`), redémarrage |
| P3 | Windows 11 25H2, 26200.9550 | Cumulative à jour si celle du dépôt n'est pas plus récente ; enablement package installable d'emblée (UBR réel ≥ `minUbr`), redémarrage |
| P4 | Windows 11 26H2 à jour | Aucune étape Windows ; enablement package non applicable |
| P5 | Windows 10 22H2 sans les SSU récents (UBR < 3271) | SSU autonome, puis cumulative, redémarrage |
| P6 | Windows 11 25H2, 26200.9457, aucune cumulative au dépôt qui porte l'UBR à 9550 ou plus | Enablement package « Ignorée (prérequis) », motif « UBR 9457 inférieur à `minUbr` 9550 » ; aucun appel à DISM pour lui |
| P7 | Windows 11, Defender désactivé (antivirus tiers, `AMRunningMode` ni actif ni passif) | Plateforme et définitions Defender `NotApplicable` avec le motif, jamais en erreur ; le reste du plan inchangé |
| P8 | Windows 10 22H2 avec .NET 4.8 (`Release` entre 528040 et 533319), puis le même avec .NET 4.8.1 (`Release` ≥ 533320) | Élément .NET de Windows 10 : fichier ndp48 dans le premier cas, ndp481 dans le second (`netRelease`, 7.2) |
| P9 | Office installé en fr-fr et en-us, source `current` du dépôt en fr-fr seul | Office `NotApplicable`, motif « langue absente de la source » ; ODT non lancé |
| P10 | Office présent sur un canal absent du dépôt | Office conservé, `NotApplicable`, motif « canal absent du dépôt » (8.5) |
| P11 | Aucun Office, ou Office MSI | Office `NotApplicable`, motif « aucun Office Click-to-Run » ; aucun appel à l'ODT |
| P12 | Office LTSC 2024 (canal PerpetualVL2024) plus ancien que la source `perpetualvl2024` du dépôt | Mise à jour depuis la source `perpetualvl2024`, en dernière étape du plan |
| P13 | Office 2019 en boîte (HomeStudent2019Retail, canal Current) | Office `NotApplicable`, « Office 2016/2019 : fin de support Microsoft (octobre 2025) », recommandation au rapport ; la source `current` n'est pas utilisée bien que le canal corresponde |
| P14 | Windows 11 24H2, 26100.1742, cumulative relais absente du dépôt | Relais `MissingFromDepot` ; cumulative et enablement package « Ignorée (prérequis) » |
| P15 | Windows 11 26H2 sous l'UBR minimal | Relais propre à la 26H2, redémarrage, cumulative, redémarrage |
| P16 | Windows 11 25H2, 26200.4349 (minimum exact) | Relais non applicable, cumulative directe |

Tests réels, selon deux moyens :

- **Runners GitHub hébergés** (dépôt public `Dano7762/offpatch`, jetables), pour ce qu'ils couvrent : CI à chaque push (PSScriptAnalyzer et Pester sous Windows PowerShell 5.1, sans accès réseau), contrat en ligne avec le catalogue chaque mercredi (`catalog-contract.yml`), face Dépôt (recherche au catalogue, téléchargements, contrôles d'intégrité, `windows-2025`), Windows 11 ARM64 client sans redémarrage (`windows-11-arm`). Les workflows lourds se déclenchent à la main.
- **Interventions réelles** pour le reste : tout ce qui demande un redémarrage, Windows 11 x64 client, Windows 10, un support physique. On commence toujours par l'action `Plan`, en lecture seule, avant toute installation.

| Test | Situation de départ | Attendu | Où | Résultat |
|---|---|---|---|---|
| T1 | Windows 11 26H2 x64 installé depuis une ISO, sans Office | Mode auto complet, Office `NotApplicable` « aucun Office Click-to-Run », rapport sans erreur | Intervention réelle (redémarrages, x64 client) | À valider après la v1, sur intervention réelle. Couvert en partie : mode auto complet sur VM 25H2 sans Office (partie Windows de T2) et T3 |
| T2 | Windows 11 24H2 x64 avec un Office Click-to-Run préinstallé ancien (Microsoft 365 Famille ou Office 2024, canal Current) | Enablement package appliqué, Office mis à jour depuis la source Current, licence inchangée | Intervention réelle (redémarrages, x64 client) | Partie Windows conforme (VM 25H2 26200.8037 → 26H2 26300.9711, mode auto en console les 19 et 21 octobre 2026, depuis l'interface le 22 octobre 2026). Partie Office à valider après la v1 ; mise à jour d'un Office Current mesurée sur runner (`r08-office`, `office-update-scope`) |
| T3 | Windows 11 26H2 x64 déjà à jour (par exemple la VM de T1 une fois toutes ses étapes faites) | Rien à installer, rapport cohérent | Intervention réelle (VM) ; l'action `Plan` a aussi tourné sur le runner `windows-11-arm` (25H2, non à jour) et sur un 25H2 x64 à jour, où l'enablement package 26H2 reste proposé tant que `includeEnablementPackage` est vrai | Conforme (VM 26H2 26300.9711, 21 et 22 octobre 2026) |
| T4 | Windows 10 22H2 x64 avec ESU actif | Cumulative ESU installée | Intervention réelle (Windows 10) | À valider après la v1, sur un PC inscrit à l'ESU (R-04) |
| T5 | Windows 10 22H2 x64 sans ESU | Avertissement, aucune étape Windows en mode auto | Intervention réelle (Windows 10) | Conforme (VM 19045.2965, 18 octobre 2026 ; depuis un support préparé, 24 octobre 2026) |
| T6 | Windows 11 ARM64 avec un Office 64 bits Click-to-Run ancien | Mode manuel complet, Office mis à jour et fonctionnel | Runner `windows-11-arm` pour les étapes sans redémarrage, puis matériel réel | Étapes sans redémarrage conformes sur runner (`cli-steps-arm64`, `r08-office`) ; matériel réel à valider après la v1 |
| T7 | Support débranché pendant un redémarrage | Fenêtre d'attente, reprise dès le rebranchement, même sur une autre lettre de lecteur | Intervention réelle (redémarrage, support physique) | Conforme (VM Windows 10, clé USB rebranchée sous une autre lettre, 19 octobre 2026) |
| T8 | Préparation d'un support en FAT32 | Refus avec message explicite | Runner `windows-2025` avec un disque virtuel formaté en FAT32, puis support réel | Conforme (runner `t8-support`, FAT32 refusé, exFAT et NTFS préparés et vérifiés ; clé réelle, 24 octobre 2026) |

Les résultats sont notés dans le journal de `TODO.md`.

Matrice de traçabilité (bilan de phase 0) : une ligne par catégorie. Une case vide ou marquée « à traiter » serait un point à régler avant la phase 1 ; il n'en reste aucune depuis la version 1.20. Workflows cités : `depot-x64`, `r02-arm64`, `msu-inspect`, `r06-defender`, `r07-office`, `r07-install`, `r08-office`, `r10-integrity`, `r14-dism`, `catalog-contract`.

| Catégorie | Cibles | Source | Détection (8.3) | Dépendances | Position dans le plan | Scénarios de test |
|---|---|---|---|---|---|---|
| `defender-platform` | Toutes | Catalogue, `catalog-queries.json` (KB4052623, Current Channel (Broad)) | Defender actif ou passif ; `AMProductVersion` ≥ `FileVersion` | Aucune (les définitions en dépendent par l'ordre) | Étape 1 | `r06-defender`, `r10-integrity`, `catalog-contract` ; T1, T6 ; P7 |
| `defender` | Toutes | Lien Microsoft (go.microsoft.com, R-06), `settings.json` (`downloadPages.defenderDefinitions`) | Defender actif ou passif ; `AntivirusSignatureVersion` ≥ `FileVersion` ; désactivé : `NotApplicable` | `runsAfter` : `defender-platform` | Étape 1, après la plateforme | `r06-defender`, `r10-integrity`, `catalog-contract` ; T1, T6 ; P7 |
| `windows-ssu` | `win10-x64` | Élément épinglé (KB5031539) | Build 19045 et UBR < `applyBelowUbr` (3271) | Prérequis bloquant de `windows-lcu` sur image ancienne | Étape 2, avant la cumulative | P5 ; `depot-x64` (liens directs), `r14-dism` (non applicable sur Windows 11) ; T4 |
| `windows-checkpoint` | `win11-x64`, `win11-arm64` | Catalogue, jointe à l'entrée de la cumulative (R-02) | Build de base de la branche et UBR ≥ UBR de la checkpoint (1742) | Prérequis bloquant de `windows-lcu` | Étape 2, avant la cumulative (même dossier pour DISM) | P1 ; `r02-arm64`, `depot-x64` ; T1, T2 ; R-02 ouvert |
| `windows-bridge` | `win11-x64`, `win11-arm64` | Élément épinglé (KB5124010) | Build dans `baseBuilds` et UBR < `applyBelowUbr` (4349 en 24H2 et 25H2, 9550 en 26H2) | `prerequisites` : `windows-checkpoint` ; prérequis bloquant de `windows-lcu` | Étape 2, avant la cumulative, suivie d'un redémarrage | P1, P14 à P16 ; `r14-dism` (installation du même paquet) ; enchaînement réel non essayé |
| `windows-lcu` | Toutes | Catalogue, `catalog-queries.json`, UBR le plus élevé (R-01) ; Windows 10 : release-information | Build dans `baseBuilds` et UBR ≥ `resultingUbr` ; après DISM : liste DISM, puis UBR après redémarrage (8.4) | `prerequisites` : `windows-checkpoint` et `windows-bridge` (Windows 11), `windows-ssu` (Windows 10 ancien) | Étape 2, puis redémarrage | P1 à P5 ; `depot-x64`, `r02-arm64` ; T1 à T4 |
| `windows-ekb` | Windows 11 24H2 et 25H2 | Élément épinglé (KB5121794) | Build dans `appliesToBaseBuilds`, option active ; après redémarrage : build `resultingBuild` | Prérequis `minUbr` (9550, contrôlé par OffPatch seul) ; `runsAfter` : `windows-lcu` | Étape 3, après le redémarrage de la cumulative | P1 à P4, P6 ; `r02-arm64` (R-03), `r14-dism` ; T2 ; regroupement à valider sur intervention réelle |
| `dotnet` | Toutes | Catalogue, `catalog-queries.json` (R-05) | Version du paquet lue dans le .msu, comparée à la liste DISM ; Windows 10 : fichier choisi par `Release` | Aucune | Étape 4 | `msu-inspect`, `r14-dism` ; T1, T4 ; P8 |
| `office-source` | Toutes (mise à jour d'un Office Click-to-Run déjà installé) | ODT `/download`, une source par canal (`config/office/sources.json`) ; page de l'ODT, `settings.json` (`downloadPages.officeDeploymentToolPage`) | Registre Click-to-Run : canal (`CDNBaseUrl`) qui désigne la source, produits et langues ; version de `WINWORD.EXE` ; langues comparées à la source ; aucun Office Click-to-Run, Office 2016/2019 (fin de support, `endOfSupport.productIdPattern`) ou canal absent : `NotApplicable` | Aucune | Étape 5, dernière | `r07-office`, `r08-office`, `r10-integrity`, `office-update-scope` ; T1, T2, T6 ; P9 à P13 |

## 13. Critères d'acceptation de la v1

- Mise à jour du dépôt en un clic, avec le résumé des nouveautés.
- Préparation d'un support filtré, sans perte des rapports déjà présents.
- Tests T2 (partie Windows), T3, T5, T7 et T8 réussis. T1, T4, T6 et la partie Office de T2 sont validés après la v1, sur intervention réelle, dès qu'un PC adapté se présente ; la matrice de 12 donne l'état de chacun.
- Indicateurs de protection du système (8.2 : `SPP\Clients` et `Win32_ShadowStorage`) validés sur intervention réelle, sur un PC où la protection est active d'origine et sur un PC où elle est inactive ; à défaut, `createRestorePointBeforeSession` livré désactivé par défaut. Seul le cas inactif a été vu (VM Windows 10 et Windows 11) : v1 livrée avec `false`.
- Aucun gel de l'interface pendant les traitements longs.
- Journal et rapport produits pour chaque session, y compris en cas d'échec.
- PSScriptAnalyzer sans erreur, tests Pester au vert.
- README couvrant la mise en place, l'usage mensuel et le dépannage courant.

## 14. Évolutions envisagées après la v1

- Sources pour les canaux Microsoft 365 Apps d'entreprise (Monthly Enterprise, Semi-Annual Enterprise), même mécanisme de mise à jour.
- Génération d'une ISO Windows à jour en intégrant la cumulative hors ligne.
- Outil de suppression de logiciels malveillants (MSRT).
- Signature des scripts avec un certificat de code.
- Paquet de préparation ESU Windows 10 (KB5126256 à ce jour) dans le dépôt. Écarté de la v1 : l'inscription à l'ESU demande de toute façon une connexion, et le paquet redémarre le PC de lui-même (R-04).
- Suspension de Windows Update pendant une session, si Microsoft documente un jour une méthode qui expire d'elle-même et fonctionne sous toutes les éditions, y compris Famille. Retirée de la v1 : l'arrêt simple de `wuauserv` tient moins de 5 minutes, la pause par stratégie exclut Famille et dure 35 jours, la pause « Paramètres » n'a pas de méthode programmatique documentée (R-15).

## 15. Historique

- 1.0 (4 octobre 2026) : version initiale.
- 1.1 (4 octobre 2026) : manifeste (7.2), `resultingBuild` remplacé par `baseBuilds` et `resultingUbr` ; détection de la cumulative Windows (8.3) adaptée en conséquence. Suite de R-01 : un même KB est publié pour 24H2, 25H2 et 26H2 avec la même UBR et des builds de base différentes.
- 1.2 (4 octobre 2026) : arborescence (5), dépôt `depot/files/<sha256>/<nom d'origine>`, un dossier par fichier, dédoublonné ; chemin d'exemple du manifeste (7.2) aligné ; purge par comptage de références (7.3) ; ajout de `tests/runner/` et `.github/workflows/`. Suite de R-02 : la checkpoint est jointe à chaque cumulative et DISM explore le dossier du paquet.
- 1.3 (4 octobre 2026) : distinction Windows 10 / 11 par `CurrentBuild`, libellé par `Win32_OperatingSystem.Caption` (8.2, 8.3) ; détection des cumulatives et des checkpoints par l'UBR, liste DISM réservée au diagnostic (8.3) ; enablement package 26H2 en élément épinglé, nouveau fichier `config/pinned-items.json` (3.2, 5, 6.4, 7.3), installé après la cumulative et son redémarrage si l'UBR atteint `minUbr` (8.3). Suite des mesures sur runner (R-02, R-09) et de R-03.
- 1.4 (4 octobre 2026) : règles de prérequis du planificateur (UBR projeté, revérification avant chaque étape, état `SkippedPrerequisite`, dépendances ignorées) (8.3) ; SSU autonome Windows 10 KB5031539 en élément épinglé, catégorie `windows-ssu`, champ `applyBelowUbr` (3.2, 6.4, 8.3) ; paquet .NET identique pour 24H2, 25H2 et 26H2 (8.3) ; tests de planification P1 à P5 (12) ; paquet de préparation ESU en évolution (14). Suite de R-04 et R-05.
- 1.5 (4 octobre 2026) : détection .NET par comparaison de la version du paquet lue dans le .msu avec la liste DISM, choix 4.8 / 4.8.1 sous Windows 10 par la valeur `Release` (8.3) ; lecture du .msu au téléchargement (7.1) ; champs `package` et `netRelease` du manifeste, contre-vérification de `resultingUbr` par le .msu, la valeur du .msu faisant foi en cas de divergence (7.2) ; section 12 : tests réels sur runners GitHub hébergés ou sur intervention réelle, matrice T1 à T8 avec le lieu de chaque test, à la place des VM Hyper-V. Suite de R-05.
- 1.6 (4 octobre 2026) : Defender, applicable si actif ou passif, non applicable avec motif (jamais en erreur) si désactivé ou si `Get-MpComputerStatus` échoue, contrôle de la version après exécution (8.3, 8.4) ; rapport d'intervention : version des définitions installées et rappel de la mise à jour automatique une fois le PC connecté (8.8). Suite de R-06.
- 1.7 (4 octobre 2026) : plateforme Defender (KB4052623) dans le périmètre, catégorie `defender-platform`, canal « Current Channel (Broad) » seul (3.2, 6.2, 7.1, 7.3), retirée des évolutions (14) ; deux types de dépendance, prérequis bloquant (`prerequisites`, conditions) et dépendance d'ordre (`runsAfter`), dans le manifeste et `pinned-items.json` (6.4, 7.2, 8.3) ; plateforme exécutée avant les définitions, attente bornée à 120 s avec avertissement (8.3, 8.4). Suite de R-06.
- 1.8 (4 octobre 2026) : tableau 3.3 : product IDs confirmés (mentions « à vérifier » levées), une seule source Current pour les quatre profils en boîte, colonne de prise en charge sous Windows 10 22H2 (aucun profil pris en charge, d'après les configurations requises Microsoft) ; champ `supportedOn` des profils (6.3) ; avertissement non bloquant en contrôle préalable (8.2), rappel dans l'écran récapitulatif (8.6) et dans le rapport (8.8). Suite de R-07.
- 1.9 (4 octobre 2026) : portée de `allowedDomains` précisée (téléchargements faits par OffPatch, pas le trafic propre de l'ODT) (6.1). Suite de R-07 et R-13.
- 1.10 (5 octobre 2026) : langues par source Office, Current en fr-fr + en-us, LTSC en fr-fr (6.1) ; comparaison des langues installées avec celles de la source avant de lancer l'ODT, `NotApplicable` « langue absente de la source » (8.3, 8.5) ; tableau 8.5 : autre produit Click-to-Run sur un canal du dépôt conservé et mis à jour par défaut ; mise à jour par `setup.exe /configure` seulement, échec en erreur avec le code retour, `OfficeC2RClient.exe` écarté ; retrait par `<Remove All="TRUE" />` + `<Add>` (8.5) ; retrait toujours explicite dans le récapitulatif (8.6). Suite de R-08.
- 1.11 (5 octobre 2026) : version d'Office installée lue sur `WINWORD.EXE` (repli `EXCEL.EXE`, puis `POWERPNT.EXE`) dans le dossier `InstallationPath`, `VersionToReport` en diagnostic, écart signalé et Office « À installer » (8.3) ; tableau 8.5 : option de retrait et d'installation du profil dans les deux cas d'autre produit Click-to-Run, canal absent du dépôt en `NotApplicable` « canal absent du dépôt ». Suite de R-08 et R-09.
- 1.12 (5 octobre 2026) : critères Authenticode au téléchargement (`Valid`, organisation Microsoft Corporation, racine Microsoft, certificat expiré mais horodaté accepté) et SHA-256 de chaque fichier d'une source Office (7.1, 11) ; côté client, SHA-256 seul, juste avant l'étape (8.4, 11) ; source Office entière revérifiée avant `setup.exe /configure`, étape en erreur et ODT non lancé au moindre écart ; garde-fou de 30 min sur l'ODT (`odtTimeoutMinutes`), « délai dépassé », nouvelle détection d'Office ; pas de délai sur DISM (6.1, 8.4, 8.5). Suite de R-10.
- 1.13 (5 octobre 2026) : racines de confiance par empreinte, `integrity.trustedRootThumbprints` (au départ Microsoft Root Certificate Authority 2010, `3B1EFD3A66EA28B16697394703A72CA340A05BD5`) ; signataire jugé sur l'organisation Microsoft Corporation ; racine inconnue : téléchargement refusé avec un message explicite (6.1, 7.1, 11). Suite de R-10.
- 1.14 (6 octobre 2026) : MSCatalogLTS retiré, dossier `lib/` supprimé de l'arborescence et de la copie sur support ; recherche au catalogue par les fonctions du module, avec pagination (paramètre `p`) et plafond de pages au-delà duquel la recherche échoue (5, 7.1, 7.4) ; `retention.windowsMonths` par cible, défauts 1 pour Windows 11 et 2 pour Windows 10, chaque cible obligatoire (6.1, 7.3) ; `minFreeSpaceGB` ramené de 20 à 17, pic mesuré × 1,5 (6.1) ; espace libre du volume du dépôt contrôlé avant téléchargement (7.1) ; FAT32 refusé à cause de la cumulative Windows 11 x64 de plus de 4 Gio, support de 64 Go recommandé pour un dépôt complet (7.4). Suite de R-11 et R-12.
- 1.15 (6 octobre 2026) : `minUbr` contrôlé par OffPatch seul, DISM acceptant l'enablement package sous le prérequis (8.3) ; cas de test de planification P6, enablement package « Ignorée (prérequis) » sans cumulative qui atteigne `minUbr` (12). L'enablement package reste installé après le redémarrage de la cumulative. Suite de R-03.
- 1.16 (6 octobre 2026) : `allowedDomains` remplacé par les 8 noms d'hôte mesurés (retrait de `catalog.update.microsoft.com`, `download.windowsupdate.com` et `officecdn.microsoft.com`) ; règle du nom d'hôte exact, `https` seulement, lien `http` réécrit en `https` sur le même hôte, message de refus avec la ligne à ajouter (6.1) ; chaîne de redirections résolue et contrôlée avant le téléchargement de l'URL finale (7.1) ; limite de BITS et défense en profondeur, Authenticode restant la garantie principale (11). Suite de R-13.
- 1.17 (6 octobre 2026) : exécuteur Windows par `%SystemRoot%\System32\dism.exe` (chemin complet, `/English /Online /Add-Package /NoRestart /LogPath`), `Add-WindowsPackage` écarté ; jugement d'une étape en deux temps (liste DISM juste après, UBR ou build après le redémarrage, sinon « non appliquée après redémarrage (retour arrière probable) ») ; `NotApplicable` reconnu par la ligne `CBS HRESULT=0x800f081e` du journal, avec avertissement « jugé applicable par le planificateur » (8.4) ; contrôle préalable bloquant d'un PowerShell 32 bits sur Windows 64 bits (8.2), lancement du PowerShell natif (8.1). Suite de R-14.
- 1.18 (6 octobre 2026) : option `pauseWindowsUpdateDuringSession` retirée, avec le rétablissement de Windows Update en fin de session (6.1, 8.2, 8.6) ; PC connecté à un réseau : mode Avion recommandé, rappel dans le récapitulatif du mode auto (8.2, 8.6) ; PC hors ligne en fin de session : rappel de désactiver le mode Avion ou de rebrancher le réseau à l'écran de fin et dans le rapport (8.6, 8.8) ; DISM : code 1618 ou 0x80070652 (installation déjà en cours), attente de 5 minutes et une seule nouvelle tentative (8.4) ; suspension de Windows Update notée en évolution (14). Suite de R-15 et R-14.
- 1.19 (6 octobre 2026) : matrice de traçabilité par catégorie (12), accord de David du 4 octobre 2026 ; les cases « à traiter » sont reprises dans `docs/BILAN-PHASE-0.md`. Bilan de phase 0.
- 1.20 (6 octobre 2026) : décisions du bilan de phase 0. Format de `catalog-queries.json` (`searches`, `{month}`, `monthsToSearch`, règles `highestUbr`, `highestUbrFromReleaseInformation`, `latestMonth` triée sur le préfixe `AAAA-MM` du titre, la date du catalogue ne départageant que deux entrées du même mois avec un avertissement, `highestVersion`, `fileNamePattern`) (6.2) ; `downloadPages` dans `settings.json` (6.1) ; cas de planification P7 à P10 (12) ; matrice de traçabilité sans case à traiter (12) ; corrections : détection établie en R-09, regroupement des redémarrages (8.3), `<Remove>` + `<Add>` vérifié (6.3), `Invoke-OpProcess`, dépôt public et contrat hebdomadaire (12) ; point de restauration avant session, actif par défaut, créé seulement si la protection du système est déjà active, vérifié par `Get-ComputerRestorePoint`, point existant de moins de 24 heures cité au rapport, mesures sur runner (6.1, 8.2, 8.8).
- 1.21 (6 octobre 2026) : point de restauration : second indicateur documenté `Win32_ShadowStorage`, protection jugée active seulement si `SPP\Clients` et `Win32_ShadowStorage` concordent, sinon aucun appel et avertissement ; relevé des deux indicateurs dans chaque état sur runner ; relecture après l'appel et mention « protection du système activée par Checkpoint-Computer, à vérifier » (8.2, 8.8) ; critère d'acceptation : indicateurs validés sur intervention réelle, sinon option livrée désactivée par défaut (13).
- 1.22 (6 octobre 2026) : clé de produit : forme contrôlée avant l'ODT (alphabet `BCDFGHJKMPQRTVWXY2346789`, saisie refusée sinon dans l'interface et la CLI), rapport « clé enregistrée, activation non vérifiée, à réaliser en ligne » ; l'ODT écrit la clé en clair dans son journal principal (UTF-16, TEMP de l'utilisateur) et ignore `<Logging Path>` : journaux de l'ODT masqués sur place dans leur encodage d'origine dès la fin de l'étape, avant toute copie, dans un bloc `finally` (tous les chemins de sortie de l'étape) (8.5, 11). Suite de R-08.
- 1.23 (6 octobre 2026) : recentrage sur les mises à jour (décision de David). OffPatch n'installe jamais Windows ni Office, ne gère aucune clé de produit et ne retire aucun produit (2, 3.3, 3.4). Office : mise à jour de l'Office Click-to-Run déjà installé depuis la source locale de son canal, sinon `NotApplicable` « aucun Office Click-to-Run » ; canal lu dans le registre Click-to-Run (`CDNBaseUrl`, identifiants mesurés sur runner) (8.3, 8.5). Retirés : profils d'installation (`profiles.json` remplacé par `config/office/sources.json`, sources par canal et par langue, avec les identifiants de canal installé ; langues sorties de `settings.json`), saisie et contrôle de la clé, PIDKEY et masquage des journaux de l'ODT, `<Remove>` et `<RemoveMSI />`, messages d'activation, avertissement Office sous Windows 10, choix d'édition dans l'interface et le récapitulatif (6.1, 6.3, 8.2, 8.5, 8.6, 8.8, 9, 11). Conservés : sources par canal et par langue, purge selon `v64.cab`, mise à jour par `setup.exe /configure` depuis la source locale, règle « langue absente de la source », vérification de la source avant l'ODT, délai de 30 min, version lue sur `WINWORD.EXE`, masquage générique de `Write-OpLog`. Modèle `update.xml.template` (6.3) ; tests T1, T2, T6 revus et cas P11, P12 (12) ; matrice de traçabilité (ligne `office-source`) mise à jour ; Office reste la dernière étape du plan. Licence conservée par la mise à jour : à valider sur intervention réelle. Suite de R-08.
- 1.24 (6 octobre 2026) : Office 2016 et 2019 (boîte et LTSC) détectés et non mis à jour, `NotApplicable` « Office 2016/2019 : fin de support Microsoft (octobre 2025) », recommandation au rapport de passer à une version prise en charge ; règle contrôlée avant celle du canal (Office 2019 en boîte partage l'identifiant du canal Current) ; motif de reconnaissance dans `config/office/sources.json` (`endOfSupport`), Office 2016 à établir sur intervention réelle (3.3, 8.3, 8.5, 8.8) ; cas P13 et matrice de traçabilité (12). Licence conservée par la mise à jour, mesurée sur runner avec la GVLK publiée par Microsoft (mêmes 5 derniers caractères de clé avant et après) (3.3). Suite de R-08.
- 1.25 (11 octobre 2026) : mise en œuvre de la sélection dans le catalogue (phase 2). `downloadPages.windows10ReleaseInformation` dans `settings.json`, obligatoire avec la règle `highestUbrFromReleaseInformation` (6.1) ; champ `releaseInformationBuild` de l'entrée Windows 10, lecture de la page release-information par ligne de tableau filtrée sur la build de base, repli sur `latestMonth` aussi quand la page est inaccessible, regroupement par KB commun à toutes les règles, avertissements en cas d'égalité ou d'absence de résultat (6.2) ; règles de la liste de mise à jour du dépôt et de `-ListOnly` : prérequis joints, éléments épinglés par cible, identifiants des éléments, fichier déjà au dépôt reconnu par son nom, taille lue en HEAD, liens refusés (7.1). Suite de R-01 et R-02.
- 1.26 (11 octobre 2026) : téléchargement (7.1, étape 4) : redirections refusées pendant le transfert par BITS (`RedirectPolicyDisallow` posé par `Set-BitsTransfer`, `Start-BitsTransfer -SecurityFlags` étant ignoré) et par `HttpClient`, reprise d'un travail BITS ou d'un fichier `.part`, critères de repli sur `HttpClient`, fichier de taille inattendue supprimé ; la limite « BITS suit lui-même une redirection » est levée (11). Suite de R-16.
- 1.27 (12 octobre 2026) : champ `downloadProductId` des sources Office et modèle `download.xml.template` (6.3) : `/download` exige un produit, que `sources.json` ne donnait plus depuis le retrait des profils (1.23). Valeurs reprises des essais R-07 et R-08.
- 1.28 (12 octobre 2026) : champ `windows.esuActivationIds` de `settings.json` (6.1) : identifiants d'activation de l'ESU Windows 10 entreprise, sortis du code comme prévu par la décision de R-04, et contrôlés par `Test-OpConfiguration`.
- 1.29 (12 octobre 2026) : champ `windows.supportedBuilds` de `settings.json` (6.1) : builds de base prises en charge par famille, lues par le contrôle préalable « cible reconnue » (8.2) au lieu d'être écrites dans le code (décision de David), contrôlées par `Test-OpConfiguration`.
- 1.30 (12 octobre 2026) : table `checkpointUbr` de `catalog-queries.json` (6.2) : UBR des cumulatives checkpoint, que la page release-information ne donne pas (ligne 26100.1742 sans KB, relevé du 12 octobre 2026), recopié dans `resultingUbr` de l'élément `windows-checkpoint` ; détection de la checkpoint sur cette valeur (8.3). Suite de R-02.
- 1.31 (17 octobre 2026) : Office Click-to-Run 32 bits non mis à jour, `NotApplicable` « Office 32 bits : la source du dépôt est en 64 bits », à la détection et à l'exécution (8.3, 8.5) ; décision de David.
- 1.32 (17 octobre 2026) : `integrity.trustedRootThumbprints` complété de Microsoft Root Certificate Authority 2011 (`8F43288AD272F3103B6FB1428485EA3014C0BCFE`, dépôt PKI de Microsoft), racine des cumulatives .NET Windows 11 d'octobre 2026 (6.1, R-10) ; .msu illisible par `expand.exe` (code -1 sur les cumulatives de plus de 4 Go) : paquet non lu, le titre fait foi pour une cumulative, refus pour .NET dont la détection dépend du paquet (7.1, R-09).
- 1.33 (18 octobre 2026) : cumulatives .NET de Windows 11 publiées par version de Windows depuis octobre 2026 (KB5127690 pour 24H2 et 25H2, KB5127694 pour 26H2) : champ `versionBuilds` de `catalog-queries.json` (6.2), un élément .NET par KB avec ses `baseBuilds` (7.2), rétention par build (7.3), détection limitée aux builds de l'élément (8.3) ; décision de David. Suite de R-05.
- 1.34 (18 octobre 2026) : test T3 reformulé en « Windows 11 26H2 x64 déjà à jour » (12) : sur un 25H2, l'enablement package 26H2 est toujours proposé tant que `windows.includeEnablementPackage` est vrai, « rien à installer » n'y est pas atteignable ; décision de David.
- 1.35 (18 octobre 2026) : Defender sur une plateforme ancienne sans `AMRunningMode` (4.18.1909.6, relevé sur un Windows 10 22H2) : jugé actif si `AMServiceEnabled` et `AntivirusEnabled` sont vrais (8.3). Accord de David du 18 octobre 2026, suite du relevé R-06.
- 1.36 (18 octobre 2026) : Windows 10, installation des .msu par `wusa.exe /quiet /norestart` au lieu de DISM en ligne, que Microsoft ne prend en charge qu'à partir de Windows 11 21H2 (8.4, R-19) ; codes 0, 3010 et 2359302 mesurés sur un Windows 10 22H2. Accord de David du 18 octobre 2026.
- 1.37 (18 octobre 2026) : Windows 10 sans ESU actif ou détectable, l'étape .NET est ignorée en mode auto comme l'étape Windows, sauf forçage (8.2) : mesuré sur un Windows 10 22H2 non inscrit, la cumulative .NET s'installe puis est écartée au redémarrage, sans erreur (R-19). Accord de David du 18 octobre 2026.
- 1.38 (21 octobre 2026) : pas de mise en veille automatique pendant la session et les installations (`SetThreadExecutionState`, aucun réglage d'alimentation modifié) ; rappel de redémarrer à l'écran de fin et dans le rapport quand un redémarrage est en attente (8.6, 8.8). Accord de David du 21 octobre 2026, après la session sur VM où le PC hôte s'est mis en veille et où le .NET a fini en code 3010 sans rappel. Rapport : suffixe `_2`, `_3`… au lieu d'écraser un rapport du même jour (8.8), défaut constaté le même jour (le rapport de T3 a remplacé celui de la session auto).
- 1.39 (21 octobre 2026) : onglet Dépôt (9). Champ facultatif `enabled` des sources Office (6.3), que suppose la case à cocher par source déjà prévue en 9 ; langues saisies par source (forme `xx-xx`) ; seules les lignes `targets`, `enabled` et `languages` sont réécrites, présentation des fichiers conservée. Précision de mise en œuvre, sans changement de périmètre.
- 1.40 (22 octobre 2026) : logo de l'outil dans l'en-tête et comme icône de la fenêtre (`app/gui/OffPatch.png`, fond transparent), pied de fenêtre avec l'auteur, la licence MIT et le lien vers le dépôt GitHub du projet (5, 9). Demande et accord de David du 22 octobre 2026. Ligne de version en tête du document remise à jour (elle indiquait encore 1.34).
- 1.41 (22 octobre 2026) : préparation d'un support (7.4), précisions de mise en œuvre sans changement de périmètre : `Lancer-OffPatch.cmd` et `LICENSE` copiés avec l'outil (le lanceur manquait à la liste), OffPatch à la racine du support, lecteur de l'outil refusé comme support, élément incomplet au dépôt écarté avec un avertissement, avertissement sous le double du dépôt retenu, espace demandé sans les fichiers déjà présents. Accord de David du 22 octobre 2026.
- 1.42 (22 octobre 2026) : copie sur le support (7.4, étape 6) : manifeste filtré avec la date du dépôt d'origine, écrit seulement après des copies réussies ; dossiers du dépôt que le support ne doit plus porter supprimés (choix de David du 22 octobre 2026) ; lecteur portant des dossiers `app`, `config`, `tools` ou `depot` étrangers à OffPatch refusé (précision de sécurité, validée par David le 22 octobre 2026) ; annulation entre deux dossiers. Action CLI `Support`.
- 1.43 (24 octobre 2026) : matrice des tests réels (12) complétée d'une colonne « Résultat » ; critère d'acceptation (13) : T2 (partie Windows), T3, T5, T7 et T8 réussis, T1, T4, T6 et la partie Office de T2 validés après la v1 sur intervention réelle (pas de PC adapté chez David) ; `createRestorePointBeforeSession` livré à `false` (6.1, 8.2), le cas « protection active d'origine » n'ayant pas été vu sur un PC réel, comme le prévoyait déjà 13. Décisions de David du 24 octobre 2026.
- 1.44 (3 décembre 2026) : `monthsToSearch` passe de 2 à 3 (6.2). Le 3 décembre 2026, aucune cumulative .NET pour Windows 10 22H2 en novembre et décembre pas encore publié : la cible `win10-x64` ne retenait aucun élément .NET (contrat en ligne en échec, R-01). Accord de David du 3 décembre 2026.
- 1.45 (24 décembre 2026) : cumulative relais, catégorie `windows-bridge` (3.2, 6.2, 6.4, 8.3, 12), exigée par Microsoft avant les cumulatives de novembre et décembre 2026 ; droits de `C:\ProgramData\OffPatch` réservés aux administrateurs et journaux sans élévation dans `%LOCALAPPDATA%` (5, 10, 11) ; motif détaillé pour 0x800f081f (8.4). R-20. Purge : rétention des cumulatives Windows comptée par version de Windows, comme .NET, pour garder la dernière d'une version sortie du support (7.3). Corrections demandées par David le 24 décembre 2026, sans essai réel.
