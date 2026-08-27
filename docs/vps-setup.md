# Travailler depuis n'importe où avec Claude Code sur ton VPS

Ce guide explique comment faire tourner Claude Code **sur ton propre serveur** plutôt que
dans le sandbox cloud d'Anthropic, tout en gardant la possibilité de piloter la session
depuis ton téléphone, ton laptop ou un navigateur.

---

## 1. Ce qui peut — et ne peut pas — quitter le cloud d'Anthropic

Il faut distinguer deux choses :

| Composant | Peut tourner sur ton VPS ? | Détail |
|---|---|---|
| **L'exécution** (ton code, les fichiers, les commandes shell, git, les tests) | **Oui** | C'est ce que ce guide met en place. |
| **L'inférence du modèle** (Claude lui-même) | **Non**, sauf via un fournisseur tiers | Claude Code appelle `api.anthropic.com`. Alternatives : Amazon Bedrock, Google Cloud Agent Platform, Microsoft Foundry (voir §7). |

Autrement dit : tu peux sortir du **sandbox** cloud d'Anthropic dès aujourd'hui, mais pas du
**modèle** — sauf à passer par Bedrock/Vertex/Foundry, ce qui a des contreparties (§7).

---

## 2. Les trois approches possibles

| Approche | Où le code s'exécute | Ce qu'il te faut | Pour qui |
|---|---|---|---|
| **A. SSH + tmux** (recommandé) | Ton VPS | Un VPS + un client SSH | Toi, tout de suite |
| **B. Remote Control** | Ton VPS | Idem + un compte Pro/Max/Team/Enterprise | Piloter le VPS depuis le mobile/navigateur |
| **C. Self-hosted environments** | Ton infra | Plan **Team ou Enterprise**, runners à déployer et maintenir | Organisations |

L'approche **C** n'est pas disponible sur un compte individuel Pro/Max : elle est en beta
publique pour les plans Team et Enterprise, doit être activée par un Owner, et demande de
faire tourner et maintenir une flotte de *runners* (image, réseau, credentials git). Ce n'est
pas la bonne cible pour « un VPS perso ».

**Le bon combo pour toi : A + B.** Tu installes Claude Code sur le VPS (A), et tu actives
Remote Control (B) quand tu veux continuer depuis le téléphone.

---

## 3. Mise en place sur le VPS (approche A)

### 3.1 Installation automatique

Depuis ton VPS, en SSH :

```bash
git clone https://github.com/MrSat0/Sato.git
cd Sato
./scripts/setup-vps.sh
```

Le script installe `git`, `curl`, `tmux`, `ripgrep` puis Claude Code, et affiche un audit
de ta configuration SSH. Il est idempotent : tu peux le relancer sans risque.

### 3.2 Installation manuelle

Prérequis : Ubuntu 20.04+, Debian 10+, Alpine 3.19+, 4 Go de RAM, x64 ou ARM64.

```bash
# Dépendances
sudo apt update && sudo apt install -y git curl tmux ripgrep

# Claude Code (installateur natif, se met à jour tout seul)
curl -fsSL https://claude.ai/install.sh | bash

# Recharger le PATH puis vérifier
export PATH="$HOME/.local/bin:$PATH"
claude --version
claude doctor
```

