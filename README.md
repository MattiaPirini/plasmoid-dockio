# Dockio (fork)

A private fork of [brilliantnz/plasmoid-dockio](https://github.com/brilliantnz/plasmoid-dockio) (remote `upstream`, push disabled), with its own widget ID `org.mattia.dockio`. Every push to `main` is released by CI (`.github/workflows/release.yml`, tags `plasma-v*` because upstream uses `v*`). [globus-auto-install](https://github.com/MattiaPirini/globus-auto-install) installs the release (`globus-update widgets`).

Changes from upstream:

- **Docker engine state from systemd** (`systemctl is-active docker.service`), never from the socket: with `docker.socket` enabled, a request to the socket starts the engine, so the old check kept waking it up. Start and Stop act on `docker.socket` and `docker.service` together (no password where a polkit rule allows it, as globus-system does for the docker group; otherwise it retries through pkexec, which asks), show a spinner, and report a failure or a cancelled prompt in the error bar.
- **Engine and Prune actions**: Start/Stop Docker Engine and Prune Containers (removes every stopped container, after a confirmation) are the widget's actions, so the system tray shows them in its own heading next to the title. Where there is no such heading (a panel or the desktop), the popup shows them in a row above the search. While the engine is stopped, the list offers a Start button. The status bar (on by default) shows the engine state, plus the counts while it runs.
- **Grouped by network**: each network is a collapsible header (state remembered) with its running count and Start / Stop / Restart / Drop for all of its containers; the containers are indented below it. A container on several networks shows under each one. Drop force-removes the containers, then deletes the network (Docker's `bridge`, `host` and `none` are kept).
- **Custom title** (Settings → General → Title): the header, tooltip and system tray entry.
- The settings pages use the standard Qt Quick controls (the Plasma ones had the wrong colours in the settings window).

---

# Dockio

Control your docker containers from plasma applet.

> [!NOTE]
> To use the plasmoid widget effectively, it is essential to run Docker without requiring sudo privileges.

## Features

- [X] Start / Stop Docker from applet
- [X] List all available containers
- [X] Start, Stop, Restart and Delete containers
- [X] Show containers info
- [X] Inspect containers
- [X] Container logs shortcut
- [X] Exec container shortcut
- [ ] Remote Docker (To do)

## Screenshots

![Main Page](./image/screenshot1.png)
![Opt Page](./image/screenshot2.png)

## Package Dependencies

### Arch

```bash
sudo pacman -S curl kdeplasma-addons
```

## Installation

### KDE Store (Recommended)

[Store link](https://store.kde.org/p/2185626)

1. Right click on the desktop
2. Click on "Enter Edit Mode"
3. Click on "Add Widgets"
4. Click on "Get New Widgets"
5. Click on "Download New Plasma Widgets"
6. Search for "Dockio"
7. Click on "Install" and you're done!

Go to Configure System Tray > Entries > System Services then choose "Show when relevant" or "Always shown"

### Build it Yourself

```bash
git clone https://github.com/imoize/plasmoid-dockio.git
cd plasmoid-dockio
kpackagetool6 -t Plasma/Applet -i package
```

Restart plasmashell
```bash
systemctl --user restart plasma-plasmashell
```

Go to Configure System Tray > Entries > System Services then choose "Show when relevant" or "Always shown"

### Run Docker without sudo privileges

To utilize the plasmoid widget for managing Docker containers, it's essential to run Docker without requiring sudo privileges. This ensures that the functionality works as expected. See [here](https://docs.docker.com/engine/install/linux-postinstall/) for detailed information.

Create the docker group.
```bash
sudo groupadd docker
```

Add your user to the docker group.
```bash
sudo usermod -aG docker $USER
```

Log out and log back in so that your group membership is re-evaluated.