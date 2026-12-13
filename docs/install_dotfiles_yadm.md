# install_dotfiles_yadm.sh

> Script : [`install_dotfiles_yadm.sh`](../install_dotfiles_yadm.sh)

## En bref

> Paragraphe de rappel, à coller tel quel dans le mémo.


`install_dotfiles_yadm.sh` clone `manastria/dotfile` avec `yadm` pour chaque compte donné par `-u` et remplace les `.bashrc` et `.profile` de Debian par ceux du dépôt. Il ne change pas le shell de connexion et n'installe pas `zsh`. Options : `-u NOM` (répétable, obligatoire) et `--branch B`. Sans `--branch`, c'est `master`, la branche publiée du dépôt, qui peut être en retard sur la branche de développement (`dev1`). Un compte déjà équipé est basculé sur cette branche.

---

## Section utilisateur

### Description

Un compte déjà équipé est mis à jour par `yadm pull`. Sur la VM « Debian », seul
`profadmin` est équipé : les étudiants travaillent avec la configuration de Debian.

### Prérequis

| Outil | Rôle | Commande de vérification |
|---|---|---|
| `yadm`, `git` | Clonage | `yadm --version` |
| Accès à github.com | Dépôt public | `git ls-remote https://github.com/manastria/dotfile.git` |

### Syntaxe

`sudo ./install_dotfiles_yadm.sh -u NOM [-u NOM]... [--branch B]`

| Option | Argument | Défaut | Description |
|---|---|---|---|
| `-u`, `--user` | nom | obligatoire | Compte à configurer |
| `--branch` | branche | `master` | Branche à suivre ; un dépôt existant y est basculé |

### Exemples d'utilisation

```bash
sudo ./install_dotfiles_yadm.sh -u profadmin
```

```
[INFO]      profadmin : clonage des dotfiles...
[OK]        profadmin : dotfiles appliqués (bf2426a du 2026-02-05).
```

La note « Local files with content that differs… » de `yadm clone` est normale : le script remplace ensuite ces fichiers.

### Codes de retour

| Code | Signification |
|---|---|
| 0 | Succès |
| 1 | Option inconnue, aucun compte, compte absent, `yadm` absent ou clonage impossible |

---

## Section développeur

### Architecture interne

`main` → `apply_dotfiles` par compte → `as_user` (`runuser` avec `HOME` du compte).

### Détail des choix techniques

`yadm checkout -- "$home"` après le clonage : sans lui, les fichiers déjà présents restent ceux de Debian.

### Dépendances externes

`runuser`, `yadm` ≥ 3, `git`.

### Points d'extension

```bash
readonly DOTFILES_URL="https://github.com/manastria/dotfile.git"
```

### Notes de maintenance

Les dotfiles copient l'historique dans `~/.history_backups` à chaque déconnexion ; `preparer_export_debian13.sh` efface ce dossier avant l'export.
