#!/bin/sh
# Wrapper: when a Strata server is running, attach llm-visuals to its native
# engine with the per-launch API key Studio generated. Otherwise run normally.
#
# Studio starts Strata as:
#   python -m serve.server --engine strata --config <run>.json --port <random>
#   .../strata --serve ... (the native engine, comm "strata-host")
# /metrics and /v1/models answer 401 without that config's "api_key", and the
# auto-detection otherwise attaches to Studio's own wrapper process.
set -eu

REAL="@real@"
PATH="@path@:$PATH"
export PATH

serve_pid=""
for d in /proc/[0-9]*; do
  [ -r "$d/cmdline" ] || continue
  cmd=$(tr '\0' ' ' < "$d/cmdline" 2>/dev/null) || continue
  case "$cmd" in
    *serve.server*--engine\ strata*)
      serve_pid=${d#/proc/}
      break
      ;;
  esac
done

if [ -n "$serve_pid" ]; then
  config=""
  # --config may be the next argv token; print the token after it.
  config=$(tr '\0' '\n' < "/proc/$serve_pid/cmdline" 2>/dev/null \
    | grep -A1 '^--config$' | sed -n '2p' || true)
  engine_pid=""
  for d in /proc/[0-9]*; do
    [ -r "$d/comm" ] || continue
    if [ "$(cat "$d/comm" 2>/dev/null)" = "strata-host" ]; then
      engine_pid=${d#/proc/}
      break
    fi
  done
  if [ -n "$config" ] && [ -r "$config" ] && [ -n "$engine_pid" ]; then
    key=$(grep -o '"api_key"[[:space:]]*:[[:space:]]*"[^"]*"' "$config" 2>/dev/null \
      | head -n1 | sed 's/.*"\([^"]*\)"$/\1/' || true)
    if [ -n "$key" ]; then
      dir="${XDG_RUNTIME_DIR:-/tmp}/llm-visuals"
      mkdir -p "$dir"
      keyfile="$dir/strata.key"
      (umask 077; printf '%s' "$key" > "$keyfile")
      exec "$REAL" --pid "$engine_pid" --api-key-file "$keyfile" "$@"
    fi
  fi
fi

exec "$REAL" "$@"
