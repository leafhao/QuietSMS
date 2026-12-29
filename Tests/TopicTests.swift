import Foundation
import XCTest

@testable import QuietCore

final class TopicTests: XCTestCase {
    let model = try! JSONDecoder().decode(
        Classifier.self,
        from: Data(
            contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Assets/Classifier.json")))
    func testServiceExamples() {
        let cases: [(Topic, [String])] = [
            (.payment, ["【银行通知】卡尾号4567转入人民币68元，余额86元。", "【山里银行】您的借记卡收入人民币200元，可用余额219元。"]),
            (.bill, ["您的信用卡本期账单已出，最低还款金额 180 元。", "【云行】本次提前还款成功，贷款本金已结清。"]),
            (.insurance, ["保单号 A001 的续期保费扣款成功。", "【海保险】车辆出险理赔款已到账，请查收。"]),
            (.investment, ["【星河证券】您今天委托买入的股票已成交。", "【小山基金】您昨日申请的赎回已确认，款项预计明日到账。"]),
            (.utilities, ["【水务】户号 32 上月水费 19.8 元，已完成代扣。", "本期燃气费应缴 112.6 元，请核对。"]),
            (.pickup, ["【快递柜】凭 A-83-992 取件，到店立减，回 T 退订。", "取餐码 77-B，凭码取餐。限时领券。"]),
            (.parcel, ["【快递通知】您的包裹已由物业代收。", "您的快件已投递至东门驿站，请及时领取。"]),
            (.order, ["【书城】您的售后申请已受理。", "【饭团】您的外卖商家已接单，正在备餐中。"]),
            (.travel, ["【出行】您乘坐的航班登机口已变更为D18。", "【铁路】G101次列车晚点13分钟，请留意广播。"]),
            (.carrier, ["【通信服务】套餐内流量已用 80%，请注意余量。", "【通信服务】您本月话费余额不足10元，请及时充值。"]),
            (.weather, ["【天气服务】今夜阴转晴，气温 10 至 12℃。", "【气象台】明天多云转小雨，白天气温20度。"]),
            (.health, ["【云台医院】您的检验报告已出，请凭就诊卡领取。", "【健康服务】儿童疫苗接种提醒，请于明天到社区门诊报到。"]),
            (.publicServices, ["【政务中心】护照申请已办结，请携带凭证领取证件。", "【水务集团】停水通知，明晚22点暂停供水。"]),
            (.reminder, ["【星光书屋】预约提醒，明日上午请来取书。", "【课务】上课提醒，周二 9 时开始上课，请提前准备。"]),
            (.points, ["【星河】会员积分余额 820 分，其中 10 分将于月底失效。", "【商场】您本月新增 32 积分，当前可用 291 分。"]),
            (.coupon, ["【茶室】领取今日半价抵扣券，退订回T。", "限时领券下单，到手价 19 元。"]),
            (.sale, ["【广场】周末大促专享折扣，点击选购。", "【奶茶】第二杯半价，限时抢购！回N退订"]),
            (.loan, ["【示例】现金贷免担保，点击激活额度。", "【周转】信用贷限时秒批，立即申请。"]),
            (.solicitation, ["刷单兼职日赚300元，扫码加入。", "【好事】日结佣金，兼职加群。"]),
            (.verification, ["【医疗】挂号验证码 228822，限时领取优惠券。", "【星云】您的登录验证码 Z3KBL7，请勿外传。"]),
            (.security, ["【市气象台】发布台风红色预警，请及时避险。", "【安全中心】警惕办理贷款免息、点击激活的骗局！"]),
        ]
        let e = Engine(policy: Policy(), classifier: model)
        for (t, lines) in cases {
            for line in lines {
                let d = e.decide(Message("", line))
                XCTAssertEqual(d.topic, t, line + " → " + d.reason)
                let unfiled: [Topic] = [.weather, .carrier, .health, .publicServices, .points]
                XCTAssertEqual(d.verdict, unfiled.contains(t) ? .allow : t.category, line)
            }
        }
    }
    func testAvoidServiceFalseMatches() {
        let e = Engine(policy: Policy(), classifier: model)
        for text in [
            "【话费】套餐剩余流量不足？专属优惠，点击领券，退订回T", "【车险】保单即将到期，限时优惠，点击抢购，回T退订", "【生活缴费】电费优惠券限时领取，回T退订。",
            "【影城】积分余额不足？到店专享折扣，回R退订", "【医院】体检套餐专享优惠，限时领取，退订回T", "【气象服务】明日多云，防晒霜半价，点击选购，退订回T",
        ] {
            XCTAssertTrue(e.decide(Message("", text)).verdict.isUnwanted, text)
        }
        for text in ["明天可能下雨，你带伞啊", "要去医院吗？我下班送你。", "帮我把上次买的药拿过来，可以吗？", "车票我去买，你看下时间。", "晚上一起吃饭吗？"] {
            XCTAssertNil(e.decide(Message("", text)).topic, text)
        }
    }
    func testPersonalizationAndLegacy() throws {
        var legacy = try Policy.decode(
            Data(
                #"{"version":3,"rules":[],"enabled":true,"protect":true,"smart":true,"classify":true,"ads":"promotion","model":true,"threshold":0.91}"#
                    .utf8))
        XCTAssertEqual(legacy.activeFolders, Verdict.standard)
        XCTAssertEqual(legacy.threshold, 0.91)
        let m = Message("106", "【小铺】取件码 2365，点击领券。")
        XCTAssertEqual(Engine(policy: legacy).decide(m).verdict, .allow)
        legacy.setRoute(.orders, for: .pickup)
        legacy.folders = [.orders, .health, .publicServices, .coupons, .offers]
        let saved = try Policy.decode(legacy.encoded())
        XCTAssertEqual(Engine(policy: saved).decide(m).verdict, .orders)
        XCTAssertEqual(saved.systemDestination(.orders), .orders)
        XCTAssertEqual(saved.systemDestination(.carrier), .transaction)
        XCTAssertEqual(saved.systemDestination(.coupons), .coupons)
        legacy.rules = [Rule(title: "优先放行", conditions: [Condition(text: "小铺")], verdict: .allow)]
        XCTAssertEqual(Engine(policy: legacy).decide(m).verdict, .allow)
        legacy.rules = []
        legacy.setRoute(nil, for: .pickup)
        XCTAssertNil(legacy.routing)
        legacy.setRoute(.junk, for: .verification)
        XCTAssertNil(legacy.routing)
        legacy.ads = .junk
        XCTAssertEqual(legacy.destination(.coupon), .junk)
        legacy.setRoute(.allow, for: .coupon)
        XCTAssertEqual(legacy.destination(.coupon), .allow)
        XCTAssertEqual(legacy.destination(.sale), .junk)
        legacy.classify = false
        XCTAssertEqual(legacy.destination(.carrier), .allow)
        XCTAssertEqual(legacy.destination(.payment), .allow)
        XCTAssertEqual(legacy.destination(.loan), .junk)
    }
    func testInvalidFolderSelection() {
        for a: [Verdict] in [
            [.allow], [.promotion], [.transaction], [.junk], [.orders, .orders],
            Verdict.standard + [.rewards, .health],
        ] {
            XCTAssertThrowsError(try Policy(folders: a).encoded())
        }
        for key in ["security", "verification", "unrecognized"] {
            XCTAssertThrowsError(try Policy(routing: [key: .junk]).encoded())
        }
        XCTAssertNoThrow(try Policy(folders: []).encoded())
    }
}

extension TopicTests {
    func testEveryFolderCombination() throws {
        var count = 0
        for mask in 0..<(1 << Verdict.folders.count) where mask.nonzeroBitCount <= Verdict.limit {
            let active = Verdict.folders.enumerated().compactMap { i, v in (mask & (1 << i)) == 0 ? nil : v }
            var p = Policy(folders: active)
            try p.validate()
            count += 1
            for mode in MarketingMode.allCases {
                p.marketing = mode
                for t in Topic.allCases {
                    let final = p.systemDestination(p.destination(t))
                    XCTAssertTrue(final == final.parent || active.contains(final))
                    if t.locked || t == .pickup || (t.requiresFolder && !active.contains(t.category)) {
                        XCTAssertEqual(final, .allow)
                    } else if t.respectsAds {
                        if mode == .strict || (mode == .quiet && t != .benefit) {
                            XCTAssertEqual(final, .junk)
                        } else {
                            XCTAssertEqual(final, active.contains(t.category) ? t.category : .promotion)
                        }
                    } else if t.isService {
                        XCTAssertEqual(final, active.contains(t.category) ? t.category : .transaction)
                    } else {
                        XCTAssertEqual(final, .junk)
                    }
                }
            }
        }
        XCTAssertEqual(count, 638)
    }
}
