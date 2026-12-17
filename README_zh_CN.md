<div align="center">

# zashboard-windows

用 Caddy 在 Windows 后台静默运行 [Zashboard](https://github.com/Zephyruso/zashboard)，登录后自动启动。

[English](README.md) · **简体中文**

</div>

双击桌面的 **Zashboard** 快捷方式，即可用默认浏览器打开 [http://127.0.0.1:8080/](http://127.0.0.1:8080/)。你可以在同一个面板里保存、命名和切换多台设备的 Mihomo 兼容后端。

Caddy 只在本机 IPv4 回环地址提供静态网页，浏览器直接连接各设备的后端。脚本用当前用户的普通权限创建计划任务，保留原有的防火墙、系统代理和路由器设置。无需注册 Windows 服务，也无需 Python 或 Docker。

## 快速开始

在 64 位 Windows 10 或 11 上打开普通 PowerShell 窗口。以下步骤假设 [Scoop](https://scoop.sh/) 安装在默认位置，且系统自带的 .NET Framework 编译器位于 `%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe`。已安装 Caddy 时可跳过第一条命令。

```powershell
scoop install caddy
git clone https://github.com/doubyoungle/zashboard-windows.git
Set-Location .\zashboard-windows
```

也可以单独下载 [Zashboard.ps1](Zashboard.ps1)，在脚本所在目录打开 PowerShell。计划任务使用绝对路径，请选一个可以长期保留的目录。

**如果脚本同目录已有 `dist.zip`，`Install` 会直接使用它，不访问 GitHub。** 如果没有，脚本会从 [Zashboard 官方最新发布页](https://github.com/Zephyruso/zashboard/releases/latest) 下载 `dist.zip`，保存到脚本旁边供以后复用。保存前会检查文件大小和压缩包目录结构。如果 GitHub 提供了 SHA-256 摘要，脚本也会核对。

```powershell
.\Zashboard.ps1 Install
```

安装时脚本会立即启动面板，并检查计划任务、监听地址、Caddy 进程和首页内容。安装完成后可以直接双击桌面快捷方式，无需注销。如果其他程序占用了 8080 端口，脚本会中止部署，保留该进程。

## 添加和切换后端

点击「添加后端」或「管理后端」，按设备的实际配置填写协议、主机、API 端口和密钥。在「标签」里填写方便辨认的名字，例如「家里主路由」或「笔记本」，然后保存。点击当前后端名称即可切换设备。

请一直使用同一个浏览器配置和上面的完整地址。改用 `localhost` 后，浏览器会将它视为另一个站点。后端列表和凭据保存在浏览器配置中，复制部署文件不会带走这些数据。请勿把密钥提交到 Git。

## 日常管理

在安装目录中运行以下命令。

| PowerShell 命令 | 作用 |
| --- | --- |
| `.\Zashboard.ps1 Install` | 安装或更新面板、登录计划任务和桌面快捷方式。 |
| `.\Zashboard.ps1 Check` | 检查运行状态，不会主动启动面板。 |
| `.\Zashboard.ps1 Stop` | 停止启动器和 Caddy，下次登录仍会自启。 |
| `.\Zashboard.ps1 Start` | 立即启动任务，重复执行只保留一个实例。 |
| `.\Zashboard.ps1 Uninstall` | 停止并移除计划任务和受管快捷方式，保留本地文件和浏览器数据。 |

### 更新和迁移

重复执行 `Install` 会沿用本地版本。要获取最新版，请先把 `dist.zip` 移出安装目录，再执行 `Install`。要安装指定版本，请用对应版本的压缩包替换 `dist.zip`。压缩包有变化时，脚本会把旧网页目录保留为 `dist.backup-*`。

新电脑装好 Caddy 且能访问 GitHub 时，**只需带上 `Zashboard.ps1`**。如果要离线安装或沿用原版本，请同时复制 `dist.zip`。脚本会在本机生成 `ZashboardLauncher.cs` 并编译出 `ZashboardLauncher.exe`。启动器让 Caddy 在后台静默运行，并通过 Windows 作业对象确保停止任务时 Caddy 一起退出。部署后请保留启动器程序。

如果要在同一台电脑上更换安装目录，请先在原目录执行 `Uninstall`，再到新目录执行 `Install`。

## 常见问题

- **下载失败或本地压缩包无效** — 从 [官方发布页](https://github.com/Zephyruso/zashboard/releases/latest) 手动下载 `dist.zip`，放到脚本旁边后重新执行 `Install`。压缩包应包含 `dist/index.html` 和 `dist/favicon.ico`。脚本不会自动覆盖已有压缩包。
- **找不到 Caddy** — 检查 `$HOME\scoop\apps\caddy\current\caddy.exe` 是否存在。如果使用自定义 Scoop 路径，请在安装前修改脚本中的 `$exe`。
- **端口被占用** — 运行 `Get-NetTCPConnection -LocalPort 8080 -State Listen`，根据 PID 确认占用程序后再决定如何处理。
- **面板能打开，但后端连不上** — 检查设备的 API 地址和密钥，并确认后端允许来自 `http://127.0.0.1:8080` 的浏览器请求。Caddy 不代理 API 请求。
