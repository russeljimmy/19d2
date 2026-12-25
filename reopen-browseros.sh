#!/usr/bin/env bash
set -euo pipefail
umask 077

readonly APP_PATH="${BROWSEROS_APPIMAGE:-${HOME}/Applications/BrowserOS.AppImage}"
readonly STATE_DIR="${XDG_CACHE_HOME:-${HOME}/.cache}/browseros-vnc"
readonly PID_FILE="${STATE_DIR}/browseros.pid"
browser_args=(--appimage-extract-and-run --disable-gpu --disable-dev-shm-usage --no-first-run)

if [[ ! -x "$APP_PATH" ]]; then
    printf 'BrowserOS AppImage not found or not executable: %s\n' "$APP_PATH" >&2
    exit 1
fi

if ! unshare -Ur true >/dev/null 2>&1; then
    browser_args+=(--no-sandbox)
fi

if [[ -f "$PID_FILE" ]]; then
    pid="$(cat "$PID_FILE")"
    if [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null; then
        setsid "$APP_PATH" "${browser_args[@]}" \
            >/dev/null 2>&1 </dev/null &
        exit 0
    fi
fi

mkdir -p "$STATE_DIR"
setsid "$APP_PATH" "${browser_args[@]}" \
    >"$STATE_DIR/browseros.log" 2>&1 </dev/null &
pid=$!
printf '%s\n' "$pid" >"$PID_FILE"

sleep 1
if ! kill -0 "$pid" 2>/dev/null; then
    rm -f "$PID_FILE"
    printf 'Failed to start BrowserOS. See %s/browseros.log\n' "$STATE_DIR" >&2
    exit 1
fi
