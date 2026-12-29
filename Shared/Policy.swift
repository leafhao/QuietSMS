import Foundation

enum Verdict: String, Codable, CaseIterable, Identifiable {
    case allow, junk, promotion, finance, orders, service, transaction, carrier, weather, health,
        publicServices, rewards, offers, coupons
    var id: String { rawValue }
    var title: String {
        switch self {
        case .allow: return "放行"
        case .junk: return "垃圾"
        case .promotion: return "推广"
        case .finance: return "财务"
        case .orders: return "订单"
        case .service: return "提醒"
        case .transaction: return "交易信息"
        case .carrier: return "运营商"
        case .weather: return "天气"
        case .health: return "健康"
        case .publicServices: return "公共服务"
        case .rewards: return "奖励"
        case .offers: return "优惠"
        case .coupons: return "优惠券"
        }
    }
}
enum Field: String, Codable, CaseIterable, Identifiable {
    case body, sender, signature
    var id: String { rawValue }
    var title: String { self == .body ? "正文" : (self == .sender ? "号码" : "签名") }
}
enum Operation: String, Codable, CaseIterable, Identifiable {
    case contains, equals, prefix, suffix, regex
    var id: String { rawValue }
    var title: String {
        switch self {
        case .contains: return "包含"
        case .equals: return "等于"
        case .prefix: return "开头是"
        case .suffix: return "结尾是"
        case .regex: return "正则匹配"
        }
    }
}
struct Condition: Codable, Identifiable, Equatable {
    var id = UUID()
    var field: Field = .body
    var op: Operation = .contains
    var text: String = ""
    var negated = false
    var summary: String { (negated ? "排除 · " : "") + field.title + op.title + "「" + text + "」" }
}
struct Rule: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String = ""
    var enabled = true
    var all = true
    var conditions = [Condition()]
    var verdict = Verdict.promotion
    var summary: String { conditions.map(\.summary).joined(separator: all ? " 且 " : " 或 ") }
    func validate() throws {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, title.count <= 48,
            (1...8).contains(conditions.count), Set(conditions.map(\.id)).count == conditions.count
        else { throw Problem("请填写 1–48 字名称和 1–8 个不同的条件。") }
        for c in conditions {
            guard !c.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, c.text.count <= 160 else {
                throw Problem("请为每个条件填写 1–160 个字符。")
            }
            if c.op == .regex {
                try Matching.validatePattern(c.text)
            } else if Message.pattern(c).isEmpty {
                throw Problem("条件中需要有可匹配的文字。")
            }
        }
        guard conditions.contains(where: { !$0.negated }), all || !conditions.contains(where: \.negated)
        else {
            throw Problem("排除条件需与正向条件一起使用，并选择「全部满足」，避免匹配几乎所有短信。")
        }
    }
}
struct Problem: LocalizedError {
    let message: String
    init(_ value: String) { message = value }
    var errorDescription: String? { message }
}
struct Policy: Codable, Equatable {
    var version = 3
    var rules = [Rule]()
    var enabled = true
    var protect = true
    var smart = true
    var classify = true
    var ads: Verdict = .promotion
    var model = true
    var threshold = 0.85
    // Optional for v3 settings already saved in the shared keychain.
    var folders: [Verdict]?
    var routing: [String: Verdict]?
    var keywords: [CategoryKeyword]?
    var keepIssuedCoupons: Bool?
    // v3 once had a single coupon override. Only copy it on old input, so a
    // later reset of either new scene stays independent after the next launch.
    var splitCoupons: Bool? = true
    func validate() throws {
        try validateCategories()
        try validateKeywords()
        guard version == 3, rules.count <= 150, [.promotion, .junk].contains(ads),
            (0.65...0.99).contains(threshold), Set(rules.map(\.id)).count == rules.count
        else {
            throw Problem("配置版本或内容无效，最多支持 150 条规则。")
        }
        for rule in rules { try rule.validate() }
    }
    func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(self)
        guard bytes.count <= 60 * 1024 else { throw Problem("配置超过 60 KB，请精简规则。") }
        return bytes
    }
    static func decode(_ data: Data) throws -> Self {
        guard data.count <= 64 * 1024 else { throw Problem("规则文件超过大小限制。") }
        var value = try JSONDecoder().decode(Self.self, from: data)
        if value.splitCoupons != true {
            if let old = value.routing?[Topic.coupon.rawValue], value.routing?[Topic.benefit.rawValue] == nil
            {
                value.setRoute(old, for: .benefit)
            }
            value.splitCoupons = true
        }
        try value.validate()
        return value
    }
}
struct Example: Codable, Identifiable, Equatable {
    var id = UUID()
    var sender: String
    var body: String
    var expected: Verdict
    var message: Message { Message(sender, body) }
}

extension Example {
    struct Key: Hashable {
        let sender: String
        let body: String
    }
    var key: Key { Key(sender: Message.senderKey(sender), body: Message.canonical(body)) }
    // User-provided expectations supersede identical demo inputs. Keep internal spaces for regex.
    static func distinct(_ cases: [Example]) -> [Example] {
        var seen = Set<Key>()
        return cases.filter { seen.insert($0.key).inserted }
    }
}
