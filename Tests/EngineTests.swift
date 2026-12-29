import Foundation
import XCTest

@testable import QuietCore

final class EngineTests: XCTestCase {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    lazy var model: Classifier = try! JSONDecoder().decode(
        Classifier.self, from: Data(contentsOf: root.appendingPathComponent("Assets/Classifier.json")))
    func eval(_ body: String, _ number: String = "10682222", _ policy: Policy = Policy()) -> Verdict {
        Engine(policy: policy, classifier: model).decide(Message(number, body)).verdict
    }
    func testBuiltinCases() {
        for (s, expected) in [
            ("您的贷款将于明日还款，请确保账户余额充足。", Verdict.finance), ("您已成功冻结银行卡尾号0000。", .allow),
            ("取件码 1234，取件后可领优惠券。", .allow), ("限时优惠，领券下单，回T退订。", .offers),
            ("登录验证码 123456，5分钟内有效。", .allow), ("贷款额度已批，点击链接领取，回T退订。", .junk),
            ("您的订单已发货，预计明日送达。", .orders), ("下午三点到，门口见。", .allow), ("您的贷款扣款成功，本次还款1000元。", .finance),
            ("快递到店，取货码：A-192。", .allow), ("年末大促，满减优惠今天截止，回复TD退订。", .offers),
            ("老会员专属折扣，戳此领取，拒收请回R。", .offers), ("您有5万备用金待激活，点击链接领取。", .junk),
            ("贷款免息，限时领取，回T退订。", .junk), ("提防刷单诈骗，警惕高薪兼职日结", .allow),
            ("您的动态密码：１２３４５６，下单享优惠，退订回T", .allow),
            ("开业特价，限 时​折 扣，退订回Ｔ", .offers),
            ("业务办理成功，流量剩余100MB", .allow), ("高薪兼职日结，日赚500元。", .junk),
        ] { XCTAssertEqual(eval(s), expected, s) }
    }
    func testPriorityAndNegation() throws {
        let a = Rule(
            title: "A", conditions: [Condition(field: .sender, op: .equals, text: "10601")], verdict: .allow)
        let b = Rule(
            title: "B",
            conditions: [
                Condition(field: .signature, op: .equals, text: "商城"), Condition(text: "优惠"),
                Condition(text: "订单", negated: true),
            ], verdict: .junk)
        var p = Policy(rules: [a, b], smart: false, model: false)
        try p.validate()
        XCTAssertEqual(eval("【商城】优惠", "+86 106-01", p), .allow)
        XCTAssertEqual(eval("【商城】优惠", "10602", p), .junk)
        XCTAssertEqual(eval("优惠[商城]", "10602", p), .junk)
        XCTAssertEqual(eval("【商城】订单优惠", "10602", p), .allow)
        p.rules.reverse()
        let engine = Engine(policy: p, classifier: model)
        let m = Message("10601", "【商城】优惠")
        XCTAssertEqual(engine.decide(m).verdict, .junk)
        XCTAssertEqual(engine.decide(m, explain: true).userHits.count, 2)
        p.rules[0].enabled = false
        XCTAssertEqual(eval("【商城】优惠", "10602", p), .allow)
    }
    func testRegexAndOr() throws {
        let rule = Rule(
            title: "C", all: false,
            conditions: [
                Condition(field: .sender, op: .prefix, text: "120"),
                Condition(op: .regex, text: "回[RT][d]?退订"),
                Condition(op: .suffix, text: "周年庆"),
            ], verdict: .junk)
        let p = Policy(rules: [rule])
        try p.validate()
        XCTAssertEqual(eval("回TD退订", "13", p), .junk)
        XCTAssertEqual(eval("可选", "12012", p), .junk)
        XCTAssertEqual(eval("店铺周年庆", "106", p), .junk)
        XCTAssertEqual(eval("普通", "130", p), .allow)
    }
    func testBadConfig() throws {
        for pattern in ["[", "(a+)+", "a*", "a{99999}", "(?=.*)"] {
            XCTAssertThrowsError(try Matching.validatePattern(pattern))
        }
        let r = Rule(title: "排除", conditions: [Condition(text: "放行", negated: true)], verdict: .junk)
        XCTAssertThrowsError(try r.validate())
        XCTAssertThrowsError(try Policy.decode(Data("[]".utf8)))
        XCTAssertThrowsError(try Policy(version: 100).validate())
        XCTAssertThrowsError(try Policy(ads: .allow).validate())
        XCTAssertThrowsError(try Policy.decode(Data(count: 70000)))
        XCTAssertEqual(try Policy.decode(Policy().encoded()), Policy())
    }
    func testSafeDefaultsAndToggles() {
        XCTAssertEqual(eval(""), .allow)
        XCTAssertEqual(eval("限时优惠" + String(repeating: "广告", count: 4000)), .allow)
        XCTAssertEqual(eval("贷款免息，仅限今天", "12", Policy(enabled: false)), .allow)
        XCTAssertEqual(eval("领券限时优惠", "12", Policy(ads: .junk)), .junk)
        XCTAssertEqual(eval("取件码：2123，限时优惠", "12", Policy(protect: false)), .offers)
        XCTAssertEqual(eval("订单已发货", "12", Policy(classify: false)), .allow)
        XCTAssertEqual(
            Engine(policy: Policy(), classifier: nil).decide(Message("", "今晚一起吃饭")).verdict, .allow)
    }
    struct Row: Decodable {
        var text: String
        var label: Int
        var score: Double
    }
    func testHoldoutAndParity() throws {
        let rows = try JSONDecoder().decode(
            [Row].self, from: Data(contentsOf: root.appendingPathComponent("Training/holdout.json")))
        XCTAssertEqual(rows.count, 360)
        var counts = [[0, 0], [0, 0]]
        var matrix = [[0, 0], [0, 0]]
        let engine = Engine(policy: Policy(), classifier: model)
        let start = Date()
        for item in rows {
            let m = Message("1069999", item.text)
            let probability = try XCTUnwrap(model.probability(m))
            XCTAssertEqual(item.score, probability, accuracy: 0.000001)
            counts[item.label][probability >= 0.85 ? 1 : 0] += 1
            let decision = engine.decide(m)
            matrix[item.label][decision.verdict.isUnwanted ? 1 : 0] += 1
        }
        print("360 cases, model=\(counts), pipeline=\(matrix), runtime=\(Date().timeIntervalSince(start))")
        XCTAssertEqual(counts[0][1], 0)
        XCTAssertGreaterThan(counts[1][1], 145)
        XCTAssertEqual(matrix[0][1], 0)
        XCTAssertGreaterThan(matrix[1][1], 145)
    }
}
