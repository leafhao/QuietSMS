import Foundation

struct Message {
    let sender: String, body: String, signature: String, compact: String
    let oversized: Bool
    static func canonical(_ value: String) -> String {
        String(
            value.precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars.filter {
                $0.properties.generalCategory != .format
            }
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func fold(_ value: String) -> String { canonical(value).filter { !$0.isWhitespace } }
    static func senderKey(_ value: String) -> String {
        let compact = fold(value).filter { !"-‐‑–—()".contains($0) }
        if compact.hasPrefix("+86"), compact.count > 3 { return String(compact.dropFirst(3)) }
        return compact
    }
    static func pattern(_ condition: Condition) -> String {
        if condition.op == .regex { return condition.text }
        if condition.field == .sender { return senderKey(condition.text) }
        let value = fold(condition.text)
        if condition.field == .signature,
            (value.hasPrefix("【") && value.hasSuffix("】")) || (value.hasPrefix("[") && value.hasSuffix("]"))
        {
            return String(value.dropFirst().dropLast())
        }
        return value
    }
    init(_ number: String, _ content: String) {
        oversized =
            content.utf8.count > 16384 || number.utf8.count > 256 || content.count > 4096
            || number.count > 128
        guard !oversized else {
            sender = ""
            body = ""
            compact = ""
            signature = ""
            return
        }
        sender = Self.senderKey(number)
        body = Self.canonical(content)
        compact = body.filter { !$0.isWhitespace }
        var sign = ""
        for (start, end) in [("【", "】"), ("[", "]")] {
            if compact.hasPrefix(start), let i = compact.prefix(34).firstIndex(of: Character(end)) {
                sign = String(compact[..<i].dropFirst())
                break
            }
            if compact.hasSuffix(end), let i = compact.suffix(34).lastIndex(of: Character(start)) {
                sign = String(compact[i...].dropFirst().dropLast())
                break
            }
        }
        signature = sign
    }
    func value(_ field: Field, regex: Bool) -> String {
        switch field {
        case .body: return regex ? body : compact
        case .sender: return sender
        case .signature: return signature
        }
    }
}
enum Matching {
    static func validatePattern(_ pattern: String) throws {
        let invalid = Problem("正则无效或过于宽泛。请避免空匹配、重复分组、反向引用及过长的重复。")
        guard !pattern.contains("(?"), !pattern.contains("\\k"),
            pattern.range(of: #"\)[*+?{]|\\[1-9]|\{\d{4,}|,\d{4,}\}"#, options: .regularExpression) == nil,
            pattern.filter({ "*+{".contains($0) }).count <= 6,
            let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
            expression.firstMatch(in: "", range: NSRange(location: 0, length: 0)) == nil
        else { throw invalid }
    }

    struct Prepared {
        let rule: Rule
        let tests: [Test]
        init(_ rule: Rule) {
            self.rule = rule
            tests = rule.conditions.map(Test.init)
        }
    }
    struct Test {
        let condition: Condition
        let needle: String
        let expression: NSRegularExpression?
        init(_ c: Condition) {
            condition = c
            needle = Message.pattern(c)
            expression =
                c.op == .regex ? try? NSRegularExpression(pattern: c.text, options: .caseInsensitive) : nil
        }
    }
    static func applies(_ test: Test, to message: Message, deadline: TimeInterval) throws -> Bool {
        let condition = test.condition
        let input = message.value(condition.field, regex: condition.op == .regex)
        guard !input.isEmpty else { return condition.negated }
        let needle = test.needle
        guard !needle.isEmpty else { throw Problem("空条件") }
        let ok: Bool
        switch condition.op {
        case .contains: ok = input.contains(needle)
        case .equals: ok = input == needle
        case .prefix: ok = input.hasPrefix(needle)
        case .suffix: ok = input.hasSuffix(needle)
        case .regex:
            guard let re = test.expression else { throw Problem("无效正则") }
            var matched = false
            var timeout = false
            re.enumerateMatches(
                in: input, options: [.reportProgress, .reportCompletion],
                range: NSRange(input.startIndex..., in: input)
            ) { hit, flags, stop in
                if flags.contains(.internalError) || ProcessInfo.processInfo.systemUptime > deadline {
                    timeout = true
                    stop.pointee = true
                } else if hit != nil {
                    matched = true
                    stop.pointee = true
                }
            }
            if timeout { throw Problem("匹配超时") }
            ok = matched
        }
        return condition.negated ? !ok : ok
    }
    static func matches(_ prepared: Prepared, _ message: Message, until deadline: TimeInterval) throws -> Bool
    {
        let rule = prepared.rule
        for c in prepared.tests {
            guard ProcessInfo.processInfo.systemUptime < deadline else { throw Problem("匹配超时") }
            if try applies(c, to: message, deadline: deadline) != rule.all { return !rule.all }
        }
        return rule.all
    }
}
