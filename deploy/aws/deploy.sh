#!/bin/bash
# Deploie UN environnement d'InvoicePay sur l'instance EC2.
# Lance par la CI via AWS Systems Manager (aucun acces SSH), en root :
#
#   bash deploy/aws/deploy.sh <staging|production> <image ECR:tag> <version>
#
# 1. au premier passage, genere les secrets de l'environnement sur l'instance ;
# 2. telecharge l'image validee par la CI depuis ECR ;
# 3. sauvegarde la base avant la mise a jour ;
# 4. redemarre les conteneurs, puis Caddy (HTTPS) ;
# 5. attend que /health renvoie la version deployee.
set -euo pipefail

ENVIRONMENT="${1:?environnement manquant (staging|production)}"
IMAGE="${2:?image manquante}"
VERSION="${3:?version manquante}"

case "$ENVIRONMENT" in
  staging)    API_PORT=8081 ;;
  production) API_PORT=8080 ;;
  *) echo "Environnement inconnu : $ENVIRONMENT" >&2; exit 2 ;;
esac

ROOT=/opt/invoicepay
HERE="$(cd "$(dirname "$0")" && pwd)"
ENV_FILE="$ROOT/env/$ENVIRONMENT.env"
PROXY_ENV="$ROOT/env/proxy.env"
umask 077

# 1. Secrets propres a l'environnement, crees une seule fois, lisibles par root seul
if [ ! -f "$ENV_FILE" ]; then
  {
    echo "POSTGRES_USER=invoicepay"
    echo "POSTGRES_DB=invoicepay"
    echo "POSTGRES_PASSWORD=$(openssl rand -hex 24)"
    echo "JWT_SECRET_KEY=$(openssl rand -hex 32)"
  } > "$ENV_FILE"
  echo "Secrets generes pour $ENVIRONMENT"
fi

# Reglages de l'application (PayPal sandbox, SMTP...) : parametres SSM
# /invoicepay/<environnement>/<NOM> (SecureString), reecrits a chaque
# deploiement. Un parametre absent = valeur par defaut de config.py.
APP_ENV_FILE="$ROOT/env/$ENVIRONMENT.app.env"
region_imds() {
  local t
  t=$(curl -fsS -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
  curl -fsS -H "X-aws-ec2-metadata-token: $t" http://169.254.169.254/latest/meta-data/placement/region
}
aws ssm get-parameters-by-path --region "$(region_imds)" --path "/invoicepay/$ENVIRONMENT" \
  --with-decryption --query 'Parameters[].[Name,Value]' --output text \
  | while IFS=$'\t' read -r name value; do
      [ -n "$name" ] && printf '%s=%s\n' "${name##*/}" "$value"
    done > "$APP_ENV_FILE.tmp"
mv "$APP_ENV_FILE.tmp" "$APP_ENV_FILE"
echo "Reglages application : $(wc -l < "$APP_ENV_FILE") parametre(s) SSM pour $ENVIRONMENT"

# Noms d'hote HTTPS : <prefixe>.<ip-avec-tirets>.sslip.io (aucun domaine a acheter).
# Pour un vrai domaine, modifier proxy.env sur l'instance.
if [ ! -f "$PROXY_ENV" ]; then
  token=$(curl -fsS -X PUT http://169.254.169.254/latest/api/token \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
  ip=$(curl -fsS -H "X-aws-ec2-metadata-token: $token" \
    http://169.254.169.254/latest/meta-data/public-ipv4)
  dashed=${ip//./-}
  {
    echo "STAGING_HOST=staging.$dashed.sslip.io"
    echo "PRODUCTION_HOST=api.$dashed.sslip.io"
  } > "$PROXY_ENV"
fi

# 2. Image du commit valide par la CI (droits de lecture ECR : role de l'instance)
registry="${IMAGE%%/*}"
region=$(echo "$registry" | cut -d. -f4)
aws ecr get-login-password --region "$region" \
  | docker login --username AWS --password-stdin "$registry" > /dev/null
docker pull --quiet "$IMAGE"

# Adresse publique de cet environnement (liens des e-mails, retour PayPal)
host_var="$( [ "$ENVIRONMENT" = staging ] && echo STAGING_HOST || echo PRODUCTION_HOST )"
PUBLIC_URL="https://$(sed -n "s/^$host_var=//p" "$PROXY_ENV")"

export API_IMAGE="$IMAGE" APP_VERSION="$VERSION" API_PORT PUBLIC_URL APP_ENV_FILE
export BACKUP_DIR="$ROOT/backups/$ENVIRONMENT"
install -d -m 700 "$BACKUP_DIR"
compose=(docker compose -p "invoicepay-$ENVIRONMENT" -f "$HERE/docker-compose.aws.yml" --env-file "$ENV_FILE")

# 3. Sauvegarde avant mise a jour (si la base existe deja)
if [ -n "$("${compose[@]}" ps --status running -q db)" ]; then
  echo "Sauvegarde de la base $ENVIRONMENT avant mise a jour"
  "${compose[@]}" run --rm --no-deps --entrypoint sh backup /scripts/backup_db.sh
  # Mise a niveau du schema sans perte (backend/app/db_migrate.py) avec la
  # NOUVELLE image ; en cas d'ecart non corrigeable, on s'arrete ici et
  # l'ancienne version continue de tourner.
  echo "Mise a niveau du schema de la base $ENVIRONMENT"
  "${compose[@]}" run --rm --no-deps api python -m app.db_migrate
fi

# 4. Mise a jour des conteneurs, puis du proxy HTTPS
"${compose[@]}" up -d --remove-orphans
proxy=(docker compose -p invoicepay-proxy -f "$HERE/docker-compose.proxy.yml" --env-file "$PROXY_ENV")
"${proxy[@]}" up -d
"${proxy[@]}" exec -T caddy caddy reload --config /etc/caddy/Caddyfile > /dev/null

# 5. Verification locale de la version servie
for attempt in $(seq 1 30); do
  served=$(curl -fsS --max-time 5 "http://127.0.0.1:$API_PORT/health" 2>/dev/null \
    | sed -n 's/.*"version":"\([0-9a-f]*\)".*/\1/p' || true)
  if [ "$served" = "${VERSION:0:7}" ]; then
    echo "OK : $ENVIRONMENT sert la version $served"
    docker image prune -f > /dev/null    # libere le disque (anciennes images)
    exit 0
  fi
  sleep 3
done
echo "ECHEC : $ENVIRONMENT ne sert pas la version ${VERSION:0:7}" >&2
"${compose[@]}" logs --tail 50 api >&2
exit 1
