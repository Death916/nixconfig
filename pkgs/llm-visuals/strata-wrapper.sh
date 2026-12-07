#!/bin/sh
# Wrapper: when a Studio-managed Strata server is running, attach llm-visuals to
# its endpoint with the per-launch API key Studio generated. Otherwise run the
# plain binary, so every other engine and a Strata-less session work as before.
#
# Why: Studio starts Strata as
#   python -m serve.server --engine strata --config <run>.json --port <random>
#   .../strata --serve ... (native engine, comm "strata-host")
# and /metrics with /v1/models answer 401 without the run config's "api_key".
# Auto-detection otherwise attaches to Studio's own wrapper process (or to the
# native engine, which has no port), so every counter stays at zero.
set -eu

REAL="@real@"
PATH="@path@:$PATH"
export PATH

# A caller-supplied endpoint always wins; forward the arguments untouched.
for arg in "$@"; do
  case "$arg" in
    --endpoint|--endpoint=*)
      exec "$REAL" "$@"
      ;;
  esac
done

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
  args=$(tr '\0' '\n' < "/proc/$serve_pid/cmdline" 2>/dev/null || true)
  config=$(printf '%s\n' "$args" | grep -A1 '^--config$' | sed -n '2p' || true)
  port=$(printf '%s\n' "$args" | grep -A1 '^--port$' | sed -n '2p' || true)
  if [ -n "$config" ] && [ -r "$config" ] && [ -n "$port" ]; then
    key=$(grep -o '"api_key"[[:space:]]*:[[:space:]]*"[^"]*"' "$config" 2>/dev/null \
      | head -n1 | sed 's/.*"\([^"]*\)"$/\1/' || true)
    if [ -n "$key" ]; then
      dir="${XDG_RUNTIME_DIR:-/tmp}/llm-visuals"
      mkdir -p "$dir"
      keyfile="$dir/strata.key"
      (umask 077; printf '%s' "$key" > "$keyfile")
      # One model only: the endpoint, not the native engine entry that the
      # process scan would add with no port (it can never show live numbers).
      max_models="--max-models 1"
      for arg in "$@"; do
        case "$arg" in
          --max-models|--max-models=*)
            max_models=""
            ;;
        esac
      done
      # shellcheck disable=SC2086
      exec "$REAL" --endpoint "http://127.0.0.1:$port/v1" --api-key-file "$keyfile" \
        $max_models "$@"
    fi
  fi
fi

exec "$REAL" "$@"
