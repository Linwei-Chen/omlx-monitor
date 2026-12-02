import Foundation

struct Activity: Decodable {
    let active_models: Models

    struct Models: Decodable {
        let models: [Model]
        let total_waiting_requests: Int?
    }
    struct Model: Decodable {
        let id: String
        let prefilling: [Row]
        let generating: [Row]
    }
    struct Row: Decodable {
        let request_id: String
        let processed: Int?
        let generated_tokens: Int?
        let speed: Double?
        let tokens_per_second: Double?
        let phase: String?
        let last_activity_age_seconds: Double?
    }
}

struct RateHistory {
    private var previous: (time: Double, rate: Double?)?
    private var recent: [(end: Double, seconds: Double, rate: Double)] = []
    private var tokens = 0.0
    private var seconds = 0.0
    private(set) var live: Double?
    var average: Double? { seconds > 0 ? tokens / seconds : nil }

    mutating func observe(_ rate: Double?, at now: Double) {
        defer { previous = (now, rate) }
        live = rate
        guard let previous else { return }
        let dt = now - previous.time
        guard dt > 0 && dt <= 4 else { recent.removeAll(); return }
        // 样本跨越活动边界时，以两次采样的中点估计边界。
        let duration = previous.rate != nil && rate != nil ? dt : dt / 2
        if let measured = rate ?? previous.rate {
            tokens += duration * measured
            seconds += duration
            if rate != nil {
                recent.append((now, duration, measured))
            }
        }
        guard rate != nil else { recent.removeAll(); return }
        recent.removeAll { $0.end <= now - 3 }
        var amount = 0.0
        var span = 0.0
        for interval in recent {
            let covered = min(interval.seconds, interval.end - (now - 3))
            amount += covered * interval.rate
            span += covered
        }
        if span > 0 { live = amount / span }
    }

    mutating func interrupt() {
        previous = nil
        recent.removeAll()
        live = nil
    }
}

private struct Lane: Hashable {
    let model: String
    let id: String
    let phase: String
}
private struct Mark {
    let count: Int
    let measured: Bool
}
struct Meter {
    private var marks: [Lane: Mark] = [:]
    private var lastTime: Double?
    private(set) var prefill = RateHistory()
    private(set) var decode = RateHistory()
    private(set) var counts = (models: 0, prefill: 0, decode: 0, queued: 0)

    mutating func interrupt() {
        marks.removeAll()
        lastTime = nil
        prefill.interrupt()
        decode.interrupt()
        counts = (0, 0, 0, 0)
    }

    mutating func ingest(_ activity: Activity, at time: Double) {
        let interval = time - (lastTime ?? time)
        if interval <= 0 || interval > 4 { interrupt() }
        var next: [Lane: Mark] = [:]
        var totals: [Double?] = [nil, nil]
        var rows = [0, 0]
        for model in activity.active_models.models {
            for (index, group) in [model.prefilling, model.generating].enumerated() {
                for row in group {
                    let phase = index == 0 ? "P/" + (row.phase ?? "prefill") : "D"
                    let key = Lane(model: model.id, id: row.request_id, phase: phase)
                    guard next[key] == nil else { continue }
                    let count = max(0, (index == 0 ? row.processed : row.generated_tokens) ?? 0)
                    let hint = max(0, (index == 0 ? row.speed : row.tokens_per_second) ?? 0)
                    let old = marks[key]
                    var rate: Double?
                    if let old, old.count > 0, count >= old.count {
                        let delta = count - old.count
                        if delta > 0 || old.measured { rate = Double(delta) / interval }
                    } else if hint > 0 {
                        rate = index == 1 && (row.last_activity_age_seconds ?? 0) > 3 ? 0 : hint
                    }
                    next[key] = Mark(count: count, measured: rate != nil)
                    rows[index] += 1
                    if let rate { totals[index] = (totals[index] ?? 0) + rate }
                }
            }
        }
        marks = next
        lastTime = time
        prefill.observe(totals[0], at: time)
        decode.observe(totals[1], at: time)
        counts = (activity.active_models.models.count, rows[0], rows[1], activity.active_models.total_waiting_requests ?? 0)
    }
}
