# DeepSeek MenuBar

macOS 菜单栏小工具，用一下鼠标就能启动、重启、停止本机的 `dsh web` 服务，并直接打开带 token 的页面。

面向 [DeepSeek Harness](https://github.com/deepseek-ai/dsh)（`@deepseek-ai/dsh`）用户：`dsh web` 每次启动都会重新生成访问 token，手动翻日志找地址很麻烦，这个应用把这件事收进菜单栏。

## 功能

- **状态可视化**：菜单栏图标常驻，运行中是实心鲸鱼，停止时半透明
- **一键启停**：启动 / 重启 / 停止 `dsh web`，执行中图标转圈，完成后立即刷新，不轮询、不等待刷新周期
- **自动带 token 打开**：从服务日志中取最新一条带 `token` 的地址，用默认浏览器或指定浏览器打开
- **两个开机自启开关**：`dsh web` 服务自启、本应用自启，都直接在菜单里勾选
- **完全自包含**：不需要额外的 shell 脚本、不需要 SwiftBar，图标与逻辑全在 `.app` 内

菜单结构：

```
dsh web 运行中          ← 点击直接用默认浏览器打开页面
dsh 1.2.3              ← 当前 dsh 版本
──────────────────
打开页面
打开页面（Chrome）
打开页面（Edge）
──────────────────
重启 dsh web
停止 dsh web            ← 服务停止时这里显示「启动 dsh web」
──────────────────
✓ 开机自启本应用
✓ 开机自启 dsh web
──────────────────
退出
```

## 环境要求

- macOS 13 或更高（在 macOS 27 上验证）
- 已安装 Xcode Command Line Tools：`xcode-select --install`
- 已安装并可使用 `dsh` 命令（`dsh --version` 能输出内容）
- 默认端口 `3080`

## 安装

```bash
git clone <本仓库地址> deepseek-menubar
cd deepseek-menubar
./build.sh
```

`build.sh` 会依次完成：

1. `swiftc -O` 编译到临时目录
2. 组装 bundle、拷入 `Info.plist` 与图标资源
3. 校验 plist、ad-hoc 签名（`codesign --sign -`）
4. 替换 `/Applications/DeepSeek MenuBar.app`（旧版本会先卸载）
5. 写入 `~/Library/LaunchAgents/cn.handyplus.deepseek-menubar.plist` 并 `bootstrap`，实现登录自启

安装完成后菜单栏出现鲸鱼图标即可使用。

## 它在你机器上做了什么

| 路径 | 作用 |
| --- | --- |
| `/Applications/DeepSeek MenuBar.app` | 应用本体，含图标与两个菜单栏图标资源 |
| `~/Library/LaunchAgents/cn.handyplus.deepseek-menubar.plist` | 本应用登录自启 |
| `~/Library/LaunchAgents/cn.handyplus.dsh-web.plist` | `dsh web` 服务自启，`ProgramArguments` 指向 `DeepSeekMenuBar --service` |
| `~/.dsh/logs/dsh-web.stdout.log` | 服务标准输出，token 地址从这里读取 |
| `~/.dsh/logs/dsh-web.stderr.log` | 服务错误输出 |

两个开关都是**直接改写上表里的 plist**，所以勾选状态与服务真实配置永远一致，不存在「菜单显示已开、实际没生效」的中间态。

## 工作原理

`dsh web` 由一个 LaunchAgent 托管，但 `ProgramArguments` 不是 `dsh`，而是本应用的 `--service` 模式：

```
launchd → DeepSeekMenuBar --service → execv(dsh, ["web"])
```

`--service` 分支只做三件事：

1. 端口已被占用则 `exit 0`（避免 KeepAlive 反复拉起形成循环）
2. 解析 `dsh` 路径（先 `command -v dsh`，再扫 `~/.nvm/versions/node/*/bin/dsh` 取最高版本）
3. 注入 `PATH` 后 `execv` 交给 `dsh web`，进程原地替换，不留中间进程

这样服务由 launchd 托管，而启动逻辑、路径解析都沉淀在应用里，用户机器上不需要任何外部脚本。

## 卸载

```bash
./uninstall.sh
```

会停止服务、移除两个 LaunchAgent 和 `/Applications/DeepSeek MenuBar.app`。日志目录 `~/.dsh/logs` 保留，不删用户数据。

## 常见问题

**菜单里服务状态一直是「已停止」**
先确认 `dsh --version` 能正常输出。若 dsh 装在非标准位置，应用会扫 `~/.nvm/versions/node/*`，不在这些路径下需要自行调整 `Sources/main.swift` 的 `resolveDsh()`。

**点「打开页面」提示鉴权失败 / 401**
`dsh web` 的 token 有时效（默认 cookie 30 天），应用取的是日志里最新一条带 token 的地址。若日志里的地址已过期，点一次「重启 dsh web」即可刷新。

**重启后页面断连**
重启会终止当前服务的进程，正在浏览的页面需要重新打开。这是重启的预期行为。

**首次打开提示「无法验证开发者」**
本项目为 ad-hoc 签名、无 Apple 公证。可在「系统设置 → 隐私与安全性」中放行，或自行修改后重新 `./build.sh`。

## 自定义

- **改端口**：`Sources/main.swift` 顶部的 `kPort`
- **改图标**：替换 `Resources/AppIcon.icns`、`Resources/menu-on.png`、`Resources/menu-off.png`，重新 `./build.sh`
- **重新生成 app 图标**：`swift generate-icon.swift <鲸鱼.svg> <输出.png>`，再用 `sips` + `iconutil` 生成 icns

## 目录结构

```
.
├── Sources/main.swift     # 全部逻辑：菜单栏、服务启停、plist 读写
├── Resources/
│   ├── AppIcon.icns       # 应用图标
│   ├── menu-on.png        # 菜单栏图标（运行中）
│   └── menu-off.png       # 菜单栏图标（已停止）
├── generate-icon.swift    # 应用图标生成脚本
├── Info.plist             # bundle 元信息
├── build.sh               # 构建 + 安装 + 注册自启
└── uninstall.sh           # 卸载
```

## 许可

MIT
