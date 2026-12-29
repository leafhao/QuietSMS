import SwiftUI

@main struct QuietSMSApp: App {
    @StateObject private var store = Store()
    @StateObject private var phone = PhoneStore()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            RootView(sms: store, phone: phone)
                .defaultAppStorage(AppPreferences.defaults)
                .onChange(of: phase, initial: true) { _, value in if value == .active { phone.foreground() } }
                .overlay {
                    if phase != .active {
                        ZStack {
                            Color(uiColor: .systemBackground).ignoresSafeArea()
                            Label("静笺", systemImage: "leaf.fill").font(.title.bold()).foregroundStyle(
                                Color.jade)
                        }
                    }
                }
        }
    }
}

enum AppPage: String { case sms, calls, general }
enum AppPreferences {
    static let defaults: UserDefaults = {
        #if targetEnvironment(simulator)
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-ui-test") {
                let suite = "com.longfeihao.quietsms.ui.preferences"
                let isolated = UserDefaults(suiteName: suite)!
                if args.contains("-ui-test-clean") { isolated.removePersistentDomain(forName: suite) }
                return isolated
            }
        #endif
        return .standard
    }()
    static func initialPage(in defaults: UserDefaults) -> AppPage {
        let choice = defaults.string(forKey: "startPage")
        let page = choice == "recent" ? defaults.string(forKey: "recentPage") : choice
        return page == AppPage.calls.rawValue ? .calls : .sms
    }
}

struct RootView: View {
    let sms: Store
    let phone: PhoneStore
    @AppStorage("appearance") private var appearance = "system"
    @State private var tab = AppPreferences.initialPage(in: AppPreferences.defaults)
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { MessagesHome() }
                .modifier(AlertHost())
                .environmentObject(sms)
                .tint(.jade)
                .tabItem { Label("短信", systemImage: "message") }.tag(AppPage.sms)
            NavigationStack { CallsView() }
                .environmentObject(phone)
                .tint(.callBlue)
                .tabItem { Label("电话", systemImage: "phone") }.tag(AppPage.calls)
            NavigationStack { GeneralPreferences() }
                .tint(.jade)
                .tabItem { Label("通用", systemImage: "gearshape") }.tag(AppPage.general)
        }
        .tint(tab == .calls ? .callBlue : .jade)
        .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
        .onChange(of: tab, initial: true) { _, current in
            if current != .general { AppPreferences.defaults.set(current.rawValue, forKey: "recentPage") }
        }
    }
}

private struct GeneralPreferences: View {
    @AppStorage("startPage") private var start = "sms"
    @AppStorage("appearance") private var appearance = "system"
    var body: some View {
        Form {
            Section {
                Picker(selection: $start) {
                    Text("短信").tag("sms")
                    Text("电话").tag("calls")
                    Text("上次使用").tag("recent")
                } label: {
                    Label("启动页", systemImage: "rectangle.on.rectangle")
                }.accessibilityIdentifier("startPage")
                Picker(selection: $appearance) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                } label: {
                    Label("外观", systemImage: "circle.lefthalf.filled")
                }.accessibilityIdentifier("appearance")
            } header: {
                Text("使用偏好")
            } footer: {
                Text("下次启动时生效。「上次使用」会记住最近打开的短信或电话页。")
            }
            Section {
                privacy("本机处理", "lock.shield", "短信和电话各自使用独立规则，不读取历史短信或通话记录。")
                privacy("后台遮挡", "eye.slash", "切换应用时自动遮挡页面，隐藏私人信息。")
                privacy("网络访问", "network", "两个扩展都离线运行。主应用更新号码库、订阅或打开来源时才联网，不上传来电号码或短信。")
            } header: {
                Text("隐私")
            }
            Section {
                LabeledContent {
                    Text(
                        "v"
                            + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                                as? String ?? "") + " ("
                            + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
                            + ")"
                    ).monospacedDigit()
                } label: {
                    Label("静笺", systemImage: "leaf.fill")
                }
            }
        }.navigationTitle("通用")
    }
    private func privacy(_ title: String, _ symbol: String, _ note: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.body.weight(.medium))
                Text(note).font(.subheadline).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
            }.padding(.vertical, 4)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Color.jade)
        }
    }
}
