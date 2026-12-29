import CallKit
import SwiftUI

@MainActor final class PhoneStore: ObservableObject {
    @Published private(set) var book = CallBook()
    @Published private(set) var entries: [CallEntry] = []
    @Published private(set) var directory = CallDirectory([])
    @Published private(set) var state: CXCallDirectoryManager.EnabledStatus = .unknown
    @Published private(set) var refreshing = false
    @Published private(set) var checking = false
    @Published private(set) var ready = false
    @Published var preview: PhonePreview?
    @Published var problem: String?
    @Published var checkResult = ""
    private var db: CallDatabase?
    private var seed = PhoneSeed(checked: "", sources: [])
    private let manager = CXCallDirectoryManager.sharedInstance
    private let identifier = "com.longfeihao.quietsms.Calls"
    var checked: String { seed.checked }
    var sources: [CallSource] { seed.sources.filter { !$0.hotline } }
    var config: CallConfig { book.config }
    var busy: Bool { refreshing || checking }
    var status: String {
        if !ready { return "号码库未就绪" }
        if refreshing { return "正在同步系统目录" }
        if config.paused {
            #if !targetEnvironment(simulator)
                if state == .enabled && book.pending { return "暂停待同步" }
            #endif
            return "已暂停来电处理"
        }
        #if targetEnvironment(simulator)
            return "模拟器 · 仅预览"
        #else
            guard state == .enabled else { return state == .disabled ? "待系统开启" : "待确认系统状态" }
            if book.pending { return "等待重载" }
            return "系统已启用"
        #endif
    }
    init() { start() }
    private func start() {
        do {
            seed = try PhoneSeed.load()
            var url = URL.applicationSupportDirectory.appending(path: "Calls", directoryHint: .isDirectory)
            #if targetEnvironment(simulator)
                let args = ProcessInfo.processInfo.arguments
                if args.contains("-ui-test") {
                    url = URL.applicationSupportDirectory.appending(
                        path: "CallsUITests", directoryHint: .isDirectory)
                } else if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                    url = URL.applicationSupportDirectory.appending(
                        path: "CallsUnit", directoryHint: .isDirectory)
                }
            #endif
            try FileManager.default.createDirectory(
                at: url, withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try url.setResourceValues(attributes)
            let file = url.appending(path: "calls.sqlite")
            #if targetEnvironment(simulator)
                if args.contains("-ui-test"), args.contains("-ui-test-clean"),
                    FileManager.default.fileExists(atPath: file.path)
                {
                    try FileManager.default.removeItem(at: file)
                }
            #endif
            let store = try CallDatabase(url: file)
            db = store
            let old = try store.load()
            let next = old ?? CallBook()
            try persist(next, first: true)
            ready = true
            problem = nil
        } catch { problem = error.localizedDescription }
    }
    private func persist(_ next: CallBook, first: Bool = false) throws {
        guard let db else { throw CallIssue("请重新读取号码库。") }
        let items = try next.config.entries(seed: seed)
        let output = CallDirectory(next.config.paused ? [] : items)
        let bytes = try output.packed()
        let previous = try CallVault.read()
        var updated = next
        let changed = previous != bytes
        if changed { updated.pending = true }
        // Save desired state first. A killed process retries any uncommitted publication on launch.
        try db.save(updated, index: items)
        do {
            if changed { try CallVault.write(bytes) }
        } catch {
            if !first { try db.save(book, index: entries) }
            if let previous { try? CallVault.write(previous) }
            throw error
        }
        book = updated
        directory = output
        entries = items
    }
    @discardableResult private func metadata(_ next: CallBook) -> Bool {
        guard let db else { return false }
        do {
            try db.save(next)
            book = next
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }
    @discardableResult func apply(_ config: CallConfig, clear: Bool = false) -> Bool {
        guard ready, !busy else { return false }
        do {
            var next = book
            next.replace(config)
            if clear { next = CallBook(config: config) }
            let modified = next.config.data != book.config.data
            try persist(next)
            if modified || clear { checkResult = "" }
            problem = nil
            if modified || clear { preview = nil }
            refresh(force: true)
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }
    func resetSettings() {
        var clean = CallConfig()
        clean.paused = config.paused
        apply(clean, clear: true)
    }
    func change(_ edit: (inout CallConfig) -> Void) {
        var next = config
        edit(&next)
        apply(next)
    }
    func candidate(_ rule: CallRule) throws -> (CallConfig, [CallEntry]) {
        var next = config
        next.rules.removeAll { $0.id == rule.id }
        next.rules.insert(rule, at: 0)
        let result = try next.entries(seed: seed)
        return (next, result.filter { $0.rule == rule.id })
    }
    func refresh(force: Bool = false) {
        guard !refreshing else { return }
        if !ready { start() }
        guard ready else { return }
        refreshing = true
        Task {
            defer { refreshing = false }
            do {
                if config.rules.contains(where: { $0.expires != nil }) { try persist(book) }
                #if !targetEnvironment(simulator)
                    let wasEnabled = state == .enabled
                    state = try await manager.enabledStatusForExtension(withIdentifier: identifier)
                    guard state == .enabled else { return }
                    if force || !wasEnabled || book.pending {
                        try await manager.reloadExtension(withIdentifier: identifier)
                        var synced = book
                        synced.pending = false
                        synced.synced = Date()
                        if metadata(synced) { problem = nil }
                    }
                #endif
            } catch {
                var failed = book
                failed.pending = true
                _ = metadata(failed)
                problem = "尚未同步到系统，旧目录可能仍有效。请解锁并重试。" + error.localizedDescription
            }
        }
    }
    func settings() {
        Task {
            do { try await manager.openSettings() } catch {
                problem = "请前往「设置 → App → 电话 → 来电阻止与身份识别」，开启静笺来电。"
            }
        }
    }
    func auto(_ on: Bool) {
        var next = book
        next.checkOnOpen = on
        _ = metadata(next)
    }
    func foreground() {
        refresh()
        if !config.paused, book.checkOnOpen,
            Date().timeIntervalSince(book.lastCheck ?? .distantPast) >= 86400, preview == nil
        {
            check()
        }
    }
    func check() {
        guard ready, !checking else { return }
        checking = true
        checkResult = ""
        preview = nil
        Task {
            defer { checking = false }
            let response = await PhoneUpdates.check(config.data, seed: seed)
            var next = book
            next.lastCheck = Date()
            _ = metadata(next)
            let changed = response.result != config.data
            checkResult =
                "检查成功 \(response.successes) 个来源"
                + (changed ? " · 有变更待确认" : response.successes > 0 ? " · 暂无变更" : "")
                + response.messages.map { "\n" + $0 }.joined()
            if changed { propose("更新号码库", response.result) }
        }
    }
    func propose(_ title: String, _ data: PhoneData) {
        do {
            preview = try PhonePreview(title: title, from: config.data, to: data, seed: seed)
        } catch { checkResult = error.localizedDescription }
    }
    func loadFeed(_ raw: String? = nil, file: URL? = nil) {
        guard !busy else { return }
        checking = true
        checkResult = ""
        preview = nil
        let address = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        Task {
            defer { checking = false }
            do {
                let bytes: Data
                if let file {
                    let scoped = file.startAccessingSecurityScopedResource()
                    defer { if scoped { file.stopAccessingSecurityScopedResource() } }
                    let handle = try FileHandle(forReadingFrom: file)
                    defer { try? handle.close() }
                    bytes = try handle.read(upToCount: PhoneUpdates.maxBytes + 1) ?? Data()
                } else {
                    bytes = try await PhoneUpdates.fetch(address)
                }
                let data = try PhoneUpdates.imported(bytes, address: address, into: config.data)
                if data == config.data { checkResult = "自选库没有变化。" } else { propose("替换自选库", data) }
            } catch { checkResult = "未导入，原库保留。" + error.localizedDescription }
        }
    }
}
