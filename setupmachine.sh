#!/usr/bin/env bash
set -euo pipefail

# Bootstrap a new Mac:
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/bwghughes/napalm/master/setupmachine.sh)"
#
# Optional overrides:
#   NAPALM_DIR="$HOME/code/napalm" SKIP_DOCK=1 /bin/bash setupmachine.sh

NAPALM_REPO="${NAPALM_REPO:-https://github.com/bwghughes/napalm.git}"
NAPALM_DIR="${NAPALM_DIR:-${HOME}/code/napalm}"
SKIP_DOCK="${SKIP_DOCK:-0}"

log() {
  printf '\n\033[1;34m==>\033[0m %s\n' "$1"
}

ensure_line() {
  local line="$1"
  local file="$2"
  touch "${file}"
  if ! grep -Fqx "${line}" "${file}"; then
    printf '\n%s\n' "${line}" >> "${file}"
  fi
}

ensure_last_line() {
  local line="$1"
  local file="$2"
  local temp_file="${file}.napalm.tmp"
  touch "${file}"
  grep -Fvx "${line}" "${file}" > "${temp_file}" || true
  printf '\n%s\n' "${line}" >> "${temp_file}"
  mv "${temp_file}" "${file}"
}

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This setup script only supports macOS." >&2
  exit 1
fi

log "Installing Homebrew"
if ! command -v brew >/dev/null 2>&1; then
  # NONINTERACTIVE=1 makes the installer demand passwordless sudo, so cache credentials first.
  echo "Administrator password required for Homebrew:"
  sudo -v
  (while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done) &
  SUDO_KEEPALIVE_PID=$!
  trap 'kill "${SUDO_KEEPALIVE_PID}" 2>/dev/null || true' EXIT
  NONINTERACTIVE=1 /bin/bash -c \
    "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -x /usr/local/bin/brew ]]; then
  eval "$(/usr/local/bin/brew shellenv)"
else
  echo "Homebrew was installed but could not be found." >&2
  exit 1
fi

log "Installing Git"
brew update
brew install git

log "Installing Oh My Zsh"
if [[ ! -d "${HOME}/.oh-my-zsh" ]]; then
  KEEP_ZSHRC=yes sh -c \
    "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" \
    "" --unattended
fi

ZSH_ENV="${HOME}/.zshenv"
ZSH_RC="${HOME}/.zshrc"
ensure_line 'typeset -U path PATH' "${ZSH_ENV}"
ensure_line 'eval "$('"$(brew --prefix)"'/bin/brew shellenv)"' "${ZSH_ENV}"
ensure_line 'export ZSH="$HOME/.oh-my-zsh"' "${ZSH_RC}"
ensure_line 'ZSH_THEME="${ZSH_THEME:-robbyrussell}"' "${ZSH_RC}"
ensure_line '[[ -r "$ZSH/oh-my-zsh.sh" ]] && source "$ZSH/oh-my-zsh.sh"' "${ZSH_RC}"
ensure_last_line '[[ -r "$HOME/.zshenv" ]] && source "$HOME/.zshenv"' "${ZSH_RC}"

log "Installing command-line tools"
brew install gh node go dockutil mas mole

log "Installing uv"
curl -LsSf https://astral.sh/uv/install.sh | sh
export PATH="${HOME}/.local/bin:${PATH}"
ensure_line 'export PATH="$HOME/.local/bin:$PATH"' "${ZSH_ENV}"

log "Installing applications"
brew install --cask zed ghostty slack

log "Installing Tailscale from the Mac App Store"
TAILSCALE_APP_ID="1475387142"
if ! mas list | awk '{print $1}' | grep -qx "${TAILSCALE_APP_ID}"; then
  if ! mas install "${TAILSCALE_APP_ID}"; then
    printf '%s\n' \
      "Tailscale could not be installed automatically." \
      "Sign in to the Mac App Store, then run:" \
      "  mas install ${TAILSCALE_APP_ID}" >&2
  fi
fi

log "Installing AI coding tools"
npm install --global @openai/codex
npm install --global @earendil-works/pi-coding-agent --registry https://registry.npmjs.org/
curl -fsSL https://x.ai/cli/install.sh | bash

log "Installing the latest Python managed by uv"
(cd / && uv python install --default)

log "Installing the Rust toolchain"
if ! command -v rustup >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs |
    sh -s -- -y --profile default
fi
# shellcheck disable=SC1091
source "${HOME}/.cargo/env"
ensure_line 'export PATH="$HOME/.cargo/bin:$PATH"' "${ZSH_ENV}"
rustup update stable
rustup default stable

log "Installing Napalm"
mkdir -p "$(dirname "${NAPALM_DIR}")"
if [[ -d "${NAPALM_DIR}/.git" ]]; then
  git -C "${NAPALM_DIR}" pull --ff-only
elif [[ -e "${NAPALM_DIR}" ]]; then
  echo "${NAPALM_DIR} exists but is not a Git checkout; refusing to overwrite it." >&2
  exit 1
else
  git clone "${NAPALM_REPO}" "${NAPALM_DIR}"
fi
cargo install --locked --force --path "${NAPALM_DIR}"

if [[ "${SKIP_DOCK}" != "1" ]]; then
  log "Setting up the Dock"
  keep_apps=(
    "/System/Applications/Finder.app"
    "/Applications/Safari.app"
    "/System/Applications/Mail.app"
    "/System/Applications/Calendar.app"
    "/System/Applications/Notes.app"
    "/Applications/Ghostty.app"
    "/Applications/Zed.app"
    "/Applications/Slack.app"
    "/Applications/ChatGPT.app"
  )

  dockutil --remove all --no-restart
  for app in "${keep_apps[@]}"; do
    [[ -d "${app}" ]] && dockutil --add "${app}" --no-restart
  done
  defaults write com.apple.dock tilesize -int 60
  killall Dock >/dev/null 2>&1 || true
fi

log "Setup complete"
printf '%s\n' \
  "Open a new terminal, then verify with:" \
  "  brew --version" \
  "  gh --version" \
  "  uv --version" \
  "  node --version" \
  "  go version" \
  "  python3 --version" \
  "  rustc --version" \
  "  napalm --dry-run" \
  "" \
  "Sign in to the coding tools:" \
  "  codex" \
  "  pi" \
  "  grok" \
  "" \
  "Open Tailscale and sign in to your tailnet." \
  "" \
  "Connect Git to GitHub:" \
  "  gh auth login" \
  "  gh auth setup-git"
