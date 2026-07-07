#!/usr/bin/env bash
# setup.sh — the ONE public entry point for a fresh Mac ("BERT").
# Secret-free. Installs the minimum to reach the PRIVATE claude-skills repo,
# authenticates GitHub, then hands off to the real orchestrator.
#
# PUBLISH THIS FILE ONLY to a small PUBLIC repo, e.g. Jerryt-droid/harness-bootstrap,
# so the one-liner works on a factory Mac that has curl but no gh/brew:
#   curl -fsSL https://raw.githubusercontent.com/Jerryt-droid/harness-bootstrap/main/setup.sh | bash
set -euo pipefail

xcode-select -p >/dev/null 2>&1 || xcode-select --install
command -v brew >/dev/null 2>&1 || /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
eval "$(/opt/homebrew/bin/brew shellenv)"
command -v gh   >/dev/null 2>&1 || brew install gh
gh auth status  >/dev/null 2>&1 || gh auth login          # BERT trusts GitHub as you (browser)

# Pull ONLY the orchestrator out of the private repo (authenticated), then run it:
gh api repos/Jerryt-droid/claude-skills/contents/claude-config/bootstrap-machine.sh --jq .content \
  | base64 -d | bash
