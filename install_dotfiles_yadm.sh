#!/usr/bin/env bash
# =============================================================================
# NAME
#     install_dotfiles_yadm.sh — Applique les dotfiles à un ou plusieurs comptes
#
# SYNOPSIS
#     ./install_dotfiles_yadm.sh -u NOM [-u NOM]... [--branch B] [-h|--help]
#
# DESCRIPTION
#     Clone le dépôt de dotfiles avec yadm dans le répertoire personnel de
#     chaque compte, puis remplace les fichiers livrés par Debian (.bashrc,
#     .profile) par ceux du dépôt.
#
#     Un compte qui a déjà un dépôt yadm est basculé sur la branche voulue s'il
#     est sur une autre (ancienne « main », « dev1 »…), puis mis à jour (yadm pull).
#
# OPTIONS
#     -u, --user NOM   Compte à configurer. Répétable, obligatoire.
#     --branch B       Branche à suivre. Défaut : master.
#     -h, --help       Affiche cette aide et quitte.
#
# EXAMPLES
#     sudo ./install_dotfiles_yadm.sh -u sysadmin -u root
#     sudo ./install_dotfiles_yadm.sh -u sysadmin --branch dev1
#
# FILES
#     ~NOM/.local/share/yadm/repo.git                Dépôt yadm du compte.
#     /var/log/tp-install/install_dotfiles_yadm.log  Trace.
#
# EXIT CODES
#     0   Succès.
#     1   Option inconnue, aucun compte indiqué, compte absent, yadm absent ou
#         échec du clonage.
# =============================================================================
set -euo pipefail

# -----------------------------------------------------------------------------
# Constantes
# -----------------------------------------------------------------------------
readonly DOTFILES_URL="https://github.com/manastria/dotfile.git"
# Branche publiée du dépôt (ex-« main », renommée le 13/12/2026).
readonly DEFAULT_BRANCH="master"

USERS=()
BRANCH=""
readonly ORIG_ARGS=("$@")
_TEE_PID=""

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
    -u|--user) [ -n "${2:-}" ] || die "$1 attend un nom de compte."; USERS+=("$2"); shift 2 ;;
    --branch)  [ -n "${2:-}" ] || die "$1 attend un nom de branche."; BRANCH="$2"; shift 2 ;;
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
# Exécute une commande avec l'identité et le HOME du compte. Les variables de
# proxy sont transmises : runuser les conserverait, env -i les perdrait.
as_user() {
    local user="$1"; shift
    local home
    home="$(getent passwd "$user" | cut -d: -f6)"
    ( cd "$home" && runuser -u "$user" -- env HOME="$home" USER="$user" LOGNAME="$user" "$@" )
}

# Une bascule de branche s'arrête si un fichier que la branche cible suit existe
# dans le HOME sans être suivi par la branche actuelle (.profile de Debian, par
# exemple). Comme au clonage, ces fichiers sont remplacés par ceux du dépôt, mais
# l'ancien est gardé sous « <nom>.avant-<branche> » plutôt que supprimé.
set_aside_untracked() {
    local user="$1" home="$2" target="$3" f
    while IFS= read -r f; do
        [ -f "$home/$f" ] || continue
        as_user "$user" yadm ls-files --error-unmatch -- "$f" >/dev/null 2>&1 && continue
        as_user "$user" mv -- "$home/$f" "$home/$f.avant-$target" \
            && info "$user : $f mis de côté ($f.avant-$target)."
    done < <(as_user "$user" yadm ls-tree -r --name-only "origin/$target" 2>/dev/null)
}

apply_dotfiles() {
    local user="$1" home target current
    home="$(getent passwd "$user" | cut -d: -f6)"
    target="${BRANCH:-$DEFAULT_BRANCH}"

    if [ -d "$home/.local/share/yadm/repo.git" ]; then
        info "$user : dépôt déjà présent, mise à jour."
        # --prune retire la branche distante « main » disparue lors du renommage.
        as_user "$user" yadm fetch --prune --quiet origin || warn "$user : « yadm fetch » a échoué."
        current="$(as_user "$user" yadm rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
        if [ -n "$current" ] && [ "$current" != "$target" ]; then
            info "$user : branche $current -> $target."
            set_aside_untracked "$user" "$home" "$target"
            as_user "$user" yadm checkout --quiet "$target" \
                || warn "$user : bascule sur « $target » impossible (modifications locales ?)."
        fi
        as_user "$user" yadm pull --quiet || warn "$user : « yadm pull » a échoué."
    else
        info "$user : clonage des dotfiles (branche $target)..."
        as_user "$user" yadm clone --no-bootstrap -b "$target" "$DOTFILES_URL" \
            || die "$user : échec de « yadm clone »."
        # yadm n'écrase pas les fichiers déjà présents : on les remplace.
        as_user "$user" yadm checkout -- "$home" || die "$user : échec de « yadm checkout »."
    fi

    as_user "$user" yadm submodule update --init --recursive --depth 1 --quiet \
        || warn "$user : sous-modules zsh incomplets (sans effet sur bash)."
    current="$(as_user "$user" yadm rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if [ "$current" != "$target" ]; then
        warn "$user : reste sur « ${current:-?} », pas sur « $target » : dotfiles non à jour."
        return 1
    fi
    success "$user : dotfiles à jour sur $target ($(as_user "$user" yadm log -1 --format='%h du %cs'))."
}

main() {
    setup_logging "${ORIG_ARGS[@]}"
    echo -e "\n${BOLD}=== Dotfiles ===${RESET}\n"
    command -v yadm >/dev/null 2>&1 || die "yadm absent : lancer install_base_debian13.sh."
    [ "${#USERS[@]}" -gt 0 ] || die "Indiquer au moins un compte avec -u NOM."
    local user failed=0
    for user in "${USERS[@]}"; do
        id "$user" >/dev/null 2>&1 || die "Compte inexistant : $user"
        apply_dotfiles "$user" || failed=1
    done
    return "$failed"
}

main
