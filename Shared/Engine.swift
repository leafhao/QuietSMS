import Foundation

struct Classifier: Decodable {
    let version: String
    let intercept: Double
    let train: Int
    struct Weight: Decodable {
        let idf: Double
        let coefficient: Double
        init(from decoder: Decoder) throws {
            var array = try decoder.unkeyedContainer()
            idf = try array.decode(Double.self)
            coefficient = try array.decode(Double.self)
        }
    }
    let weights: [String: Weight]
    static let bundled: Classifier? = {
        guard let path = Bundle.main.url(forResource: "Classifier", withExtension: "json"),
            let bytes = try? Data(contentsOf: path)
        else { return nil }
        return try? JSONDecoder().decode(Classifier.self, from: bytes)
    }()
    // Binary character 1/2/3-grams, IDF weights and L2 normalization as in train.py.
    func probability(_ message: Message) -> Double? {
        var chars = [Character]()
        for x in message.compact.unicodeScalars {
            switch x.value {
            case 48...57:
                if chars.last != "#" { chars.append("#") }
            case 97...122, 0x4e00...0x9fff: chars.append(Character(x))
            default: continue
            }
        }
        guard chars.count >= 5 else { return nil }
        var norm = 0.0
        var dot = 0.0
        var seen = Set<String>()
        for i in chars.indices {
            for j in 1...min(3, chars.count - i) {
                let key = String(chars[i..<(i + j)])
                if seen.insert(key).inserted, let w = weights[key] {
                    dot += w.idf * w.coefficient
                    norm += w.idf * w.idf
                }
            }
        }
        guard norm > 0 else { return nil }
        return 1 / (1 + exp(-intercept - dot / sqrt(norm)))
    }
}

