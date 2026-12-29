import IdentityLookup
import XCTest

@testable import QuietSMS

final class FilterTests: XCTestCase {
    func testResponses() throws {
        let caps = MessageFilterExtension.capabilities()
        let inputs: [(String, ILMessageFilterAction, ILMessageFilterSubAction)] = [
            ("【清风】登录验证码 112233，优惠抢购", .allow, .none),
            ("【雁山】贷款秒批免担保，速来申请", .junk, .none),
            ("领券立减，限时特惠，退订回T", .promotion, .none),
            (Topic.benefit.sampleText, .promotion, .promotionalCoupons),
            ("到店专享折扣，限时抢购，回T退订", .promotion, .none),
            ("会议提醒，下午两点开会。", .transaction, .transactionalReminders),
            ("账户还款成功", .transaction, .transactionalFinance),
            ("您的订单已发货", .transaction, .transactionalOrders),
            ("流量剩余30MB", .allow, .none),
            (Topic.weather.sampleText, .allow, .none), (Topic.health.sampleText, .allow, .none),
            (Topic.publicServices.sampleText, .allow, .none), (Topic.points.sampleText, .allow, .none),
            (Topic.security.sampleText, .allow, .none),
        ]
        for (body, action, sub) in inputs {
            let r = MessageFilterExtension.classify(sender: nil, body: body, read: { nil })
            XCTAssertEqual(r.action, action)
            XCTAssertEqual(r.subAction, sub)
            if action == .transaction { XCTAssertTrue(caps.transactionalSubActions.contains(sub)) }
            if action == .promotion && sub != .none {
                XCTAssertTrue(caps.promotionalSubActions.contains(sub))
            }
        }
        XCTAssertEqual(MessageFilterExtension.classify(sender: nil, body: nil, read: { nil }).action, .allow)
        XCTAssertEqual(
            MessageFilterExtension.classify(sender: nil, body: inputs[1].0, read: { throw Problem("读失败") })
                .action,
            .allow)
        XCTAssertEqual(
            MessageFilterExtension.classify(sender: nil, body: inputs[1].0, read: { Policy(enabled: false) })
                .action, .allow)
        XCTAssertEqual(Classifier.bundled?.train, 154617)
        for example in Example.demo {
            XCTAssertEqual(
                Engine(policy: Policy()).decide(example.message).verdict, example.expected, example.body)
        }
    }
    func testSelectableFoldersAndParents() throws {
        let mappings: [(Verdict, ILMessageFilterSubAction)] = [
            (.finance, .transactionalFinance), (.orders, .transactionalOrders),
            (.service, .transactionalReminders), (.carrier, .transactionalCarrier),
            (.weather, .transactionalWeather), (.rewards, .transactionalRewards),
            (.health, .transactionalHealth), (.publicServices, .transactionalPublicServices),
            (.offers, .promotionalOffers), (.coupons, .promotionalCoupons),
        ]
        for (choice, sub) in mappings {
            let rule = Rule(title: "route", conditions: [Condition(text: "选择分类")], verdict: choice)
            for on in [true, false] {
                let p = Policy(rules: [rule], folders: on ? [choice] : [])
                let cap = MessageFilterExtension.capabilities(policy: p)
                let category = choice.isPromotion ? cap.promotionalSubActions : cap.transactionalSubActions
                XCTAssertEqual(category, on ? [sub] : [])
                let response = MessageFilterExtension.classify(sender: nil, body: "选择分类", read: { p })
                XCTAssertEqual(response.action, choice.isPromotion ? .promotion : .transaction)
                XCTAssertEqual(response.subAction, on ? sub : .none)
            }
        }
        let p = Policy(folders: [.finance, .orders, .rewards, .coupons, .offers])
        let caps = MessageFilterExtension.capabilities(policy: p)
        XCTAssertEqual(caps.transactionalSubActions.count + caps.promotionalSubActions.count, 5)
        XCTAssertEqual(
            MessageFilterExtension.classify(sender: nil, body: Topic.benefit.sampleText, read: { p })
                .subAction, .promotionalCoupons)
        XCTAssertEqual(
            MessageFilterExtension.classify(sender: nil, body: Topic.carrier.sampleText, read: { p })
                .subAction, .none)
    }
    func testEachTopicHasWorkingPreview() throws {
        let e = Engine(policy: Policy())
        for t in Topic.allCases {
            XCTAssertEqual(e.decide(t.sample.message).topic, t, t.title)
        }
        XCTAssertEqual(Example.distinct(Example.demo).count, 26)
    }
    func testProtectedSettingsAndImport() throws {
        #if targetEnvironment(simulator)
            guard Vault.query[kSecAttrAccount as String] as? String == "simulator-unit-test" else {
                XCTFail("Test must use a dedicated keychain item")
                return
            }
            let rule = Rule(
                title: "示例号码",
                conditions: [Condition(field: .sender, op: .equals, text: "+86 138-0000-0101")],
                verdict: .junk)
            var policy = Policy(rules: [rule])
            try Vault.save(policy)
            defer { try? Vault.save(Policy()) }
            XCTAssertEqual(try Vault.load(), policy)
            let sender = "13800000101"
            XCTAssertEqual(MessageFilterExtension.classify(sender: sender, body: nil).action, .junk)
            let snapshot = try policy.encoded()
            policy.rules[0].enabled = false
            try Vault.save(policy)
            XCTAssertEqual(MessageFilterExtension.classify(sender: sender, body: nil).action, .allow)
            try Vault.save(Policy.decode(snapshot))
            XCTAssertEqual(MessageFilterExtension.classify(sender: sender, body: nil).action, .junk)
            XCTAssertThrowsError(try Vault.save(Policy(rules: [Rule()])))
            XCTAssertEqual(MessageFilterExtension.classify(sender: sender, body: nil).action, .junk)
            let large = Policy(
                rules: (0..<150).map { Rule(title: "测试\($0)", conditions: [Condition(text: "省钱\($0)")]) })
            var custom = try Policy().addingKeywords("星网停车", to: .finance)
            custom.marketing = .quiet
            try Vault.save(custom)
            XCTAssertEqual(try Vault.load(), custom)
            XCTAssertEqual(
                MessageFilterExtension.classify(sender: sender, body: "星网停车通知").subAction,
                .transactionalFinance)
            XCTAssertEqual(
                MessageFilterExtension.classify(sender: sender, body: Topic.coupon.sampleText).action, .junk)
            XCTAssertEqual(
                MessageFilterExtension.classify(sender: sender, body: Topic.benefit.sampleText).subAction,
                .promotionalCoupons)
            try Vault.save(large)
            XCTAssertEqual(try Vault.load(), large)
            XCTAssertEqual(MessageFilterExtension.classify(sender: sender, body: "省钱149").action, .promotion)
        #endif
    }
    func testColdDecision() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "Classifier", withExtension: "json"))
        let m = Message("10600001", "本周小店特卖，来看看我们的周末清仓好物")
        let start = ProcessInfo.processInfo.systemUptime
        let model = try JSONDecoder().decode(Classifier.self, from: Data(contentsOf: url))
        XCTAssertNotNil(model.probability(m))
        print(
            "iOS Simulator model load + inference ms", 1000 * (ProcessInfo.processInfo.systemUptime - start))
    }
}

