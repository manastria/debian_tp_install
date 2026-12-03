#!/usr/bin/env bash
# =============================================================================
# NAME
#     install_docker_technitium.sh — Docker et Technitium préchargé, arrêté
#
# SYNOPSIS
#     ./install_docker_technitium.sh [-u|--user NOM] [-h|--help]
#
# DESCRIPTION
#     Installe Docker et « docker compose » depuis les paquets Debian, place
#     les réseaux Docker en 10.200.0.0/16 (pour éviter les adresses des TP),
#     dépose le fichier Compose de Technitium dans ~NOM/technitium, télécharge
#     l'image qu'il désigne et crée le conteneur sans le démarrer.
#
#     La version de Technitium est écrite dans files/technitium/compose.yaml,
#     et seulement là.
#
#     Le compte étudiant est ajouté au groupe docker : « docker » sans sudo,
#     à partir de sa prochaine session. Ce groupe équivaut aux droits root.
#
#     Idempotent. Un compose.yaml modifié à la main dans ~NOM/technitium est
#     sauvegardé puis remplacé par celui du dépôt.
#
# OPTIONS
#     -u, --user NOM   Compte qui reçoit le dossier technitium. Défaut :
#                      sysadmin.
#     -h, --help       Affiche cette aide et quitte.
#
# EXAMPLES
#     sudo ./install_docker_technitium.sh
#
# FILES
#     /etc/docker/daemon.json                        Plages réseau Docker.
#     ~NOM/technitium/compose.yaml                   Fichier Compose.
#     /var/log/tp-install/install_docker_technitium.log   Trace.
#
# EXIT CODES
#     0   Succès.
#     1   Option inconnue, compte absent, fichier Compose introuvable dans le
#         dépôt, échec d'installation ou de téléchargement de l'image.
# =============================================================================
set -euo pipefail

# -----------------------------------------------------------------------------
# Constantes
# -----------------------------------------------------------------------------
readonly SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
readonly COMPOSE_SRC="${SCRIPT_DIR}/files/technitium/compose.yaml"
readonly DAEMON_JSON="/etc/docker/daemon.json"
# docker-cli et docker-compose sont des paquets séparés sous Debian 13.
readonly PACKAGES=(docker.io docker-cli docker-compose apparmor ca-certificates xz-utils)

STUDENT="sysadmin"
readonly ORIG_ARGS=("$@")
_TEE_PID=""

export DEBIAN_FRONTEND=noninteractive

# -----------------------------------------------------------------------------
# Couleurs et fonctions de log
# -----------------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

info()    { echo -e "${CYAN}[INFO]${RESET}      $*"; }
success() { echo -e "${GREEN}[OK]${RESET}        $*"; }
warn()    { echo -e "${YELLOW}[ATTENTION]${RESET} $*"; }
error()   { echo -e "${RED}[ERREUR]${RESET}    $*" >&2; }
die()     { error "$*"; exit 1; }

# -----------------------------------------------------------------------------
# Trace persistante (/var/log/tp-install)
# -----------------------------------------------------------------------------
readonly LOG_DIR="/var/log/tp-install"
readonly LOG_FILE="${LOG_DIR}/$(basename "$0" .sh).log"

setup_logging() {
    install -d -m 0750 -o root -g adm "$LOG_DIR"
    [ -e "$LOG_FILE" ] || install -m 0640 -o root -g adm /dev/null "$LOG_FILE"
    exec 3>&1 4>&2
    exec > >(tee >(sed -u 's/\x1b\[[0-9;]*m//g' >> "$LOG_FILE")) 2>&1
    _TEE_PID=$!
    trap cleanup EXIT
    echo "===== $(date '+%F %T') | $(basename "$0") $* | $(id -un)@$(uname -n) ====="
}

cleanup() {
    exec 1>&3 2>&4
    wait "$_TEE_PID" 2>/dev/null
}

# -----------------------------------------------------------------------------
# Arguments et privilèges
# -----------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    -u|--user) [ -n "${2:-}" ] || die "$1 attend un nom de compte."; STUDENT="$2"; shift 2 ;;
    -h|--help) sed -n '2,/^# =\{10,\}$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "Option inconnue : $1 (voir -h)" ;;
  esac
done

if [ "$(id -u)" -ne 0 ]; then
    exec sudo "$(readlink -f "$0")" "${ORIG_ARGS[@]}"
fi

# -----------------------------------------------------------------------------
# Étapes
# -----------------------------------------------------------------------------
check_prerequisites() {
    [ -f "$COMPOSE_SRC" ] || die "Fichier introuvable : $COMPOSE_SRC"
    id "$STUDENT" >/dev/null 2>&1 || die "Compte inexistant : $STUDENT"
}

# Écrit avant l'installation : le démon démarre directement avec les bonnes
# plages, sans créer le pont docker0 en 172.17.0.0/16.
configure_daemon() {
    install -d -m 0755 /etc/docker
    cat > "$DAEMON_JSON" <<'EOF'
{
  "bip": "10.200.0.1/24",
  "default-address-pools": [
    { "base": "10.200.0.0/16", "size": 24 }
  ]
}
EOF
    success "Réseaux Docker en 10.200.0.0/16."
}

install_docker() {
    apt-get update -q || die "Échec de « apt-get update »."
    apt-get install -y --no-install-recommends "${PACKAGES[@]}" \
        || die "Échec de l'installation de Docker."
    systemctl enable docker >/dev/null 2>&1
    systemctl restart docker || die "Docker ne démarre pas."
    success "$(docker --version) ; compose $(docker compose version --short)"
}

install_compose_file() {
    local home group dir
    home="$(getent passwd "$STUDENT" | cut -d: -f6)"
    group="$(id -gn "$STUDENT")"
    dir="${home}/technitium"
    install -d -m 0755 -o "$STUDENT" -g "$group" "$dir"
    if [ -f "$dir/compose.yaml" ] && ! cmp -s "$COMPOSE_SRC" "$dir/compose.yaml"; then
        cp -a "$dir/compose.yaml" "$dir/compose.yaml.bak-$(date +%Y%m%d-%H%M%S)"
        warn "compose.yaml différent de celui du dépôt : sauvegardé puis remplacé."
    fi
    install -m 0644 -o "$STUDENT" -g "$group" "$COMPOSE_SRC" "$dir/compose.yaml"
    COMPOSE_DIR="$dir"
    success "Fichier Compose : $dir/compose.yaml"
}

grant_docker_group() {
    usermod -aG docker "$STUDENT"
    success "$STUDENT est dans le groupe docker (effectif à la prochaine session)."
}

load_image() {
    local image
    image="$(docker compose --project-directory "$COMPOSE_DIR" config --images)"
    if docker image inspect "$image" >/dev/null 2>&1; then
        info "Image $image déjà présente."
    else
        info "Téléchargement de $image..."
        docker pull -q "$image" || die "Échec du téléchargement de $image."
    fi
    # « create » prépare le conteneur sans le démarrer.
    docker compose --project-directory "$COMPOSE_DIR" create \
        || die "Échec de la création du conteneur."
    success "Image chargée, conteneur créé et arrêté."
}

main() {
    setup_logging "${ORIG_ARGS[@]}"
    echo -e "\n${BOLD}=== Docker et Technitium ===${RESET}\n"
    check_prerequisites
    configure_daemon
    install_docker
    grant_docker_group
    install_compose_file
    load_image
}

main
