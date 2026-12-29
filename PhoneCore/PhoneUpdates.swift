#if !PHONE_ONLY
    import Foundation
    import CoreFoundation

    struct ListChange: Identifiable {
        var id = UUID()
        var number, before, after: String
    }

    struct PhonePreview: Identifiable {
        var id = UUID()
        var title: String
        var data: PhoneData
        var changes: [ListChange]
        var added: Int { changes.filter { $0.before.isEmpty }.count }
        var removed: Int { changes.filter { $0.after.isEmpty }.count }
        var summary: String { "新增 \(added) · 移除 \(removed) · 改标 \(changes.count-added-removed)" }
        init(title: String, from: PhoneData, to: PhoneData, seed: PhoneSeed) throws {
            self.title = title
            self.data = to
            func labels(_ d: PhoneData) throws -> [Int64: String] {
                let rows = try CallConfig(data: d).entries(seed: seed)
                return Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0.label) })
            }
            let old = try labels(from)
            let new = try labels(to)
            changes = Set(old.keys).union(new.keys).sorted().compactMap { n in
                guard old[n] != new[n] else { return nil }
                return ListChange(number: Mainland.display(n), before: old[n] ?? "", after: new[n] ?? "")
            }
        }
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }

    enum PhoneUpdates {
        static let maxBytes = 2_000_000
        static func endpoint(_ raw: String) throws -> URL {
            guard let url = URL(string: raw), url.scheme?.lowercased() == "https",
                let host = url.host, !host.isEmpty, url.user == nil, url.password == nil, url.fragment == nil
            else { throw CallIssue("请使用不含账号密码的 HTTPS 直链。") }
            return url
        }
        static func fetch(_ raw: String) async throws -> Data {
            let url = try endpoint(raw)
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 30
            config.httpShouldSetCookies = false
            config.urlCredentialStorage = nil
            config.urlCache = nil
            let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
            defer { session.invalidateAndCancel() }
            let (stream, response) = try await session.bytes(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                response.expectedContentLength <= maxBytes
            else { throw CallIssue("下载未成功，请检查直链、响应大小或重定向。") }
            var bytes = Data()
            for try await byte in stream {
                guard bytes.count < maxBytes else { throw CallIssue("文件超过 2 MB。") }
                bytes.append(byte)
            }
            return bytes
        }
        static func parseBank(_ bytes: Data, source: CallSource) throws -> [String] {
            let issue = CallIssue("\(source.name)网页格式或号码数量异常，保留原库。")
            let gb = String.Encoding(
                rawValue: CFStringConvertEncodingToNSStringEncoding(
                    CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
            guard bytes.count <= maxBytes,
                let page = String(data: bytes, encoding: .utf8) ?? String(data: bytes, encoding: gb)
            else { throw issue }
            let text = page.replacingOccurrences(
                of: #"(?is)<(style|script)[^>]*>.*?</\1>"#, with: " ", options: .regularExpression
            )
            .replacingOccurrences(of: "<[^>]+>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            let start: String
            let end: String
            switch source.id {
            case "citi":
                start = "营销专线："
                end = "发电子邮件"
            case "psbc":
                start = "计划新增如下外呼电话号码："
                end = "如有上述电话"
            case "abcut":
                start = "来电显示"
                end = "分行简介"
            case "banksout3", "ah3", "ah2":
                start = "服务号码"
                end = "分行简介"
            default: throw issue
            }
            guard let left = text.range(of: start), let right = text[left.upperBound...].range(of: end) else {
                throw issue
            }
            let table = String(text[left.upperBound..<right.lowerBound])
            let pattern = try NSRegularExpression(pattern: #"(?<![0-9])[0-9]{5,12}(?![0-9])"#)
            let numbers = Set(
                pattern.matches(in: table, range: NSRange(table.startIndex..., in: table)).compactMap {
                    Range($0.range, in: table).map { String(table[$0]) }
                })
            let before = Set(source.numbers)
            guard !numbers.isEmpty, numbers.symmetricDifference(before).count <= max(2, before.count / 5)
            else { throw issue }
            for n in numbers {
                guard Mainland.key(n) != nil else { throw issue }
                switch source.id {
                case "citi", "psbc": break
                case "abcut": guard n.hasPrefix("0755"), n.count == 12 else { throw issue }
                default:
                    guard n.hasPrefix("055") || n.hasPrefix("056"), (11...12).contains(n.count) else {
                        throw issue
                    }
                }
            }
            return numbers.sorted()
        }
        struct Check {
            var result: PhoneData
            var messages: [String]
            var successes: Int
        }
        static func check(_ current: PhoneData, seed: PhoneSeed) async -> Check {
            await withTaskGroup(of: (String, [String]?, String).self) { group in
                for var source in seed.sources where !source.hotline {
                    if let latest = current.overrides[source.id] { source.numbers = latest }
                    let base = source
                    group.addTask {
                        do {
                            let values = try await fetch(base.source)
                            return (base.id, try parseBank(values, source: base), "")
                        } catch {
                            return (
                                base.id, nil,
                                base.name + "（" + base.date + "）未更新，保留旧表。" + error.localizedDescription
                            )
                        }
                    }
                }
                var result = current
                var issues = [String]()
                var successes = 0
                for await (id, numbers, error) in group {
                    guard let numbers else {
                        issues.append(error)
                        continue
                    }
                    successes += 1
                    if let original = seed.sources.first(where: { $0.id == id }) {
                        result.overrides[id] = numbers == original.numbers ? nil : numbers
                    }
                }
                if !current.address.isEmpty {
                    do {
                        let bytes = try await fetch(current.address)
                        result = try imported(bytes, address: current.address, into: result)
                        successes += 1
                    } catch { issues.append("自选订阅未更新，保留旧表。" + error.localizedDescription) }
                }
                if result != current { result.updated = Date() }
                return Check(result: result, messages: issues, successes: successes)
            }
        }
        private struct Feed: Decodable {
            struct Item: Decodable { let number, label: String }
            let version: Int
            let base: Int?
            let entries: [Item]
            let remove: [String]?
        }
        static func imported(_ bytes: Data, address: String = "", into current: PhoneData) throws -> PhoneData
        {
            guard bytes.count <= maxBytes, let text = String(data: bytes, encoding: .utf8) else {
                throw CallIssue("请使用 2 MB 以内的 UTF-8 文件。")
            }
            var next = current
            let same = !address.isEmpty && address == current.address
            var map = [String: String]()
            var seen = Set<String>()
            func normalized(_ raw: String) throws -> String {
                guard let key = Mainland.key(raw) else { throw CallIssue("发现无效号码，请使用完整大陆号码。") }
                let n = Mainland.display(key)
                guard seen.insert(n).inserted else { throw CallIssue("文件中有重复号码。") }
                return n
            }
            let clean = text.trimmingCharacters(
                in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{feff}")))
            if clean.first == "{" {
                let feed = try JSONDecoder().decode(Feed.self, from: bytes)
                guard feed.version > 0, !same || feed.version >= current.version else {
                    throw CallIssue("拒绝旧版本的订阅。")
                }
                if let base = feed.base {
                    if same, feed.version == current.version { return current }
                    guard same, base == current.version, base > 0, feed.version > base else {
                        throw CallIssue("增量版本不匹配，请先导入对应的全量订阅。")
                    }
                    map = current.imports
                    for raw in feed.remove ?? [] {
                        guard map.removeValue(forKey: try normalized(raw)) != nil else {
                            throw CallIssue("增量中包含未知号码。")
                        }
                    }
                } else if !(feed.remove ?? []).isEmpty {
                    throw CallIssue("全量文件不应有删除列表。")
                }
                for item in feed.entries {
                    map[try normalized(item.number)] = try Mainland.cleanLabel(item.label)
                }
                if same, feed.version == current.version, map != current.imports {
                    throw CallIssue("同版本内容有变，拒绝覆盖。")
                }
                next.version = feed.version
            } else {
                guard !same || current.version == 0 else { throw CallIssue("订阅格式发生变化，已保留原库。") }
                for (i, line) in clean.split(whereSeparator: \.isNewline).enumerated() {
                    let fields = line.replacingOccurrences(of: "，", with: ",").split(
                        separator: ",", omittingEmptySubsequences: false)
                    guard fields.count == 2 else { throw CallIssue("第 \(i+1) 行需为「号码,标签」。") }
                    if i == 0 && ["号码", "number"].contains(String(fields[0]).lowercased()) { continue }
                    map[try normalized(String(fields[0]))] = try Mainland.cleanLabel(String(fields[1]))
                }
                next.version = 0
            }
            guard (1...5000).contains(map.count) else { throw CallIssue("自选库需包含 1–5,000 个号码。") }
            next.address = address
            next.imports = map
            if next != current { next.updated = Date() }
            return next
        }
    }
#endif
