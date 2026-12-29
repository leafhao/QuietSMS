import SwiftUI

struct Lab: View {
    @EnvironmentObject var store: Store
    @State private var sender = ""
    @State private var text = ""
    @State private var expected = Verdict.allow
    @State private var checked: Example?
    @State private var result: Decision?
    @State private var comparisonScore: Double?
    @State private var saved = false
    @State private var selecting = false
    @State private var activeID: UUID?
    @State private var confirm = false
    @State private var draft: Rule?
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) var size
    var current: Bool { checked?.sender == sender && checked?.body == text }
    var empty: Bool {
        sender.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var body: some View {
        Form {
            Section {
                TextField("发件号码（选填）", text: $sender).keyboardType(.phonePad).focused($focused)
                    .accessibilityIdentifier("testSender")
                TextField("输入或粘贴已脱敏的短信", text: $text, axis: .vertical).lineLimit(3...7)
                    .focused($focused).autocorrectionDisabled().accessibilityIdentifier("testBody")
                let layout =
                    size.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                layout {
                    Button("选取样例") {
                        focused = false
                        selecting = true
                    }.buttonStyle(.borderless)
                    if !size.isAccessibilitySize { Spacer() }
                    Button("清空") { clear() }.buttonStyle(.borderless).foregroundStyle(.secondary).disabled(
                        empty)
                    Button("本机测试") { test() }.buttonStyle(.borderedProminent).disabled(empty)
                        .accessibilityIdentifier("testNow")
                }
            } header: {
                Text("模拟收件")
            } footer: {
                Text("只处理本次输入。点选样例可立即查看结果。")
            }
            if current, let result, let checked {
                Section("分类依据") {
                    HStack(alignment: .top) {
                        Badge(store.policy.systemDestination(result.verdict))
                        Text(result.reason).font(.subheadline).accessibilityIdentifier("verdict")
                    }
                    if let topic = result.topic, !result.reason.contains(topic.title) {
                        LabeledContent("短信场景", value: topic.title).font(.subheadline)
                    }
                    LabeledContent("系统去向", value: store.policy.path(result.verdict)).font(.subheadline)
                        .accessibilityIdentifier("systemPath")
                    if result.userHits.count > 1 {
                        ForEach(Array(result.userHits.enumerated()), id: \.offset) { i, t in
                            Label(t, systemImage: i == 0 ? "checkmark.circle" : "arrow.down.circle").font(
                                .footnote)
                        }
                    }
                    if let score = result.score ?? comparisonScore {
                        VStack(alignment: .leading, spacing: 9) {
                            LabeledContent(
                                result.score == nil ? "模型对照分" : "模型营销分",
                                value: score.formatted(.percent.precision(.fractionLength(1)))
                            )
                            .font(.subheadline.weight(.medium)).accessibilityIdentifier("modelScore")
                            GeometryReader { frame in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.secondary.opacity(0.14))
                                    Capsule().fill(score >= store.policy.threshold ? Color.orange : .jade)
                                        .frame(width: frame.size.width * CGFloat(score))
                                    Capsule().fill(.primary).frame(width: 2, height: 14)
                                        .offset(
                                            x: max(0, frame.size.width * CGFloat(store.policy.threshold) - 1))
                                }
                            }.frame(height: 7).padding(.vertical, 4).accessibilityHidden(true)
                            Text(
                                "阈值 " + store.policy.threshold.formatted(.percent)
                                    + (result.score == nil
                                        ? " · 已先命中规则，模型分仅供对照。"
                                        : (result.topic?.isService == true
                                            ? " · 低于营销阈值，按服务场景分类。" : " · 由本地模型判定。"))
                            )
                            .font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                    } else if !store.policy.model {
                        Text("本地模型已关闭").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !checked.message.oversized {
                    Section {
                        Picker("预期分类", selection: $expected) {
                            DestinationOptions()
                        }
                        Button("从这条短信新建规则", systemImage: "slider.horizontal.3") { createDraft() }
                            .accessibilityIdentifier("draftRule")
                        Button(
                            saved ? "已保存" : (activeID == nil ? "保存为个人样例" : "更新个人样例"),
                            systemImage: "tray.and.arrow.down"
                        ) { confirm = true }.disabled(saved || !store.casesAvailable).accessibilityIdentifier(
                            "saveCase")
                    } footer: {
                        Text("新规则会先预览再保存。样例仅用于本机回归测试，不参与训练。")
                    }
                }
            }
            Section {
                NavigationLink {
                    ReviewView(candidate: store.policy)
                } label: {
                    Label("运行回归测试（\(store.corpus.count) 条）", systemImage: "checklist")
                }.accessibilityIdentifier("runReview")
                Button("个人样例（\(store.examples.count)）", systemImage: "tray") { selecting = true }
                if !store.casesAvailable { Button("重试读取个人样例") { store.loadCases() } }
            }
        }.navigationTitle("测试台").scrollDismissesKeyboard(.interactively)
            .onChange(of: expected) { _, value in
                if let item = checked, value != item.expected { saved = false }
            }
            .onChange(of: store.policy) { if current { test(preservingExpected: true) } }
            .onChange(of: store.examples) { _, items in
                if let activeID, !items.contains(where: { $0.id == activeID }) { clear() }
            }
            .sheet(isPresented: $selecting) {
                NavigationStack {
                    List {
                        Section("个人样例 · 左滑删除") {
                            if store.examples.isEmpty { Text("还没有个人样例").foregroundStyle(.secondary) }
                            ForEach(store.examples) { item in selectRow(item, personal: true) }.onDelete {
                                indices in
                                var next = store.examples
                                next.remove(atOffsets: indices)
                                _ = store.saveCases(next)
                            }
                        }
                        Section("内置示例") {
                            ForEach(Example.demo(for: store.policy)) { item in
                                selectRow(item, personal: false)
                            }
                        }
                    }.navigationTitle("样例库").navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("完成") { selecting = false } }
                        .modifier(AlertHost())
                }
            }
            .sheet(item: $draft) { rule in
                RuleEditor(
                    rule: rule,
                    probe: Example(id: checked?.id ?? UUID(), sender: sender, body: text, expected: expected))
            }
            .confirmationDialog(
                "请先删去真实验证码和账号。仅存本机，相同号码和正文会更新已有预期。", isPresented: $confirm, titleVisibility: .visible
            ) {
                Button("确认保存到本机") {
                    let entry = Example(
                        id: activeID ?? UUID(), sender: sender, body: text, expected: expected)
                    var next = store.examples.filter { $0.id != entry.id && $0.key != entry.key }
                    next.insert(entry, at: 0)
                    if store.saveCases(next) {
                        activeID = entry.id
                        checked = entry
                        saved = true
                    }
                }
            }
    }
    func selectRow(_ item: Example, personal: Bool) -> some View {
        Button {
            sender = item.sender
            text = item.body
            expected = item.expected
            activeID = personal ? item.id : nil
            checked = item
            saved = personal
            selecting = false
            test(preservingExpected: true)
        } label: {
            HStack {
                Text(item.body).lineLimit(3).font(.subheadline).foregroundStyle(Color.primary)
                Spacer()
                Badge(item.expected)
            }
        }
    }
    func clear() {
        focused = false
        sender = ""
        text = ""
        activeID = nil
        checked = nil
        result = nil
        comparisonScore = nil
        saved = false
        expected = .allow
    }
    func test(preservingExpected: Bool = false) {
        focused = false
        let msg = Message(sender, text)
        let prediction = Engine(policy: store.policy).decide(msg, explain: true)
        if !preservingExpected && !current {
            // New input creates a new case; never overwrite a prior example implicitly.
            activeID = nil
            expected = prediction.verdict
            saved = false
            checked = Example(sender: sender, body: text, expected: expected)
        }
        result = prediction
        comparisonScore = nil
        if store.policy.enabled && store.policy.model && prediction.score == nil && !msg.oversized
            && !prediction.reason.contains("超时")
        {
            comparisonScore = Classifier.bundled?.probability(msg)
        }
    }
    private func createDraft() {
        guard let msg = checked?.message else { return }
        var conditions = [Condition]()
        if !msg.signature.isEmpty {
            conditions.append(Condition(field: .signature, op: .equals, text: msg.signature))
        } else if !msg.sender.isEmpty {
            conditions.append(Condition(field: .sender, op: .equals, text: msg.sender))
        }
        // Do not prefill the full SMS, even if it is the only available input.
        conditions.append(Condition())
        draft = Rule(
            title: msg.signature.isEmpty ? "按内容分类" : msg.signature + " · " + expected.title,
            conditions: conditions, verdict: expected)
    }
}
