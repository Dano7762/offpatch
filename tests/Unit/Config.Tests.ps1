# Lecture et validation de la configuration (cahier des charges, 6.1 à 6.4). La configuration réelle du dépôt doit
# être sans anomalie ; chaque altération simulée doit être signalée. Aucun accès réseau.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Variables partagées entre blocs Pester, non vues par l''analyse.')]
param()

BeforeAll {
    Set-StrictMode -Version Latest
    $root =Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    foreach ($name in 'Get-OpRoot', 'Get-OpPath', 'Read-OpJsonFile', 'Test-OpConfiguration', 'Get-OpConfiguration') {
        . (Join-Path $root "app\module\OffPatch\Private\$name.ps1")
    }
    # Une copie neuve de la configuration réelle, à altérer dans chaque test.
    function Get-FreshConfiguration {
        [pscustomobject]@{
            Settings       = Read-OpJsonFile -Path (Join-Path $root 'config\settings.json')
            CatalogQueries = Read-OpJsonFile -Path (Join-Path $root 'config\catalog-queries.json')
            PinnedItems    = Read-OpJsonFile -Path (Join-Path $root 'config\pinned-items.json')
            OfficeSources  = Read-OpJsonFile -Path (Join-Path $root 'config\office\sources.json')
        }
    }
}

Describe 'Get-OpConfiguration' {
    It 'charge la configuration réelle du dépôt sans anomalie' {
        $c = Get-OpConfiguration -Root $root
        @($c.Settings.targets).Count | Should -BeGreaterThan 0
        @(Test-OpConfiguration -Configuration $c).Count | Should -Be 0
    }

    It 'liste toutes les anomalies dans une seule erreur' {
        $copy = Join-Path $TestDrive 'outil'
        New-Item -ItemType Directory -Force -Path (Join-Path $copy 'config\office') | Out-Null
        Set-Content -Path (Join-Path $copy 'offpatch.root') -Value '{}' -Encoding UTF8
        foreach ($f in 'settings.json', 'catalog-queries.json', 'pinned-items.json') { Copy-Item (Join-Path $root "config\$f") (Join-Path $copy "config\$f") }
        Copy-Item (Join-Path $root 'config\office\sources.json') (Join-Path $copy 'config\office\sources.json')
        $settings = Get-Content (Join-Path $copy 'config\settings.json') -Raw -Encoding UTF8
        $settings = $settings -replace '"level": "INFO"', '"level": "BAVARD"' -replace '"maxAutoReboots": 5', '"maxAutoReboots": 0'
        [IO.File]::WriteAllText((Join-Path $copy 'config\settings.json'), $settings, (New-Object System.Text.UTF8Encoding $false))
        { Get-OpConfiguration -Root $copy } | Should -Throw -ExpectedMessage '*2 anomalie(s)*maxAutoReboots*logging.level*'
    }
}

Describe 'Read-OpJsonFile' {
    It 'nomme le fichier absent' {
        { Read-OpJsonFile -Path (Join-Path $TestDrive 'absent.json') } | Should -Throw -ExpectedMessage '*absent.json*'
    }

    It 'nomme le fichier illisible' {
        $bad = Join-Path $TestDrive 'casse.json'
        Set-Content -Path $bad -Value '{ "a": ' -Encoding UTF8
        { Read-OpJsonFile -Path $bad } | Should -Throw -ExpectedMessage '*illisible*casse.json*'
    }
}

