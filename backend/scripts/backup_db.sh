#!/bin/sh
# Sauvegarde de la base PostgreSQL d'InvoicePay (P3).
#
# Usage : DATABASE_URL=postgresql://... BACKUP_DIR=./backups sh backup_db.sh
#
# - format « custom » de pg_dump (-Fc) : compressé, restaurable table par table ;
# - fichier nommé avec la date UTC ; une empreinte SHA-256 est écrite à côté
#   pour détecter une sauvegarde corrompue ou modifiée avant de la restaurer ;
# - rotation : on garde les BACKUP_KEEP dernières sauvegardes (7 par défaut).
set -eu

: "${DATABASE_URL:?DATABASE_URL manquante}"
BACKUP_DIR="${BACKUP_DIR:-./backups}"
BACKUP_KEEP="${BACKUP_KEEP:-7}"

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"   # les sauvegardes contiennent des données personnelles
umask 077

stamp=$(date -u +%Y%m%dT%H%M%SZ)
file="$BACKUP_DIR/invoicepay_$stamp.dump"

pg_dump --format=custom --no-owner --no-privileges --dbname="$DATABASE_URL" --file="$file"
sha256sum "$file" | awk '{print $1}' > "$file.sha256"

# rotation : supprime les plus anciennes au-delà de BACKUP_KEEP
ls -1t "$BACKUP_DIR"/invoicepay_*.dump 2>/dev/null | tail -n +"$((BACKUP_KEEP + 1))" | while read -r old; do
  rm -f "$old" "$old.sha256"
done

echo "Sauvegarde créée : $file ($(wc -c < "$file") octets)"
