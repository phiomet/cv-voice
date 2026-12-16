# Baut das Plugin, signiert die DLL mit dem Certum-Zertifikat (SimplySign Desktop muss angemeldet sein)
# und packt die .ts3_plugin nach dist/. Mit -Publish entsteht daraus ein GitHub-Release v<Version>.
# Builds the plugin, signs the DLL with the Certum certificate (SimplySign Desktop must be logged in)
# and packs the .ts3_plugin into dist/. With -Publish it also creates the GitHub release v<version>.
param(
    [string]$Thumbprint = $env:CV_VOICE_CERT_SHA1,
    [switch]$Publish
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$build = Join-Path $root 'build-release'
$dist = Join-Path $root 'dist'

if (-not $Thumbprint) {
    throw 'Zertifikat fehlt / certificate missing: -Thumbprint <SHA1> or CV_VOICE_CERT_SHA1'
}

$version = (Select-String -Path (Join-Path $root 'plugin/CMakeLists.txt') -Pattern 'VERSION (\d+\.\d+\.\d+)').Matches[0].Groups[1].Value
$tag = "v$version"

if ($Publish) {
    git -C $root fetch origin --tags --quiet
    if (git -C $root status --porcelain) { throw 'Nicht committete Änderungen / uncommitted changes' }
    if ((git -C $root rev-parse HEAD) -ne (git -C $root rev-parse origin/main)) { throw 'HEAD ist nicht origin/main / HEAD is not the pushed main' }
    if (git -C $root tag --list $tag) { throw "Tag $tag existiert / exists: Version in plugin/CMakeLists.txt anheben / bump the version" }
}

cmake -S (Join-Path $root 'plugin') -B $build -G 'Visual Studio 17 2022' -A x64
if ($LASTEXITCODE) { throw 'CMake-Konfiguration fehlgeschlagen / CMake configure failed' }
cmake --build $build --config Release
if ($LASTEXITCODE) { throw 'Build fehlgeschlagen / build failed' }

$signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" |
    Sort-Object FullName -Descending | Select-Object -First 1
if (-not $signtool) { throw 'signtool.exe nicht gefunden / not found (Windows SDK)' }

$dll = Join-Path $build 'Release/cv_voice_win64.dll'
& $signtool.FullName sign /sha1 $Thumbprint /fd sha256 /tr http://time.certum.pl /td sha256 /v $dll
if ($LASTEXITCODE) { throw 'Signieren fehlgeschlagen / signing failed (SimplySign Desktop logged in?)' }
& $signtool.FullName verify /pa /v $dll
if ($LASTEXITCODE) { throw 'Signatur ungültig / invalid signature' }

$stage = Join-Path $build 'stage'
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force (Join-Path $stage 'plugins'), $dist | Out-Null
Copy-Item (Join-Path $build 'package/package.ini') $stage
Copy-Item $dll (Join-Path $stage 'plugins')
$package = Join-Path $dist "cv_voice_$version.ts3_plugin"
Remove-Item $package -ErrorAction SilentlyContinue
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath "$package.zip"
Move-Item "$package.zip" $package
Write-Host "Paket / package: $package"

if ($Publish) {
    gh release create $tag $package --repo phiomet/cv-voice --target (git -C $root rev-parse HEAD) --title $tag --generate-notes
    if ($LASTEXITCODE) { throw 'Release fehlgeschlagen / release failed' }
}
