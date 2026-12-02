import AppKit
import Foundation

// MARK: - 常量

/// dsh web 服务自启动项（沿用原 Label，避免新旧两个任务同时跑）
let kServiceLabel = "cn.handyplus.dsh-web"
/// DeepSeek MenuBar 自身开机自启项
let kAppLabel = "cn.handyplus.deepseek-menubar"
let kPort = 3080
let kBaseURL = "http://127.0.0.1:\(kPort)"
/// 服务日志：沿用既有路径，token 地址写在 stdout 日志里
let kLogDir = (NSHomeDirectory() as NSString).appendingPathComponent(".dsh/logs")

// MARK: - 基础工具

func launchAgentPath(_ label: String) -> String {
    (NSHomeDirectory() as NSString).appendingPathComponent("Library/LaunchAgents/\(label).plist")
}

func selfExecutable() -> String {
    Bundle.main.executablePath ?? CommandLine.arguments[0]
}

/// 同步执行命令，返回退出码与合并输出
@discardableResult
func run(_ path: String, _ arguments: [String]) -> (code: Int32, out: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do {
        try process.run()
    } catch {
        return (-1, "")
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
}

/// 解析 dsh：优先 PATH，其次 nvm 各版本取最高
func resolveDsh() -> String? {
    let which = run("/bin/sh", ["-c", "command -v dsh"])
    let fromPath = which.out.trimmingCharacters(in: .whitespacesAndNewlines)
    if which.code == 0, !fromPath.isEmpty,
       FileManager.default.isExecutableFile(atPath: fromPath) {
        return fromPath
    }
    let nvmRoot = (NSHomeDirectory() as NSString).appendingPathComponent(".nvm/versions/node")
    let versions = (try? FileManager.default.contentsOfDirectory(atPath: nvmRoot)) ?? []
    for version in versions.sorted(by: { $0.compare($1, options: .numeric) == .orderedAscending }).reversed() {
        let path = "\(nvmRoot)/\(version)/bin/dsh"
        if FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
    }
    return nil
}

func listeningPID() -> Int32? {
    let result = run("/usr/sbin/lsof", ["-tiTCP:\(kPort)", "-sTCP:LISTEN"])
    guard result.code == 0 else { return nil }
    let first = result.out.split(separator: "\n").first.map(String.init) ?? ""
    return Int32(first.trimmingCharacters(in: .whitespaces))
}

/// 是否已有 dsh web 进程（含尚未开始监听端口的启动阶段）
func hasServiceProcess() -> Bool {
    let result = run("/bin/ps", ["-Ao", "command="])
    return result.out.split(separator: "\n").contains { line in
        let text = String(line)
        guard text.contains("dsh web") else { return false }
        return !(text.contains("DeepSeekMenuBar") || text.contains("DeepSeek MenuBar"))
    }
}

func agentLoaded(_ label: String) -> Bool {
    run("/bin/launchctl", ["print", "gui/\(getuid())/\(label)"]).code == 0
}

/// 注入 nvm node 目录到 PATH，让 dsh（Node.js 脚本）可以找到 node
func injectNodePath(_ dsh: String) {
    let nodeDir = (dsh as NSString).deletingLastPathComponent
    let current = getenv("PATH").map { String(cString: $0) } ?? ""
    if !current.hasPrefix(nodeDir) {
        setenv("PATH", nodeDir + ":" + current, 1)
    }
}

func dshVersion() -> String? {
    guard let dsh = resolveDsh() else { return nil }
    injectNodePath(dsh)
    let result = run(dsh, ["--version"])
    guard result.code == 0 else { return nil }
    return result.out.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// 日志中最后一条带 token 的访问地址
func tokenURL() -> String {
    let path = kLogDir + "/dsh-web.stdout.log"
    guard let text = try? String(contentsOfFile: path, encoding: .utf8),
          let regex = try? NSRegularExpression(pattern: "http://127\\.0\\.0\\.1:\(kPort)/\\?token=\\S+") else {
        return kBaseURL + "/"
    }
    let range = NSRange(text.startIndex..<text.endIndex, in: text)
    guard let last = regex.matches(in: text, options: [], range: range).last,
          let matchRange = Range(last.range, in: text) else {
        return kBaseURL + "/"
    }
    return String(text[matchRange])
}

// MARK: - plist 读写

func writePlist(_ path: String, _ dictionary: [String: Any]) -> Bool {
    guard PropertyListSerialization.propertyList(dictionary, isValidFor: .xml),
          let data = try? PropertyListSerialization.data(fromPropertyList: dictionary, format: .xml, options: 0) else {
        return false
    }
    let directory = (path as NSString).deletingLastPathComponent
    try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
    return (try? data.write(to: URL(fileURLWithPath: path))) != nil
}

func readPlist(_ path: String) -> [String: Any]? {
    guard let data = FileManager.default.contents(atPath: path),
          let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
        return nil
    }
    return plist as? [String: Any]
}

// MARK: - 两个自启动开关

/// dsh web 服务 plist：ProgramArguments 指向本 app 的 --service 模式
func writeServicePlist(runAtLoad: Bool) {
    let dictionary: [String: Any] = [
        "Label": kServiceLabel,
        "ProgramArguments": [selfExecutable(), "--service"],
        "RunAtLoad": runAtLoad,
        "KeepAlive": ["SuccessfulExit": false],
        "WorkingDirectory": NSHomeDirectory(),
        "StandardOutPath": kLogDir + "/dsh-web.stdout.log",
        "StandardErrorPath": kLogDir + "/dsh-web.stderr.log"
    ]
    _ = writePlist(launchAgentPath(kServiceLabel), dictionary)
}

func serviceAutoStartEnabled() -> Bool {
    guard let dictionary = readPlist(launchAgentPath(kServiceLabel)),
          let program = dictionary["ProgramArguments"] as? [String],
          program.first == selfExecutable() else {
        return false
    }
    return dictionary["RunAtLoad"] as? Bool ?? false
}

func appAutoStartEnabled() -> Bool {
    guard let dictionary = readPlist(launchAgentPath(kAppLabel)) else { return false }
    return (dictionary["ProgramArguments"] as? [String])?.first == selfExecutable()
}

func enableAppAutoStart() {
    let dictionary: [String: Any] = [
        "Label": kAppLabel,
        "ProgramArguments": [selfExecutable()],
        "RunAtLoad": true,
        "KeepAlive": false
    ]
    _ = writePlist(launchAgentPath(kAppLabel), dictionary)
    _ = run("/bin/launchctl", ["enable", "gui/\(getuid())/\(kAppLabel)"])
}

func disableAppAutoStart() {
    try? FileManager.default.removeItem(atPath: launchAgentPath(kAppLabel))
    _ = run("/bin/launchctl", ["disable", "gui/\(getuid())/\(kAppLabel)"])
}

// MARK: - 服务启停

func waitPortFree(timeout: Double) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if listeningPID() == nil { return true }
        Thread.sleep(forTimeInterval: 0.05)
    }
    return listeningPID() == nil
}

