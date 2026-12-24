# Droits de ProgramData\OffPatch (cahier des charges 11, R-20) : jugement du dossier sur des droits simulés, et, avec
# élévation seulement (runners de la CI), création et mise de côté réelles dans TestDrive.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Variables partagées entre blocs Pester, non vues par l''analyse.')]
param()

BeforeDiscovery {
    $elevated = (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

BeforeAll {
    Set-StrictMode -Version Latest
    $root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    foreach ($name in 'Get-OpPath', 'Protect-OpClientFolder') { . (Join-Path $root "app\module\OffPatch\Private\$name.ps1") }
    $safe = 'O:BAG:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)'
    function Get-TestFolder {
        $p = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path $p | Out-Null
        Set-Content -LiteralPath (Join-Path $p 'resume.ps1') -Value 'ancien' -Encoding ASCII
        $p
    }
}

Describe 'Protect-OpClientFolder : jugement du dossier existant' {
    # -WhatIf : le dossier n'est pas touché ; ShouldProcess n'est atteint que si le dossier n'est pas de confiance.
    It '<Cas> : de confiance = <Trusted>' -TestCases @(
        @{ Cas = 'droits posés par OffPatch'; Trusted = $true; Sddl = 'O:BAG:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)' }
        @{ Cas = 'propriétaire Système'; Trusted = $true; Sddl = 'O:SYG:SYD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)' }
        @{ Cas = 'propriétaire ordinaire'; Trusted = $false; Sddl = 'O:S-1-5-21-1-2-3-1001G:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)' }
        @{ Cas = 'droits hérités de ProgramData'; Trusted = $false; Sddl = 'O:BAG:BAD:(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)' }
        @{ Cas = 'écriture aux Utilisateurs'; Trusted = $false; Sddl = 'O:BAG:BAD:P(A;OICI;FA;;;BA)(A;OICI;0x1301bf;;;BU)' }
        @{ Cas = 'création de fichiers aux Utilisateurs'; Trusted = $false; Sddl = 'O:BAG:BAD:P(A;OICI;FA;;;BA)(A;CI;DCLCRPCR;;;BU)' }
        @{ Cas = 'contrôle total au créateur'; Trusted = $false; Sddl = 'O:BAG:BAD:P(A;OICI;FA;;;BA)(A;OICIIO;GA;;;CO)' }
        @{ Cas = 'changement des droits par un compte'; Trusted = $false; Sddl = 'O:BAG:BAD:P(A;OICI;FA;;;BA)(A;;WD;;;S-1-5-21-1-2-3-1001)' }
    ) {
        param($Trusted, $Sddl)
        $p = Get-TestFolder
        $acl = New-Object System.Security.AccessControl.DirectorySecurity
        $acl.SetSecurityDescriptorSddlForm($Sddl)
        Mock Get-Acl { $acl }
        $log = Join-Path $TestDrive 'whatif.txt'
        Start-Transcript -Path $log -Force | Out-Null
        try { Protect-OpClientFolder -Path $p -WhatIf } finally { Stop-Transcript | Out-Null }
        # Une ligne WhatIf nomme le dossier quand il serait remplacé.
        [bool](Select-String -LiteralPath $log -SimpleMatch (Split-Path -Leaf $p) -Quiet) | Should -Be (-not $Trusted)
        Join-Path $p 'resume.ps1' | Should -Exist
    }

    It 'refuse un lien vers un autre dossier, même si la cible a de bons droits' {
        $target = Get-TestFolder
        $link = Join-Path $TestDrive 'lien'
        New-Item -ItemType Junction -Path $link -Value $target | Out-Null
        $acl = New-Object System.Security.AccessControl.DirectorySecurity
        $acl.SetSecurityDescriptorSddlForm($safe)
        Mock Get-Acl { $acl }
        try {
            $elevatedNow = (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
            if (-not $elevatedNow) { { Protect-OpClientFolder -Path $link } | Should -Throw }
            else { Protect-OpClientFolder -Path $link | Should -BeLike "$link.ancien_*" }
            Join-Path $target 'resume.ps1' | Should -Exist
        } finally {
            foreach ($l in @(Get-ChildItem -LiteralPath $TestDrive -Force | Where-Object { $_.Name -like 'lien*' -and ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })) { [IO.Directory]::Delete($l.FullName) }
        }
    }
}

Describe 'Protect-OpClientFolder : création réelle' -Skip:(-not $elevated) {
    It 'crée le dossier avec les droits attendus, puis le laisse en place au second appel' {
        $p = Join-Path $TestDrive 'neuf'
        Protect-OpClientFolder -Path $p | Should -BeNullOrEmpty
        $acl = Get-Acl -LiteralPath $p
        $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value | Should -Be 'S-1-5-32-544'
        $acl.AreAccessRulesProtected | Should -BeTrue
        Set-Content -LiteralPath (Join-Path $p 'state.json') -Value '{}' -Encoding ASCII
        Protect-OpClientFolder -Path $p | Should -BeNullOrEmpty
        Join-Path $p 'state.json' | Should -Exist
    }

    It 'met de côté un dossier préparé par un autre et repart d''un dossier vide' {
        $p = Get-TestFolder
        $aside = Protect-OpClientFolder -Path $p
        Join-Path $aside 'resume.ps1' | Should -Exist
        @(Get-ChildItem -LiteralPath $p -Force).Count | Should -Be 0
    }
}
