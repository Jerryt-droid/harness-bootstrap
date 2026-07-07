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

REPO="Jerryt-droid/claude-skills"

# Under `curl | bash`, our stdin is the piped script — interactive gh prompts must read the
# real terminal via /dev/tty, or they hang forever waiting on input that never comes.
accept_invites() {
  for id in $(gh api user/repository_invitations \
        --jq ".[] | select(.repository.full_name==\"$REPO\") | .id" 2>/dev/null); do
    gh api -X PATCH "user/repository_invitations/$id" >/dev/null
  done
}

# Path A — kiosk/shared Mac with no GitHub identity: a fine-grained PAT (Contents:read
# on claude-skills only) supplied via env. gh reads GH_TOKEN directly; no login/invite.
#   export HARNESS_TOKEN=github_pat_xxx; curl -fsSL .../setup.sh | bash
#   (set it via export or `... | HARNESS_TOKEN=xxx bash` — a var before curl won't reach bash)
if [ -n "${HARNESS_TOKEN:-}" ]; then
  export GH_TOKEN="$HARNESS_TOKEN"
else
  # Path B — the setter-upper's own GitHub account (read-only collaborator on the repo).
  if ! gh auth status >/dev/null 2>&1; then
    [ -r /dev/tty ] || { echo "Not logged in and no terminal available. Set HARNESS_TOKEN or run 'gh auth login' first." >&2; exit 1; }
    gh auth login -h github.com -s repo -w < /dev/tty
  fi
  accept_invites
  # Only re-auth for scope if we genuinely can't read the repo — avoids a needless prompt every run.
  if ! gh api "repos/$REPO" >/dev/null 2>&1 && [ -r /dev/tty ]; then
    gh auth refresh -h github.com -s repo < /dev/tty || true
    accept_invites
  fi
fi

# Turn GitHub's private-repo 404 into a human message with the exact command the OWNER must run.
if ! gh api "repos/$REPO" >/dev/null 2>&1; then
  if [ -n "${HARNESS_TOKEN:-}" ]; then
    echo "ERROR: HARNESS_TOKEN can't read $REPO." >&2
    echo "Check the PAT hasn't expired and is fine-grained with Contents:read on $REPO." >&2
  else
    me=$(gh api user --jq .login 2>/dev/null || echo "YOUR_USERNAME")
    echo "ERROR: GitHub account '$me' can't see $REPO (private)." >&2
    # Best-effort ping to the owner: file an access request on the PUBLIC bootstrap repo
    # (skip if one is already open for this user, so re-runs don't spam).
    BOOT_REPO="Jerryt-droid/harness-bootstrap"
    if [ "$me" != "YOUR_USERNAME" ] && ! gh issue list -R "$BOOT_REPO" --state open \
         --search "Access request: $me in:title" --json number --jq '.[0].number' 2>/dev/null | grep -q .; then
      gh issue create -R "$BOOT_REPO" --title "Access request: $me" \
        --body "Grant read access, then tell $me to re-run setup:
\`\`\`
gh api -X PUT repos/$REPO/collaborators/$me -f permission=pull
\`\`\`" >/dev/null 2>&1 \
        && echo "Filed an access request for '$me' — the owner has been notified." >&2
    fi
    echo "Or send this line to the repo owner, then re-run this setup:" >&2
    echo "  gh api -X PUT repos/$REPO/collaborators/$me -f permission=pull" >&2
  fi
  exit 1
fi

# Pull ONLY the orchestrator out of the private repo (authenticated), then run it.
# Run it FROM A FILE, not `| bash`: piping the orchestrator through stdin lets any command
# inside it that reads stdin (brew/docker prompts, gh auth login, npm, curl|sh) swallow the
# not-yet-executed rest of the script, so bash hits EOF early and Phases 2+ never run.
tmp="$(mktemp -t bootstrap-machine).sh"
trap 'rm -f "$tmp"' EXIT
gh api "repos/$REPO/contents/claude-config/bootstrap-machine.sh" --jq .content | base64 -d > "$tmp"
# Give the orchestrator's own interactive commands the real terminal, not the exhausted curl pipe.
if [ -r /dev/tty ]; then bash "$tmp" < /dev/tty; else bash "$tmp"; fi
