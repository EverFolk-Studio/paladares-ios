#!/usr/bin/env bash
# Backup script for Cloudflare D1 database (paladares-ranking-db)
# Usage: ./backup-d1.sh
# Environment variable: BACKUP_DIR (default: ./backups)

set -euo pipefail

# Default backup directory (relative to script location)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_BACKUP_DIR="${SCRIPT_DIR}/backups"
BACKUP_DIR="${BACKUP_DIR:-$DEFAULT_BACKUP_DIR}"

# Database name (configured in wrangler.jsonc)
DB_NAME="paladares-ranking-db"

# Retention: delete backups older than this many days
RETENTION_DAYS=14

# Ensure backup directory exists
mkdir -p "$BACKUP_DIR"

# Timestamp for the backup file (YYYY-MM-DD)
DATE_STR=$(date +%F)
OUTPUT_FILE="${BACKUP_DIR}/paladares-d1-${DATE_STR}.sql"

echo "📦 Starting D1 backup for database: $DB_NAME"
echo "📁 Backup directory: $BACKUP_DIR"
echo "📄 Output file: $OUTPUT_FILE"

# Export the D1 database using wrangler
# --remote: export from the remote database (not local)
# --output: specify the output file path
if npx wrangler d1 export "$DB_NAME" --remote --output "$OUTPUT_FILE"; then
    echo "✅ Backup completed successfully: $OUTPUT_FILE"
else
    echo "❌ Backup failed!" >&2
    exit 1
fi

# Rotate old backups (older than RETENTION_DAYS)
echo "🧹 Rotating backups older than $RETENTION_DAYS days..."
DELETED_COUNT=$(find "$BACKUP_DIR" -type f -name 'paladares-d1-*.sql' -mtime +$RETENTION_DAYS -delete -print | wc -l)
if [ "$DELETED_COUNT" -gt 0 ]; then
    echo "🗑️  Deleted $DELETED_COUNT old backup file(s)."
else
    echo "ℹ️  No old backups to delete."
fi

echo "✅ Backup and rotation complete."
