import SwiftUI

extension Policy {
    fileprivate func visibleDestination(_ topic: Topic) -> Verdict { systemDestination(destination(topic)) }
    fileprivate func topics(in folder: Verdict) -> [Topic] {
        let order: [Topic] =
            [.verification, .pickup, .security, .weather, .carrier]
            + Topic.allCases.filter { !$0.locked && $0 != .pickup && $0 != .weather && $0 != .carrier }
        return order.filter { visibleDestination($0) == folder }
    }
    fileprivate func terms(in folder: Verdict) -> [CategoryKeyword] {
        allKeywords.filter { systemDestination($0.verdict) == folder }
    }
    fileprivate func visibleRows(for parent: Verdict) -> [Verdict] {
        var rows = activeFolders.filter { $0.parent == parent }
        if rows.isEmpty || !topics(in: parent).isEmpty || !terms(in: parent).isEmpty || parent == .promotion
            || rules.contains(where: { $0.enabled && systemDestination($0.verdict) == parent })
        {
            rows.append(parent)
        }
        return rows
    }
}
extension Verdict {
    fileprivate var rowName: String {
        switch self {
        case .junk: return "垃圾信息"
        case .transaction: return "未细分的交易"
        case .promotion: return "普通推广"
        default: return title
        }
    }
}

struct CategoriesView: View {
    @EnvironmentObject var store: Store
    @State private var customize = false
    @State private var changedFolders = false
    @State private var byTopic = false
    private var policy: Policy { store.policy }
    var body: some View {
        VStack(spacing: 0) {
            Picker("查看方式", selection: $byTopic) {
                Text("按去向").tag(false)
                Text("按场景").tag(true)
            }.pickerStyle(.segmented).padding(.horizontal, 20).padding(.vertical, 8)
            if byTopic {
                SceneList()
            } else {
                List {
                    if changedFolders {
                        Text("目录已更新。如果「信息」仍显示旧列表，请在「管理过滤」里重新选择静笺。").font(.footnote).foregroundStyle(
                            .secondary)
                    }
                    if !policy.enabled || !policy.classify || !policy.protect || !policy.smart
                        || !policy.model
                    {
                        Section {
                            NavigationLink {
                                SMSPreferences()
                            } label: {
                                Label(
                                    !policy.enabled ? "过滤已暂停，全部放行" : "部分识别已关闭，查看设置",
                                    systemImage: "exclamationmark.circle")
                            }
                        } footer: {
                            Text("以下为配置的去向，可在测试台检查实际结果。")
                        }
                    }
                    Section {
                        folderRow(.allow)
                        folderRow(.junk)
                    } header: {
                        Text("点分类添加关键词或调整场景")
                    }
                    ForEach([Verdict.transaction, .promotion]) { parent in
                        Section {
                            ForEach(policy.visibleRows(for: parent)) { value in folderRow(value) }
                        } header: {
                            HStack {
                                Text(parent.systemTitle)
                                if parent == .promotion {
                                    Spacer()
                                    MarketingLink(compact: true)
                                }
                            }
                        }
                    }
                }.listSectionSpacing(.compact)
            }
        }.background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("短信分类").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink("测试") { Lab() }.accessibilityIdentifier("smsLab")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("目录 \(policy.activeFolders.count)/5") { customize = true }
                        .accessibilityLabel("调整系统子分类，" + FolderSummary.description(policy.activeFolders))
                        .accessibilityIdentifier("systemFolders")
                }
            }
            .sheet(isPresented: $customize) {
                NavigationStack { FolderEditor(selected: policy.activeFolders) { changedFolders = true } }
            }
    }

    private func folderRow(_ value: Verdict) -> some View {
        let topics = policy.topics(in: value)
        let count = policy.terms(in: value).count
        let subtitle = topics.isEmpty ? "添加关键词或指定场景" : Topic.summary(topics)
        return NavigationLink {
            DestinationEditor(value: value)
        } label: {
            HStack(spacing: 11) {
                Glyph(verdict: value)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(value.rowName).font(.body.weight(.medium))
                        if count > 0 {
                            Text("\(count) 个关键词").font(.caption).foregroundStyle(Color.jade)
                        }
                    }
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }.padding(.vertical, 1)
        }.listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            .accessibilityIdentifier("destination-" + value.rawValue)
    }
}

