# install_base_debian13.sh

> Script : [`install_base_debian13.sh`](../install_base_debian13.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.


`install_base_debian13.sh` pose le socle de la VM Debian 13 : mise à jour complète, outils de diagnostic (`ping`, `ip`, `ss`, `dig`, `tcpdump`, `traceroute`, `curl`), les éditeurs `nano` et `micro`, manuels, complétion, clavier français, fuseau Europe/Paris, `sudo` pour le compte étudiant et connexion SSH de `root` interdite. Il ne bascule **pas** le réseau vers NetworkManager (voir `install_network-manager.sh`) et n'installe ni Docker ni serveur. Option utile : `-u NOM` si le compte étudiant n'est pas `sysadmin`.

---

## Section utilisateur

### Description

Première étape de `debian13_build.sh`. La liste des paquets est en tête du script ; chacun répond à un usage du cahier des charges.

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| Debian | Système cible | `cat /etc/os-release` |
| Compte étudiant | Reçoit `sudo` | `id sysadmin` |
| Shell root | `sudo` peut être absent | `id -u` |

### Syntaxe

`./install_base_debian13.sh [-u|--user NOM]`

| Option | Argument | Défaut | Description |
|---|---|---|---|
| `-u`, `--user` | nom | `sysadmin` | Compte ajouté au groupe `sudo` |

### Exemples d'utilisation

```bash
su -
./install_base_debian13.sh
```

```
[OK]        Paquets installés.
[OK]        Clavier français, fuseau Europe/Paris.
[OK]        sysadmin est dans le groupe sudo (effectif à la prochaine session).
[OK]        SSH actif, connexion directe de root interdite.
```

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Succès |
| 1 | Option inconnue, système non Debian, compte absent, échec d'APT ou SSH invalide |

---

## Section développeur

### Architecture interne

`setup_logging` → `check_prerequisites` → `install_packages` → `configure_locale` → `configure_sudo_student` → `configure_ssh`.

### Détail des choix techniques

- `--no-install-recommends` : la VM doit rester légère.
- `micro` (ajouté le 6 décembre 2026) : c'est l'éditeur des consignes des cours qui précèdent le cours `vi` (036 dans le dépôt `cours_astro`) ; `vi` (`vim.tiny`, installé d'office) le remplace ensuite. Le paquet se déclare comme `editor` avec la priorité 40, comme `nano` : en mode automatique, `editor` reste `nano`, et `micro` devient un choix de `update-alternatives --config editor`.
- SSH réglé par un fichier de `sshd_config.d` : la première valeur lue l'emporte, le fichier du paquet reste intact.
- Groupe `sudo` plutôt que les groupes `adminpwd`/`admins` de `configure-sudo.sh` : c'est celui que les étudiants retrouvent partout.

### Dépendances externes

`apt-get`, `timedatectl`, `usermod`, `sshd`.

### Points d'extension

Ajouter un paquet : une entrée dans `PACKAGES`, avec l'usage qui le justifie en commentaire.

```bash
    tcpdump traceroute curl ca-certificates mtr-tiny   # nouvel usage
```

### Notes de maintenance

Un paquet ajouté ici mérite aussi une ligne dans `check_tools` de `verifier_recette_debian13.sh`.
