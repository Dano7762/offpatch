function Protect-OpClientFolder {
    <#
    .SYNOPSIS
        Garantit que ProgramData\OffPatch n'est modifiable que par les administrateurs et le système.

    .DESCRIPTION
        Cahier des charges 11 (R-20). Ce dossier porte resume.ps1 et state.json, relus avec les privilèges les plus
        élevés après un redémarrage. Or tout utilisateur peut créer un dossier dans ProgramData et en rester
        propriétaire : un dossier créé d'avance permettrait de remplacer resume.ps1.
        Le dossier est de confiance s'il n'est pas un lien, si son propriétaire est Administrateurs ou Système, si ses
        droits ne sont pas hérités et si personne d'autre n'a plus que la lecture. Sinon il est renommé
        (OffPatch.ancien_<horodatage>, rien n'est supprimé) et un dossier neuf est créé directement avec les bons
        droits : corriger le dossier en place laisserait ses fichiers et ses accès déjà ouverts à leur auteur.
        Suppose un processus élevé. Lève une erreur si le dossier ne peut pas être rendu sûr. Renvoie le chemin du
        dossier mis de côté, ou rien.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param(
        [string]$Path
    )

    if (-not $Path) { $Path = Get-OpPath -Name ProgramData }
    $trustedSids = 'S-1-5-18', 'S-1-5-32-544'
    $sidType = [System.Security.Principal.SecurityIdentifier]
    $readOnly = [int]([System.Security.AccessControl.FileSystemRights]'ReadAndExecute, Synchronize')

    function Test-Trusted {
        $folder = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if (-not $folder.PSIsContainer -or ($folder.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { return $false }
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        if ($trustedSids -notcontains $acl.GetOwner($sidType).Value -or -not $acl.AreAccessRulesProtected) { return $false }
        foreach ($rule in $acl.GetAccessRules($true, $true, $sidType)) {
            if ([string]$rule.AccessControlType -ne 'Allow' -or $trustedSids -contains $rule.IdentityReference.Value) { continue }
            if ([int]$rule.FileSystemRights -band (-bnot $readOnly)) { return $false }
        }
        $true
    }

    # Get-Item -Force voit aussi un lien dont la cible a disparu, que Test-Path déclare absent.
    $exists = $null -ne (Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue)
    if ($exists -and (Test-Trusted)) { return }
    if (-not $PSCmdlet.ShouldProcess($Path, 'Création du dossier avec des droits réservés aux administrateurs')) { return }

    $aside = $null
    if ($exists) {
        $aside = '{0}.ancien_{1:yyyyMMddHHmmssfff}' -f $Path, (Get-Date)
        try { [System.IO.Directory]::Move($Path, $aside) }
        catch { throw "Le dossier $Path n'a pas des droits sûrs et n'a pas pu être mis de côté : $($_.Exception.Message) Fermer les programmes qui l'utilisent, puis relancer OffPatch." }
    }
    # Propriétaire Administrateurs, héritage coupé ; Système et Administrateurs : contrôle total ; Utilisateurs : lecture.
    $security = New-Object System.Security.AccessControl.DirectorySecurity
    $security.SetSecurityDescriptorSddlForm('O:BAG:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)')
    [void][System.IO.Directory]::CreateDirectory($Path, $security)
    # CreateDirectory ne dit rien si un autre programme a recréé le dossier entre-temps : contrôle du résultat.
    if (-not (Test-Trusted)) { throw "Le dossier $Path n'a pas pu être créé avec des droits sûrs : opération arrêtée." }
    $aside
}
