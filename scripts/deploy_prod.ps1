<#
.SYNOPSIS
  Déploie la PRODUCTION locale d'InvoicePay (docker-compose.prod.yml).

.DESCRIPTION
  Même règle que la pipeline : on ne met en production que du code qui a
  passé TOUS les contrôles de sécurité. Le script :
    1. refuse s'il y a des modifications non commitées ;
    2. vérifie sur GitHub que la pipeline « P3 – DevSecOps Pipeline » est
       verte pour le commit courant (tests, Bandit, Checkov, ZAP) ;
    3. sauvegarde la base de production avant de la mettre à jour ;
    4. reconstruit et redémarre les conteneurs ;
    5. attend que /health renvoie la version du commit déployé.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\deploy_prod.ps1
#>
param(
    [string]$Repo = "raniasellak/AI-Powered-DevSecOps-Pipeline-for-Python",
    [string]$Workflow = "P3 – DevSecOps Pipeline",
    [switch]$SkipPipelineCheck   # à n'utiliser qu'en cas d'urgence, et à justifier
)

$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
$compose = @("compose", "-f", "docker-compose.prod.yml", "--env-file", ".env.prod")

if (-not (Test-Path ".env.prod")) {
    throw "Fichier .env.prod introuvable : copier .env.prod.example et remplir les secrets."
}

# 1. Arbre de travail propre : on déploie exactement un commit connu
if (git status --porcelain) {
    throw "Modifications non commitées : committer ou annuler avant de déployer."
}
$sha = (git rev-parse HEAD).Trim()
$short = $sha.Substring(0, 7)
Write-Host "Commit à déployer : $short"

# 2. La pipeline doit être verte pour ce commit
if (-not $SkipPipelineCheck) {
    $runs = Invoke-RestMethod "https://api.github.com/repos/$Repo/actions/runs?head_sha=$sha"
    $run = $runs.workflow_runs | Where-Object { $_.name -eq $Workflow } | Select-Object -First 1
    if (-not $run) { throw "Aucun run de la pipeline pour $short : pousser le commit d'abord." }
    if ($run.status -ne "completed") { throw "Pipeline encore en cours pour $short : réessayer plus tard." }
    if ($run.conclusion -ne "success") { throw "Pipeline en échec ($($run.conclusion)) pour $short : déploiement refusé." }
    Write-Host "Pipeline verte : $($run.html_url)"
} else {
    Write-Warning "Vérification de la pipeline IGNORÉE (-SkipPipelineCheck)"
}

# 3. Sauvegarde avant mise à jour (si la base tourne déjà)
$dbRunning = docker @compose ps --status running --services 2>$null | Select-String -SimpleMatch "db"
if ($dbRunning) {
    Write-Host "Sauvegarde avant déploiement…"
    docker @compose run --rm --no-deps --entrypoint sh backup /scripts/backup_db.sh
    if ($LASTEXITCODE -ne 0) { throw "Sauvegarde échouée : déploiement annulé." }
}

# 4. Construction et redémarrage
$env:APP_VERSION = $short
docker @compose up -d --build
if ($LASTEXITCODE -ne 0) { throw "docker compose up a échoué." }

# 5. Vérification : l'API doit servir ce commit
$port = (Select-String -Path ".env.prod" -Pattern "^API_PORT=(\d+)").Matches.Groups[1].Value
if (-not $port) { $port = "8080" }
for ($i = 1; $i -le 30; $i++) {
    try {
        $health = Invoke-RestMethod "http://127.0.0.1:$port/health" -TimeoutSec 5
        if ($health.version -eq $short) {
            Write-Host "Production à jour : http://127.0.0.1:$port (version $short)"
            exit 0
        }
    } catch { }
    Start-Sleep -Seconds 2
}
throw "L'API ne répond pas avec la version $short après 60 secondes : voir 'docker compose -f docker-compose.prod.yml logs api'."
