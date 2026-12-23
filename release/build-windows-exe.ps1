#Requires -Version 5.1
<#
.SYNOPSIS
    Builds the Flutter client for Windows and packages it as an installer .exe in publish\out.

.DESCRIPTION
    Flutter cannot cross-compile Windows apps, so this script must run on Windows (x64).

    Steps:
      1. flutter build windows --release (with client\secrets-prod.json)
      2. Copies the Visual C++ runtime DLLs next to TimeSquirrel.exe, so the app also starts
         on machines without the VC++ Redistributable.
      3. Compiles release\windows-installer.iss with Inno Setup into
         publish\out\timesquirrel-<version>-windows-x64-setup.exe
      4. Writes <exe>.buildinfo next to it (version, commit, checksum), which publish-github.sh checks.

    Requirements:
      - Flutter, plus Visual Studio with the "Desktop development with C++" workload
        (check with: flutter doctor)
      - Inno Setup 6 (https://jrsoftware.org/isinfo.php, or: winget install JRSoftware.InnoSetup)
      - git (records the commit the installer was built from)
      - client\secrets-prod.json

.PARAMETER SkipClean
    Skip "flutter clean" for a faster rebuild.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File release\build-windows-exe.ps1
#>
param(
    [switch]$SkipClean
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Ensure script executes from repository root, regardless of where it is called from
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $RepoRoot

$ClientDir   = Join-Path $RepoRoot 'client'
$SecretsFile = 'secrets-prod.json'
$Pubspec     = Join-Path $ClientDir 'pubspec.yaml'
$ReleaseDir  = Join-Path $ClientDir 'build\windows\x64\runner\Release'
$IconFile    = Join-Path $ClientDir 'windows\runner\resources\app_icon.ico'
$IssFile     = Join-Path $RepoRoot 'release\windows-installer.iss'
$OutputDir   = Join-Path $RepoRoot 'publish\out'
$ExeName     = 'TimeSquirrel.exe'

function Fail([string]$Message) {
    Write-Host "Error: $Message" -ForegroundColor Red
    exit 1
}

# Runs a native command and stops the script if it fails.
function Invoke-Checked([string]$File, [string[]]$Arguments) {
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) { Fail "'$File $($Arguments -join ' ')' failed with exit code $LASTEXITCODE." }
}

function Find-InnoSetup {
    $cmd = Get-Command 'ISCC.exe' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidates = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
        (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe')
    )
    foreach ($path in $candidates) {
        if ($path -and (Test-Path $path)) { return $path }
    }
    return $null
}

# Finds the x64 VC++ runtime DLLs shipped with the Visual Studio installation used for the build.
function Find-VcRuntimeDir {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path $vswhere)) { return $null }
    $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vsPath) { return $null }
    $redistRoot = Join-Path $vsPath 'VC\Redist\MSVC'
    if (-not (Test-Path $redistRoot)) { return $null }
    $crtDir = Get-ChildItem $redistRoot -Directory |
        Where-Object { $_.Name -match '^\d' } |
        Sort-Object { [version]($_.Name -replace '[^\d.].*$', '') } -Descending |
        ForEach-Object { Get-ChildItem (Join-Path $_.FullName 'x64') -Directory -Filter 'Microsoft.VC*.CRT' -ErrorAction SilentlyContinue } |
        Select-Object -First 1
    if ($crtDir) { return $crtDir.FullName }
    return $null
}

# --- Checks ------------------------------------------------------------------

if (-not (Get-Command 'flutter' -ErrorAction SilentlyContinue)) { Fail 'flutter not found in PATH.' }
if (-not (Test-Path (Join-Path $ClientDir $SecretsFile))) { Fail "client\$SecretsFile not found." }

$Iscc = Find-InnoSetup
if (-not $Iscc) { Fail 'Inno Setup 6 (ISCC.exe) not found. Install it with: winget install JRSoftware.InnoSetup' }

$versionLine = Select-String -Path $Pubspec -Pattern '^version:\s*(\S+)' | Select-Object -First 1
if (-not $versionLine) { Fail "could not read version from $Pubspec." }
$Version = $versionLine.Matches[0].Groups[1].Value

