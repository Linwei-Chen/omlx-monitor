// 菜单栏模板、尺寸与排版改编自 Inferd Control 1.1.22（Apache-2.0）。
import SwiftUI

enum SpeedPhase: String, Hashable {
    case prefill = "Prefill", decode = "Decode"
}
enum MenuStyle: String, CaseIterable, Codable {
    case numbers, compact, detailed, singleLine, prefillOnly, decodeOnly, icon, liveAndAverage

    var title: String {
        switch self {
        case .numbers: "纯数字双行"
        case .compact: "P / D 双行"
        case .detailed: "详细双行"
        case .singleLine: "P / D 单行"
        case .prefillOnly: "仅 Prefill"
        case .decodeOnly: "仅 Decode"
        case .icon: "仅图标"
        case .liveAndAverage: "实时 / 平均双列"
        }
    }
    var phases: [SpeedPhase] {
        switch self {
        case .prefillOnly: [.prefill]
        case .decodeOnly: [.decode]
        case .icon: []
        default: [.prefill, .decode]
        }
    }
}

struct MenuAppearance: Codable, Equatable {
    static let storageKey = "omlx.menuAppearance.v1"
    static let inset: CGFloat = 2
    static let spacing: CGFloat = 2
    static let unitsWidth: CGFloat = 22
    var style = MenuStyle.numbers
    var decodeFirst = false
    var showUnits = false
    var showMode = false
    var decimal = false
    var showAverage = true

    static func inferdStyle(_ defaults: UserDefaults = .standard) -> Self? {
        let domain = defaults.persistentDomain(forName: "local.inferd.control")
        guard let data = domain?["inferd.menuAppearance.v1"] as? Data else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    static func load(_ defaults: UserDefaults = .standard, initial: () -> Self?) -> Self {
        if let data = defaults.data(forKey: storageKey), let saved = try? JSONDecoder().decode(Self.self, from: data) {
            return saved
        }
        var appearance = initial() ?? Self()
        if defaults.bool(forKey: "ShowBothColumns") { appearance.select(.liveAndAverage) }
        appearance.save(defaults)
        return appearance
    }

    func save(_ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.storageKey) }
    }

    mutating func select(_ newStyle: MenuStyle) {
        guard style != newStyle else { return }
        style = newStyle
        showUnits = style == .detailed
        showMode = style == .detailed
        decimal = style == .detailed
    }
    var phases: [SpeedPhase] { decodeFirst ? Array(style.phases.reversed()) : style.phases }
    var phaseWidth: CGFloat {
        switch style {
        case .numbers: 0
        case .detailed: 37
        default: 9
        }
    }
    var speedWidth: CGFloat { decimal ? 33 : 26 }
    var modeWidth: CGFloat { showMode ? (style == .detailed ? 20 : 9) : 0 }
    var width: CGFloat {
        guard style != .icon else { return 26 }
        var columns = [phaseWidth, speedWidth, modeWidth]
        if style == .liveAndAverage { columns += [speedWidth, modeWidth] }
        if showUnits { columns.append(Self.unitsWidth) }
        let visible = columns.filter { $0 > 0 }
        let row = visible.reduce(0, +) + CGFloat(visible.count - 1) * Self.spacing
        return (style == .singleLine ? row * 2 + Self.spacing : row) + Self.inset * 2
    }
    func speedText(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return "—" }
        return value.formatted(.number.grouping(.never).precision(.fractionLength(decimal ? 1 : 0)))
    }
    func modeText(_ mode: String) -> String {
        if style == .detailed { return mode }
        return mode == "平均" ? "均" : String(mode.prefix(1))
    }
}

struct PhaseReading: Equatable {
    var live: Double?
    var average: Double?
}
struct Readings: Equatable {
    var prefill = PhaseReading()
    var decode = PhaseReading()
    var online = false

    func values(for phase: SpeedPhase, in appearance: MenuAppearance) -> [(Double?, String)] {
        let row = phase == .prefill ? prefill : decode
        let live = online ? row.live : nil
        if appearance.style == .liveAndAverage { return [(live, "实时"), (row.average, "平均")] }
        if let live { return [(live, "实时")] }
        if online && appearance.showAverage, let avg = row.average { return [(avg, "平均")] }
        return [(nil, "")]
    }
}

struct StatusReadout: View, Equatable {
    struct Cell: Equatable {
        let text: String
        let mode: String
    }
    struct Line: Equatable {
        let phase: SpeedPhase
        let cells: [Cell]
    }
    let appearance: MenuAppearance
    let lines: [Line]

