# OffPatch-Cli.ps1 : chargement, journal, configuration, actions Plan, InstallStep et Report, codes de sortie, aucune clé.
# La CLI est lancée dans un PowerShell enfant sur une copie de l'outil (TestDrive), ProgramData redirigé dans TestDrive.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Variables partagées entre blocs Pester, non vues par l''analyse.')]
param()

BeforeAll {
    $root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $cli = Join-Path $root 'app\OffPatch-Cli.ps1'
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

    function Get-ToolCopy {
        $copy = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Force -Path $copy | Out-Null
        Copy-Item -Path (Join-Path $root 'app') -Destination $copy -Recurse
        Copy-Item -Path (Join-Path $root 'config') -Destination $copy -Recurse
        Copy-Item -Path (Join-Path $root 'offpatch.root') -Destination $copy
        $copy
    }

    function Invoke-Cli([string]$Tool, [string[]]$Arguments) {
        $info = New-Object System.Diagnostics.ProcessStartInfo
        $info.FileName = $powershell
        $info.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + (Join-Path $Tool 'app\OffPatch-Cli.ps1') + '" ' + ($Arguments -join ' ')
        $info.UseShellExecute = $false
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.CreateNoWindow = $true
        # Journaux de session : ProgramData avec élévation, LOCALAPPDATA sans (Get-OpPath) ; les deux dans la copie.
        $info.EnvironmentVariables['ProgramData'] = Join-Path $Tool 'ProgramData'
        $info.EnvironmentVariables['LOCALAPPDATA'] = Join-Path $Tool 'ProgramData'
        $p = [System.Diagnostics.Process]::Start($info)
        $out = $p.StandardOutput.ReadToEndAsync()
        $err = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit(120000)) { $p.Kill(); throw 'CLI bloquée' }
        [pscustomobject]@{ ExitCode = $p.ExitCode; Output = $out.Result + $err.Result }
    }
}

