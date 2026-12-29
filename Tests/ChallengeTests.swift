import Foundation
import XCTest

@testable import QuietCore

// Frozen, manually written probes outside the template generator. Now used as development regression checks.
final class ChallengeTests: XCTestCase {
    func testAdditionalExamples() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let model = try JSONDecoder().decode(
            Classifier.self, from: Data(contentsOf: root.appendingPathComponent("Assets/Classifier.json")))
        let normal = [
            "【双屿】您正在办理提前结清贷款，验证码908713，请勿告诉他人。",
            "【示例快递】你好，件放门口了，回来拿一下。",
            "【车行】您本次保养已使用 80 元优惠券，实付 230 元。回T退订",
            "本月电费应付112.38元，已开通代扣，本月25号前请备足款项。",
            "【政务服务】申报材料已收悉，预计 1 至 3 个工作日办结。",
            "【示例银行】您于19:20在便利店消费38.60元，可用额度17729元。",
            "您预订的 2 月 8 日列车运行时刻调整，请核对新的检票时间。",
            "【出行服务】您的机票退改签申请已通过，退款将在3个工作日内原路返回。",
            "【校务通】周五因雨改为室内训练，请家长按时接送。回复1确认，退订请回复T。",
            "【示例运营商】您刚刚成功退订了畅享包，次月起生效。",
            "【城市反诈】遇到邀请您做兼职领取佣金的陌生人，请不要轻信！",
            "【快递】凭 A3-19-812 至菜鸟驿站取件，请在明晚前领取。",
            "【天气】强对流蓝色预警，今晚请远离广告牌和临时搭建物。",
            "请帮我看一下那个优惠活动，今天是不是最后一天？",
            "【示例医院】您已预约儿科门诊，签到码为9012，请提前15分钟候诊。",
            "Your one-time code is 705914. Never share it.",
        ]
        let marketing = [
            "【AI学堂】0元试听英语，明晚8点开课，赠测评大礼包，回复Y报名",
            "【新物】周年限时特惠，点击查看你的专属折扣，拒收回R",
            "【速贷】资金周转？授信额度 80000，点击链接领取。回T退订",
            "【鲜果】满 59 减 28，限今日！去看看，退订回T",
            "【山海】会员福利已到账，优惠券请于今晚前领取，逾期作废",
            "【惠民】你的专属备用金待激活，免息期一个月。",
            "【午茶】周三咖啡第二杯半价，带朋友一起来吧！回N退订",
            "【新城公馆】核心地段稀缺洋房，来访送油，欢迎预约鉴赏，拒收回R",
            "【预订】直播间上新，全场低至 3 折，点击选购，退订回 T",
            "【同城】招募兼职，每天只要半小时，日结，私聊加群。",
            "【小铺】特价返场最后一天，超值礼包等您带走！",
            "【红利】您有12.8元现金红包待领取，即刻前往钱包提现。拒收请回复R",
            "【餐饮】新品尝鲜价9块9，进小程序下单，退订回T",
            "【车讯】新车限时优惠3万，到店试驾送礼。",
            "【好物】领 券 立 减 ３００ 元，限时秒杀，回Ｔ退订",
            "【福利社】中奖啦，领取大奖加微信，回复1立即兑换。",
        ]
        let engine = Engine(policy: Policy(), classifier: model)
        for (index, group) in [normal, marketing].enumerated() {
            let answers = group.map { engine.decide(Message("1069988", $0)).verdict }
            print("challenge", answers.map(\.rawValue).joined(separator: ","))
            XCTAssertEqual(answers.count, 16)
            for (i, result) in answers.enumerated() {
                XCTAssertEqual(result.isUnwanted, index == 1, group[i])
            }
        }
    }
}