    init(_ a: MenuAppearance, _ readings: Readings) {
        appearance = a
        lines = a.phases.map { phase in
            Line(phase: phase, cells: readings.values(for: phase, in: a).map {
                Cell(text: a.speedText($0.0), mode: $0.1)
            })
        }
    }
    var accessibilityValue: String {
        ([appearance.style.title] + lines.map { line in
            line.phase.rawValue + " " + line.cells.map { ($0.mode + " " + $0.text).trimmingCharacters(in: .whitespaces) }.joined(separator: " / ")
        }).joined(separator: "，")
    }
    private func badge(_ cell: Cell) -> some View {
        Text(appearance.modeText(cell.mode)).foregroundStyle(.secondary)
            .frame(width: appearance.modeWidth, alignment: .trailing)
    }
    private func line(_ row: Line) -> some View {
        HStack(spacing: MenuAppearance.spacing) {
            if appearance.style != .numbers {
                Text(appearance.style == .detailed ? row.phase.rawValue : String(row.phase.rawValue.prefix(1)))
                    .frame(width: appearance.phaseWidth, alignment: .leading)
            }
            ForEach(row.cells.indices, id: \.self) { index in
                Text(row.cells[index].text).monospacedDigit().minimumScaleFactor(0.7)
                    .frame(width: appearance.speedWidth, alignment: appearance.style == .numbers ? .center : .trailing)
                if appearance.style == .liveAndAverage && appearance.showMode { badge(row.cells[index]) }
            }
            if appearance.showUnits {
                Text("tok/s").foregroundStyle(.secondary)
                    .frame(width: MenuAppearance.unitsWidth, alignment: .leading)
            }
            if appearance.style != .liveAndAverage && appearance.showMode, let cell = row.cells.first {
                badge(cell)
            }
        }
    }
    var body: some View {
        Group {
            switch appearance.style {
            case .icon:
                Image(systemName: "gauge.with.dots.needle.50percent").font(.system(size: 13, weight: .medium))
            case .singleLine:
                HStack(spacing: MenuAppearance.spacing) { ForEach(lines, id: \.phase, content: line) }
            default:
                VStack(spacing: 0) { ForEach(lines, id: \.phase, content: line) }
            }
        }.font(.system(size: 9, weight: .medium)).lineLimit(1).padding(.horizontal, MenuAppearance.inset)
    }
}

@MainActor
final class DisplayModel: ObservableObject {
    @Published var appearance = MenuAppearance.load { MenuAppearance.inferdStyle() } {
        didSet { appearance.save() }
    }
    @Published var readings = Readings()
}

struct DisplaySettings: View {
    @ObservedObject var model: DisplayModel
    private let canImport = MenuAppearance.inferdStyle() != nil
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupBox("菜单栏样式") {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("模板", selection: Binding(get: { model.appearance.style }, set: { model.appearance.select($0) })) {
                        ForEach(MenuStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    HStack {
                        Text("当前预览").foregroundStyle(.secondary)
                        Spacer()
                        StatusReadout(model.appearance, model.readings)
                            .frame(width: model.appearance.width, height: 24)
                            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
                    }
                    if model.appearance.style == .liveAndAverage {
                        Text("左列实时，右列平均。").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(6)
            }
            if model.appearance.style != .icon {
                GroupBox("自定义") {
                    VStack(alignment: .leading, spacing: 9) {
                        if model.appearance.phases.count == 2 {
                            Picker("排列顺序", selection: $model.appearance.decodeFirst) {
                                Text("P 在前，D 在后").tag(false)
                                Text("D 在前，P 在后").tag(true)
                            }
                        }
                        Toggle("显示 tok/s", isOn: $model.appearance.showUnits)
                        Toggle("标明实时或平均", isOn: $model.appearance.showMode)
                        Toggle("保留一位小数", isOn: $model.appearance.decimal)
                        if model.appearance.style != .liveAndAverage {
                            Toggle("空闲时显示平均速度", isOn: $model.appearance.showAverage)
                        }
                    }.padding(6).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
            HStack {
                Button("采用 Inferd Control 当前样式") {
                    if let current = MenuAppearance.inferdStyle() { model.appearance = current }
                }.disabled(!canImport)
                Spacer()
                Button("恢复默认样式") { model.appearance = MenuAppearance() }
            }
        }.padding(16).frame(width: 385, height: 375)
    }
}
