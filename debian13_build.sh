#!/usr/bin/env bash
# =============================================================================
# NAME
#     debian13_build.sh — Fabrique la VM « Debian » des TP à partir d'une
#                         installation minimale de Debian 13
#
# SYNOPSIS
#     ./debian13_build.sh [--version X.Y] [--proxy URL] [--branche-dotfiles B]
#                         [-h|--help]
#
# DESCRIPTION
#     Enchaîne tous les scripts de préparation, dans l'ordre :
#       1. socle (mise à jour, outils, sudo, SSH) ;
#       2. command-not-found ;
#       3. compte enseignant profadmin ;
#       4. Docker et Technitium préchargé ;
#       5. dnsmasq et nginx désactivés ;
#       6. dotfiles pour profadmin seulement (sysadmin et root gardent la
#          configuration de Debian) ;
#       7. relais de premier démarrage ;
#       8. version de la VM et bannière avec adresse IP ;
#       9. interface eth0, NetworkManager et profil « eth0 » en DHCP.
#     Le réseau vient en dernier : un redémarrage est ensuite nécessaire.
#
#     Lancer depuis un shell root (« su - » : sudo n'est pas encore installé)
#     sur la console, ou détaché du terminal (nohup) en SSH.
#
#     Mot de passe de profadmin : netlab123, le mot de passe de laboratoire,
#     comme sysadmin. Pour un autre, définir PROFADMIN_PASSWORD, ou
#     PROFADMIN_PASS_HASH (openssl passwd -6), avant de lancer le script.
#     PROFADMIN_SSH_KEY autorise une clé de plus que celles de
#     files/profadmin/authorized_keys.
#
#     Idempotent : peut être relancé.
#
# OPTIONS
#     --version X.Y        Version de la VM, affichée sur la console.
#                          Défaut : 1.0.
#     --proxy URL          Proxy HTTP de sortie (ex. http://172.16.0.1:3128),
#                          utilisé pendant la fabrication seulement.
#     --branche-dotfiles B Branche des dotfiles. Défaut : branche publiée.
#     -h, --help           Affiche cette aide et quitte.
#
# EXAMPLES
#     su -
#     /root/debian_tp_install/debian13_build.sh --version 1.0
#
# FILES
#     /etc/vm-version                            Version et date de fabrication.
#     /var/log/tp-install/                       Traces de chaque script.
#
# EXIT CODES
#     0   Succès (redémarrage à faire).
#     1   Option inconnue, ou échec d'une des étapes (le script s'arrête).
# =============================================================================
set -euo pipefail

# -----------------------------------------------------------------------------
# Constantes
# -----------------------------------------------------------------------------
readonly SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
readonly STUDENT="sysadmin"
readonly TEACHER="profadmin"
readonly VERSION_FILE="/etc/vm-version"
readonly NM_NO_AUTO="/etc/NetworkManager/conf.d/10-tp-no-auto-default.conf"
readonly PROXY_APT="/etc/apt/apt.conf.d/99zz-proxy-fabrication"
readonly PROXY_DOCKER_DIR="/etc/systemd/system/docker.service.d"
readonly PROXY_DOCKER="${PROXY_DOCKER_DIR}/99-proxy-fabrication.conf"

VM_VERSION="1.0"
PROXY=""
DOTFILES_BRANCH=""
readonly ORIG_ARGS=("$@")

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

step()    { echo -e "\n${BOLD}########## $* ##########${RESET}"; }

# -----------------------------------------------------------------------------
# Arguments et privilèges
# -----------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) [ -n "${2:-}" ] || die "$1 attend un numéro."; VM_VERSION="$2"; shift 2 ;;
    --proxy)   [ -n "${2:-}" ] || die "$1 attend une URL."; PROXY="$2"; shift 2 ;;
    --branche-dotfiles) [ -n "${2:-}" ] || die "$1 attend un nom."; DOTFILES_BRANCH="$2"; shift 2 ;;
    -h|--help) sed -n '2,/^# =\{10,\}$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "Option inconnue : $1 (voir -h)" ;;
  esac
