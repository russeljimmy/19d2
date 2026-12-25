# Cautions: BrowserOS startup in Codespaces

This note records the startup failures found in the Codespaces setup, their
causes, and the fixes. Use it before changing the launcher or diagnosing a
similar failure in another Codespace.

## Incident summary

The desktop startup command installed the listed Ubuntu packages, installed
the BrowserOS AppImage, and ran `./start.sh`. The following `./status.sh`
reported Xvfb, Openbox, VNC, noVNC, and BrowserOS stopped; ports 6080 and
5900 were unavailable, and the BrowserOS health endpoint did not respond.

Those symptoms were downstream of BrowserOS exiting. `start.sh` starts the
desktop services, launches BrowserOS, waits for noVNC and BrowserOS health,
and cleans up the started services when startup fails. Therefore, seeing all
services stopped does not by itself identify which service failed first.
Check the per-service logs under `~/.cache/browseros-vnc/`, especially
`browseros.log`, before changing configuration.

## Problems found and fixes

### 1. The container had no usable FUSE device

The first BrowserOS log reported that it could not mount the AppImage because
FUSE was unavailable. Installing `fuse` and `libfuse2t64` installs user-space
packages; it does not guarantee that a Codespaces container can access the
host kernel's `/dev/fuse` device. Loading a kernel module from inside the
container is not a reliable fix.

**Fix:** `reopen-browseros.sh` passes AppImage's
`--appimage-extract-and-run` option. It extracts the application temporarily
and runs it without mounting the AppImage, so startup does not depend on
`/dev/fuse`.

### 2. BrowserOS needed an NSS runtime library

After bypassing the FUSE mount, the dynamic loader reported that
`libnspr4.so` was missing. The original package list did not install it.
Ubuntu's `libnss3` package depends on `libnspr4`.

**Fix:** the documented one-command install now includes `libnss3`. Keep this
dependency in the command for fresh Codespaces.

### 3. The container blocked Chromium's sandbox namespaces

After installing the missing library, Chromium exited with `No usable
sandbox!`. This environment could not create unprivileged user namespaces
(`unshare -Ur true` failed), and it did not have a usable setuid sandbox
helper.

**Fix:** `reopen-browseros.sh` probes user-namespace availability. It adds
`--no-sandbox` only when the probe fails; otherwise it leaves Chromium's
normal sandbox enabled. Disabling the browser sandbox reduces process
isolation, so do not make this option unconditional or describe it as an
equivalent security configuration.

## Known-good install command

Run from the repository root in a fresh Ubuntu 24.04 Codespace:

```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl fuse libasound2t64 libfuse2t64 libnss3 novnc openbox websockify x11vnc xvfb && ./install.sh && ./start.sh
```

The Codespaces secret `BROWSEROS_VNC_PASSWORD` should contain a 6–8 character
VNC password. Never print, commit, or copy the secret into a log or document.
The launcher stores the VNC credential file outside the repository with
owner-only permissions. noVNC still prompts for that password when connecting.

## Preserve these behaviors

- Port 6080 is the noVNC web desktop and is automatically forwarded privately
  by `.devcontainer/devcontainer.json`.
- Port 5900 is the raw VNC service; do not expose it publicly.
- Port 9200 is BrowserOS's health/control endpoint; do not forward or expose it.
- The repository's Openbox shortcut is **Ctrl+Alt+B** (`C-A-b` in `rc.xml`).
  Keep the binding and `reopen-browseros.sh` helper intact unless the user
  explicitly asks to change the shortcut.
- Keep using the original BrowserOS AppImage and noVNC setup; do not replace
  them as a workaround for startup errors.

## Verification checklist

After starting, run:

```bash
./status.sh
curl --fail --silent http://127.0.0.1:9200/system/health
curl --fail --silent --output /dev/null --write-out '%{http_code}\n' http://127.0.0.1:6080/vnc.html
```

Expect every service to be reported running, the health response to contain
`"status":"ok"`, and the noVNC request to return HTTP 200. Confirm port 5900
accepts TCP connections and connect through the Codespaces-forwarded private
port 6080. If startup fails, inspect the logs in `~/.cache/browseros-vnc/`;
do not infer the root cause from the final stopped-service summary alone.

## Confirm the checkout before editing or publishing

The incident report's terminal showed `/workspaces/25dec`, while the checkout
available during this fix was `/workspaces/19d2` (`russeljimmy/19d2`).
Another coding session should verify `git rev-parse --show-toplevel` and
`git remote -v` before editing or pushing, and ensure it is operating on the
intended repository and branch.
