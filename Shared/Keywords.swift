import Foundation

struct CategoryKeyword: Codable, Equatable, Identifiable {
    let text: String
    var verdict: Verdict
    var id: String { Message.fold(text) }
    static func tokens(_ input: String) -> [String] {
        input.split(whereSeparator: { $0.isNewline || "，,、；;".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
    func validate() throws {
        guard !id.isEmpty, text.count <= 64, Self.tokens(text) == [text] else {
            throw Problem("每个关键词需有 1 至 64 个有效字符。多个词请用逗号分开。")
        }
    }
    struct Prepared {
        let item: CategoryKeyword
        let needle: String
        var priority: Int {
            switch item.verdict {
            case .allow: return 0
            case .junk: return 1
            default: return 2
            }
        }
        static func list(_ keywords: [CategoryKeyword]) -> [Self] {
            keywords.map { Self(item: $0, needle: $0.id) }.sorted {
                if $0.priority != $1.priority { return $0.priority < $1.priority }
                if $0.needle.count != $1.needle.count { return $0.needle.count > $1.needle.count }
                return $0.needle < $1.needle
            }
        }
    }
}

extension Policy {
    var allKeywords: [CategoryKeyword] { keywords ?? [] }
    func validateKeywords() throws {
        guard allKeywords.count <= 300 else { throw Problem("最多保存 300 个分类关键词。") }
        var seen = Set<String>()
        for item in allKeywords {
            try item.validate()
            guard seen.insert(item.id).inserted else { throw Problem("分类关键词重复，请检查「" + item.text + "」。") }
        }
    }

    // Reject the entire batch on conflicts. A new term never silently retargets an existing one.
    func addingKeywords(_ input: String, to target: Verdict) throws -> Policy {
        var updated = self
        var next = allKeywords
        guard input.utf8.count <= 64 * 1024 else { throw Problem("请将这一批关键词控制在 64 KB 以内。") }
        let terms = CategoryKeyword.tokens(input)
        var known = Dictionary(next.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard !terms.isEmpty else { throw Problem("请输入关键词。") }
        for text in terms {
            let item = CategoryKeyword(text: text, verdict: target)
            try item.validate()
            if let duplicate = known[item.id] {
                if duplicate.verdict == target { continue }
                throw Problem("「" + text + "」已归入" + path(duplicate.verdict) + "。可以在原分类中将它移到其他去向。")
            }
            guard next.count < 300 else { throw Problem("最多保存 300 个分类关键词。") }
            known[item.id] = item
            next.append(item)
        }
        guard next != allKeywords else { throw Problem("这些关键词已添加。") }
        updated.keywords = next
        _ = try updated.encoded()
        return updated
    }
    mutating func removeKeyword(_ item: CategoryKeyword) {
        keywords?.removeAll { $0 == item }
        if keywords?.isEmpty == true { keywords = nil }
    }
}
