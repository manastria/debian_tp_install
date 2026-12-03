# install_issue_xubuntu.sh

> Script : [`install_issue_xubuntu.sh`](../install_issue_xubuntu.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.


`install_issue_xubuntu.sh` affiche sur les consoles texte, avant toute connexion, un tableau des interfaces et de leurs adresses IP. Malgré son nom, il convient aussi à Debian 13 quand le réseau est géré par NetworkManager. Il diffère de `install_issue.sh`, prévu pour `ifupdown`. Options : `--masquer-virtuelles` (cache `docker0`) et `--uninstall`.

---

## Section utilisateur

### Description

Un dispatcher NetworkManager reconstruit `/etc/issue` à partir de `/etc/issue.std` à chaque changement réseau, et `login-info-boot.service` à chaque démarrage.

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| NetworkManager | Événements réseau | `nmcli general status` |

### Syntaxe

`sudo ./install_issue_xubuntu.sh [--masquer-virtuelles] [--uninstall]`

| Option | Argument | Défaut | Description |
|---|---|---|---|
| `--masquer-virtuelles` | — | non | Cache les interfaces Docker |
| `--uninstall` | — | non | Restaure `/etc/issue` |

### Exemples d'utilisation

```bash
sudo ./install_issue_xubuntu.sh --masquer-virtuelles
```

Console obtenue :

```
VM Debian de TP, version 1.0 (2026-12-03)
Debian GNU/Linux 13 (trixie) debian tty1

 Interface | Type     | Adresse IP
 eth0      | Ethernet | 10.0.2.15/24
```

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Succès |
| 1 | Option inconnue, `nmcli` absent ou unité impossible à activer |

---

## Section développeur

### Architecture interne

Pré-vérifications → écriture du dispatcher → unité de démarrage → première génération.

### Détail des choix techniques

Sans l'unité de démarrage, une VM lancée sur un réseau sans DHCP garderait à l'écran l'adresse de sa session précédente : aucun événement ne régénère `/etc/issue`.

### Dépendances externes

NetworkManager, `ip`, `agetty`, `flock`.

### Points d'extension

```bash
EXCLUDE_IFACES='^(lo|veth|tun|tap)'
```

### Notes de maintenance

Pour changer le texte d'en-tête, modifier `/etc/issue.std`.
