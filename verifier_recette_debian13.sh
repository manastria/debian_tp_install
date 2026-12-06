#!/usr/bin/env bash
# =============================================================================
# NAME
#     verifier_recette_debian13.sh — Contrôle la VM Debian de TP
#
# SYNOPSIS
#     ./verifier_recette_debian13.sh [--technitium] [--cle-export] [-h|--help]
#
# DESCRIPTION
#     Vérifie, sur la VM, les critères de recette qui peuvent l'être de
#     l'intérieur : interface eth0, services actifs ou désactivés, ports 53 et
#     67 libres, comptes, SSH, outils, command-not-found, Technitium préchargé,
#     bannière. Ne modifie rien, sauf avec --technitium.
#
#     Restent à faire à la main sur un poste du labo : l'import de l'OVA, la
#     connexion SSH depuis la Xubuntu et le fonctionnement des trois VM
#     ensemble.
#
# OPTIONS
#     --technitium  Démarre Technitium sans route vers Internet, vérifie que
#                   son interface web répond, puis l'arrête. S'il n'avait
#                   jamais été démarré, son volume est recréé vide.
#     --cle-export  Affiche seulement les empreintes qui doivent différer d'un
#                   import à l'autre (clé d'hôte SSH, machine-id, nom).
#     -h, --help    Affiche cette aide et quitte.
#
# EXAMPLES
#     sudo ./verifier_recette_debian13.sh
#     sudo ./verifier_recette_debian13.sh --technitium
#
# EXIT CODES
#     0   Tous les contrôles réussissent.
#     1   Option inconnue.
#     2   Au moins un contrôle échoue.
# =============================================================================
set -uo pipefail

STUDENT="sysadmin"
TECHNITIUM=0
IDENTITY_ONLY=0
FAILED=0
readonly ORIG_ARGS=("$@")

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
RESET='\033[0m'

warn()    { echo -e "${YELLOW}[ATTENTION]${RESET} $*"; }
error()   { echo -e "${RED}[ERREUR]${RESET}    $*" >&2; }
die()     { error "$*"; exit 1; }
section() { echo -e "\n${BOLD}$*${RESET}"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --technitium) TECHNITIUM=1; shift ;;
    --cle-export) IDENTITY_ONLY=1; shift ;;
    -h|--help) sed -n '2,/^# =\{10,\}$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "Option inconnue : $1 (voir -h)" ;;
  esac
done

if [ "$(id -u)" -ne 0 ]; then
    exec sudo "$(readlink -f "$0")" "${ORIG_ARGS[@]}"
fi
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# check "libellé" commande... : réussit si la commande renvoie 0.
check() {
    local label="$1"; shift
    if "$@" >/dev/null 2>&1; then
        echo -e "  ${GREEN}OK${RESET}     $label"
    else
        echo -e "  ${RED}ÉCHEC${RESET}  $label"
        FAILED=$((FAILED + 1))
    fi
}

# Pas de « | grep -q » direct : avec pipefail, la commande de gauche peut
# mourir de SIGPIPE et faire échouer un contrôle pourtant réussi.
contains() {
    local pattern="$1"; shift
    local out
    out="$("$@" 2>&1)" || true
    grep -qE -- "$pattern" <<<"$out"
}

enabled_active() { systemctl is-enabled --quiet "$1" && systemctl is-active --quiet "$1"; }
disabled_inactive() { ! systemctl is-enabled --quiet "$1" && ! systemctl is-active --quiet "$1"; }
port_free() { [ -z "$(ss -H -lntu "sport = :$1")" ]; }
in_group() { [[ " $(id -nG "$1") " == *" $2 "* ]]; }

identity() {
    echo "nom        : $(hostname)"
    echo "machine-id : $(cat /etc/machine-id)"
    echo "clé SSH    : $(ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub | awk '{print $2}')"
}

has_dotfiles() { test -d "$(getent passwd "$1" | cut -d: -f6)/.local/share/yadm/repo.git"; }
no_dotfiles() { ! has_dotfiles "$1"; }

check_system() {
    section "Système"
    check "Debian 13"                         grep -q '^VERSION_ID="13"' /etc/os-release
    check "version de la VM inscrite"         test -s /etc/vm-version
    check "clavier français"                  grep -q '^XKBLAYOUT="fr"' /etc/default/keyboard
    check "fuseau Europe/Paris"               contains '^Europe/Paris$' timedatectl show -p Timezone --value
    check "aucune interface graphique"        bash -c '! command -v Xorg'
    check "aucun service en échec"            bash -c '[ -z "$(systemctl --failed --no-legend)" ]'
}

check_network() {
    section "Réseau"
    check "carte eth0 présente"               ip link show eth0
    check "eth0 a une adresse IPv4"           contains 'inet ' ip -4 addr show eth0
    check "NetworkManager actif"              enabled_active NetworkManager
    check "profil « eth0 » automatique"       contains '^auto$' nmcli -g ipv4.method connection show eth0
    check "port 53 libre"                     port_free 53
    check "port 67 libre (aucun DHCP)"        port_free 67
}

