# Personal Finance Stack (Actual Budget + Caddy HTTPS)

Self-contained, portable Docker Compose setup for running **Actual Budget** (`actualbudget/actual-server:latest-alpine`) behind **Caddy** (`caddy:alpine`) on HTTPS port `8443` using Caddy's internal CA (`tls internal`) so browsers on your LAN—including Android—satisfy the `SharedArrayBuffer` secure-context requirement.

## Layout

```text
finance-stack/
├── docker-compose.yml        # Actual Server + Caddy reverse proxy
├── Caddyfile                 # HTTPS :8443 with tls internal + default_sni for raw IP LAN access
├── start.ps1 / start.sh      # On-demand startup + auto-detects host LAN IP + prints HTTPS URL
├── stop-and-backup.ps1 / .sh # Clean shutdown, local ./backups/ staging, and optional rclone upload
├── stop.ps1 / stop.sh        # Stop without backup (prompts with a warning before continuing)
├── .gitignore                # Ignores persisted data, backups/, raw CSVs, and *.portfolio files
├── actual-data/              # Created at runtime (gitignored)
├── caddy-data/               # Created at runtime; holds persistent internal CA (gitignored)
├── caddy-config/             # Created at runtime (gitignored)
├── backups/                  # Created during backups (gitignored; auto-removed after rclone upload)
├── portfolio-performance/    # Optional: place *.portfolio files here to include in backups
├── raw-bank-csvs/            # Optional: place raw bank exports here (gitignored)
├── scripts/                  # Local Actual Budget automation scripts + .env (gitignored)
└── CONTEXT.md                # Secret-free architecture summary for AI assistants / other PCs
```

## Prerequisites

- **Docker** with **Docker Compose v2** (`docker compose`)
- *(Optional)* **rclone** configured with the encrypted remote `onedrive-crypt:` (target path `onedrive-crypt:finance-backups/`)

## Usage

### Start on demand

- **Windows (PowerShell):**
  ```powershell
  .\start.ps1
  ```
- **Linux / macOS:**
  ```bash
  chmod +x start.sh stop.sh stop-and-backup.sh
  ./start.sh
  ```

Always launch using `start.ps1` / `start.sh` (rather than bare `docker compose up -d`) so the script auto-detects the current PC's LAN IP and configures Caddy's TLS certificate for that IP. You can override the IP at any time via `LAN_IP=x.x.x.x`.

### Stop & backup

- **Windows (PowerShell):**
  ```powershell
  .\stop-and-backup.ps1
  ```
- **Linux / macOS:**
  ```bash
  ./stop-and-backup.sh
  ```

This cleanly runs `docker compose down`, archives `./actual-data` and any `./portfolio-performance/*.portfolio` files into `./backups/` (never system `%TEMP%` / `/tmp`):
- **If `rclone` is installed:** uploads the archive to `onedrive-crypt:finance-backups/`, then deletes the local archive (and removes `./backups/` if empty).
- **If `rclone` is not installed:** keeps the backup cleanly inside the gitignored `./backups/` folder.

### Stop without backup (with confirmation warning)

- **Windows (PowerShell):**
  ```powershell
  .\stop.ps1
  # or:
  .\stop-and-backup.ps1 -NoBackup
  ```
- **Linux / macOS:**
  ```bash
  ./stop.sh
  # or:
  ./stop-and-backup.sh --no-backup
  ```

Both prompt with a warning confirmation before stopping the containers without creating a backup.

## Android / LAN HTTPS Setup (`SharedArrayBuffer`)

1. Start the stack once (`.\start.ps1` or `./start.sh`) so Caddy generates its persistent local Root CA at:
   `./caddy-data/caddy/pki/authorities/local/root.crt`
2. Copy `root.crt` to your Android device and install it via **Settings → Security → Encryption & credentials → Install a certificate → CA certificate**.
3. On Windows, ensure Windows Defender Firewall allows inbound **TCP port 8443** on your **Private** network profile:
   ```powershell
   New-NetFirewallRule -DisplayName "Actual Budget Caddy HTTPS (8443)" -Direction Inbound -Protocol TCP -LocalPort 8443 -Profile Private -Action Allow
   ```
4. Open the printed `https://<LAN_IP>:8443` URL in your browser.

## Updating Actual Budget & Caddy

Always create an encrypted backup first, then pull the latest container images:

```powershell
.\stop-and-backup.ps1
docker compose pull
.\start.ps1
```

*(Linux / macOS: `./stop-and-backup.sh && docker compose pull && ./start.sh`)*

> **Note:** If the stack has been stopped for more than ~2 weeks and Caddy fails to serve HTTPS on first boot while renewing expired local certs, run `docker restart actual-caddy` once — Caddy keeps the exact same persistent Root CA (`root.crt`).

## Managing Categories, Rules & Future Imports

### In the Actual Budget UI (recommended for day-to-day changes)
- **Monthly imports:** Export CSV/OFX from your bank and import into the account in Actual (overlapping date ranges are deduplicated automatically). Your saved rules under **More → Rules** (*Plus → Règles*) run automatically on every import.
- **Adding a new category:** Go to **Budget**, hover a Category Group, and click **`+`** to add a category.
- **Moving existing `General` payments into a new category:**
  1. Open **All Accounts** (*Tous les comptes*), filter by Category `General`, and search the merchant keyword.
  2. Select matching rows → click the **`N` selected** dropdown → **Change category** (*Modifier la catégorie*).
  3. To automate future imports for that merchant, add a rule under **More → Rules** (`imported payee contains KEYWORD` → set `payee` + `category`).

### Via Automation Script (`scripts/bulk-categorize.mjs`, runs via Docker `node:22-alpine`)
The gitignored `./scripts/` folder contains `bulk-categorize.mjs`, `run-bulk-categorize.ps1` / `.sh`, `.env`, and `rules-map.json` (never logs or writes Euro amounts, transaction dates, or credentials).

```powershell
# Scan uncategorized transactions (outputs scripts/payee-summary.json)
.\scripts\run-bulk-categorize.ps1 --scan

# Scan uncategorized + General transactions (useful to split new categories out of General)
.\scripts\run-bulk-categorize.ps1 --scan --include-category "General"

# Preview and apply rules from scripts/rules-map.json (skips duplicate rules automatically)
.\scripts\run-bulk-categorize.ps1 --apply-rules --dry-run
.\scripts\run-bulk-categorize.ps1 --apply-rules

# Re-apply new rules to transactions currently sitting in General
.\scripts\run-bulk-categorize.ps1 --apply-rules --include-category "General" --dry-run
.\scripts\run-bulk-categorize.ps1 --apply-rules --include-category "General"

# Sweep remaining old uncategorized transactions before a cutoff date into a fallback category
.\scripts\run-bulk-categorize.ps1 --cleanup-older-than YYYY-MM-DD --fallback-category "General" --dry-run
```

*(Linux / macOS: replace `.\scripts\run-bulk-categorize.ps1` with `./scripts/run-bulk-categorize.sh`.)*

### Working with Another PC or AI Assistant
- Share [CONTEXT.md](CONTEXT.md) and this [README.md](README.md) as the starting context — both are intentionally secret-free.
- All Actual Budget categories, transactions, and rules are stored inside `./actual-data/` and automatically included in `stop-and-backup` encrypted archives.
- Only `./scripts/` (local helper scripts, `.env`, `rules-map.json`) is gitignored and stays on the local machine unless copied separately.
