import Foundation

@main
struct AppearanceChecks {
    static func main() {
        let suite = "omlx.speedmeter.test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let readings = Readings(prefill: PhaseReading(live: 2024, average: 1800),
                                decode: PhaseReading(live: nil, average: 94), online: true)
        var a = MenuAppearance()
        a.showMode = true
        let imported = MenuAppearance.load(defaults) { a }
        precondition(imported == a && a.width == 41)
        a.select(.singleLine)
        a.decodeFirst = true
        a.decimal = true
        a.save(defaults)
        precondition(MenuAppearance.load(defaults) { imported } == a)
        precondition(StatusReadout(a, readings).lines.first?.phase == .decode)
        a.showAverage = false
        precondition(readings.values(for: .decode, in: a).first?.0 == nil)
        precondition(readings.values(for: .prefill, in: a).first?.0 == 2024)
        a.select(.detailed)
        precondition(a.decimal && a.showMode && a.showUnits)
        defaults.removeObject(forKey: MenuAppearance.storageKey)
        defaults.set(true, forKey: "ShowBothColumns")
        let legacy = MenuAppearance.load(defaults) { imported }
        precondition(legacy.style == .liveAndAverage)
        let columns = readings.values(for: .prefill, in: legacy)
        precondition(columns.count == 2 && columns[0].0 == 2024 && columns[1].0 == 1800)
        for style in MenuStyle.allCases {
            a.select(style)
            let active = StatusReadout(a, readings)
            let idle = StatusReadout(a, Readings())
            precondition(active.appearance.width == idle.appearance.width && active.appearance.width > 0)
            precondition(active.lines.map(\.phase) == a.phases)
            precondition(active.lines.count == style.phases.count)
        }
        print("已验证八种模板、固定宽度、上下顺序、条件显示、旧版双列迁移与独立保存。")
    }
}
