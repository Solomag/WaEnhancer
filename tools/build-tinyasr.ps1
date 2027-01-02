<#
  Builds the TinyASR (github.com/dkaraush/tinyasr, Apache-2.0) static libraries
  that the app's native code links against, for the Android ABIs we support.

  TinyASR is a zero-dependency Rust staticlib, so no C/NDK linker is needed here:
  `cargo build --target <abi>` emits libtinyasr.a directly. The app's own CMake
  (NDK clang) links those .a into the JNI library at APK build time.

  armeabi-v7a is intentionally NOT built: TinyASR's ARM SIMD path uses aarch64-only
  NEON inline assembly that does not assemble for 32-bit ARM. Local transcription is
  therefore available on arm64-v8a and x86_64 only (every current device is arm64).

  Requirements:
    - Rust >= 1.85 (edition 2024). Install the targets once:
        rustup target add aarch64-linux-android x86_64-linux-android
    - git, to obtain the pinned TinyASR source. By default the checkout lives
      next to the fork at ..\..\tinyasr (i.e. E:\Claude\WaEnhancerX\tinyasr); it
      is cloned there if absent. Override the location with -TinyasrSrc.

  The exact upstream revision built is read from tools\tinyasr.ref, so the native
  libs are reproducible rather than whatever the local checkout happened to be on.
  tools\update-tinyasr.ps1 moves that pin to a newer TinyASR.

  Usage (from anywhere):
    pwsh fork\tools\build-tinyasr.ps1
    pwsh fork\tools\build-tinyasr.ps1 -TinyasrSrc E:\path\to\tinyasr
    pwsh fork\tools\build-tinyasr.ps1 -Ref <sha>   # override the pin (rare)
#>
param(
    [string]$TinyasrSrc = (Join-Path $PSScriptRoot "..\..\tinyasr"),
    [string]$Ref = ""
)
$ErrorActionPreference = "Stop"

$repo = "https://github.com/dkaraush/tinyasr"
$dst = Join-Path $PSScriptRoot "..\app\src\main\cpp\tinyasr"
$abis = @{
    "aarch64-linux-android" = "arm64-v8a"
    "x86_64-linux-android"  = "x86_64"
}

# Resolve the pinned revision unless the caller overrode it.
if (-not $Ref) {
    $refFile = Join-Path $PSScriptRoot "tinyasr.ref"
    if (-not (Test-Path $refFile)) { throw "Pin file not found: $refFile" }
    $Ref = (Get-Content $refFile | Where-Object { $_ -notmatch '^\s*#' -and $_.Trim() -ne "" } | Select-Object -First 1)
    if ($Ref) { $Ref = $Ref.Trim() }
    if (-not $Ref) { throw "No revision in $refFile" }
}

# Clone the source if it is not there yet.
if (-not (Test-Path (Join-Path $TinyasrSrc "Cargo.toml"))) {
    Write-Host "==> cloning $repo into $TinyasrSrc"
    git clone $repo $TinyasrSrc
    if ($LASTEXITCODE -ne 0) { throw "git clone failed" }
}

# Check out the pin only when the checkout is not already on it, so a dirty local
# working tree is left untouched on the common no-op path. A non-git source (no
# .git) is built as-is with a warning, since the pin cannot be enforced there.
if (Test-Path (Join-Path $TinyasrSrc ".git")) {
    $head = (git -C $TinyasrSrc rev-parse HEAD).Trim()
    if ($head -ne $Ref) {
        Write-Host "==> checking out TinyASR $Ref (was $head)"
        git -C $TinyasrSrc fetch --quiet origin
        if ($LASTEXITCODE -ne 0) { throw "git fetch failed" }
        git -C $TinyasrSrc checkout --quiet $Ref
        if ($LASTEXITCODE -ne 0) { throw "git checkout $Ref failed (local changes? commit or stash them in $TinyasrSrc)" }
    } else {
        Write-Host "==> TinyASR already at $Ref"
    }
} else {
    Write-Warning "TinyASR at $TinyasrSrc is not a git checkout; building it as-is, pin $Ref not enforced"
}

Push-Location $TinyasrSrc
try {
    foreach ($target in $abis.Keys) {
        Write-Host "==> cargo build $target"
        cargo build --release --features c-api --target $target
        if ($LASTEXITCODE -ne 0) { throw "cargo build failed for $target" }
        $abiDir = Join-Path $dst ("lib\" + $abis[$target])
        New-Item -ItemType Directory -Force $abiDir | Out-Null
        Copy-Item (Join-Path $TinyasrSrc "target\$target\release\libtinyasr.a") $abiDir -Force
    }
    # Keep the C API headers in sync with the built libs.
    Copy-Item (Join-Path $TinyasrSrc "include\tinyasr.h") (Join-Path $dst "include") -Force
    Copy-Item (Join-Path $TinyasrSrc "include\tinylid.h") (Join-Path $dst "include") -Force
    Write-Host "Done. Libraries placed under $dst\lib\<abi>\libtinyasr.a"
}
finally {
    Pop-Location
}
