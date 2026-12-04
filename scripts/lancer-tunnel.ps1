# Ouvre un tunnel Cloudflare temporaire vers l'application lancée en local.
# Usage : .\scripts\lancer-tunnel.ps1            (port 3001 par défaut)
#         .\scripts\lancer-tunnel.ps1 -Port 3000
# Laissez cette fenêtre ouverte : fermer la fenêtre ferme le tunnel.

param([int]$Port = 3001)

$racine = Split-Path -Parent $PSScriptRoot
$cloudflared = Join-Path $racine 'cloudflared.exe'
if (-not (Test-Path $cloudflared)) {
  Write-Host "cloudflared.exe introuvable dans $racine." -ForegroundColor Red
  Write-Host "Téléchargez cloudflared-windows-amd64.exe depuis https://github.com/cloudflare/cloudflared/releases/latest"
  Write-Host "puis renommez-le en cloudflared.exe et placez-le à la racine de ce dépôt."
  exit 1
}

# Vérifie que l'application répond avant d'ouvrir le tunnel
try {
  Invoke-WebRequest -Uri "http://localhost:$Port/connexion" -UseBasicParsing -TimeoutSec 5 | Out-Null
} catch {
  Write-Host "Rien ne répond sur http://localhost:$Port : lancez d'abord l'application (voir le README)." -ForegroundColor Red
  exit 1
}

$journal = Join-Path $racine 'tunnel.log'
Write-Host "Ouverture du tunnel vers http://localhost:$Port ..."
Write-Host "L'adresse publique s'affiche ci-dessous (ligne en https://...trycloudflare.com)."
Write-Host "Gardez cette fenêtre ouverte pendant toute la durée des tests." -ForegroundColor Yellow
& $cloudflared tunnel --url "http://localhost:$Port" --no-autoupdate 2>&1 | Tee-Object -FilePath $journal | ForEach-Object {
  $ligne = "$_"
  if ($ligne -match 'https://[a-z0-9-]+\.trycloudflare\.com') {
    Write-Host ""
    Write-Host "Adresse du tunnel : $($Matches[0])" -ForegroundColor Green
    Write-Host ""
  }
}
