# BarKeep

A home bar inventory tracker. Built with Rails, runs in Docker.

[![GHCR](https://img.shields.io/github/v/release/nckslvrmn/bar_keep?label=GHCR&logo=github&color=blue)](https://github.com/nckslvrmn/bar_keep/pkgs/container/bar_keep) [![License](https://img.shields.io/github/license/nckslvrmn/bar_keep)](LICENSE)

## What it does

- Track bottles, ingredients, and supplies with quantities and images
- Categorize items (spirits, mixers, syrups, etc.)
- Low stock and out-of-stock alerts
- Search by name or category and use Show Out of Stock to see what to buy
- Adjust quantities in place with a short undo window
- Use Save & Add Another for quick entry or add one to a suggested match
- Multi-user with admin, regular, and read-only guest accounts
- Dark/light theme, works on mobile

## Running with Docker

```bash
# Generate a secret key
docker run --rm ghcr.io/nckslvrmn/bar_keep:latest rails secret

# Run it
docker run -d \
  --name barkeep \
  -p 3000:3000 \
  -v $(pwd)/storage:/app/storage \
  -e SECRET_KEY_BASE=<your-secret-key> \
  -e ALLOWED_HOST=barkeep.yourdomain.com \
  -e FORCE_SSL=false \
  ghcr.io/nckslvrmn/bar_keep:latest
```

The database is created and migrated automatically on first boot.

### Backups and restore

Production Puma creates a timestamped ZIP at startup if today's backup is missing, then at midnight UTC. Failed runs retry after an hour. The default destination is `/app/storage/backups` inside Docker, on the same volume as the live data. Keep a separate copy off the host in case the volume fails.

Admins can open **Profile Settings → Backups and restore** to download a fresh ZIP, download a saved archive, or restore. Bar Keep retains the latest seven daily, seven manual and three pre-restore recovery ZIPs separately. Each unencrypted ZIP contains a SQLite snapshot with all users and password hashes, inventory, categories and metadata, plus the original images. Keep these files private. Sessions, generated thumbnails, application secrets and the cache are excluded.

To restore on a new installation, sign in with the initial admin account and select **Restore from a backup** beside the first-item prompt. On an existing installation, use the same option in Profile Settings.

1. Choose one saved backup or upload a trusted Bar Keep ZIP with a matching database schema. The uncompressed limit is 2 GiB including up to 128 MiB of database data.
2. Enter the current admin password and confirm replacement of all accounts and data. Avoid other edits while restoring. Leave enough space for staged images and a recovery ZIP.
3. Sign in using credentials from the restored backup. All prior sessions are closed. To undo a restore, select the preceding recovery ZIP in Profile Settings.

Bar Keep validates the archive and stages images before replacing records in a transaction. A missing or damaged original stops a normal backup. A recovery ZIP omits already unreadable images so an older intact backup can still be restored.

For an external scheduler, disable the built-in timer and run `bin/rails backups:daily` in the application environment. Repeated runs on the same UTC date reuse the existing daily ZIP.

### Docker Compose

See [`compose.yml`](compose.yml) in the repo for an example. Set your env vars and run:

```bash
docker compose up -d
```

### Environment variables

| Variable | Required | Description |
|---|---|---|
| `SECRET_KEY_BASE` | Yes | Generate with `rails secret` |
| `ALLOWED_HOST` | No | Hostname for production (default: localhost) |
| `FORCE_SSL` | No | Set `false` if behind a reverse proxy (default: true) |
| `RAILS_ENV` | No | Default: production |
| `DAILY_BACKUPS` | No | Set to `false` to disable the production Puma backup timer. |
| `BACKUP_DIR` | No | Override the ZIP directory. Mount a persistent directory if using a path outside `/app/storage`. |
| `BRAVE_SEARCH_API_KEY` | No | [Brave Search API](https://brave.com/search/api/) key. Enables web image search on the item form |

### Image tags

- `latest` — most recent release
- `vX.Y.Z` — pinned version

## Development

Requires Ruby 4.0+, SQLite3, and libvips. To regenerate the application icons from `public/icon.svg`, run `bin/rails icons:generate` with SVG support enabled in libvips.

```bash
bundle install
rails db:setup
rails server
```

### Running checks

```bash
bin/rubocop          # lint
bin/brakeman         # security scan
bin/rails test       # tests
```

CI runs Playwright after the Rails suite. To run the same browser checks locally, use the commands below. The script starts a local server on port 4177 with an isolated SQLite database and sample inventory.

```bash
tools=$(mktemp -d)
npm install --prefix "$tools" playwright@1.66.1
"$tools/node_modules/.bin/playwright" install chromium
NODE_PATH="$tools/node_modules" test/browser/run
```

### Default login

After `db:seed`:
- Username: `admin`
- Password: `changeme123`

Change this after first login.

## Data

Everything lives in `./storage` — SQLite databases, uploaded images, session data. Back this up and mount the same volume when updating containers.

