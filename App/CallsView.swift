import SwiftUI

extension CallAction {
    var symbol: String {
        switch self {
        case .block: return "phone.down.fill"
        case .allow: return "checkmark.shield.fill"
        case .identify: return "tag.fill"
        }
    }
    var tint: Color {
        switch self {
        case .block: return .red
        case .allow: return .jade
        case .identify: return .indigo
        }
    }
}
struct CallsView: View {
    @EnvironmentObject private var phone: PhoneStore
    @State private var editing: CallRule?
    private var config: CallConfig { phone.config }
    private var detail: String {
        if !phone.ready { return "请解锁后重新读取号码库" }
        if config.paused { return "已保留号码库和个人规则" }
        return "标记 \(phone.directory.marks.count) 个号码 · 拦截 \(phone.directory.blocks.count) 个"
    }
    var body: some View {
        ModuleHome(title: "电话", settingsID: "callSettings") {
            CallPreferences()
        } content: {
            ModuleBanner(
                phone: true, status: phone.status, detail: detail, paused: config.paused || !phone.ready
            ) {
                if !phone.ready || phone.problem != nil {
                    Button {
                        phone.refresh(force: true)
                    } label: {
                        BannerAction(title: "重新读取并同步", icon: "arrow.triangle.2.circlepath")
                    }
                } else if config.paused {
                    Button {
                        phone.change { $0.paused = false }
                    } label: {
                        BannerAction(title: "恢复来电识别与拦截", icon: "play.fill")
                    }.accessibilityIdentifier("resumeCalls").disabled(phone.busy)
                } else if phone.state == .enabled {
                    NavigationLink {
                        CallPreferences()
                    } label: {
                        BannerAction(
                            title: phone.book.pending ? "查看同步状态" : "系统目录已同步", icon: "checkmark.shield")
                    }
                } else {
                    #if targetEnvironment(simulator)
                        NavigationLink {
                            CallPreferences()
                        } label: {
                            BannerAction(title: "查看来电识别设置", icon: "questionmark.circle")
                        }
                    #else
                        Button {
                            phone.settings()
                        } label: {
                            BannerAction(title: "前往系统开启", icon: "arrow.up.forward.app")
                        }
                    #endif
                }
            }
            if let problem = phone.problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
            ModuleActions {
                Button {
                    editing = CallRule()
                } label: {
                    Shortcut(title: "添加电话规则", icon: "plus.circle.fill")
                }
                .accessibilityIdentifier("addCall").disabled(phone.busy)
                NavigationLink {
                    PhoneLookup()
                } label: {
                    Shortcut(title: "查号码", icon: "magnifyingglass")
                }
                .accessibilityIdentifier("lookupCalls")
            }.disabled(!phone.ready)
            MenuGroup {
                NavigationLink {
                    CallRulesView()
                } label: {
                    MenuItem(
                        name: "电话规则", icon: "line.3.horizontal.decrease", detail: "拦截、放行与个人标记",
                        value: "\(config.rules.count) 条")
                }.accessibilityIdentifier("callRules")
                Divider().padding(.leading, 67)
                NavigationLink {
                    PhoneLibrary()
                } label: {
                    MenuItem(
                        name: "号码库与更新", icon: "externaldrive.fill", detail: "公示来源、导入与订阅",
                        value: phone.checking
                            ? "检查中"
                            : phone.preview != nil
                                ? "待确认" : phone.book.checkOnOpen && !config.paused ? "自动检查" : "手动检查")
                }.accessibilityIdentifier("phoneUpdates")
            }.disabled(!phone.ready)
            MenuGroup {
                NavigationLink {
                    CallOrder()
                } label: {
                    MenuItem(name: "来电处理顺序", icon: "list.number", detail: "了解号段、放行例外与号码库优先级")
                }
            }
            Text("数字为本机目录中的号码数量。只有个人拦截规则会阻止来电，号码库只提供标记。")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
        }.sheet(item: $editing) { rule in CallEditor(rule: rule) }
    }
}
private struct CallOrder: View {
    var body: some View {
        List {
            Section {
                Label("精确规则优先。将一个号码设为放行后，静笺会跳过它的拦截与标记。", systemImage: "1.circle.fill")
                Label("其次匹配手机号段。多个号段重叠时以最近一次保存的为准。", systemImage: "2.circle.fill")
                Label("没有个人规则时，公开号码优先于自选库。两种号码库都只标记来电。", systemImage: "3.circle.fill")
                Label("没有命中时放行。静笺无法覆盖系统、其他应用或运营商的拦截。", systemImage: "4.circle.fill")
            } footer: {
                Text("38 个内置服务热线受保护，不能添加拦截规则。号码可能被冒用，标签仅供参考。")
            }
            NavigationLink("查询号码与标签") { PhoneLookup() }
        }.navigationTitle("来电处理顺序").navigationBarTitleDisplayMode(.inline)
    }
}
private struct CallRulesView: View {
    @EnvironmentObject private var phone: PhoneStore
    @State private var editing: CallRule?
    @State private var action: CallAction?
    @State private var search = ""
    private var config: CallConfig { phone.config }
    private var visible: [CallRule] {
        config.rules.filter {
            (action == nil || $0.action == action)
                && (search.isEmpty || $0.input.contains(Mainland.compact(search))
                    || $0.label.localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        List {
            if !config.rules.isEmpty {
                Picker("处理方式", selection: $action) {
                    Text("全部").tag(nil as CallAction?)
                    ForEach(CallAction.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                }.pickerStyle(.segmented).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            if let problem = phone.problem { Text(problem).foregroundStyle(.orange) }
            Section {
                if config.rules.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "phone.circle").font(.system(size: 42)).foregroundStyle(
                            Color.callBlue)
                        Text("添加第一条电话规则").font(.headline)
                        Text("为指定号码添加标记，或设置拦截与放行。").foregroundStyle(.secondary).font(.subheadline)
                            .multilineTextAlignment(.center)
                        Button("添加电话规则") { editing = CallRule() }.buttonStyle(.borderedProminent)
                    }.frame(maxWidth: .infinity).padding(.vertical, 20)
                } else if visible.isEmpty {
                    Text("没有符合条件的电话规则。").foregroundStyle(.secondary)
                }
                ForEach(visible) { rule in
                    Button {
                        editing = rule
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: rule.action.symbol).foregroundStyle(rule.action.tint)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(rule.input).monospacedDigit().font(.headline)
                                Text(rule.action.rawValue + (rule.label.isEmpty ? "" : " · " + rule.label))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !rule.live(Date()) {
                                Text(rule.enabled ? "已过期" : "已停用").font(.caption).foregroundStyle(.secondary)
                            }
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(
                                .tertiary)
                        }
                    }.buttonStyle(.plain).swipeActions {
                        Button("删除", role: .destructive) {
                            phone.change { $0.rules.removeAll { $0.id == rule.id } }
                        }
                        Button(rule.enabled ? "停用" : "启用") {
                            phone.change { c in
                                if let i = c.rules.firstIndex(where: { $0.id == rule.id }) {
                                    c.rules[i].enabled.toggle()
                                }
                            }
                        }.tint(.indigo)
                    }
                }
                if let old = phone.book.previousRules {
                    Button("撤销上次规则修改", systemImage: "arrow.uturn.backward") {
                        phone.change { $0.rules = old }
                    }.accessibilityIdentifier("undoCalls")
                }
            } header: {
                Text("电话规则 · \(visible.count)")
            } footer: {
                Text("精确号码优先于号段。放行仅让静笺跳过该号码，无法覆盖系统或其他 App 的拦截。")
            }.disabled(!phone.ready || phone.busy)
        }.navigationTitle("电话规则").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "号码或备注")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("新建", systemImage: "plus") { editing = CallRule() }.disabled(phone.busy)
                }
            }
            .sheet(item: $editing) { rule in CallEditor(rule: rule) }
    }
}

