#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

RCLONE_REMOTE="${RCLONE_REMOTE:-onedrive-crypt:finance-backups/}"
NO_BACKUP=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-backup)
      NO_BACKUP=true
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [--no-backup]"
      echo "  --no-backup   Stop containers without creating a backup (prompts for confirmation)."
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      echo "Usage: $0 [--no-backup]" >&2
      exit 1
      ;;
  esac
done

if ! command -v docker >/dev/null 2>&1; then
  echo "Error: 'docker' is not installed or not in PATH." >&2
  exit 1
fi

if [[ "$NO_BACKUP" == true ]]; then
  echo ""
  echo "WARNING: You are about to stop Actual Budget WITHOUT creating a backup."
  read -r -p "Continue without backup? [y/N] " REPLY
  if [[ ! "$REPLY" =~ ^[Yy]([Ee][Ss])?$ ]]; then
    echo "Aborted. Containers were left running."
    exit 0
  fi

  echo "Stopping containers cleanly (no backup)..."
  docker compose down
  echo "Containers stopped (no backup created)."
  exit 0
fi

echo "Stopping containers cleanly..."
docker compose down

TARGETS=()
if [[ -d "actual-data" ]]; then
  TARGETS+=("actual-data")
else
  echo "Warning: ./actual-data directory not found; skipping."
fi

shopt -s nullglob
PORTFOLIO_FILES=(portfolio-performance/*.portfolio)
shopt -u nullglob

if [[ ${#PORTFOLIO_FILES[@]} -gt 0 ]]; then
  TARGETS+=("${PORTFOLIO_FILES[@]}")
else
  echo "Info: No ./portfolio-performance/*.portfolio files found; skipping."
fi

if [[ ${#TARGETS[@]} -eq 0 ]]; then
  echo "Error: Nothing to archive (neither ./actual-data nor ./portfolio-performance/*.portfolio found)." >&2
  exit 1
fi

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="${SCRIPT_DIR}/backups"
mkdir -p "$BACKUP_DIR"

ARCHIVE_NAME="finance-backup-${TIMESTAMP}.tar.gz"
ARCHIVE_PATH="${BACKUP_DIR}/${ARCHIVE_NAME}"

echo "Creating backup archive: ${ARCHIVE_PATH}"
echo "  Including: ${TARGETS[*]}"
tar -czf "$ARCHIVE_PATH" "${TARGETS[@]}"

if ! command -v rclone >/dev/null 2>&1; then
  echo ""
  echo "Info: 'rclone' is not installed or not in PATH; skipping cloud upload."
  echo "Local backup saved in gitignored folder: ${ARCHIVE_PATH}"
  exit 0
fi

echo "Uploading ${ARCHIVE_NAME} to ${RCLONE_REMOTE}..."
if rclone copy "$ARCHIVE_PATH" "$RCLONE_REMOTE" --progress; then
  rm -f "$ARCHIVE_PATH"
  rmdir "$BACKUP_DIR" 2>/dev/null || true
  echo ""
  echo "Backup complete (local staging archive removed): ${RCLONE_REMOTE}${ARCHIVE_NAME}"
else
  echo "Error: rclone upload failed. Local archive kept in gitignored folder: ${ARCHIVE_PATH}" >&2
  exit 1
fi
