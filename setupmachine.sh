#!/usr/bin/env bash
set -euo pipefail

# Bootstrap a new Mac:
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/bwghughes/napalm/master/setupmachine.sh)"
# or:
#   curl -fsSL https://raw.githubusercontent.com/bwghughes/napalm/master/setupmachine.sh | bash
#
# Optional overrides:
#   NAPALM_DIR="$HOME/code/napalm" SKIP_DOCK=1 /bin/bash setupmachine.sh

NAPALM_REPO="${NAPALM_REPO:-https://github.com/bwghughes/napalm.git}"
NAPALM_DIR="${NAPALM_DIR:-${HOME}/code/napalm}"
SKIP_DOCK="${SKIP_DOCK:-0}"

SUDO_KEEPALIVE_PID=""
WARNINGS=()

log() {
  printf '\n\033[1;34m==>\033[0m %s\n' "$1"
}

warn() {
  printf '\033[1;33mWarning:\033[0m %s\n' "$1" >&2
  WARNINGS+=("$1")
}

cleanup() {
  if [[ -n "${SUDO_KEEPALIVE_PID}" ]]; then
    kill "${SUDO_KEEPALIVE_PID}" 2>/dev/null || true
  fi
}

trap cleanup EXIT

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

install_cask() {
  local cask="$1"
  local app_path="$2"
  if brew list --cask "${cask}" >/dev/null 2>&1; then
    return 0
  fi
  if [[ -d "${app_path}" ]]; then
    echo "${app_path} already exists; skipping Homebrew cask ${cask}."
    return 0
  fi
  if ! brew install --cask "${cask}"; then
    warn "Could not install Homebrew cask ${cask}."
  fi
}

run_optional() {
  local label="$1"
  shift
  if ! "$@"; then
    warn "Failed to ${label}."
  fi
}

install_from_url() {
  local label="$1"
  local url="$2"
  local shell_bin="${3:-bash}"
  if ! curl -fsSL "${url}" | "${shell_bin}"; then
    warn "Failed to install ${label} from ${url}."
  fi
}

