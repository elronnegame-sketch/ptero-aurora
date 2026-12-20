#!/usr/bin/env bash
# =============================================================================
#  Ptero Aurora — installation complète de Pterodactyl + thème Aurora
#
#  Installe : MariaDB, Redis, PHP 8.3, Composer, Nginx, Certbot (SSL),
#             Node.js 20 + Yarn, Pterodactyl Panel, Docker, Wings,
#             puis configure automatiquement le node (location, node,
#             allocations, config.yml) et applique le thème Aurora.
#
#  Usage :  bash <(curl -fsSL https://raw.githubusercontent.com/elronnegame-sketch/ptero-aurora/main/install.sh)
#
#  Systèmes supportés : Ubuntu 22.04 / 24.04, Debian 11 / 12
# =============================================================================
set -Eeuo pipefail

# Certains shells root (su sans "-") n'ont pas /usr/local/bin dans le PATH :
# Composer, Wings et ptero-aurora y sont installés.
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"
# Évite les avertissements "perl: Setting locale failed" si la locale n'est pas générée.
export LC_ALL=C.UTF-8 LANG=C.UTF-8

# ---------------------------------------------------------------- réglages ---
REPO="${AURORA_REPO:-elronnegame-sketch/ptero-aurora}"
BRANCH="${AURORA_BRANCH:-main}"
AURORA_DIR="/opt/ptero-aurora"
PANEL_DIR="/var/www/pterodactyl"
PHP_VER="8.3"
NODE_MAJOR="22"   # le panel récent exige Node >= 22
LOG_FILE="/var/log/ptero-aurora-install.log"
CRED_FILE="/root/ptero-aurora-credentials.txt"

# ---------------------------------------------------------------- affichage --
C_RESET=$'\e[0m'; C_BOLD=$'\e[1m'; C_DIM=$'\e[2m'
C_VIOLET=$'\e[38;5;141m'; C_CYAN=$'\e[38;5;81m'; C_GREEN=$'\e[38;5;114m'
C_YELLOW=$'\e[38;5;221m'; C_RED=$'\e[38;5;203m'

info()  { echo -e "${C_CYAN}➜${C_RESET} $*"; }
ok()    { echo -e "${C_GREEN}✔${C_RESET} $*"; }
warn()  { echo -e "${C_YELLOW}⚠${C_RESET} $*"; }
die()   { echo -e "${C_RED}✖ $*${C_RESET}" >&2; echo -e "${C_DIM}Journal complet : ${LOG_FILE}${C_RESET}" >&2; exit 1; }
step()  { echo; echo -e "${C_VIOLET}${C_BOLD}━━ $* ${C_RESET}"; }

# Dans un sous-shell $(…) on sort sans message : l'erreur remonte au shell principal
# qui l'affiche une seule fois.
on_err() {
  local code=$? line="$1" cmd="$2"
  (( BASH_SUBSHELL > 0 )) && exit "$code"
  if [[ "$cmd" == *'"$@"'* ]]; then
    echo -e "${C_DIM}--- 15 dernières lignes du journal ---${C_RESET}" >&2
    tail -n 15 "$LOG_FILE" >&2 || true
  fi
  die "Erreur à la ligne ${line} (commande : ${cmd})"
}
trap 'on_err $LINENO "$BASH_COMMAND"' ERR
export COMPOSER_ALLOW_SUPERUSER=1

# Exécute une commande en envoyant sa sortie dans le journal.
run() { "$@" >>"$LOG_FILE" 2>&1; }

