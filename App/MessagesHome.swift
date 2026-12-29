import SwiftUI

struct MessagesHome: View {
    @EnvironmentObject private var store: Store
    @State private var editing = false
    @State private var guide = false
    private var policy: Policy { store.policy }
    private var summary: String {
        if !store.ready { return "请解锁后重新读取规则" }
        if !policy.enabled { return "新短信全部放行，原有规则已保留" }
        let count = policy.rules.filter(\.enabled).count
        if count > 0 || !policy.allKeywords.isEmpty {
            return "启用个人规则 \(count) 条 · 关键词 \(policy.allKeywords.count) 个"
        }
        let model = policy.model && Classifier.bundled != nil
        if policy.protect && model { return "重要短信保护与本地模型已开启" }
        if model { return "本地模型已开启 · 重要短信保护已关" }
        if policy.protect { return "重要短信保护已开启 · 模型已关" }
        return policy.smart || policy.classify ? "仅使用内置识别" : "无启用的过滤规则"
    }
    var body: some View {
        ModuleHome(title: "短信", settingsID: "smsSettings") {
            SMSPreferences()
        } content: {
            ModuleBanner(
                phone: false, status: !store.ready ? "规则不可用" : policy.enabled ? "规则已就绪" : "已暂停过滤",
                detail: summary,
                paused: !store.ready || !policy.enabled
            ) {
                if !store.ready {
                    Button {
                        store.reload()
                    } label: {
                        BannerAction(title: "重新读取规则", icon: "arrow.clockwise")
                    }
                } else if !policy.enabled {
                    Button {
                        store.edit { $0.enabled = true }
                    } label: {
                        BannerAction(title: "恢复短信过滤", icon: "play.fill")
                    }.accessibilityIdentifier("resumeSMS")
                } else {
                    Button {
                        guide = true
                    } label: {
                        BannerAction(title: "查看短信启用步骤", icon: "questionmark.circle")
                    }.accessibilityIdentifier("smsGuide")
                }
            }
            ModuleActions {
                Button {
                    editing = true
                } label: {
                    Shortcut(title: "新建短信规则", icon: "plus.circle.fill")
                }
                .accessibilityIdentifier("newSMS").disabled(!store.ready)
                NavigationLink {
                    Lab()
                } label: {
                    Shortcut(title: "试一条短信", icon: "text.magnifyingglass")
                }
            }
            MenuGroup {
                NavigationLink {
                    RulesView()
                } label: {
                    MenuItem(
                        name: "短信规则", icon: "line.3.horizontal.decrease", detail: "按号码、签名或正文匹配",
                        value: "\(policy.rules.count) 条")
                }.accessibilityIdentifier("smsRules")
                Divider().padding(.leading, 67)
                NavigationLink {
                    CategoriesView()
                } label: {
                    MenuItem(
                        name: "短信分类", icon: "square.grid.2x2.fill", detail: "系统目录、场景去向与关键词",
                        value: "\(policy.activeFolders.count)/5")
                }.accessibilityIdentifier("smsCategories")
                Divider().padding(.leading, 67)
                NavigationLink {
                    MarketingSettings(selection: policy.marketing)
                } label: {
                    MenuItem(
                        name: "营销处理", icon: "megaphone.fill", detail: "推广信息与优惠券的默认去向",
                        value: policy.marketing.title)
                }.accessibilityIdentifier("smsMarketing")
            }
            MenuGroup {
                NavigationLink {
                    SMSOrder()
                } label: {
                    MenuItem(name: "过滤顺序", icon: "list.number", detail: "查看规则优先级与本地模型状态")
                }.accessibilityIdentifier("smsOrder")
            }
            Text("iOS 不提供短信过滤器的启用状态。首次使用请在系统「信息」里确认。")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
        }.sheet(isPresented: $editing) { RuleEditor(rule: Rule()) }
            .sheet(isPresented: $guide) { NavigationStack { SMSGuide() } }
    }
}

private struct SMSOrder: View {
    @EnvironmentObject private var store: Store
    private var policy: Policy { store.policy }
    var body: some View {
        List {
            Section {
                step(1, "个人规则", "按列表顺序，第一条命中生效", policy.rules.contains(where: \.enabled))
                step(2, "重要短信保护", "验证码、取件码、账务与订单", policy.protect)
                step(3, "分类关键词", "在「短信分类」中按去向添加", !policy.allKeywords.isEmpty)
                step(4, "内置识别", "营销招揽与服务分类", policy.smart || policy.classify)
                step(
                    5, "本地模型", "营销阈值 \(Int((policy.threshold*100).rounded()))% · 未命中放行",
                    policy.model && Classifier.bundled != nil)
            } header: {
                Text(policy.enabled ? "按以下顺序处理陌生人短信" : "短信过滤已暂停")
            } footer: {
                Text("个人规则可以覆盖重要短信保护。你可以在测试台查看具体短信的命中原因。")
            }
            NavigationLink("打开短信测试台") { Lab() }
        }.navigationTitle("过滤顺序").navigationBarTitleDisplayMode(.inline)
    }
    private func step(_ n: Int, _ title: String, _ desc: String, _ active: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "\(n).circle.fill").font(.title2).foregroundStyle(Color.jade)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(desc).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Text(!policy.enabled ? "已暂停" : active ? "生效" : "未启用").font(.caption).foregroundStyle(
                active && policy.enabled ? Color.jade : .secondary)
        }.padding(.vertical, 5)
    }
}