# "1.2.3+4" -> "1.2.3.4" for the numeric Windows file version
$parts = [regex]::Match($Version, '^(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?')
if (-not $parts.Success) { Fail "version '$Version' is not in the form x.y.z[+build]." }
$build = if ($parts.Groups[4].Success) { $parts.Groups[4].Value } else { '0' }
$NumericVersion = "$($parts.Groups[1].Value).$($parts.Groups[2].Value).$($parts.Groups[3].Value).$build"

$SafeVersion = $Version -replace '\+', '_'
$OutputName  = "timesquirrel-$SafeVersion-windows-x64-setup"   # artifact_path windows in release/common.sh

# Record the source before building (a build can change files like pubspec.lock)
if (-not (Get-Command 'git' -ErrorAction SilentlyContinue)) { Fail 'git not found in PATH (needed to record the commit of the build).' }
$BuildCommit = (& git rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0) { Fail 'git rev-parse HEAD failed.' }
$changes = @(& git status --porcelain --untracked-files=all -- client | Where-Object { $_ -notmatch '\.DS_Store$' })
$BuildDirty = if ($changes.Count -gt 0) { 'true' } else { 'false' }
if ($BuildDirty -eq 'true') {
    Write-Host 'Warning: client\ has uncommitted changes. This build cannot be part of a release.' -ForegroundColor Yellow
}

Write-Host '=========================================='
Write-Host 'Building Windows installer'
Write-Host "Version  : $Version"
Write-Host '=========================================='

# --- Flutter build -----------------------------------------------------------

Push-Location $ClientDir
try {
    if (-not $SkipClean) {
        Write-Host '--> Cleaning...'
        Invoke-Checked 'flutter' @('clean')
    }

    Write-Host '--> Fetching dependencies...'
    Invoke-Checked 'flutter' @('pub', 'get')

    Write-Host '--> Building Windows app...'
    Invoke-Checked 'flutter' @('build', 'windows', '--release', "--dart-define-from-file=$SecretsFile")
}
finally {
    Pop-Location
}

if (-not (Test-Path (Join-Path $ReleaseDir $ExeName))) {
    Fail "build finished but $ReleaseDir\$ExeName was not found."
}

# --- VC++ runtime ------------------------------------------------------------

Write-Host '--> Bundling Visual C++ runtime...'
$crtDir = Find-VcRuntimeDir
if (-not $crtDir) {
    Fail 'Visual C++ runtime DLLs not found. Install Visual Studio with the "Desktop development with C++" workload.'
}
foreach ($dll in @('msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll')) {
    $src = Join-Path $crtDir $dll
    if (-not (Test-Path $src)) { Fail "$dll not found in $crtDir." }
    Copy-Item $src -Destination $ReleaseDir -Force
}

# --- Installer ---------------------------------------------------------------

Write-Host '--> Building installer...'
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
Invoke-Checked $Iscc @(
    '/Q',
    "/DAppVersion=$Version",
    "/DNumericVersion=$NumericVersion",
    "/DSourceDir=$ReleaseDir",
    "/DIconFile=$IconFile",
    "/DOutputDir=$OutputDir",
    "/DOutputName=$OutputName",
    $IssFile
)

$OutputFile = Join-Path $OutputDir "$OutputName.exe"
if (-not (Test-Path $OutputFile)) { Fail "Inno Setup finished but $OutputFile was not found." }

# Same format as write_build_info in release/common.sh: UTF-8 without BOM and LF line endings,
# because it is read by the bash scripts on macOS
$sha256 = (Get-FileHash -Algorithm SHA256 $OutputFile).Hash.ToLower()
$built  = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
$info = @(
    "file=$OutputName.exe",
    "version=$Version",
    "commit=$BuildCommit",
    "dirty=$BuildDirty",
    "sha256=$sha256",
    "built=$built",
    "host=$env:COMPUTERNAME"
) -join "`n"
[IO.File]::WriteAllText("$OutputFile.buildinfo", "$info`n", (New-Object System.Text.UTF8Encoding $false))

Write-Host '=========================================='
Write-Host 'Windows installer ready:'
Write-Host "  $OutputFile"
Write-Host '=========================================='
