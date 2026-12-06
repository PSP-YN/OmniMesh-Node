$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Repo = "PSP-YN/OmniMesh-Node"
$AssetName = "omnimesh-windows-x86_64.zip"
$InstallDir = Join-Path $env:LOCALAPPDATA "OmniMesh\bin"
$Api = "https://api.github.com/repos/$Repo/releases/latest"
$UserAgent = "OmniMesh-Join/1.0"

function Stop-WithMessage([string]$Message) {
    Write-Host ""
    Write-Host "[ERROR] $Message" -ForegroundColor Red
    throw $Message
}

Write-Host ""
Write-Host "  OmniMesh - Windows Compute Node" -ForegroundColor Cyan
Write-Host "  Fetching release metadata..." -ForegroundColor DarkGray
try {
    $release = Invoke-RestMethod -Uri $Api -Headers @{
        "User-Agent" = $UserAgent
        "Accept" = "application/vnd.github+json"
    } -TimeoutSec 30
} catch {
    Stop-WithMessage "Could not reach GitHub release metadata. Check internet access and retry. Details: $($_.Exception.Message)"
}

$asset = $release.assets | Where-Object { $_.name -eq $AssetName } | Select-Object -First 1
if (-not $asset) { Stop-WithMessage "Latest release $($release.tag_name) has no $AssetName asset. Check https://github.com/$Repo/releases." }
if (-not $asset.digest -or $asset.digest -notmatch '^sha256:[A-Fa-f0-9]{64}$') {
    Stop-WithMessage "GitHub did not provide a valid SHA-256 digest. Refusing an unverified download."
}

$downloadUri = [Uri]$asset.browser_download_url
if ($downloadUri.Scheme -ne "https" -or $downloadUri.Host -notin @("github.com", "release-assets.githubusercontent.com")) {
    Stop-WithMessage "Release metadata contains an unexpected download host. Refusing to download."
}
if (Get-Process -Name "omnimesh-node" -ErrorAction SilentlyContinue) {
    Stop-WithMessage "OmniMesh Node is already running. Stop its existing process before starting another copy."
}

$temp = Join-Path $env:TEMP ("omnimesh-" + [guid]::NewGuid().ToString("N"))
$extractDir = Join-Path $temp "extract"
New-Item -ItemType Directory -Force -Path $extractDir | Out-Null
try {
    $zip = Join-Path $temp "omnimesh.zip"
    Write-Host "  Downloading $($release.tag_name)..." -ForegroundColor DarkGray
    Invoke-WebRequest -Uri $downloadUri.AbsoluteUri -OutFile $zip -Headers @{ "User-Agent" = $UserAgent } -TimeoutSec 120
    if ($asset.size -and (Get-Item $zip).Length -ne [long]$asset.size) {
        Stop-WithMessage "Downloaded archive size does not match GitHub release metadata."
    }
    $expectedHash = $asset.digest.Substring(7).ToUpperInvariant()
    $actualHash = (Get-FileHash -Path $zip -Algorithm SHA256).Hash.ToUpperInvariant()
    if ($actualHash -ne $expectedHash) {
        Stop-WithMessage "SHA-256 verification failed. The archive may be corrupted or tampered with."
    }
    Write-Host "  [OK] Release archive SHA-256 verified." -ForegroundColor Green

    Expand-Archive -Path $zip -DestinationPath $extractDir -Force
    $exe = Get-ChildItem -Path $extractDir -Filter "omnimesh-node.exe" -File -Recurse | Select-Object -First 1
    if (-not $exe) { Stop-WithMessage "Verified archive did not contain omnimesh-node.exe." }

    $signature = Get-AuthenticodeSignature -FilePath $exe.FullName
    if ($signature.Status -notin @("Valid", "NotSigned")) {
        Stop-WithMessage "Worker executable has an invalid Authenticode signature ($($signature.Status)). Refusing to install."
    }
    $deviceGuard = Get-CimInstance -ClassName Win32_DeviceGuard -Namespace "root\Microsoft\Windows\DeviceGuard" -ErrorAction SilentlyContinue
    $sacEnforced = $deviceGuard -and $deviceGuard.UsermodeCodeIntegrityPolicyEnforcementStatus -eq 2
    if ($sacEnforced -and $signature.Status -ne "Valid") {
        Stop-WithMessage "This PC enforces Smart App Control, but this release is unsigned. Windows will block it. No files were installed. A trusted-signed Windows release is required."
    }

    New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    $stagedExe = Join-Path $temp "omnimesh-node.exe"
    Copy-Item -LiteralPath $exe.FullName -Destination $stagedExe -Force
    Move-Item -LiteralPath $stagedExe -Destination (Join-Path $InstallDir "omnimesh-node.exe") -Force
} catch {
    Write-Host ""
    Write-Host "[ERROR] Installation failed: $($_.Exception.Message)" -ForegroundColor Red
    throw
} finally {
    Remove-Item $temp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "  [OK] OmniMesh Node $($release.tag_name) installed." -ForegroundColor Green
Write-Host "  Searching for a Host on the local network..." -ForegroundColor Cyan
Write-Host "  Enter the pairing code displayed by your Host when prompted." -ForegroundColor Yellow
Write-Host "  Keep this window open while the node is contributing compute." -ForegroundColor DarkGray
& (Join-Path $InstallDir "omnimesh-node.exe") node
$exitCode = $LASTEXITCODE
if ($exitCode -ne 0) {
    Write-Host "[ERROR] OmniMesh Node exited with code $exitCode." -ForegroundColor Red
    exit $exitCode
}
