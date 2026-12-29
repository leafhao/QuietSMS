import IdentityLookup

#if VERIFY_FILTER
    @testable import QuietSMS
#endif

final class MessageFilterExtension: ILMessageFilterExtension, ILMessageFilterQueryHandling,
    ILMessageFilterCapabilitiesQueryHandling
{
    func handle(
        _ request: ILMessageFilterCapabilitiesQueryRequest, context: ILMessageFilterExtensionContext,
        completion: @escaping (ILMessageFilterCapabilitiesQueryResponse) -> Void
    ) {
        completion(Self.capabilities(policy: (try? Vault.load()) ?? Policy()))
    }
    static func capabilities(policy: Policy = Policy()) -> ILMessageFilterCapabilitiesQueryResponse {
        let response = ILMessageFilterCapabilitiesQueryResponse()
        response.transactionalSubActions = policy.activeFolders.filter { $0.parent == .transaction }.map(
            subAction)
        response.promotionalSubActions = policy.activeFolders.filter { $0.parent == .promotion }.map(
            subAction)
        return response
    }
    private static func subAction(_ verdict: Verdict) -> ILMessageFilterSubAction {
        switch verdict {
        case .finance: return .transactionalFinance
        case .orders: return .transactionalOrders
        case .service: return .transactionalReminders
        case .carrier: return .transactionalCarrier
        case .weather: return .transactionalWeather
        case .health: return .transactionalHealth
        case .publicServices: return .transactionalPublicServices
        case .rewards: return .transactionalRewards
        case .offers: return .promotionalOffers
        case .coupons: return .promotionalCoupons
        case .allow, .junk, .promotion, .transaction: return .none
        }
    }
    func handle(
        _ request: ILMessageFilterQueryRequest, context: ILMessageFilterExtensionContext,
        completion: @escaping (ILMessageFilterQueryResponse) -> Void
    ) {
        completion(Self.classify(sender: request.sender, body: request.messageBody))
    }
    static func classify(sender: String?, body: String?, read: () throws -> Policy? = Vault.load)
        -> ILMessageFilterQueryResponse
    {
        let response = ILMessageFilterQueryResponse()
        response.action = .allow
        let policy: Policy
        do { policy = try read() ?? Policy() } catch { return response }
        guard policy.enabled else { return response }
        let input = Message(sender ?? "", body ?? "")
        let destination = policy.systemDestination(Engine(policy: policy).decide(input).verdict)
        switch destination.parent {
        case .allow: break
        case .junk: response.action = .junk
        case .promotion: response.action = .promotion
        case .transaction: response.action = .transaction
        default: return response
        }
        response.subAction = subAction(destination)
        return response
    }
}
