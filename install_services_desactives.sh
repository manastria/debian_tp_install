#!/usr/bin/env bash
# =============================================================================
# NAME
#     install_services_desactives.sh — dnsmasq et nginx installés, désactivés
#
# SYNOPSIS
#     ./install_services_desactives.sh [-h|--help]
#
# DESCRIPTION
#     Installe dnsmasq (DHCP d'appoint, avec l'exemple /etc/dnsmasq.d/tp.conf)
#     et nginx (publication d'un service dans la dmz), sans qu'aucun des deux
#     ne démarre, ni à l'installation ni au démarrage de la machine. Les
#     étudiants les activent pendant l'activité.
#
#     Tel que livré, tp.conf ne distribue aucune adresse : la ligne
#     dhcp-range est commentée et le service DNS est coupé (port=0).
#
#     Relancer le script remet les deux services à l'arrêt et restaure
#     tp.conf (une copie du fichier modifié est conservée).
#
# OPTIONS
#     -h, --help   Affiche cette aide et quitte.
#
# EXAMPLES
#     sudo ./install_services_desactives.sh
#
# FILES
#     /etc/dnsmasq.d/tp.conf                            Exemple à adapter.
#     /var/log/tp-install/install_services_desactives.log   Trace.
#
# EXIT CODES
#     0   Succès.
#     1   Option inconnue, fichier tp.conf introuvable dans le dépôt, échec
#         d'installation, configuration dnsmasq invalide ou service encore
#         actif en fin de script.
# =============================================================================
set -euo pipefail

# -----------------------------------------------------------------------------
# Constantes
# -----------------------------------------------------------------------------
readonly SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
readonly TP_SRC="${SCRIPT_DIR}/files/dnsmasq/tp.conf"
readonly TP_DEST="/etc/dnsmasq.d/tp.conf"
readonly SERVICES=(dnsmasq nginx)
readonly POLICY="/usr/sbin/policy-rc.d"

readonly ORIG_ARGS=("$@")
_TEE_PID=""
_POLICY_CREATED=0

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
    if [ "$_POLICY_CREATED" -eq 1 ]; then
        rm -f "$POLICY"
    fi
    exec 1>&3 2>&4
    wait "$_TEE_PID" 2>/dev/null
}

# -----------------------------------------------------------------------------
# Arguments et privilèges
# -----------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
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
# policy-rc.d « exit 101 » interdit aux scripts des paquets de démarrer un
# service : dnsmasq ne tourne pas une seconde avec sa configuration par défaut.
block_service_start() {
    if [ ! -e "$POLICY" ]; then
        printf '#!/bin/sh\nexit 101\n' > "$POLICY"
        chmod 0755 "$POLICY"
        _POLICY_CREATED=1
    fi
}

install_packages() {
    apt-get update -q || die "Échec de « apt-get update »."
    apt-get install -y --no-install-recommends "${SERVICES[@]}" \
        || die "Échec de l'installation."
    success "Paquets installés : ${SERVICES[*]}"
}

install_tp_conf() {
    if [ -f "$TP_DEST" ] && ! cmp -s "$TP_SRC" "$TP_DEST"; then
        # Le suffixe .dpkg-bak est ignoré par dnsmasq dans /etc/dnsmasq.d.
        cp -a "$TP_DEST" "${TP_DEST}.$(date +%Y%m%d-%H%M%S).dpkg-bak"
        warn "tp.conf modifié : sauvegardé puis restauré."
    fi
    install -m 0644 -o root -g root "$TP_SRC" "$TP_DEST"
    dnsmasq --test --conf-file="$TP_DEST" || die "tp.conf invalide."
    success "Exemple : $TP_DEST"
}

disable_services() {
    local svc
    for svc in "${SERVICES[@]}"; do
        systemctl disable --now "$svc" >/dev/null 2>&1 || die "Impossible de désactiver $svc."
        systemctl is-active --quiet "$svc" && die "$svc tourne encore."
        success "$svc désactivé et arrêté."
    done
}

main() {
    setup_logging "${ORIG_ARGS[@]}"
    echo -e "\n${BOLD}=== dnsmasq et nginx, désactivés ===${RESET}\n"
    [ -f "$TP_SRC" ] || die "Fichier introuvable : $TP_SRC"
    block_service_start
    install_packages
    install_tp_conf
    disable_services
}

main
