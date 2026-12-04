#!/bin/sh
# Claude Code hook: shows a macOS notification through ClaudeNotify.app.
# Reads the hook's JSON from stdin.

APP="${CLAUDE_NOTIFY_APP:-$HOME/.claude/ClaudeNotify.app}"
QUEUE="$HOME/.claude/notify-queue"

input=$(cat)
field() { printf '%s' "$input" | plutil -extract "$1" raw -o - - 2>/dev/null; }

event=$(field hook_event_name)
cwd=$(field cwd)
project=""
[ -n "$cwd" ] && project=$(basename "$cwd")

case "$event" in
  Stop) message="Claude finished"; sound="Glass" ;;
  *) message=$(field message); message=$(printf "%s" "$message" | tr "\n" " "); sound="Ping" ;;
esac
[ -n "$message" ] || message="Claude needs your attention"

# Idle reminders repeat what the Stop banner already said and pile up while you're away.
[ "$(field notification_type)" = "idle_prompt" ] && exit 0
[ "$message" = "Claude is waiting for your input" ] && exit 0

if [ -n "${CLAUDE_NOTIFY_DRY_RUN:-}" ]; then
  printf '%s\n%s\n%s\n' "$project" "$sound" "$message"
  exit 0
fi

# "Finished" stays quiet while you're looking at the app Claude runs in; idle for a minute (or locked) counts as away.
# "Needs your input" always shows: hooks can't tell which chat is open, and it may be a different one.
front=$(lsappinfo info -only bundleid "$(lsappinfo front)" 2>/dev/null | sed -n 's/.*[Bb]undle[A-Za-z]*"*="\([^"]*\)".*/\1/p' | head -1)
idle=$(ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {print int($NF/1000000000); exit}')
if [ "$event" = "Stop" ] && [ -n "${__CFBundleIdentifier:-}" ] && [ "$front" = "$__CFBundleIdentifier" ] && [ "${idle:-0}" -lt 60 ]; then
  exit 0
fi

mkdir -p "$QUEUE"
# Remember which app Claude runs in, so clicking the notification can open it.
[ -n "${__CFBundleIdentifier:-}" ] && printf '%s' "$__CFBundleIdentifier" > "$HOME/.claude/notify-source"

# Write to a hidden file, then rename, so the app never reads a half-written message.
tmp=$(mktemp "$QUEUE/.XXXXXX") || exit 0
printf '%s\n%s\n%s\n' "$project" "$sound" "$message" > "$tmp"
msg="$QUEUE/$(date +%s)-${tmp##*/.}"
mv "$tmp" "$msg"
open -g -a "$APP" 2>/dev/null || rm -f "$msg"
exit 0
