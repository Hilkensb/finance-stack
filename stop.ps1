$ErrorActionPreference = 'Stop'

& (Join-Path $PSScriptRoot 'stop-and-backup.ps1') -NoBackup
exit $LASTEXITCODE
