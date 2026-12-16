# Baut das Plugin, signiert die DLL mit dem Certum-Zertifikat (SimplySign Desktop muss angemeldet sein)
# und packt die .ts3_plugin nach dist/. Mit -Publish entsteht daraus ein GitHub-Release v<Version>.
param(
    [string]$Thumbprint = $env:CV_VOICE_CERT_SHA1,
    [switch]$Publish
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$build = Join-Path $root 'build-release'
$dist = Join-Path $root 'dist'

if (-not $Thumbprint) {
    throw 'Fingerabdruck des Zertifikats fehlt: -Thumbprint <SHA1> oder Umgebungsvariable CV_VOICE_CERT_SHA1'
}

$version = (Select-String -Path (Join-Path $root 'plugin/CMakeLists.txt') -Pattern 'VERSION (\d+\.\d+\.\d+)').Matches[0].Groups[1].Value
$tag = "v$version"

if ($Publish) {
    git -C $root fetch origin --tags --quiet
    if (git -C $root status --porcelain) { throw 'Es gibt nicht committete Änderungen.' }
    if ((git -C $root rev-parse HEAD) -ne (git -C $root rev-parse origin/main)) { throw 'HEAD ist nicht der gepushte Stand von main.' }
    if (git -C $root tag --list $tag) { throw "Tag $tag gibt es schon; Version in plugin/CMakeLists.txt anheben." }
}

cmake -S (Join-Path $root 'plugin') -B $build -G 'Visual Studio 17 2022' -A x64
if ($LASTEXITCODE) { throw 'CMake-Konfiguration fehlgeschlagen' }
cmake --build $build --config Release
if ($LASTEXITCODE) { throw 'Build fehlgeschlagen' }

$signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" |
    Sort-Object FullName -Descending | Select-Object -First 1
if (-not $signtool) { throw 'signtool.exe nicht gefunden (Windows SDK installieren)' }

$dll = Join-Path $build 'Release/cv_voice_win64.dll'
& $signtool.FullName sign /sha1 $Thumbprint /fd sha256 /tr http://time.certum.pl /td sha256 /v $dll
if ($LASTEXITCODE) { throw 'Signieren fehlgeschlagen (SimplySign Desktop angemeldet?)' }
& $signtool.FullName verify /pa /v $dll
if ($LASTEXITCODE) { throw 'Signatur ungültig' }

$stage = Join-Path $build 'stage'
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force (Join-Path $stage 'plugins'), $dist | Out-Null
Copy-Item (Join-Path $build 'package/package.ini') $stage
Copy-Item $dll (Join-Path $stage 'plugins')
$package = Join-Path $dist "cv_voice_$version.ts3_plugin"
Remove-Item $package -ErrorAction SilentlyContinue
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath "$package.zip"
Move-Item "$package.zip" $package
Write-Host "Paket: $package"

if ($Publish) {
    gh release create $tag $package --repo phiomet/cv-voice --target (git -C $root rev-parse HEAD) --title $tag --generate-notes
    if ($LASTEXITCODE) { throw 'Release anlegen fehlgeschlagen' }
}
