import Foundation

struct CallIssue: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Mainland {
    static func compact(_ input: String) -> String {
        String(
            input.folding(options: .widthInsensitive, locale: nil).filter {
                !$0.isWhitespace && !"-()–—".contains($0)
            })
    }
    // Store a single country-code-prefixed key, without the national trunk prefix.
    static func key(_ input: String) -> Int64? {
        guard input.utf8.count <= 90 else { return nil }
        var s = compact(input)
        let intl = s.hasPrefix("+86") || s.hasPrefix("0086")
        if intl { s.removeFirst(s.first == "+" ? 3 : 4) }
        guard s.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        let countryPrefix = !intl && s.hasPrefix("86") && ![10, 11].contains(s.count)
        if countryPrefix { s.removeFirst(2) }
        let trunk = s.hasPrefix("0")
        if trunk { s.removeFirst() }
        guard let f = s.first, f != "0", !s.hasPrefix("106") else { return nil }
        let mobile = s.count == 11 && f == "1" && s.dropFirst().first! >= "3"
        let service = (5...8).contains(s.count) && (f == "9" || f == "1")
        let hotline = s.count == 10 && (s.hasPrefix("400") || s.hasPrefix("800"))
        let local =
            ((s.hasPrefix("10") || f == "2") && s.count == 10)
            || ("3456789".contains(f) && (10...11).contains(s.count))
        guard
            (local && (trunk || intl || countryPrefix)) || (!trunk && (mobile || service || hotline))
        else { return nil }
        return Int64("86" + s)
    }
    static func display(_ key: Int64) -> String {
        let s = String(String(key).dropFirst(2))
        if s.count < 10 || (s.hasPrefix("1") && !s.hasPrefix("10"))
            || (s.count == 10 && (s.hasPrefix("400") || s.hasPrefix("800")))
        {
            return s
        }
        return "0" + s
    }
    static func expand(_ input: String) throws -> [Int64] {
        guard input.utf8.count <= 90 else { throw CallIssue("号码过长。") }
        let text = compact(input)
        let stars = text.reversed().prefix { $0 == "*" }.count
        if stars == 0, let n = key(input) { return [n] }
        if (1...2).contains(stars),
            let n = key(String(text.dropLast(stars)) + String(repeating: "0", count: stars)),
            String(n).hasPrefix("861"), String(n).count == 13, !String(n).hasPrefix("8610")
        {
            return (0..<(stars == 1 ? 10 : 100)).map { n + Int64($0) }
        }
        throw CallIssue("请填写大陆手机号、带区号的座机或服务号。手机号末尾可用 1–2 个 *。")
    }
    static func cleanLabel(_ raw: String) throws -> String {
        let label = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...24).contains(label.count), label.utf8.count <= 96,
            !label.unicodeScalars.contains(where: {
                CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0)
            })
        else { throw CallIssue("标签需为 1–24 个字，不能包含控制符或换行。") }
        return label
    }
}

