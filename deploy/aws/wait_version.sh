#!/bin/bash
# Attend que <url>/health, vu depuis Internet en HTTPS, renvoie la version du
# commit teste par la CI (GITHUB_SHA). Utilise par les jobs de deploiement.
#
#   bash deploy/aws/wait_version.sh https://staging.1-2-3-4.sslip.io
set -euo pipefail

URL="${1:?URL manquante : variable STAGING_URL ou PRODUCTION_URL}"
expected="${GITHUB_SHA:0:7}"

for attempt in $(seq 1 40); do
  version=$(curl --silent --max-time 10 "$URL/health" | sed -n 's/.*"version":"\([0-9a-f]*\)".*/\1/p' || true)
  if [ "$version" = "$expected" ]; then
    echo "OK : $URL sert $version"
    echo "Deploye : $URL (commit $version)" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
    exit 0
  fi
  echo "Tentative $attempt/40 : version en ligne = ${version:-indisponible}"
  sleep 15
done
echo "::error::$URL ne sert pas $expected apres 10 minutes"
exit 1
