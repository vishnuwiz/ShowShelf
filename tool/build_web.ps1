# Builds the ShowShelf web app and copies it into the website repo, ready to deploy.
#   .\tool\build_web.ps1                      (website repo next to this one: ..\ShowShelf-Website)
#   .\tool\build_web.ps1 -Site C:\path\to\ShowShelf-Website
# Needs tmdb.json with TMDB_API_KEY and FIREBASE_WEB_APP_ID (see tmdb.example.json).
param([string]$Site = (Join-Path $PSScriptRoot '..\..\ShowShelf-Website'))

$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')

if (-not (Test-Path 'tmdb.json')) { throw 'tmdb.json is missing. Copy tmdb.example.json to tmdb.json and fill it in.' }
if (-not (Test-Path $Site)) { throw "Website repo not found at $Site. Pass -Site with its path." }
$cfg = Get-Content 'tmdb.json' -Raw | ConvertFrom-Json
if (-not $cfg.FIREBASE_WEB_APP_ID -or $cfg.FIREBASE_WEB_APP_ID -like 'paste-*') { throw 'Set FIREBASE_WEB_APP_ID in tmdb.json (Firebase console, Project settings, Your apps, Web).' }

flutter pub get
flutter build web --release --base-href /app/ --dart-define-from-file=tmdb.json

$target = Join-Path $Site 'public\app'
if (Test-Path $target) { Remove-Item $target -Recurse -Force }
Copy-Item 'build\web' $target -Recurse
Write-Host "Copied to $target. Commit and push the website repo to deploy."
