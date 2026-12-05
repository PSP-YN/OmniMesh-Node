$ErrorActionPreference = "Stop"
$Repo = "PSP-YN/OmniMesh-Node"
$AssetName = "omnimesh-windows-x86_64.zip"
$InstallDir = Join-Path $env:LOCALAPPDATA "OmniMesh\bin"
$Api = "https://api.github.com/repos/$Repo/releases/latest"

Write-Host ""
Write-Host "  OmniMesh - Windows Compute Node" -ForegroundColor Cyan
Write-Host "  Downloading the latest verified release..." -ForegroundColor DarkGray

$release = Invoke-RestMethod -Uri $Api -Headers @{ "User-Agent" = "OmniMesh-Join" }
$asset = $release.assets | Where-Object { $_.name -eq $AssetName } | Select-Object -First 1
if (-not $asset) { throw "Latest release has no $AssetName asset. Check https://github.com/$Repo/releases." }

New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
$temp = Join-Path $env:TEMP ("omnimesh-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $temp | Out-Null
try {
    $zip = Join-Path $temp "omnimesh.zip"
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip
    Expand-Archive -Path $zip -DestinationPath $temp -Force
    $exe = Get-ChildItem -Path $temp -Filter "omnimesh-node.exe" -Recurse | Select-Object -First 1
    if (-not $exe) { throw "Release archive did not contain omnimesh-node.exe." }
    Copy-Item $exe.FullName (Join-Path $InstallDir "omnimesh-node.exe") -Force
} finally {
    Remove-Item $temp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "[OK] OmniMesh worker installed." -ForegroundColor Green
Write-Host "Starting LAN discovery. Keep this window open." -ForegroundColor Cyan
Write-Host "Enter the pairing code shown on the Host when prompted." -ForegroundColor Yellow
& (Join-Path $InstallDir "omnimesh-node.exe") node