struct PhoneLookup: View {
    @EnvironmentObject private var phone: PhoneStore
    @State private var search = ""
    @State private var category = ""
    @State private var editing: CallRule?
    private var normalized: Int64? { Mainland.key(search) }
    private var results: [CallEntry] {
        let word = Mainland.compact(search)
        let number = normalized
        return phone.entries.filter {
            (category.isEmpty || $0.category == category)
                && (word.isEmpty || $0.id == number || $0.number.contains(word)
                    || $0.label.localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        let rows = results
        List {
            Section {
                TextField("输入号码、机构或标签", text: $search).autocorrectionDisabled().accessibilityIdentifier(
                    "lookupText")
                Picker("分类", selection: $category) {
                    Text("全部").tag("")
                    ForEach(Set(phone.entries.map(\.category)).sorted(), id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
            }
            if let n = normalized, !phone.entries.contains(where: { $0.id == n }) {
                Section {
                    Text("本机未收录此号码，静笺会放行。")
                    Button("为该号码建规则") { editing = CallRule(input: Mainland.display(n)) }
                }
            }
            if phone.config.paused || phone.book.pending {
                Text("仅预览本机规则。当前目录尚未在系统中确认生效。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("匹配 \(rows.count) 个号码") {
                ForEach(rows) { row in
                    NavigationLink {
                        CallDetail(number: row.id)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: row.action.symbol).foregroundStyle(row.action.tint).frame(
                                width: 24)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.label.isEmpty ? row.action.rawValue : row.label).font(
                                    .body.weight(.medium))
                                Text(row.number + " · " + row.category).font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if row.action != .identify {
                                Text(row.action.rawValue).font(.caption).foregroundStyle(row.action.tint)
                            }
                        }
                    }.accessibilityIdentifier("lookup-" + row.number)
                }
            }
        }.navigationTitle("查号码").navigationBarTitleDisplayMode(.inline).scrollDismissesKeyboard(.immediately)
            .sheet(item: $editing) { rule in CallEditor(rule: rule) }
    }
}

struct CallDetail: View {
    @EnvironmentObject private var phone: PhoneStore
    @State private var editing: CallRule?
    let number: Int64
    var body: some View {
        let text = Mainland.display(number)
        let row = phone.entries.first(where: { $0.id == number })
        let existing = phone.config.rules.first { Mainland.key($0.input) == number }
        List {
            Section {
                Text(text).textSelection(.enabled).font(.title2.monospacedDigit().bold())
                if let row {
                    Label(
                        row.action.rawValue + (row.label.isEmpty ? "" : " · " + row.label),
                        systemImage: row.action.symbol
                    ).foregroundStyle(row.action.tint)
                    if let source = row.source {
                        LabeledContent("分类", value: source.category)
                        if !source.hotline {
                            LabeledContent("机构", value: source.institution)
                            LabeledContent("用途", value: source.purpose)
                        }
                        LabeledContent(source.hotline ? "核对日期" : "公示日期", value: source.date)
                        if let url = URL(string: source.source) { Link("查看原始来源", destination: url) }
                    }
                } else {
                    Text("未收录 · 放行")
                }
            } header: {
                Text("本机判定")
            } footer: {
                Text("号码可能转让或被冒用。历史公告仅作参考。")
            }
            Section("电话规则") {
                Button(existing == nil ? "为此号码建电话规则" : "编辑精确电话规则") {
                    editing = existing ?? CallRule(input: text, action: .allow)
                }
            }
        }.navigationTitle("号码详情").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editing) { rule in CallEditor(rule: rule) }
    }
}
