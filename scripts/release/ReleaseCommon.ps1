# Utilidades compartidas por los scripts de publicacion de scAccessControl.

function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)][string[]]$Arguments
    )
    $output = & git -C $RepoRoot @Arguments 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Arguments -join ' ') fallo con codigo $LASTEXITCODE."
    }
    return @($output)
}

function Test-GitRevision {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [Parameter(Mandatory = $true)][string]$Revision
    )
    & git -C $RepoRoot rev-parse --verify --quiet "$Revision^{commit}" *> $null
    return ($LASTEXITCODE -eq 0)
}

function Get-GitHubRepository {
    param([Parameter(Mandatory = $true)][string]$RepoRoot)
    try {
        $url = (& git -C $RepoRoot remote get-url origin 2>$null | Select-Object -First 1)
        $url = "$url".Trim()
        if ($url -match 'github\.com[:/]([^/]+)/([^/]+?)(?:\.git)?$') {
            return "$($Matches[1])/$($Matches[2])"
        }
    } catch {
    }
    return $null
}

function Get-LatestReleaseTag {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [string]$Repository = '',
        [string]$ExcludeTag = '',
        [string]$MergedRef = 'HEAD'
    )

    # Primero se consultan las Releases de GitHub. Si gh no esta disponible,
    # no hay sesion o falla la red, se usan los tags locales v*.
    $gh = Get-Command gh -ErrorAction SilentlyContinue
    if ($gh -and -not [string]::IsNullOrWhiteSpace($Repository)) {
        $tags = & $gh.Source release list --repo $Repository --limit 50 --json tagName --jq '.[].tagName' 2>$null
        if ($LASTEXITCODE -eq 0) {
            foreach ($tag in $tags) {
                $name = "$tag".Trim()
                if ($name -and $name -ne $ExcludeTag) { return $name }
            }
            return $null
        }
    }

    $localTags = @(& git -C $RepoRoot tag --merged $MergedRef --list 'v*' --sort=-version:refname 2>$null)
    foreach ($tag in $localTags) {
        $name = "$tag".Trim()
        if ($name -and $name -ne $ExcludeTag) { return $name }
    }
    return $null
}

function Get-NextVersion {
    param([string]$LatestTag = '')

    if ([string]::IsNullOrWhiteSpace($LatestTag)) {
        return '1.0.0'
    }

    if ($LatestTag -match '^v(\d+)\.(\d+)\.(\d+)$') {
        return ("{0}.{1}.{2}" -f [int]$Matches[1], [int]$Matches[2], ([int]$Matches[3] + 1))
    }

    throw "El ultimo release '$LatestTag' no sigue el formato vX.Y.Z. Indica la version con -Version."
}
