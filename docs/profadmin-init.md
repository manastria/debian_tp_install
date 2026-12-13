# profadmin-init.sh

> Script : [`profadmin-init.sh`](../profadmin-init.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.

`profadmin-init.sh` crée (ou remet à jour) le compte enseignant `profadmin` sur une VM Xubuntu ou Debian : un compte système d'UID inférieur à 1000 (990 par défaut), donc absent de l'écran de connexion, dont le home est `/var/lib/profadmin`. Il lui donne le mot de passe de laboratoire `netlab123`, des droits `sudo`, et met à jour son environnement habituel (dotfiles gérés par `yadm`). Il ne touche pas aux comptes des étudiants et ne prépare pas l'export de la VM : c'est le rôle de `prepare-ova-export.sh`. Il est rejouable sans risque ; `PROFADMIN_PASSWORD=""` l'empêche de rétablir le mot de passe.

---

## Section utilisateur

### Description

Le compte sert à dépanner les étudiants avec l'environnement de l'enseignant (zsh, tmux, vim, alias git…). Il n'est pas visible sur l'écran de connexion : on s'y connecte en SSH, avec `su - profadmin` ou depuis `sudo -iu profadmin`.

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| Root | Création du compte, `sudoers` | `id -u` vaut 0 |
| `yadm`, `git` | Dotfiles (installés par le script s'ils manquent) | `yadm version` |
| Accès à github.com | Dépôt `manastria/dotfile` | `git ls-remote https://github.com/manastria/dotfile.git` |

### Syntaxe

`sudo ./profadmin-init.sh`, réglé par des variables d'environnement :

| Variable | Défaut | Description |
|---|---|---|
| `PROFADMIN_USER` | `profadmin` | Nom du compte |
| `PROFADMIN_UID` | `990` | UID système (< 1000) ; le script s'arrête si l'UID est pris |
| `PROFADMIN_HOME` | `/var/lib/<compte>` | Répertoire personnel |
| `PROFADMIN_PASSWORD` | `netlab123` | Mot de passe de laboratoire ; vide = ne pas toucher au mot de passe |
| `PROFADMIN_PASS_HASH` | — | Hash `openssl passwd -6`, prioritaire sur `PROFADMIN_PASSWORD` |
| `PROFADMIN_SSH_KEY` | — | Clé publique SSH à autoriser (une ligne) |
| `PROFADMIN_SUDO_NOPASSWD` | `0` | `1` : `sudo` sans mot de passe |
| `PROFADMIN_DOTFILES` | `1` | `0` : ne pas installer ni mettre à jour les dotfiles |
| `PROFADMIN_DOTFILES_BRANCH` | `master` | Branche des dotfiles ; un dépôt `yadm` existant y est basculé |

### Exemples d'utilisation

```bash
sudo ./profadmin-init.sh
```

```
[profadmin] le compte profadmin existe deja, aucune creation.
[profadmin] definition du mot de passe de laboratoire.
[INFO]      profadmin : dépôt déjà présent, mise à jour.
[OK]        profadmin : dotfiles appliqués (ba801ce du 2026-12-09).
[profadmin] OK : absent de /home.
```

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Succès |
| 1 | Pas root, UID déjà pris, ou fichier `sudoers` invalide. Un échec de mise à jour des dotfiles n'arrête pas le script (message `ATTENTION`). |

---

## Section développeur

### Architecture interne

Le script est linéaire, en neuf étapes numérotées dans le fichier : compte, mot de passe, droits `sudo`, masquage à l'écran de connexion, arborescence, profil shell, clé SSH, dotfiles, vérifications.

### Détail des choix techniques

- **UID < 1000 et `SystemAccount=true`** : LightDM (via AccountsService) ne liste que les comptes ordinaires. L'UID inférieur à 1000 suffit ; le fichier `/var/lib/AccountsService/users/profadmin` garantit le masquage même si l'UID change. Le home est hors de `/home` pour la même raison, d'où le soin pris par `prepare-ova-export.sh` de nettoyer aussi `/var/lib/profadmin`.
- **Mot de passe `netlab123`** : mot de passe de laboratoire, écrit partout, comme celui de `sysadmin`. Il est rétabli à chaque exécution. `PROFADMIN_PASSWORD="…"` s'écrit avec `-` et non `:-` pour distinguer « non défini » (défaut) de « vide » (ne pas toucher).
- **Dotfiles par `yadm`** : le script appelle `install_dotfiles_yadm.sh` (même logique que sur la VM Debian 13) : `yadm pull` si le dépôt existe, `yadm clone` sinon, puis sous-modules. Un dépôt existant est basculé sur `master` (ancienne `main`) ou sur la branche demandée.
- **Pas de bloc `PATH` dans `.bashrc` quand `yadm` gère le home** (dotfiles demandés, ou dépôt `yadm` déjà présent) : le `.bashrc` du dépôt met déjà `~/bin` dans le `PATH`. Un bloc ajouté par le script salirait un fichier suivi par `yadm` ; si une ancienne version en a laissé un, le script le retire.

### Dépendances externes

`useradd`, `usermod`, `chpasswd`, `visudo`, `yadm` (paquet `yadm`), `git`, accès à github.com.

### Points d'extension

Autre dépôt de dotfiles : changer la constante `DOTFILES_URL` de `install_dotfiles_yadm.sh`.

### Notes de maintenance

- Les dotfiles sont réappliqués à chaque exécution, réseau requis ; sans réseau le script continue et signale l'échec.
- Un script appelant qui installe lui-même les dotfiles (cas de `debian13_build.sh`, étape 6, avec son option de branche) passe `PROFADMIN_DOTFILES=0`, sinon le premier clonage se ferait sur la branche publiée avant la sienne.
- Le script ne fait pas partie de `prepare-ova-export.sh` : lancer d'abord `profadmin-init.sh`, puis la préparation de l'export.