Describe 'Test-OpConfiguration' {
    It 'signale <Attendu>' -TestCases @(
        @{ Attendu = 'une cible sans rétention'; Alter = { param($c) $c.Settings.retention.windowsMonths.PSObject.Properties.Remove('win10-x64') }; Message = '*windowsMonths*win10-x64*' }
        @{ Attendu = 'une cible inconnue'; Alter = { param($c) $c.Settings.targets = @('win11-x64', 'win7-x86') }; Message = '*cible inconnue*win7-x86*' }
        @{ Attendu = 'un domaine avec joker'; Alter = { param($c) $c.Settings.allowedDomains = @($c.Settings.allowedDomains) + '*.microsoft.com' }; Message = "*noms d'hôte exacts*" }
        @{ Attendu = 'un lien downloadPages hors allowedDomains'; Alter = { param($c) $c.Settings.downloadPages.officeDeploymentToolPage = 'https://exemple.net/odt' }; Message = '*exemple.net*allowedDomains*' }
        @{ Attendu = 'un lien downloadPages en http'; Alter = { param($c) $c.Settings.downloadPages.defenderDefinitions.x64 = 'http://go.microsoft.com/fwlink/?LinkID=121721&arch=x64' }; Message = '*non https*' }
        @{ Attendu = 'une empreinte de racine invalide'; Alter = { param($c) $c.Settings.integrity.trustedRootThumbprints = @('1234') }; Message = '*empreinte de racine invalide*' }
        @{ Attendu = 'un point de restauration non booléen'; Alter = { param($c) $c.Settings.client.createRestorePointBeforeSession = 'oui' }; Message = '*createRestorePointBeforeSession*' }
        @{ Attendu = 'un UBR de checkpoint invalide'; Alter = { param($c) $c.CatalogQueries.checkpointUbr = [pscustomobject]@{ 'KB5043080' = 'x' } }; Message = '*checkpointUbr*KB5043080*' }
        @{ Attendu = 'une cumulative relais sans seuil'; Alter = { param($c) @($c.PinnedItems.items | Where-Object { $_.category -eq 'windows-bridge' })[0].PSObject.Properties.Remove('applyBelowUbr') }; Message = '*windows-bridge*applyBelowUbr*' }
        @{ Attendu = 'une cumulative relais qui n''atteint pas son seuil'; Alter = { param($c) @($c.PinnedItems.items | Where-Object { $_.category -eq 'windows-bridge' })[0].resultingUbr = 4000 }; Message = '*windows-bridge*applyBelowUbr*' }
        @{ Attendu = 'une build de base mal formée'; Alter = { param($c) $c.Settings.windows.supportedBuilds.win11 = @(26100, '26H2') }; Message = '*build de base invalide*26H2*' }
        @{ Attendu = 'une famille cible sans builds prises en charge'; Alter = { param($c) $c.Settings.windows.supportedBuilds.PSObject.Properties.Remove('win11') }; Message = '*supportedBuilds.win11*' }
        @{ Attendu = 'un identifiant ESU mal formé'; Alter = { param($c) $c.Settings.windows.esuActivationIds = @('pas-un-guid') }; Message = '*identifiant ESU invalide*pas-un-guid*' }
        @{ Attendu = 'la cible win10-x64 sans identifiant ESU'; Alter = { param($c) $c.Settings.windows.PSObject.Properties.Remove('esuActivationIds') }; Message = '*esuActivationIds*win10-x64*' }
        @{ Attendu = 'une langue Office mal formée'; Alter = { param($c) $c.OfficeSources.sources[0].languages = @('français') }; Message = '*langue*français*' }
        @{ Attendu = 'un motif de titre invalide'; Alter = { param($c) $c.CatalogQueries.targets.'win11-x64'[0].includeTitlePattern = '(non fermé' }; Message = '*includeTitlePattern*' }
        @{ Attendu = 'une règle de sélection inconnue'; Alter = { param($c) $c.CatalogQueries.targets.'win11-x64'[0].pick = 'latest' }; Message = '*règle de sélection*latest*' }
        @{ Attendu = 'une sélection par release-information sans build de base'; Alter = { param($c) $c.CatalogQueries.targets.'win10-x64'[0].PSObject.Properties.Remove('releaseInformationBuild') }; Message = '*releaseInformationBuild*' }
        @{ Attendu = 'une sélection par release-information sans adresse de la page'; Alter = { param($c) $c.Settings.downloadPages.PSObject.Properties.Remove('windows10ReleaseInformation') }; Message = '*windows10ReleaseInformation absent*' }
        @{ Attendu = 'une page release-information hors allowedDomains'; Alter = { param($c) $c.Settings.downloadPages.windows10ReleaseInformation = 'https://exemple.net/release' }; Message = '*exemple.net*allowedDomains*' }
        @{ Attendu = 'une table versionBuilds avec une autre règle que latestMonth'; Alter = { param($c) $c.CatalogQueries.targets.'win11-x64'[0] | Add-Member -NotePropertyName versionBuilds -NotePropertyValue ([pscustomobject]@{ '25H2' = 26200 }) -Force }; Message = '*versionBuilds ne s''emploie qu''avec*latestMonth*' }
        @{ Attendu = 'une table versionBuilds mal formée'; Alter = { param($c) ($c.CatalogQueries.targets.'win11-x64' | Where-Object { $_.category -eq 'dotnet' }).versionBuilds = [pscustomobject]@{ '25H2' = 'x' } }; Message = '*versionBuilds*25H2*invalide*' }
        @{ Attendu = 'une dépendance vers une catégorie inconnue'; Alter = { param($c) $c.CatalogQueries.targets.'win10-x64'[0].prerequisites = @('windows-ssu-old') }; Message = '*windows-ssu-old*' }
        @{ Attendu = 'un élément épinglé dont le SHA-1 ne correspond pas au nom'; Alter = { param($c) $c.PinnedItems.items[0].sha1 = ('0' * 40) }; Message = "*empreinte du nom de fichier*" }
        @{ Attendu = 'un élément épinglé hors allowedDomains'; Alter = { param($c) $c.PinnedItems.items[0].url = 'https://exemple.net/a_' + $c.PinnedItems.items[0].sha1 + '.msu' }; Message = '*hôte du lien*' }
        @{ Attendu = 'deux sources sur le même canal'; Alter = { param($c) $c.OfficeSources.sources[1].channel = 'Current' }; Message = '*canal Current déjà couvert*' }
        @{ Attendu = 'un identifiant de canal attribué à deux sources'; Alter = { param($c) $c.OfficeSources.sources[1].installedChannelIds = @($c.OfficeSources.sources[0].installedChannelIds) }; Message = '*déjà attribué*' }
        @{ Attendu = 'une source sans identifiant de canal installé'; Alter = { param($c) $c.OfficeSources.sources[2].installedChannelIds = @() }; Message = '*installedChannelIds est vide*' }
        @{ Attendu = 'un dossier de source mal formé'; Alter = { param($c) $c.OfficeSources.sources[0].folder = 'C:\office' }; Message = '*folder doit être*' }
        @{ Attendu = 'un produit de téléchargement invalide'; Alter = { param($c) $c.OfficeSources.sources[1].downloadProductId = 'ProPlus 2024' }; Message = '*downloadProductId*' }
        @{ Attendu = 'une source sans produit de téléchargement'; Alter = { param($c) $c.OfficeSources.sources[0].PSObject.Properties.Remove('downloadProductId') }; Message = '*current : downloadProductId*' }
        @{ Attendu = 'un motif de fin de support invalide'; Alter = { param($c) $c.OfficeSources.endOfSupport.productIdPattern = '(2019' }; Message = '*endOfSupport.productIdPattern*' }
    ) {
        param($Attendu, $Alter, $Message)
        $c = Get-FreshConfiguration
        & $Alter $c
        $errors = @(Test-OpConfiguration -Configuration $c)
        $errors.Count | Should -BeGreaterThan 0 -Because "l'anomalie « $Attendu » doit être signalée"
        ($errors -join ' | ') | Should -BeLike $Message
    }
}
