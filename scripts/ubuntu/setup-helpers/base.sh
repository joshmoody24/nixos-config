#!/bin/bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/../../.." && pwd)"
. "$(dirname "$0")/lib.sh"

bootstrap() {
  apt_install curl

  if ! command -v nix &>/dev/null && [ ! -f "$NIX_DAEMON_SH" ]; then
    echo "Installing Nix..."
    curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install
  fi
  nix_on_path

  mkdir -p ~/.config/nix
  if ! grep -q 'experimental-features' ~/.config/nix/nix.conf 2>/dev/null; then
    echo "Enabling flakes..."
    echo "experimental-features = nix-command flakes" >> ~/.config/nix/nix.conf
  fi

  # keyd is not in Ubuntu 24.04.
  if ! dpkg -s keyd &>/dev/null; then
    echo "Adding the keyd PPA..."
    sudo add-apt-repository -y ppa:keyd-team/ppa
    sudo apt update
  fi

  # zram-tools: compressed swap in RAM, for fewer OOMs on large type checks.
  # earlyoom: kill the offending process early instead of freezing on kernel OOM.
  apt_install keyd openssh-server zram-tools earlyoom

  if ! command -v tailscale &>/dev/null; then
    echo "Installing Tailscale..."
    curl -fsSL https://tailscale.com/install.sh | sh
  fi
}

apply() {
  nix_on_path

  echo "Applying home-manager configuration..."
  nix run home-manager -- switch -b backup --flake "$REPO_DIR#josh@$(hostname)"

  # Don't re-prompt for the sudo password during a session.
  install_system_file 440 /etc/sudoers.d/timeout 'Defaults timestamp_timeout=-1'

  install_system_file 644 /etc/keyd/default.conf \
    "$(cat "$REPO_DIR/shared/dotfiles/keyd/default.conf")" \
    sudo systemctl restart keyd
  sudo systemctl enable --now keyd

  # The JumpCloud agent owns ~/.ssh/authorized_keys, so our own keys go in a
  # second file. It lives under /etc because sshd's StrictModes rejects keys
  # resolving into the group-writable /nix/store.
  # Every .pub in there, matching the keyFiles glob in shared/configuration.nix.
  echo "Installing SSH authorized keys..."
  cat "$REPO_DIR"/shared/dotfiles/ssh/*.pub |
    sudo install -D -m 444 -o root -g root /dev/stdin /etc/ssh/authorized_keys.d/josh

  install_system_file 644 /etc/ssh/sshd_config.d/10-nixos-config.conf \
    'AuthorizedKeysFile .ssh/authorized_keys /etc/ssh/authorized_keys.d/%u
PasswordAuthentication no
KbdInteractiveAuthentication no' \
    sudo systemctl restart ssh
  sudo systemctl enable --now ssh

  install_system_file 644 /etc/default/zramswap 'ALGO=zstd
PERCENT=50
PRIORITY=100' \
    sudo systemctl restart zramswap

  # Tuning for zram-backed swap: prefer compressing pages over evicting code.
  # Not in /etc/sysctl.d, which a JumpCloud CIS policy empties every few
  # minutes. The name must not collide with a file it leaves empty there.
  install_system_file 644 /usr/local/lib/sysctl.d/90-zram-tuning.conf 'vm.swappiness=180
vm.watermark_boost_factor=0
vm.watermark_scale_factor=125
vm.page-cluster=0' \
    sudo sysctl --system --quiet

  # Ubuntu only lets apps with an AppArmor profile create user namespaces, and
  # its stock chrome profile names /opt, not /nix/store. Without one, Chromium
  # apps fall back to a setuid sandbox the store cannot hold, and abort.
  install_system_file 644 /etc/apparmor.d/nix-chromium-apps 'abi <abi/4.0>,
include <tunables/global>

profile nix-chrome /nix/store/*-google-chrome-*/share/google/chrome/chrome flags=(unconfined) {
  userns,
}

profile nix-slack /nix/store/*-slack-*/lib/slack/slack flags=(unconfined) {
  userns,
}

profile nix-electron /nix/store/*-electron-*/libexec/electron/electron flags=(unconfined) {
  userns,
}

profile nix-bwrap /nix/store/*-bubblewrap-*/bin/bwrap flags=(unconfined) {
  userns,
}

profile nix-t3code /nix/store/*-t3code-desktop-*-extracted/t3code flags=(unconfined) {
  userns,
}' \
    sudo apparmor_parser -r /etc/apparmor.d/nix-chromium-apps

  install_system_file 644 /etc/default/earlyoom \
    "EARLYOOM_ARGS=\"-r 60 -m 5 -s 5 --avoid '(^|/)(systemd|Xorg|gnome-shell|sshd)\$' --prefer '(^|/)(node|tsc|tsserver|esbuild)\$'\"" \
    sudo systemctl restart earlyoom
  sudo systemctl enable --now earlyoom

  # Ubuntu's systemd-oomd kills whole session cgroups (logs you out); mask the
  # service and its triggering socket so nothing pulls it back up, leaving
  # earlyoom in charge
  for unit in systemd-oomd.service systemd-oomd.socket; do
    if [ "$(systemctl is-enabled "$unit" 2>/dev/null)" != "masked" ]; then
      echo "Masking $unit in favor of earlyoom..."
      sudo systemctl mask --now "$unit"
    fi
  done

  nix_gc_timer
}

# Weekly, deleting generations older than 30 days. A user timer, because the
# nix daemon's own gc settings are not ours to write on Ubuntu.
nix_gc_timer() {
  if systemctl --user is-enabled nix-gc.timer &>/dev/null 2>&1; then
    return
  fi

  echo "Setting up nix garbage collection timer..."
  mkdir -p ~/.config/systemd/user

  cat > ~/.config/systemd/user/nix-gc.service <<'UNIT'
[Unit]
Description=Nix garbage collection

[Service]
Type=oneshot
ExecStart=/nix/var/nix/profiles/default/bin/nix-collect-garbage --delete-older-than 30d
UNIT

  cat > ~/.config/systemd/user/nix-gc.timer <<'UNIT'
[Unit]
Description=Weekly nix garbage collection

[Timer]
OnCalendar=weekly
Persistent=true

[Install]
WantedBy=timers.target
UNIT

  systemctl --user daemon-reload
  systemctl --user enable --now nix-gc.timer
}

run_phase "${1:-}"
