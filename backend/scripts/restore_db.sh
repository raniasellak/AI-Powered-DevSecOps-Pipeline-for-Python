#!/bin/sh
# Restauration d'une sauvegarde InvoicePay dans une base PostgreSQL (P3).
#
# Usage : TARGET_DATABASE_URL=postgresql://... sh restore_db.sh <fichier.dump>
#
# - vérifie l'empreinte SHA-256 avant toute restauration ;
# - --clean --if-exists : remplace les objets existants de la base cible ;
# - --exit-on-error : la moindre erreur arrête la restauration (pas de base
#   à moitié restaurée qui passerait pour bonne).
set -eu

file="${1:?Fichier de sauvegarde manquant}"
: "${TARGET_DATABASE_URL:?TARGET_DATABASE_URL manquante}"

if [ -f "$file.sha256" ]; then
  expected=$(cat "$file.sha256")
  actual=$(sha256sum "$file" | awk '{print $1}')
  if [ "$expected" != "$actual" ]; then
    echo "ERREUR : empreinte SHA-256 différente, sauvegarde corrompue ou modifiée" >&2
    exit 1
  fi
  echo "Empreinte SHA-256 vérifiée"
else
  echo "ERREUR : fichier $file.sha256 introuvable" >&2
  exit 1
fi

pg_restore --clean --if-exists --no-owner --no-privileges --exit-on-error \
  --dbname="$TARGET_DATABASE_URL" "$file"

echo "Restauration terminée depuis $file"
