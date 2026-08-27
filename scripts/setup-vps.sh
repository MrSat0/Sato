#!/usr/bin/env bash
#
# setup-vps.sh — Installe Claude Code sur un VPS Linux et prépare un poste de
# travail persistant accessible depuis n'importe où.
#
# Le script est idempotent : il peut être relancé sans effet de bord.
# Il ne modifie JAMAIS la configuration SSH ; il se contente de l'auditer.
#
# Usage:
#   ./scripts/setup-vps.sh [--no-systemd] [--project-dir <chemin>]
#
# Voir docs/vps-setup.md pour le guide complet.

set -euo pipefail

PROJECT_DIR="${PWD}"
WITH_SYSTEMD=1

usage() {
  sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --no-systemd)   WITH_SYSTEMD=0; shift ;;
    --project-dir)  PROJECT_DIR="${2:?--project-dir demande un chemin}"; shift 2 ;;
    -h|--help)      usage 0 ;;
    *)              printf 'Option inconnue: %s\n\n' "$1" >&2; usage 1 ;;
  esac
done

# ---------------------------------------------------------------- utilitaires

BOLD=''; DIM=''; RED=''; GREEN=''; YELLOW=''; RESET=''
if [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ]; then
  BOLD=$(tput bold 2>/dev/null || true)
  DIM=$(tput dim 2>/dev/null || true)
  RED=$(tput setaf 1 2>/dev/null || true)
  GREEN=$(tput setaf 2 2>/dev/null || true)
  YELLOW=$(tput setaf 3 2>/dev/null || true)
  RESET=$(tput sgr0 2>/dev/null || true)
fi

step() { printf '\n%s==>%s %s%s%s\n' "$GREEN" "$RESET" "$BOLD" "$1" "$RESET"; }
ok()   { printf '  %s✓%s %s\n' "$GREEN" "$RESET" "$1"; }
warn() { printf '  %s!%s %s\n' "$YELLOW" "$RESET" "$1"; }
fail() { printf '  %s✗%s %s\n' "$RED" "$RESET" "$1"; }
note() { printf '  %s%s%s\n' "$DIM" "$1" "$RESET"; }

have() { command -v "$1" >/dev/null 2>&1; }

CURRENT_USER="${USER:-$(id -un)}"

SUDO=''
if [ "$(id -u)" -ne 0 ]; then
  if have sudo; then
    SUDO='sudo'
  else
    warn "Ni root ni sudo : l'installation des paquets système sera ignorée."
  fi
fi

# ------------------------------------------------------- 1. système & paquets

step 'Détection du système'

PKG=''
for candidate in apt-get dnf apk; do
  if have "$candidate"; then PKG="$candidate"; break; fi
done

OS_NAME='inconnu'
if [ -r /etc/os-release ]; then
  # shellcheck disable=SC1091
  OS_NAME=$(. /etc/os-release && printf '%s %s' "${NAME:-?}" "${VERSION_ID:-}")
fi
ok "$OS_NAME ($(uname -m)), gestionnaire de paquets : ${PKG:-aucun détecté}"

MEM_MB=$(awk '/MemTotal/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo 0)
if [ "$MEM_MB" -gt 0 ] && [ "$MEM_MB" -lt 3500 ]; then
  warn "RAM détectée : ${MEM_MB} Mo. Claude Code recommande 4 Go minimum."
fi

step 'Installation des dépendances (git, curl, tmux, ripgrep)'

DEPS='git curl tmux ripgrep'
MISSING=''
for bin in git curl tmux rg; do
  have "$bin" || MISSING="$MISSING $bin"
done

if [ -z "$MISSING" ]; then
  ok 'Toutes les dépendances sont déjà présentes.'
elif [ -z "$PKG" ] || { [ "$(id -u)" -ne 0 ] && [ -z "$SUDO" ]; }; then
  warn "Manquant :$MISSING — installe-les manuellement."
else
  case "$PKG" in
    apt-get)
      $SUDO apt-get update -qq
      # shellcheck disable=SC2086
      $SUDO apt-get install -y $DEPS
      ;;
    dnf)
      # shellcheck disable=SC2086
      $SUDO dnf install -y $DEPS
      ;;
    apk)
      # Alpine : bash/curl absents par défaut, libgcc/libstdc++ requis au runtime.
      $SUDO apk add --no-cache bash curl git tmux ripgrep libgcc libstdc++
      ;;
  esac
  ok 'Dépendances installées.'
fi

if [ "$PKG" = 'apk' ]; then
  note 'Alpine : pense à définir USE_BUILTIN_RIPGREP=0 dans ~/.claude/settings.json'
fi

# ------------------------------------------------------------ 2. Claude Code

step 'Installation de Claude Code'

export PATH="$HOME/.local/bin:$PATH"

if have claude; then
  ok "Déjà installé : $(claude --version 2>/dev/null || echo 'version inconnue')"
  note 'Les installations natives se mettent à jour automatiquement en arrière-plan.'
else
  curl -fsSL https://claude.ai/install.sh | bash
  hash -r 2>/dev/null || true
  if have claude; then
    ok "Installé : $(claude --version 2>/dev/null || echo '?')"
  else
    fail "Installation terminée mais 'claude' est introuvable dans le PATH."
    note 'Vérifie ~/.local/bin/claude puis relance ce script.'
    exit 1
  fi
fi

step 'Configuration du PATH'

