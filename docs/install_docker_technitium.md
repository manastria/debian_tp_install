# install_docker_technitium.sh

> Script : [`install_docker_technitium.sh`](../install_docker_technitium.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.


`install_docker_technitium.sh` installe Docker et `docker compose` depuis les paquets Debian, place les réseaux Docker en `10.200.0.0/16`, dépose `compose.yaml` dans `~sysadmin/technitium`, télécharge l'image de Technitium et crée le conteneur **sans le démarrer**. Il ajoute `sysadmin` au groupe `docker` : on tape `docker` sans `sudo`. Il diffère de `install-docker.sh` des dotfiles, qui utilise le dépôt de Docker. La version de Technitium se change dans `files/technitium/compose.yaml`.

---

## Section utilisateur

### Description

En séance, l'étudiant n'a qu'à faire `cd ~/technitium` puis `docker compose up -d` ; l'interface web répond sur le port 5380. Au premier accès, Technitium propose son compte par défaut (`admin` / `admin`).

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| Debian 13 | `docker-compose` y est la version 2 | `apt-cache policy docker-compose` |
| Accès Internet | Paquets et image | `curl -I https://registry-1.docker.io` |

### Syntaxe

`sudo ./install_docker_technitium.sh [-u|--user NOM]`

| Option | Argument | Défaut | Description |
|---|---|---|---|
| `-u`, `--user` | nom | `sysadmin` | Compte qui reçoit le dossier `technitium` |

### Exemples d'utilisation

```bash
sudo ./install_docker_technitium.sh
```

```
[OK]        Docker version 26.1.5+dfsg1, build a72d7cd ; compose 2.26.1-4
[OK]        sysadmin est dans le groupe docker (effectif à la prochaine session).
[OK]        Fichier Compose : /home/sysadmin/technitium/compose.yaml
[OK]        Image chargée, conteneur créé et arrêté.
```

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Succès |
| 1 | Option inconnue, compte ou fichier Compose absent, échec d'installation ou de téléchargement |

---

## Section développeur

### Architecture interne

`check_prerequisites` → `configure_daemon` → `install_docker` → `grant_docker_group` → `install_compose_file` → `load_image`.

### Détail des choix techniques

- `daemon.json` écrit **avant** l'installation : le pont `docker0` n'est jamais créé en `172.17.0.0/16`.
- Groupe `docker` : il équivaut aux droits `root`, ce qui est accepté sur cette VM de labo.
- `network_mode: host` : le DHCP a besoin des trames de diffusion.
- `pull_policy: never` : aucun téléchargement possible en séance.
- `restart: "no"` : Technitium ne revient pas seul après un redémarrage (un seul DHCP par réseau).

### Dépendances externes

`apt-get`, `systemctl`, Docker Hub.

### Points d'extension

Changer de version :

```yaml
    image: technitium/dns-server:X.Y.Z
```

### Notes de maintenance

- `daemon.json` est écrasé à chaque exécution.
- `preparer_export_debian13.sh` efface le volume `technitium_config` avant l'export.
