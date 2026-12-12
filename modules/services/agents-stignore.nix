# ===========================================================================
# modules/services/agents-stignore.nix — Syncthing ignore patterns for ~/.agents
#
# Read by syncthing.nix and syncthing-babylinux.nix. One pattern per line, no
# spaces (each list is passed as one tmpfiles argument). Ignoring never deletes
# anything on a peer; it only stops future syncing.
# ===========================================================================

[
  "Claude/projects"
  "Claude/plugins"
  "Claude/plans"
  "Claude/file-history"
  "Claude/session-env"
  "Claude/sessions"
  "Claude/shell-snapshots"
  "Claude/cache"
  "Claude/paste-cache"
  "Claude/ide"
  "Claude/state"
  "Claude/state.json*"
  "Claude/.claude.json"
  "Claude/history*.jsonl"
  "Claude/.credentials*"
  "Claude/mcp-needs-auth-cache*"
  "Claude/pricing-cache.json"
  "Claude/.last-cleanup"
  "Claude/.ponytail-active"
  "Claude/mods-logs"
  "Claude/backups"
  "Claude/settings.json.bak*"
  "Claude/settings.json.*.bak"
  "Claude/skills/synced"
  "Shared/mcp-servers"
  "skills.bak"
  "**/*sync-conflict-*"
  "**/.venv"
  "**/__pycache__"
  "**/*.egg-info"
]