Describe 'OffPatch-Cli.ps1' {
    It 'n''a aucun paramètre de clé de produit, de profil ou de retrait' {
        $parameters = (Get-Command -Name $cli).Parameters.Keys
        @($parameters | Where-Object { $_ -match '(?i)key|cle\b|^pid|pidkey|profil|remove|retrait|edition' }).Count | Should -Be 0
    }

    # Plan et Report sont en lecture seule sur le PC (relevé, détection) ; le rapport s'écrit dans la copie de l'outil.
    It 'Plan ouvre le journal de session et affiche contrôles et plan, dépôt vide (code 0)' {
        $tool = Get-ToolCopy
        $r = Invoke-Cli -Tool $tool -Arguments @('-Action', 'Plan')
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $r.Output | Should -Match 'Contr.les pr.alables'
        $r.Output | Should -Match 'MissingFromDepot'
        @(Get-ChildItem -Path (Join-Path $tool 'ProgramData\OffPatch\logs') -Filter 'session_*.log').Count | Should -Be 1
    }

    It 'InstallStep sort en erreur (code 1) sans -StepId ou sur une étape absente du plan' {
        $tool = Get-ToolCopy
        $r = Invoke-Cli -Tool $tool -Arguments @('-Action', 'InstallStep')
        $r.ExitCode | Should -Be 1
        $r.Output | Should -Match 'StepId est obligatoire'
        (Invoke-Cli -Tool $tool -Arguments @('-Action', 'InstallStep', '-StepId', 'inexistante')).ExitCode | Should -Be 1
    }

    It 'Report écrit le rapport dans rapports\ et sa copie dans ProgramData (code 0)' {
        $tool = Get-ToolCopy
        $r = Invoke-Cli -Tool $tool -Arguments @('-Action', 'Report')
        $r.ExitCode | Should -Be 0 -Because $r.Output
        @(Get-ChildItem -Path (Join-Path $tool 'rapports') -Filter '*.html').Count | Should -Be 1
        @(Get-ChildItem -Path (Join-Path $tool 'ProgramData\OffPatch\logs') -Filter '*.html').Count | Should -Be 1
    }

    # Contrôles préalables bloquants selon la machine : élévation (un terminal de développement souvent non élevé) et
    # système pris en charge (les runners de la CI sont des Windows Server, hors périmètre). Refus attendu dans ces cas.
    It 'Auto -Resume sans étape à faire (dépôt vide) termine par le rapport (code 0), ou refuse sur un contrôle bloquant (code 1)' {
        $tool = Get-ToolCopy
        $r = Invoke-Cli -Tool $tool -Arguments @('-Action', 'Auto', '-Resume')
        $principal = New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())
        $elevated = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        $server = (Get-CimInstance -ClassName Win32_OperatingSystem).ProductType -ne 1
        if (-not $elevated -or $server) {
            $r.ExitCode | Should -Be 1 -Because $r.Output
            if (-not $elevated) { $r.Output | Should -Match 'Droits administrateur' } else { $r.Output | Should -Match 'Hors p.rim.tre : Windows Server' }
            @(Get-ChildItem -Path (Join-Path $tool 'rapports') -Filter '*.html' -ErrorAction SilentlyContinue).Count | Should -Be 0
            return
        }
        $r.ExitCode | Should -Be 0 -Because $r.Output
        $r.Output | Should -Match 'Session automatique : Completed'
        @(Get-ChildItem -Path (Join-Path $tool 'rapports') -Filter '*.html').Count | Should -Be 1
    }

    # DepotUpdate interroge le catalogue puis télécharge : testé sans réseau dans DepotPlan.Tests.ps1 et
    # DepotUpdate.Tests.ps1, et en ligne par le contrat. Ici, configuration invalide : arrêt avant tout accès réseau.
    It 'ouvre le journal du dépôt pour DepotUpdate, puis s''arrête sur une configuration invalide (code 1)' {
        $tool = Get-ToolCopy
        $settingsPath = Join-Path $tool 'config\settings.json'
        $text = [IO.File]::ReadAllText($settingsPath) -replace '"maxAutoReboots": 5', '"maxAutoReboots": 0'
        [IO.File]::WriteAllText($settingsPath, $text, (New-Object System.Text.UTF8Encoding $false))
        $r = Invoke-Cli -Tool $tool -Arguments @('-Action', 'DepotUpdate')
        $r.ExitCode | Should -Be 1
        Test-Path -Path (Join-Path $tool 'depot') | Should -BeFalse
        $log = @(Get-ChildItem -Path (Join-Path $tool 'logs') -Filter 'depot_*.log')
        $log.Count | Should -Be 1
        Get-Content -Path $log[0].FullName -Raw -Encoding UTF8 | Should -Match '\[INFO\] OffPatch, opération Depot'
    }

    It 'sort en erreur (code 1) sur une configuration invalide, anomalies au journal' {
        $tool = Get-ToolCopy
        $settingsPath = Join-Path $tool 'config\settings.json'
        $text = [IO.File]::ReadAllText($settingsPath) -replace '"maxAutoReboots": 5', '"maxAutoReboots": 0'
        [IO.File]::WriteAllText($settingsPath, $text, (New-Object System.Text.UTF8Encoding $false))
        $r = Invoke-Cli -Tool $tool -Arguments @('-Action', 'Plan')
        $r.ExitCode | Should -Be 1
        $r.Output | Should -Match 'maxAutoReboots'
        $log = @(Get-ChildItem -Path (Join-Path $tool 'ProgramData\OffPatch\logs') -Filter 'session_*.log')
        Get-Content -Path $log[0].FullName -Raw -Encoding UTF8 | Should -Match '\[ERROR\] Configuration invalide'
    }

    It 'refuse une action inconnue' {
        $tool = Get-ToolCopy
        (Invoke-Cli -Tool $tool -Arguments @('-Action', 'InstallOffice')).ExitCode | Should -Not -Be 0
    }

    It 'Support : -Destination obligatoire, refus du lecteur de l''outil (code 1), rien d''écrit' {
        $tool = Get-ToolCopy
        $r = Invoke-Cli -Tool $tool -Arguments @('-Action', 'Support')
        $r.ExitCode | Should -Be 1
        $r.Output | Should -Match '-Destination obligatoire'
        $r = Invoke-Cli -Tool $tool -Arguments @('-Action', 'Support', '-Destination', (Join-Path $tool 'cle'))
        $r.ExitCode | Should -Be 1 -Because $r.Output
        $r.Output | Should -Match 'Refus : Le support doit .tre un autre lecteur'
        Join-Path $tool 'cle' | Should -Not -Exist
    }
}
