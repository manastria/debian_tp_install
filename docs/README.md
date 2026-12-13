# Documentation

Index du répertoire `docs/`. **Toute page ajoutée ici doit être référencée
ci-dessous** ; une page absente de cet index est considérée comme oubliée.
Une page dont le script est supprimé disparaît de `docs/` et de cet index.

Convention : une page Markdown par script, nommée d'après le script **sans
son extension** (`install_tp.sh` → `install_tp.md`). Les liens vers les
scripts s'écrivent en relatif depuis `docs/` : `../install_tp.sh`.
La structure imposée pour chaque page est décrite dans
[CLAUDE.md](../CLAUDE.md), section *Documentation des scripts*.

## Pages de scripts

- [`configure-sudo.sh`](configure-sudo.md) — groupes sudo de labo (`adminpwd` avec mot de passe, `admins` sans).
- [`install_command-not-found.sh`](install_command-not-found.md) — installe `command-not-found` et reconstruit sa base de suggestions.
- [`install_dotfiles_yadm.sh`](install_dotfiles_yadm.md) — clone ou met à jour les dotfiles (`yadm`) d'un ou plusieurs comptes.
- [`install_eth0.sh`](install_eth0.md) — noms d'interfaces classiques (`eth0`) via `net.ifnames=0` dans GRUB, sur Debian.
- [`install_network-manager.sh`](install_network-manager.md) — bascule du réseau Debian d'ifupdown vers NetworkManager.
- [`install_telnetd.sh`](install_telnetd.md) — telnet (client et serveur) installé, serveur désactivé et port 23 fermé, pour le cours SSH.
- [`install_virt.sh`](install_virt.md) — outils invité selon l'hyperviseur détecté (VirtualBox, VMware).
- [`install_wireshark.sh`](install_wireshark.md) — Wireshark avec capture sans root (groupe `wireshark`), vérifiée par une capture d'essai.
- [`make_rclocal.sh`](make_rclocal.md) — relais `rc.local` de réinitialisation au premier démarrage d'un clone.
- [`prepare-ova-export.sh`](prepare-ova-export.md) — nettoyage complet, zerofill et armement du relais avant export en `.ova`.
- [`profadmin-init.sh`](profadmin-init.md) — compte enseignant `profadmin` (UID < 1000, masqué de l'écran de connexion), mot de passe de labo et dotfiles `yadm`.

---

Les pages consacrées au domaine Active Directory (`diagnostic-ad.md`,
`journal-ad-N212-32.md`, `cache-sssd.md`) ont été transférées vers le dépôt
`reseau-labo-provisioning`, dédié aux machines physiques du labo. Il n'y a
pas d'AD sur les VM de TP.
