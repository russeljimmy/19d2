#!/usr/bin/env bash
set -euo pipefail
umask 077

readonly APP_PATH="${BROWSEROS_APPIMAGE:-${HOME}/Applications/BrowserOS.AppImage}"
readonly PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly STATE_DIR="${XDG_CACHE_HOME:-${HOME}/.cache}/browseros-vnc"
readonly CONFIG_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/browseros-vnc"
readonly OPENBOX_CONFIG_FILE="${XDG_CONFIG_HOME:-${HOME}/.config}/openbox/rc.xml"
readonly REOPEN_COMMAND_LINK="${HOME}/.local/bin/reopen-browseros"
readonly NOVNC_RUNTIME_WEB_ROOT="${STATE_DIR}/novnc-web"
readonly DISPLAY_NAME="${BROWSEROS_DISPLAY:-:99}"
readonly DISPLAY_WIDTH="${DISPLAY_WIDTH:-1280}"
readonly DISPLAY_HEIGHT="${DISPLAY_HEIGHT:-720}"
readonly DISPLAY_DEPTH="${DISPLAY_DEPTH:-24}"
readonly VNC_PORT="${VNC_PORT:-5900}"
readonly NOVNC_PORT="${NOVNC_PORT:-6080}"
readonly NOVNC_BIND_ADDRESS="${NOVNC_BIND_ADDRESS:-127.0.0.1}"
readonly VNC_PASSWORD_FILE="${VNC_PASSWORD_FILE:-${CONFIG_DIR}/vnc.passwd}"
NOVNC_WEB_ROOT="${NOVNC_WEB_ROOT:-}"
if [[ -z "$NOVNC_WEB_ROOT" ]]; then
    for candidate in /usr/share/novnc "${HOME}/.local/share/novnc"; do
        if [[ -d "$candidate" ]]; then
            NOVNC_WEB_ROOT="$candidate"
            break
        fi
    done
fi
readonly NOVNC_WEB_ROOT="${NOVNC_WEB_ROOT:-/usr/share/novnc}"

die() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

ensure_openbox_shortcut() {
    local temporary_config
    mkdir -p "${OPENBOX_CONFIG_FILE%/*}" "${HOME}/.local/bin"
    if [[ -e "$REOPEN_COMMAND_LINK" && ! -L "$REOPEN_COMMAND_LINK" ]]; then
        die "Cannot install BrowserOS shortcut helper; path already exists: $REOPEN_COMMAND_LINK"
    fi
    ln -sfn "$PROJECT_DIR/reopen-browseros.sh" "$REOPEN_COMMAND_LINK"

    if [[ ! -f "$OPENBOX_CONFIG_FILE" ]]; then
        [[ -f /etc/xdg/openbox/rc.xml ]] || die 'Default Openbox configuration not found.'
        cp /etc/xdg/openbox/rc.xml "$OPENBOX_CONFIG_FILE"
    fi

    if ! grep -Fq '<keybind key="C-A-b">' "$OPENBOX_CONFIG_FILE"; then
        temporary_config="$(mktemp "${OPENBOX_CONFIG_FILE}.XXXXXX")"
        if ! awk '
            /<keyboard>/ && !inserted {
                print
                print "  <keybind key=\"C-A-b\">"
                print "    <action name=\"Execute\">"
                print "      <command>/bin/bash -lc \"$HOME/.local/bin/reopen-browseros\"</command>"
                print "    </action>"
                print "  </keybind>"
                inserted = 1
                next
            }
            { print }
            END { if (!inserted) exit 1 }
        ' "$OPENBOX_CONFIG_FILE" >"$temporary_config"; then
            rm -f "$temporary_config"
            die "Could not add the BrowserOS shortcut to $OPENBOX_CONFIG_FILE"
        fi
        chmod --reference="$OPENBOX_CONFIG_FILE" "$temporary_config"
        mv -f "$temporary_config" "$OPENBOX_CONFIG_FILE"
    fi

    if [[ -f "$STATE_DIR/openbox.pid" ]] && pid_is_running "$(cat "$STATE_DIR/openbox.pid")"; then
        DISPLAY="$DISPLAY_NAME" openbox --reconfigure ||
            die "Could not reload Openbox configuration: $OPENBOX_CONFIG_FILE"
    fi
}

pid_is_running() {
    [[ "$1" =~ ^[1-9][0-9]*$ ]] && kill -0 "$1" 2>/dev/null
}

for command_name in curl openbox setsid websockify x11vnc Xvfb; do
    require_command "$command_name"
done
[[ -x "$APP_PATH" ]] || die "BrowserOS AppImage not found or not executable: $APP_PATH (run ./install.sh)"
[[ -d "$NOVNC_WEB_ROOT" ]] || die "noVNC web assets not found: $NOVNC_WEB_ROOT"
[[ "$DISPLAY_WIDTH" =~ ^[1-9][0-9]*$ && "$DISPLAY_HEIGHT" =~ ^[1-9][0-9]*$ && "$DISPLAY_DEPTH" =~ ^[1-9][0-9]*$ ]] ||
    die 'Display width, height, and depth must be positive integers.'
[[ "$VNC_PORT" =~ ^[1-9][0-9]{0,4}$ && "$NOVNC_PORT" =~ ^[1-9][0-9]{0,4}$ ]] ||
    die 'VNC_PORT and NOVNC_PORT must be valid TCP port numbers.'
(( VNC_PORT <= 65535 && NOVNC_PORT <= 65535 && VNC_PORT != NOVNC_PORT )) ||
    die 'VNC_PORT and NOVNC_PORT must be distinct ports from 1 to 65535.'