# Lecture depuis le terminal même si le script est lancé via un pipe.
TTY="/dev/tty"
ask() {            # ask VAR "Question" "défaut"
  local __var="$1" __q="$2" __def="${3:-}" __ans=""
  if [[ -n "${!__var:-}" ]]; then return; fi           # déjà fourni par variable d'env
  if [[ -n "$__def" ]]; then
    read -rp "$(echo -e "${C_BOLD}?${C_RESET} ${__q} ${C_DIM}[${__def}]${C_RESET} : ")" __ans <"$TTY" || true
  else
    read -rp "$(echo -e "${C_BOLD}?${C_RESET} ${__q} : ")" __ans <"$TTY" || true
  fi
  printf -v "$__var" '%s' "${__ans:-$__def}"
}
ask_secret() {     # ask_secret VAR "Question"  (vide = générer)
  local __var="$1" __q="$2" __ans=""
  if [[ -n "${!__var:-}" ]]; then return; fi
  read -rsp "$(echo -e "${C_BOLD}?${C_RESET} ${__q} ${C_DIM}[vide = généré]${C_RESET} : ")" __ans <"$TTY" || true
  echo
  printf -v "$__var" '%s' "${__ans:-$(gen_pass 20)}"
}
ask_yn() {         # ask_yn VAR "Question" o|n
  local __var="$1" __q="$2" __def="${3:-o}" __ans=""
  if [[ -n "${!__var:-}" ]]; then return; fi
  read -rp "$(echo -e "${C_BOLD}?${C_RESET} ${__q} ${C_DIM}[${__def}]${C_RESET} : ")" __ans <"$TTY" || true
  __ans="${__ans:-$__def}"
  case "${__ans,,}" in o|oui|y|yes) printf -v "$__var" 'yes' ;; *) printf -v "$__var" 'no' ;; esac
}

