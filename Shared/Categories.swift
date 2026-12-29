import Foundation

// Only five named subfolders can be advertised at a time. An unselected
// destination is still meaningful locally and retains the correct iOS parent.
extension Verdict {
    static let transactions: [Self] = [
        .finance, .orders, .carrier, .weather, .service, .health, .publicServices, .rewards,
    ]
    static let specials: [Self] = [.offers, .coupons]
    static let folders = transactions + specials
    static let limit = 5
    static let standard: [Self] = [.finance, .orders, .service, .coupons]
    var systemTitle: String { self == .promotion ? "推广信息" : title }
    var isPromotion: Bool { self == .promotion || Self.specials.contains(self) }
    var isUnwanted: Bool { isPromotion || self == .junk }
    var parent: Self {
        if Self.transactions.contains(self) { return .transaction }
        if Self.specials.contains(self) { return .promotion }
        return self
    }
}

enum Topic: String, CaseIterable, Identifiable {
    case payment, bill, insurance, investment, utilities
    case pickup, parcel, order, travel
    case carrier, weather, health, publicServices, reminder, points
    case benefit, coupon, sale, advertising, loan, solicitation
    case verification, security
    var id: String { rawValue }
    var locked: Bool { self == .verification || self == .security }
    var respectsAds: Bool { self == .benefit || self == .coupon || self == .sale || self == .advertising }
    var isService: Bool { !locked && !category.isUnwanted }
    var details: (String, Verdict) {
        switch self {
        case .payment: return ("银行收支", .finance)
        case .bill: return ("账单与还款", .finance)
        case .insurance: return ("保险与理赔", .finance)
        case .investment: return ("理财与证券", .finance)
        case .utilities: return ("水电燃气", .finance)
        case .pickup: return ("取件与取餐码", .allow)
        case .parcel: return ("快递物流", .orders)
        case .order: return ("订单与售后", .orders)
        case .travel: return ("出行与票务", .orders)
        case .carrier: return ("话费与流量", .carrier)
        case .weather: return ("天气预报", .weather)
        case .health: return ("挂号与就诊", .health)
        case .publicServices: return ("政务与公共服务", .publicServices)
        case .reminder: return ("预约与日程", .service)
        case .points: return ("会员积分", .rewards)
        case .benefit: return ("已到账与临期券", .coupons)
        case .coupon: return ("领券广告", .offers)
        case .sale: return ("商家促销", .offers)
        case .advertising: return ("其他营销", .promotion)
        case .loan: return ("借贷招揽", .junk)
        case .solicitation: return ("高风险招揽", .junk)
        case .verification: return ("验证码", .allow)
        case .security: return ("安全与紧急通知", .allow)
        }
    }
    var title: String { details.0 }
    var category: Verdict { details.1 }
    // These are optional service folders. Without an explicit choice, keep
    // the message out of Transactions altogether, including its parent.
    var requiresFolder: Bool {
        switch self {
        case .carrier, .weather, .health, .publicServices, .points: return true
        default: return false
        }
    }
}

extension Policy {
    var activeFolders: [Verdict] { folders ?? Verdict.standard }
    func systemDestination(_ v: Verdict) -> Verdict {
        activeFolders.contains(v) ? v : v.parent
    }
    func path(_ v: Verdict) -> String {
        let destination = systemDestination(v)
        if destination != destination.parent {
            return destination.parent.systemTitle + " › " + destination.title
        }
        return destination.systemTitle
    }
    func baseline(_ t: Topic) -> Verdict {
        if t.requiresFolder && !activeFolders.contains(t.category) { return .allow }
        if t == .benefit && marketing == .quiet { return .coupons }
        return t.respectsAds && ads == .junk ? .junk : t.category
    }
    func destination(_ t: Topic) -> Verdict {
        if t.locked || (t.isService && !classify) { return .allow }
        return routing?[t.rawValue] ?? baseline(t)
    }
    mutating func setRoute(_ destination: Verdict?, for t: Topic) {
        guard !t.locked else { return }
        var next = routing ?? [:]
        next[t.rawValue] = destination
        routing = next.isEmpty ? nil : next
    }
    func validateCategories() throws {
        guard activeFolders.count <= Verdict.limit, Set(activeFolders).count == activeFolders.count,
            activeFolders.allSatisfy(Verdict.folders.contains)
        else { throw Problem("系统子分类最多 5 个，不能重复。") }
        for name in (routing ?? [:]).keys {
            guard let t = Topic(rawValue: name), !t.locked else { throw Problem("该场景不支持修改去向。") }
        }
    }
}

enum MarketingMode: String, Identifiable, CaseIterable {
    case standard, quiet, strict
    var id: String { rawValue }
    var title: String {
        switch self {
        case .standard: return "标准"
        case .quiet: return "少打扰"
        case .strict: return "严格"
        }
    }
    var explanation: String {
        switch self {
        case .standard: return "营销归推广。目录中选了优惠券时，已到账和临期券会单独列出。"
        case .quiet: return "保留已到账和临期券，其余营销归垃圾。"
        case .strict: return "所有判为营销的短信都归垃圾，包括已到账的优惠券。"
        }
    }
}

extension Policy {
    // Existing v3 exports use only ads. Derive the mode so their behavior survives an upgrade.
    var marketing: MarketingMode {
        get { ads == .promotion ? .standard : (keepIssuedCoupons == true ? .quiet : .strict) }
        set {
            ads = newValue == .standard ? .promotion : .junk
            keepIssuedCoupons = newValue == .quiet ? true : nil
        }
    }
}