mkdir -p "$STATE_DIR" "$CONFIG_DIR"
chmod 0700 "$CONFIG_DIR"
mkdir -p "$(dirname -- "$VNC_PASSWORD_FILE")"
mkdir -p "$NOVNC_RUNTIME_WEB_ROOT"
for asset in "$NOVNC_WEB_ROOT"/*; do
    [[ -e "$asset" ]] || continue
    [[ "${asset##*/}" == index.html ]] && continue
    ln -sfn "$asset" "$NOVNC_RUNTIME_WEB_ROOT/${asset##*/}"
done
cp "$PROJECT_DIR/novnc-index.html" "$NOVNC_RUNTIME_WEB_ROOT/index.html"

if [[ -f "$STATE_DIR/xvfb.pid" ]] && pid_is_running "$(cat "$STATE_DIR/xvfb.pid")"; then
    if "$PROJECT_DIR/status.sh" >/dev/null 2>&1; then
        printf 'BrowserOS desktop already appears to be running.\n'
        printf 'noVNC: http://localhost:%s/vnc.html?autoconnect=true&resize=scale\n' "$NOVNC_PORT"
        exit 0
    fi
    die "Display $DISPLAY_NAME is already active but this project does not own its services. Stop the existing desktop or select another display and ports."
fi

if [[ ! -s "$VNC_PASSWORD_FILE" ]]; then
    password="${BROWSEROS_VNC_PASSWORD:-}"
    unset BROWSEROS_VNC_PASSWORD
    if [[ -n "$password" ]]; then
        [[ "${#password}" -ge 6 && "${#password}" -le 8 ]] ||
            die 'BROWSEROS_VNC_PASSWORD must contain 6-8 characters.'
    else
        [[ -t 0 ]] ||
            die "No VNC password file found at $VNC_PASSWORD_FILE; configure the BROWSEROS_VNC_PASSWORD Codespaces secret or run ./start.sh in a terminal."
        while true; do
            read -r -s -p 'Choose a VNC password (6-8 characters): ' password
            printf '\n'
            read -r -s -p 'Confirm VNC password: ' confirmation
            printf '\n'
            if [[ "$password" == "$confirmation" && "${#password}" -ge 6 && "${#password}" -le 8 ]]; then
                break
            fi
            printf 'Passwords must match and contain 6-8 characters.\n' >&2
        done
    fi
    x11vnc -storepasswd "$password" "$VNC_PASSWORD_FILE" >/dev/null
    unset password confirmation
fi
unset BROWSEROS_VNC_PASSWORD
chmod 0600 "$VNC_PASSWORD_FILE"
ensure_openbox_shortcut

export DISPLAY="$DISPLAY_NAME"
export XDG_SESSION_TYPE=x11
export XDG_CURRENT_DESKTOP=Openbox
export HOME

start_group() {
    local name="$1"
    shift
    setsid "$@" >"$STATE_DIR/${name}.log" 2>&1 </dev/null &
    local pid=$!
    printf '%s\n' "$pid" >"$STATE_DIR/${name}.pid"
    sleep 1
    if ! kill -0 "$pid" 2>/dev/null; then
        printf 'Failed to start %s. See %s/%s.log\n' "$name" "$STATE_DIR" "$name" >&2
        return 1
    fi
}

cleanup_started() {
    local name pid
    for name in browseros novnc vnc openbox xvfb; do
        if [[ -f "$STATE_DIR/${name}.pid" ]]; then
            pid="$(cat "$STATE_DIR/${name}.pid")"
            kill -TERM -- "-$pid" 2>/dev/null || true
            rm -f "$STATE_DIR/${name}.pid"
        fi
    done
}

trap cleanup_started EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
start_group xvfb Xvfb "$DISPLAY_NAME" -screen 0 "${DISPLAY_WIDTH}x${DISPLAY_HEIGHT}x${DISPLAY_DEPTH}" -ac +extension RANDR

for _ in {1..30}; do
    if [[ -S "/tmp/.X11-unix/X${DISPLAY_NAME#:}" ]]; then
        break
    fi
    sleep 1
done
[[ -S "/tmp/.X11-unix/X${DISPLAY_NAME#:}" ]] || die "Xvfb did not create display $DISPLAY_NAME."

start_group openbox openbox --sm-disable
start_group vnc x11vnc -display "$DISPLAY_NAME" -forever -shared -localhost \
    -rfbport "$VNC_PORT" -rfbauth "$VNC_PASSWORD_FILE" -desktop BrowserOS -noxdamage
start_group novnc websockify --web="$NOVNC_RUNTIME_WEB_ROOT" --heartbeat=30 \
    "$NOVNC_BIND_ADDRESS:$NOVNC_PORT" "127.0.0.1:$VNC_PORT"

"$PROJECT_DIR/reopen-browseros.sh"

ready=0
for _ in {1..60}; do
    if curl --fail --silent --max-time 2 "http://127.0.0.1:${NOVNC_PORT}/vnc.html" >/dev/null &&
        curl --fail --silent --max-time 2 http://127.0.0.1:9200/system/health |
            grep -q '"status":"ok"'; then
        ready=1
        break
    fi
    sleep 1
done
(( ready )) || die "BrowserOS/noVNC did not become healthy. Check logs in $STATE_DIR."

trap - EXIT INT TERM
printf 'BrowserOS desktop started.\n'
printf 'noVNC: http://localhost:%s/vnc.html?autoconnect=true&resize=scale\n' "$NOVNC_PORT"
printf 'VNC client: localhost:%s\n' "$VNC_PORT"
printf 'Logs: %s\n' "$STATE_DIR"
