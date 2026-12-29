import Foundation
import XCTest

@testable import QuietCore

final class KeywordTests: XCTestCase {
    func decide(_ policy: Policy, _ s: String, explain: Bool = false) -> Decision {
        Engine(policy: policy, classifier: nil).decide(Message("106", s), explain: explain)
    }
    func testCouponIntents() throws {
        let p = Policy()
        for s in ["您的30元代金券待领取", "今晚前领取电影券，有效期至本月底", "优惠券已到账，立即领取", "点此领取打车券"] {
            XCTAssertEqual(decide(p, s).topic, .coupon, s)
        }
        for s in [
            "您的代金券已放入卡包，请及时使用。", "20元优惠券已到账，立即使用，退订回T", "您有一张打车券将于12月31日到期。", "【咖啡店】折扣券领取成功！", "您的优惠券即将失效。",
            "代金券已送达您的账户", "您有一张电影券3天后过期",
        ] {
            XCTAssertEqual(decide(p, s).topic, .benefit, s)
        }
        for s in [
            "您的优惠券已到账？点击领取，回T退订", "点击领券，优惠券领取后即将过期", "免费优惠券将于明天开抢", "消费已使用优惠券，实付20元", "代金券已失效", "证券分红已到账",
            "优惠券已核销", "10元优惠券待领取，有效期至今天", "优惠券即将到期，限时领取", "现金券领取资格已到账，点击领取",
        ] {
            XCTAssertFalse(Message("", s).isIssuedCoupon, s)
        }
        XCTAssertEqual(decide(p, "包裹已放入楼下快递柜，退订回T").topic, .parcel)
        XCTAssertEqual(decide(p, "您的外卖已送达，优惠券已到账").topic, .parcel)
        XCTAssertEqual(decide(p, "【商城】验证码 4231，现金券已到账").topic, .verification)
    }
    func testUpgradeAndResetCustomCouponDestination() throws {
        let bytes = Data(
            #"{"version":3,"rules":[],"enabled":true,"protect":true,"smart":true,"classify":true,"ads":"junk","model":true,"threshold":0.92,"folders":["orders","coupons","offers"],"routing":{"coupon":"allow","pickup":"orders"}}"#
                .utf8)
        var p = try Policy.decode(bytes)
        XCTAssertEqual(p.destination(.coupon), .allow)
        XCTAssertEqual(p.destination(.benefit), .allow)
        XCTAssertEqual(p.destination(.pickup), .orders)
        XCTAssertEqual(p.marketing, .strict)
        XCTAssertEqual(p.activeFolders, [.orders, .coupons, .offers])
        p.setRoute(nil, for: .benefit)
        let saved = try Policy.decode(p.encoded())
        XCTAssertEqual(saved.destination(.coupon), .allow)
        XCTAssertEqual(saved.destination(.benefit), .junk)
        XCTAssertEqual(saved.threshold, 0.92)
    }

    func testMarketingModes() throws {
        var p = Policy()
        let issued = "您有一张满减券即将到期，请使用。"
        let ad = "领券下单立减，限时特惠！退订回T"
        for m in MarketingMode.allCases {
            p.marketing = m
            let r = try Policy.decode(p.encoded())
            XCTAssertEqual(r.marketing, m)
            XCTAssertEqual(r.systemDestination(decide(r, issued).verdict), m == .strict ? .junk : .coupons)
            XCTAssertEqual(r.systemDestination(decide(r, ad).verdict), m == .standard ? .promotion : .junk)
            XCTAssertEqual(r.destination(.advertising), m == .standard ? .promotion : .junk)
            XCTAssertEqual(r.destination(.loan), .junk)
        }
        p.setRoute(.allow, for: .coupon)
        XCTAssertEqual(decide(p, ad).verdict, .allow)
        p.marketing = .standard
        p.folders = []
        XCTAssertEqual(p.systemDestination(decide(p, issued).verdict), .promotion)
        XCTAssertEqual(try Policy.decode(Policy(ads: .junk).encoded()).marketing, .strict)
    }
    func testAtomicImportAndNormalization() throws {
        let original = Policy()
        let p = try original.addingKeywords(" 地库停车，ＰＡＲＫ 、 park;快 车\n卡包", to: .finance)
        XCTAssertEqual(p.allKeywords.count, 4)
        XCTAssertThrowsError(try p.addingKeywords("ｐ ａ ｒ ｋ", to: .finance))
        XCTAssertThrowsError(try p.addingKeywords("火车票，快车", to: .orders))
        XCTAssertThrowsError(try p.addingKeywords("；,  ", to: .orders))
        XCTAssertThrowsError(try p.addingKeywords(String(repeating: "A", count: 65), to: .orders))
        XCTAssertThrowsError(try Policy(keywords: p.allKeywords + p.allKeywords).encoded())
        var r = try Policy.decode(p.encoded())
        XCTAssertEqual(r, p)
        XCTAssertEqual(decide(r, "【park】停车费").verdict, .finance)
        for item in p.allKeywords { r.removeKeyword(item) }
        XCTAssertEqual(r, original)
        let full = try original.addingKeywords(
            (1...300).map { "词条" + String($0) }.joined(separator: ","), to: .orders)
        XCTAssertThrowsError(try full.addingKeywords("超额", to: .allow))
        XCTAssertEqual(decide(full, "词条300").reason, "分类关键词 · 词条300")
    }
    func testPriorityAndProtectedMessages() throws {
        var p = try Policy().addingKeywords("停车", to: .orders).addingKeywords("星云停车", to: .finance)
        XCTAssertEqual(decide(p, "星云停车通知").verdict, .finance)
        p = try p.addingKeywords("星云", to: .junk)
        XCTAssertEqual(decide(p, "星云停车通知").verdict, .junk)
        for s in ["【星云】验证码 123456", "【星云】取件码 12988", "【星云】台风红色预警"] {
            XCTAssertEqual(decide(p, s).verdict, .allow, s)
        }
        p = try p.addingKeywords("会员", to: .allow)
        let d = decide(p, "星云停车会员", explain: true)
        XCTAssertEqual(d.userHits.count, 4)
        XCTAssertEqual(d.verdict, .allow)
        XCTAssertEqual(d.verdict, decide(p, "星云停车会员").verdict)
        p.rules = [Rule(title: "停车费", conditions: [Condition(text: "星云")], verdict: .service)]
        XCTAssertEqual(decide(p, "星云停车会员").verdict, .service)
        p.enabled = false
        XCTAssertEqual(decide(p, "星云停车").verdict, .allow)
    }
}