main() {
  if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "This setup script only supports macOS." >&2
    exit 1
  fi

  log "Installing Homebrew"
  if ! command -v brew >/dev/null 2>&1 \
    && [[ ! -x /opt/homebrew/bin/brew ]] \
    && [[ ! -x /usr/local/bin/brew ]]; then
    # NONINTERACTIVE=1 makes the installer demand passwordless sudo, so cache credentials first.
    echo "Administrator password required for Homebrew:"
    sudo -v
    (while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done) &
    SUDO_KEEPALIVE_PID=$!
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

  log "Installing command-line tools"
  if ! brew install gh node go dockutil mas mole; then
    for formula in gh node go dockutil mas mole; do
      if ! brew install "${formula}"; then
        warn "Could not install Homebrew formula ${formula}."
      fi
    done
  fi

  log "Installing uv"
  install_from_url "uv" "https://astral.sh/uv/install.sh" sh
  export PATH="${HOME}/.local/bin:${PATH}"
  ensure_line 'export PATH="$HOME/.local/bin:$PATH"' "${ZSH_ENV}"

  log "Installing applications"
  install_cask zed "/Applications/Zed.app"
  install_cask ghostty "/Applications/Ghostty.app"
  install_cask rex-app "/Applications/Rex.app"
  install_cask slack "/Applications/Slack.app"
  REX_CLI="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
  if [[ -x "${REX_CLI}" && ! -e "$(brew --prefix)/bin/rex" ]]; then
    ln -s "${REX_CLI}" "$(brew --prefix)/bin/rex"
  fi

  log "Installing Tailscale from the Mac App Store"
  TAILSCALE_APP_ID="1475387142"
  if [[ -d "/Applications/Tailscale.app" ]]; then
    echo "/Applications/Tailscale.app already exists; skipping Mac App Store install."
  elif command -v mas >/dev/null 2>&1; then
    if ! mas list | awk '{print $1}' | grep -qx "${TAILSCALE_APP_ID}"; then
      if ! mas install "${TAILSCALE_APP_ID}"; then
        warn "Tailscale could not be installed automatically. Sign in to the Mac App Store, then run: mas install ${TAILSCALE_APP_ID}"
      fi
    fi
  else
    warn "mas is not installed; skipping Tailscale installation."
  fi

  log "Installing AI coding tools"
  if command -v npm >/dev/null 2>&1; then
    run_optional "install Codex CLI" npm install --global @openai/codex
    run_optional "install Pi coding agent" npm install --global @earendil-works/pi-coding-agent --registry https://registry.npmjs.org/
  else
    warn "npm is not installed; skipping Codex CLI and Pi coding agent."
  fi
  install_from_url "Grok CLI" "https://x.ai/cli/install.sh" bash
  install_from_url "Antigravity CLI (agy)" "https://antigravity.google/cli/install.sh" bash

  log "Installing the latest Python managed by uv"
  if command -v uv >/dev/null 2>&1; then
    run_optional "install default Python via uv" bash -c 'cd / && uv python install --default'
  else
    warn "uv is not installed; skipping Python installation."
  fi

  log "Installing the Rust toolchain"
  if [[ -r "${HOME}/.cargo/env" ]]; then
    # shellcheck disable=SC1091
    source "${HOME}/.cargo/env"
  fi
  export PATH="${HOME}/.cargo/bin:${PATH}"
  if ! command -v rustup >/dev/null 2>&1; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs |
      sh -s -- -y --profile default --default-toolchain stable --no-modify-path
  fi
  if [[ -r "${HOME}/.cargo/env" ]]; then
    # shellcheck disable=SC1091
    source "${HOME}/.cargo/env"
  fi
  export PATH="${HOME}/.cargo/bin:${PATH}"
  ensure_line 'export PATH="$HOME/.cargo/bin:$PATH"' "${ZSH_ENV}"
  rustup update stable
  rustup default stable
  rustc --version
  cargo --version

  log "Building and installing Napalm"
  mkdir -p "$(dirname "${NAPALM_DIR}")"
  if [[ -d "${NAPALM_DIR}/.git" ]]; then
    if ! git -C "${NAPALM_DIR}" pull --ff-only; then
      warn "Could not fast-forward ${NAPALM_DIR}; building existing checkout."
    fi
  elif [[ -e "${NAPALM_DIR}" ]]; then
    echo "${NAPALM_DIR} exists but is not a Git checkout; refusing to overwrite it." >&2
    exit 1
  else
    git clone "${NAPALM_REPO}" "${NAPALM_DIR}"
  fi
  cargo install --locked --force --path "${NAPALM_DIR}"
  if [[ ! -x "${HOME}/.cargo/bin/napalm" ]]; then
    echo "Napalm failed to install to ${HOME}/.cargo/bin/napalm." >&2
    exit 1
  fi

  if [[ "${SKIP_DOCK}" != "1" ]]; then
    log "Setting up the Dock"
    if ! command -v dockutil >/dev/null 2>&1; then
      brew install dockutil
    fi
    # Finder is always pinned to the Dock automatically by macOS.
    keep_apps=(
      "/Applications/Safari.app"
      "/System/Applications/Mail.app"
      "/System/Applications/Calendar.app"
      "/System/Applications/Notes.app"
      "/Applications/Ghostty.app"
      "/Applications/Rex.app"
      "/Applications/Zed.app"
      "/Applications/Slack.app"
      "/Applications/ChatGPT.app"
    )

    dockutil --remove all --no-restart
    for app in "${keep_apps[@]}"; do
      if [[ -d "${app}" ]]; then
        dockutil --add "${app}" --no-restart
      fi
    done
    defaults write com.apple.dock tilesize -int 60
    killall Dock >/dev/null 2>&1 || true
  fi

  # Keep ~/.zshenv sourced last even if any tool installer appended to ~/.zshrc.
  ensure_last_line '[[ -r "$HOME/.zshenv" ]] && source "$HOME/.zshenv"' "${ZSH_RC}"

  log "Setup complete"
  if (( ${#WARNINGS[@]} > 0 )); then
    printf '\nCompleted with warnings:\n' >&2
    for warning in "${WARNINGS[@]}"; do
      printf '  - %s\n' "${warning}" >&2
    done
  fi

  printf '%s\n' \
    "" \
    "Open a new terminal, then verify with:" \
    "  brew --version" \
    "  gh --version" \
    "  uv --version" \
    "  node --version" \
    "  go version" \
    "  python3 --version" \
    "  rustc --version" \
    "  cargo --version" \
    "  agy --version" \
    "  rex version" \
    "  napalm --dry-run" \
    "" \
    "Sign in to the coding tools:" \
    "  agy" \
    "  codex" \
    "  pi" \
    "  grok" \
    "" \
    "Open Tailscale and sign in to your tailnet." \
    "" \
    "Connect Git to GitHub:" \
    "  gh auth login" \
    "  gh auth setup-git"
}

main "$@"
