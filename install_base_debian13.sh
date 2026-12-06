#!/usr/bin/env bash
# =============================================================================
# NAME
#     install_base_debian13.sh — Socle de la VM Debian 13 des TP réseau
#
# SYNOPSIS
#     ./install_base_debian13.sh [-u|--user NOM] [-h|--help]
#
# DESCRIPTION
#     Met le système à jour (apt-get full-upgrade), installe les outils de
#     diagnostic et de travail en console (dont les éditeurs nano et micro),
#     règle le clavier français et le fuseau Europe/Paris, donne sudo au
#     compte étudiant et interdit la connexion SSH directe de root.
#
#     NetworkManager est installé ici sans ses paquets recommandés (ni Wi-Fi,
#     ni modem) ; la bascule du réseau reste faite par
#     install_network-manager.sh.
#
#     Idempotent : peut être relancé sans effet de bord.
#
# OPTIONS
#     -u, --user NOM   Compte étudiant à placer dans le groupe sudo.
#                      Défaut : sysadmin. Le compte doit exister.
#     -h, --help       Affiche cette aide et quitte.
#
# EXAMPLES
#     su -
#     ./install_base_debian13.sh
#
# FILES
#     /etc/ssh/sshd_config.d/10-tp.conf            PermitRootLogin no.
#     /var/log/tp-install/install_base_debian13.log  Trace.
#
# EXIT CODES
#     0   Succès.
#     1   Option inconnue, système différent de Debian, compte absent, échec
#         d'apt-get ou configuration SSH invalide.
# =============================================================================
set -euo pipefail

# -----------------------------------------------------------------------------
# Constantes
# -----------------------------------------------------------------------------
# Chaque paquet répond à un usage du cahier des charges ; ne rien ajouter sans.
readonly PACKAGES=(
    sudo openssh-server                       # administration
    network-manager polkitd                   # nmtui, nmcli
    iputils-ping iproute2 bind9-dnsutils      # ping, ip, ss, dig
    tcpdump traceroute curl ca-certificates
    nano man-db manpages bash-completion
    micro                                     # éditeur des cours avant le cours vi (036)
    git yadm                                  # dotfiles
)
readonly SSHD_SNIPPET="/etc/ssh/sshd_config.d/10-tp.conf"
readonly TIMEZONE="Europe/Paris"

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

# Sur une installation avec mot de passe root, sudo n'existe pas encore.
if [ "$(id -u)" -ne 0 ]; then
    command -v sudo >/dev/null 2>&1 || die "sudo absent : lancer ce script après « su - »."
    exec sudo "$(readlink -f "$0")" "${ORIG_ARGS[@]}"
fi

# -----------------------------------------------------------------------------
# Étapes
# -----------------------------------------------------------------------------
check_prerequisites() {
    grep -q '^ID=debian$' /etc/os-release || die "Ce script cible Debian."
    id "$STUDENT" >/dev/null 2>&1 || die "Compte inexistant : $STUDENT"
}

install_packages() {
    info "Mise à jour du système..."
    apt-get update -q || die "Échec de « apt-get update »."
    apt-get full-upgrade -y || die "Échec de « apt-get full-upgrade »."
    info "Installation des paquets du socle..."
    apt-get install -y --no-install-recommends "${PACKAGES[@]}" \
        || die "Échec de l'installation des paquets."
    success "Paquets installés."
}

configure_locale() {
    timedatectl set-timezone "$TIMEZONE"
    # L'installateur a déjà posé le clavier ; on ne réécrit que s'il diffère.
    if ! grep -q '^XKBLAYOUT="fr"' /etc/default/keyboard 2>/dev/null; then
        sed -i 's/^XKBLAYOUT=.*/XKBLAYOUT="fr"/' /etc/default/keyboard
        command -v setupcon >/dev/null 2>&1 && setupcon --save-only || true
    fi
    success "Clavier français, fuseau $TIMEZONE."
}

configure_sudo_student() {
    usermod -aG sudo "$STUDENT"
    success "$STUDENT est dans le groupe sudo (effectif à la prochaine session)."
}

configure_ssh() {
    # Les fichiers de sshd_config.d sont lus en premier : la première valeur
    # rencontrée l'emporte sur celle du fichier principal.
    cat > "$SSHD_SNIPPET" <<'EOF'
# Déposé par install_base_debian13.sh
PermitRootLogin no
EOF
    chmod 0644 "$SSHD_SNIPPET"
    sshd -t || die "Configuration SSH invalide."
    systemctl enable ssh >/dev/null 2>&1
    systemctl reload ssh
    success "SSH actif, connexion directe de root interdite."
}

main() {
    setup_logging "${ORIG_ARGS[@]}"
    echo -e "\n${BOLD}=== Socle Debian 13 ===${RESET}\n"
    check_prerequisites
    install_packages
    configure_locale
    configure_sudo_student
    configure_ssh
}

main