check_services() {
    section "Services"
    check "SSH actif"                         enabled_active ssh
    check "Docker actif"                      enabled_active docker
    check "dnsmasq désactivé"                 disabled_inactive dnsmasq
    check "nginx désactivé"                   disabled_inactive nginx
    check "tp.conf valide"                    dnsmasq --test --conf-file=/etc/dnsmasq.d/tp.conf
    check "tp.conf ne distribue rien"         bash -c '! grep -q "^dhcp-range" /etc/dnsmasq.d/tp.conf'
    check "configuration nginx valide"        nginx -t
}

check_accounts() {
    section "Comptes et SSH"
    check "$STUDENT dans le groupe sudo"      in_group "$STUDENT" sudo
    check "profadmin existe"                  id profadmin
    check "profadmin peut définir son mot de passe" contains 'NOPASSWD: /usr/bin/passwd profadmin' sudo -l -U profadmin
    check "clés SSH de profadmin"             grep -q "^ssh-" "$(getent passwd profadmin | cut -d: -f6)/.ssh/authorized_keys"
    check "connexion SSH de root interdite"   contains '^permitrootlogin no$' sshd -T
    check "$STUDENT dans le groupe docker"    in_group "$STUDENT" docker
    check "dotfiles appliqués (profadmin)"    has_dotfiles profadmin
    check "pas de dotfiles ($STUDENT)"        no_dotfiles "$STUDENT"
    check "pas de dotfiles (root)"            no_dotfiles root
}

check_tools() {
    section "Outils"
    local cmd
    for cmd in ping ip ss dig tcpdump traceroute curl nano micro vi man nmtui docker; do
        check "$cmd" command -v "$cmd"
    done
    check "docker compose"                    docker compose version
    check "complétion bash ($STUDENT)"        runuser -l "$STUDENT" -c "bash -lic 'complete -p -D'"
    check "pages de manuel (man ss)"          man -w ss
    check "command-not-found propose htop"    contains 'apt install htop' /usr/lib/command-not-found --no-failure-msg htop
}

check_technitium_files() {
    section "Technitium"
    local home image
    home="$(getent passwd "$STUDENT" | cut -d: -f6)"
    COMPOSE_DIR="$home/technitium"
    check "fichier Compose"                   test -f "$COMPOSE_DIR/compose.yaml"
    image="$(docker compose --project-directory "$COMPOSE_DIR" config --images 2>/dev/null)"
    check "image $image chargée"              docker image inspect "$image"
    check "conteneur arrêté"                  bash -c '[ -z "$(docker ps -q --filter name=technitium)" ]'
}

check_banner() {
    section "Bannière"
    local addr
    addr="$(ip -o -4 addr show eth0 | awk '{print $4; exit}')"
    check "version affichée"                  grep -q 'version' /etc/issue
    check "adresse de eth0 affichée"          grep -qF -- "${addr:-adresse-absente}" /etc/issue
}

# Démarrage réel de Technitium, route par défaut retirée pour prouver qu'il ne
# dépend pas d'Internet. La route est rendue par NetworkManager à la fin.
check_technitium_run() {
    section "Technitium sans Internet"
    local fresh=0 started
    started="$(docker inspect -f '{{.State.StartedAt}}' technitium 2>/dev/null || true)"
    case "$started" in ''|0001-*) fresh=1 ;; esac

    ip route del default 2>/dev/null || true
    check "plus de route vers Internet"       bash -c '! ip route show default | grep -q .'
    check "démarrage"                         docker compose --project-directory "$COMPOSE_DIR" up -d
    local i ok=1
    for i in $(seq 1 30); do
        curl -fsS -o /dev/null --max-time 2 http://127.0.0.1:5380/ 2>/dev/null && { ok=0; break; }
        sleep 1
    done
    check "interface web sur le port 5380"    test "$ok" -eq 0
    check "DNS à l'écoute sur le port 53"     bash -c '[ -n "$(ss -H -lnu "sport = :53")" ]'
    echo "  Mémoire avec Technitium démarré :"
    free -m | sed 's/^/    /'

    if [ "$fresh" -eq 1 ]; then
        docker compose --project-directory "$COMPOSE_DIR" down -v >/dev/null 2>&1
        docker compose --project-directory "$COMPOSE_DIR" create >/dev/null 2>&1
        echo "  Volume recréé vide (état de livraison)."
    else
        docker compose --project-directory "$COMPOSE_DIR" stop >/dev/null 2>&1
        warn "Technitium avait déjà servi : conteneur arrêté, données conservées."
    fi
    nmcli device reapply eth0 >/dev/null 2>&1 || true
}

main() {
    if [ "$IDENTITY_ONLY" -eq 1 ]; then
        identity
        exit 0
    fi
    check_system
    check_network
    check_services
    check_accounts
    check_tools
    check_technitium_files
    check_banner
    [ "$TECHNITIUM" -eq 1 ] && check_technitium_run

    section "Identité de cette machine"
    identity | sed 's/^/  /'
    if [ -e /etc/sudoers.d/zz-labo-dev ]; then
        warn "Accès de mise au point présent (/etc/sudoers.d/zz-labo-dev) : retiré à l'export."
    fi

    echo ""
    if [ "$FAILED" -eq 0 ]; then
        echo -e "${GREEN}${BOLD}Tous les contrôles réussissent.${RESET}"
    else
        echo -e "${RED}${BOLD}$FAILED contrôle(s) en échec.${RESET}"
        exit 2
    fi
}

main
