#!/usr/bin/env bash
# Tell the person at the keyboard that an agent finished or needs them.
# Never fails and never blocks the caller (no display, no network: it just skips).
#
#   scripts/notify.sh "<title>" "<message>" [low|normal|critical]
#
# - Desktop: notify-send (when there is a display) and a terminal bell.
# - Phone (optional): an ntfy push when scripts/agents.conf has
#     notify.ntfy_topic=<hard-to-guess topic>
#     notify.ntfy_server=https://ntfy.sh      (optional, this is the default)
#   The message leaves this machine: callers send only a batch number and a status.
# - NOTIFY_QUIET=1 silences it (run-batches sets it for the agents it starts,
#   so only the orchestrator notifies).
TITLE="${1:-Agent}"; MSG="${2:-Done}"; URGENCY="${3:-normal}"
[ "${NOTIFY_QUIET:-0}" = 1 ] && exit 0
case "$URGENCY" in low|normal|critical) ;; *) URGENCY=normal ;; esac
# One line each: a newline in a title would end the HTTP header.
TITLE="${TITLE//[$'\r\n']/ }"; MSG="${MSG//[$'\r\n']/ }"

CONF="$(dirname "$0")/agents.conf"
conf() { [ -f "$CONF" ] && grep -v '^[[:space:]]*#' "$CONF" | grep -F "$1=" | head -1 | cut -d= -f2-; }

{
  if command -v notify-send >/dev/null && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; }; then
    timeout 5 notify-send -u "$URGENCY" -a agents "$TITLE" "$MSG"
  fi
  printf '\a' >/dev/tty

  topic="$(conf notify.ntfy_topic)"
  if [ -n "$topic" ] && command -v curl >/dev/null; then
    server="$(conf notify.ntfy_server)"; server="${server:-https://ntfy.sh}"
    priority=default; [ "$URGENCY" = critical ] && priority=high
    curl -fsS -m 10 -H "Title: $TITLE" -H "Priority: $priority" \
      --data-binary "$MSG" "${server%/}/$topic" >/dev/null
  fi
} 2>/dev/null
exit 0
