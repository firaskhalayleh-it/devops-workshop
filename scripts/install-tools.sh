#!/usr/bin/env bash
# Sourced by setup.sh (needs common.sh first): installs the missing tools and starts Docker.
# Windows uses winget, macOS uses Homebrew. On Linux it prints the install links and stops.
# shellcheck shell=bash

WORKSHOP_TOOLS="docker kind kubectl helm gh git"

missing_tools() {
  local tool list=""
  for tool in $WORKSHOP_TOOLS; do
    command -v "$tool" >/dev/null 2>&1 || list="$list $tool"
  done
  echo "${list# }"
}

# Installers change PATH for NEW terminals only. Read it again so this terminal finds the new tools.
refresh_windows_path() {
  local fresh
  fresh=$(powershell.exe -NoProfile -Command \
    "[Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')" \
    2>/dev/null | tr -d '\r') || return 0
  if [ -n "$fresh" ]; then PATH="$PATH:$(cygpath -u -p "$fresh")"; fi   # appended: Git Bash tools stay first
}

find_brew() {  # Homebrew is often installed but not on PATH yet
  local brew
  command -v brew >/dev/null 2>&1 && return 0
  for brew in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$brew" ]; then eval "$("$brew" shellenv)"; return 0; fi
  done
  return 1
}

install_one() {  # install_one <tool>
  case "$OS" in
    windows)
      winget install --exact --id "$(winget_id "$1")" --silent --disable-interactivity \
        --accept-package-agreements --accept-source-agreements || warn "winget could not install $1"
      ;;
    mac)
      if [ "$1" = docker ]; then brew install --cask docker-desktop || warn "brew could not install Docker Desktop"
      else brew install "$1" || warn "brew could not install $1"; fi
      ;;
  esac
}

install_tools() {
  local missing tool answer
  if [ "$OS" = windows ]; then refresh_windows_path; fi
  if [ "$OS" = mac ]; then find_brew || true; fi
  missing=$(missing_tools)

  if [ -n "$missing" ]; then
    if [ "$OS" = linux ]; then
      for tool in $missing; do echo "Missing tool: $tool. Install it from: $(install_hint "$tool")" >&2; done
      exit 1
    fi
    say "Missing tools: $missing"
    if [ "$OS" = windows ]; then
      echo "   They will be installed with winget (this accepts their license terms)."
      echo "   Windows may ask for administrator rights: Docker Desktop needs them."
    else
      find_brew || echo "   Homebrew (the macOS package manager) is installed first; it asks for your Mac password."
      echo "   They will be installed with Homebrew (this accepts their license terms)."
    fi
    read -r -p "   Install now? [Y/n] " answer
    case "$answer" in
      [nN]*)
        for tool in $missing; do echo "Install $tool with: $(install_hint "$tool")"; done
        exit 1
        ;;
    esac

    if [ "$OS" = windows ]; then
      command -v winget >/dev/null 2>&1 ||
        { echo "winget is missing. Install 'App Installer' from the Microsoft Store, then run scripts/setup.sh again." >&2; exit 1; }
    elif ! find_brew; then
      /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
      find_brew || { echo "Homebrew did not install. See https://brew.sh, then run scripts/setup.sh again." >&2; exit 1; }
    fi
    for tool in $missing; do
      say "Installing $tool"
      install_one "$tool"
    done
    if [ "$OS" = windows ]; then refresh_windows_path; fi

    missing=$(missing_tools)
    if [ -n "$missing" ]; then
      echo "Still not found: $missing" >&2
      echo "Close this terminal, open a new one (Windows: Git Bash), and run scripts/setup.sh again." >&2
      exit 1
    fi
    ok "All tools are installed"
  fi
  start_docker
}

start_docker() {
  docker info >/dev/null 2>&1 && return 0
  case "$OS" in
    mac) open -a Docker >/dev/null 2>&1 || true ;;
    windows)
      # shellcheck disable=SC2016  # $env:ProgramFiles is for PowerShell, not bash
      powershell.exe -NoProfile -Command 'Start-Process "$env:ProgramFiles\Docker\Docker\Docker Desktop.exe"' \
        >/dev/null 2>&1 || true
      ;;
    linux) echo "Docker is not running. Start it (for example: sudo systemctl start docker) and try again." >&2; exit 1 ;;
  esac
  say "Starting Docker Desktop (the first start can take a few minutes)"
  for _ in $(seq 1 60); do
    if docker info >/dev/null 2>&1; then ok "Docker is running"; return 0; fi
    sleep 5
  done
  cat >&2 <<'EOF'
Docker did not start within 5 minutes. The very first start of Docker Desktop needs you once:
  - In the Docker Desktop window, accept the terms. Signing in is not needed: skip it.
  - Windows: if it asks to install or update WSL, say yes, and restart Windows if it asks.
Then run scripts/setup.sh again.
EOF
  exit 1
}