struct CallSource: Codable, Equatable, Identifiable {
    let id, name, date, source, category: String
    var numbers: [String]
    var hotline: Bool { id.hasPrefix("hotline-") }
    var institution: String {
        switch id {
        case "citi": return "中信银行"
        case "psbc": return "邮储银行"
        case "abcut": return "农业银行深圳分行"
        case "ah2", "ah3", "banksout3": return "农业银行安徽分行"
        default: return name
        }
    }
    var purpose: String {
        switch id {
        case "citi": return "信用卡营销"
        case "abcut": return "信用卡分期相关业务"
        case "psbc", "ah2", "ah3", "banksout3": return "信用卡分期营销"
        default: return category
        }
    }
    var label: String { hotline ? name : name + " · 公示" }
}
struct PhoneSeed: Codable {
    var checked: String
    var sources: [CallSource]
    static func load(_ url: URL? = Bundle.main.url(forResource: "PhoneSeed", withExtension: "json")) throws
        -> Self
    {
        guard let url else { throw CallIssue("未找到内置号码库。") }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}
enum CallAction: String, Codable, CaseIterable {
    case identify = "标记"
    case block = "拦截"
    case allow = "放行"
}
struct CallRule: Codable, Identifiable, Equatable {
    var id = UUID()
    var input = ""
    var action: CallAction = .block
    var label = ""
    var enabled = true
    var expires: Date?
    var range: Bool { input.contains("*") }
    func live(_ now: Date) -> Bool { enabled && (expires.map { $0 > now } ?? true) }
}
struct CallEntry: Equatable, Identifiable {
    var id: Int64
    var action: CallAction
    var label: String
    var category: String
    var source: CallSource?
    var rule: UUID?
    var number: String { Mainland.display(id) }
}

struct PhoneData: Codable, Equatable {
    var overrides = [String: [String]]()
    var imports = [String: String]()
    var address = ""
    var version = 0
    var updated: Date?
}
struct CallConfig: Codable, Equatable {
    var data = PhoneData()
    var rules = [CallRule]()
    var usePublic = true
    var useImports = true
    var paused = false
    func entries(seed: PhoneSeed, now: Date = Date()) throws -> [CallEntry] {
        var map = [Int64: CallEntry]()
        guard data.imports.count <= 5000, rules.count <= 500 else {
            throw CallIssue("最多 5,000 个导入号码和 500 条个人规则。")
        }
        if useImports {
            for (raw, name) in data.imports {
                guard let key = Mainland.key(raw) else { throw CallIssue("导入库含无效号码。") }
                map[key] = CallEntry(
                    id: key, action: .identify, label: "自选 · " + (try Mainland.cleanLabel(name)),
                    category: "自选库")
            }
        }
        var protected = Set<Int64>()
        for source in seed.sources.reversed() {
            let numbers = source.hotline ? source.numbers : data.overrides[source.id] ?? source.numbers
            for raw in numbers {
                guard let key = Mainland.key(raw) else { throw CallIssue("公示库号码格式异常。") }
                if source.hotline {
                    protected.insert(key)
                    map[key] = nil
                }
                if usePublic {
                    map[key] = CallEntry(
                        id: key, action: .identify, label: source.label, category: source.category,
                        source: source)
                }
            }
        }
        var seen = Set<String>()
        // Process ranges first, then exact numbers. Within a class the newest edit wins.
        for rule in rules.reversed().filter(\.range) + rules.reversed().filter({ !$0.range }) {
            let keys = try Mainland.expand(rule.input)
            guard let first = keys.first, seen.insert("\(first)-\(keys.count)").inserted else {
                throw CallIssue("此号码或号段已有规则，请直接编辑原规则。")
            }
            if rule.action == .identify || !rule.label.isEmpty { _ = try Mainland.cleanLabel(rule.label) }
            if rule.action == .block && !protected.isDisjoint(with: keys) {
                throw CallIssue("此号码属于受保护的银行、寄递、运营商或公共服务热线，不能拦截。")
            }
            guard rule.live(now) else { continue }
            for key in keys {
                map[key] = CallEntry(
                    id: key, action: rule.action, label: rule.label, category: "个人规则", rule: rule.id)
            }
            guard map.count <= 10000 else { throw CallIssue("目录超过 10,000 个号码，请缩小范围。") }
        }
        return map.values.sorted { $0.id < $1.id }
    }
}

struct CallDirectory: Codable, Equatable {
    struct Mark: Codable, Equatable {
        let key: Int64
        let label: String
    }
    var blocks = [Int64]()
    var marks = [Mark]()
    init(_ entries: [CallEntry]) {
        for item in entries {
            switch item.action {
            case .block: blocks.append(item.id)
            case .identify: marks.append(.init(key: item.id, label: item.label))
            case .allow: break
            }
        }
    }
    func validate() throws {
        var last: Int64 = 0
        let denied = Set(blocks)
        for number in blocks {
            guard number > last else { throw CallIssue("拦截目录顺序异常。") }
            last = number
        }
        last = 0
        for mark in marks {
            guard mark.key > last, !denied.contains(mark.key), !mark.label.isEmpty else {
                throw CallIssue("识别目录有冲突。")
            }
            last = mark.key
        }
    }
    func packed() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try (encoder.encode(self) as NSData).compressed(using: .lzfse) as Data
        guard data.count <= 60_000 else { throw CallIssue("压缩目录超过 60 KB，请减少导入量或缩短标签。") }
        return data
    }
    static func unpack(_ bytes: Data) throws -> Self {
        let json = try (bytes as NSData).decompressed(using: .lzfse) as Data
        let value = try JSONDecoder().decode(Self.self, from: json)
        try value.validate()
        return value
    }
}
