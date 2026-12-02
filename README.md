# DeepSeek MenuBar

macOS 菜单栏应用，管理本机 `dsh web` 服务，自动带 token 打开页面。

## 安装

**方式一：下载编译好的版本（推荐）**

1. 前往 [Releases](https://github.com/handy-git/deepseek-menubar/releases) 下载最新的 `DeepSeek-MenuBar-x.x.x.zip`
2. 解压，把 `DeepSeek MenuBar.app` 拖入 `/Applications`
3. 在终端执行一次（移除 macOS 对网络下载文件的隔离标记）：
   ```bash
   xattr -dr com.apple.quarantine "/Applications/DeepSeek MenuBar.app"
   ```
4. 双击打开，菜单栏出现鲸鱼图标

**方式二：本地编译**

```bash
git clone https://github.com/handy-git/deepseek-menubar
cd deepseek-menubar
./build.sh
```

**环境要求**：macOS 13+、Xcode Command Line Tools、`dsh` 已安装、端口 `3080`

## 菜单

```
dsh web 运行中
dsh 1.2.3
──────────────
打开页面（Chrome）
打开页面（Edge）
──────────────
重启 dsh web
停止 dsh web
──────────────
✓ 开机自启本应用
✓ 开机自启 dsh web
──────────────
退出
```

- 图标蓝色 = 运行中，灰色 = 已停止
- 执行动作时图标转圈，完成后立即刷新

## 落盘文件

| 路径 | 作用 |
| --- | --- |
| `/Applications/DeepSeek MenuBar.app` | 应用本体 |
| `~/Library/LaunchAgents/cn.handyplus.deepseek-menubar.plist` | 本应用登录自启 |
| `~/Library/LaunchAgents/cn.handyplus.dsh-web.plist` | dsh web 服务自启 |
| `~/.dsh/logs/dsh-web.stdout.log` | 服务日志，token 地址从这里读 |

## 卸载

```bash
./uninstall.sh
```

## 常见问题

**401 鉴权失败**：点「重启 dsh web」刷新 token，再重新打开页面。

**首次打开提示无法验证开发者**：系统设置 → 隐私与安全性 → 仍要打开。

## 许可

MIT
