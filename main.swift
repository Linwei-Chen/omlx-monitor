import AppKit
import SwiftUI
import Combine

func fullRate(_ rate: Double?) -> String {
    guard let rate else { return "—" }
    return String(format: "%.1f", rate)
}

@MainActor
final class MenuController: NSObject, NSApplicationDelegate {
    private let client = ActivityClient()
    private var meter = Meter()
    private var problem: String? = "正在连接 oMLX"
    private var task: Task<Void, Never>?
    private var status: NSStatusItem!
    private let menu = NSMenu()
    private let stateLine = NSMenuItem()
    private let prefillLine = NSMenuItem()
    private let decodeLine = NSMenuItem()
    private let display = DisplayModel()
    private var readoutChanges: AnyCancellable?
    private var settingsWindow: NSWindow?
    private var connectionWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: display.appearance.width)
        // 沿用旧的位置标识，让升级后的菜单栏图标保留原来的排列位置。
        status.autosaveName = "OMLXSpeedMeter"
        status.button?.imagePosition = .imageOnly
        status.button?.setAccessibilityLabel("oMLX Monitor")
        menu.addItem(withTitle: "oMLX 合计速度  ·  tok/s", action: nil, keyEquivalent: "")
        menu.addItem(stateLine)
        menu.addItem(.separator())
        menu.addItem(prefillLine)
        menu.addItem(decodeLine)
        menu.addItem(.separator())
        menu.addItem(withTitle: "菜单栏显示设置…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "连接与管理密钥…", action: #selector(showConnection), keyEquivalent: "").target = self
        menu.addItem(withTitle: "清除本次平均", action: #selector(clearAverage), keyEquivalent: "").target = self
        menu.addItem(withTitle: "退出 oMLX Monitor", action: #selector(quit), keyEquivalent: "q").target = self
        status.menu = menu
        readoutChanges = display.$appearance.combineLatest(display.$readings)
            .map { StatusReadout($0, $1) }
            .removeDuplicates()
            .sink { [weak self] in self?.drawReadout($0) }
        beginPolling()
    }

    private func beginPolling() {
        task?.cancel()
        problem = "正在连接 oMLX"
        meter = Meter()
        render()
        task = Task {
            while !Task.isCancelled {
                do {
                    let activity = try await client.fetch()
                    guard !Task.isCancelled else { return }
                    meter.ingest(activity, at: ProcessInfo.processInfo.systemUptime)
                    problem = nil
                } catch {
                    guard !Task.isCancelled else { return }
                    meter.interrupt()
                    problem = error is URLError ? "连接不到 oMLX，正在重试" : error.localizedDescription
                }
                render()
                try? await Task.sleep(nanoseconds: problem == nil ? 1_000_000_000 : 3_000_000_000)
            }
        }
    }

    private func render() {
        let p = meter.prefill, d = meter.decode, c = meter.counts
        stateLine.title = problem ?? "\(c.models) 个模型 · \(c.prefill) 路读入 · \(c.decode) 路出字 · \(c.queued) 路等待"
        prefillLine.title = "Prefill     实时 \(fullRate(p.live))     平均 \(fullRate(p.average))"
        decodeLine.title  = "Decode  实时 \(fullRate(d.live))     平均 \(fullRate(d.average))"
        prefillLine.toolTip = "本次监控内，在 Prefill 活跃期间按时间加权的合计速度"
        decodeLine.toolTip = "本次监控内，在 Decode 活跃期间按时间加权的合计速度"
        let tooltip = [stateLine.title, prefillLine.title, decodeLine.title, "单位 tok/s"].joined(separator: "\n")
        status.button?.toolTip = tooltip
        let readings = Readings(prefill: PhaseReading(live: p.live, average: p.average),
                                decode: PhaseReading(live: d.live, average: d.average), online: problem == nil)
        if display.readings != readings { display.readings = readings }
    }

    private func drawReadout(_ readout: StatusReadout) {
        guard let button = status.button else { return }
        let size = NSSize(width: readout.appearance.width, height: NSStatusBar.system.thickness)
        if status.length != size.width { status.length = size.width }
        let renderer = ImageRenderer(content: readout.frame(width: size.width, height: size.height))
        renderer.scale = 2
        if let image = renderer.nsImage {
            image.size = size
            image.isTemplate = true
            button.image = image
        }
        button.setAccessibilityValue(readout.accessibilityValue)
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "oMLX Monitor · 菜单栏显示设置"
            window.contentViewController = NSHostingController(rootView: DisplaySettings(model: display))
            window.setContentSize(NSSize(width: 385, height: 375))
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    @objc private func showConnection() {
        if let window = connectionWindow, window.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "oMLX Monitor · 连接与管理密钥"
        window.contentViewController = NSHostingController(rootView: ConnectionSettings(client: client) { [weak self] in
            self?.beginPolling()
        })
        window.setContentSize(NSSize(width: 420, height: 245))
        window.isReleasedWhenClosed = false
        window.center()
        connectionWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func clearAverage() {
        meter = Meter()
        render()
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { task?.cancel() }
}

if CommandLine.arguments.dropFirst().first == "--set-monitor-key-stdin" {
    guard CommandLine.arguments.count == 3, let port = Int(CommandLine.arguments[2]), isatty(STDIN_FILENO) == 0 else {
        print("请使用标准输入管道传入管理密钥，并指定本机端口")
        exit(2)
    }
    Task {
        do {
            let data = FileHandle.standardInput.readDataToEndOfFile()
            guard let key = String(data: data, encoding: .utf8) else { throw MonitorError.invalidKey }
            try await ActivityClient().validateAndSave(port: port, key: key)
            print("活动接口已验证，独立密钥已存入本机钥匙串")
            exit(0)
        } catch { print(error.localizedDescription); exit(1) }
    }
    dispatchMain()
} else if CommandLine.arguments.contains("--check") {
    Task {
        let client = ActivityClient()
        var meter = Meter()
        do {
            for i in 0..<4 {
                let data = try await client.fetch()
                meter.ingest(data, at: ProcessInfo.processInfo.systemUptime)
                print("模型 \(meter.counts.models) · P \(meter.counts.prefill) 路 \(fullRate(meter.prefill.live)) / 均 \(fullRate(meter.prefill.average)) · D \(meter.counts.decode) 路 \(fullRate(meter.decode.live)) / 均 \(fullRate(meter.decode.average))")
                if i < 3 { try await Task.sleep(nanoseconds: 1_000_000_000) }
            }
            exit(0)
        } catch { print(error.localizedDescription); exit(1) }
    }
    dispatchMain()
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let controller = MenuController()
        app.setActivationPolicy(.accessory)
        app.delegate = controller
        app.run()
        withExtendedLifetime(controller) {}
    }
}
