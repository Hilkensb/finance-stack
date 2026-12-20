$ErrorActionPreference = 'Stop'

$ScriptDir = $PSScriptRoot

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Error "Docker is not installed or not in PATH. Install Docker Desktop and try again."
    exit 1
}

function Get-LocalLanIp {
    try {
        $udp = New-Object System.Net.Sockets.UdpClient
        try {
            $udp.Connect('1.1.1.1', 53)
            $ip = $udp.Client.LocalEndPoint.Address.IPAddressToString
            if ($ip -and $ip -ne '0.0.0.0' -and $ip -ne '127.0.0.1') {
                return $ip
            }
        }
        finally {
            $udp.Close()
        }
    }
    catch {
        # Fall back to configured default LAN IP below
    }
    return '127.0.0.1'
}

$lanIp = if ($env:LAN_IP) { $env:LAN_IP } else { Get-LocalLanIp }
$env:LAN_IP = $lanIp

Push-Location $ScriptDir
try {
    docker compose version *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Error "'docker compose' is not available."
        exit 1
    }

    foreach ($dir in @('actual-data', 'caddy-data', 'caddy-config')) {
        if (-not (Test-Path -Path $dir)) {
            New-Item -ItemType Directory -Path $dir | Out-Null
        }
    }

    Write-Host "Starting Actual Budget + Caddy stack (LAN_IP=$lanIp)..." -ForegroundColor Cyan
    docker compose up -d
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Failed to start containers."
        exit $LASTEXITCODE
    }

    Write-Host ""
    Write-Host "Actual Budget is running:" -ForegroundColor Green
    Write-Host "  LAN HTTPS URL:   https://${lanIp}:8443"
    Write-Host "  Local HTTPS URL: https://localhost:8443"
    Write-Host ""
    Write-Host "Note: For Android/LAN browsers (SharedArrayBuffer requires trusted HTTPS)," -ForegroundColor Yellow
    Write-Host "install Caddy's local root CA certificate from:"
    Write-Host "  $(Join-Path $ScriptDir 'caddy-data\caddy\pki\authorities\local\root.crt')"
}
finally {
    Pop-Location
}