PATH_LINE='export PATH="$HOME/.local/bin:$PATH"'
PATH_ADDED=0
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
  [ -f "$rc" ] || continue
  if grep -qF "$PATH_LINE" "$rc"; then
    ok "$(basename "$rc") : déjà configuré"
  else
    printf '\n# Claude Code\n%s\n' "$PATH_LINE" >> "$rc"
    ok "$(basename "$rc") : PATH ajouté"
    PATH_ADDED=1
  fi
done
if [ "$PATH_ADDED" -eq 1 ]; then
  note 'Ouvre un nouveau shell (ou source ton rc) pour en profiter.'
fi

# ------------------------------------------------------------- 3. audit SSH

step 'Audit de la configuration SSH (lecture seule)'

SSHD_CONFIG='/etc/ssh/sshd_config'
if [ ! -r "$SSHD_CONFIG" ]; then
  note "Pas de droit de lecture sur $SSHD_CONFIG — audit ignoré."
else
  # `sshd -T` donne la configuration réellement effective (includes et
  # précédence compris), mais exige les privilèges root. Sinon on retombe sur
  # une lecture approximative des fichiers de configuration.
  SSHD_EFFECTIVE=''
  if have sshd; then
    SSHD_EFFECTIVE=$(sshd -T 2>/dev/null || true)
  elif [ -x /usr/sbin/sshd ]; then
    SSHD_EFFECTIVE=$(/usr/sbin/sshd -T 2>/dev/null || true)
  fi

  sshd_value() {
    local key="$1" value=''
    if [ -n "$SSHD_EFFECTIVE" ]; then
      value=$(printf '%s\n' "$SSHD_EFFECTIVE" \
              | awk -v k="$(printf '%s' "$key" | tr '[:upper:]' '[:lower:]')" \
                    'tolower($1) == k {print tolower($2)}' \
              | tail -n1)
    else
      value=$(grep -rhiE "^[[:space:]]*${key}[[:space:]]+" \
                "$SSHD_CONFIG" /etc/ssh/sshd_config.d/*.conf 2>/dev/null \
              | tail -n1 | awk '{print tolower($2)}')
    fi
    printf '%s' "$value"
  }

  check() {
    local key="$1" expected="$2" actual
    actual=$(sshd_value "$key")
    if [ "$actual" = "$expected" ]; then
      ok "$key $actual"
    elif [ -z "$actual" ]; then
      warn "$key non défini (recommandé : $expected)"
    else
      warn "$key $actual (recommandé : $expected)"
    fi
  }

  check PasswordAuthentication no
  check PermitRootLogin no
  check KbdInteractiveAuthentication no

  if [ -z "$SSHD_EFFECTIVE" ]; then
    note 'Lecture approximative : relance en root pour un audit via `sshd -T`.'
  fi

  if [ -s "$HOME/.ssh/authorized_keys" ]; then
    ok "Clés autorisées : $(grep -cvE '^[[:space:]]*(#|$)' "$HOME/.ssh/authorized_keys" || true) pour $CURRENT_USER"
  else
    fail "Aucune clé dans ~/.ssh/authorized_keys — ne coupe pas le mot de passe SSH !"
  fi

  have fail2ban-server && ok 'fail2ban présent' || warn 'fail2ban absent (recommandé)'
  note 'Le script ne modifie rien : voir docs/vps-setup.md §6 pour appliquer.'
fi

# ------------------------------------------------- 4. service systemd (option)

if [ "$WITH_SYSTEMD" -eq 1 ] && have systemctl; then
  step "Génération de l'unit systemd Remote Control (non activée)"

  UNIT_DIR="$HOME/.config/systemd/user"
  UNIT="$UNIT_DIR/claude-remote-control.service"
  CLAUDE_BIN="$(command -v claude)"
  mkdir -p "$UNIT_DIR"

  cat > "$UNIT" <<EOF
[Unit]
Description=Claude Code Remote Control ($(basename "$PROJECT_DIR"))
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=${PROJECT_DIR}
Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin
ExecStart=${CLAUDE_BIN} remote-control --name "$(basename "$PROJECT_DIR")"
Restart=on-failure
RestartSec=10

[Install]
WantedBy=default.target
EOF

  ok "Écrite : $UNIT"
  note 'Active-la seulement après un `claude auth login` réussi :'
  note '  systemctl --user daemon-reload'
  note '  systemctl --user enable --now claude-remote-control'
  note "  loginctl enable-linger $CURRENT_USER   # survit à la déconnexion SSH"
fi

# ---------------------------------------------------------------- 5. résumé

step 'Étapes suivantes'

cat <<EOF
  1. Authentification (une seule fois, depuis le dossier du projet) :
       cd ${PROJECT_DIR} && claude
     puis /login — copie l'URL affichée dans le navigateur de ton poste.
     N'utilise pas ANTHROPIC_API_KEY si tu veux Remote Control.

  2. Session persistante :
       tmux new -s sato        # Ctrl-b d pour détacher
       tmux attach -t sato     # y revenir depuis n'importe quelle machine

  3. Pilotage depuis le téléphone ou le navigateur :
       claude remote-control --name "Sato VPS"
     Ouvre l'URL affichée (barre d'espace = QR code).

  4. Diagnostic à tout moment :
       claude doctor

  Guide complet : docs/vps-setup.md
EOF

printf '\n%sTerminé.%s\n' "$GREEN" "$RESET"
