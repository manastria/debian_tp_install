#!/usr/bin/env bash
# =============================================================================
# NAME
#     exporter_ova.sh — Produit le .ova de la VM Debian de TP depuis WSL
#
# SYNOPSIS
#     ./exporter_ova.sh --cle CHEMIN [--vm NOM] [--dossier DIR] [--nom-fixe]
#                       [--sans-zerofill] [--garder-clone] [-h|--help]
#
# DESCRIPTION
#     S'exécute sous WSL, avec VirtualBox installé sous Windows. La VM source
#     n'est jamais modifiée :
#       1. clone complet de la VM (éteinte) ;
#       2. 1 processeur, 1 Go, une carte en NAT ;
#       3. démarrage, copie des scripts, recette (arrêt si un contrôle
#          échoue), puis preparer_export_debian13.sh, qui éteint le clone ;
#       4. export en Debian-TP-vX.Y.ova, VM nommée « Debian », sans les
#          adresses MAC ;
#       5. suppression du clone.
#     La version X.Y est lue dans /etc/vm-version.
#
#     Le clone doit être accessible en SSH avec la clé indiquée (compte
#     sysadmin). La VM source garde un sudo avec mot de passe : le script se
#     donne un sudo sans mot de passe dans le clone seulement (règle
#     /etc/sudoers.d/zz-labo-dev, retirée avant l'export). Le mot de passe de
#     sysadmin est lu dans la variable VM_MDP (défaut : netlab123).
#
# OPTIONS
#     --cle CHEMIN     Clé privée, chemin Windows
#                      (ex. 'C:\Users\moi\.ssh\id_vm_labo'). Obligatoire.
#     --vm NOM         VM source. Défaut : Debian-13.
#     --dossier DIR    Dossier du .ova, chemin WSL. Défaut : dossier courant,
#                      qui doit être sur un disque Windows (/mnt/…).
#     --nom-fixe       Pas de nom de machine aléatoire au premier démarrage.
#     --sans-zerofill  Plus rapide, .ova plus gros (essais).
#     --garder-clone   Ne pas supprimer le clone après l'export.
#     -h, --help       Affiche cette aide et quitte.
#
# EXAMPLES
#     ./hote/exporter_ova.sh --cle 'C:\Users\moi\.ssh\id_vm_labo' \
#         --dossier /mnt/c/Users/moi/Downloads
#
# EXIT CODES
#     0   Succès.
#     1   Option inconnue, VM absente ou allumée, fichier .ova déjà présent,
#         clone injoignable, recette en échec ou erreur de VirtualBox.
# =============================================================================
set -euo pipefail

readonly REPO_DIR="$(dirname "$(dirname "$(readlink -f "$0")")")"
readonly VBOX="${VBOXMANAGE:-/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe}"
# Le nom du clone devient celui du disque dans le .ova.
readonly CLONE="Debian-TP"
readonly SSH_PORT=2223
readonly FILES=(preparer_export_debian13.sh prepare-ova-export.sh verifier_recette_debian13.sh
                make_rclocal.sh rc.local)

SOURCE_VM="Debian-13"
KEY=""
OUT_DIR="$PWD"
PREP_OPTS=""
KEEP_CLONE=0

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
    --cle)           KEY="${2:-}"; shift 2 ;;
    --vm)            SOURCE_VM="${2:-}"; shift 2 ;;
    --dossier)       OUT_DIR="${2:-}"; shift 2 ;;
    --nom-fixe)      PREP_OPTS+=" --nom-fixe"; shift ;;
    --sans-zerofill) PREP_OPTS+=" --sans-zerofill"; shift ;;
    --garder-clone)  KEEP_CLONE=1; shift ;;
    -h|--help) sed -n '2,/^# =\{10,\}$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "Option inconnue : $1 (voir -h)" ;;
  esac
done

vm_state() { "$VBOX" showvminfo "$1" --machinereadable | tr -d '\r' | sed -n 's/^VMState="\(.*\)"/\1/p'; }
vm_exists() { "$VBOX" showvminfo "$1" >/dev/null 2>&1; }

# ssh.exe : la redirection de port NAT écoute sur le localhost de Windows, que
# le ssh de WSL n'atteint pas. « cd » évite l'avertissement sur les chemins UNC.
vm_ssh() {
    ( cd /mnt/c && ssh.exe -i "$KEY" -o IdentitiesOnly=yes -o BatchMode=yes \
        -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o LogLevel=ERROR \
        -o ConnectTimeout=5 -p "$SSH_PORT" sysadmin@127.0.0.1 "$@" )
}