> **Alternative pour un serveur** : le dépôt apt signé par Anthropic, si tu préfères gérer
> les mises à jour avec le reste du système. Voir la
> [doc d'installation](https://code.claude.com/docs/en/setup#install-with-linux-package-managers).

### 3.3 Connexion au compte

```bash
cd ~/Sato
claude
```

Puis `/login` et tu suis le lien affiché dans le terminal. Le VPS n'a pas de navigateur :
copie l'URL, ouvre-la sur ton poste, et colle le code de retour dans le terminal.

> N'utilise **pas** `ANTHROPIC_API_KEY` si tu veux Remote Control (§4) : cette
> fonctionnalité exige une connexion claude.ai, pas une clé API.

### 3.4 Sessions persistantes avec tmux

C'est ce qui te permet de fermer ton laptop sans tuer la session.

```bash
tmux new -s sato        # créer la session
claude                  # lancer Claude dedans
# Ctrl-b puis d         → se détacher (Claude continue de tourner)

tmux attach -t sato     # y revenir, depuis n'importe quelle machine
tmux ls                 # lister les sessions
```

---

## 4. Piloter le VPS depuis ton téléphone (approche B — Remote Control)

Remote Control connecte `claude.ai/code` ou l'app mobile Claude à une session qui tourne
**sur ton VPS**. L'exécution et l'accès aux fichiers restent chez toi ; seul le transcript
de la conversation transite par l'API pour synchroniser tes appareils.

Sur le VPS, dans le dossier du projet :

```bash
cd ~/Sato
claude remote-control --name "Sato VPS"
```

Le process affiche une URL de session (et un QR code avec la barre d'espace). Tu ouvres
cette URL sur ton téléphone ou dans un navigateur, et tu discutes avec la session comme
d'habitude.

Variantes utiles :

| Commande | Effet |
|---|---|
| `claude remote-control` | Mode serveur : plusieurs sessions à la demande |
| `claude --remote-control` (ou `--rc`) | Session interactive normale, pilotable aussi à distance |
| `/remote-control` (ou `/rc`) | Active Remote Control sur une session déjà en cours |
| `claude remote-control --spawn worktree` | Chaque session distante obtient son propre git worktree |

Conditions à respecter :

- Plan **Pro, Max, Team ou Enterprise** — les clés API ne sont pas supportées.
- Connexion via `claude auth login` (pas `claude setup-token`, dont le token est trop
  restreint).
- `ANTHROPIC_BASE_URL` doit pointer sur `api.anthropic.com` (donc pas de gateway LLM).
- Pas de Bedrock / Vertex / Foundry (voir §7 : c'est l'un **ou** l'autre).
- `DISABLE_TELEMETRY`, `DO_NOT_TRACK`, `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` et
  `DISABLE_GROWTHBOOK` doivent être **non définis** : ils cassent l'évaluation du feature
  flag dont dépend Remote Control.
- Lancer `claude` une fois dans le dossier du projet pour accepter le dialogue de confiance.

Aucun port entrant n'est ouvert sur le VPS : la session fait uniquement des requêtes HTTPS
sortantes puis attend le travail.

### Le garder allumé en permanence

Le script génère (sans l'activer) une unit systemd utilisateur :

```bash
systemctl --user enable --now claude-remote-control
loginctl enable-linger "$USER"   # survit à la déconnexion SSH
journalctl --user -u claude-remote-control -f
```

---

## 5. Se connecter au VPS depuis n'importe où

| Depuis | Outil |
|---|---|
| Android | Termux, JuiceSSH |
| iOS | Blink Shell, Termius |
| Laptop | `ssh`, ou VS Code / Cursor avec **Remote-SSH** (IDE local, exécution sur le VPS) |
| Navigateur | Remote Control (§4) |

Pour VS Code Remote-SSH, l'extension Claude Code s'installe côté serveur et travaille
directement sur les fichiers du VPS.

---

## 6. Durcissement SSH

Ton VPS devient la machine qui détient ton code et tes credentials git : sécurise-le.

Depuis ton poste, pousse ta clé publique :

```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub user@ton-vps
```

**Vérifie que la connexion par clé fonctionne dans un second terminal** avant de
désactiver le mot de passe — sinon tu te verrouilles dehors.

Ensuite, sur le VPS, dans `/etc/ssh/sshd_config` :

```
PasswordAuthentication no
PermitRootLogin no
KbdInteractiveAuthentication no
```

Puis :

```bash
sudo sshd -t && sudo systemctl reload ssh
sudo apt install -y fail2ban
sudo ufw allow OpenSSH && sudo ufw enable
```

Le script `setup-vps.sh` **n'applique pas** ces changements : il se contente de les auditer
et de te dire lesquels manquent. Une modification automatique de `sshd_config` est le moyen
le plus courant de perdre l'accès à un serveur distant.

---

## 7. Se passer complètement de l'API Anthropic

Claude Code peut router l'inférence vers un fournisseur tiers :

```bash
export CLAUDE_CODE_USE_BEDROCK=1     # Amazon Bedrock
export CLAUDE_CODE_USE_VERTEX=1      # Google Cloud Agent Platform
```

À savoir avant de basculer :

- Les modèles restent des modèles Claude, simplement servis par AWS/Google/Microsoft. Ce
  n'est pas de l'auto-hébergement de modèle.
- Tu **perds** Remote Control, les sessions cloud (`--cloud`), et `--teleport` : ces
  fonctionnalités exigent un compte Anthropic et `api.anthropic.com`.
- La facturation passe par le fournisseur, plus par ton abonnement.

Concrètement : si tu veux piloter ton VPS depuis ton téléphone, garde l'API Anthropic. Si
ta contrainte est réglementaire, Bedrock/Vertex est la voie, mais tu retombes sur SSH+tmux
uniquement.

---

## 8. Dépannage

| Symptôme | Cause probable | Correctif |
|---|---|---|
| `claude: command not found` | `~/.local/bin` absent du PATH | `export PATH="$HOME/.local/bin:$PATH"` dans `~/.bashrc` |
| `Remote Control requires a claude.ai subscription` | Authentifié par clé API | `unset ANTHROPIC_API_KEY` puis `claude auth login` |
| `Remote Control requires a full-scope login token` | Token issu de `claude setup-token` | `claude auth login` |
| `Remote Control is only available when using Claude via api.anthropic.com` | Bedrock/Vertex/Foundry ou `ANTHROPIC_BASE_URL` custom | Retirer la config du fournisseur tiers |
| `Couldn't verify Remote Control eligibility` | `DISABLE_TELEMETRY` / `DO_NOT_TRACK` défini, ou pas de réseau | Retirer la variable, réessayer |
| La recherche de fichiers échoue (Alpine) | ripgrep intégré incompatible musl | `apk add ripgrep` + `USE_BUILTIN_RIPGREP=0` |
| La session meurt quand je ferme SSH | Pas de tmux | Lancer Claude dans `tmux new -s sato` |

Diagnostic général : `claude doctor` (lecture seule, ne démarre pas de session).

---

## Références

- [Advanced setup](https://code.claude.com/docs/en/setup)
- [Remote Control](https://code.claude.com/docs/en/remote-control)
- [Self-hosted environments](https://code.claude.com/docs/en/self-hosted-environments)
- [Third-party integrations](https://code.claude.com/docs/en/third-party-integrations)
