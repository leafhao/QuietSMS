import SwiftUI

extension Color {
    static let callBlue = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.46, green: 0.72, blue: 1, alpha: 1)
                : UIColor(red: 0.13, green: 0.32, blue: 0.76, alpha: 1)
        })
}

// Both pages share a layout but receive no data from the other module.
struct ModuleHome<Settings: View, Content: View>: View {
    let title: String
    let settingsID: String
    @ViewBuilder var settings: () -> Settings
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Spacer()
                    NavigationLink {
                        settings()
                    } label: {
                        Label(title + "设置", systemImage: "slider.horizontal.3").font(
                            .subheadline.weight(.semibold)
                        )
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                        .contentShape(Capsule())
                    }.accessibilityIdentifier(settingsID)
                }.padding(.top, 8)
                content()
            }.padding(.horizontal, 20).padding(.bottom, 24)
        }.background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(title).toolbar(.hidden, for: .navigationBar)
    }
}

struct ModuleBanner<Action: View>: View {
    let phone: Bool
    let status: String
    let detail: String
    let paused: Bool
    @ViewBuilder var action: () -> Action
    @Environment(\.dynamicTypeSize) private var type
    private var colors: [Color] {
        if paused {
            return [Color(red: 0.31, green: 0.36, blue: 0.42), Color(red: 0.19, green: 0.22, blue: 0.28)]
        }
        if phone {
            return [Color(red: 0.18, green: 0.37, blue: 0.78), Color(red: 0.16, green: 0.20, blue: 0.54)]
        }
        return [Color(red: 0.01, green: 0.50, blue: 0.44), Color(red: 0.01, green: 0.30, blue: 0.30)]
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 9) {
                    Text(status).font(.title.bold()).fixedSize(horizontal: false, vertical: true)
                    Text(detail).font(.subheadline).opacity(0.92).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !type.isAccessibilitySize {
                    Image(systemName: paused ? "pause.circle" : phone ? "phone.fill" : "message.fill")
                        .font(.system(size: 40, weight: .medium))
                        .frame(width: 70, height: 78)
                        .overlay(alignment: .topTrailing) {
                            if !paused {
                                Image(systemName: phone ? "wave.3.right" : "leaf.fill")
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundStyle(
                                        phone ? Color.cyan : Color(red: 1, green: 0.85, blue: 0.46)
                                    )
                                    .offset(x: -2, y: 9)
                            }
                        }
                        .rotationEffect(.degrees(phone ? -5 : -9)).accessibilityHidden(true)
                }
            }.padding(.vertical, 17)
            Divider().overlay(Color.white.opacity(0.28))
            action().font(.subheadline.weight(.medium)).buttonStyle(.plain)
        }.foregroundStyle(.white).padding(.horizontal, 20)
            .background(alignment: .topTrailing) {
                if !type.isAccessibilitySize {
                    ZStack {
                        ForEach(0..<3) { i in
                            Circle().stroke(Color.white.opacity(0.11 - Double(i) * 0.02), lineWidth: 1)
                                .frame(width: CGFloat(92 + i * 44))
                        }
                    }.frame(width: 110, height: 112).accessibilityHidden(true)
                }
            }
            .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
struct BannerAction: View {
    let title: String
    let icon: String
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
            Text(title)
            Spacer()
            Image(systemName: "chevron.right").font(.caption2.bold())
        }.frame(minHeight: 50).contentShape(Rectangle())
    }
}
struct ModuleActions<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    @ViewBuilder var content: () -> Content
    var body: some View {
        let layout =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        layout { content() }.buttonStyle(.plain)
    }
}
struct Shortcut: View {
    let title: String
    let icon: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.title3).foregroundStyle(.tint)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).minimumScaleFactor(
                0.88)
        }.frame(maxWidth: .infinity, minHeight: 60)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18)
            )
            .contentShape(Rectangle())
    }
}
struct MenuGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }.buttonStyle(.plain)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
    }
}
struct MenuItem: View {
    let name: String
    let icon: String
    let detail: String
    var value: String = ""
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(.tint)
                .frame(width: 38, height: 38).background(
                    .tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 12)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(name).font(.body.weight(.semibold)).foregroundStyle(.primary)
                Text(detail).font(.footnote).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
                if type.isAccessibilitySize && !value.isEmpty {
                    Text(value).font(.footnote).foregroundStyle(.tint)
                }
            }
            Spacer(minLength: 0)
            if !type.isAccessibilitySize && !value.isEmpty {
                Text(value).font(.subheadline).foregroundStyle(.secondary)
            }
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
        }.padding(.horizontal, 16).padding(.vertical, 15).contentShape(Rectangle())
    }
}
