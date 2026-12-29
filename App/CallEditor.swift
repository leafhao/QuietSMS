import SwiftUI

struct CallEditor: View {
    @EnvironmentObject private var phone: PhoneStore
    @Environment(\.dismiss) private var dismiss
    @State var rule: CallRule
    @State private var problem: String?
    @State private var confirm = false
    @FocusState private var focus: Bool
    private var scope: String {
        guard let first = keys.first, let last = keys.last else { return rule.input }
        return first == last
            ? Mainland.display(first) : Mainland.display(first) + " – " + Mainland.display(last)
    }
    private var existing: Bool { phone.config.rules.contains(where: { $0.id == rule.id }) }
    private var keys: [Int64] { (try? Mainland.expand(rule.input)) ?? [] }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("完整号码或手机尾号用 *", text: $rule.input).keyboardType(.phonePad).focused($focus)
                        .accessibilityIdentifier("callNumber")
                    if keys.count > 1 {
                        Text(scope + "（" + String(keys.count) + " 个）").font(.footnote.monospacedDigit())
                            .foregroundStyle(.orange)
                    }
                    if let problem { Text(problem).foregroundStyle(.red).font(.subheadline) }
                    Picker("来电处理", selection: $rule.action) {
                        ForEach(CallAction.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    TextField(rule.action == .identify ? "来电标签（必填）" : "私人备注（选填）", text: $rule.label)
                        .accessibilityIdentifier("callLabel").focused($focus)
                } footer: {
                    Text("支持大陆手机、带区号的座机、服务热线。手机号尾部每个 * 匹配一位，最多两个。")
                }
                Section {
                    Toggle("启用规则", isOn: $rule.enabled)
                    Toggle(
                        "设置有效期",
                        isOn: Binding(
                            get: { rule.expires != nil },
                            set: { rule.expires = $0 ? Date().addingTimeInterval(604800) : nil }))
                    if rule.expires != nil {
                        DatePicker(
                            "到期时间",
                            selection: Binding(get: { rule.expires ?? Date() }, set: { rule.expires = $0 }),
                            in: Date()...)
                        Text("到期后需打开静笺并成功重载，系统目录才会移除该规则。").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section {
                    if let first = keys.first {
                        if keys.count > 1 {
                            Text("共 \(keys.count) 个号码。精确规则优先，存在重叠的号段时最近编辑的优先。").foregroundStyle(.orange)
                        } else {
                            LabeledContent("系统匹配号码", value: "+" + String(first))
                            if let row = phone.entries.first(where: { $0.id == first }) {
                                LabeledContent("原处理", value: row.action.rawValue + " " + row.label)
                            }
                        }
                    } else {
                        Text("填写号码后显示匹配范围。").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("生效范围")
                } footer: {
                    Text(
                        "仅影响电话。"
                            + (rule.action == .block
                                ? "可能错过正常来电，请核对号码。"
                                : rule.action == .identify ? "接听时由系统显示标签。" : "静笺不再拦截或标记这些号码。"))
                }
                if existing {
                    Button("删除规则", role: .destructive) {
                        var next = phone.config
                        next.rules.removeAll { $0.id == rule.id }
                        if phone.apply(next) { dismiss() } else { problem = phone.problem }
                    }
                }
            }.scrollDismissesKeyboard(.interactively).navigationTitle(existing ? "编辑电话规则" : "添加电话规则")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("收起键盘") { focus = false }
                    }
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") { save() }.disabled(phone.busy || rule.input.isEmpty)
                            .accessibilityIdentifier("saveCall")
                    }
                }
                .confirmationDialog(
                    "确认拦截 \(effectiveCount) 个号码？", isPresented: $confirm, titleVisibility: .visible
                ) {
                    Button("确认拦截", role: .destructive) { save(confirmed: true) }.accessibilityIdentifier(
                        "confirmCall")
                } message: {
                    Text(scope + "。确认后更新系统目录，可能错过正常来电。")
                }
        }
    }
    @State private var effectiveCount = 0
    private func save(confirmed: Bool = false) {
        focus = false
        problem = nil
        do {
            rule.input = Mainland.compact(rule.input)
            rule.label = rule.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let numbers = try Mainland.expand(rule.input)
            if let first = numbers.first, numbers.count == 1 { rule.input = Mainland.display(first) }
            if !rule.live(Date()), rule.enabled { throw CallIssue("请将有效期延长到未来。") }
            let (next, effective) = try phone.candidate(rule)
            if !confirmed && !effective.isEmpty && rule.action == .block {
                effectiveCount = effective.count
                confirm = true
                return
            }
            if phone.apply(next) { dismiss() } else { problem = phone.problem }
        } catch { problem = error.localizedDescription }
    }
}
