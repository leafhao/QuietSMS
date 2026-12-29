import SwiftUI

struct RulesView: View {
    @EnvironmentObject var store: Store
    @State private var editing: Rule?
    @State private var deleting: Rule?
    var body: some View {
        List {
            Section {
                if store.policy.rules.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "line.3.horizontal.decrease.circle").font(.system(size: 42))
                            .foregroundStyle(Color.jade)
                        Text("定制你的第一条规则").font(.headline)
                        Text("按号码、正文或短信签名设置条件。只想加关键词，可以直接去「短信分类」选择去向。").foregroundStyle(.secondary).font(
                            .subheadline
                        )
                        .multilineTextAlignment(.center)
                        Button("新建规则") { editing = Rule() }.buttonStyle(.borderedProminent)
                    }.frame(maxWidth: .infinity).padding(.vertical, 20)
                }
                ForEach(store.policy.rules) { rule in
                    HStack {
                        Button {
                            editing = rule
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(rule.title).font(.headline).foregroundStyle(.primary)
                                    Badge(rule.verdict)
                                }
                                Text(rule.summary).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Toggle(
                            rule.title,
                            isOn: Binding(
                                get: { rule.enabled },
                                set: { on in
                                    store.edit { p in
                                        if let i = p.rules.firstIndex(where: { $0.id == rule.id }) {
                                            p.rules[i].enabled = on
                                        }
                                    }
                                })
                        ).labelsHidden()
                    }.padding(.vertical, 4).swipeActions {
                        Button("删除", role: .destructive) { deleting = rule }
                    }
                }.onMove { offsets, dest in store.edit { $0.rules.move(fromOffsets: offsets, toOffset: dest) }
                }
            } header: {
                Text("个人规则 · \(store.policy.rules.count)")
            } footer: {
                Text("自上而下，第一条命中生效。个人规则优先于验证码保护与内置规则。长按拖动调整顺序。")
            }
            Section("从模板开始") {
                ForEach(templates) { template in
                    Button {
                        var copy = template
                        copy.id = UUID()
                        editing = copy
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(template.title).foregroundStyle(Color.primary)
                                Text(template.summary).lineLimit(2).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Badge(template.verdict)
                        }.padding(.vertical, 3)
                    }
                }
            }
        }.navigationTitle("个人规则").toolbar {
            ToolbarItem(placement: .topBarLeading) { if !store.policy.rules.isEmpty { EditButton() } }
            ToolbarItem(placement: .primaryAction) { Button("新建", systemImage: "plus") { editing = Rule() } }
        }.sheet(item: $editing) { RuleEditor(rule: $0) }
            .confirmationDialog(
                "删除这条规则？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    let id = deleting?.id
                    store.edit { $0.rules.removeAll { $0.id == id } }
                }
            }
    }
    let templates = [
        Rule(
            title: "保留银行通知", conditions: [Condition(field: .sender, op: .equals, text: "95588")],
            verdict: .allow),
        Rule(
            title: "只拦商家的营销",
            conditions: [
                Condition(field: .signature, op: .equals, text: "云海商场"), Condition(text: "退订"),
                Condition(text: "取件码", negated: true), Condition(text: "验证码", negated: true),
            ], verdict: .junk),
        Rule(
            title: "筛选端口号退订广告",
            conditions: [
                Condition(field: .sender, op: .prefix, text: "106"),
                Condition(op: .regex, text: "退[订定].{0,3}回|回[tdr]{1,2}退订"),
                Condition(text: "验证码", negated: true),
            ], verdict: .promotion),
    ]
}
struct RuleEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var rule: Rule
    var probe: Example? = nil
    @State private var issue: String?
    @State private var candidate: Policy?
    @State private var showing = false
    var body: some View {
        NavigationStack {
            Form {
                Section("名称与去向") {
                    TextField("规则名称", text: $rule.title).accessibilityIdentifier("ruleTitle")
                    Picker("命中后", selection: $rule.verdict) {
                        DestinationOptions()
                    }
                    if store.policy.systemDestination(rule.verdict) != rule.verdict {
                        Text("该子分类未单列，将进入「" + store.policy.path(rule.verdict) + "」。").font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Toggle("启用规则", isOn: $rule.enabled)
                }
                Section {
                    Picker("条件关系", selection: $rule.all) {
                        Text("全部满足").tag(true)
                        Text("任一满足").tag(false)
                    }.pickerStyle(.segmented)
                    ForEach($rule.conditions) { $c in
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                Picker("字段", selection: $c.field) {
                                    ForEach(Field.allCases) { Text($0.title).tag($0) }
                                }.labelsHidden()
                                Picker("方式", selection: $c.op) {
                                    ForEach(Operation.allCases) { Text($0.title).tag($0) }
                                }.labelsHidden()
                                Spacer()
                                if rule.conditions.count > 1 {
                                    Button("移除", systemImage: "minus.circle", role: .destructive) {
                                        let id = c.id
                                        rule.conditions.removeAll { $0.id == id }
                                    }.labelStyle(.iconOnly).buttonStyle(.borderless)
                                }
                            }.pickerStyle(.menu)
                            TextField(c.op == .regex ? "输入正则表达式" : "输入匹配内容", text: $c.text, axis: .vertical)
                                .textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(
                                    .roundedBorder
                                ).accessibilityIdentifier("condition")
                            Toggle("排除匹配项", isOn: $c.negated).font(.footnote)
                        }.padding(.vertical, 5)
                    }
                    if rule.conditions.count < 8 {
                        Button("添加条件", systemImage: "plus") { rule.conditions.append(Condition()) }
                    }
                } header: {
                    Text("匹配条件")
                } footer: {
                    Text("签名取首尾【】或 [] 中的文字。号码去除 +86、空格与短横线。普通匹配忽略空白和大小写，正文正则保留内部空格。排除条件仅用于全部满足。")
                }
                Section {
                    Button("预览影响并保存") { preview() }.frame(maxWidth: .infinity)
                } footer: {
                    Text("此规则优先于内置保护。请确认验证码、取件码和账单短信不会被误拦。")
                }
            }.navigationTitle("编辑规则").navigationBarTitleDisplayMode(.inline).scrollDismissesKeyboard(
                .interactively
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("预览") { preview() }.accessibilityIdentifier("previewRule")
                }
            }
            .alert("请检查条件", isPresented: Binding(get: { issue != nil }, set: { _ in issue = nil })) {
                Button("好") {}
            } message: {
                Text(issue ?? "")
            }
            .navigationDestination(isPresented: $showing) {
                if let p = candidate { ReviewView(candidate: p, probe: probe, finish: { dismiss() }) }
            }
        }
    }
    private func preview() {
        do {
            try rule.validate()
            var next = store.policy
            if let i = next.rules.firstIndex(where: { $0.id == rule.id }) {
                next.rules[i] = rule
            } else {
                next.rules.append(rule)
            }
            _ = try next.encoded()
            candidate = next
            showing = true
        } catch { issue = error.localizedDescription }
    }
}
struct ReviewView: View {
    @EnvironmentObject var store: Store
    let candidate: Policy
    var probe: Example? = nil
    var importing = false
    var changingTopic: Topic?
    @State private var rows = [ReviewRow]()
    @State private var loaded = false
    @State private var showFailures = false
    var finish: (() -> Void)?
    var filtered: [ReviewRow] {
        rows.filter { $0.item.key != probe?.key && (!showFailures || $0.new != $0.item.expected) }
    }
    var changed: [ReviewRow] { rows.filter { $0.old != $0.new } }
    var body: some View {
        List {
            if !loaded {
                ProgressView("正在逐条核对…")
            } else {
                if importing {
                    Section("将替换原有规则与偏好") {
                        LabeledContent("执行过滤", value: candidate.enabled ? "开启" : "暂停")
                        LabeledContent("重要短信保护", value: candidate.protect ? "开启" : "关闭")
                        LabeledContent(
                            "内置识别 / 服务分类",
                            value: (candidate.smart ? "开" : "关") + " / " + (candidate.classify ? "开" : "关"))
                        LabeledContent(
                            "本地模型", value: candidate.model ? candidate.threshold.formatted(.percent) : "关闭")
                        LabeledContent("营销处理", value: candidate.marketing.title)
                        DisclosureGroup("分类关键词（\(candidate.allKeywords.count) 个）") {
                            ForEach(candidate.allKeywords) { word in
                                LabeledContent(word.text, value: candidate.path(word.verdict))
                            }
                        }
                        LabeledContent(
                            "系统子分类",
                            value: candidate.activeFolders.isEmpty
                                ? "仅大类" : candidate.activeFolders.map(\.title).joined(separator: "、"))
                        if let routing = candidate.routing, !routing.isEmpty {
                            DisclosureGroup("场景去向（\(routing.count) 项）") {
                                ForEach(Topic.allCases.filter { routing[$0.rawValue] != nil }) { t in
                                    LabeledContent(t.title, value: routing[t.rawValue]?.title ?? "")
                                }
                            }
                        }
                        DisclosureGroup("导入规则（\(candidate.rules.count) 条）") {
                            ForEach(candidate.rules) { rule in
                                VStack(alignment: .leading) {
                                    Text(rule.title + " · " + (rule.enabled ? rule.verdict.title : "已停用"))
                                    Text(rule.summary).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if !importing && candidate.marketing != store.policy.marketing {
                    Section("营销处理") {
                        LabeledContent(
                            "模式", value: store.policy.marketing.title + " → " + candidate.marketing.title)
                        Text(candidate.marketing.explanation).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if let changingTopic {
                    Section("更改分类") {
                        LabeledContent(
                            changingTopic.title,
                            value: store.policy.destination(changingTopic).title + " → "
                                + candidate.destination(changingTopic).title)
                        LabeledContent("系统去向", value: candidate.path(candidate.destination(changingTopic)))
                    }
                }
                if probe != nil, let first = rows.first, !showFailures || first.new != first.item.expected {
                    Section(changingTopic == nil ? "刚测试的短信" : "场景示例") { row(first) }
                }
                Section {
                    LabeledContent(
                        "符合预期", value: "\(rows.filter { $0.new == $0.item.expected }.count) / \(rows.count)")
                    if finish != nil {
                        LabeledContent("分类变化", value: "\(changed.count) 条")
                        LabeledContent("更新后个人规则", value: "\(candidate.rules.count) 条")
                    }
                    if rows.contains(where: { $0.new != $0.item.expected }) {
                        Toggle("只看不符预期的样例", isOn: $showFailures)
                    }
                } footer: {
                    Text(
                        changingTopic == nil ? "相同号码和正文只计一次，个人预期优先。结果仅供检查规则。" : "内置示例按新的场景去向检查，个人标注保持原样并优先采用。"
                    )
                }
                if filtered.contains(where: { $0.old != $0.new }) {
                    Section("分类会变化") { ForEach(filtered.filter { $0.old != $0.new }) { row($0) } }
                }
                if filtered.contains(where: { $0.old == $0.new }) {
                    Section(changed.isEmpty ? "样例明细" : "其余样例") {
                        ForEach(filtered.filter { $0.old == $0.new }) { row($0) }
                    }
                }
            }
        }.task {
            let selected = probe.map { sample -> Example in
                if let personal = store.examples.first(where: { $0.key == sample.key }) { return personal }
                var adjusted = sample
                if let changingTopic { adjusted.expected = candidate.destination(changingTopic) }
                return adjusted
            }
            let input = Example.distinct(
                (selected.map { [$0] } ?? []) + store.examples + Example.demo(for: candidate))
            let previous = store.policy
            let next = candidate
            let work = Task.detached(priority: .userInitiated) {
                let old = Engine(policy: previous)
                let same = previous == next
                let new = same ? old : Engine(policy: next)
                var output = [ReviewRow]()
                for sample in input {
                    if Task.isCancelled { break }
                    let message = sample.message
                    let current = new.decide(message)
                    let prior = same ? current.verdict : old.decide(message).verdict
                    output.append(
                        ReviewRow(item: sample, old: prior, new: current.verdict, reason: current.reason))
                }
                return output
            }
            let output = await withTaskCancellationHandler(
                operation: { await work.value }, onCancel: { work.cancel() })
            if !Task.isCancelled {
                rows = output
                loaded = true
            }
        }.navigationTitle(finish == nil ? "回归测试" : "保存前预览").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let finish {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(importing ? "确认替换" : "保存") { if store.apply(candidate) { finish() } }.disabled(
                            !loaded
                        ).accessibilityIdentifier("saveRule")
                    }
                }
            }.modifier(AlertHost())
    }
    func row(_ r: ReviewRow) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            if !r.item.sender.isEmpty {
                Text(r.item.sender).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Text(r.item.body).font(.subheadline).lineLimit(3)
            Text(r.reason).font(.caption).foregroundStyle(.secondary)
            HStack {
                Text("预期 " + r.item.expected.title).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if r.old != r.new {
                    Badge(r.old)
                    Image(systemName: "arrow.right").font(.caption)
                }
                Badge(r.new)
                Image(
                    systemName: r.new == r.item.expected
                        ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                )
                .foregroundStyle(r.new == r.item.expected ? Color.jade : Color.orange)
            }
        }.padding(.vertical, 5)
    }
}
