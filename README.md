```
 ███╗   ██╗ █████╗ ██████╗  █████╗ ██╗     ███╗   ███╗
 ████╗  ██║██╔══██╗██╔══██╗██╔══██╗██║     ████╗ ████║
 ██╔██╗ ██║███████║██████╔╝███████║██║     ██╔████╔██║
 ██║╚██╗██║██╔══██║██╔═══╝ ██╔══██║██║     ██║╚██╔╝██║
 ██║ ╚████║██║  ██║██║     ██║  ██║███████╗██║ ╚═╝ ██║
 ╚═╝  ╚═══╝╚═╝  ╚═╝╚═╝     ╚═╝  ╚═╝╚══════╝╚═╝     ╚═╝
```

A fast, no-nonsense macOS command-line tool that quits all running GUI applications in one shot. Written in Rust.

> **macOS only** — uses native AppKit/NSWorkspace APIs via Objective-C bindings. Will not compile on Linux or Windows.

## Set up a new Mac

The bootstrap installs Homebrew, Git, Oh My Zsh, GitHub CLI, Node.js, Go, uv
from Astral's official installer, the latest uv-managed Python, the stable Rust
toolchain, Antigravity CLI (`agy`), Codex CLI, Pi coding agent, Grok Build,
Napalm, Zed, Ghostty, Rex (Superlogical), and Slack. It also installs Tailscale
from the Mac App Store and applies the preferred Dock layout.

Shell paths for Homebrew, uv/agy (`~/.local/bin`), and Cargo (`~/.cargo/bin`)
are written to `~/.zshenv`, which is sourced at the bottom of `~/.zshrc`.

```bash
curl -fsSL https://raw.githubusercontent.com/bwghughes/napalm/master/setupmachine.sh | bash
```

Or with `/bin/bash -c`:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/bwghughes/napalm/master/setupmachine.sh)"
```

To keep the current Dock layout:

```bash
SKIP_DOCK=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/bwghughes/napalm/master/setupmachine.sh)"
```

The script is safe to run again: existing tools and applications are left in
place, Rust is updated, Napalm is rebuilt and installed to `~/.cargo/bin/napalm`,
and the Dock layout is applied via `dockutil`.

After setup, authenticate with GitHub and configure Git to use those
credentials:

```bash
gh auth login
gh auth setup-git
```

Then launch each coding tool and follow its sign-in flow:

```bash
agy
codex
pi
grok
```

Open Tailscale after setup and sign in to your tailnet. Automatic installation
requires the Mac App Store to be signed in; if it was skipped, run:

```bash
mas install 1475387142
```

## Install

```bash
cargo build --release
cp target/release/napalm /usr/local/bin/
```

## Usage

```bash
napalm              # Gracefully quit all apps
napalm --force      # Force-terminate all apps (no save prompts)
napalm --dry-run    # Preview what would be quit
```

## Config

Apps can be whitelisted via `~/.config/napalm.json`:

```json
{
  "whitelist": [
    "com.apple.Safari",
    "com.apple.Terminal"
  ]
}
```

Whitelisted apps are skipped during quit, just like the built-in safelist (Finder, System Preferences).

To find an app's bundle ID:

```bash
osascript -e 'id of app "Safari"'
```

## Built-in Safelist

These apps are **never** quit, regardless of config:

- `com.apple.finder`
- `com.apple.systempreferences`