done

if [ "$(id -u)" -ne 0 ]; then
    command -v sudo >/dev/null 2>&1 || die "sudo absent : lancer ce script après « su - »."
    exec sudo "$(readlink -f "$0")" "${ORIG_ARGS[@]}"
fi

# « su » sans tiret garde le PATH de l'utilisateur, sans les répertoires sbin.
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# -----------------------------------------------------------------------------
# Proxy de fabrication : posé au début, retiré à la sortie quoi qu'il arrive
# -----------------------------------------------------------------------------
proxy_on() {
    [ -n "$PROXY" ] || return 0
    export http_proxy="$PROXY" https_proxy="$PROXY" HTTP_PROXY="$PROXY" HTTPS_PROXY="$PROXY"
    printf 'Acquire::http::Proxy "%s";\nAcquire::https::Proxy "%s";\n' "$PROXY" "$PROXY" > "$PROXY_APT"
    install -d -m 0755 "$PROXY_DOCKER_DIR"
    printf '[Service]\nEnvironment="HTTP_PROXY=%s" "HTTPS_PROXY=%s"\n' "$PROXY" "$PROXY" > "$PROXY_DOCKER"
    systemctl daemon-reload
    info "Proxy de fabrication : $PROXY"
}

proxy_off() {
    [ -n "$PROXY" ] || return 0
    rm -f "$PROXY_APT" "$PROXY_DOCKER"
    rmdir "$PROXY_DOCKER_DIR" 2>/dev/null || true
    systemctl daemon-reload
    systemctl try-restart docker 2>/dev/null || true
    info "Proxy de fabrication retiré."
}
trap proxy_off EXIT

# -----------------------------------------------------------------------------
# Étapes propres à cette VM
# -----------------------------------------------------------------------------
# Ajoute les clés de files/profadmin/authorized_keys sans retirer les autres.
authorize_teacher_keys() {
    local home auth key
    home="$(getent passwd "$TEACHER" | cut -d: -f6)"
    auth="$home/.ssh/authorized_keys"
    install -d -m 0700 -o "$TEACHER" -g "$TEACHER" "$home/.ssh"
    touch "$auth"
    while IFS= read -r key; do
        [[ "$key" == ssh-* ]] || continue
        grep -qxF -- "$key" "$auth" || printf '%s\n' "$key" >> "$auth"
    done < "$SCRIPT_DIR/files/profadmin/authorized_keys"
    chown "$TEACHER:$TEACHER" "$auth"
    chmod 0600 "$auth"
    success "Clés SSH de $TEACHER autorisées."
}

# Cette règle permet « sudo passwd profadmin », et rien d'autre, sans mot de
# passe : changer le mot de passe de laboratoire sans connaître l'ancien. Le
# fichier est lu après sudoers.d/profadmin : la dernière règle qui correspond
# l'emporte.
allow_teacher_passwd() {
    local rule="/etc/sudoers.d/${TEACHER}-passwd" tmp
    tmp="$(mktemp)"
    echo "$TEACHER ALL=(root) NOPASSWD: /usr/bin/passwd $TEACHER" > "$tmp"
    visudo -cf "$tmp" >/dev/null || die "Règle sudo invalide."
    install -m 0440 -o root -g root "$tmp" "$rule"
    rm -f "$tmp"
    success "$TEACHER peut lancer « sudo passwd $TEACHER » sans mot de passe."
}

