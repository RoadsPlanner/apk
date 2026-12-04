# RoadsPlanner — APK Android

Ce dépôt contient de quoi **fabriquer l'APK Android de RoadsPlanner** et le faire fonctionner depuis son propre ordinateur, grâce à un tunnel Cloudflare.

Le code de l'application elle-même est dans le dépôt [RoadsPlanner/roadsplanner](https://github.com/RoadsPlanner/roadsplanner). Ici, il n'y a que la partie APK :

| Fichier | Rôle |
|---|---|
| `scripts/lancer-tunnel.ps1` | Ouvre un tunnel Cloudflare vers l'application lancée sur le PC et affiche son adresse publique. |
| `scripts/generer-apk.ps1` | Fabrique l'APK qui ouvre l'application à l'adresse du tunnel, en réutilisant toujours la même clé de signature. |
| `options.exemple.json` | Réglages de l'APK (nom, couleurs, icône, identifiant `fr.roadsplanner.app`…). Le script remplace l'adresse tout seul. |

L'APK lui-même, la clé de signature et ses mots de passe **ne sont pas dans ce dépôt** : chacun les génère chez soi (voir plus bas pourquoi).

---

## Comment ça marche

```
Téléphone ──► APK RoadsPlanner ──► https://xxxx.trycloudflare.com ──► tunnel Cloudflare
                                                                         │
                                         PC ◄────────────────────────────┘
                                         ├── application Next.js (port 3001)
                                         └── base PostgreSQL (Docker)
```

- L'APK n'est **pas une application autonome** : c'est une fenêtre Chrome plein écran (Trusted Web Activity) qui ouvre le site RoadsPlanner.
- Le site tourne **sur le PC** de celui qui l'a lancé, avec sa base de données dans Docker.
- Le **tunnel Cloudflare** donne à ce PC une adresse publique en `https://…trycloudflare.com`, joignable depuis n'importe quel téléphone.

Tout le reste du document découle de ce schéma : si un maillon de la chaîne s'arrête, l'application ne marche plus sur le téléphone.

---

## Pourquoi l'application s'arrête ou ne marche pas

| Symptôme sur le téléphone | Cause | Que faire |
|---|---|---|
| Page blanche, « Ce site est inaccessible » ou erreur 530 / 1033 | Le **PC est éteint ou en veille**, ou l'une des trois briques (Docker, l'application, le tunnel) est arrêtée. | Rallumer le PC, puis refaire les étapes 2 et 4. Empêcher la mise en veille pendant les tests. |
| L'application marchait hier, plus aujourd'hui, alors que tout tourne | L'**adresse du tunnel a changé**. Un tunnel « rapide » reçoit une nouvelle adresse à **chaque redémarrage**, et Cloudflare peut aussi le couper de son côté (message « Tunnel not found » dans `tunnel.log`). L'APK, lui, pointe toujours vers l'ancienne adresse. | Relancer le tunnel, puis regénérer l'APK avec la nouvelle adresse (étape 8). |
| Une barre d'adresse Chrome apparaît en haut de l'application | Le site ne sert pas le fichier `assetlinks.json` qui prouve que l'APK et le site vont ensemble. | Faire l'étape 6, puis relancer l'application. |
| « Application non installée » ou installation bloquée | Une **ancienne version signée avec une autre clé** est encore sur le téléphone, ou la protection du téléphone (par exemple le « Blocage automatique » de Samsung) refuse les APK hors Play Store. | Désinstaller complètement l'ancienne version, désactiver le blocage le temps de l'installation, ou installer l'application depuis Chrome (étape 7). |
| Rien ne marche depuis l'extérieur de l'IUT avec le serveur de l'IUT | Le serveur de l'IUT n'est joignable que depuis le réseau de l'école et son certificat HTTPS n'est pas reconnu par les téléphones. | C'est pour ça qu'on passe par un tunnel Cloudflare sur son propre PC. |

En résumé : **tant que l'application tourne sur un PC personnel, ce PC doit rester allumé, et le tunnel ouvert**. Dès que le tunnel redémarre, il faut un nouvel APK.

---

## Mettre en place chez soi

Tout se fait sous **Windows**, dans PowerShell.

### 1. Prérequis