/// 等端口开始监听，最多等 timeout 秒
func waitPortListening(timeout: Double) {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if listeningPID() != nil { return }
        Thread.sleep(forTimeInterval: 0.1)
    }
}

/// 只清理确认属于 dsh web 的残留监听进程
func killResidue() {
    guard let pid = listeningPID() else { return }
    guard run("/bin/ps", ["-p", "\(pid)", "-o", "command="]).out.contains("dsh web") else { return }
    kill(pid, SIGTERM)
    let deadline = Date().addingTimeInterval(3)
    while Date() < deadline {
        if kill(pid, 0) != 0 { return }
        Thread.sleep(forTimeInterval: 0.05)
    }
    kill(pid, SIGKILL)
}

func bootstrapService() {
    let path = launchAgentPath(kServiceLabel)
    for _ in 0..<5 {
        if run("/bin/launchctl", ["bootstrap", "gui/\(getuid())", path]).code == 0 { return }
        Thread.sleep(forTimeInterval: 0.2)
    }
}

func startService() {
    try? FileManager.default.createDirectory(atPath: kLogDir, withIntermediateDirectories: true)
    _ = run("/bin/launchctl", ["enable", "gui/\(getuid())/\(kServiceLabel)"])
    if readPlist(launchAgentPath(kServiceLabel)) == nil {
        writeServicePlist(runAtLoad: false)
    }
    if !agentLoaded(kServiceLabel) {
        killResidue()
        _ = waitPortFree(timeout: 3)
        bootstrapService()
    } else if !hasServiceProcess() {
        _ = run("/bin/launchctl", ["kickstart", "gui/\(getuid())/\(kServiceLabel)"])
    }
    waitPortListening(timeout: 10)
}

func stopService() {
    _ = run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(kServiceLabel)"])
    _ = waitPortFree(timeout: 5)
    killResidue()
}

func restartService() {
    _ = run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(kServiceLabel)"])
    _ = waitPortFree(timeout: 5)
    killResidue()
    bootstrapService()
    waitPortListening(timeout: 10)
}

// MARK: - 菜单栏

