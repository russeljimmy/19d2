# BrowserOS Linux Remote Desktop

Run the **original BrowserOS** Linux AppImage in a lightweight virtual desktop
and access it through a browser using noVNC. This project replaces the former
Chromium-in-Docker setup; it does not install BrowserOS Neo and does not change
the host Linux release.

## Requirements

- Ubuntu 24.04 (amd64) or a compatible x86_64 Linux distribution
- An X11 virtual display, VNC server, and noVNC proxy (installed below)
- Internet access to download the official BrowserOS AppImage
- About 300 MB for the AppImage, plus browser profile/cache space

The tested environment has 2 CPU cores and 8 GB RAM. BrowserOS itself uses
more resources when pages, tabs, or extensions are active; keep the number of
open tabs modest for the smoothest experience.

## Install

For a new Codespace, the repository's dev-container configuration automatically
forwards port 6080 privately and ignores the raw VNC and BrowserOS control
ports. From the repository root, run this single command in the terminal:

```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl fuse libasound2t64 libfuse2t64 libnss3 novnc openbox websockify x11vnc xvfb && ./install.sh && ./start.sh
```

The AppImage is stored in `~/Applications/BrowserOS.AppImage`, outside the
repository. The installer downloads from the original BrowserOS link published
on [browseros.com/download](https://www.browseros.com/download/), checks the
download is an ELF executable, and makes it executable. It does not download
BrowserOS Neo. The AppImage is not committed to Git.
The project scripts and documentation use the repository license; the
separately downloaded BrowserOS application remains subject to its upstream
license and terms.

## Start and connect

```bash
./start.sh
```

On first start, choose a VNC password when prompted. VNC's password format
supports at most 8 characters; use 6–8 characters. The password file is stored
with owner-only permissions outside the repository. The launcher also installs
the **Ctrl+Alt+B** BrowserOS shortcut in the per-user Openbox configuration.

To avoid the terminal password prompt in a new Codespace, create a GitHub
Codespaces secret named `BROWSEROS_VNC_PASSWORD` for this repository. Set its
value to a VNC password of 6–8 characters. The launcher uses it to create the
private VNC password file and removes it from its environment; noVNC still asks
for the password when you connect. The secret value is never stored in Git.

Open the **noVNC web page**. The root page on port 6080 redirects to the
desktop client:

```text
http://localhost:6080/vnc.html?autoconnect=true&resize=scale
```

Port `6080` is the browser-based desktop and is automatically forwarded as
**private** in new Codespaces. Open it from the Codespaces Ports tab; the root
URL redirects to the desktop client. Be signed in to GitHub to use the private
forwarded URL. Port `5900` is the raw VNC protocol for VNC client applications,
not a web page, and is configured not to auto-forward.

Port `9200` is BrowserOS's health/control endpoint, not the desktop UI. Its root
may return `404`; the health endpoint used by the launcher is
`http://localhost:9200/system/health`. Do not forward or expose port 9200, or
the raw VNC port, publicly.

Within the remote desktop, press **Ctrl+Alt+B** to reopen BrowserOS if its
window is closed. Focus the noVNC desktop first so the shortcut is sent to
Openbox.

## Management

```bash
./status.sh  # Check BrowserOS and noVNC
./stop.sh    # Stop this project's desktop processes
```

BrowserOS profile data remains in its normal user profile under
`~/.config/browser-os/.browseros`; it is not stored in the repository. noVNC listens on
`127.0.0.1:6080` by default. Set `NOVNC_BIND_ADDRESS=0.0.0.0` only when your
remote desktop host requires a non-loopback listener, and restrict access with
the host firewall / private port forwarding.

The display defaults to `1280x720x24` to limit rendering and framebuffer work.
Override it with `BROWSEROS_DISPLAY` (for example `:99`),
`DISPLAY_WIDTH`, `DISPLAY_HEIGHT`, and `DISPLAY_DEPTH`. BrowserOS starts with
GPU acceleration disabled for virtual-display compatibility and uses its normal
sandbox when unprivileged user namespaces are available.

## Troubleshooting

- **AppImage cannot start:** the launcher uses AppImage's
  `--appimage-extract-and-run` mode because Codespaces containers may not have
  access to `/dev/fuse`, even when `libfuse2t64` is installed. Confirm that the
  AppImage is executable (`chmod +x ~/Applications/BrowserOS.AppImage`). It
  also uses Chromium's `--no-sandbox` option only when the container blocks
  unprivileged user namespaces; this reduces browser-process isolation.
- **Port already in use:** stop the old service or select another noVNC port
  with `NOVNC_PORT`. The raw VNC port is configurable with `VNC_PORT`.
- **Blank/slow desktop:** check `~/.cache/browseros-vnc/` logs; try a smaller
  display and close unused tabs/extensions.
- **Codespaces shows an error:** open the forwarded **6080** port rather than
  5900, and ensure the port visibility is private.

Logs and PID files are stored under `~/.cache/browseros-vnc/`.