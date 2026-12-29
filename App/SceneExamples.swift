import Foundation

extension Topic {
    var sampleText: String {
        switch self {
        case .payment: return "【云海银行】尾号 0321 的借记卡转入 680 元，账户余额 921 元。"
        case .bill: return "【云海银行】您的贷款将于明日还款，请确保账户余额充足。"
        case .insurance: return "【青山保险】您的理赔申请已受理，可在服务中心查询理赔进度。"
        case .investment: return "【明月基金】您申购的基金份额已确认，请核对交易记录。"
        case .utilities: return "【远山供电】您本月应缴电费 82.31 元，请于 25 日前缴费。"
        case .pickup: return "【云海商场】取件码 1234，取件后可领优惠券。"
        case .parcel: return "【山河速递】包裹已到达分拨中心，正在运输。"
        case .order: return "【云海商场】您的订单已发货，预计明日送达。"
        case .travel: return "【城际出行】您订购的车票已出票，检票口为 A3。"
        case .carrier: return "【运营服务】业务办理成功，本月流量剩余 3GB。"
        case .weather: return "【云海气象台】明日天气预报，多云转晴，气温 12 至 18℃。"
        case .health: return "【云海医院】眼科挂号成功，周三上午请提前 15 分钟取号。"
        case .publicServices: return "【云海政务】您的居住证申请已受理，可在办件进度中查看。"
        case .reminder: return "【星桥】会议提醒，周四下午三点在二楼报告厅开会。"
        case .points: return "【星野会员】本次获得积分 68 分，当前积分余额 316 分。"
        case .benefit: return "【云海商场】你的 20 元抵扣券已到账，可在卡包查看，有效期至本月底。"
        case .coupon: return "【云海商场】限时优惠，领券下单，回T退订。"
        case .sale: return "【远山】老会员专属折扣，戳此领取，拒收请回R。"
        case .advertising: return "【星港】城南核心商圈沿街现铺，首付两成，诚邀莅临品鉴，详询售楼中心。"
        case .loan: return "【山岚】备用金已获批，立即点击激活，回T退订。"
        case .solicitation: return "【同城】高薪兼职日结，在家日赚300元，加群报名。"
        case .verification: return "【云海银行】您的验证码 398216，有效期 5 分钟。切勿转发。"
        case .security: return "【气象台】发布暴雨橙色预警，请远离河道，注意安全。"
        }
    }
    var sample: Example {
        let sender: String
        switch self {
        case .carrier: sender = "10086"
        case .payment, .bill, .verification: sender = "10690001"
        case .order, .coupon, .pickup: sender = "10680002"
        default: sender = "10680055"
        }
        return Example(sender: sender, body: sampleText, expected: Policy().baseline(self))
    }
}
