import XCTest

@testable import PhoneCore

final class PhoneTests: XCTestCase {
    var seed: PhoneSeed {
        get throws {
            try PhoneSeed.load(
                URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                    .appending(path: "Assets/PhoneSeed.json"))
        }
    }
    func testCanonicalCN() throws {
        for (raw, expected) in [
            ("＋８６ １３８-００００-０００１", "13800000001"), ("+86 (755) 33114481", "075533114481"),
            ("0086-10-57695580", "01057695580"), ("0550-2391137", "05502391137"), ("+86 95555", "95555"),
            ("400-089-5558", "4000895558"), ("8613800000001", "13800000001"),
        ] {
            let id = try XCTUnwrap(Mainland.key(raw), raw)
            XCTAssertEqual(Mainland.display(id), expected)
            XCTAssertEqual(Mainland.key(expected), id)
        }
        for s in [
            "+1 415 555 0101", "0085212345678", "10612345678", "*", "110", "123", "86", "0086",
            "13800000000#12", "1234567890123456", "1380000000x", "𝟙23", "137*****", "955**", "07553311448*",
            "13800000***",
        ] { XCTAssertThrowsError(try Mainland.expand(s), s) }
        XCTAssertEqual(try Mainland.expand("1380000000*").count, 10)
        XCTAssertEqual(try Mainland.expand("138000000**").count, 100)
    }
    func testSeedAndAllProtected() throws {
        let source = try seed
        let rows = try CallConfig().entries(seed: source)
        XCTAssertEqual(source.sources.filter(\.hotline).count, 38)
        XCTAssertEqual(rows.count, 1511)
        XCTAssertEqual(rows.map(\.id), Array(Set(rows.map(\.id))).sorted())
        XCTAssertTrue(rows.allSatisfy { $0.action == .identify && Mainland.key($0.number) == $0.id })
        for item in rows where item.source?.hotline == true {
            let config = CallConfig(rules: [CallRule(input: item.number)], usePublic: false)
            XCTAssertThrowsError(try config.entries(seed: source))
        }
        let snapshot = CallDirectory(rows)
        XCTAssertEqual(snapshot.blocks, [])
        XCTAssertEqual(try CallDirectory.unpack(snapshot.packed()), snapshot)
        XCTAssertThrowsError(try CallDirectory.unpack(Data([10, 30])))
    }
    func testExceptionsAndExpiry() throws {
        let n = "13800000001"
        let now = Date()
        let rules = [
            CallRule(input: "138000000**"),
            CallRule(input: n, action: .allow, expires: now.addingTimeInterval(60)),
            CallRule(input: "13800000002", action: .identify, label: "测试"),
            CallRule(input: "13800000003", action: .allow, enabled: false),
        ]
        var c = CallConfig(rules: rules, usePublic: false)
        let before = try CallDirectory(c.entries(seed: seed, now: now))
        XCTAssertEqual(before.blocks.count, 98)
        XCTAssertEqual(before.marks.count, 1)
        XCTAssertFalse(before.blocks.contains(try XCTUnwrap(Mainland.key(n))))
        XCTAssertEqual(
            try CallDirectory(c.entries(seed: seed, now: now.addingTimeInterval(60))).blocks.count, 99)
        c.rules.append(CallRule(input: "+86 " + n))
        XCTAssertThrowsError(try c.entries(seed: seed))
    }
    func testNoSilentImportBlocking() throws {
        let input = Data("号码,标签\r\n95555,疑似骚扰\r\n13800000001,朋友\r\n".utf8)
        let new = try PhoneUpdates.imported(input, into: PhoneData())
        let entries = try CallConfig(data: new).entries(seed: seed)
        XCTAssertEqual(entries.first { $0.number == "95555" }?.label, "招商银行")
        XCTAssertEqual(entries.first { $0.number == "13800000001" }?.label, "自选 · 朋友")
        XCTAssertEqual(CallDirectory(entries).blocks, [])
        let draft = try PhonePreview(title: "test", from: PhoneData(), to: new, seed: seed)
        XCTAssertEqual(draft.added, 1)
        let custom = CallConfig(data: new, rules: [CallRule(input: "13800000001")])
        XCTAssertEqual(try CallDirectory(custom.entries(seed: seed)).blocks.count, 1)
    }
    func testFeedAndBase() throws {
        let address = "https://example.org/calls.json"
        let full = Data(#"{"version":7,"entries":[{"number":"13800000001","label":"一","block":true}]}"#.utf8)
        let patch = Data(
            #"{"base":7,"version":8,"entries":[{"number":"13800000002","label":"二"}],"remove":["13800000001"]}"#
                .utf8)
        let base = try PhoneUpdates.imported(full, address: address, into: PhoneData())
        let latest = try PhoneUpdates.imported(patch, address: address, into: base)
        XCTAssertEqual(latest.imports, ["13800000002": "二"])
        XCTAssertEqual(try PhoneUpdates.imported(patch, address: address, into: latest), latest)
        XCTAssertThrowsError(try PhoneUpdates.imported(patch, address: address, into: PhoneData()))
        XCTAssertThrowsError(try PhoneUpdates.imported(patch, address: address + "2", into: base))
        XCTAssertThrowsError(try PhoneUpdates.imported(full, address: address, into: latest))
        let changes = try PhonePreview(title: "test", from: base, to: latest, seed: seed)
        XCTAssertEqual(changes.added, 1)
        XCTAssertEqual(changes.removed, 1)
    }
    func testBadData() throws {
        for address in [
            "http://insecure.com", "https://u:p@example.org/a", "ftp://test.org", "file:///tmp/test",
        ] { XCTAssertThrowsError(try PhoneUpdates.endpoint(address)) }
        for bad in [
            "", "13800000001,a\n+86 13800000001,b", "13800000001,", "13800000001,abc,def", "110,abc",
            "13800000001,看\u{202e}看", "138000000**,名字", "{}",
        ] { XCTAssertThrowsError(try PhoneUpdates.imported(Data(bad.utf8), into: PhoneData())) }
        XCTAssertThrowsError(try PhoneUpdates.imported(Data(count: 2_000_001), into: PhoneData()))
        var invalid = CallDirectory([])
        invalid.blocks = [12, 11]
        XCTAssertThrowsError(try invalid.packed())
        invalid.blocks = [12]
        invalid.marks = [.init(key: 12, label: "冲突")]
        XCTAssertThrowsError(try invalid.packed())
    }
    func testWebScope() throws {
        var source = try XCTUnwrap(seed.sources.first { $0.id == "citi" })
        source.numbers = ["4000895558", "95785"]
        let html = "12345营销专线：<b>4000895558</b><script>95555</script>95785 发电子邮件 12345"
        XCTAssertEqual(try PhoneUpdates.parseBank(Data(html.utf8), source: source), source.numbers)
        XCTAssertThrowsError(try PhoneUpdates.parseBank(Data("改版".utf8), source: source))
        XCTAssertThrowsError(
            try PhoneUpdates.parseBank(Data("营销专线：11111 22222 33333 发电子邮件".utf8), source: source))
    }
    func testTransactionsAndUndo() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let database = try CallDatabase(url: file)
        XCTAssertNil(try database.load())
        var book = CallBook()
        let rows = try book.config.entries(seed: seed)
        try database.save(book, index: rows)
        let fresh = try CallDatabase(url: file)
        XCTAssertEqual(try fresh.load(), book)
        var next = book.config
        next.data.imports = ["13800000001": "测试"]
        next.rules = [CallRule(input: "13800000001")]
        book.replace(next)
        XCTAssertThrowsError(try database.save(book, index: [rows[0], rows[0]]))
        XCTAssertEqual(try fresh.load(), CallBook())
        try database.save(book, index: next.entries(seed: seed))
        XCTAssertEqual(try fresh.load(), book)
        XCTAssertEqual(book.previousData, PhoneData())
        next.data = try XCTUnwrap(book.previousData)
        book.replace(next)
        XCTAssertEqual(book.config.rules.count, 1)
        XCTAssertEqual(book.previousRules, [])
    }
    func testCapacity() throws {
        let source = try seed
        for count in [0, 1000, 5000] {
            let start = Date()
            var config = CallConfig()
            for n in 0..<count { config.data.imports[String(13_800_000_000 + n)] = "测试\(n%20)" }
            let entries = try config.entries(seed: source)
            let dir = CallDirectory(entries)
            let packed = try dir.packed()
            XCTAssertEqual(try CallDirectory.unpack(packed), dir)
            XCTAssertEqual(entries.count, 1511 + count)
            print(
                "phone-test entries=\(entries.count) bytes=\(packed.count) elapsed_ms=\(Int(Date().timeIntervalSince(start)*1000))"
            )
        }
        let many = (0..<105).map { CallRule(input: String(138_000_000 + $0) + "**") }
        XCTAssertThrowsError(try CallConfig(rules: many).entries(seed: source))
    }
}