# Lit un nombre fini d'octets (pas de "broken pipe" avec pipefail).
gen_pass() {
  local n="${1:-24}" s=""
  while (( ${#s} < n )); do s+="$(head -c 256 /dev/urandom | tr -dc 'A-Za-z0-9')"; done
  printf '%s' "${s:0:n}"
}
is_ip()    { [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; }

banner() {
  clear || true
  echo -e "${C_VIOLET}${C_BOLD}"
  cat <<'EOF'
     ___                                   ___
    /   | __  ___________  _________ _    /   |
   / /| |/ / / / ___/ __ \/ ___/ __ `/   / /| |   Pterodactyl
  / ___ / /_/ / /  / /_/ / /  / /_/ /   / ___ |   + thème Aurora
 /_/  |_\__,_/_/   \____/_/   \__,_/   /_/  |_|
EOF
  echo -e "${C_RESET}${C_DIM}  Installation complète : DB · Redis · PHP · Nginx · SSL · Node · Docker · Wings · Thème${C_RESET}"
  echo
}

# ---------------------------------------------------------------- contrôles --
preflight() {
  [[ $EUID -eq 0 ]] || die "Lance ce script en root (sudo -i)."
  [[ -r /etc/os-release ]] || die "Système non reconnu."
  # shellcheck disable=SC1091
  . /etc/os-release
  OS_ID="$ID"; OS_VER="$VERSION_ID"; OS_CODENAME="${VERSION_CODENAME:-}"
  case "$OS_ID:$OS_VER" in
    ubuntu:22.04|ubuntu:24.04|debian:11|debian:12) ;;
    *) warn "Système $PRETTY_NAME non testé (supportés : Ubuntu 22.04/24.04, Debian 11/12)."
       ask_yn CONTINUE_ANYWAY "Continuer quand même ?" n
       [[ "$CONTINUE_ANYWAY" == yes ]] || exit 1 ;;
  esac
  [[ "$(uname -m)" =~ ^(x86_64|aarch64)$ ]] || die "Architecture $(uname -m) non supportée."
  if [[ -d "$PANEL_DIR/app" && "${MODE:-}" != theme ]]; then
    warn "Un panel existe déjà dans $PANEL_DIR."
  fi
  : >"$LOG_FILE"
  ok "Système : ${PRETTY_NAME} ($(uname -m))"
}

# ---------------------------------------------------------------- questions --
collect() {
  echo -e "${C_BOLD}Que veux-tu installer ?${C_RESET}"
  echo "  1) Tout : Panel + Wings + thème (recommandé)"
  echo "  2) Panel + thème (sans Wings)"
  echo "  3) Wings seulement (node sur une autre machine)"
  echo "  4) Thème seulement (panel déjà installé)"
  ask MODE_NUM "Choix" "1"
  case "$MODE_NUM" in
    1) MODE=full ;; 2) MODE=panel ;; 3) MODE=wings ;; 4) MODE=theme ;;
    *) die "Choix invalide." ;;
  esac

  local default_ip
  default_ip="$(curl -4 -fsS --max-time 5 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
  PUBLIC_IP="${PUBLIC_IP:-$default_ip}"

  if [[ "$MODE" == full || "$MODE" == panel ]]; then
    echo
    echo -e "${C_BOLD}Panel${C_RESET}"
    ask FQDN        "Domaine du panel (ex: panel.mondomaine.fr) ou IP" "$PUBLIC_IP"
    ask EMAIL       "Email (admin + Let's Encrypt)" "admin@${FQDN}"
    ask TIMEZONE    "Fuseau horaire" "Europe/Paris"
    ask ADMIN_USER  "Nom d'utilisateur admin" "admin"
    ask ADMIN_FIRST "Prénom admin" "Admin"
    ask ADMIN_LAST  "Nom admin" "Aurora"
    ask_secret ADMIN_PASS "Mot de passe admin"
    if is_ip "$FQDN"; then
      USE_SSL=no
      warn "IP utilisée : pas de certificat SSL possible (HTTP uniquement)."
    else
      ask_yn USE_SSL "Activer HTTPS avec Let's Encrypt ? (le DNS doit déjà pointer ici)" o
    fi
    ask_yn USE_UFW "Configurer le pare-feu UFW (22, 80, 443, 8080, 2022) ?" o
  fi

  if [[ "$MODE" == full || "$MODE" == panel || "$MODE" == theme ]]; then
    echo
    echo -e "${C_BOLD}Thème Aurora${C_RESET}"
    echo "  Presets : midnight (violet) · ocean (bleu) · emerald (vert) · crimson (rouge) · sunset (orange) · glacier (nordique)"
    ask PANEL_NAME "Nom de ton panel (ex: MonHébergeur)" "Pterodactyl"
    ask LOGO "Logo : URL https:// ou chemin d'une image sur ce serveur (vide = mascotte)" ""
    if [[ -n "$LOGO" && ! "$LOGO" =~ ^https?:// && ! -f "$LOGO" ]]; then
      warn "Fichier introuvable : $LOGO — logo ignoré (ajoute-le plus tard : ptero-aurora set LOGO …)"
      LOGO=""
    fi
    ask THEME_PRESET "Preset du thème" "midnight"
    ask_yn THEME_BUILD "Recompiler les couleurs du panel (complet, ~5 min) ? n = CSS seul, rapide" o
  fi

  if [[ "$MODE" == full ]]; then
    echo
    echo -e "${C_BOLD}Wings (node local)${C_RESET}"
    ask NODE_NAME  "Nom du node" "Node-1"
    ask LOCATION   "Code de la location (ex: fr, eu-west)" "fr"
    ask ALLOC_PORTS "Plage de ports de jeux à allouer" "25565-25575"
  fi

  echo
  echo -e "${C_BOLD}Récapitulatif${C_RESET}"
  echo "  Mode        : $MODE"
  [[ -n "${FQDN:-}" ]] && echo "  Panel       : ${FQDN} (SSL: ${USE_SSL:-no})"
  [[ -n "${THEME_PRESET:-}" ]] && echo "  Thème       : ${THEME_PRESET} (build: ${THEME_BUILD:-no})"
  [[ -n "${PANEL_NAME:-}" ]] && echo "  Nom / logo  : ${PANEL_NAME} / ${LOGO:-mascotte}"
  [[ "$MODE" == full ]] && echo "  Node        : ${NODE_NAME} @ ${LOCATION}, ports ${ALLOC_PORTS}"
  echo
  ask_yn GO "Lancer l'installation ?" o
  [[ "$GO" == yes ]] || exit 0
}

# ------------------------------------------------------------- dépendances --
install_base() {
  step "Paquets de base"
  export DEBIAN_FRONTEND=noninteractive
  run apt-get update -y
  run apt-get install -y software-properties-common curl apt-transport-https ca-certificates \
      gnupg lsb-release tar unzip git cron jq
  ok "Paquets de base installés"
}

install_php_stack() {
  step "PHP ${PHP_VER}, MariaDB, Redis, Nginx"
  if [[ "$OS_ID" == ubuntu ]]; then
    LC_ALL=C.UTF-8 run add-apt-repository -y ppa:ondrej/php
  else
    run curl -fsSLo /usr/share/keyrings/deb.sury.org-php.gpg https://packages.sury.org/php/apt.gpg
    echo "deb [signed-by=/usr/share/keyrings/deb.sury.org-php.gpg] https://packages.sury.org/php/ ${OS_CODENAME} main" \
      >/etc/apt/sources.list.d/php.list
  fi
  run apt-get update -y
  run apt-get install -y \
      "php${PHP_VER}" "php${PHP_VER}-fpm" "php${PHP_VER}-common" "php${PHP_VER}-cli" "php${PHP_VER}-gd" \
      "php${PHP_VER}-mysql" "php${PHP_VER}-mbstring" "php${PHP_VER}-bcmath" "php${PHP_VER}-xml" \
      "php${PHP_VER}-curl" "php${PHP_VER}-zip" "php${PHP_VER}-intl" "php${PHP_VER}-redis" \
      mariadb-server mariadb-client nginx redis-server
  # Le méta-paquet php peut tirer Apache : on le coupe pour libérer le port 80.
  systemctl disable --now apache2 >>"$LOG_FILE" 2>&1 || true
  run systemctl enable --now mariadb redis-server nginx "php${PHP_VER}-fpm"
  ok "PHP $(php -r 'echo PHP_VERSION;'), MariaDB, Redis et Nginx prêts"

  if [[ ! -x /usr/local/bin/composer ]]; then
    run curl -fsSLo /tmp/composer-setup.php https://getcomposer.org/installer
    run php /tmp/composer-setup.php --install-dir=/usr/local/bin --filename=composer
    rm -f /tmp/composer-setup.php
  fi
  [[ -x /usr/local/bin/composer ]] || die "Installation de Composer échouée."
  local cver; cver="$(/usr/local/bin/composer --version 2>/dev/null || true)"
  ok "Composer ${cver#Composer version }"
}

install_node() {
  step "Node.js ${NODE_MAJOR} + Yarn"
  local current=0
  command -v node >/dev/null && current="$(node -v | sed 's/^v//; s/\..*//')"
  if (( current < NODE_MAJOR )); then
    run bash -c "curl -fsSL https://deb.nodesource.com/setup_${NODE_MAJOR}.x | bash -"
    run apt-get install -y nodejs
  fi
  command -v yarn >/dev/null || run npm install -g yarn
  ok "Node $(node -v), Yarn $(yarn -v)"
}

# -------------------------------------------------------------------- panel --
setup_database() {
  step "Base de données"
  DB_PASS="${DB_PASS:-$(gen_pass 32)}"
  mysql -u root <<SQL >>"$LOG_FILE" 2>&1
CREATE USER IF NOT EXISTS 'pterodactyl'@'127.0.0.1' IDENTIFIED BY '${DB_PASS}';
ALTER USER 'pterodactyl'@'127.0.0.1' IDENTIFIED BY '${DB_PASS}';
CREATE DATABASE IF NOT EXISTS panel;
GRANT ALL PRIVILEGES ON panel.* TO 'pterodactyl'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL
  ok "Base 'panel' et utilisateur 'pterodactyl' créés"
}

install_panel() {
  step "Pterodactyl Panel"
  mkdir -p "$PANEL_DIR"
  cd "$PANEL_DIR"
  run curl -fsSLo panel.tar.gz https://github.com/pterodactyl/panel/releases/latest/download/panel.tar.gz
  run tar -xzf panel.tar.gz
  rm -f panel.tar.gz
  chmod -R 755 storage/* bootstrap/cache/
  ok "Fichiers du panel téléchargés"

  [[ -f .env ]] || cp .env.example .env
  info "Installation des dépendances PHP (composer)…"
  COMPOSER_ALLOW_SUPERUSER=1 run composer install --no-dev --optimize-autoloader --no-interaction
  grep -q '^APP_KEY=base64' .env || run php artisan key:generate --force

  if [[ "$USE_SSL" == yes ]]; then APP_URL="https://${FQDN}"; else APP_URL="http://${FQDN}"; fi

  run php artisan p:environment:setup \
      --author="$EMAIL" --url="$APP_URL" --timezone="$TIMEZONE" \
      --cache=redis --session=redis --queue=redis \
      --redis-host=127.0.0.1 --redis-pass=null --redis-port=6379 \
      --settings-ui=true --telemetry=false --no-interaction
  run php artisan p:environment:database \
      --host=127.0.0.1 --port=3306 --database=panel \
      --username=pterodactyl --password="$DB_PASS" --no-interaction
  info "Migrations de la base (peut prendre une minute)…"
  run php artisan migrate --seed --force

  local existing
  existing="$(mysql -N -u root panel -e "SELECT id FROM users WHERE username='${ADMIN_USER}' LIMIT 1")"
  if [[ -z "$existing" ]]; then
    run php artisan p:user:make \
        --email="$EMAIL" --username="$ADMIN_USER" \
        --name-first="$ADMIN_FIRST" --name-last="$ADMIN_LAST" \
        --password="$ADMIN_PASS" --admin=1 --no-interaction
    ok "Compte admin '${ADMIN_USER}' créé"
  else
    # Réinstallation : on applique le mot de passe choisi pour qu'il corresponde au résumé.
    local hash
    hash="$(php -r 'echo password_hash($argv[1], PASSWORD_BCRYPT);' "$ADMIN_PASS")"
    mysql -u root panel -e "UPDATE users SET password='${hash}', root_admin=1 WHERE username='${ADMIN_USER}'" >>"$LOG_FILE" 2>&1
    ok "Compte admin '${ADMIN_USER}' existant : mot de passe mis à jour"
  fi

  # Enregistre les identifiants tout de suite (au cas où une étape suivante échoue).
  save_credentials

  # Le reCAPTCHA par défaut utilise une clé partagée souvent hors quota : on le coupe.
  # (À réactiver avec tes propres clés dans Admin → Settings → Advanced.)
  if grep -q '^RECAPTCHA_ENABLED=' .env; then
    sed -i 's/^RECAPTCHA_ENABLED=.*/RECAPTCHA_ENABLED=false/' .env
  else
    echo 'RECAPTCHA_ENABLED=false' >>.env
  fi
  mysql -u root panel -e "DELETE FROM settings WHERE \`key\`='settings::recaptcha:enabled'; INSERT INTO settings (\`key\`, value) VALUES ('settings::recaptcha:enabled', 'false');" >>"$LOG_FILE" 2>&1 || true
  run php artisan config:clear
  run php artisan cache:clear

  chown -R www-data:www-data "$PANEL_DIR"

  # Tâche planifiée Laravel
  local cron_tmp; cron_tmp="$(mktemp)"
  crontab -l 2>/dev/null >"$cron_tmp" || true
  sed -i '/pterodactyl\/artisan schedule:run/d' "$cron_tmp"
  echo "* * * * * php ${PANEL_DIR}/artisan schedule:run >> /dev/null 2>&1" >>"$cron_tmp"
  crontab "$cron_tmp" && rm -f "$cron_tmp"

  # Worker de file d'attente
  cat >/etc/systemd/system/pteroq.service <<EOF
[Unit]
Description=Pterodactyl Queue Worker
After=redis-server.service

[Service]
User=www-data
Group=www-data
Restart=always
ExecStart=/usr/bin/php ${PANEL_DIR}/artisan queue:work --queue=high,standard,low --sleep=3 --tries=3
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
  run systemctl daemon-reload
  run systemctl enable --now pteroq.service
  ok "Panel installé (cron + pteroq actifs)"
}

configure_nginx() {
  step "Nginx"
  rm -f /etc/nginx/sites-enabled/default
  cat >/etc/nginx/sites-available/pterodactyl.conf <<EOF
server {
    listen 80;
    server_name ${FQDN};

    root ${PANEL_DIR}/public;
    index index.html index.htm index.php;
    charset utf-8;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location = /favicon.ico { access_log off; log_not_found off; }
    location = /robots.txt  { access_log off; log_not_found off; }

    access_log off;
    error_log  /var/log/nginx/pterodactyl.app-error.log error;

    client_max_body_size 100m;
    client_body_timeout 120s;
    sendfile off;

    location ~ \.php\$ {
        fastcgi_split_path_info ^(.+\.php)(/.+)\$;
        fastcgi_pass unix:/run/php/php${PHP_VER}-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param PHP_VALUE "upload_max_filesize = 100M \n post_max_size=100M";
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        fastcgi_param HTTP_PROXY "";
        fastcgi_intercept_errors off;
        fastcgi_buffer_size 16k;
        fastcgi_buffers 4 16k;
        fastcgi_connect_timeout 300;
        fastcgi_send_timeout 300;
        fastcgi_read_timeout 300;
    }

    location ~ /\.ht {
        deny all;
    }
}
EOF
  ln -sf /etc/nginx/sites-available/pterodactyl.conf /etc/nginx/sites-enabled/pterodactyl.conf
  run nginx -t
  run systemctl restart nginx

  if [[ "$USE_SSL" == yes ]]; then
    run apt-get install -y certbot python3-certbot-nginx
    if run certbot --nginx -d "$FQDN" --non-interactive --agree-tos -m "$EMAIL" --redirect; then
      ok "Certificat Let's Encrypt installé pour ${FQDN}"
    else
      warn "Certbot a échoué (DNS ?). Le panel reste en HTTP."
      USE_SSL=no
      APP_URL="http://${FQDN}"
      sed -i "s#^APP_URL=.*#APP_URL=${APP_URL}#" "$PANEL_DIR/.env"
      (cd "$PANEL_DIR" && run php artisan config:clear)
    fi
  fi
  ok "Nginx configuré"
}

configure_firewall() {
  [[ "${USE_UFW:-no}" == yes ]] || return 0
  step "Pare-feu"
  command -v ufw >/dev/null || run apt-get install -y ufw
  run ufw allow 22/tcp
  run ufw allow 80/tcp
  run ufw allow 443/tcp
  run ufw allow 8080/tcp
  run ufw allow 2022/tcp
  if [[ -n "${ALLOC_PORTS:-}" ]]; then
    run ufw allow "${ALLOC_PORTS/-/:}/tcp"
    run ufw allow "${ALLOC_PORTS/-/:}/udp"
  fi
  run ufw --force enable
  ok "UFW actif"
}

# -------------------------------------------------------------------- wings --
install_docker_wings() {
  step "Docker + Wings"
  if ! command -v docker >/dev/null; then
    info "Installation de Docker…"
    run bash -c "curl -fsSL https://get.docker.com/ | CHANNEL=stable bash"
  fi
  run systemctl enable --now docker

  # Wings a besoin de la swap accounting sur certains noyaux ; on l'active si GRUB est présent.
  if [[ -f /etc/default/grub ]] && ! grep -q 'swapaccount=1' /etc/default/grub; then
    sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 swapaccount=1"/' /etc/default/grub
    command -v update-grub >/dev/null && run update-grub || true
  fi

  local arch; arch="$( [[ "$(uname -m)" == x86_64 ]] && echo amd64 || echo arm64 )"
  mkdir -p /etc/pterodactyl
  # Téléchargement dans un fichier temporaire puis remplacement : fonctionne
  # même si Wings tourne déjà (sinon « Text file busy »).
  run curl -fsSLo /usr/local/bin/wings.new "https://github.com/pterodactyl/wings/releases/latest/download/wings_linux_${arch}"
  chmod u+x /usr/local/bin/wings.new
  mv -f /usr/local/bin/wings.new /usr/local/bin/wings

  cat >/etc/systemd/system/wings.service <<'EOF'
[Unit]
Description=Pterodactyl Wings Daemon
After=docker.service
Requires=docker.service
PartOf=docker.service

[Service]
User=root
WorkingDirectory=/etc/pterodactyl
LimitNOFILE=4096
PIDFile=/var/run/wings/daemon.pid
ExecStart=/usr/local/bin/wings
Restart=on-failure
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
  run systemctl daemon-reload
  run systemctl enable wings
  ok "Docker et Wings installés"
}

# Crée location + node + allocations dans le panel, puis écrit config.yml.
configure_local_node() {
  step "Configuration automatique du node"
  cd "$PANEL_DIR"
  local q="mysql -N -u root panel -e"

  # Location
  local loc_id
  loc_id="$($q "SELECT id FROM locations WHERE short='${LOCATION}' LIMIT 1")"
  if [[ -z "$loc_id" ]]; then
    run php artisan p:location:make --short="$LOCATION" --long="Location ${LOCATION}" --no-interaction
    loc_id="$($q "SELECT id FROM locations WHERE short='${LOCATION}' LIMIT 1")"
  fi
  [[ -n "$loc_id" ]] || die "Impossible de créer la location."
  ok "Location '${LOCATION}' (#${loc_id})"

  # Ressources de la machine (on garde un peu de marge pour le système)
  local mem disk scheme
  mem=$(( $(free -m | awk '/^Mem:/{print $2}') - 512 ));  (( mem < 1024 )) && mem=1024
  disk=$(( $(df -m --output=avail / | tail -1) - 5120 )); (( disk < 5120 )) && disk=5120
  scheme="$( [[ "$USE_SSL" == yes ]] && echo https || echo http )"

  # Node
  local node_id
  node_id="$($q "SELECT id FROM nodes WHERE name='${NODE_NAME}' LIMIT 1")"
  if [[ -z "$node_id" ]]; then
    run php artisan p:node:make \
        --name="$NODE_NAME" --description="Node local créé par Ptero Aurora" \
        --locationId="$loc_id" --fqdn="$FQDN" --public=1 --scheme="$scheme" \
        --proxy=0 --maintenance=0 \
        --maxMemory="$mem" --overallocateMemory=0 \
        --maxDisk="$disk" --overallocateDisk=0 \
        --uploadSize=100 --daemonListeningPort=8080 --daemonSFTPPort=2022 \
        --daemonBase=/var/lib/pterodactyl/volumes --no-interaction
    node_id="$($q "SELECT id FROM nodes WHERE name='${NODE_NAME}' LIMIT 1")"
  fi
  [[ -n "$node_id" ]] || die "Impossible de créer le node."
  ok "Node '${NODE_NAME}' (#${node_id}) — ${mem} Mo RAM, ${disk} Mo disque"

  # Allocations (ports de jeux)
  local start end p values=""
  start="${ALLOC_PORTS%-*}"; end="${ALLOC_PORTS#*-}"
  [[ "$start" =~ ^[0-9]+$ && "$end" =~ ^[0-9]+$ && start -le end ]] || die "Plage de ports invalide : ${ALLOC_PORTS}"
  for (( p = start; p <= end; p++ )); do
    values+="${values:+,}(${node_id},'${PUBLIC_IP}',${p},NOW(),NOW())"
  done
  $q "INSERT IGNORE INTO allocations (node_id, ip, port, created_at, updated_at) VALUES ${values}" >>"$LOG_FILE" 2>&1
  ok "Allocations ${PUBLIC_IP}:${start}-${end}"

  # Configuration de Wings générée par le panel
  php artisan p:node:configuration "$node_id" --format=yaml >/etc/pterodactyl/config.yml 2>>"$LOG_FILE" \
    || die "Impossible de générer config.yml"
  chmod 600 /etc/pterodactyl/config.yml
  run systemctl restart wings
  sleep 3
  if systemctl is-active --quiet wings; then
    ok "Wings démarré et connecté au panel"
  else
    warn "Wings ne démarre pas encore — voir : journalctl -u wings -n 50"
  fi
}

# -------------------------------------------------------------------- thème --
fetch_aurora() {
  step "Récupération d'Aurora"
  local here; here="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)"
  if [[ -n "$here" && -f "$here/bin/ptero-aurora" && "$here" != "$AURORA_DIR" ]]; then
    rm -rf "$AURORA_DIR"; cp -a "$here" "$AURORA_DIR"          # lancé depuis un clone local
  elif [[ -d "$AURORA_DIR/.git" ]]; then
    run git -C "$AURORA_DIR" fetch --depth 1 origin "$BRANCH"
    run git -C "$AURORA_DIR" reset --hard "origin/$BRANCH"
  else
    rm -rf "$AURORA_DIR"
    run git clone --depth 1 -b "$BRANCH" "https://github.com/${REPO}.git" "$AURORA_DIR"
  fi
  chmod +x "$AURORA_DIR/bin/ptero-aurora"
  ln -sf "$AURORA_DIR/bin/ptero-aurora" /usr/local/bin/ptero-aurora
  ok "Commande 'ptero-aurora' disponible"
}

install_theme() {
  step "Thème Aurora (${THEME_PRESET})"
  [[ -f "$PANEL_DIR/artisan" ]] || die "Panel introuvable dans ${PANEL_DIR}."
  local args=(install --preset "$THEME_PRESET" --name "${PANEL_NAME:-}" --logo "${LOGO:-}")
  [[ "$THEME_BUILD" == yes ]] || args+=(--css-only)
  # Un échec de compilation ne doit pas bloquer la suite (Wings, node…) :
  # on se replie sur le mode CSS seul.
  if ! ptero-aurora "${args[@]}"; then
    warn "Compilation du thème échouée (détails : /var/log/ptero-aurora.log). Repli sur le mode CSS seul."
    ptero-aurora apply --css-only || warn "Thème non appliqué — l'installation continue."
  fi
}

# ------------------------------------------------------------------- résumé --
save_credentials() {
  {
    echo "# Ptero Aurora — identifiants ($(date '+%F %T'))"
    [[ -n "${APP_URL:-}" ]]   && echo "Panel      : ${APP_URL}"
    [[ -n "${ADMIN_USER:-}" ]] && echo "Admin      : ${ADMIN_USER} / ${ADMIN_PASS}"
    [[ -n "${DB_PASS:-}" ]]    && echo "DB         : pterodactyl / ${DB_PASS} (base: panel)"
    true
  } >"$CRED_FILE"
  chmod 600 "$CRED_FILE"
}

summary() {
  [[ "$MODE" == wings || "$MODE" == theme ]] || save_credentials

  echo
  echo -e "${C_VIOLET}${C_BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
  echo -e "${C_GREEN}${C_BOLD}  Installation terminée !${C_RESET}"
  [[ -n "${APP_URL:-}" ]] && echo -e "  Panel        : ${C_BOLD}${APP_URL}${C_RESET}"
  [[ -n "${ADMIN_USER:-}" ]] && echo -e "  Admin        : ${ADMIN_USER} / ${ADMIN_PASS}"
  echo    "  Identifiants : ${CRED_FILE}"
  if [[ "$MODE" == wings ]]; then
    echo
    echo "  Wings est installé. Dans le panel : Admin → Nodes → ton node → Configuration,"
    echo "  colle la commande d'auto-déploiement ici, puis : systemctl start wings"
  fi
  if [[ "$MODE" != wings ]]; then
    echo
    echo -e "  Personnaliser le thème : ${C_BOLD}${APP_URL:-}/admin/aurora${C_RESET} (Admin → Thème Aurora)"
    echo "  ou en ligne de commande :"
    echo "    ptero-aurora config            # assistant interactif"
    echo "    ptero-aurora preset ocean      # changer de preset"
    echo "    ptero-aurora set ACCENT '#ff4d8d'"
    echo "    ptero-aurora set PANEL_NAME 'MonHébergeur'"
    echo "    ptero-aurora set LOGO https://exemple.com/logo.png"
  fi
  echo -e "${C_VIOLET}${C_BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${C_RESET}"
}

# --------------------------------------------------------------------- main --
main() {
  banner
  preflight
  collect
  case "$MODE" in
    full)
      install_base; install_php_stack; install_node
      setup_database; install_panel; configure_nginx; configure_firewall
      fetch_aurora; install_theme
      install_docker_wings; configure_local_node ;;
    panel)
      install_base; install_php_stack; install_node
      setup_database; install_panel; configure_nginx; configure_firewall
      fetch_aurora; install_theme ;;
    wings)
      install_base; install_docker_wings ;;
    theme)
      install_base
      [[ "$THEME_BUILD" == yes ]] && install_node
      fetch_aurora; install_theme ;;
  esac
  summary
}

main "$@"