extension FilterTests {
    func testDefaultInboxSplitAndOldPreferences() throws {
        let snapshot = Data(
            #"{"version":3,"rules":[],"enabled":true,"protect":true,"smart":true,"classify":true,"ads":"promotion","model":true,"threshold":0.92}"#
                .utf8)
        var policy = try Policy.decode(snapshot)
        XCTAssertEqual(policy.threshold, 0.92)
        XCTAssertNil(policy.folders)
        let caps = MessageFilterExtension.capabilities(policy: policy)
        XCTAssertEqual(
            caps.transactionalSubActions,
            [.transactionalFinance, .transactionalOrders, .transactionalReminders])
        XCTAssertEqual(caps.promotionalSubActions, [.promotionalCoupons])
        let optional: [(Topic, Verdict, ILMessageFilterSubAction)] = [
            (.carrier, .carrier, .transactionalCarrier), (.weather, .weather, .transactionalWeather),
            (.health, .health, .transactionalHealth),
            (.publicServices, .publicServices, .transactionalPublicServices),
            (.points, .rewards, .transactionalRewards),
        ]
        for (topic, folder, sub) in optional {
            func evaluate(_ p: Policy) -> ILMessageFilterQueryResponse {
                MessageFilterExtension.classify(
                    sender: topic.sample.sender, body: topic.sampleText, read: { p })
            }
            policy.folders = nil
            XCTAssertEqual(evaluate(policy).action, .allow, topic.title)
            XCTAssertEqual(evaluate(policy).subAction, .none, topic.title)
            policy.folders = [.orders, folder]
            let persisted = try Policy.decode(policy.encoded())
            XCTAssertEqual(evaluate(persisted).subAction, sub, topic.title)
            XCTAssertEqual(evaluate(persisted).action, .transaction, topic.title)
            policy.setRoute(.allow, for: topic)
            XCTAssertEqual(evaluate(policy).action, .allow)
            policy.folders = nil
            policy.setRoute(.service, for: topic)
            XCTAssertEqual(evaluate(try Policy.decode(policy.encoded())).subAction, .transactionalReminders)
            policy.setRoute(nil, for: topic)
            XCTAssertEqual(evaluate(policy).action, .allow)
        }
    }
}