- [Node.js](https://nodejs.org/) **22.18 ou plus récent**
- [Docker Desktop](https://www.docker.com/products/docker-desktop/) (lancé)
- [Git](https://git-scm.com/)
- Une connexion internet (le tunnel et la fabrication de l'APK passent par internet)

Si Windows refuse de lancer les scripts `.ps1`, lancez-les ainsi :

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\lancer-tunnel.ps1
```

### 2. Lancer l'application RoadsPlanner

Dans un dossier à part (pas dans ce dépôt) :

```powershell
git clone -b R2 https://github.com/RoadsPlanner/roadsplanner.git
cd roadsplanner
copy .env.example .env
npm install
npm run db:up        # démarre PostgreSQL dans Docker
npm run db:migrate   # crée les tables
npm run build
npm start -- -p 3001
```

Vérifiez que http://localhost:3001 s'ouvre dans le navigateur, puis **laissez cette fenêtre ouverte**.

### 3. Télécharger cloudflared

1. Téléchargez `cloudflared-windows-amd64.exe` depuis la page officielle : https://github.com/cloudflare/cloudflared/releases/latest
2. Renommez-le en `cloudflared.exe`.
3. Placez-le **à la racine de ce dépôt** (il est ignoré par git).

Pas besoin de compte Cloudflare : on utilise un tunnel « rapide », gratuit et anonyme.

### 4. Ouvrir le tunnel

Dans une deuxième fenêtre PowerShell, à la racine de ce dépôt :

```powershell
.\scripts\lancer-tunnel.ps1
```

Le script vérifie que l'application répond sur le port 3001, ouvre le tunnel et affiche en vert :

```
Adresse du tunnel : https://exemple-de-mots.trycloudflare.com
```

- **Laissez cette fenêtre ouverte** : la fermer coupe le tunnel.
- Attendez 30 à 60 secondes avant d'ouvrir l'adresse : le temps qu'elle soit connue sur internet.
- Le journal complet est dans `tunnel.log`.
- Autre port : `.\scripts\lancer-tunnel.ps1 -Port 3000`.

À ce stade, l'application marche déjà sur n'importe quel téléphone, dans le navigateur, à cette adresse.

### 5. Générer l'APK

Dans une troisième fenêtre, avec l'adresse affichée à l'étape 4 :

```powershell
.\scripts\generer-apk.ps1 -Adresse https://exemple-de-mots.trycloudflare.com
```

Le script :

1. vérifie que le site répond à travers le tunnel ;
2. remplit les réglages à partir de `options.exemple.json` ;
3. envoie la demande au service en ligne **PWABuilder**, qui construit l'APK (1 à 2 minutes) ;
4. décompresse le résultat dans `paquet\` : `RoadsPlanner.apk`, le fichier `.aab` (pour le Play Store) et `assetlinks.json`.

**La première fois**, une clé de signature est créée et rangée dans `cle\`. Les fois suivantes, le script la réutilise. **Gardez ce dossier précieusement** : sans lui, un nouvel APK ne pourra pas s'installer par-dessus l'ancien.

### 6. Relier l'APK au site

Pour que l'application s'ouvre en plein écran, sans barre d'adresse, le site doit servir le fichier `assetlinks.json` généré avec l'APK :

```powershell
mkdir ..\roadsplanner\public\.well-known -Force
copy paquet\assetlinks.json ..\roadsplanner\public\.well-known\assetlinks.json
```

(adaptez le chemin vers votre dossier `roadsplanner`), puis **arrêtez et relancez** l'application (`Ctrl+C` puis `npm start -- -p 3001`).

Vérification : `https://<adresse-du-tunnel>/.well-known/assetlinks.json` doit s'ouvrir.

Ce fichier ne contient que l'empreinte publique de la clé : il ne change pas tant que vous gardez la même clé.

### 7. Installer sur le téléphone

**Android avec l'APK**

1. Envoyez `paquet\RoadsPlanner.apk` sur le téléphone (câble, Drive, messagerie…).
2. Ouvrez-le et autorisez l'installation d'applications « de sources inconnues » quand le téléphone le demande.
3. Si l'installation est refusée, voir le tableau « Pourquoi l'application s'arrête ou ne marche pas ».

**Android sans APK**

Ouvrez l'adresse du tunnel dans Chrome, puis menu ⋮ → « Ajouter à l'écran d'accueil » (ou « Installer l'application »).

**iPhone**

Il n'existe pas d'APK pour iPhone. Ouvrez l'adresse du tunnel dans **Safari**, puis Partager → « Sur l'écran d'accueil ». Une vraie application iPhone demanderait un Mac et un compte développeur Apple payant.

### 8. Quand l'adresse du tunnel change

À chaque redémarrage du tunnel (PC redémarré, fenêtre fermée, tunnel coupé par Cloudflare), l'adresse change et l'APK installé ne marche plus. Il faut alors :

1. relancer l'application (étape 2, sans refaire `npm install` ni `build`) et le tunnel (étape 4) ;
2. regénérer l'APK avec la nouvelle adresse et un **numéro de version plus grand** :

   ```powershell
   .\scripts\generer-apk.ps1 -Adresse https://nouvelle-adresse.trycloudflare.com -Version 2
   ```

   (puis `-Version 3`, `-Version 4`… à chaque fois) ;
3. installer le nouvel APK : grâce à la même clé, il **remplace l'ancien sans le désinstaller**. `assetlinks.json` ne change pas.

Ceux qui utilisent l'application depuis le navigateur ou l'écran d'accueil n'ont besoin que de la nouvelle adresse.

---

## Sécurité

- **Ne publiez jamais le dossier `cle\`** (ni `signing.keystore`, ni `signing-key-info.txt`) : avec, n'importe qui pourrait signer une fausse mise à jour de l'application. Le `.gitignore` les exclut déjà.
- Les APK et `paquet\` ne sont pas versionnés : ils dépendent d'une adresse de tunnel précise et se regénèrent en deux minutes.
- L'adresse du tunnel est **publique** : toute personne qui la connaît peut ouvrir l'application. Ne la partagez qu'avec les testeurs, et fermez le tunnel quand vous avez fini.
- Le service PWABuilder reçoit l'adresse du tunnel et, à partir du deuxième APK, la clé et ses mots de passe pour signer le paquet. Le script efface le fichier de demande après l'envoi.

---

## Limites et pistes

Le tunnel rapide convient pour une démonstration ou des tests entre nous, pas pour un usage permanent :

- le PC doit rester allumé ;
- l'adresse change à chaque redémarrage, donc un nouvel APK à chaque fois.

Pour que l'application marche en continu, il faudrait l'héberger sur un serveur toujours allumé avec une adresse fixe et un certificat HTTPS reconnu : le serveur de l'IUT avec un vrai certificat, un hébergeur en ligne, ou un tunnel Cloudflare « nommé » attaché à un nom de domaine. L'APK n'aurait alors plus besoin d'être regénéré.
