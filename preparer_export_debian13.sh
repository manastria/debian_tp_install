#!/usr/bin/env bash
# =============================================================================
# NAME
#     preparer_export_debian13.sh — Remet la VM Debian de TP à neuf avant
#                                   l'export en .ova, puis l'éteint
#
# SYNOPSIS
#     ./preparer_export_debian13.sh [-y|--yes] [--nom-fixe] [--sans-zerofill]
#                                   [-h|--help]
#
# DESCRIPTION
#     ATTENTION : à lancer sur la VM (de préférence un clone, voir
#     hote/exporter_ova.sh), jamais sur la VM de mise au point à conserver.
#
#     1. Vide les données de Technitium et recrée le conteneur arrêté.
#     2. Retire les accès et les traces de mise au point : règle sudo
#        zz-labo-dev, clés autorisées de sysadmin et root, copies des scripts,
#        sauvegardes d'historique des dotfiles, dernières connexions.
#     3. Appelle prepare-ova-export.sh (nettoyage, identité de la machine,
#        relais de premier démarrage, zéros), qui éteint la VM.
#
#     Le script ne vérifie pas l'état de la VM : lancer d'abord
#     verifier_recette_debian13.sh.
#
# OPTIONS
#     -y, --yes        Ne pose aucune question.
#     --nom-fixe       Garde le nom de machine au lieu d'un nom aléatoire
#                      vm-XXXXXXXX au premier démarrage.
#     --sans-zerofill  Ne remplit pas le disque de zéros (essais rapides).
#     -h, --help       Affiche cette aide et quitte.
#
# EXAMPLES
#     sudo ./preparer_export_debian13.sh
#
# EXIT CODES
#     0   Succès (la VM s'éteint).
#     1   Option inconnue, refus à la confirmation ou échec d'une étape.
# =============================================================================
set -euo pipefail

# Pas de « SCRIPT_DIR » : prepare-ova-export.sh, sourcé plus bas, l'affecte.
readonly PREPARER_DIR="$(dirname "$(readlink -f "$0")")"
readonly STUDENT="sysadmin"

ASSUME_YES=0
OVA_OPTS=()
readonly ORIG_ARGS=("$@")

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RESET='\033[0m'

info()    { echo -e "${CYAN}[INFO]${RESET}      $*"; }
success() { echo -e "${GREEN}[OK]${RESET}        $*"; }
warn()    { echo -e "${YELLOW}[ATTENTION]${RESET} $*"; }
error()   { echo -e "${RED}[ERREUR]${RESET}    $*" >&2; }
die()     { error "$*"; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes)        ASSUME_YES=1; shift ;;
    --nom-fixe)      OVA_OPTS+=(--no-random-hostname); shift ;;
    --sans-zerofill) OVA_OPTS+=(--no-zerofill); shift ;;
    -h|--help) sed -n '2,/^# =\{10,\}$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "Option inconnue : $1 (voir -h)" ;;
  esac
done

if [ "$(id -u)" -ne 0 ]; then
    exec sudo "$(readlink -f "$0")" "${ORIG_ARGS[@]}"
fi
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

[ -f "$PREPARER_DIR/prepare-ova-export.sh" ] || die "prepare-ova-export.sh introuvable."

if [ "$ASSUME_YES" -eq 0 ]; then
    warn "Cette VM va être remise à neuf puis éteinte (données de Technitium effacées)."
    read -r -p "Continuer ? [o/N] " answer
    case "${answer,,}" in o|oui|y|yes) ;; *) die "Annulé." ;; esac
fi

student_home="$(getent passwd "$STUDENT" | cut -d: -f6)"

info "Technitium : données effacées, conteneur recréé arrêté."
docker compose --project-directory "$student_home/technitium" down -v
docker compose --project-directory "$student_home/technitium" create

info "Retrait des accès et des traces de mise au point."
rm -f /etc/sudoers.d/zz-labo-dev
rm -f "$student_home/.ssh/authorized_keys" /root/.ssh/authorized_keys
rm -rf "$student_home/debian_tp_install" /root/debian_tp_install /root/fabrication.log
# Les dotfiles copient l'historique ici à chaque déconnexion : prepare-ova-export
# ne connaît pas ces dossiers.
rm -rf "$student_home/.history_backups" /root/.history_backups /var/lib/profadmin/.history_backups
# Sinon « Dernière connexion depuis … » s'affiche à la première ouverture.
rm -f /var/lib/lastlog/lastlog2.db /var/lib/wtmpdb/wtmp.db
rm -f /var/lib/NetworkManager/secret_key /var/lib/NetworkManager/timestamps
rm -f /var/lib/systemd/random-seed
# La bannière ne doit pas garder l'adresse de cette session.
if [ -f /etc/issue.std ]; then cp /etc/issue.std /etc/issue; fi
success "Traces retirées."

# prepare-ova-export.sh doit être sourcé ; il demande confirmation puis éteint.
set -- "${OVA_OPTS[@]}"
# shellcheck source=prepare-ova-export.sh
source "$PREPARER_DIR/prepare-ova-export.sh" "$@" <<<"y"
