# Lance un conteneur PostgreSQL 16 pour InvoicePay en développement.
# Port 5433 (pour ne pas entrer en conflit avec une éventuelle install locale sur 5432).
# Données persistées dans le volume Docker invoicepay-pgdata.

Write-Output "Lancement du conteneur PostgreSQL InvoicePay..."

# Arrêter le conteneur s'il existait
docker stop invoicepay-postgres 2>$null
docker rm   invoicepay-postgres 2>$null

docker run -d `
  --name invoicepay-postgres `
  -e POSTGRES_USER=invoicepay `
  -e POSTGRES_PASSWORD=invoicepay2026 `
  -e POSTGRES_DB=invoicepay `
  -p 5433:5432 `
  -v invoicepay-pgdata:/var/lib/postgresql/data `
  --restart unless-stopped `
  postgres:16-alpine

Write-Output "Attente demarrage PostgreSQL (10s)..."
Start-Sleep 10

docker exec invoicepay-postgres pg_isready -U invoicepay -d invoicepay
if ($LASTEXITCODE -eq 0) {
    Write-Output "PostgreSQL pret sur le port 5433."
} else {
    Write-Output "PostgreSQL pas encore pret, attendez quelques secondes et reessayez."
}
