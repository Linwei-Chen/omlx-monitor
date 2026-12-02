import SwiftUI

struct ConnectionSettings: View {
    let client: ActivityClient
    let onChange: @MainActor () -> Void
    @State private var port = "8000"
    @State private var key = ""
    @State private var mode = "读取中…"
    @State private var message = ""
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(mode).font(.headline)
            Text("SSH 转发时，填写这台 Mac 上的监听端口和远端 oMLX 的管理密钥。").font(.callout)
            HStack {
                Text("本机端口")
                TextField("8000", text: $port).frame(width: 85)
            }
            SecureField("输入新的管理密钥", text: $key).disabled(busy)
            Text("验证通过后，密钥保存到本机钥匙串。").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("验证并保存") { save() }.disabled(busy || key.isEmpty)
                Button("清除独立密钥，使用本机配置") { useLocal() }.disabled(busy)
            }
            Text(message).font(.callout).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(18).frame(width: 420, height: 245, alignment: .topLeading)
        .onDisappear { key = "" }
        .task {
            do {
                if let current = try await client.independentPort() {
                    port = String(current)
                    mode = "独立密钥 · 127.0.0.1:\(current)"
                } else { mode = "跟随本机 oMLX 配置" }
            } catch { mode = "无法读取认证设置"; message = error.localizedDescription }
        }
    }

    private func save() {
        guard let number = Int(port), (1...65535).contains(number) else {
            message = MonitorError.badPort.localizedDescription
            return
        }
        let entered = key
        key = ""
        busy = true
        message = "正在验证活动接口…"
        Task { @MainActor in
            defer { busy = false }
            do {
                try await client.validateAndSave(port: number, key: entered)
                mode = "独立密钥 · 127.0.0.1:\(number)"
                message = "已验证，已保存到钥匙串。"
                onChange()
            } catch { message = error.localizedDescription }
        }
    }

    private func useLocal() {
        busy = true
        key = ""
        Task { @MainActor in
            defer { busy = false }
            do {
                try await client.useLocalSettings()
                mode = "跟随本机 oMLX 配置"
                message = "已清除监控器的独立密钥。"
                onChange()
            } catch { message = error.localizedDescription }
        }
    }
}