struct Decision {
    let verdict: Verdict
    var reason: String
    var score: Double?
    var topic: Topic?
    var userHits = [String]()
    init(_ result: Verdict, _ reason: String, _ score: Double? = nil) {
        self.verdict = result
        self.reason = reason
        self.score = score
    }
}
struct Engine {
    let policy: Policy
    let classifier: Classifier?
    private let prepared: [Matching.Prepared]
    private let terms: [CategoryKeyword.Prepared]
    init(policy: Policy) {
        self.init(policy: policy, classifier: policy.enabled && policy.model ? .bundled : nil)
    }
    init(policy: Policy, classifier: Classifier?) {
        self.policy = policy
        self.classifier = classifier
        terms = CategoryKeyword.Prepared.list(policy.allKeywords)
        prepared = policy.rules.filter(\.enabled).map(Matching.Prepared.init)
    }
    func decide(_ m: Message, explain: Bool = false) -> Decision {
        guard policy.enabled else { return Decision(.allow, "已暂停过滤") }
        guard !m.oversized else { return Decision(.allow, "内容过长，保守放行") }
        let deadline = ProcessInfo.processInfo.systemUptime + 0.12
        var hits = [Rule]()
        do {
            for rule in prepared {
                if try Matching.matches(rule, m, until: deadline) {
                    hits.append(rule.rule)
                    if !explain { break }
                }
            }
        } catch {
            if hits.isEmpty { return Decision(.allow, "规则异常或匹配超时，保守放行") }
        }
        if let first = hits.first {
            var decision = Decision(first.verdict, "自定义 · " + first.title)
            decision.userHits = hits.map { $0.title + " → " + $0.verdict.title }
            return decision
        }
        let text = m.compact
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }
        func matches(_ pattern: String) -> Bool {
            text.range(of: pattern, options: .regularExpression) != nil
        }
        func route(_ t: Topic, _ why: String? = nil, _ score: Double? = nil) -> Decision {
            var d = Decision(policy.destination(t), why ?? ("场景识别 · " + t.title), score)
            d.topic = t
            if policy.routing?[t.rawValue] != nil && (!t.isService || policy.classify) {
                d.reason += " · 自定去向"
            }
            return d
        }
        if policy.protect {
            if matches(
                #"(验证码|校验码|动态码|安全码|动态密码|一次性密码|动态口令|verificationcode|otp|code).{0,10}[0-9]{4,8}|[0-9]{4,8}.{0,10}(验证码|校验码|isyour|动态口令)"#
            ) {
                return route(.verification, "重要短信 · 验证码")
            }
            if matches(#"(验证码|校验码|动态码|一次性密码|动态口令|verificationcode|otp)(是|为)?[:：-]?[a-z0-9]{4,8}(?![a-z0-9])"#)
                && has("登录", "登陆", "请勿", "注册", "有效", "校验", "验证身份", "一次性", "动态口令")
            {
                return route(.verification, "重要短信 · 验证码")
            }
            if matches(#"(取件码|取货码|自提码|取餐码|开柜码|提货码|提取码).{0,5}[a-z0-9-]{2,}"#) {
                return route(.pickup)
            }
            if has(
                "谨防", "警惕", "切勿点击", "不要轻信", "反诈", "安全预警", "风险提示", "紧急通知", "灾害预警", "地震预警", "地震速报", "防汛应急",
                "停课通知", "避险提醒", "紧急避险", "账户异常", "可疑交易", "挂失",
                "已冻结", "成功冻结", "解冻通知", "扣款失败", "航班取消", "航班延误", "航班已取消", "航班变更", "航班已延误", "已退订", "退订成功")
                || (has("预警", "紧急转移")
                    && has(
                        "暴雨", "雷电", "台风", "洪水", "高温", "暴雪", "冰雹", "气象", "山洪", "大风", "寒潮", "地质灾害", "龙卷", "雷暴",
                        "冰冻", "海啸", "大雾", "沙尘", "红色", "橙色", "黄色", "蓝色"))
            {
                return route(.security)
            }
            if has("预约成功", "挂号成功", "就诊提醒", "取消成功") {
                if let t = m.serviceTopic() { return route(t) }
                return Decision(.allow, "重要短信 · 服务通知")
            }
            if has("取件", "取货", "取餐", "自提", "开柜")
                && matches(#"(凭|取件凭证|取货号|取餐号|取件号|取件密码|提货号)[:：]?[a-z0-9-]{3,18}"#)
            {
                return route(.pickup)
            }
            if has("贷款", "提额", "授信", "借款", "信用卡")
                && has("未获批", "未通过", "审核失败", "已关闭", "申请被拒", "已拒绝", "申请已撤销", "申请已取消", "审核不通过")
            {
                return route(.security, "重要短信 · 申请结果")
            }
            if has(
                "还款日", "还款成功", "还款失败", "还款提醒", "本期应还", "账单已出", "扣款成功", "已扣款", "偿还本金", "还款已", "还款金额", "已结清",
                "消费支出",
                "退款成功", "资金变动", "缴费成功")
                || (has("余额不足") && !has("积分", "领券", "专享", "点击", "优惠", "限时", "折扣", "抢购", "退订"))
                || (has("还款") && has("请确保", "明日", "到期", "余额充足", "应还", "已还"))
            {
                let fallback: Topic = has("还款", "结清", "账单", "本期应还", "偿还本金") ? .bill : .payment
                return route(m.serviceTopic() ?? fallback)
            }
            if matches(#"(实付|实际支付|支付金额|已付|已扣除|实收):?(¥[0-9]+|[0-9]+(\.[0-9]{1,2})?元)"#)
                && has("已使用", "已抵扣", "本次", "订单", "交易", "消费")
            {
                return route(.payment, "重要短信 · 消费回执")
            }
            if has(
                "已签收", "已发货", "正在派送", "取件通知", "已揽收", "配送中", "已出票", "改签成功", "快递已", "订单已", "包裹已",
                "正在运输", "订单号为", "正在配送", "预订成功", "订票成功", "抢票成功", "正在出票", "已出库", "取票码") || m.isDeliveryUpdate
            {
                let fallback: Topic = has("出票", "订票", "抢票", "取票码", "改签", "预订成功") ? .travel : .order
                return route(m.serviceTopic() ?? fallback)
            }
        }
        if policy.protect && m.signature.isEmpty && text.count < 60
            && has("帮我", "你知道", "我们", "咱们", "一起", "你觉得", "你看") && has("吗", "么", "?", "是不是", "有没有", "能不能")
            && !has("http", "退订", "拒收")
        {
            return Decision(.allow, "重要短信 · 日常对话")
        }
        if !terms.isEmpty {
            var matched = [CategoryKeyword]()
            for term in terms {
                if !term.needle.isEmpty && text.range(of: term.needle, options: .literal) != nil {
                    matched.append(term.item)
                    if !explain { break }
                }
            }
            if let first = matched.first {
                var d = Decision(first.verdict, "分类关键词 · " + first.text)
                d.userHits = matched.map { $0.text + " → " + policy.path($0.verdict) }
                return d
            }
        }
        if policy.smart {
            let marketing = has(
                "优惠", "满减", "折扣", "低至", "秒杀", "大促", "立减", "领券", "福利", "补贴", "特惠", "促销", "特价", "红包", "好礼",
                "抢购",
                "免费领", "拼团", "到手价", "半价", "来访送", "预约鉴赏", "看房有礼", "样板间开放")
            let sales = has(
                "领券", "抢购", "领取", "点击", "进入商城", "戳", "速领", "限时", "仅剩", "手慢无", "最后一天", "限量", "到店", "进店", "选购",
                "专享")
            let optOut = matches(#"退[订定].{0,4}(回|复|发|t|n)|[回复发].{0,6}(退[订定]|拒收)|拒收.{0,5}(回|复|发)"#)
            if has("借款", "贷款", "备用金", "可借额度", "授信额度", "周转金", "信用贷", "现金贷", "预授信", "提额", "借钱")
                && has(
                    "激活", "待领取", "秒批", "无抵押", "免息", "免担保", "已批", "申请通道", "点此", "点击", "立即申请", "提额通道", "秒到",
                    "日息低")
            {
                return route(.loan)
            }
            if has("刷单", "日结", "稳赚不赔", "免费领取大奖", "带单群")
                && has("日赚", "加微", "兼职", "佣金", "加群", "高薪", "扫码", "点击", "收益")
            {
                return route(.solicitation)
            }
            if m.isIssuedCoupon { return route(.benefit) }
            if m.isCouponInvitation || (marketing && (sales || optOut))
                || (optOut && has("领取", "活动", "预售", "开业", "抢先", "抵用券", "兑换", "办理套餐", "新品", "上新"))
            {
                return route(m.commercialTopic(fromModel: false), "内置规则 · 营销与促销")
            }
        }
        if policy.classify || policy.protect {
            // Do not exempt a sales pitch merely for mentioning a bill, carrier or forecast.
            if !has(
                "限时抢购", "立即申领", "立即申请", "点击领取", "领取福利", "点击抢购", "优惠办理", "新客专享", "点击激活", "领券", "秒批", "限时特惠",
                "领取红包", "专属优惠", "点击订购", "立即订购", "低至", "点击办理", "立即领取", "领取优惠", "办卡有礼", "退订回", "回t退订"),
                let topic = m.serviceTopic()
            {
                // Ambiguous status words also occur in marketing. Only trust a weak
                // service match over a high model score when there is concrete evidence.
                let clear =
                    has(
                        "流量剩余", "套餐余量", "天气提醒", "电费通知", "停水通知", "预约提醒", "缴费提醒", "列车晚点", "业务办理成功", "交易成功",
                        "支付成功", "已入账", "挂号成功", "已受理", "已办结", "已出票", "已接单", "已到账", "应缴", "已缴", "已签收", "已承保",
                        "已确认", "缴费成功", "已充值", "充值成功", "已使用", "通话时长", "余额不足")
                    || (topic == .payment && has("尾号", "账户余额") && has("元", "人民币", "账单", "银行", "信用卡"))
                    || (topic == .weather && has("气温", "℃", "°c", "天气预报"))
                if !clear && policy.model, let p = classifier?.probability(m) {
                    if p >= policy.threshold {
                        return route(m.commercialTopic(fromModel: true), "离线模型 · 疑似营销", p)
                    }
                    return route(topic, nil, p)
                }
                return route(topic)
            }
        }
        if policy.model {
            guard let classifier else { return Decision(.allow, "模型不可用，保守放行") }
            if let p = classifier.probability(m) {
                return p >= policy.threshold
                    ? route(m.commercialTopic(fromModel: true), "离线模型 · 疑似营销", p)
                    : Decision(.allow, "未达到营销阈值", p)
            }
        }
        return Decision(.allow, "未命中，默认放行")
    }
}
