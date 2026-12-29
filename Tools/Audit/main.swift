import Foundation

// Runs on the Mac. Only aggregated metrics are emitted. Inputs stay outside the app.
let args = CommandLine.arguments
let model = try JSONDecoder().decode(
    Classifier.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let engine = Engine(policy: Policy(), classifier: model)
func now() -> Double { ProcessInfo.processInfo.systemUptime }
func loadRows(_ name: String) throws -> [(Int, String)] {
    let contents = try String(contentsOfFile: name, encoding: .utf8)
    return contents.components(separatedBy: "\n").compactMap { line in
        let a = line.components(separatedBy: "\t")
        guard a.count >= 2, let label = Int(a[0]), (0...1).contains(label), !a[1].isEmpty else {
            return nil
        }
        return (label, a[1])
    }
}
let thresholds = [65, 75, 85, 90, 95, 98, 99].map {
    (Double($0) / 100.0, "pipeline at " + String($0))
}
let n = 4
for filename in args.dropFirst(2) {
    let rows = try loadRows(filename)
    let started = now()
    let lock = NSLock()
    var total = [String: [Int]]()
    DispatchQueue.concurrentPerform(iterations: n) { slice in
        var counts = [String: [Int]]()
        for idx in stride(from: slice, to: rows.count, by: n) {
            let (y, t) = rows[idx]
            let msg = Message("", t)
            let result = engine.decide(msg)
            let score = result.score ?? model.probability(msg) ?? 0
            var keys = [result.verdict.rawValue, "total", result.reason]
            if score >= 0.85 { keys.append("model positive") }
            if result.verdict.isUnwanted {
                keys.append("positive")
                if result.score != nil { keys.append("from model") }
            }
            // Only the final model stage changes as the slider moves.
            let rulePositive =
                result.score == nil && (result.verdict.isUnwanted)
            if rulePositive { keys.append("rules only") }
            for (boundary, key) in thresholds where rulePositive || (result.score ?? 0) >= boundary {
                keys.append(key)
            }
            for k in keys { counts[k, default: [0, 0]][y] += 1 }
        }
        lock.lock()
        for (key, pair) in counts {
            for y in 0...1 { total[key, default: [0, 0]][y] += pair[y] }
        }
        lock.unlock()
    }
    let data = try JSONSerialization.data(withJSONObject: total, options: [.sortedKeys])
    print(
        URL(fileURLWithPath: filename).lastPathComponent, now() - started,
        String(decoding: data, as: UTF8.self))
    fflush(stdout)
}
let example = Message("10698888", "【白露通知】感谢您对我们的支持，今天是星期二。")
for regex in [false, true] {
    let rules = (0..<150).map { i in
        Rule(
            title: "规则\(i)", conditions: [Condition(op: regex ? .regex : .contains, text: "优惠\(i)条")],
            verdict: .junk)
    }
    let policy = Policy(rules: rules)
    let bytes = try policy.encoded()
    let start = now()
    let loop = Engine(policy: policy, classifier: model)
    for _ in 0..<132 { _ = loop.decide(example) }
    let elapsed = now() - start
    var timing = [Double]()
    for _ in 0..<60 {
        let t = now()
        let snapshot = try Policy.decode(bytes)
        _ = Engine(policy: snapshot, classifier: model).decide(example)
        timing.append((now() - t) * 1000)
    }
    timing.sort()
    print(
        "150 rules", regex ? "regex" : "plain", "132 cases (ms)", elapsed * 1000,
        "decode + 1 decision p50/p95 ms",
        timing[30], timing[56])
}
