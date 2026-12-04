# Génère l'APK Android (Trusted Web Activity) qui ouvre l'application à l'adresse du tunnel.
# Usage : .\scripts\generer-apk.ps1 -Adresse https://exemple-mots.trycloudflare.com
#
# - La première fois, une nouvelle clé de signature est créée et rangée dans cle\ (ignoré par git).
# - Les fois suivantes, la même clé est réutilisée : l'APK s'installe alors par-dessus l'ancien,
#   sans avoir à le désinstaller. Pensez à augmenter -Version à chaque nouvel APK.
# Le paquet est construit par le service en ligne PWABuilder (Microsoft), qui reçoit l'adresse du tunnel.

param(
  [Parameter(Mandatory = $true)][string]$Adresse,
  [int]$Version = 1
)

$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
$hote = ([Uri]$Adresse).Host
if (-not $hote) { throw "Adresse invalide : $Adresse" }

# 1. Le site doit répondre à travers le tunnel (sinon PWABuilder échoue)
Invoke-WebRequest -Uri "https://$hote/manifest.webmanifest" -UseBasicParsing -TimeoutSec 15 | Out-Null
Write-Host "Le site répond sur https://$hote"

# 2. Options du paquet, à partir du modèle
$options = Get-Content (Join-Path $racine 'options.exemple.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$options.host = $hote
$options.pwaUrl = "https://$hote/"
$options.fullScopeUrl = "https://$hote/"
$options.webManifestUrl = "https://$hote/manifest.webmanifest"
$options.iconUrl = "https://$hote/icon-512.png"
$options.maskableIconUrl = "https://$hote/icon-512.png"
$options.appVersionCode = $Version
$options.appVersion = "1.0.$($Version - 1)"

# 3. Clé de signature : on réutilise celle de cle\ si elle existe
$dossierCle = Join-Path $racine 'cle'
$keystore = Join-Path $dossierCle 'signing.keystore'
$infos = Join-Path $dossierCle 'signing-key-info.txt'
if ((Test-Path $keystore) -and (Test-Path $infos)) {
  $texte = Get-Content $infos -Raw
  function Lire-Valeur($nom) { if ($texte -match "$nom\s*:\s*(.+)") { return $Matches[1].Trim() } else { throw "« $nom » absent de $infos" } }
  $options.signingMode = 'mine'
  $options.signing.file = 'data:application/octet-stream;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($keystore))
  $options.signing.alias = Lire-Valeur 'Key alias'
  $options.signing.storePassword = Lire-Valeur 'Key store password'
  $options.signing.keyPassword = Lire-Valeur 'Key password'
  Write-Host "Clé existante réutilisée (cle\signing.keystore)."
} else {
  Write-Host "Aucune clé dans cle\ : une nouvelle clé va être créée."
}

$corps = Join-Path $env:TEMP 'roadsplanner-options.json'
[IO.File]::WriteAllText($corps, ($options | ConvertTo-Json -Depth 10), (New-Object Text.UTF8Encoding $false))

# 4. Construction du paquet par PWABuilder (1 à 2 minutes)
$zip = Join-Path $racine 'roadsplanner-android.zip'
Write-Host "Construction de l'APK (1 à 2 minutes)..."
try {
  Invoke-WebRequest -Uri 'https://pwabuilder-cloudapk.azurewebsites.net/generateAppPackage' -Method Post `
    -ContentType 'application/json' -InFile $corps -OutFile $zip -UseBasicParsing -TimeoutSec 600
} finally {
  Remove-Item $corps -ErrorAction SilentlyContinue   # contient les mots de passe de la clé
}

# 5. Décompression dans paquet\
$paquet = Join-Path $racine 'paquet'
if (Test-Path $paquet) { Remove-Item $paquet -Recurse -Force }
Expand-Archive -Path $zip -DestinationPath $paquet

# 6. Première fois : on range la nouvelle clé dans cle\ pour les prochains APK
if (-not (Test-Path $keystore)) {
  New-Item -ItemType Directory -Force $dossierCle | Out-Null
  Copy-Item (Join-Path $paquet 'signing.keystore') $keystore
  Copy-Item (Join-Path $paquet 'signing-key-info.txt') $infos
  Write-Host "Nouvelle clé rangée dans cle\ : gardez ce dossier, ne le publiez jamais." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "APK prêt : $(Join-Path $paquet 'RoadsPlanner.apk')" -ForegroundColor Green
Write-Host "Étape suivante : copier paquet\assetlinks.json dans roadsplanner\public\.well-known\assetlinks.json"
Write-Host "puis relancer l'application (voir le README, « 6. Relier l'APK au site »)."
