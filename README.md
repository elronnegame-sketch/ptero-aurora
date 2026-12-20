# Ptero Aurora

Installation complète de **Pterodactyl** en une commande, avec le thème **Aurora** (fond en dégradé, effet verre dépoli, couleurs personnalisables, panneau admin en sombre).

## Installation

Sur un serveur **Ubuntu 22.04 / 24.04** ou **Debian 11 / 12**, en root :

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/elronnegame-sketch/ptero-aurora/main/install.sh)
```

L'assistant te pose quelques questions (domaine, email, admin, preset du thème) puis installe tout :

| Composant | Détail |
|---|---|
| Base de données | MariaDB + base `panel` et utilisateur dédié (mot de passe généré) |
| Cache / files | Redis |
| PHP | PHP 8.3 + extensions, Composer |
| Serveur web | Nginx + HTTPS Let's Encrypt (Certbot) |
| Front | Node.js 22 + Yarn (compilation du thème) |
| Panel | Pterodactyl (dernière version), cron, worker `pteroq` |
| Wings | Docker + Wings + **node créé et configuré automatiquement** (location, node, ports, `config.yml`) |
| Pare-feu | UFW : 22, 80, 443, 8080, 2022 + ports de jeux |
| Thème | Aurora, preset au choix |

Modes : **1** tout (panel + Wings + thème) · **2** panel + thème · **3** Wings seul · **4** thème seul sur un panel existant.

Les identifiants sont enregistrés dans `/root/ptero-aurora-credentials.txt`.

### Installation sans questions

Toutes les réponses peuvent être passées en variables d'environnement :

```bash
MODE_NUM=1 FQDN=panel.mondomaine.fr EMAIL=moi@mondomaine.fr TIMEZONE=Europe/Paris \
ADMIN_USER=admin ADMIN_FIRST=Admin ADMIN_LAST=Aurora ADMIN_PASS='MotDePasseFort' \
USE_SSL=yes USE_UFW=yes THEME_PRESET=ocean THEME_BUILD=yes \
NODE_NAME=Node-1 LOCATION=fr ALLOC_PORTS=25565-25575 GO=yes \
bash <(curl -fsSL https://raw.githubusercontent.com/elronnegame-sketch/ptero-aurora/main/install.sh)
```

## Personnaliser le thème

### Depuis le panel (recommandé)

**Admin → Thème Aurora** (`/admin/aurora`) :

- nom du panel, logo et image de fond (envoi de fichier ou URL) ;
- presets en un clic, sélecteurs de couleur avec **aperçu en direct** (la page d'admin change de couleur pendant que tu choisis) ;
- arrondis, police Google Fonts, effet verre, admin sombre ;
- CSS personnalisé ;
- case « Recompiler toutes les couleurs » pour appliquer la palette à toute l'interface (~5 min).

Les réglages sont appliqués par un petit service système (`ptero-aurora-panel.path`) qui tourne en root : le serveur web dépose seulement une demande, chaque valeur est revalidée et seules de vraies images situées dans le dossier d'upload sont acceptées. L'état (en attente, en cours, terminé, erreur) s'affiche en haut de la page.

### En ligne de commande

```bash
ptero-aurora config                 # assistant interactif
ptero-aurora preset                 # liste les presets
ptero-aurora preset sunset          # applique un preset
ptero-aurora set ACCENT '#ff4d8d'   # change une option
ptero-aurora set PANEL_NAME 'MonHébergeur'
ptero-aurora set LOGO /root/logo.png  # ou une URL https://
ptero-aurora set BG_IMAGE 'https://exemple.com/fond.jpg'
ptero-aurora show                   # configuration actuelle
```

| Option | Rôle | Exemple |
|---|---|---|
| `PANEL_NAME` | nom du panel (connexion, barre du haut, onglet, admin) | `MonHébergeur` |
| `LOGO` | logo : remplace la mascotte, s'affiche dans la barre du haut, l'admin et l'icône d'onglet | `https://exemple.com/logo.png` ou `/root/logo.png` |
| `ACCENT` | couleur principale (boutons, liens, focus) | `#8b5cf6` |
| `ACCENT_2` | 2e couleur des dégradés | `#22d3ee` |
| `BACKGROUND` | fond de page | `#0b0d17` |
| `SURFACE` | fond des cartes | `#151a2e` |
| `TEXT` | couleur du texte | `#e6e9f5` |
| `RADIUS` | arrondi des coins (px) | `12` |
| `FONT` | police Google Fonts (vide = système) | `Poppins` |
| `BG_IMAGE` | image de fond (URL ou chemin local) | `/root/fond.jpg` |
| `GLASS` | effet verre dépoli | `yes` / `no` |
| `ADMIN_DARK` | thème sombre pour `/admin` | `yes` / `no` |

La config est dans `/etc/ptero-aurora/theme.conf` (modifiable à la main, puis `ptero-aurora apply`).
Ton CSS perso va dans `/etc/ptero-aurora/custom.css`, il est ajouté après le thème.

**Presets :** `midnight` (violet) · `ocean` (bleu) · `emerald` (vert) · `crimson` (rouge) · `sunset` (orange/rose) · `glacier` (nordique).

### Deux modes d'application

- **Complet** (par défaut) : recompile le front du panel avec une palette générée depuis tes couleurs. Toute l'interface change de couleur. Compter 3 à 6 minutes et ~2 Go de RAM (un swap temporaire est ajouté si besoin).
- **`--css-only`** : n'applique que la couche CSS (fond, police, arrondis, verre, dégradés, admin). Instantané, mais les couleurs internes restent celles de Pterodactyl.

`PANEL_NAME`, `LOGO`, `RADIUS`, `FONT`, `BG_IMAGE`, `GLASS` et `ADMIN_DARK` passent toujours en mode CSS seul, sans recompilation.

> Le reCAPTCHA par défaut de Pterodactyl (clé partagée, souvent hors quota) est désactivé à l'installation. Pour le réactiver avec tes propres clés : Admin → Settings → Advanced.

## Après une mise à jour de Pterodactyl

La mise à jour du panel écrase les fichiers modifiés. Il suffit de réappliquer :

```bash
ptero-aurora apply
```

## Mettre à jour Aurora / désinstaller

```bash
ptero-aurora update      # récupère la dernière version d'Aurora et réapplique
ptero-aurora uninstall   # retire le thème et restaure le panel d'origine
```

## Dépannage

- Journal d'installation : `/var/log/ptero-aurora-install.log`
- Journal du thème : `/var/log/ptero-aurora.log`
- Wings : `journalctl -u wings -n 50`
- Le thème n'apparaît pas : vide le cache du navigateur (Ctrl+F5).
- HTTPS : le domaine doit pointer vers l'IP du serveur **avant** l'installation.