extension FilterTests {
    func testMarketingAndServiceDestinationsTogether() {
        var policy = Policy()
        for mode in MarketingMode.allCases {
            policy.marketing = mode
            for t in Topic.allCases {
                let item = t.sample
                let result = MessageFilterExtension.classify(
                    sender: item.sender, body: item.body, read: { policy })
                switch t {
                case .verification, .security, .pickup, .points, .carrier, .weather, .health, .publicServices:
                    XCTAssertEqual(result.action, .allow, t.title)
                case .payment, .bill, .insurance, .investment, .utilities, .parcel, .order, .travel,
                    .reminder:
                    XCTAssertEqual(result.action, .transaction, t.title)
                    XCTAssertNotEqual(result.subAction, .none, t.title)
                    continue
                case .loan, .solicitation:
                    XCTAssertEqual(result.action, .junk, t.title)
                case .benefit:
                    XCTAssertEqual(result.action, mode == .strict ? .junk : .promotion, t.title)
                    XCTAssertEqual(result.subAction, mode == .strict ? .none : .promotionalCoupons, t.title)
                    continue
                case .sale, .coupon, .advertising:
                    XCTAssertEqual(result.action, mode == .standard ? .promotion : .junk, t.title)
                }
                XCTAssertEqual(result.subAction, .none, t.title)
            }
        }
    }
}

