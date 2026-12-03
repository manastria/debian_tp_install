# install_services_desactives.sh

> Script : [`install_services_desactives.sh`](../install_services_desactives.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.


`install_services_desactives.sh` installe `dnsmasq` et `nginx` sans qu'aucun ne démarre, ni à l'installation ni au démarrage, et dépose l'exemple `/etc/dnsmasq.d/tp.conf`. Tel que livré, cet exemple ne distribue aucune adresse (`dhcp-range` commenté) et ne prend pas le port 53 (`port=0`). Il n'adapte aucune adresse : c'est le travail de l'activité. Relancé, il remet les services à l'arrêt et restaure `tp.conf`.

---

## Section utilisateur

### Description

En séance : adapter `tp.conf`, vérifier avec `dnsmasq --test --conf-file=/etc/dnsmasq.d/tp.conf`, puis `sudo systemctl restart dnsmasq`. Pour le web : `sudo systemctl start nginx`.

`dnsmasq --test` seul ne lit pas `/etc/dnsmasq.d` sous Debian : il faut nommer le fichier.

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| Accès aux dépôts | Installation | `apt-get update` |

### Syntaxe

`sudo ./install_services_desactives.sh` (aucune option, hors `-h`).

| Option | Argument | Défaut | Description |
|---|---|---|---|
| `-h`, `--help` | — | — | Affiche l'aide |

### Exemples d'utilisation

```bash
sudo ./install_services_desactives.sh
```

```
[OK]        Paquets installés : dnsmasq nginx
[OK]        Exemple : /etc/dnsmasq.d/tp.conf
[OK]        dnsmasq désactivé et arrêté.
[OK]        nginx désactivé et arrêté.
```

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Succès |
| 1 | Échec d'installation, `tp.conf` invalide ou service encore actif |

---

## Section développeur

### Architecture interne

`block_service_start` → `install_packages` → `install_tp_conf` → `disable_services`.

### Détail des choix techniques

- `/usr/sbin/policy-rc.d` temporaire : les paquets ne démarrent pas leur service à l'installation.
- Sauvegarde de `tp.conf` en `.dpkg-bak` : suffixe que `dnsmasq` ignore dans `/etc/dnsmasq.d`.

### Dépendances externes

`apt-get`, `systemctl`, `dnsmasq`.

### Points d'extension

```bash
readonly SERVICES=(dnsmasq nginx chrony)
```

### Notes de maintenance

L'essai d'un échange DHCP réel avec `tp.conf` adapté demande une seconde VM.
