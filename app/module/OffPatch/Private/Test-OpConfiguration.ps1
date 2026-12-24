function Test-OpConfiguration {
    <#
    .SYNOPSIS
        Contrôle la configuration chargée (settings, catalog-queries, pinned-items, sources Office) et renvoie la
        liste des anomalies, en français ; liste vide si tout est cohérent.

    .DESCRIPTION
        Règles tirées du cahier des charges (6.1 à 6.4, 7.3, 8.2) : versions de schéma, cibles connues, rétention par
        cible, valeurs du client, niveau du journal, empreintes de racine, hôtes exacts de allowedDomains, liens
        downloadPages en https sur un hôte autorisé, recherches du catalogue (catégories, motifs, règles de sélection,
        dépendances), éléments épinglés (lien, SHA-1, builds), sources Office (un canal par source, dossier, langues,
        produit de téléchargement, identifiants de canal installé uniques).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Configuration
    )

    $errors = New-Object System.Collections.Generic.List[string]
    $knownTargets = 'win11-x64', 'win11-arm64', 'win10-x64'
    $categories = 'windows-lcu', 'windows-checkpoint', 'windows-bridge','windows-ekb', 'windows-ssu', 'dotnet', 'defender-platform', 'defender', 'office-source'
    $picks = 'latestMonth', 'highestUbr', 'highestUbrFromReleaseInformation', 'highestVersion'
    $hostPattern = '^[a-z0-9]([a-z0-9\-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9\-]*[a-z0-9])?)+$'

    function Test-Property([object]$Object, [string]$Name) {
        $null -ne $Object -and $null -ne $Object.PSObject.Properties[$Name]
    }
    function Test-Regex([string]$Pattern) {
        try { [void][regex]::new($Pattern); $true } catch { $false }
    }

    # settings.json
    $s = $Configuration.Settings
    if ([int]$s.schemaVersion -ne 1) { $errors.Add("settings.json : schemaVersion $($s.schemaVersion) non pris en charge (attendu : 1).") }
    $targets = @($s.targets)
    if ($targets.Count -eq 0) { $errors.Add('settings.json : aucune cible dans targets.') }
    foreach ($t in $targets) {
        if ($knownTargets -notcontains $t) { $errors.Add("settings.json : cible inconnue « $t » (connues : $($knownTargets -join ', ')).") ; continue }
        if (-not (Test-Property $s.retention.windowsMonths $t)) { $errors.Add("settings.json : retention.windowsMonths n'a pas de valeur pour la cible $t.") }
        elseif ([int]$s.retention.windowsMonths.$t -lt 1) { $errors.Add("settings.json : retention.windowsMonths.$t doit valoir au moins 1.") }
    }
    # Builds de base prises en charge (3.1), par famille : obligatoires pour chaque famille des cibles.
    $supported = $null
    if (Test-Property $s.windows 'supportedBuilds') { $supported = $s.windows.supportedBuilds }
    foreach ($family in @($targets | ForEach-Object { ([string]$_ -split '-')[0] } | Sort-Object -Unique)) {
        if (@('win10', 'win11') -notcontains $family) { continue }
        $list = @()
        if (Test-Property $supported $family) { $list = @($supported.$family) }
        if ($list.Count -eq 0) { $errors.Add("settings.json : windows.supportedBuilds.$family absent ou vide, obligatoire avec une cible $family.") }
        foreach ($b in $list) { if ([string]$b -notmatch '^\d{5}$') { $errors.Add("settings.json : build de base invalide « $b » dans windows.supportedBuilds.$family (nombre de 5 chiffres).") } }
    }
    # Identifiants d'activation de l'ESU Windows 10 entreprise (R-04), un par année, dans l'ordre.
    $esuIds = @()
    if (Test-Property $s.windows 'esuActivationIds') { $esuIds = @($s.windows.esuActivationIds) }
    foreach ($id in $esuIds) { if ([string]$id -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { $errors.Add("settings.json : identifiant ESU invalide « $id » (GUID en minuscules).") } }
    if ($targets -contains 'win10-x64' -and $esuIds.Count -eq 0) { $errors.Add('settings.json : windows.esuActivationIds absent ou vide, obligatoire avec la cible win10-x64.') }
    if ([int]$s.retention.officeVersions -lt 1) { $errors.Add('settings.json : retention.officeVersions doit valoir au moins 1.') }
    $client = $s.client
    foreach ($rule in @(@('minFreeSpaceGB', 1), @('maxAutoReboots', 1), @('rebootCountdownSeconds', 0), @('staleDepotWarningDays', 1), @('odtTimeoutMinutes', 1))) {
        if (-not (Test-Property $client $rule[0])) { $errors.Add("settings.json : client.$($rule[0]) absent.") }
        elseif ([int]$client.($rule[0]) -lt $rule[1]) { $errors.Add("settings.json : client.$($rule[0]) doit valoir au moins $($rule[1]).") }
    }
    if (-not (Test-Property $client 'createRestorePointBeforeSession') -or $client.createRestorePointBeforeSession -isnot [bool]) {
        $errors.Add('settings.json : client.createRestorePointBeforeSession doit valoir true ou false.')
    }
    if (@('DEBUG', 'INFO', 'WARN', 'ERROR') -notcontains $s.logging.level) { $errors.Add("settings.json : logging.level « $($s.logging.level) » inconnu (DEBUG, INFO, WARN, ERROR).") }
    $thumbprints = @($s.integrity.trustedRootThumbprints)
    if ($thumbprints.Count -eq 0) { $errors.Add('settings.json : integrity.trustedRootThumbprints est vide.') }
    foreach ($tp in $thumbprints) { if ($tp -notmatch '^[0-9A-Fa-f]{40}$') { $errors.Add("settings.json : empreinte de racine invalide « $tp » (40 caractères hexadécimaux).") } }
    $allowed = @($s.allowedDomains)
    foreach ($d in $allowed) { if ($d -notmatch $hostPattern) { $errors.Add("settings.json : allowedDomains doit contenir des noms d'hôte exacts, sans schéma ni joker : « $d ».") } }
    $links = New-Object System.Collections.Generic.List[string]
    if (Test-Property $s 'downloadPages') {
        foreach ($p in @($s.downloadPages.defenderDefinitions.PSObject.Properties)) { $links.Add([string]$p.Value) }
        $links.Add([string]$s.downloadPages.officeDeploymentToolPage)
        if (Test-Property $s.downloadPages 'windows10ReleaseInformation') { $links.Add([string]$s.downloadPages.windows10ReleaseInformation) }
        foreach ($t in $targets) {
            $arch = ($t -split '-')[1]
            if (-not (Test-Property $s.downloadPages.defenderDefinitions $arch)) { $errors.Add("settings.json : downloadPages.defenderDefinitions n'a pas de lien pour l'architecture $arch (cible $t).") }
        }
    } else { $errors.Add('settings.json : downloadPages absent.') }
    foreach ($l in $links) {
        $uri = $null
        if (-not [uri]::TryCreate($l, [UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -ne 'https') { $errors.Add("settings.json : lien downloadPages invalide ou non https : « $l ».") }
        elseif ($allowed -notcontains $uri.Host.ToLowerInvariant()) { $errors.Add("settings.json : l'hôte de « $l » n'est pas dans allowedDomains.") }
    }

    # catalog-queries.json
    $q = $Configuration.CatalogQueries
    if ([int]$q.schemaVersion -ne 1) { $errors.Add("catalog-queries.json : schemaVersion $($q.schemaVersion) non pris en charge (attendu : 1).") }
    if ([int]$q.monthsToSearch -lt 1) { $errors.Add('catalog-queries.json : monthsToSearch doit valoir au moins 1.') }
    # UBR atteint par chaque checkpoint (R-02), facultatif : sans valeur, la checkpoint est signalée au dépôt.
    if (Test-Property $q 'checkpointUbr') {
        foreach ($p in @($q.checkpointUbr.PSObject.Properties)) {
            if ($p.Name -notmatch '^KB\d+$' -or [string]$p.Value -notmatch '^\d+$' -or [int]$p.Value -lt 1) { $errors.Add("catalog-queries.json : checkpointUbr « $($p.Name) » = « $($p.Value) » invalide (KB<n> et UBR entier positif).") }
        }
    }
    foreach ($t in $targets) {
        if (-not (Test-Property $q.targets $t)) { $errors.Add("catalog-queries.json : aucune recherche pour la cible $t.") ; continue }
        foreach ($entry in @($q.targets.$t)) {
            $label = "catalog-queries.json, $t / $($entry.category)"
            if ($categories -notcontains $entry.category) { $errors.Add("$label : catégorie inconnue.") }
            if (@($entry.searches).Count -eq 0) { $errors.Add("$label : aucune recherche (searches).") }
            foreach ($field in 'includeTitlePattern', 'excludeTitlePattern') {
                if (-not $entry.$field -or -not (Test-Regex $entry.$field)) { $errors.Add("$label : $field absent ou invalide.") }
            }
            if ((Test-Property $entry 'fileNamePattern') -and -not (Test-Regex $entry.fileNamePattern)) { $errors.Add("$label : fileNamePattern invalide.") }
            if ($picks -notcontains $entry.pick) { $errors.Add("$label : règle de sélection « $($entry.pick) » inconnue ($($picks -join ', ')).") }
            if ($entry.pick -eq 'highestUbrFromReleaseInformation') {
                if (-not (Test-Property $entry 'releaseInformationBuild') -or [int]$entry.releaseInformationBuild -lt 10000) { $errors.Add("$label : releaseInformationBuild absent ou invalide (build de base lue sur la page release-information).") }
                if (-not (Test-Property $s.downloadPages 'windows10ReleaseInformation')) { $errors.Add("$label : settings.json, downloadPages.windows10ReleaseInformation absent (page release-information).") }
            }
            # versionBuilds : version de Windows (« 25H2 ») → build de base, un élément par KB du mois (R-05).
            if (Test-Property $entry 'versionBuilds') {
                if ($entry.pick -ne 'latestMonth') { $errors.Add("$label : versionBuilds ne s'emploie qu'avec la règle latestMonth.") }
                $pairs = @($entry.versionBuilds.PSObject.Properties)
                if ($pairs.Count -eq 0) { $errors.Add("$label : versionBuilds est vide.") }
                foreach ($p in $pairs) {
                    if ($p.Name -notmatch '^\d{2}H\d$' -or [string]$p.Value -notmatch '^\d{5}$') { $errors.Add("$label : versionBuilds, « $($p.Name) » : $($p.Value) invalide (version de la forme 25H2, build de 5 chiffres).") }
                }
            }
            foreach ($dep in @($entry.prerequisites) + @($entry.runsAfter)) {
                if ($dep -and $categories -notcontains $dep) { $errors.Add("$label : dépendance vers une catégorie inconnue « $dep ».") }
            }
        }
    }

    # pinned-items.json
    $ids = @{}
    foreach ($item in @($Configuration.PinnedItems.items)) {
        $label = "pinned-items.json, $($item.id)"
        if ($ids.ContainsKey($item.id)) { $errors.Add("$label : identifiant en double.") } else { $ids[$item.id] = $true }
        if ($categories -notcontains $item.category) { $errors.Add("$label : catégorie inconnue « $($item.category) ».") }
        $uri = $null
        if (-not [uri]::TryCreate([string]$item.url, [UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -ne 'https') { $errors.Add("$label : lien invalide ou non https.") }
        elseif ($allowed -notcontains $uri.Host.ToLowerInvariant()) { $errors.Add("$label : l'hôte du lien n'est pas dans allowedDomains.") }
        if ($item.sha1 -notmatch '^[0-9a-f]{40}$') { $errors.Add("$label : sha1 invalide (40 caractères hexadécimaux en minuscules).") }
        elseif ($uri -and $uri.AbsolutePath -notmatch ('_' + $item.sha1 + '\.\w+$')) { $errors.Add("$label : le sha1 ne correspond pas à l'empreinte du nom de fichier.") }
        if (@($item.appliesToBaseBuilds).Count -eq 0) { $errors.Add("$label : appliesToBaseBuilds est vide.") }
        # Cumulative relais (R-20) : seuil sous lequel elle s'impose, et UBR atteint, qui doit couvrir ce seuil.
        if ($item.category -eq 'windows-bridge') {
            if (-not (Test-Property $item 'applyBelowUbr') -or -not (Test-Property $item 'resultingUbr') -or [int]$item.applyBelowUbr -lt 1 -or [int]$item.resultingUbr -lt [int]$item.applyBelowUbr) {
                $errors.Add("$label : applyBelowUbr et resultingUbr sont obligatoires pour windows-bridge, avec resultingUbr au moins égal à applyBelowUbr.")
            }
        }
    }

    # office/sources.json : une source par canal, ses langues, les identifiants de canal lus dans le registre (8.3)
    $o = $Configuration.OfficeSources
    if ([int]$o.schemaVersion -ne 1) { $errors.Add("sources.json : schemaVersion $($o.schemaVersion) non pris en charge (attendu : 1).") }
    if (-not (Test-Property $o 'endOfSupport') -or -not $o.endOfSupport.productIdPattern -or -not (Test-Regex $o.endOfSupport.productIdPattern)) {
        $errors.Add('sources.json : endOfSupport.productIdPattern absent ou invalide (reconnaissance d''Office 2016/2019).')
    }
    elseif (-not $o.endOfSupport.reason -or -not $o.endOfSupport.recommendation) { $errors.Add('sources.json : endOfSupport.reason et endOfSupport.recommendation sont obligatoires.') }
    $sourceIds = @{}
    $channels = @{}
    $channelIds = @{}
    foreach ($src in @($o.sources)) {
        $label = "sources.json, $($src.id)"
        if (-not $src.id) { $errors.Add('sources.json : source sans identifiant.') ; continue }
        if ($sourceIds.ContainsKey($src.id)) { $errors.Add("$label : identifiant en double.") } else { $sourceIds[$src.id] = $true }
        if (-not $src.channel) { $errors.Add("$label : channel absent.") }
        elseif ($channels.ContainsKey($src.channel)) { $errors.Add("$label : canal $($src.channel) déjà couvert par une autre source.") } else { $channels[$src.channel] = $true }
        if ([string]$src.folder -notmatch '^office/[a-z0-9]+$') { $errors.Add("$label : folder doit être de la forme office/<nom>.") }
        if (-not (Test-Property $src 'downloadProductId') -or [string]$src.downloadProductId -notmatch '^[A-Za-z0-9]+$') { $errors.Add("$label : downloadProductId absent ou invalide (product ID de l'ODT).") }
        if ((Test-Property $src 'enabled') -and $src.enabled -isnot [bool]) { $errors.Add("$label : enabled doit valoir true ou false.") }
        $languages = @($src.languages)
        if ($languages.Count -eq 0) { $errors.Add("$label : aucune langue.") }
        foreach ($lang in $languages) { if ($lang -notmatch '^[a-z]{2}-[a-z]{2}$') { $errors.Add("$label : langue « $lang » invalide (forme xx-xx).") } }
        $ids = @($src.installedChannelIds)
        if ($ids.Count -eq 0) { $errors.Add("$label : installedChannelIds est vide : le canal installé ne pourrait pas être reconnu.") }
        foreach ($id in $ids) {
            if ($id -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { $errors.Add("$label : identifiant de canal « $id » invalide (GUID en minuscules).") }
            elseif ($channelIds.ContainsKey($id)) { $errors.Add("$label : identifiant de canal $id déjà attribué à une autre source.") } else { $channelIds[$id] = $true }
        }
    }

    # Une chaîne par anomalie ; l'appelant regroupe le résultat avec @().
    $errors.ToArray()
}
