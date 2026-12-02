import Foundation

@main
struct Checks {
    static func row(_ id: String, _ count: Int, _ speed: Double, p: Bool = false) -> Activity.Row {
        .init(request_id: id, processed: p ? count : nil, generated_tokens: p ? nil : count,
              speed: p ? speed : nil, tokens_per_second: p ? nil : speed, phase: nil, last_activity_age_seconds: nil)
    }
    static func model(_ id: String, _ p: [Activity.Row], _ d: [Activity.Row]) -> Activity.Model {
        .init(id: id, prefilling: p, generating: d)
    }
    static func data(_ models: [Activity.Model]) -> Activity {
        .init(active_models: .init(models: models, total_waiting_requests: 0))
    }
    static func near(_ a: Double?, _ b: Double, line: UInt = #line) {
        precondition(a.map { abs($0 - b) < 0.0001 } == true, "第 \(line) 行，实际 \(String(describing:a))，目标 \(b)")
    }
    static func main() throws {
        var m = Meter()
        // 不同模型可有同名请求；重复记录不可二次相加。
        for t in 0..<5 {
            let d = row("r", 10 + t * 50, 50)
            let p = row("r", 120_000 + t * 200, t == 0 ? 0 : 200, p: true)
            m.ingest(data([model("a", [p], [d, d]), model("b", [], [row("r", 5 + t * 30, 30)])]), at: Double(t))
        }
        precondition(m.counts.decode == 2)
        near(m.decode.live, 80); near(m.decode.average, 80)
        near(m.prefill.live, 200); near(m.prefill.average, 200)
        m.ingest(data([]), at: 5)
        precondition(m.decode.live == nil && m.prefill.live == nil)
        let avg = m.decode.average!
        m.ingest(data([]), at: 60)
        near(m.decode.average, avg)
        m.interrupt()
        precondition(m.decode.live == nil)
        near(m.decode.average, avg)
        // 未观察到的离线时间不计入均速。
        m.ingest(data([model("b", [], [row("r", 9000, 60)])]), at: 3600)
        near(m.decode.live, 60); near(m.decode.average, avg)
        // Cache 起点延迟出现时不虚增 Prefill。读入停顿时实时会衰减到零。
        var p = Meter()
        let counts = [0, 120_000, 122_000, 122_000, 122_000, 122_000]
        for (i, count) in counts.enumerated() {
            p.ingest(data([model("s", [row("q", count, i >= 2 ? 2000 : 0, p: true)], [])]), at: Double(i))
            if i < 2 { precondition(p.prefill.live == nil) }
            if i == 2 { near(p.prefill.live, 2000) }
        }
        near(p.prefill.live, 0)
        // 混跑结束后两阶段独立回落，计数回退也不产出负值。
        p.ingest(data([model("s", [row("q", 42, 10, p: true)], [row("x", 20, 15)])]), at: 6)
        near(p.decode.live, 15)
        p.ingest(data([model("s", [], [row("x", 35, 15)])]), at: 7)
        precondition(p.prefill.live == nil && p.prefill.average != nil)
        near(p.decode.live, 15)
        let parsed = try JSONDecoder().decode(Activity.self, from: Data(#"{"active_models":{"models":[{"id":"test","prefilling":[],"generating":[]}],"total_waiting_requests":3}}"#.utf8))
        p.ingest(parsed, at: 8); precondition(p.counts.queued == 3)
        print("已通过多模型并发、跨模型重名、去重、缓存起点、停顿、断线、空闲及混跑阶段切换检查。")
    }
}
