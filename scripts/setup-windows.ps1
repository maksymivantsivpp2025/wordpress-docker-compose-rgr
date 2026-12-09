param(
    [switch]$ForceCerts
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectDir = Split-Path -Parent $ScriptDir
Set-Location $ProjectDir

Write-Host "=== WordPress Docker Compose Setup (Windows) ===" -ForegroundColor Cyan

# 1. Locate OpenSSL
$OpenSslExe = $null
$cmd = Get-Command openssl -ErrorAction SilentlyContinue
if ($cmd) {
    $OpenSslExe = $cmd.Source
} else {
    $candidates = @(
        "C:\Program Files\OpenSSL-Win64\bin\openssl.exe",
        "C:\Program Files\OpenSSL-Win32\bin\openssl.exe",
        "$env:LOCALAPPDATA\Programs\Git\usr\bin\openssl.exe",
        "$env:LOCALAPPDATA\Programs\Git\ucrt64\bin\openssl.exe",
        "C:\Program Files\Git\usr\bin\openssl.exe",
        "C:\Program Files\Git\mingw64\bin\openssl.exe"
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) {
            $OpenSslExe = $c
            break
        }
    }
}

if (-not $OpenSslExe) {
    Write-Error "OpenSSL not found! Install Win64 OpenSSL or Git for Windows and try again."
}
Write-Host "[1/5] Using OpenSSL: $OpenSslExe"

# Ensure nginx-conf\certs exists
$CertsDir = Join-Path $ProjectDir "nginx-conf\certs"
if (-not (Test-Path $CertsDir)) {
    New-Item -ItemType Directory -Path $CertsDir -Force | Out-Null
}

$KeyFile = Join-Path $ProjectDir "nginx-conf\maksym-ivantsiv.key"
$CrtFile = Join-Path $ProjectDir "nginx-conf\maksym-ivantsiv.crt"

if ($ForceCerts -or -not (Test-Path $KeyFile) -or -not (Test-Path $CrtFile)) {
    Write-Host "[2/5] Generating RSA 2048 key and self-signed X.509 SSL certificate..."
    $prevMsys = $env:MSYS_NO_PATHCONV
    $env:MSYS_NO_PATHCONV = "1"
    try {
        & $OpenSslExe genrsa -out $KeyFile 2048
        if ($LASTEXITCODE -ne 0) { throw "openssl genrsa failed with exit code $LASTEXITCODE" }

        & $OpenSslExe req -new -x509 -key $KeyFile -out $CrtFile -days 365 `
            -subj "/C=UA/ST=Lviv/L=Lviv/O=LPNU/OU=CAD/CN=Maksym Ivantsiv/emailAddress=maksym.ivantsiv.pp.2025@lpnu.ua" `
            -addext "subjectAltName=DNS:maksym-ivantsiv.local,DNS:www.maksym-ivantsiv.local,IP:127.0.0.1"
        if ($LASTEXITCODE -ne 0) { throw "openssl req failed with exit code $LASTEXITCODE" }
    } finally {
        $env:MSYS_NO_PATHCONV = $prevMsys
    }
} else {
    Write-Host "[2/5] SSL certificate already exists ($CrtFile). Use -ForceCerts to regenerate."
}

# 3. Check .env
$EnvFile = Join-Path $ProjectDir ".env"
$EnvExample = Join-Path $ProjectDir ".env.example"
if (-not (Test-Path $EnvFile)) {
    if (Test-Path $EnvExample) {
        Copy-Item $EnvExample $EnvFile
        Write-Warning "[3/5] .env was missing; copied from .env.example. Update credentials before use!"
    } else {
        Write-Error "[3/5] .env file is missing!"
    }
} else {
    Write-Host "[3/5] Found .env configuration."
}

# 4. Check Windows hosts file
$HostsPath = "$env:SystemRoot\System32\drivers\etc\hosts"
$HostsContent = Get-Content $HostsPath -ErrorAction SilentlyContinue
if ($HostsContent -match "maksym-ivantsiv\.local") {
    Write-Host "[4/5] Domain maksym-ivantsiv.local found in Windows hosts."
} else {
    Write-Warning "[4/5] maksym-ivantsiv.local is NOT in $HostsPath."
    Write-Host "      Run in Administrator PowerShell:" -ForegroundColor Yellow
    Write-Host '      Add-Content -Path "$env:SystemRoot\System32\drivers\etc\hosts" -Value "`n127.0.0.1 maksym-ivantsiv.local www.maksym-ivantsiv.local"' -ForegroundColor Yellow
}

# 5. Check Docker Desktop & ports 80/443
Write-Host "[5/5] Checking Docker daemon and ports 80/443..."
docker info | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Error "Docker Desktop is not running. Start Docker Desktop and re-run this script."
}

$BusyPorts = Get-NetTCPConnection -LocalPort 80,443 -State Listen -ErrorAction SilentlyContinue
if ($BusyPorts) {
    Write-Warning "Ports 80 or 443 are already in use on Windows:"
    $BusyPorts | Select-Object LocalAddress, LocalPort, OwningProcess | Format-Table -AutoSize
    Write-Host "If Ubuntu WSL 2 containers are still running on ports 80/443, stop them first:" -ForegroundColor Yellow
    Write-Host '  wsl -d Ubuntu -- bash -lc "cd ~/wordpress-ivantsiv && docker compose down"' -ForegroundColor Yellow
    throw "Free ports 80 and 443 before starting webserver-ivantsiv."
}

# Also check if WSL Ubuntu Docker is listening on 80/443
if (Get-Command wsl -ErrorAction SilentlyContinue) {
    $wslListening = wsl -d Ubuntu -- bash -lc "ss -tln 2>/dev/null | grep -E ':80 |:443 '" 2>$null
    if ($wslListening) {
        Write-Warning "WSL 2 Ubuntu appears to have processes listening on ports 80/443:"
        Write-Host $wslListening
        Write-Host "Stop Ubuntu stack first so Windows Docker Desktop can bind ports 80/443:" -ForegroundColor Yellow
        Write-Host '  wsl -d Ubuntu -- bash -lc "cd ~/wordpress-ivantsiv && docker compose down"' -ForegroundColor Yellow
        throw "Ports 80/443 are occupied inside WSL 2 Ubuntu."
    }
}

Write-Host "Starting containers via Docker Compose..." -ForegroundColor Green
docker compose up -d
docker compose ps

Write-Host "`nDone! Open https://maksym-ivantsiv.local in your browser." -ForegroundColor Green