final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var busyAction: String?
    /// 缓存 dsh 版本号，启动时后台取一次，服务启停后刷新，避免每次开菜单同步调用
    private var cachedDshVersion: String?

    override init() {
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        // 先显示离线图，再后台检测实际状态后更新
        refreshIcon(running: false)
        DispatchQueue.global(qos: .userInitiated).async {
            let running = self.isRunning()
            let version = dshVersion()
            DispatchQueue.main.async {
                self.cachedDshVersion = version
                self.refreshIcon(running: running)
            }
        }
    }

    private func isRunning() -> Bool {
        listeningPID() != nil || (agentLoaded(kServiceLabel) && hasServiceProcess())
    }

    private func refreshIcon(running: Bool) {
        let name = running ? "menu-on" : "menu-off"
        guard let path = Bundle.main.path(forResource: name, ofType: "png"),
              let image = NSImage(contentsOfFile: path) else { return }
        image.size = NSSize(width: 21, height: 17)
        // 不设 isTemplate：保留原色，蓝色与灰色在菜单栏可区分
        statusItem.button?.image = image
    }

    func menuWillOpen(_ menu: NSMenu) {
        rebuild()
    }

    private func rebuild() {
        menu.removeAllItems()
        let running = isRunning()
        let busy = busyAction != nil

        let statusTitle = busyAction.map { "⟳ \($0)…" } ?? (running ? "dsh web 运行中" : "dsh web 已停止")
        let statusRow = NSMenuItem(title: statusTitle, action: #selector(openDefault), keyEquivalent: "")
        statusRow.target = self
        statusRow.isEnabled = false
        menu.addItem(statusRow)

        if let version = cachedDshVersion {
            menu.addItem(secondaryRow("dsh \(version)"))
        }
        menu.addItem(.separator())

        addAction("打开页面（Chrome）", #selector(openChrome), enabled: running && !busy)
        addAction("打开页面（Edge）", #selector(openEdge), enabled: running && !busy)
        menu.addItem(.separator())

        if running {
            addAction("重启 dsh web", #selector(restart), enabled: !busy)
            addAction("停止 dsh web", #selector(stop), enabled: !busy)
        } else {
            addAction("启动 dsh web", #selector(start), enabled: !busy)
        }
        menu.addItem(.separator())

        addToggle("开机自启本应用", #selector(toggleAppAutoStart), on: appAutoStartEnabled())
        addToggle("开机自启 dsh web", #selector(toggleServiceAutoStart), on: serviceAutoStartEnabled())
        menu.addItem(.separator())
        addAction("退出", #selector(quit), enabled: true)
    }

    private func secondaryRow(_ title: String) -> NSMenuItem {
        let row = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        row.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.secondaryLabelColor
        ])
        row.isEnabled = false
        return row
    }

    private func addAction(_ title: String, _ selector: Selector, enabled: Bool) {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        item.isEnabled = enabled
        menu.addItem(item)
    }

    private func addToggle(_ title: String, _ selector: Selector, on: Bool) {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        menu.addItem(item)
    }

    // MARK: 动作

    private func perform(_ name: String, _ body: @escaping () -> Void) {
        guard busyAction == nil else { return }
        busyAction = name
        statusItem.button?.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath",
                                           accessibilityDescription: name)
        DispatchQueue.global(qos: .userInitiated).async {
            body()
            // 服务启停后刷新版本号缓存
            let version = dshVersion()
            DispatchQueue.main.async {
                self.cachedDshVersion = version
                self.busyAction = nil
                self.refreshIcon(running: self.isRunning())
                self.rebuild()
            }
        }
    }

    private func openPage(bundleID: String?) {
        guard let url = URL(string: tokenURL()) else { return }
        guard let bundleID = bundleID,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            NSWorkspace.shared.open(url)
            return
        }
        NSWorkspace.shared.open([url], withApplicationAt: appURL,
                                configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
    }

    @objc private func openDefault() { openPage(bundleID: nil) }
    @objc private func openChrome() { openPage(bundleID: "com.google.Chrome") }
    @objc private func openEdge() { openPage(bundleID: "com.microsoft.edgemac") }

    @objc private func start() { perform("启动") { startService() } }
    @objc private func stop() { perform("停止") { stopService() } }
    @objc private func restart() { perform("重启") { restartService() } }

    @objc private func toggleAppAutoStart() {
        if appAutoStartEnabled() {
            disableAppAutoStart()
        } else {
            enableAppAutoStart()
        }
        rebuild()
    }

    @objc private func toggleServiceAutoStart() {
        writeServicePlist(runAtLoad: !serviceAutoStartEnabled())
        rebuild()
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - 服务模式：被 launchd 调起，最终 exec dsh web

func runServiceMode() -> Never {
    // 端口已被占用说明实例在跑，正常退出避免 KeepAlive 反复拉起
    if listeningPID() != nil { exit(0) }
    guard let dsh = resolveDsh() else {
        FileHandle.standardError.write(Data("dsh 未找到，请先安装 @deepseek-ai/dsh\n".utf8))
        exit(1)
    }
    let nodeDir = (dsh as NSString).deletingLastPathComponent
    setenv("PATH", nodeDir + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin", 1)
    var arguments: [UnsafeMutablePointer<CChar>?] = [strdup(dsh), strdup("web"), nil]
    execv(dsh, &arguments)
    FileHandle.standardError.write(Data("无法启动 dsh web: \(dsh)\n".utf8))
    exit(1)
}

// MARK: - 入口

if CommandLine.arguments.contains("--service") {
    runServiceMode()
}

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let controller = MenuBarController()
withExtendedLifetime(controller) {
    application.run()
}
