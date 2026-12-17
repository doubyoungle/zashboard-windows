<div align="center">

# zashboard-windows

Run [Zashboard](https://github.com/Zephyruso/zashboard) silently on Windows with Caddy and start it automatically at sign-in.

**English** · [简体中文](README_zh_CN.md)

</div>

Double-click **Zashboard** on your desktop to open [http://127.0.0.1:8080/](http://127.0.0.1:8080/) in your default browser. You can name and switch between multiple Mihomo-compatible backends from the same dashboard.

Caddy serves only the local static files on IPv4 loopback. Your browser connects directly to each backend. The script leaves the firewall, system proxy and router settings unchanged. It uses a current-user scheduled task with standard privileges. No Windows service, Python or Docker is required.

## Quick start

Use a regular PowerShell window on 64-bit Windows 10 or 11. You need [Scoop](https://scoop.sh/) in its default location and the Windows .NET Framework compiler at `%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe`. Skip the first command if Caddy is already installed.

```powershell
scoop install caddy
git clone https://github.com/doubyoungle/zashboard-windows.git
Set-Location .\zashboard-windows
```

You can also download [Zashboard.ps1](Zashboard.ps1) alone and open PowerShell in its folder. Choose a permanent folder because the scheduled task uses absolute paths.

**If `dist.zip` is next to the script, `Install` uses it without contacting GitHub.** Otherwise, it downloads `dist.zip` from the [latest official Zashboard release](https://github.com/Zephyruso/zashboard/releases/latest) and saves it beside the script for reuse. Before saving, it checks the file size, archive layout and SHA-256 digest when provided by GitHub.

```powershell
.\Zashboard.ps1 Install
```

Install starts the dashboard immediately and checks the task, listener, Caddy process and homepage. You can open the desktop shortcut without signing out. If another program owns port 8080, the script stops deployment and leaves that process running.

## Add and switch backends

Choose **Add backend** or **Manage backends**. Enter the protocol, host, API port and secret configured on the device. Give each entry a label such as “Home router” or “Laptop”, then save it. Select the current backend name to switch devices.

Keep using the same browser profile and the exact address above. Switching to `localhost` changes the browser origin. Saved devices and credentials belong to the browser profile and do not travel with the deployment files. Keep secrets out of Git.

## Manage the installation

Run these commands from the installation folder.

| PowerShell | Effect |
| --- | --- |
| `.\Zashboard.ps1 Install` | Install or update the dashboard, sign-in task and desktop shortcut. |
| `.\Zashboard.ps1 Check` | Verify the running dashboard without starting it. |
| `.\Zashboard.ps1 Stop` | Stop the launcher and Caddy. The next sign-in still starts them. |
| `.\Zashboard.ps1 Start` | Start the task now. Repeated starts keep one instance. |
| `.\Zashboard.ps1 Uninstall` | Stop the task and remove it and the managed shortcut. Local files and browser data remain. |

### Updates and migration

Running `Install` again keeps the local version. To fetch the latest release, move `dist.zip` out of the installation folder and rerun `Install`. To select a specific version, replace `dist.zip` with the archive from that release. When the archive changes, the script keeps the previous site in a `dist.backup-*` folder.

On a new PC with Caddy installed and access to GitHub, **you only need `Zashboard.ps1`**. Copy `dist.zip` too for offline installation or to keep the same version. The script generates `ZashboardLauncher.cs` and compiles `ZashboardLauncher.exe` locally. The launcher starts Caddy without a console window and ties its lifetime to the scheduled task through a Windows job object. Leave the generated executable in place.

To move the installation on the same PC, run `Uninstall` in the old folder first, then run `Install` in the new one.

## Troubleshooting

- **Download failed or local archive invalid** — Download `dist.zip` manually from the [official releases](https://github.com/Zephyruso/zashboard/releases/latest), place it beside the script and rerun `Install`. It must contain `dist/index.html` and `dist/favicon.ico`. The script never overwrites an existing archive.
- **Caddy missing** — Check `$HOME\scoop\apps\caddy\current\caddy.exe`. For a custom Scoop location, adjust `$exe` in the script before installation.
- **Port busy** — Run `Get-NetTCPConnection -LocalPort 8080 -State Listen` and identify the owning PID before deciding whether to stop it.
- **Dashboard opens but a backend fails** — Check the device API address, credentials and whether the backend accepts browser requests from `http://127.0.0.1:8080`. Caddy does not proxy API requests.
