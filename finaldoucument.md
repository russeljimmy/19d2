# BrowserOS Linux Remote Desktop

## Project overview

This project runs the original BrowserOS Linux AppImage in a virtual X11
desktop and exposes that desktop through VNC and noVNC. It is intended for
Ubuntu 24.04 or a compatible x86_64 Linux environment, including GitHub
Codespaces. It does not install BrowserOS Neo.

The desktop stack is:

- **Xvfb** provides a virtual display.
- **Openbox** manages desktop windows and keyboard shortcuts.
- **x11vnc** exposes the display to VNC clients.
- **websockify/noVNC** provides browser access to VNC.
- **BrowserOS** is the application running inside the desktop.

## Project scripts and files

- [`install.sh`](./install.sh) downloads the official BrowserOS AppImage,
  verifies that the download is an ELF executable, and installs it at
  `~/Applications/BrowserOS.AppImage`.
- [`start.sh`](./start.sh) checks prerequisites, prepares the noVNC web root,
  prompts for a VNC password on first use, configures the Openbox shortcut,
  starts the virtual desktop services and BrowserOS, and checks service health.
- [`reopen-browseros.sh`](./reopen-browseros.sh) launches or reopens BrowserOS
  while maintaining the process ID and log used by the management scripts.
- [`status.sh`](./status.sh) checks the processes and health endpoints.
- [`stop.sh`](./stop.sh) stops this project's desktop processes without
  removing the BrowserOS profile or saved VNC password.
- [`novnc-index.html`](./novnc-index.html) redirects the noVNC web root to its
  BrowserOS desktop client.
- [`README.md`](./README.md) contains installation and operational guidance.

## Installation and use

In a new Codespace, the dev-container configuration automatically forwards
port 6080 privately and ignores ports 5900 and 9200. From the repository root,
run this single command in the terminal:

```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl fuse libasound2t64 libfuse2t64 libnss3 novnc openbox websockify x11vnc xvfb && ./install.sh && ./start.sh
```

The launcher runs the AppImage with `--appimage-extract-and-run` for containers
without `/dev/fuse`. If the container also blocks unprivileged user
namespaces, it passes Chromium's `--no-sandbox` option; this permits launch but
reduces browser-process isolation.

On first start, the launcher uses the `BROWSEROS_VNC_PASSWORD` environment
variable if present; otherwise it asks for a password interactively. To avoid
the terminal prompt in a new Codespace, add a GitHub Codespaces secret named
`BROWSEROS_VNC_PASSWORD` for the repository with a 6–8 character value. VNC
supports at most 8 characters. The launcher uses the secret only to create the
private VNC password file and removes it from its environment; noVNC still asks
for that password when you connect. The saved credential is outside the
repository under `~/.config/browseros-vnc/vnc.passwd`, with owner-only
permissions. Subsequent starts reuse it. Do not use a password that protects
other accounts.

Open the noVNC desktop at:

```text
http://localhost:6080/
```

The root page redirects to
`/vnc.html?autoconnect=true&resize=scale`. In Codespaces, forward port 6080 as
**private** and open its forwarded HTTPS URL. Focus the remote desktop and use
**Ctrl+Alt+B** to open BrowserOS again if its window is closed.

## Ports and security

- **6080** — browser-based noVNC desktop. New Codespaces automatically forward
  this port privately.
- **5900** — raw VNC protocol for VNC clients, not a web page. Do not expose it
  publicly.
- **9200** — BrowserOS health/control endpoint, not the desktop UI. The root
  path can return `404`; the launcher's health check uses
  `/system/health`. Do not forward or expose port 9200. In the current
  environment it was observed listening on all interfaces.

## Runtime data and management

BrowserOS profile data remains in its normal user profile under
`~/.config/browser-os/.browseros`. Logs and process IDs are under
`~/.cache/browseros-vnc/`. The VNC password is stored separately from both the
repository and the BrowserOS profile.

Use the management commands:

```bash
./status.sh
./stop.sh
```

The noVNC bind address defaults to `127.0.0.1`. Only change it when remote
access requires a non-loopback listener, and protect the service with private
port forwarding and appropriate host access controls.

## Changes made for this setup

1. Added a noVNC root redirect so opening the forwarded port 6080 URL no longer
   shows a directory listing.
2. Added an Openbox **Ctrl+Alt+B** binding and the `reopen-browseros.sh` helper
   so BrowserOS can be relaunched without restarting the virtual desktop. The
   launcher configures the binding on first use in a new Codespace.
3. Updated the README with the shortcut and clarified that port 9200 is a
   health/control endpoint rather than a browser UI.
4. Added support for a Codespaces secret to avoid interactive terminal
   password entry in fresh Codespaces. In the current Codespace, installed the
   missing `fuse` and `libasound2t64` runtime packages so the AppImage could
   launch. The VNC credential was configured outside the repository; its value
   is not recorded here.
5. Added AppImage extraction mode for Codespaces without FUSE access, included
   the missing `libnss3` runtime dependency in the install command, and made
   the launcher use `--no-sandbox` only when user namespaces are unavailable.

Shell syntax, the noVNC redirect, the Openbox configuration, and the running
desktop health checks were verified after these changes.
