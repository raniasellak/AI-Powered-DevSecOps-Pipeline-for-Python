#!/bin/bash
# Lance deploy.sh sur l'instance EC2 via AWS Systems Manager (Run Command)
# depuis la CI, puis attend le resultat et affiche la sortie.
# Aucun port SSH ouvert, aucune cle SSH : le role OIDC de la CI n'a le droit
# d'executer des commandes que sur CETTE instance.
#
#   EC2_INSTANCE_ID=i-... bash deploy/aws/ssm_deploy.sh <staging|production> <image>
set -euo pipefail

ENVIRONMENT="${1:?environnement manquant}"
IMAGE="${2:?image manquante}"
: "${EC2_INSTANCE_ID:?variable EC2_INSTANCE_ID manquante}"
: "${GITHUB_SHA:?GITHUB_SHA manquant}"

# Sur l'instance : place le depot sur le commit deploye, puis lance deploy.sh
script=$(cat <<SCRIPT
set -euo pipefail
cd /opt/invoicepay/repo
git fetch --quiet --depth 1 origin $GITHUB_SHA
git checkout --quiet --force FETCH_HEAD
bash deploy/aws/deploy.sh $ENVIRONMENT $IMAGE $GITHUB_SHA
SCRIPT
)
params=$(jq -n --arg s "$script" '{commands: [$s], executionTimeout: ["900"]}')

command_id=$(aws ssm send-command \
  --instance-ids "$EC2_INSTANCE_ID" \
  --document-name AWS-RunShellScript \
  --comment "InvoicePay $ENVIRONMENT ${GITHUB_SHA:0:7}" \
  --parameters "$params" \
  --query Command.CommandId --output text)
echo "Commande SSM $command_id envoyee a $EC2_INSTANCE_ID"

for attempt in $(seq 1 90); do
  sleep 10
  status=$(aws ssm get-command-invocation --command-id "$command_id" \
    --instance-id "$EC2_INSTANCE_ID" --query Status --output text 2>/dev/null || echo Pending)
  case "$status" in
    Pending|InProgress|Delayed) echo "Tentative $attempt/90 : $status" ;;
    *)
      aws ssm get-command-invocation --command-id "$command_id" \
        --instance-id "$EC2_INSTANCE_ID" \
        --query '[StandardOutputContent, StandardErrorContent]' --output text
      if [ "$status" = "Success" ]; then
        echo "Deploiement $ENVIRONMENT termine"
        exit 0
      fi
      echo "::error::Deploiement $ENVIRONMENT en echec sur EC2 (statut SSM : $status)"
      exit 1
      ;;
  esac
done
echo "::error::Le deploiement $ENVIRONMENT n'a pas fini en 15 minutes"
exit 1
