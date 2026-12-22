# exporter_ova.sh

> Script : [`hote/exporter_ova.sh`](../hote/exporter_ova.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.


`exporter_ova.sh` produit sous WSL le fichier `Debian-TP-vX.Y.ova` à partir de la VM de mise au point, sans la modifier : clone, 1 processeur et 1 Go, recette, remise à neuf, export sous le nom `Debian`, suppression du clone. Il s'arrête si la recette échoue. La VM source doit être éteinte et accessible avec la clé donnée par `--cle`. Il n'envoie rien : la diffusion par torrent reste à faire.

---

## Section utilisateur

### Description

Le script tourne sur le poste, pas dans la VM. Il pilote `VBoxManage.exe` et `ssh.exe`.

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| WSL et VirtualBox pour Windows | Pilotage | `"/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe" --version` |
| Clé SSH autorisée pour `sysadmin` | Commandes dans le clone | `ssh.exe -i <clé> …` |
| Mot de passe de `sysadmin` | `sudo` dans le clone (variable `VM_MDP`, défaut `netlab123`) | `sudo -v` |

La VM de mise au point garde un `sudo` avec mot de passe, comme celle des
étudiants. Le script crée `/etc/sudoers.d/zz-labo-dev` dans le clone seulement,
et la préparation la retire avant l’export.

### Syntaxe

`./hote/exporter_ova.sh --cle CHEMIN [options]`

| Option | Argument | Défaut | Description |
|---|---|---|---|
| `--cle` | chemin Windows | obligatoire | Clé privée SSH |
| `--vm` | nom | `Debian-13` | VM source |
| `--dossier` | chemin WSL sous `/mnt` | dossier courant | Destination du `.ova` |
| `--nom-fixe` | — | non | Pas de nom aléatoire |
| `--sans-zerofill` | — | non | Essais rapides |
| `--garder-clone` | — | non | Conserve le clone |

### Exemples d'utilisation

```bash
./hote/exporter_ova.sh --cle 'C:\Users\moi\.ssh\id_vm_labo' --dossier /mnt/c/Users/moi/Downloads
```

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Succès |
| 1 | Prérequis manquant, recette en échec ou erreur de VirtualBox |

---

## Section développeur

### Architecture interne

Contrôles → clone → réglages → démarrage → copie des scripts → recette → préparation → attente de l'arrêt → export → suppression du clone.

### Détail des choix techniques

- `ssh.exe` : la redirection de port NAT écoute sur le `localhost` de Windows.
- La réussite de la préparation se lit sur l'état de la VM : la connexion SSH est coupée avant la fin.
- Port `2223`, pour ne pas gêner une redirection `2222` existante.
- Attente de la fin du démarrage (`systemctl is-system-running --wait`) : SSH répond avant que Docker soit prêt.
- Scripts copiés dans `/run/export` (en mémoire) : ils ne restent pas dans l’image.
- Clone placé hors de tout groupe VirtualBox avant l’export.
- Export avec `--options manifest,nomacs` : les adresses MAC ne sont pas écrites dans le `.ova`, chaque import en reçoit une nouvelle. Sans `nomacs`, celle du clone part dans le fichier.

### Dépendances externes

`VBoxManage.exe` (VirtualBox 7), `ssh.exe`, `tar`, `wslpath`.

### Points d'extension

```bash
"$VBOX" modifyvm "$CLONE" --cpus 1 --memory 1536
```

### Notes de maintenance

Après un échec, le clone `Debian-TP` reste : l’éteindre et le supprimer avant de relancer (`VBoxManage unregistervm Debian-TP --delete`).
