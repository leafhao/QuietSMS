import SwiftUI
import UniformTypeIdentifiers

struct SMSGuide: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        List {
            Section {
                Label("打开系统「信息」，轻点右上角的过滤按钮。", systemImage: "1.circle.fill")
                Label("选择「管理过滤」，按系统提示开启未知发件人筛选。", systemImage: "2.circle.fill")
                Label("进入「短信过滤器」，选择「静笺」并确认。", systemImage: "3.circle.fill")
            } header: {
                Text("启用方法")
            } footer: {
                Text("也可从「设置 → App → 信息」进入。一次只能选择一个第三方过滤器。回到这里无法读取系统选择状态。")
            }
            Section("哪些短信会被处理") {
                Text("只处理系统交给扩展的陌生发件人新短信。无法读取历史消息、通讯录会话或 iMessage。多次回复过的发件人也可能跳过过滤。")
                Text("垃圾短信会在系统的垃圾信息中保留。推广、交易和正常信息的通知由系统控制，请检查「允许通知」。")
                Text("如果规则不可读或匹配超时，扩展会放行该条短信。重启手机后请先解锁一次。")
            }
        }.navigationTitle("短信启用指南").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
    }
}
struct SMSPreferences: View {
    @EnvironmentObject var store: Store
    @State private var showing = false
    @State private var slider: Double?
    var body: some View {
        Form {
            Section {
                Toggle("启用短信过滤", isOn: store.value(\.enabled)).disabled(!store.ready).accessibilityIdentifier(
                    "smsEnabled")
                Button("短信启用指南", systemImage: "questionmark.circle") { showing = true }
                if !store.ready { Button("重新读取规则") { store.reload() } }
            } header: {
                Text("本机开关")
            } footer: {
                Text("关闭后，交给静笺的短信全部放行，保留原有规则。系统中还需单独选择静笺。")
            }
            Section {
                Toggle("重要短信保护", isOn: store.value(\.protect))
                Toggle("内置营销与借贷识别", isOn: store.value(\.smart))
                Toggle("服务短信分类", isOn: store.value(\.classify))
            } header: {
                Text("内置规则")
            } footer: {
                Text("个人规则优先于重要短信保护。目录和场景去向可在「短信分类」中调整。")
            }
            Section {
                Toggle("本地模型识别", isOn: store.value(\.model))
                if let model = Classifier.bundled {
                    LabeledContent("模型版本", value: "v\(model.version) · 本机推理").accessibilityIdentifier(
                        "loadedModel")
                    LabeledContent("训练样本", value: "\(model.train) 条")
                    Text("公开语料与合成样本 · 不使用你的短信").font(.footnote).foregroundStyle(.secondary)
                    if store.policy.model {
                        LabeledContent("营销阈值", value: (slider ?? store.policy.threshold).formatted(.percent))
                        Slider(
                            value: Binding(get: { slider ?? store.policy.threshold }, set: { slider = $0 }),
                            in: 0.65...0.99, step: 0.01
                        ) { moving in
                            if !moving, let val = slider {
                                store.edit { $0.threshold = (val * 100).rounded() / 100 }
                                slider = nil
                            }
                        }.accessibilityLabel("营销阈值")
                    }
                } else {
                    Text("模型不可用，仅应用规则").foregroundStyle(.orange)
                }
            } header: {
                Text("离线识别")
            } footer: {
                Text("阈值越高，判为营销越谨慎。分值用于比较营销倾向，实际准确率需单独验证。")
            }
            Section {
                NavigationLink {
                    SMSData()
                } label: {
                    Label("短信数据与备份", systemImage: "externaldrive")
                }.accessibilityIdentifier("smsData")
                if let before = store.previous {
                    Button("撤销上次短信设置修改", systemImage: "arrow.uturn.backward") {
                        if store.apply(before) { store.previous = nil }
                    }
                }
            }
        }.navigationTitle("短信设置").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showing) { NavigationStack { SMSGuide() } }
    }
}

private struct SMSData: View {
    @EnvironmentObject private var store: Store
    @State private var importing = false
    @State private var exporting = false
    @State private var review = false
    @State private var incoming: Policy?
    @State private var reset = false
    @State private var clear = false
    var body: some View {
        Form {
            Section {
                Button("导入短信配置", systemImage: "square.and.arrow.down") { importing = true }
                Button("导出短信配置", systemImage: "square.and.arrow.up") { exporting = true }
            } header: {
                Text("备份与恢复")
            } footer: {
                Text("导入会替换短信规则、分类、关键词和偏好，保存前可预览。明文 JSON 可能包含私人号码和关键词，不含个人样例。")
            }
            Section {
                LabeledContent("个人规则", value: "\(store.policy.rules.count) 条")
                LabeledContent("分类关键词", value: "\(store.policy.allKeywords.count) 个")
                LabeledContent("个人样例", value: "\(store.examples.count) 条")
            } footer: {
                Text("规则保存在本机钥匙串中，卸载后可能保留。样例仅保存在应用内，不参与云备份。")
            }
            Section {
                Button("重置短信配置", role: .destructive) { reset = true }.accessibilityIdentifier("resetSMS")
                if !store.examples.isEmpty { Button("清空短信样例", role: .destructive) { clear = true } }
            } footer: {
                Text("重置配置会删除个人规则与关键词，并恢复默认分类和识别偏好。保留当前开关和样例。")
            }
        }.navigationTitle("短信数据与备份").navigationBarTitleDisplayMode(.inline)
            .fileExporter(
                isPresented: $exporting, document: PolicyFile(store.policy), contentType: .json,
                defaultFilename: "静笺短信规则"
            ) {
                if case .failure(let e) = $0 { store.problem = e.localizedDescription }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    let parsed = try Policy.decode(handle.read(upToCount: 65537) ?? Data())
                    _ = try parsed.encoded()
                    incoming = parsed
                    review = true
                } catch { store.problem = error.localizedDescription }
            }
            .sheet(isPresented: $review) {
                if let p = incoming {
                    NavigationStack { ReviewView(candidate: p, importing: true, finish: { review = false }) }
                }
            }
            .confirmationDialog(
                "移除全部短信规则、关键词与分类设置？将保留当前开关和个人样例。", isPresented: $reset, titleVisibility: .visible
            ) {
                Button("确认重置短信配置", role: .destructive) {
                    store.resetSettings()
                }
            }
            .confirmationDialog("删除全部个人样例？", isPresented: $clear, titleVisibility: .visible) {
                Button("确认清空", role: .destructive) { _ = store.saveCases([]) }
            }
    }
}
