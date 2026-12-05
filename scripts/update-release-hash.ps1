param(
    [string]$ScriptPath = (Join-Path $PSScriptRoot '..' 'NDT.ps1'),
    [string]$ReadmePath = (Join-Path $PSScriptRoot '..' 'README.md')
)

$resolvedScript = (Resolve-Path -Path $ScriptPath).Path
$resolvedReadme = (Resolve-Path -Path $ReadmePath).Path
$hash = (Get-FileHash -Path $resolvedScript -Algorithm SHA256).Hash.ToLowerInvariant()
$readme = Get-Content -Path $resolvedReadme -Raw
$pattern = 'Official SHA-256 Hash:\s*`([a-f0-9]{64})`'
if ($readme -notmatch $pattern) {
    $pattern = '`([a-f0-9]{64})`'
}
if ($readme -notmatch $pattern) {
    throw 'Could not find a SHA-256 hash line in README.md.'
}
$updated = [regex]::Replace($readme, $pattern, { param($m) $m.Value.Replace($m.Groups[1].Value, $hash) }, 1)
Set-Content -Path $resolvedReadme -Value $updated -NoNewline -Encoding utf8
Write-Host "Updated README.md with SHA-256: $hash"
