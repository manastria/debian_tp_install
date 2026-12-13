# debian13_build.sh

> Script : [`debian13_build.sh`](../debian13_build.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.


`debian13_build.sh` fabrique la VM **Debian** des TP réseau à partir d'une installation minimale de Debian 13 : outils de diagnostic, `sudo`, compte `profadmin`, Docker avec Technitium préchargé et arrêté, `dnsmasq` et `nginx` désactivés, dotfiles pour `profadmin` seulement, bannière avec adresse IP, interface `eth0` sous NetworkManager. Il enchaîne les autres scripts du dépôt et se relance sans risque. Il ne prépare **pas** l'export : c'est le rôle de `hote/exporter_ova.sh`. Options courantes : `--version X.Y` et `--proxy http://…`. Un redémarrage est nécessaire à la fin.

---

## Section utilisateur

### Description

La VM répond au cahier des charges « VM Debian » (décembre 2026) : une VM en console, légère, qui tient le rôle du serveur à côté du pare-feu SNS et d'une Xubuntu, sans Internet en séance.

### Fabrication complète

1. Installer Debian 13 en configuration minimale (netinst) : utilisateur `sysadmin`, serveur SSH, clavier français, aucun bureau.
2. Copier le dépôt dans la VM, puis depuis un shell root (`su -`, `sudo` n'existe pas encore) :
   `./debian13_build.sh --version 1.0`
3. Redémarrer : `systemctl reboot`.
4. Contrôler : `sudo ./verifier_recette_debian13.sh --technitium`.
5. Éteindre la VM et prendre un instantané.
6. Depuis WSL : `./hote/exporter_ova.sh --cle '<clé>' --dossier /mnt/c/…`.
7. Importer le `.ova` sur un poste du labo et passer la recette manuelle (voir plus bas).

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| Debian 13 | Système cible | `grep VERSION_ID /etc/os-release` |
| Compte `sysadmin` | Compte étudiant, créé à l'installation | `id sysadmin` |
| Accès Internet (direct ou proxy) | Paquets, image Technitium, dotfiles | `curl -I https://deb.debian.org` |

### Syntaxe

`./debian13_build.sh [--version X.Y] [--proxy URL] [--branche-dotfiles B]`

| Option | Argument | Défaut | Description |
|---|---|---|---|
| `--version` | `X.Y` | `1.0` | Version affichée sur la console et dans le nom du `.ova` |
| `--proxy` | URL | aucun | Proxy HTTP, pendant la fabrication seulement |
| `--branche-dotfiles` | branche | branche publiée | Branche de `manastria/dotfile` |

Les clés publiques de `files/profadmin/authorized_keys` sont autorisées pour
`profadmin`. Elles restent dans le `.ova`.

Le compte a le mot de passe de laboratoire `netlab123`, comme `sysadmin`. Il sert
à dépanner sur place et à `sudo`. `sudo passwd profadmin` reste autorisé sans mot
de passe (`/etc/sudoers.d/profadmin-passwd`) : qui détient une clé peut donc
changer ce mot de passe, puis devenir `root`.

Variables facultatives : `PROFADMIN_PASSWORD`, `PROFADMIN_PASS_HASH` (`openssl passwd -6`), `PROFADMIN_SSH_KEY`, `PROFADMIN_UID`.

### Exemples d'utilisation

```bash
# Avec un autre mot de passe que netlab123 pour le compte enseignant
export PROFADMIN_PASS_HASH="$(openssl passwd -6)"
./debian13_build.sh --version 1.0

# Derrière le proxy du lycée, détaché d'une session SSH (le réseau est reconfiguré)
systemd-run --unit=fabrication -E HOME=/root \
    /bin/bash /root/debian_tp_install/debian13_build.sh --proxy http://172.16.0.1:3128
journalctl -fu fabrication
```

Fin d'une exécution :

```
[OK]        Profil « eth0 » en adressage automatique.
[OK]        Fabrication terminée.
[ATTENTION] Redémarrer maintenant : systemctl reboot
[ATTENTION] Puis contrôler : sudo ./verifier_recette_debian13.sh
```

### Recette à faire à la main

`verifier_recette_debian13.sh` ne peut pas vérifier ces points :

- l'import du `.ova` et le premier démarrage sur un poste du labo ;
- la connexion SSH depuis la Xubuntu ;
- deux imports différents : `sudo verifier_recette_debian13.sh --cle-export` sur chacun ;
- les VM `SNS`, `Debian` et `Xubuntu` ensemble sur un même poste.

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Succès, redémarrage à faire |
| 1 | Option inconnue ou échec d'une étape (arrêt immédiat) |

---

## Section développeur

### Architecture interne

`proxy_on` → socle → `command-not-found` → `create_teacher` → Docker/Technitium → `dnsmasq`/`nginx` → dotfiles → relais de premier démarrage → `write_version_and_issue` + bannière → `eth0`, NetworkManager, `configure_eth0_profile`. `proxy_off` est posé sur `EXIT`.

### Détail des choix techniques

- **Le réseau en dernier** : la bascule peut couper une session SSH et le renommage en `eth0` demande un redémarrage.
- **`profadmin` en UID 950** : l'UID 990 par défaut de `profadmin-init.sh` est pris par `messagebus` sous Debian 13.
- **NetworkManager sans recommandations** (installé par le socle) : ni Wi-Fi ni ModemManager.
- **Profil `eth0` lié au nom d'interface**, pas à l'adresse MAC, qui change à l'import.
- **`NetworkManager-wait-online` désactivé** : sur un réseau interne sans DHCP, il retarderait le démarrage.
- **Docker des paquets Debian** : `docker-compose` de Debian 13 est la version 2 (`docker compose`).

### Dépendances externes

Scripts du dépôt appelés : `install_base_debian13.sh`, `install_command-not-found.sh`, `profadmin-init.sh`, `install_docker_technitium.sh`, `install_services_desactives.sh`, `install_dotfiles_yadm.sh`, `make_rclocal.sh`, `install_issue_xubuntu.sh`, `install_eth0.sh`, `install_network-manager.sh`.

### Points d'extension

Ajouter une étape : un script autonome, puis une ligne `step` dans `main`.

```bash
step "10/10 Nouvelle étape"; bash "$SCRIPT_DIR/install_nouveau.sh"
```

### Notes de maintenance

- L'option `--proxy` n'a pas été essayée contre un vrai proxy.
- Nouvelle version de Technitium : changer l'étiquette dans `files/technitium/compose.yaml`, essayer, puis incrémenter `--version`.
