import SwiftUI
import UniformTypeIdentifiers

extension Verdict {
    var tint: Color {
        switch self {
        case .allow: return Color.jade
        case .promotion, .offers, .coupons: return .orange
        case .transaction: return .indigo
        case .carrier: return .purple
        case .weather: return .cyan
        case .health: return .pink
        case .publicServices: return .teal
        case .rewards: return .brown
        case .junk: return .red
        case .finance: return .indigo
        case .orders: return .blue
        case .service: return .teal
        }
    }
    var symbol: String {
        switch self {
        case .allow: return "checkmark.circle"
        case .promotion: return "megaphone"
        case .transaction: return "tray.full"
        case .carrier: return "antenna.radiowaves.left.and.right"
        case .weather: return "cloud.sun.fill"
        case .health: return "heart.text.square.fill"
        case .publicServices: return "building.columns.fill"
        case .rewards: return "gift.fill"
        case .offers: return "tag.fill"
        case .coupons: return "ticket.fill"
        case .junk: return "nosign"
        case .finance: return "creditcard"
        case .orders: return "shippingbox"
        case .service: return "bell"
        }
    }
}
extension Color {
    static let jade = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.28, green: 0.84, blue: 0.72, alpha: 1)
                : UIColor(red: 0.01, green: 0.43, blue: 0.38, alpha: 1)
        })
}
extension Example {
    private static let demoTopics: [Topic] = {
        let first: [Topic] = [.bill, .pickup, .coupon, .verification, .loan, .order, .carrier]
        let rest = Topic.allCases.filter { !first.contains($0) }
        return first + rest
    }()
    static let demo: [Example] = {
        return demoTopics.map(\.sample) + [
            Example(sender: "10690001", body: "【云海银行】您已成功冻结银行卡尾号0000。", expected: .allow),
            Example(sender: "10613333", body: "【邻里】警惕网络兼职刷单诈骗，切勿轻信高薪日结。", expected: .allow),
            Example(sender: "13000000000", body: "到了给我打个电话，我在门口。", expected: .allow),
        ]
    }()
    static func demo(for policy: Policy) -> [Example] {
        // Expectations come from the known topic, never the engine prediction.
        var items = demo
        for (i, t) in demoTopics.enumerated() { items[i].expected = policy.destination(t) }
        return items
    }
}
struct ReviewRow: Identifiable {
    var item: Example
    var old: Verdict
    var new: Verdict
    var reason: String
    var id: UUID { item.id }
}
@MainActor final class Store: ObservableObject {
    @Published private(set) var policy = Policy()
    @Published private(set) var examples = [Example]()
    @Published var problem: String?
    @Published private(set) var ready = false
    @Published var previous: Policy?
    @Published private(set) var casesAvailable = false
    var corpus: [Example] { Example.distinct(examples + Example.demo(for: policy)) }
    private static var samplesURL: URL {
        #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-ui-test") {
                return URL.applicationSupportDirectory.appending(path: "UITestCases.json")
            }
        #endif
        return URL.applicationSupportDirectory.appending(path: "LocalCases.json")
    }
    init() {
        #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-ui-test-clean")
                && ProcessInfo.processInfo.arguments.contains("-ui-test")
            {
                try? Vault.save(Policy())
                try? FileManager.default.removeItem(at: Self.samplesURL)
            }
        #endif
        reload()
        loadCases()
    }
    func loadCases() {
        do {
            if FileManager.default.fileExists(atPath: Self.samplesURL.path) {
                examples = try JSONDecoder().decode([Example].self, from: Data(contentsOf: Self.samplesURL))
            }
            casesAvailable = true
        } catch {
            casesAvailable = false
            problem = "样例读取失败，已暂停写入以保护原文件。请解锁后在测试台重试。"
        }
    }
    func reload() {
        do {
            if let saved = try Vault.load() { policy = saved } else { try Vault.save(policy) }
            guard try Vault.load() == policy else { throw Problem("配置回读失败") }
            ready = true
        } catch {
            ready = false
            problem = error.localizedDescription
        }
    }
    @discardableResult func apply(_ next: Policy) -> Bool {
        do {
            guard ready else { throw Problem("请先重试读取配置。") }
            guard next != policy else { return true }
            try Vault.save(next)
            previous = policy
            policy = next
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }
    func resetSettings() {
        if apply(Policy(enabled: policy.enabled)) { previous = nil }
    }
    func edit(_ block: (inout Policy) -> Void) {
        var next = policy
        block(&next)
        apply(next)
    }
    func value<T>(_ key: WritableKeyPath<Policy, T>) -> Binding<T> {
        Binding(get: { self.policy[keyPath: key] }, set: { v in self.edit { $0[keyPath: key] = v } })
    }
    @discardableResult func saveCases(_ items: [Example]) -> Bool {
        do {
            guard casesAvailable else { throw Problem("请先重新读取样例。") }
            guard items.allSatisfy({ !$0.message.oversized }) else { throw Problem("样例过长。正文请控制在 4096 字内。") }
            guard items.count <= 120 else { throw Problem("个人样例最多保留 120 条。") }
            var dir = Self.samplesURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try dir.setResourceValues(values)
            try JSONEncoder().encode(items).write(
                to: Self.samplesURL, options: [.atomic, .completeFileProtection])
            examples = items
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }
}
struct PolicyFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var policy: Policy
    init(_ p: Policy) { policy = p }
    init(configuration: ReadConfiguration) throws {
        policy = try Policy.decode(configuration.file.regularFileContents ?? Data())
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(regularFileWithContents: policy.encoded())
    }
}
struct Badge: View {
    let verdict: Verdict
    init(_ v: Verdict) { verdict = v }
    var body: some View {
        Text(verdict.title).font(.caption.weight(.semibold)).foregroundStyle(verdict.tint)
            .padding(.horizontal, 9).padding(.vertical, 5).background(
                verdict.tint.opacity(0.11), in: Capsule()
            )
            .fixedSize()
    }
}
struct AlertHost: ViewModifier {
    @EnvironmentObject var store: Store
    func body(content: Content) -> some View {
        content.alert(
            "操作未完成",
            isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })
        ) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(store.problem ?? "")
        }
    }
}
