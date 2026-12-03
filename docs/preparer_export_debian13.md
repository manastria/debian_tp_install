# preparer_export_debian13.sh

> Script : [`preparer_export_debian13.sh`](../preparer_export_debian13.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.


`preparer_export_debian13.sh` remet la VM Debian de TP à neuf avant l'export : il efface les données de Technitium, retire les accès et traces de mise au point, puis appelle `prepare-ova-export.sh`, qui **éteint la VM**. Il est destructif : le lancer sur un clone (ce que fait `hote/exporter_ova.sh`), pas sur la VM de mise au point. Options : `-y`, `--nom-fixe`, `--sans-zerofill`.

---

## Section utilisateur

### Description

Complète `prepare-ova-export.sh` avec ce qui est propre à cette VM : volume Docker, règle `sudo` de mise au point, clés SSH autorisées, `~/.history_backups`, dernières connexions.

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| `prepare-ova-export.sh` à côté du script | Nettoyage général | `ls prepare-ova-export.sh` |
| Docker et `~sysadmin/technitium` | Remise à zéro | `sudo docker compose version` |

### Syntaxe

`sudo ./preparer_export_debian13.sh [-y] [--nom-fixe] [--sans-zerofill]`

| Option | Argument | Défaut | Description |
|---|---|---|---|
| `-y`, `--yes` | — | non | Sans confirmation |
| `--nom-fixe` | — | non | Garde le nom de machine |
| `--sans-zerofill` | — | non | Plus rapide, `.ova` plus gros |

### Exemples d'utilisation

```bash
sudo ./preparer_export_debian13.sh
```

```
[OK]        Traces retirées.
  …
  ✔ Préparation terminée !
```

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Succès, la VM s'éteint |
| 1 | Option inconnue, refus ou échec |

---

## Section développeur

### Architecture interne

Confirmation → Technitium → traces → `source prepare-ova-export.sh`.

### Détail des choix techniques

`prepare-ova-export.sh` exige d'être sourcé ; sa confirmation reçoit `y` sur l'entrée standard.

### Dépendances externes

`docker`, `prepare-ova-export.sh`, `make_rclocal.sh`.

### Points d'extension

Une trace de plus : une ligne `rm` avant l'appel final.

```bash
rm -f /var/lib/exemple/etat
```

### Notes de maintenance

Par défaut, chaque import reçoit un nom aléatoire `vm-XXXXXXXX` (relais commun aux VM de TP).
