<#
  Updates the bundled TinyASR (github.com/dkaraush/tinyasr) to a newer upstream
  revision: moves the pin in tinyasr.ref, rebuilds the static libs for our ABIs,
  syncs the C headers, and sets TinyAsrCatalog.ENGINE_VERSION to the library
  version the new headers declare (so the runtime model-update check never pulls
  a model that needs a newer engine than this build ships).

  It only changes files in the repo. It does NOT build the APK, run tests, or
  commit. After it runs: review the diff, rebuild the APK, test a voice note on a
  device, then commit. If upstream bumped the library version, models for the new
  format download on next use; older on-disk models keep working.

  Usage (from anywhere):
    pwsh fork\tools\update-tinyasr.ps1                 # to upstream main HEAD
    pwsh fork\tools\update-tinyasr.ps1 -Ref <sha|tag>  # to a specific revision
    pwsh fork\tools\update-tinyasr.ps1 -TinyasrSrc E:\path\to\tinyasr
#>
param(
    [string]$TinyasrSrc = (Join-Path $PSScriptRoot "..\..\tinyasr"),
    [string]$Ref = ""
)
$ErrorActionPreference = "Stop"

$repo    = "https://github.com/dkaraush/tinyasr"
$refFile = Join-Path $PSScriptRoot "tinyasr.ref"
$headerH = Join-Path $PSScriptRoot "..\app\src\main\cpp\tinyasr\include\tinyasr.h"
$catalog = Join-Path $PSScriptRoot "..\app\src\main\java\com\wmods\wppenhacer\xposed\features\others\TinyAsrCatalog.kt"

# Make sure there is a checkout to read from, and that it knows the remote.
if (-not (Test-Path (Join-Path $TinyasrSrc ".git"))) {
    Write-Host "==> cloning $repo into $TinyasrSrc"
    git clone $repo $TinyasrSrc
    if ($LASTEXITCODE -ne 0) { throw "git clone failed" }
}
git -C $TinyasrSrc fetch --quiet origin
if ($LASTEXITCODE -ne 0) { throw "git fetch failed" }

# Resolve the target revision (default: upstream main HEAD) to a full commit SHA.
if (-not $Ref) { $Ref = "origin/main" }
$sha = (git -C $TinyasrSrc rev-parse --verify "$Ref^{commit}").Trim()
if (-not $sha) { throw "cannot resolve revision '$Ref'" }

$old = ""
if (Test-Path $refFile) {
    $old = (Get-Content $refFile | Where-Object { $_ -notmatch '^\s*#' -and $_.Trim() -ne "" } | Select-Object -First 1)
    if ($old) { $old = $old.Trim() }
}
if ($sha -eq $old) {
    Write-Host "Already pinned to $sha. Nothing to do."
    return
}

git -C $TinyasrSrc checkout --quiet $sha
if ($LASTEXITCODE -ne 0) { throw "git checkout $sha failed (local changes in $TinyasrSrc?)" }

$verMatch = Select-String -Path (Join-Path $TinyasrSrc "Cargo.toml") -Pattern '^version\s*=\s*"([^"]+)"'
if (-not $verMatch) { throw "could not read version from Cargo.toml" }
$version = $verMatch.Matches[0].Groups[1].Value

# Rebuild the static libs and sync the headers from this revision.
& (Join-Path $PSScriptRoot "build-tinyasr.ps1") -TinyasrSrc $TinyasrSrc -Ref $sha

# The library (API + model-format) version the freshly synced headers declare.
$libMatch = Select-String -Path $headerH -Pattern 'the model files it reads\):\s*(\d+)'
if (-not $libMatch) { throw "could not read library version from $headerH" }
$libVer = [int]$libMatch.Matches[0].Groups[1].Value

# Point ENGINE_VERSION at it (preserving the file's existing encoding/endings).
$catText = Get-Content $catalog -Raw
$catNew  = [regex]::Replace($catText, 'const val ENGINE_VERSION\s*=\s*\d+', "const val ENGINE_VERSION = $libVer")
if ($catNew -ne $catText) {
    [System.IO.File]::WriteAllText($catalog, $catNew)
    Write-Host "==> ENGINE_VERSION set to $libVer"
}

# Move the pin last, once everything above succeeded.
$pin = @(
    "# Pinned TinyASR revision (github.com/dkaraush/tinyasr), read by build-tinyasr.ps1.",
    "# Bump it with tools\update-tinyasr.ps1; that rebuilds the libs and syncs the headers.",
    "# version $version",
    $sha
) -join "`n"
[System.IO.File]::WriteAllText($refFile, $pin + "`n")

Write-Host ""
Write-Host "TinyASR updated:"
Write-Host ("  revision : {0} -> {1}" -f ($(if ($old) { $old } else { "(none)" })), $sha)
Write-Host "  version  : $version"
Write-Host "  library  : $libVer (TinyAsrCatalog.ENGINE_VERSION)"
Write-Host ""
Write-Host "Next: rebuild the APK, test a voice note on a device, then commit the diff."