#if targetEnvironment(simulator)
    extension FilterTests {
        func testPhoneVault() throws {
            let old = try CallVault.read()
            let original = try PhoneSeed.load()
            let policies = try Vault.load()
            var config = CallConfig()
            let baseline = try CallDirectory(config.entries(seed: original))
            let copy = try baseline.packed()
            defer { try? CallVault.write(old ?? copy) }
            try CallVault.write(copy)
            XCTAssertEqual(try CallVault.load(), baseline)
            XCTAssertEqual(baseline.marks.count, 1511)
            config.rules = [CallRule(input: "138000000**"), CallRule(input: "13800000001", action: .allow)]
            let local = try CallDirectory(config.entries(seed: original))
            try CallVault.write(local.packed())
            XCTAssertEqual(try CallVault.load().blocks.count, 99)
            XCTAssertEqual(try Vault.load(), policies)
            let paused = CallDirectory([])
            try CallVault.write(paused.packed())
            XCTAssertEqual(try CallVault.load(), paused)
        }
    }

    extension FilterTests {
        @MainActor func testPhoneImportAndRecovery() async throws {
            let phone = PhoneStore()
            XCTAssertTrue(phone.ready, phone.problem ?? "")
            XCTAssertTrue(phone.apply(CallConfig(), clear: true))
            while phone.busy { await Task.yield() }
            let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".csv")
            defer { try? FileManager.default.removeItem(at: url) }
            try Data("号码,标签\n13800000001,合成样本".utf8).write(to: url)
            phone.loadFeed(file: url)
            while phone.busy { await Task.yield() }
            let draft = try XCTUnwrap(phone.preview, phone.checkResult)
            XCTAssertEqual(draft.added, 1)
            XCTAssertEqual(try CallVault.load().marks.count, 1511)
            phone.change { $0.data = draft.data }
            while phone.busy { await Task.yield() }
            let reload = PhoneStore()
            XCTAssertEqual(try CallVault.load().marks.count, 1512)
            XCTAssertEqual(reload.config.data.imports.count, 1)
            let before = try XCTUnwrap(reload.book.previousData)
            reload.change { $0.data = before }
            while reload.busy { await Task.yield() }
            XCTAssertEqual(try CallVault.load().marks.count, 1511)
            let sms = try Vault.load()
            reload.change { $0.rules = [CallRule(input: "138000000**")] }
            while reload.busy { await Task.yield() }
            XCTAssertEqual(try CallVault.load().blocks.count, 100)
            reload.change { $0.paused = true }
            while reload.busy { await Task.yield() }
            XCTAssertEqual(try CallVault.load(), CallDirectory([]))
            XCTAssertTrue(reload.apply(CallConfig(), clear: true))
            while reload.busy { await Task.yield() }
            XCTAssertNil(reload.book.previousData)
            XCTAssertEqual(try Vault.load(), sms)
        }
    }
#endif

#if targetEnvironment(simulator)
    extension FilterTests {
        @MainActor func testSeparateResetAndPausedUpdates() async throws {
            let phone = PhoneStore()
            let oldSMS = try Vault.load() ?? Policy()
            defer { try? Vault.save(oldSMS) }
            var sms = Policy(enabled: false)
            sms.rules = [Rule(title: "独立短信", conditions: [Condition(text: "样例")])]
            try Vault.save(sms)
            var config = CallConfig(rules: [CallRule(input: "13800000001")])
            config.data.imports = ["13800000002": "样例"]
            config.paused = true
            XCTAssertTrue(phone.apply(config, clear: true))
            while phone.busy { await Task.yield() }
            phone.auto(true)
            phone.foreground()
            XCTAssertFalse(phone.checking)
            while phone.busy { await Task.yield() }
            XCTAssertEqual(try CallVault.load(), CallDirectory([]))
            phone.resetSettings()
            while phone.busy { await Task.yield() }
            XCTAssertTrue(phone.config.paused)
            XCTAssertTrue(phone.config.rules.isEmpty)
            XCTAssertTrue(phone.config.data.imports.isEmpty)
            XCTAssertFalse(phone.book.checkOnOpen)
            XCTAssertEqual(try CallVault.load(), CallDirectory([]))
            XCTAssertEqual(try Vault.load(), sms)
            XCTAssertTrue(phone.apply(CallConfig(), clear: true))
            while phone.busy { await Task.yield() }
            let book = phone.book
            let before = try CallVault.read()
            let store = Store()
            store.resetSettings()
            XCTAssertFalse(store.policy.enabled)
            XCTAssertTrue(store.policy.rules.isEmpty)
            XCTAssertEqual(try CallVault.read(), before)
            XCTAssertEqual(phone.book, book)
        }
    }
#endif