create_teacher() {
    local uid="${PROFADMIN_UID:-}"
    # L'UID 990 par défaut de profadmin-init.sh est pris par Debian 13
    # (messagebus) : on cherche le premier libre à partir de 950.
    if [ -z "$uid" ]; then
        if id "$TEACHER" >/dev/null 2>&1; then
            uid="$(id -u "$TEACHER")"
        else
            uid=950
            while getent passwd "$uid" >/dev/null || getent group "$uid" >/dev/null; do
                uid=$((uid + 1))
            done
        fi
    fi
    # Dotfiles à l'étape 6, avec --branche-dotfiles : profadmin-init.sh ne doit
    # pas les cloner avant, sur la branche publiée.
    PROFADMIN_DOTFILES=0 PROFADMIN_UID="$uid" bash "$SCRIPT_DIR/profadmin-init.sh"
    authorize_teacher_keys
    allow_teacher_passwd
}

write_version_and_issue() {
    printf 'VM_VERSION="%s"\nVM_DATE="%s"\n' "$VM_VERSION" "$(date +%F)" > "$VERSION_FILE"
    chmod 0644 "$VERSION_FILE"
    . /etc/os-release
    # /etc/issue.std est la base de la bannière ; \n et \l sont interprétés par
    # agetty (nom de la machine, terminal).
    printf 'VM Debian de TP, version %s (%s)\n%s \\n \\l\n\n' \
        "$VM_VERSION" "$(date +%F)" "$PRETTY_NAME" > /etc/issue.std
    cp /etc/issue.std /etc/issue
    success "Version $VM_VERSION inscrite dans $VERSION_FILE et /etc/issue."
}

configure_eth0_profile() {
    # Sans cela NetworkManager ajoute en plus un « Wired connection 1 ».
    printf '[main]\nno-auto-default=*\n' > "$NM_NO_AUTO"
    nmcli general reload conf >/dev/null 2>&1 || true
    if nmcli -t -f NAME connection show | grep -qx eth0; then
        info "Profil « eth0 » déjà présent."
    else
        # Lié au nom de l'interface, pas à l'adresse MAC : survit à l'import.
        nmcli connection add type ethernet con-name eth0 ifname eth0 \
            ipv4.method auto ipv6.method auto
    fi
    # Sans serveur DHCP (réseau interne), attendre le réseau retarderait le
    # démarrage d'une minute pour rien.
    systemctl disable NetworkManager-wait-online.service >/dev/null 2>&1 || true
    success "Profil « eth0 » en adressage automatique."
}

main() {
    echo -e "\n${BOLD}=== Fabrication de la VM Debian de TP, version $VM_VERSION ===${RESET}"
    grep -q '^VERSION_ID="13"' /etc/os-release || die "Ce script cible Debian 13."
    proxy_on

    step "1/9 Socle";                 bash "$SCRIPT_DIR/install_base_debian13.sh" -u "$STUDENT"
    step "2/9 command-not-found";     bash "$SCRIPT_DIR/install_command-not-found.sh"
    step "3/9 Compte enseignant";     create_teacher
    step "4/9 Docker et Technitium";  bash "$SCRIPT_DIR/install_docker_technitium.sh" -u "$STUDENT"
    step "5/9 dnsmasq et nginx";      bash "$SCRIPT_DIR/install_services_desactives.sh"
    step "6/9 Dotfiles"
    local opts=(-u "$TEACHER")
    [ -n "$DOTFILES_BRANCH" ] && opts+=(--branch "$DOTFILES_BRANCH")
    bash "$SCRIPT_DIR/install_dotfiles_yadm.sh" "${opts[@]}"
    step "7/9 Relais de premier démarrage"; bash "$SCRIPT_DIR/make_rclocal.sh"
    step "8/9 Version et bannière"
    write_version_and_issue
    bash "$SCRIPT_DIR/install_issue_xubuntu.sh" --masquer-virtuelles
    step "9/9 Réseau"
    bash "$SCRIPT_DIR/install_eth0.sh"
    bash "$SCRIPT_DIR/install_network-manager.sh" --yes
    configure_eth0_profile

    echo ""
    success "Fabrication terminée."
    warn "Redémarrer maintenant : systemctl reboot"
    warn "Puis contrôler : sudo ./verifier_recette_debian13.sh"
}

main
