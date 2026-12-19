#!/usr/bin/env bash
# Usage: scripts/agent.sh "<tier>" "<prompt>"
# Looks up the tier's agent and model in scripts/agents.conf (or $AGENTS_CONF) and runs
# it with the prompt.
set -euo pipefail
TIER="$1"; PROMPT="$2"
CONF="${AGENTS_CONF:-$(dirname "$0")/agents.conf}"
# No local config yet: fall back to the example (every tier = self).
[ -f "$CONF" ] || CONF="$(dirname "$0")/agents.conf.example"

lookup() { grep -v '^[[:space:]]*#' "$CONF" | grep -F "$1=" | head -1 | cut -d= -f2-; }

read -r AGENT MODEL <<< "$(lookup "tier.$TIER")" || true
if [ -z "${AGENT:-}" ]; then echo "No agent set for tier: $TIER" >&2; exit 2; fi
if [ "$AGENT" = "self" ]; then echo "self"; exit 3; fi

TEMPLATE="$(lookup "agent.$AGENT")"
if [ -z "$TEMPLATE" ]; then echo "No command set for agent: $AGENT" >&2; exit 2; fi
MODEL="${MODEL:-default}"

read -r -a TOKENS <<< "$TEMPLATE"
ARGS=()
i=0
while [ $i -lt ${#TOKENS[@]} ]; do
  t="${TOKENS[$i]}"; next="${TOKENS[$((i+1))]:-}"
  if [ "$MODEL" = "default" ] && [ "$next" = "{model}" ]; then i=$((i+2)); continue; fi
  if [ "$MODEL" = "default" ] && [ "$t" = "{model}" ]; then i=$((i+1)); continue; fi
  case "$t" in
    "{model}")  ARGS+=("$MODEL") ;;
    "{prompt}") ARGS+=("$PROMPT") ;;
    *)          ARGS+=("$t") ;;
  esac
  i=$((i+1))
done
exec "${ARGS[@]}" # exec: a timeout or kill reaches the agent itself
