# ToolHub

**Windows 10/11 x64** · [下载 Windows 版](https://github.com/zyf6mnjphy-sys/ToolHub/releases?q=windows-) · [构建记录](https://github.com/zyf6mnjphy-sys/ToolHub/actions/workflows/windows-release.yml)

解压 ToolHub-windows-x64.zip 后双击 Install.cmd，安装到当前用户。需要 .NET Framework 4.8。主窗口或托盘面板按 Ctrl+Shift+U 手动检查更新。运行中每日匿名检查，确认后核对 GitHub 资产大小与 SHA-256，退出、安装并重启。请先保存工作并等待任务结束。安装包未做 Authenticode 签名。

**ToolHub · macOS**　[下载 Apple Silicon 版](https://github.com/zyf6mnjphy-sys/ToolHub/releases/latest) · [检查更新与发布说明](MacUpdates.md) · [自动构建](https://github.com/zyf6mnjphy-sys/ToolHub/actions/workflows/mac-release.yml)

## Windows 10 / 11 x64

The Windows tray hub uses .NET Framework 4.8. Build, run the tests and install from the repository root in PowerShell.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\windows\install.ps1 -Launch
```

The installer creates a per-user Start menu entry and registers the app with Windows Settings. For tests alone run `windows\build.ps1 -Test`. Exit from the tray before updating or uninstalling.

Hover over the four-square notification icon for a live preview. Click either mouse button to open the dark status panel. Running tools come first. Select a tool to open it, use the actions at the right, or choose **管理工具** for the full management window. **开机自启** opens the per-app login switches. Click outside or press Esc to dismiss. Tab and Shift+Tab move between controls, Enter activates the selection, and the wheel scrolls on small displays.

Install each child independently from its repository. ToolHub finds `%LOCALAPPDATA%\Programs\<name>\<name>.exe` and never downloads or replaces tools. Click a name to open the app. **启动常驻工具** starts SwiftDown, SmoothDisplay, QuickSnip, SwiftLogi and SwiftGlint in the tray. SwiftTick, SwiftSync, SwiftTune and SwiftHUD can also be opened individually.

Each row shows current status and quick actions. SwiftSync only previews from the hub. SwiftHUD offers statistics and floating status bar controls. Its name opens the current SwiftHUD panel, and the chevron opens the full window. In the management window, the last column exits one app. Exiting ToolHub leaves other apps running. The **登录自启** switches manage only this suite's per-user Run entries, initially off. **合并托盘图标** hides individual main icons while the hub runs, and the icons return after the hub exits. SwiftHUD's optional provider gauges are controlled separately in SwiftHUD.

Windows uses per-session window messages with fixed command IDs and an atomic status file at `%LOCALAPPDATA%\<name>\toolhub.status`. It does not expose a network listener. The management window uses the tray's dark palette. Each row has a live status, shortcuts, a per-user login switch and a quit button. Click a tool name to open its main window. The footer controls icon merging and ToolHub's own login setting. The default launch and `--panel` open the status panel. The Start menu and `--show` open the management window, `--tray` starts in the background and `--quit` exits. Windows uses native notification icons and per-user login entries in place of macOS status items and LaunchAgents.

## macOS

ToolHub puts five personal macOS tools behind one menu bar item. Left-click for the 328pt panel with live summaries and quick actions. All five cards fit without scrolling. Click a card to open its detail panel beneath the ToolHub icon. A stopped tool starts on demand. Right-click the icon for direct access to each tool.

The menu bar icon stays a template `square.grid.2x2` image in a square status item, with the tooltip **ToolHub**. The running counter shows **5/5 运行** when all five tools are running. Click **启动全部** to start any stopped tools.

SwiftDown keeps its own menu bar icon and remains available under **开机自启** as a standalone login item. Its card, quick menu entry, download summaries and download speed icon are removed from the macOS hub. **启动全部** starts only the five merged tools.

Child panels can return to ToolHub by posting `com.personal.toolhub.returnToHub` through `DistributedNotificationCenter.default()`, for example with `userInfo: ["tool": "swiftlogi"]` and `deliverImmediately: true`. ToolHub closes child panels, refreshes tool and login-item status, activates itself and opens its main panel beneath the menu bar icon, including when another app is active.

| Tool | Bundle identifier | Status and quick actions |
| --- | --- | --- |
| SmoothDisplay | `com.local.SmoothDisplay` | Resolution, HiDPI, refresh rate, and virtual displays. Refresh the display list. |
| QuickSnip | `com.quicksnip.app` | Capture and pin shortcuts and pin count. Capture, pin the clipboard, and open settings. |
| SwiftMos | `com.personal.swiftmos` | Scroll smoothing, direction, step, and permission or conflict state. Toggle smoothing and direction. |
| SwiftLogi | `com.personal.swiftlogi` | Logitech device summary, online count, and low battery indication. Refresh devices. |
| SwiftGlint | `com.personal.swiftglint` | Dictionary, candidate HUD, and automatic speech status. Look up the clipboard beneath the ToolHub icon and toggle the HUD. |

## Build and install

Run `./build.sh` on an Apple silicon Mac with Xcode and macOS 14 or later. It builds and signs `/Applications/ToolHub.app`, verifies the installed signature, and starts the app. Install each ToolHub-enabled child app under `/Applications` using the app names above.

### Stable signing

The build reads a 40-character certificate SHA-1 fingerprint from
`MAC_TOOLS_SIGN_IDENTITY` first, then from the ToolHub preference
`SigningIdentitySHA1` (domain `com.personal.toolhub`). Keep private keys in
Keychain. No account names or fingerprints are required in source control.

Without a pin, the script reuses the installed Apple certificate or, for a
first install or previously ad hoc build, requires a unique Apple Development
or Developer ID Application identity. An explicitly pinned local self-signed
identity is accepted only after checking its certificate. This does not change
system trust or guarantee Gatekeeper acceptance.

If the signing identity is missing or revoked, the build stops before replacing
the installed app. For temporary testing only, `MAC_TOOLS_ADHOC=1` permits ad hoc
signing when there is no pin and no existing certificate signature. Changing
signers or rebuilding with ad hoc signing may require new privacy approvals.

Run `bash Tests/signing.sh` to exercise the selection rules with simulated
certificates and tools. These tests do not sign apps or modify the keychain.

## Permissions

The QuickSnip, SwiftMos, SwiftLogi and SwiftGlint cards show missing permissions
reported by each running app. Click **授权** on a card to request one permission,
or **依次申请** to request missing permissions in sequence.
Each app sends its own native request. ToolHub waits for approval before moving
on, even if the app briefly disappears while restarting. Use **跳过** to defer
the current item or **停止** to cancel the remaining requests. Each request
times out after two minutes without automatically retrying.

A normal login never starts a batch. For explicit setup after installing the
tools, launch a closed ToolHub with `open /Applications/ToolHub.app --args --request-permissions`.
The batch never resets a macOS privacy decision. If access is still missing after
three seconds, a small nonactivating panel provides a link to the relevant
privacy settings and a draggable application icon. SwiftLogi supplies its own
input monitoring panel. After approval, the guide closes automatically.

## Preferences

- **合并子工具图标** is on by default. Turn it off to show the standalone icons while ToolHub runs. Quitting ToolHub or force-quitting its process also restores the icons.

## Launch at login

Click **开机自启** at the bottom of the ToolHub panel. The counter includes selected items awaiting macOS approval. This page manages ten login items: ToolHub, the five tools listed above, standalone SwiftDown, SwiftSync, SwiftTick and SwiftHUD. SwiftDown retains the identifier `com.personal.swiftdown` and launches with `/usr/bin/open -g -a /Applications/SwiftDown.app --args --background`.

ToolHub uses `/Applications/SwiftHUD.app` for the HUD icon and login item. On Macs still running the previous version, it also recognizes `/Applications/Agent HUD Personal.app`. Both versions use the login item identifier `local.personal.agentquota`.

- Use the switch beside each app or click **全部开启** or **全部关闭** to update all available items, including ToolHub. These settings take effect at the next login. They leave currently running apps and downloads alone.
- **待批准** means macOS needs your approval under System Settings → General → Login Items. Click the refresh icon after approving. Missing apps, custom login jobs and unsupported QuickSnip versions are excluded from bulk changes.
- The right-click menu’s **ToolHub 开机自启** switch controls ToolHub alone. **启动全部** on the main panel starts the five supported panel tools immediately.

## Status updates

The five merged tools communicate with distributed notifications under `com.personal.toolhub`. The current merge mode and hub PID are written atomically to `~/Library/Application Support/ToolHub/hub_mode.json`.
