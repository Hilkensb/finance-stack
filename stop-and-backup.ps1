param(
    [switch]$NoBackup,
    [string]$RcloneRemote = $(if ($env:RCLONE_REMOTE) { $env:RCLONE_REMOTE } else { 'onedrive-crypt:finance-backups/' })
)

$ErrorActionPreference = 'Stop'

$ScriptDir = $PSScriptRoot

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Error "Docker is not installed or not in PATH."
    exit 1
}

Push-Location $ScriptDir
try {
    if ($NoBackup) {
        Write-Host ""
        Write-Host "WARNING: You are about to stop Actual Budget WITHOUT creating a backup." -ForegroundColor Yellow
        $reply = Read-Host "Continue without backup? (y/N)"
        if ($reply -notmatch '^(?i)y(es)?$') {
            Write-Host "Aborted. Containers were left running." -ForegroundColor Cyan
            exit 0
        }

        Write-Host "Stopping containers cleanly (no backup)..." -ForegroundColor Cyan
        docker compose down
        if ($LASTEXITCODE -ne 0) {
            Write-Error "'docker compose down' failed."
            exit $LASTEXITCODE
        }

        Write-Host "Containers stopped (no backup created)." -ForegroundColor Green
        exit 0
    }

    Write-Host "Stopping containers cleanly..." -ForegroundColor Cyan
    docker compose down
    if ($LASTEXITCODE -ne 0) {
        Write-Error "'docker compose down' failed."
        exit $LASTEXITCODE
    }

    $targets = [System.Collections.Generic.List[string]]::new()

    if (Test-Path -Path 'actual-data' -PathType Container) {
        $targets.Add('actual-data')
    }
    else {
        Write-Warning "./actual-data directory not found; skipping."
    }

    if (Test-Path -Path 'portfolio-performance' -PathType Container) {
        $portfolioFiles = Get-ChildItem -Path 'portfolio-performance' -Filter '*.portfolio' -File -ErrorAction SilentlyContinue
        foreach ($file in $portfolioFiles) {
            $targets.Add("portfolio-performance/$($file.Name)")
        }
        if (-not $portfolioFiles -or $portfolioFiles.Count -eq 0) {
            Write-Host "Info: No ./portfolio-performance/*.portfolio files found; skipping."
        }
    }
    else {
        Write-Host "Info: ./portfolio-performance directory not found; skipping."
    }

    if ($targets.Count -eq 0) {
        Write-Error "Nothing to archive (neither ./actual-data nor ./portfolio-performance/*.portfolio found)."
        exit 1
    }

    $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backupDir = Join-Path $ScriptDir 'backups'
    if (-not (Test-Path -Path $backupDir)) {
        New-Item -ItemType Directory -Path $backupDir | Out-Null
    }

    if (Get-Command tar -ErrorAction SilentlyContinue) {
        $archiveName = "finance-backup-$timestamp.tar.gz"
        $archivePath = Join-Path $backupDir $archiveName

        Write-Host "Creating backup archive: $archivePath" -ForegroundColor Cyan
        Write-Host "  Including: $($targets -join ', ')"
        & tar -czf $archivePath @targets
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Failed to create tar.gz archive."
            exit $LASTEXITCODE
        }
    }
    else {
        $archiveName = "finance-backup-$timestamp.zip"
        $archivePath = Join-Path $backupDir $archiveName
        $stageDir = Join-Path $backupDir ".stage-$timestamp"

        Write-Host "Creating backup archive (zip fallback): $archivePath" -ForegroundColor Cyan
        Write-Host "  Including: $($targets -join ', ')"
        New-Item -ItemType Directory -Path $stageDir | Out-Null
        try {
            foreach ($item in $targets) {
                $dest = Join-Path $stageDir $item
                $destParent = Split-Path -Path $dest -Parent
                if (-not (Test-Path -Path $destParent)) {
                    New-Item -ItemType Directory -Path $destParent -Force | Out-Null
                }
                Copy-Item -Path $item -Destination $dest -Recurse -Force
            }
            Compress-Archive -Path (Join-Path $stageDir '*') -DestinationPath $archivePath -Force
        }
        finally {
            Remove-Item -Path $stageDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    if (-not (Get-Command rclone -ErrorAction SilentlyContinue)) {
        Write-Host ""
        Write-Host "Info: 'rclone' is not installed or not in PATH; skipping cloud upload." -ForegroundColor Yellow
        Write-Host "Local backup saved in gitignored folder: $archivePath" -ForegroundColor Green
        exit 0
    }

    Write-Host "Uploading $archiveName to $RcloneRemote..." -ForegroundColor Cyan
    & rclone copy $archivePath $RcloneRemote --progress
    if ($LASTEXITCODE -ne 0) {
        Write-Error "rclone upload failed. Local archive kept in gitignored folder: $archivePath"
        exit $LASTEXITCODE
    }

    Remove-Item -Path $archivePath -Force
    if (@(Get-ChildItem -Path $backupDir -Force -ErrorAction SilentlyContinue).Count -eq 0) {
        Remove-Item -Path $backupDir -Force -ErrorAction SilentlyContinue
    }

    Write-Host ""
    Write-Host "Backup complete (local staging archive removed): ${RcloneRemote}${archiveName}" -ForegroundColor Green
}
finally {
    Pop-Location
}