# wait_until SECONDES commande... : réessaie toutes les 3 s.
wait_until() {
    local limit=$((SECONDS + $1)); shift
    until "$@" >/dev/null 2>&1; do
        [ "$SECONDS" -lt "$limit" ] || return 1
        read -r -t 3 <> <(:) || true
    done
}
is_off() { [ "$(vm_state "$CLONE")" = poweroff ]; }

[ -x "$VBOX" ] || die "VBoxManage introuvable : $VBOX"
[ -n "$KEY" ] || die "Indiquer la clé SSH avec --cle (voir -h)."
[[ "$(readlink -f "$OUT_DIR")" == /mnt/* ]] || die "--dossier doit être sur un disque Windows (/mnt/…)."
vm_exists "$SOURCE_VM" || die "VM introuvable : $SOURCE_VM"
[ "$(vm_state "$SOURCE_VM")" = poweroff ] || die "Éteindre d'abord la VM $SOURCE_VM."
vm_exists "$CLONE" && die "Une VM « $CLONE » existe déjà : la supprimer d'abord."

info "Clonage de $SOURCE_VM..."
"$VBOX" clonevm "$SOURCE_VM" --name "$CLONE" --mode machine --register
# --groups / : sinon le groupe de classement de la VM source réapparaît chez
# celui qui importe.
"$VBOX" modifyvm "$CLONE" --cpus 1 --memory 1024 --nic1 nat --nic2 none --groups "/"
"$VBOX" modifyvm "$CLONE" --natpf1 delete ssh 2>/dev/null || true
"$VBOX" modifyvm "$CLONE" --natpf1 "export,tcp,127.0.0.1,${SSH_PORT},,22"

info "Démarrage du clone..."
"$VBOX" startvm "$CLONE" --type headless
wait_until 180 vm_ssh true || die "Pas de réponse SSH du clone."
# SSH répond avant la fin du démarrage : sans cette attente, la recette peut
# trouver Docker encore en train de démarrer. Un service en échec ne bloque pas
# ici, la recette le signale.
vm_ssh 'systemctl is-system-running --wait' >/dev/null 2>&1 || true
# sudo sans mot de passe dans le clone, le temps de l'export.
printf '%s\n' "${VM_MDP:-netlab123}" | vm_ssh "sudo -S -p '' sh -c 'umask 227 && echo \"sysadmin ALL=(ALL) NOPASSWD: ALL\" > /etc/sudoers.d/zz-labo-dev'" \
    || die "sudo refusé dans le clone : vérifier VM_MDP."
# La bannière n'est à jour qu'une fois le réseau monté.
wait_until 60 vm_ssh "grep -q '[0-9]\\.[0-9]*/[0-9]' /etc/issue" || warn "Bannière sans adresse."

# /run est en mémoire : rien de cette copie ne reste dans l'image.
info "Copie des scripts..."
tar -C "$REPO_DIR" -cf - "${FILES[@]}" \
    | vm_ssh 'sudo -n mkdir -p /run/export && sudo -n tar --no-same-owner -xf - -C /run/export'

version="$(vm_ssh '. /etc/vm-version && echo "$VM_VERSION"' | tr -d '\r')"
[ -n "$version" ] || die "/etc/vm-version illisible."
ova="$(readlink -f "$OUT_DIR")/Debian-TP-v${version}.ova"
[ -e "$ova" ] && die "Le fichier existe déjà : $ova"

info "Recette..."
vm_ssh 'sudo -n bash /run/export/verifier_recette_debian13.sh --technitium' \
    || die "Recette en échec : corriger la VM source (clone « $CLONE » conservé)."

info "Préparation de l'export (le clone va s'éteindre)..."
# La connexion peut être coupée par l'arrêt : son code de retour ne veut rien
# dire. La réussite se lit dans le message final, puis dans l'état de la VM.
prep_log="$(mktemp)"
vm_ssh "sudo -n bash /run/export/preparer_export_debian13.sh --yes ${PREP_OPTS}" 2>&1 \
    | tee "$prep_log" || true
grep -q "Préparation terminée" "$prep_log" \
    || die "La préparation a échoué (clone « $CLONE » conservé)."
rm -f "$prep_log"
wait_until 1200 is_off || die "Le clone ne s'est pas éteint : voir sa console."

info "Export vers $ova..."
"$VBOX" modifyvm "$CLONE" --natpf1 delete export
"$VBOX" export "$CLONE" --output "$(wslpath -w "$ova")" --ovf20 --options manifest,nomacs \
    --vsys 0 --vmname Debian --product "VM Debian de TP" --version "$version"

if [ "$KEEP_CLONE" -eq 0 ]; then
    "$VBOX" unregistervm "$CLONE" --delete
    success "Clone supprimé."
fi
success "OVA : $ova ($(du -h "$ova" | cut -f1))"
( cd "$(dirname "$ova")" && sha256sum "$(basename "$ova")" )
