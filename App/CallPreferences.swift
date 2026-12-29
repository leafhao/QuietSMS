import SwiftUI

struct CallPreferences: View {
    @EnvironmentObject private var phone: PhoneStore
    @State private var clearing = false
    private var config: CallConfig { phone.config }
    var body: some View {
        Form {
            Section {
                Toggle(
                    "启用来电识别与拦截",
                    isOn: Binding(get: { !config.paused }, set: { on in phone.change { $0.paused = !on } })
                )
                .disabled(!phone.ready || phone.busy).accessibilityIdentifier("callEnabled")
                #if targetEnvironment(simulator)
                    LabeledContent("系统授权", value: "模拟器仅预览")
                #else
                    Button {
                        phone.settings()
                    } label: {
                        HStack {
                            Label("系统来电识别", systemImage: "phone.circle")
                            Spacer()
                            Text(phone.state == .enabled ? "已开启" : phone.state == .disabled ? "前往开启" : "检查授权")
                                .font(.subheadline)
                            Image(systemName: "arrow.up.forward").font(.caption)
                        }
                    }
                #endif
            } header: {
                Text("本机开关")
            } footer: {
                Text("关闭后保留规则和号码库，同步成功后停止识别和拦截。首次启用请在系统「来电阻止与身份识别」中打开「静笺来电」。")
            }
            Section {
                Toggle(
                    "标记公开号码",
                    isOn: Binding(
                        get: { config.usePublic }, set: { on in phone.change { $0.usePublic = on } })
                ).accessibilityIdentifier("markPublic")
                if config.data.imports.isEmpty {
                    LabeledContent("标记自选号码", value: "尚未导入")
                } else {
                    Toggle(
                        "标记自选号码",
                        isOn: Binding(
                            get: { config.useImports }, set: { on in phone.change { $0.useImports = on } })
                    ).accessibilityIdentifier("markImports")
                }
            } header: {
                Text("号码标记")
            } footer: {
                Text("个人规则优先。关闭标记不会删除号码库，也不会取消个人拦截。")
            }.disabled(!phone.ready || phone.busy)
            Section {
                Toggle("打开时自动检查更新", isOn: Binding(get: { phone.book.checkOnOpen }, set: { phone.auto($0) }))
                    .accessibilityIdentifier("autoUpdateCalls").disabled(!phone.ready || phone.busy)
            } header: {
                Text("联网更新")
            } footer: {
                Text(config.paused ? "电话功能已暂停，期间不会自动联网检查。" : "回到前台时检查公示和订阅，间隔至少 24 小时。新增和移除的号码需在「号码库与更新」中确认。")
            }
            Section {
                LabeledContent("系统目录", value: phone.status).font(.subheadline)
                if let date = phone.book.synced {
                    LabeledContent("上次同步", value: date.formatted(date: .abbreviated, time: .shortened)).font(
                        .subheadline)
                }
                if let problem = phone.problem { Text(problem).font(.footnote).foregroundStyle(.orange) }
                Button("重新同步系统目录", systemImage: "arrow.triangle.2.circlepath") { phone.refresh(force: true) }
                    .disabled(phone.busy)
            } header: {
                Text("目录同步")
            } footer: {
                Text("实际来电由系统匹配。重载失败时旧目录可能仍然有效。")
            }
            Section {
                Button("重置电话配置", role: .destructive) { clearing = true }
                    .accessibilityIdentifier("resetCalls").disabled(!phone.ready || phone.busy)
            } footer: {
                Text("重置会移除电话规则、自选库、订阅和回退记录，恢复内置号码库及默认偏好。保留当前开关。")
            }
        }.navigationTitle("电话设置").navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                "移除全部电话规则、自选号码、订阅和回退记录？将保留当前开关。", isPresented: $clearing, titleVisibility: .visible
            ) {
                Button("确认重置电话配置", role: .destructive) { phone.resetSettings() }
            }
    }
}
