# verifier_recette_debian13.sh

> Script : [`verifier_recette_debian13.sh`](../verifier_recette_debian13.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.


`verifier_recette_debian13.sh` contrôle la VM Debian de TP de l'intérieur : `eth0`, services actifs ou désactivés, ports 53 et 67 libres, comptes, SSH, outils, Technitium préchargé, bannière. Il ne répare rien. `--technitium` démarre Technitium sans route vers Internet, teste son interface web puis l'arrête ; `--cle-export` n'affiche que les empreintes qui doivent différer d'un import à l'autre. L'import et les essais avec la Xubuntu et le SNS restent à faire à la main.

---

## Section utilisateur

### Description

À lancer après la fabrication, avant l'export (`hote/exporter_ova.sh` le fait) et après un import.

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| VM fabriquée par `debian13_build.sh` et redémarrée | Cible | `cat /etc/vm-version` |

### Syntaxe

`sudo ./verifier_recette_debian13.sh [--technitium] [--cle-export]`

| Option | Argument | Défaut | Description |
|---|---|---|---|
| `--technitium` | — | non | Essai réel de Technitium sans Internet |
| `--cle-export` | — | non | Nom, `machine-id`, empreinte de clé SSH |

### Exemples d'utilisation

```bash
sudo ./verifier_recette_debian13.sh --technitium
```

```
Technitium sans Internet
  OK     plus de route vers Internet
  OK     démarrage
  OK     interface web sur le port 5380
  OK     DNS à l'écoute sur le port 53
Tous les contrôles réussissent.
```

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Tout réussit |
| 1 | Option inconnue |
| 2 | Au moins un contrôle échoue |

---

## Section développeur

### Architecture interne

Une fonction `check_*` par thème ; `check "libellé" commande` compte les échecs.

### Détail des choix techniques

- `contains` capture la sortie avant `grep` : avec `pipefail`, `commande | grep -q` peut échouer par `SIGPIPE`.
- `--technitium` retire la route par défaut puis la rend avec `nmcli device reapply eth0`. La connexion SSH du même sous-réseau n'est pas coupée.

### Dépendances externes

`ss`, `nmcli`, `docker`, `curl`.

### Points d'extension

```bash
    check "mtr" command -v mtr
```

### Notes de maintenance

Sur une VM où l'étudiant a fixé une adresse, « profil « eth0 » automatique » échoue : c'est voulu.