private struct SceneList: View {
    @EnvironmentObject var store: Store
    @State private var query = ""
    private let groups: [(String, [Topic])] = [
        ("快递与出行", [.pickup, .parcel, .order, .travel]),
        ("财务与账单", [.payment, .bill, .insurance, .investment, .utilities]),
        ("生活服务", [.carrier, .weather, .health, .publicServices, .reminder, .points]),
        ("优惠与营销", [.benefit, .coupon, .sale, .advertising]),
        ("高风险信息", [.loan, .solicitation]),
        ("重要短信保护", [.verification, .security]),
    ]
    private func includes(_ t: Topic) -> Bool {
        query.isEmpty
            || [t.title, t.sampleText, store.policy.path(store.policy.destination(t)), t.category.title]
                .contains { $0.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        List {
            ForEach(groups.indices, id: \.self) { i in
                let topics = groups[i].1.filter(includes)
                if !topics.isEmpty {
                    Section(groups[i].0) {
                        ForEach(topics) { t in SceneLink(topic: t) }
                    }
                }
            }
            if !Topic.allCases.contains(where: includes) { ContentUnavailableView.search(text: query) }
        }.listSectionSpacing(.compact)
            .searchable(
                text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "搜索场景或去向")
    }
}

private struct SceneLink: View {
    @EnvironmentObject var store: Store
    let topic: Topic
    var showDestination = true
    var body: some View {
        NavigationLink {
            RouteEditor(topic: topic, selection: store.policy.routing?[topic.rawValue])
        } label: {
            HStack(spacing: 11) {
                Glyph(verdict: topic.category, compact: true, custom: topic.icon)
                VStack(alignment: .leading, spacing: 3) {
                    Text(topic.title)
                    if store.policy.routing?[topic.rawValue] != nil {
                        Text("已自定义").font(.caption2).foregroundStyle(Color.jade)
                    }
                }
                Spacer()
                if topic.locked {
                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(.tertiary)
                }
                if showDestination {
                    Text(store.policy.visibleDestination(topic).systemTitle).font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }.padding(.vertical, 2)
        }.accessibilityIdentifier("route-" + topic.rawValue)
    }
}

private struct DestinationEditor: View {
    @EnvironmentObject var store: Store
    let value: Verdict
    @State private var input = ""
    @FocusState private var focused: Bool
    private var policy: Policy { store.policy }
    private func add() {
        do {
            let p = try policy.addingKeywords(input, to: value)
            if store.apply(p) {
                input = ""
                focused = false
            }
        } catch { store.problem = error.localizedDescription }
    }
    var body: some View {
        let words = policy.terms(in: value)
        let topics = policy.topics(in: value)
        List {
            Section {
                HStack {
                    TextField("多个词用逗号分开", text: $input)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .accessibilityIdentifier("keywordInput").focused($focused)
                        .submitLabel(.done).onSubmit { if !input.isEmpty { add() } }
                    Button("添加") { add() }.disabled(CategoryKeyword.tokens(input).isEmpty)
                        .buttonStyle(.borderless).accessibilityIdentifier("addKeywords")
                }
                if value == .junk {
                    Label("命中任意一个词就可能进垃圾信息，请避免过短的词。", systemImage: "exclamationmark.triangle").font(.footnote)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("正文包含任一关键词 → " + policy.path(value))
            } footer: {
                Text("个人规则和已开启的重要短信保护优先。多个词同时命中时，放行优先，其次是垃圾，再按较长的词分类。")
            }
            if !words.isEmpty {
                Section("关键词 · \(words.count)") {
                    ForEach(words) { item in
                        HStack {
                            Text(item.text)
                            if item.verdict != value {
                                Text("原归" + item.verdict.title).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Menu {
                                Menu("移到", systemImage: "folder") {
                                    ForEach(
                                        ([Verdict.allow, .junk, .transaction, .promotion]
                                            + policy.activeFolders).filter { $0 != item.verdict }
                                    ) { target in
                                        Button(policy.path(target)) {
                                            store.edit { p in
                                                if let i = p.allKeywords.firstIndex(of: item) {
                                                    p.keywords?[i].verdict = target
                                                }
                                            }
                                        }
                                    }
                                }
                                Button("删除", systemImage: "trash", role: .destructive) {
                                    store.edit { $0.removeKeyword(item) }
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle").frame(width: 36, height: 32)
                            }
                            .accessibilityLabel("管理" + item.text)
                        }.swipeActions {
                            Button("删除", role: .destructive) { store.edit { $0.removeKeyword(item) } }
                        }
                    }
                }
            }
            Section {
                ForEach(topics) { t in SceneLink(topic: t, showDestination: false) }
                NavigationLink {
                    SceneList().navigationTitle("全部场景")
                } label: {
                    Label("从全部场景中调整", systemImage: "arrow.left.arrow.right").font(.subheadline)
                        .foregroundStyle(Color.jade)
                }
            } header: {
                Text("归入此处的场景 · \(topics.count)")
            }
            let rules = policy.rules.filter { $0.enabled && policy.systemDestination($0.verdict) == value }
            if !rules.isEmpty {
                Section("已启用的个人规则 · 在「短信规则」中编辑") {
                    ForEach(rules) { r in Text(r.title) }
                }
            }
        }.navigationTitle(value.rowName).navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
    }
}

struct FolderSummary: View {
    let folders: [Verdict]
    private static let parents: [Verdict] = [.transaction, .promotion]
    private static func names(_ folders: [Verdict], _ parent: Verdict) -> String {
        let names = folders.filter { $0.parent == parent }.map(\.title)
        return names.isEmpty ? "不分子类" : names.joined(separator: "、")
    }
    static func description(_ folders: [Verdict]) -> String {
        parents.map { $0.systemTitle + "  " + names(folders, $0) }.joined(separator: "\n")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Self.parents) { parent in
                let labels = Self.names(folders, parent)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        heading(parent)
                        Spacer(minLength: 4)
                        Text(labels).fixedSize().foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        heading(parent)
                        Text(labels).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }.font(.subheadline)
    }
    private func heading(_ parent: Verdict) -> some View {
        HStack(spacing: 9) {
            Glyph(verdict: parent, compact: true)
            Text(parent.systemTitle).fontWeight(.medium).foregroundStyle(.primary)
        }.fixedSize()
    }
}

private struct Glyph: View {
    let verdict: Verdict
    var compact = false
    var custom: String?
    var body: some View {
        Image(systemName: custom ?? verdict.symbol)
            .font(compact ? .subheadline.weight(.medium) : .title3.weight(.medium))
            .foregroundStyle(verdict.tint)
            .frame(width: compact ? 31 : 42, height: compact ? 31 : 42)
            .background(verdict.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: compact ? 9 : 13))
            .accessibilityHidden(true)
    }
}
extension Topic {
    fileprivate static func summary(_ topics: [Topic]) -> String {
        let names = topics.map { t -> String in
            switch t {
            case .payment: return "收支"
            case .bill: return "账单"
            case .insurance: return "保险"
            case .investment: return "理财"
            case .utilities: return "水电燃气"
            case .pickup: return "取件码"
            case .security: return "安全通知"
            case .weather: return "天气"
            case .carrier: return "运营商"
            case .benefit: return "券已到账或即将过期"
            case .solicitation: return "刷单等高风险招揽"
            default: return t.title
            }
        }
        var visible = [String]()
        for name in names {
            if (visible + [name]).joined(separator: "、").count > 21 { break }
            visible.append(name)
        }
        return visible.joined(separator: "、") + (names.count > visible.count ? "等" : "")
    }
    fileprivate var icon: String? {
        switch self {
        case .benefit: return "ticket.fill"
        case .coupon: return "megaphone"
        case .bill: return "doc.text"
        case .insurance: return "shield.lefthalf.filled"
        case .investment: return "chart.line.uptrend.xyaxis"
        case .utilities: return "bolt.fill"
        case .pickup: return "barcode.viewfinder"
        case .parcel: return "truck.box"
        case .travel: return "airplane"
        case .verification: return "key"
        case .security: return "lock.shield"
        case .loan: return "banknote"
        default: return nil
        }
    }
}

private struct FolderEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var selected: [Verdict]
    var saved: () -> Void
    @State private var replace: Verdict?
    private let options: [(String, [Verdict])] = [
        ("日常", Verdict.standard),
        ("民生", [.finance, .orders, .health, .publicServices, .service]),
        ("购物", [.finance, .orders, .rewards, .offers, .coupons]),
    ]
    var body: some View {
        List {
            Section {
                HStack {
                    ForEach(options.indices, id: \.self) { i in
                        let preset = options[i]
                        let on = Set(selected) == Set(preset.1)
                        Button {
                            selected = preset.1
                        } label: {
                            Text(preset.0).font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .foregroundStyle(on ? Color(uiColor: .systemBackground) : Color.jade)
                                .background(
                                    on ? Color.jade : Color.jade.opacity(0.1),
                                    in: RoundedRectangle(cornerRadius: 12))
                        }.buttonStyle(.borderless).accessibilityIdentifier("preset-\(i)")
                            .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                FolderSummary(folders: selected).padding(.vertical, 4)
            } header: {
                Text("常用组合")
            } footer: {
                Text("选满后再点一项可替换。未选运营商、天气、健康、公共服务或奖励时，对应通知默认放行。其他子类未选时归入上级目录。")
            }
            folderSection("交易信息", Verdict.transactions)
            folderSection("推广信息", Verdict.specials)
            Section {
                Text("保存后只影响新短信。若系统仍显示原先的目录，请在「信息」的「管理过滤」中重新选择静笺。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }.navigationTitle("系统子分类 · \(selected.count)/5").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var next = store.policy
                        next.folders = selected == Verdict.standard ? nil : selected
                        if store.apply(next) {
                            saved()
                            dismiss()
                        }
                    }.disabled(selected == store.policy.activeFolders).accessibilityIdentifier("saveFolders")
                }
            }
            .confirmationDialog(
                "选择要替换的子分类", isPresented: Binding(get: { replace != nil }, set: { if !$0 { replace = nil } }),
                titleVisibility: .visible, presenting: replace
            ) { add in
                ForEach(selected) { old in
                    Button("用" + add.title + "替换" + old.title) {
                        if let i = selected.firstIndex(of: old) { selected[i] = add }
                    }
                }
                Button("取消", role: .cancel) {}
            }.modifier(AlertHost())
    }
    func folderSection(_ title: String, _ options: [Verdict]) -> some View {
        Section(title) {
            ForEach(options) { v in
                let on = selected.contains(v)
                Button {
                    if on {
                        selected.removeAll { $0 == v }
                    } else if selected.count < Verdict.limit {
                        selected.append(v)
                    } else {
                        replace = v
                    }
                } label: {
                    HStack {
                        Glyph(verdict: v, compact: true)
                        Text(v.title).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(
                            on ? Color.jade : Color.secondary.opacity(0.4))
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("folder-" + v.rawValue).accessibilityAddTraits(
                    on ? .isSelected : [])
            }
        }
    }
}

private struct RouteEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let topic: Topic
    @State var selection: Verdict?
    @State private var preview = false
    var next: Policy {
        var p = store.policy
        p.setRoute(selection, for: topic)
        return p
    }
    var body: some View {
        let p = next
        let result = Engine(policy: p).decide(topic.sample.message)
        List {
            Section {
                Text(topic.sampleText).font(.subheadline)
                LabeledContent("系统去向", value: p.path(result.verdict)).accessibilityIdentifier("routeOutput")
                if result.topic != topic || !p.enabled || (topic.isService && !p.classify) {
                    Text("此示例当前的判定依据为「" + result.reason + "」。个人规则和识别开关会影响结果。").font(.footnote)
                        .foregroundStyle(.secondary)
                } else if p.systemDestination(result.verdict) != result.verdict {
                    Text(
                        "「" + result.verdict.title + "」未单列，目前归入" + result.verdict.parent.systemTitle
                            + "。可在分类页的「目录」里添加。"
                    ).font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("示例短信 · 实时预览")
            }
            if topic.locked {
                Section {
                    Label("重要短信优先放行", systemImage: "lock.shield.fill").foregroundStyle(Color.jade)
                    Text("开启重要短信保护后，此类短信按默认设置放行。个人规则仍具有更高优先级。").font(.subheadline)
                }
            } else {
                Section {
                    choice(nil, "跟随默认 · " + p.path(p.baseline(topic)))
                    ForEach([Verdict.allow, .transaction, .promotion, .junk]) { v in choice(v, v.title) }
                } header: {
                    Text("去向")
                } footer: {
                    if selection == .junk { Text("此类短信将进入垃圾信息，可能错过重要通知。请预览后再保存。") }
                }
                Section("交易子类") { ForEach(Verdict.transactions) { v in choice(v, v.title) } }
                Section("推广子类") { ForEach(Verdict.specials) { v in choice(v, v.title) } }
            }
        }.navigationTitle(topic.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !topic.locked {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("预览") { preview = true }.disabled(p == store.policy).accessibilityIdentifier(
                            "previewRoute")
                    }
                }
            }
            .sheet(isPresented: $preview) {
                NavigationStack {
                    ReviewView(
                        candidate: p, probe: topic.sample, changingTopic: topic,
                        finish: {
                            preview = false
                            dismiss()
                        }
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("取消") { preview = false } }
                    }
                }
            }
    }
    func choice(_ v: Verdict?, _ label: String) -> some View {
        Button {
            selection = v
        } label: {
            HStack {
                if let v {
                    Glyph(verdict: v, compact: true)
                } else {
                    Image(systemName: "arrow.uturn.backward.circle").frame(width: 31)
                }
                Text(label).foregroundStyle(.primary)
                Spacer()
                if let v, v.parent != v && !store.policy.activeFolders.contains(v) {
                    Text("归入" + v.parent.title).font(.caption).foregroundStyle(.secondary)
                }
                if selection == v {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.jade)
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("choose-" + (v?.rawValue ?? "default"))
            .accessibilityAddTraits(selection == v ? .isSelected : [])
    }
}

struct DestinationOptions: View {
    var body: some View {
        Section("通用") {
            ForEach([Verdict.allow, .junk, .transaction, .promotion]) { v in Text(v.title).tag(v) }
        }
        Section("交易子类") { ForEach(Verdict.transactions) { v in Text(v.title).tag(v) } }
        Section("推广子类") { ForEach(Verdict.specials) { v in Text(v.title).tag(v) } }
    }
}
