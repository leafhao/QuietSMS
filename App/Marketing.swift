import SwiftUI

struct MarketingLink: View {
    @EnvironmentObject var store: Store
    var compact = false
    var body: some View {
        NavigationLink {
            MarketingSettings(selection: store.policy.marketing)
        } label: {
            if compact {
                HStack(spacing: 5) {
                    Text("营销 · " + store.policy.marketing.title)
                    Image(systemName: "slider.horizontal.3")
                }.font(.subheadline.weight(.medium)).foregroundStyle(Color.jade).padding(.vertical, 5)
                    .contentShape(Rectangle())
            } else {
                LabeledContent("营销处理", value: store.policy.marketing.title)
            }
        }.accessibilityIdentifier("marketingMode")
    }
}

struct MarketingSettings: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var selection: MarketingMode
    @State private var preview = false
    private var next: Policy {
        var p = store.policy
        p.marketing = selection
        return p
    }
    var body: some View {
        let p = next
        List {
            Section {
                ForEach(MarketingMode.allCases) { mode in
                    Button {
                        selection = mode
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: mode == selection ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(
                                    mode == selection ? Color.jade : Color.secondary.opacity(0.55))
                            VStack(alignment: .leading, spacing: 5) {
                                Text(mode.title).font(.headline).foregroundStyle(.primary)
                                Text(mode.explanation).font(.subheadline).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }.padding(.vertical, 5).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("marketing-" + mode.id)
                        .accessibilityAddTraits(mode == selection ? .isSelected : [])
                }
            } footer: {
                Text("只调整营销短信的默认去向。个人规则、关键词和单独改过的场景仍然生效。归入垃圾可能错过通知。")
            }
            Section {
                ForEach([Topic.benefit, .coupon, .sale, .advertising, .loan, .solicitation]) { t in
                    LabeledContent(t.title, value: p.path(p.destination(t))).font(.subheadline)
                }
            } header: {
                Text("场景去向")
            } footer: {
                Text("预览会用本机样例检查实际变化。已收到的短信不会移动。")
            }
        }.navigationTitle("营销处理").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("预览") { preview = true }.disabled(p == store.policy).accessibilityIdentifier(
                        "previewMarketing")
                }
            }
            .sheet(isPresented: $preview) {
                NavigationStack {
                    ReviewView(
                        candidate: p,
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
}
