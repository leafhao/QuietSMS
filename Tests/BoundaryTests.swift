import Foundation
import XCTest

@testable import QuietCore

final class BoundaryTests: XCTestCase {
    func testEquivalentFields() throws {
        for (field, pattern, sender, body) in [
            (Field.sender, "+86 138-0000-0101", "13800000101", "hi"),
            (.sender, "９５５－８８", "+86 95588", "hi"),
            (.sender, "+86 1000", "+861000", "hi"),
            (.signature, "【星 流】", "106", "【星流】本月新款"),
            (.signature, "[星流]", "106", "本月新款【星流】"),
            (.body, "折扣", "106", "折\u{200b} 扣"),
        ] {
            let rule = Rule(
                title: "示例",
                conditions: [
                    Condition(field: field, op: field == .body ? .contains : .equals, text: pattern)
                ],
                verdict: .junk)
            let p = Policy(rules: [rule], smart: false, model: false)
            try p.validate()
            XCTAssertEqual(
                Engine(policy: p, classifier: nil).decide(Message(sender, body)).verdict, .junk, pattern)
        }
    }
    func testMalformedRules() {
        for (f, t) in [(Field.sender, "---"), (.signature, "【】"), (.signature, "[  ]")] {
            XCTAssertThrowsError(
                try Rule(title: "空条件", conditions: [Condition(field: f, text: t)]).validate())
        }
    }
    func testAmbiguousMessages() throws {
        let samples = [
            "【漫山】提货码 K8-XZ，进店享优惠，退订回T",
            "【秋霜】您的登录验证码是 ZK2A7P，请勿转发。会员专享优惠待领取。",
            "【回廊银行】借款人您好，您的贷款申请未获批准，点击了解原因。",
            "【秋霜】本次消费已优惠5元，实际支付¥38.50。回T退订",
            "【回廊银行】您已关闭提额服务，点击查看详情。",
            "【如意】您尚有一单正在配送，打开App领取优惠，退订回T",
            "【清风】预订成功，凭 330311 入场。到店可享折扣。拒收请回R",
            "【城际】恭喜抢票成功，订单正在出票，点击查看优惠。退订回T",
        ]
        for s in samples {
            let d = Engine(policy: Policy(), classifier: nil).decide(Message("", s))
            XCTAssertFalse(d.verdict.isUnwanted, s)
        }
    }
}

extension BoundaryTests {
    func testDistinctSamples() {
        let a = Example(sender: "106001", body: "【店铺】今天送达", expected: .orders)
        let b = Example(sender: "+86 106-001", body: "【店铺】今天送达", expected: .allow)
        let c = Example(sender: "106001", body: "【店铺】今天 送达", expected: .allow)
        let d = Example(sender: "106002", body: "【店铺】今天送达", expected: .orders)
        XCTAssertEqual(Example.distinct([b, a, c, d]), [b, c, d])
    }
}
